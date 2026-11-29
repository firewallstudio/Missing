import Cocoa
import IOKit
import Combine

// MARK: - Harici monitörler: parlaklık ve ses (DDC/CI)
//
// Mac'in kendi ekranı hiç dahil değil; sadece harici monitörler. Monitöre DDC/CI ile
// (monitörün kendi menüsündeki parlaklık / ses ayarı) komut gönderilir. Apple Silicon
// Mac'lerde IOAVService üzerinden çalışır. Bazı monitörler (özellikle bazı HDMI
// bağlantılarında) DDC'yi desteklemez; o zaman kaydırıcı bir şey değiştirmez.

enum MonitorSettings {
    private static let d = UserDefaults.standard
    /// Menü çubuğu menüsünde monitör kaydırıcıları
    static var showInMenu: Bool {
        get { d.object(forKey: "monitors.menu") as? Bool ?? true }
        set { d.set(newValue, forKey: "monitors.menu") }
    }
}

/// DDC/CI düşük seviye: IOAVService (Apple Silicon), özel API'ler çalışma anında bulunur
private enum DDC {
    typealias CreateFn = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    typealias WriteFn = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    typealias ReadFn = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn

    static let handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY)
    static let create: CreateFn? = handle.flatMap { dlsym($0, "IOAVServiceCreateWithService") }.map { unsafeBitCast($0, to: CreateFn.self) }
    static let write: WriteFn? = handle.flatMap { dlsym($0, "IOAVServiceWriteI2C") }.map { unsafeBitCast($0, to: WriteFn.self) }
    static let read: ReadFn? = handle.flatMap { dlsym($0, "IOAVServiceReadI2C") }.map { unsafeBitCast($0, to: ReadFn.self) }

    static var available: Bool { create != nil && write != nil && read != nil }

    static let chip: UInt32 = 0x37

    /// VCP değeri oku: (şu anki, en yüksek). Parlaklık ve ses için eskisiyle aynı: 12 bayt okunur,
    /// içinde 02 00 vcp aranır.
    static func get(_ t: DDCTransport, vcp: UInt8) -> (current: Int, max: Int)? {
        let packet = DDCPacket.getRequest(vcp: vcp)
        for _ in 0..<3 {
            t.pause(10_000)
            guard t.write(source: DDCPacket.defaultSource, packet) else { continue }
            t.pause(50_000)
            guard let reply = t.read(count: 12), reply.count >= 8 else { continue }
            // Yanıt: … 0x02 (VCP yanıtı), sonuç, vcp, tür, enYüksekH, enYüksekL, şimdiH, şimdiL …
            for i in 0..<(reply.count - 7) where reply[i] == 0x02 && reply[i + 2] == vcp && reply[i + 1] == 0 {
                let mx = Int(reply[i + 4]) << 8 | Int(reply[i + 5])
                let cur = Int(reply[i + 6]) << 8 | Int(reply[i + 7])
                if mx > 0 { return (cur, mx) }
            }
        }
        return nil
    }

    /// Harici DCPAVServiceProxy'ler, önündeki ekran kartı girdisinin ürün bilgisiyle eşlenmiş
    static func externalServices() -> [MonitorEnvironment.Service] {
        guard let create else { return [] }
        var iter = io_iterator_t()
        guard IORegistryCreateIterator(kIOMainPortDefault, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &iter) == KERN_SUCCESS
        else { return [] }
        defer { IOObjectRelease(iter) }
        var out: [MonitorEnvironment.Service] = []
        var last: (vendor: Int, product: Int, serial: Int, name: String) = (0, 0, 0, "")
        while case let e = IOIteratorNext(iter), e != 0 {
            defer { IOObjectRelease(e) }
            var buf = [CChar](repeating: 0, count: 128)
            IORegistryEntryGetName(e, &buf)
            let name = String(cString: buf)
            if name == "AppleCLCD2" || name == "IOMobileFramebufferShim" {
                if let attrs = IORegistryEntryCreateCFProperty(e, "DisplayAttributes" as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? [String: Any],
                   let p = attrs["ProductAttributes"] as? [String: Any] {
                    last = ((p["LegacyManufacturerID"] as? NSNumber)?.intValue ?? 0,
                            (p["ProductID"] as? NSNumber)?.intValue ?? 0,
                            (p["SerialNumber"] as? NSNumber)?.intValue ?? 0,
                            p["ProductName"] as? String ?? "")
                }
            } else if name == "DCPAVServiceProxy" {
                let loc = IORegistryEntryCreateCFProperty(e, "Location" as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? String
                if loc == "External", let s = create(kCFAllocatorDefault, e)?.takeRetainedValue() {
                    out.append(.init(transport: IOAVTransport(s), vendor: last.vendor, product: last.product,
                                     serial: last.serial, name: last.name))
                }
            }
        }
        return out
    }
}

/// Gerçek I2C yolu: IOAVServiceWriteI2C / ReadI2C. Okuma, var olan kod gibi 0 ofsetinden yapılır
/// (MonitorControl da 0 kullanır; m1ddc kaynak adresini verir).
private final class IOAVTransport: DDCTransport {
    let svc: CFTypeRef
    init(_ svc: CFTypeRef) { self.svc = svc }

    func write(source: UInt8, _ packet: [UInt8]) -> Bool {
        guard let w = DDC.write, !packet.isEmpty else { return false }
        var p = packet
        return p.withUnsafeMutableBytes { w(svc, DDC.chip, UInt32(source), $0.baseAddress!, UInt32($0.count)) } == kIOReturnSuccess
    }

    func read(count: Int) -> [UInt8]? {
        guard let r = DDC.read, count > 0 else { return nil }
        var buf = [UInt8](repeating: 0, count: count)
        let ok = buf.withUnsafeMutableBytes { r(svc, DDC.chip, 0, $0.baseAddress!, UInt32($0.count)) } == kIOReturnSuccess
        return ok ? buf : nil
    }

    func pause(_ microseconds: UInt32) { usleep(microseconds) }
    var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
}

/// Monitörlerin dünyayla bağı: ekran listesi, DDC servisleri, zamanlayıcı. Denemelerde sahtesi verilir.
struct MonitorEnvironment {
    struct Screen { let id: CGDirectDisplayID; let name: String; let vendor: Int; let product: Int; let serial: Int }
    struct Service { let transport: DDCTransport; let vendor: Int; let product: Int; let serial: Int; let name: String }

    /// Gerçek donanım mı (deneme düzeneği bunun false olduğunu doğrular)
    let isSystem: Bool
    var available: () -> Bool
    var screens: () -> [Screen]
    var services: () -> [Service]
    var after: (TimeInterval, @escaping () -> Void) -> Void

    static var system: MonitorEnvironment {
        MonitorEnvironment(
            isSystem: true,
            available: { DDC.available },
            screens: {
                NSScreen.screens.compactMap { s -> Screen? in
                    guard let id = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                          CGDisplayIsBuiltin(id) == 0 else { return nil }
                    return Screen(id: id, name: s.localizedName, vendor: Int(CGDisplayVendorNumber(id)),
                                  product: Int(CGDisplayModelNumber(id)), serial: Int(CGDisplaySerialNumber(id)))
                }
            },
            services: { DDC.externalServices() },
            after: { delay, work in DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work) })
    }
}

/// Harici monitörler ve parlaklık / ses durumları (Ayarlar ve menü bunu gösterir)
@MainActor final class Monitors: ObservableObject {
    static let shared = Monitors()

    struct Display: Identifiable {
        let id: CGDirectDisplayID
        let name: String
        /// EDID kimliği: giriş profili buna göre bulunur
        let key: MonitorKey
        let transport: DDCTransport?
        var brightness: Double = 50      // 0…100
        var volume: Double = 50          // 0…100
        var brightnessMax = 100
        var volumeMax = 100
        var volumeSupported = true
        /// Ses bir kez okunabildiyse sonraki geçici okuma hatalarında kaydırıcı gizlenmez
        var volumeSeen = false
        /// Son bilinen giriş (0x60); okunamazsa eskisi kalır
        var input: Int?
        var ddc: Bool { transport != nil }
    }

    @Published private(set) var displays: [Display] = []

    let environment: MonitorEnvironment
    /// Giriş profilleri ve Tanımla / Dene akışları
    let inputs: MonitorInputsModel

    let io = DispatchQueue(label: "audiotab.ddc", qos: .userInitiated)
    private struct Job { let display: CGDirectDisplayID; let transport: DDCTransport; let vcp: UInt8; let source: UInt8; let value: Int }
    private var pending: [String: Job] = [:]
    private var flushing = false
    private var inputsChanged: AnyCancellable?

    init(environment: MonitorEnvironment = .system, store: MonitorProfileStore = MonitorProfileStore(defaults: .standard)) {
        self.environment = environment
        inputs = MonitorInputsModel(store: store, after: environment.after)
        inputs.monitors = self
        inputsChanged = inputs.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }

    var ddcAvailable: Bool { environment.available() }

    /// Monitör listesini yenile; değerleri arka planda oku.
    /// rescan: donanım listesi baştan taranır (açılışta, ekran değişince). Menü açılırken monitörler
    /// aynıysa tarama atlanır, sadece güncel parlaklık / ses okunur.
    func refresh(readValues: Bool = true, rescan: Bool = false) {
        let externals = environment.screens()
        if !rescan, !displays.isEmpty, Set(externals.map(\.id)) == Set(displays.map(\.id)) {
            if readValues { readAll(displays) }
            return
        }
        var services = environment.services()
        var list: [Display] = []
        for s in externals {
            let v = s.vendor, p = s.product, sn = s.serial
            var idx = services.firstIndex { $0.vendor == v && $0.product == p && (sn == 0 || $0.serial == 0 || $0.serial == sn) }
            if idx == nil, services.count == 1 { idx = 0 }     // tek harici monitör: eşleştirmeye gerek yok
            let transport = idx.map { services.remove(at: $0).transport }
            var disp = Display(id: s.id, name: s.name, key: MonitorKey(vendor: v, product: p, serial: sn), transport: transport)
            if let old = displays.first(where: { $0.id == s.id }) {
                disp.brightness = old.brightness; disp.volume = old.volume
                disp.brightnessMax = old.brightnessMax; disp.volumeMax = old.volumeMax
                disp.volumeSupported = old.volumeSupported
                disp.volumeSeen = old.volumeSeen
                if old.key == disp.key { disp.input = old.input }
            }
            list.append(disp)
        }
        // Kaybolan monitöre bekleyen yazma gönderilmez
        let ids = Set(list.map(\.id))
        pending = pending.filter { ids.contains($0.value.display) }
        displays = list
        inputs.displaysChanged()
        if readValues { readAll(list) }
    }

    private func readAll(_ list: [Display]) {
        for d in list where d.ddc {
            let t = d.transport!, id = d.id
            io.async {
                let b = DDC.get(t, vcp: 0x10)
                let v = DDC.get(t, vcp: 0x62)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let i = self.displays.firstIndex(where: { $0.id == id }) else { return }
                        if let b { self.displays[i].brightnessMax = b.max; self.displays[i].brightness = Double(b.current) * 100 / Double(b.max) }
                        if let v { self.displays[i].volumeMax = v.max; self.displays[i].volume = Double(v.current) * 100 / Double(v.max) }
                        if v != nil { self.displays[i].volumeSeen = true }
                        self.displays[i].volumeSupported = v != nil || self.displays[i].volumeSeen
                    }
                }
            }
            // Tanımlanmış monitörde şu anki giriş de okunur (parlaklık / sesten sonra, onları bekletmeden)
            if inputs.profile(for: d.key) != nil { readInput(id) { _ in } }
        }
    }

    func setBrightness(_ value: Double, for id: CGDirectDisplayID) {
        guard let i = displays.firstIndex(where: { $0.id == id }) else { return }
        displays[i].brightness = value
        send(displays[i], vcp: 0x10, percent: value, max: displays[i].brightnessMax)
    }

    func setVolume(_ value: Double, for id: CGDirectDisplayID) {
        guard let i = displays.firstIndex(where: { $0.id == id }) else { return }
        displays[i].volume = value
        send(displays[i], vcp: 0x62, percent: value, max: displays[i].volumeMax)
    }

    /// Kaydırıcı sürüklenirken komutlar birikmesin: her monitör/ayar için sadece son değer gönderilir
    private func send(_ d: Display, vcp: UInt8, percent: Double, max: Int) {
        guard let t = d.transport else { return }
        let raw = Int((percent / 100 * Double(max)).rounded())
        enqueue("\(d.id)-\(vcp)", Job(display: d.id, transport: t, vcp: vcp, source: DDCPacket.defaultSource, value: raw))
    }

    /// Girişi değiştir: kullanıcının seçtiği giriş için tek komut (yönteme göre 0x60 ya da LG'nin 0xF4'ü)
    func sendInput(_ cmd: InputMethod.Command, to id: CGDirectDisplayID) {
        guard let d = displays.first(where: { $0.id == id }), let t = d.transport else { return }
        enqueue("\(id)-input", Job(display: id, transport: t, vcp: cmd.vcp, source: cmd.source, value: Int(cmd.value)))
    }

    /// Şu anki girişi oku (0x60); okunursa `input` güncellenir, okunamazsa eskisi kalır
    func readInput(_ id: CGDirectDisplayID, completion: @escaping (Int?) -> Void) {
        guard let d = displays.first(where: { $0.id == id }), let t = d.transport else { completion(nil); return }
        let key = d.key
        io.async {
            let r = DDCOps.get(t, vcp: 0x60)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    var value: Int?
                    if case .value(let c, _) = r {
                        let p = self.inputs.profile(for: key)
                        value = (p?.method ?? .standard60).normalize(read: c & 0xFF, known: p?.inputs.map(\.value) ?? [])
                    }
                    if let value, let i = self.displays.firstIndex(where: { $0.id == id && $0.key == key }) {
                        self.displays[i].input = value
                    }
                    completion(value)
                }
            }
        }
    }

    /// Bilinen girişi elle güncelle (geçiş gönderildikten sonra)
    func noteInput(_ value: Int?, for id: CGDirectDisplayID) {
        guard let i = displays.firstIndex(where: { $0.id == id }) else { return }
        displays[i].input = value
    }

    private func enqueue(_ key: String, _ job: Job) {
        pending[key] = job
        guard !flushing else { return }
        flushing = true
        flush()
    }

    private func flush() {
        guard let (key, job) = pending.first else { flushing = false; return }
        pending[key] = nil
        io.async {
            _ = DDCOps.set(job.transport, vcp: job.vcp, value: job.value, source: job.source)
            usleep(30_000)
            DispatchQueue.main.async { MainActor.assumeIsolated { self.flush() } }
        }
    }
}

// MARK: - Menü çubuğu menüsündeki kaydırıcı satırı

final class MenuSliderView: NSView {
    private let slider: NSSlider
    private let onChange: (Double) -> Void

    init(symbol: String, value: Double, enabled: Bool, onChange: @escaping (Double) -> Void) {
        self.onChange = onChange
        slider = NSSlider(value: value, minValue: 0, maxValue: 100, target: nil, action: nil)
        super.init(frame: NSRect(x: 0, y: 0, width: 250, height: 26))
        let img = NSImageView(frame: NSRect(x: 18, y: 5, width: 16, height: 16))
        img.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        img.contentTintColor = .secondaryLabelColor
        addSubview(img)
        slider.frame = NSRect(x: 42, y: 3, width: 190, height: 20)
        slider.isContinuous = true
        slider.isEnabled = enabled
        slider.target = self
        slider.action = #selector(changed)
        addSubview(slider)
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func changed() { onChange(slider.doubleValue) }
}
