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
        set {
            d.set(newValue, forKey: "monitors.menu")
            // Özellik kapanınca "kapalı sayılan" ekranların hepsi geri açılır
            if !newValue { Monitors.featureTurnedOff() }
        }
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
            var answered = false
            for i in 0..<(reply.count - 7) where reply[i] == 0x02 && reply[i + 2] == vcp {
                answered = true
                guard reply[i + 1] == 0 else { continue }
                let mx = Int(reply[i + 4]) << 8 | Int(reply[i + 5])
                let cur = Int(reply[i + 6]) << 8 | Int(reply[i + 7])
                if mx > 0 { return (cur, mx) }
            }
            // Boş yanıt: monitör isteği görmedi (bazı monitörler tek yazılan isteği yok sayar)
            if !answered { t.noteNoReply() }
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
                    out.append(.init(transport: IOAVTransport(s, model: "\(last.vendor):\(last.product)"), vendor: last.vendor, product: last.product,
                                     serial: last.serial, name: last.name))
                }
            }
        }
        return out
    }
}

/// Gerçek I2C yolu: IOAVServiceWriteI2C / ReadI2C. Okuma, var olan kod gibi 0 ofsetinden yapılır
/// (MonitorControl da 0 kullanır; m1ddc kaynak adresini verir).
///
/// Çift yazma: bazı monitörler (gerçek donanımda ölçüldü) tek yazılan paketi yok sayar, okuma
/// isteğine boş yanıt döner, yazma isteğini uygulamaz; aynı paket 50 ms arayla iki kez yazılınca ikisi de çalışır
/// (MonitorControl de varsayılan olarak iki kez yazar). Tek yazmayla çalışan monitörlerde davranış değişmesin diye
/// çift yazmaya ancak monitör bir okumaya boş yanıt verince geçilir ve Missing kapanana kadar o model için öyle kalır.
private final class IOAVTransport: DDCTransport {
    let svc: CFTypeRef
    /// Üretici:ürün. Çift yazma model başına hatırlanır: liste yeniden taranıp yol yeniden kurulunca ilk komut
    /// (okuma beklenmeden kaydırıcıya dokunulursa) yine iki kez yazılsın.
    private let model: String
    init(_ svc: CFTypeRef, model: String) { self.svc = svc; self.model = model }

    private static let lock = NSLock()
    private static var doubledModels: Set<String> = []

    func noteNoReply() { Self.lock.lock(); Self.doubledModels.insert(model); Self.lock.unlock() }

    func write(source: UInt8, _ packet: [UInt8]) -> Bool {
        guard let w = DDC.write, !packet.isEmpty else { return false }
        Self.lock.lock(); let twice = Self.doubledModels.contains(model); Self.lock.unlock()
        var p = packet
        var ok = false
        for i in 0..<(twice ? 2 : 1) {
            if i > 0 { usleep(50_000) }
            ok = p.withUnsafeMutableBytes { w(svc, DDC.chip, UInt32(source), $0.baseAddress!, UInt32($0.count)) } == kIOReturnSuccess
        }
        return ok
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

// MARK: - Ekranı "kapalı say" (park): özel CoreGraphics çağrısı
//
// Monitör Missing'le başka bir girişe geçince macOS onu hâlâ bağlı sanabilir; pencereler ve imleç orada kaybolur.
// "Kapalı say" açıksa ekran yazılımla devreden çıkarılır (kablo çıkarılmış gibi), Bu Mac'in girişine dönünce geri açılır.
//
// Çağrı: CGSConfigureDisplayEnabled(CGDisplayConfigRef, CGDirectDisplayID, bool) -> CGError, Begin / Complete
// DisplayConfiguration arasında. İmza açık kaynaklarla aynı (2026-12): displayplacer src/Header.h ve DisplayPlacer.c,
// iltekin/unplug Sources/main.swift, AlonX2/LightsOut DisplaysViewModel.swift, USBridge-Remote displaypower_darwin.go
// (dlsym ile, yoksa özellik yok). Bağlanırken hiçbir şeye bağımlı değil: dlsym ile çalışma anında bulunur.
//
// Kapsam bilerek seçildi, hiçbir zaman .permanently değil:
//  - Kapatma .forAppOnly: Apple'ın belgesine göre bu kapsamdaki ayarlar uygulama bitince geri alınır. Missing çökse ya da
//    zorla kapatılsa bile ekranın kendiliğinden dönme şansı en yüksek olan kapsam bu (özel bayrak için belgelenmiş
//    değil: kunkundi/crossdesk "uygulama kapsamlı geri alma bir paneli kapalı bırakabilir" diyor; bu yüzden açılışta
//    ayrıca geri açılır). Oturum kapanınca da zaten geri gelir.
//  - Açma .forSession: başka bir süreçten (çökmüş eski Missing) kalan kapatmayı da oturum düzeyinde ezer.
// Ayrıca: düzgün çıkışta, açılışta, son ekran kaybolunca ve özellik kapanınca hepsi geri açılır (Monitors).
enum DisplayParking {
    typealias ConfigureEnabledFn = @convention(c) (CGDisplayConfigRef?, CGDirectDisplayID, Bool) -> Int32

    /// CoreGraphics (SkyLight'tan yeniden dışa açılan) ad; yoksa SkyLight'taki adı
    static let configureEnabled: ConfigureEnabledFn? = {
        if let p = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGSConfigureDisplayEnabled") {   // RTLD_DEFAULT
            return unsafeBitCast(p, to: ConfigureEnabledFn.self)
        }
        if let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
           let p = dlsym(h, "SLSConfigureDisplayEnabled") {
            return unsafeBitCast(p, to: ConfigureEnabledFn.self)
        }
        return nil
    }()

    static var available: Bool { configureEnabled != nil }

    /// Yapılandırmanın adımları (denemelerde sahteleri verilir; gerçekleri yalnız `real`)
    struct Calls {
        var begin: () -> CGDisplayConfigRef?
        var configure: (CGDisplayConfigRef, CGDirectDisplayID, Bool) -> Int32
        var complete: (CGDisplayConfigRef, CGConfigureOption) -> CGError
        var cancel: (CGDisplayConfigRef) -> Void
    }

    /// Akış: Begin; özel çağrı hata verirse Cancel (Complete'ten önce bırakılan yapılandırma); yoksa Complete ve
    /// sonucu. Complete'ten sonra yapılandırma geçersizdir (SDK başlığı): hiçbir durumda ardından Cancel çağrılmaz.
    static func apply(_ id: CGDirectDisplayID, _ on: Bool, _ c: Calls) -> Bool {
        guard let config = c.begin() else { return false }
        guard c.configure(config, id, on) == 0 else { c.cancel(config); return false }
        return c.complete(config, on ? .forSession : .forAppOnly) == .success
    }

    /// GERÇEK EKRAN AYARI: tek yer. Denemeler bunu asla çağırmaz (MonitorEnvironment.setDisplayEnabled sahtesi).
    static var real: Calls? {
        guard let f = configureEnabled else { return nil }
        return Calls(
            begin: { var ref: CGDisplayConfigRef?; return CGBeginDisplayConfiguration(&ref) == .success ? ref : nil },
            configure: { f($0, $1, $2) },
            complete: { CGCompleteDisplayConfiguration($0, $1) },
            cancel: { CGCancelDisplayConfiguration($0) })
    }

    static func setEnabled(_ id: CGDirectDisplayID, _ on: Bool) -> Bool {
        guard let calls = real else { return false }
        return apply(id, on, calls)
    }

    /// Bağlı ekranlar ve durumları (dahili dahil). Kapak kapalıyken dahili ekran etkin değildir.
    static func onlineDisplays() -> [DisplayInfo] {
        var n: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &n) == .success, n > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(n))
        guard CGGetOnlineDisplayList(n, &ids, &n) == .success else { return [] }
        return ids.prefix(Int(n)).map {
            DisplayInfo(id: $0, builtin: CGDisplayIsBuiltin($0) != 0, active: CGDisplayIsActive($0) != 0,
                        asleep: CGDisplayIsAsleep($0) != 0, mirrorCopy: CGDisplayMirrorsDisplay($0) != kCGNullDirectDisplay)
        }
    }
}

/// Bağlı bir ekranın durumu
struct DisplayInfo: Equatable {
    let id: CGDirectDisplayID
    let builtin: Bool
    /// Çizilebilir (uyanık ve açık)
    let active: Bool
    /// Uyuyor (bağlı, uyanınca döner)
    let asleep: Bool
    /// Başka bir ekranın aynası
    let mirrorCopy: Bool
}

/// Ekran sistemi olayları (gerçekte bildirimler, denemelerde elle)
enum MonitorSystemEvent { case screensChanged, wake }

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
    /// "Kapalı say" bu Mac'te var mı (özel çağrı bulundu mu)
    var canPark: () -> Bool = { false }
    /// Ekranı aç / kapat (kapalı sayılan ekran macOS'a çıkarılmış görünür). Yalnız ana iş parçacığında, sırayla.
    var setDisplayEnabled: (CGDirectDisplayID, Bool) -> Bool = { _, _ in false }
    /// Bağlı ekranlar (dahili dahil) ve durumları
    var onlineDisplays: () -> [DisplayInfo] = { [] }
    /// Ekran değişikliği ve uyanma olaylarına abone ol
    var observe: (@escaping (MonitorSystemEvent) -> Void) -> Void = { _ in }
    /// Geçici kapatmanın onayı: verilen ekranların her birinde küçük panel (nil: kapat)
    var showParkConfirm: ([CGDirectDisplayID], Monitors) -> Void = { _, _ in }
    var hideParkConfirm: () -> Void = {}
    /// Kapalı sayılan ekran varken çökme bekçisi çalışsın (true) / gerekmiyor (false)
    var crashGuard: (Bool) -> Void = { _ in }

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
            after: { delay, work in DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work) },
            canPark: { DDC.available && DisplayParking.available },
            setDisplayEnabled: { DisplayParking.setEnabled($0, $1) },
            onlineDisplays: { DisplayParking.onlineDisplays() },
            observe: { handler in
                NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                       object: nil, queue: .main) { _ in handler(.screensChanged) }
                NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification,
                                                                  object: nil, queue: .main) { _ in handler(.wake) }
            },
            showParkConfirm: { ids, monitors in MainActor.assumeIsolated { ParkConfirmPanels.shared.show(on: ids, monitors: monitors) } },
            hideParkConfirm: { MainActor.assumeIsolated { ParkConfirmPanels.shared.hide() } },
            crashGuard: { on in MainActor.assumeIsolated { if on { MissingGuard.need(.displays) } else { MissingGuard.release(.displays) } } })
    }
}

/// Kapalı sayılan bir monitör. UserDefaults'ta saklanır ("monitors.parked"): yeniden açılışta geri açılsın diye.
/// Kimlik ekran kimliğidir (aynı iki monitör karışmasın); MonitorKey yalnız kimlik değişince yeniden bulmak için.
struct ParkedMonitor: Codable, Equatable, Identifiable {
    var displayID: CGDirectDisplayID
    var key: MonitorKey
    var name: String
    /// Geçilen giriş (panelde vurgulanır)
    var input: Int?
    var parkedAt: Date
    /// Kapatıldığında aynı monitör kimliğiyle bağlı başka ekranlar (seri numarasız ikizler karışmasın)
    var othersAtPark: [CGDirectDisplayID] = []
    /// Kapatıldıktan sonra DDC servisi hâlâ listedeydi (sonradan kaybolursa monitör çıkarılmış sayılır; seri numarası gerekir)
    var serviceSeen = false
    /// Kendiliğinden geri açılan ekranın yeniden kapatılma sayısı ve zamanı (döngü olmasın)
    var autoReparks = 0
    var lastAutoRepark: Date?
    /// Açılması istendi (Geri getir, anahtar kapandı…): görününce kayıt silinir, asla yeniden kapatılmaz
    var wantsOn = false
    /// Görününce Bu Mac'in girişine de geçirilsin (Geri getir)
    var returnToMac = false

    var id: CGDirectDisplayID { displayID }

    init(displayID: CGDirectDisplayID, key: MonitorKey, name: String, input: Int?, parkedAt: Date) {
        self.displayID = displayID; self.key = key; self.name = name; self.input = input; self.parkedAt = parkedAt
    }

    private enum K: String, CodingKey {
        case displayID, key, name, input, parkedAt, othersAtPark, serviceSeen, autoReparks, lastAutoRepark, wantsOn, returnToMac
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        displayID = try c.decode(CGDirectDisplayID.self, forKey: .displayID)
        key = try c.decode(MonitorKey.self, forKey: .key)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        input = try? c.decodeIfPresent(Int.self, forKey: .input)
        parkedAt = (try? c.decodeIfPresent(Date.self, forKey: .parkedAt)) ?? Date(timeIntervalSince1970: 0)
        othersAtPark = (try? c.decodeIfPresent([CGDirectDisplayID].self, forKey: .othersAtPark)) ?? []
        serviceSeen = (try? c.decodeIfPresent(Bool.self, forKey: .serviceSeen)) ?? false
        autoReparks = (try? c.decodeIfPresent(Int.self, forKey: .autoReparks)) ?? 0
        lastAutoRepark = try? c.decodeIfPresent(Date.self, forKey: .lastAutoRepark)
        wantsOn = (try? c.decodeIfPresent(Bool.self, forKey: .wantsOn)) ?? false
        returnToMac = (try? c.decodeIfPresent(Bool.self, forKey: .returnToMac)) ?? false
    }
}

/// Kapalı sayılanların kaydı
enum ParkedStore {
    static let key = "monitors.parked"

    static func load(_ d: UserDefaults) -> [ParkedMonitor] {
        guard let data = d.data(forKey: key),
              let list = try? JSONDecoder().decode([Failable<ParkedMonitor>].self, from: data) else { return [] }
        return list.compactMap(\.value)
    }

    static func save(_ list: [ParkedMonitor], _ d: UserDefaults) {
        if list.isEmpty { d.removeObject(forKey: key); return }
        if let data = try? JSONEncoder().encode(list) { d.set(data, forKey: key) }
    }
}

/// Kullanıcının "Kalsın" diyerek görünür olduğunu onayladığı ekranlar ("monitors.trustedDisplays").
/// Seri numarası varsa monitör kimliğiyle, yoksa ekran kimliğiyle eşlenir.
struct TrustedDisplay: Codable, Equatable {
    var key: MonitorKey
    var displayID: CGDirectDisplayID

    func matches(_ k: MonitorKey, _ id: CGDirectDisplayID) -> Bool { k == key && (key.serial != 0 || id == displayID) }

    static let defaultsKey = "monitors.trustedDisplays"
    static func load(_ d: UserDefaults) -> [TrustedDisplay] {
        guard let data = d.data(forKey: defaultsKey),
              let list = try? JSONDecoder().decode([Failable<TrustedDisplay>].self, from: data) else { return [] }
        return list.compactMap(\.value)
    }
    static func save(_ list: [TrustedDisplay], _ d: UserDefaults) {
        if list.isEmpty { d.removeObject(forKey: defaultsKey); return }
        if let data = try? JSONEncoder().encode(list) { d.set(data, forKey: defaultsKey) }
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
        /// Monitörün şu an gösterdiği giriş, monitörden okunmuş (0x60). Okunamazsa nil: bilinmiyor.
        /// (Bu Mac'in girişi başka bir şey: profildeki macInput.)
        var input: Int?
        /// Bizim gönderdiğimiz geçişten sonra varsayılan giriş; bir sonraki başarılı okumaya kadar geçici
        var provisionalInput: Int?
        var ddc: Bool { transport != nil }
        /// Panelde vurgulanan: geçici değer varsa o, yoksa okunan
        var currentInput: Int? { provisionalInput ?? input }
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
        self.defaults = store.defaults
        inputs = MonitorInputsModel(store: store, after: environment.after)
        parked = ParkedStore.load(store.defaults)
        trusted = TrustedDisplay.load(store.defaults)
        if !parked.isEmpty { environment.crashGuard(true) }
        inputs.monitors = self
        inputsChanged = inputs.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        if environment.isSystem { Monitors.live = self }
        environment.observe { [weak self] e in MainActor.assumeIsolated { self?.systemEvent(e) } }
    }

    var ddcAvailable: Bool { environment.available() }

    // MARK: Kapalı say (park)
    //
    // Kimlik ekran kimliğidir (CGDirectDisplayID): aynı modelden iki seri numarasız monitör karışmaz. MonitorKey yalnız
    // kimlik değişince (yeniden takma) ekranı yeniden bulmak için kullanılır.
    // Ekran ayarı çağrıları ana iş parçacığında, sırayla, en çok biri aynı anda; her biri bir sonraki tura bırakılır
    // (önce görünen durum çizilsin, bildirim işleyicisinin içinde ekran yeniden yapılandırılmasın).
    // Kayıt yalnız açma başarılı olunca ya da ekran yeniden görününce silinir.

    /// Gerçek ortamdaki örnek (özellik kapanınca ona haber verilir); denemelerde nil kalır
    private static weak var live: Monitors?
    private let defaults: UserDefaults

    /// Kapalı sayılan monitörler (macOS'un listesinde yoklar; Missing'de görünürler)
    @Published private(set) var parked: [ParkedMonitor] = []

    enum ParkNote: Equatable {
        /// "Geri getir" sürüyor
        case returning
        /// Ekran süresinde geri gelmedi ya da açılamadı (bir sonraki fırsatta yeniden denenir)
        case didNotReturn
    }
    @Published private(set) var parkNotes: [CGDirectDisplayID: ParkNote] = [:]

    /// Kapalı sayılmadı: panel satırında kısa süre görünür, neden ipucunda
    enum ParkRefusal: Equatable {
        case unavailable, featureOff, switchOff, builtin, flowRunning, alreadyParked, confirmPending, lastDisplay, stillOnMac, failed,
             notUnique
    }
    @Published private(set) var refusals: [CGDirectDisplayID: ParkRefusal] = [:]
    var refusalShownFor: TimeInterval = 6

    /// Geçici kapatma: kalan ekranların hiçbiri güvenilir değil, kullanıcıya soruluyor
    struct PendingConfirm: Equatable {
        let displayID: CGDirectDisplayID
        let name: String
        /// Onay panelinin gösterildiği ekranlar
        let shownOn: [CGDirectDisplayID]
        var remaining: Int
        let token: UUID
    }
    @Published private(set) var pendingConfirm: PendingConfirm?
    var confirmSeconds = 15

    /// Missing'in her ekrana en son gönderdiği giriş (güven kuralı için)
    private(set) var lastSentInput: [CGDirectDisplayID: Int] = [:]

    /// "Kalsın" denen ekranlar (görünür olduğu bilinir)
    private(set) var trusted: [TrustedDisplay] = []

    /// Geri açılan ekranın listede görünmesi için en çok bu kadar beklenir (bu aralıkla bakılır)
    var comebackTimeout: TimeInterval = 6
    var comebackPoll: TimeInterval = 0.5
    /// Kapatılan ekran bu sürede listeden düşmezse kapatma olmamış sayılır, kayıt silinir
    var parkConfirmTimeout: TimeInterval = 6
    /// Uyanınca ekranların yerleşmesi için beklenir
    var wakeSettle: TimeInterval = 3
    /// Kendiliğinden geri açılan ekran en çok bu kadar kez, en az bu aralıkla yeniden kapatılır
    var autoReparkCap = 2
    var autoReparkMinInterval: TimeInterval = 120
    var now: () -> Date = Date.init
    /// "Harici monitörler" özelliği açık mı (denemelerde değiştirilir)
    var featureOn: () -> Bool = { MonitorSettings.showInMenu }

    /// Kapatıldıktan sonra listeden düştüğü görüldü (kendiliğinden geri gelişi buna göre anlaşılır)
    private var seenGone: Set<CGDirectDisplayID> = []
    /// Uzlaştırma sürüyor (aynı ekran için ikinci kez başlamasın)
    private var reconciling: Set<CGDirectDisplayID> = []

    /// Bu Mac'te kapalı say kullanılabilir mi
    var canPark: Bool { environment.canPark() && ddcAvailable }

    /// Ayarlar ve panel: kapalı sayılanlar hariç monitörler
    var shownDisplays: [Display] { displays.filter { d in !parked.contains { $0.displayID == d.id } } }

    func isParked(_ id: CGDirectDisplayID) -> Bool { parked.contains { $0.displayID == id } }
    func parkNote(_ id: CGDirectDisplayID) -> ParkNote? { parkNotes[id] }
    func refusal(_ id: CGDirectDisplayID) -> ParkRefusal? { refusals[id] }

    private func screenKey(_ s: MonitorEnvironment.Screen) -> MonitorKey {
        MonitorKey(vendor: s.vendor, product: s.product, serial: s.serial)
    }

    /// present: kaydın ekranı açık görünüyor (kendi kimliğiyle ya da tek ve kesin aday olarak);
    /// unresolved: aynı monitör kimliğiyle başka bir ekran var ama bu kayda ait olduğu kesin değil.
    private enum Presence { case present(MonitorEnvironment.Screen), absent, unresolved }

    /// DDC servisi bu monitör kimliğine uyuyor mu (refresh'teki eşleştirmeyle aynı gevşek kural)
    private func serviceMatches(_ s: MonitorEnvironment.Service, _ k: MonitorKey) -> Bool {
        s.vendor == k.vendor && s.product == k.product && (k.serial == 0 || s.serial == 0 || s.serial == k.serial)
    }

    /// Kayıttaki ekran listede mi. Kendi kimliğiyle görünüyorsa kesin. Kimlik yoksa aynı monitör kimliğiyle gelen ekran
    /// yalnız kimlik tekse bu kayıt sayılır: seri numarası var, tek aday, aynı kimlikte başka kayıt ya da ikinci servis yok.
    private func presence(_ p: ParkedMonitor, in screens: [MonitorEnvironment.Screen]) -> Presence {
        if let s = screens.first(where: { $0.id == p.displayID }) { return .present(s) }
        let others = Set(parked.map(\.displayID)).subtracting([p.displayID])
        let same = screens.filter { screenKey($0) == p.key && !others.contains($0.id) }
        guard !same.isEmpty else { return .absent }
        let unique = p.key.serial != 0 && same.count == 1 && p.othersAtPark.isEmpty
            && !parked.contains { $0.key == p.key && $0.displayID != p.displayID }
            && environment.services().filter { serviceMatches($0, p.key) }.count <= 1
        return unique ? .present(same[0]) : .unresolved
    }

    /// Hedefin kimliği tek mi: aynı monitör kimliğiyle başka bağlı ekran, ikinci DDC servisi ya da başka kayıt yoksa.
    /// Aynı modelden iki monitör ayırt edilemez: kapatılmaz.
    func identityUnique(_ d: Display) -> Bool {
        environment.screens().filter { screenKey($0) == d.key }.count <= 1
            && environment.services().filter { serviceMatches($0, d.key) }.count <= 1
            && !parked.contains { $0.key == d.key && $0.displayID != d.id }
    }

    private func setParked(_ list: [ParkedMonitor]) {
        let had = !parked.isEmpty
        parked = list
        ParkedStore.save(parked, defaults)
        // Çökerse ekranları bekçi süreç geri açar (yalnız kayıt varken çalışır)
        if had != !parked.isEmpty { environment.crashGuard(!parked.isEmpty) }
        let ids = Set(parked.map(\.displayID))
        retryCounts = retryCounts.filter { ids.contains($0.key) }
        pollState = pollState.filter { ids.contains($0.key) }
        ensureParkPolling()
    }

    private func updateRecord(_ id: CGDirectDisplayID, _ change: (inout ParkedMonitor) -> Void) {
        guard let i = parked.firstIndex(where: { $0.displayID == id }) else { return }
        change(&parked[i])
        ParkedStore.save(parked, defaults)
    }

    /// Kayıt silinir (yalnız açma başarılı olduysa ya da ekran görünüyorsa çağrılır)
    private func dropRecord(_ id: CGDirectDisplayID) {
        setParked(parked.filter { $0.displayID != id })
        parkNotes[id] = nil
        seenGone.remove(id)
        if pendingConfirm?.displayID == id { closeConfirm() }
    }

    // MARK: Sıralı ekran çağrıları

    private var ops: [(id: CGDirectDisplayID, on: Bool, done: [(Bool) -> Void])] = []
    private var opRunning = false
    /// Açma isteği kuyrukta olan ekranlar (aynısı iki kez kuyruğa girmez; ikinci isteğin sonucu bekleyeni de alır)
    private var enableQueued: Set<CGDirectDisplayID> = []

    private func displayOp(_ id: CGDirectDisplayID, on: Bool, _ done: @escaping (Bool) -> Void) {
        if on, enableQueued.contains(id), let i = ops.firstIndex(where: { $0.id == id && $0.on }) {
            ops[i].done.append(done)
            return
        }
        if on { enableQueued.insert(id) }
        ops.append((id, on, [done]))
        pumpOps()
    }

    private func pumpOps() {
        guard !opRunning, !ops.isEmpty else { return }
        opRunning = true
        environment.after(0) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                let op = self.ops.removeFirst()
                let ok = self.environment.setDisplayEnabled(op.id, op.on)
                if op.on { self.enableQueued.remove(op.id) }
                self.opRunning = false
                op.done.forEach { $0(ok) }
                self.pumpOps()
            }
        }
    }

    // MARK: Kapatma

    private func remainingActive(excluding id: CGDirectDisplayID) -> [DisplayInfo] {
        let parkedIDs = Set(parked.map(\.displayID))
        return environment.onlineDisplays().filter { $0.id != id && $0.active && !$0.mirrorCopy && !parkedIDs.contains($0.id) }
    }

    /// Kapatmadan önceki denetimler. Yalnızca hepsi geçerse kapatılır.
    func parkRefusal(_ d: Display) -> ParkRefusal? {
        if !canPark { return .unavailable }
        if !featureOn() { return .featureOff }
        guard let p = inputs.profile(for: d.key), p.parkOnOtherInput, p.macInput != nil else { return .switchOff }
        if environment.onlineDisplays().first(where: { $0.id == d.id })?.builtin == true { return .builtin }
        if inputs.flow(for: d.key) != nil { return .flowRunning }
        if isParked(d.id) { return .alreadyParked }
        if pendingConfirm != nil { return .confirmPending }
        if !identityUnique(d) { return .notUnique }
        // Kalacak başka etkin, ayna olmayan ekran yoksa (Mac mini, kapağı kapalı dizüstü) kapatılmaz
        if remainingActive(excluding: d.id).isEmpty { return .lastDisplay }
        return nil
    }

    /// Seçim anında görülen ret (model çağırır)
    func noteRefusal(_ id: CGDirectDisplayID, _ r: ParkRefusal) { refuse(id, r) }

    private func refuse(_ id: CGDirectDisplayID, _ r: ParkRefusal) {
        refusals[id] = r
        environment.after(refusalShownFor) { [weak self] in
            MainActor.assumeIsolated { if self?.refusals[id] == r { self?.refusals[id] = nil } }
        }
    }

    /// Kalan ekranlardan biri görünür mü: açık dahili ekran; kendi girişi taze okunup Bu Mac'in girişi çıkan harici;
    /// ya da kullanıcının daha önce "Kalsın" dediği ekran. Hiçbiri değilse kapatma geçici olur ve sorulur.
    private func evaluateTrust(excluding id: CGDirectDisplayID, _ done: @escaping (Bool) -> Void) {
        let remaining = remainingActive(excluding: id)
        if remaining.contains(where: { $0.builtin }) { done(true); return }
        let screens = environment.screens()
        // Onaylanmış ekranlar: girişi okunabiliyorsa ve bilinen giriş Bu Mac'inki değilse sayılmaz
        let confirmed = remaining.filter { r in
            screens.first(where: { $0.id == r.id }).map { s in trusted.contains { $0.matches(screenKey(s), r.id) } } ?? false
        }
        var confirmedChecks: [(CGDirectDisplayID, Int)] = []
        for r in confirmed {
            guard let d = displays.first(where: { $0.id == r.id }), d.ddc, let mac = inputs.macInput(for: d) else { done(true); return }
            confirmedChecks.append((d.id, mac))
        }
        let candidates: [(CGDirectDisplayID, Int, Bool)] = confirmedChecks.map { ($0.0, $0.1, true) } + remaining.compactMap { r in
            guard !confirmed.contains(where: { $0.id == r.id }), let d = displays.first(where: { $0.id == r.id }), d.ddc,
                  let mac = inputs.macInput(for: d) else { return nil }
            return (d.id, mac, false)
        }
        func next(_ i: Int) {
            guard i < candidates.count else { done(false); return }
            let (cid, mac, wasConfirmed) = candidates[i]
            if wasConfirmed {
                // Onaylanmış ekran güvenini yalnız şunlarla yitirir: Missing onu en son Bu Mac dışı bir girişe geçirdi,
                // ya da arka arkaya iki taze okuma aynı Bu Mac dışı değeri verdi. Tek tuhaf okuma güveni bozmaz.
                let sentAway = lastSentInput[cid].map { $0 != mac } ?? false
                readInput(cid, fresh: true) { [weak self] v1 in
                    if v1 == mac { done(true); return }
                    if sentAway { next(i + 1); return }
                    guard let self, let v1 else { done(true); return }
                    self.readInput(cid, fresh: true) { v2 in
                        if v2 == v1 { next(i + 1) } else { done(true) }
                    }
                }
                return
            }
            readInput(cid, fresh: true) { v in
                if v == mac { done(true) } else { next(i + 1) }
            }
        }
        next(0)
    }

    /// Panelden başka girişe geçildi ve okuma yapıldı: monitör hâlâ Bu Mac'in girişindeyse (geçiş olmadı) kapatılmaz;
    /// okunamadıysa kapatılır (çoğu monitör başka cihazı gösterirken yanıt vermez).
    func parkAfterSwitch(id: CGDirectDisplayID, target: Int, read: Int?, quiet: Bool = false, carry: ParkedMonitor? = nil) {
        guard let d = displays.first(where: { $0.id == id }),
              environment.screens().contains(where: { $0.id == id }) else { return }   // macOS zaten çıkardı
        if let read, read == inputs.macInput(for: d) {
            if !quiet { refuse(id, .stillOnMac) }
            return
        }
        if let r = parkRefusal(d) {
            if !quiet { refuse(id, r) }
            return
        }
        evaluateTrust(excluding: id) { [weak self] trusted in
            guard let self, let d = self.displays.first(where: { $0.id == id }) else { return }
            if let r = self.parkRefusal(d) {      // okurken durum değişmiş olabilir
                if !quiet { self.refuse(id, r) }
                return
            }
            self.park(d, input: read ?? target, provisional: !trusted, carry: carry)
        }
    }

    /// Kaydı önce yaz, sonra kapat: arada çökerse açılış yine geri açar
    private func park(_ d: Display, input: Int?, provisional: Bool, carry: ParkedMonitor?) {
        var rec = ParkedMonitor(displayID: d.id, key: d.key, name: d.name, input: input, parkedAt: now())
        rec.othersAtPark = environment.screens().filter { screenKey($0) == d.key && $0.id != d.id }.map(\.id)
        if let carry { rec.autoReparks = carry.autoReparks; rec.lastAutoRepark = carry.lastAutoRepark }
        setParked(parked.filter { $0.displayID != d.id } + [rec])
        seenGone.remove(d.id)
        parkNotes[d.id] = nil
        refusals[d.id] = nil
        let shownOn = remainingActive(excluding: d.id).map(\.id)
        let id = d.id, at = rec.parkedAt
        if provisional { startConfirm(rec, on: shownOn) }
        displayOp(id, on: false) { [weak self] ok in
            guard let self else { return }
            guard ok else {
                if self.parked.contains(where: { $0.displayID == id && $0.parkedAt == at }) { self.dropRecord(id) }
                self.refuse(id, .failed)
                return
            }
            // Kapatma gerçekten oldu mu: ekran süresinde listeden düşmezse (açık göründüğü için) kayıt silinir
            self.environment.after(self.parkConfirmTimeout) { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, let p = self.parked.first(where: { $0.displayID == id && $0.parkedAt == at }),
                          !p.wantsOn, !self.seenGone.contains(id) else { return }
                    if case .present = self.presence(p, in: self.environment.screens()) {
                        self.dropRecord(id)
                    } else {
                        self.noteGone(p)
                    }
                }
            }
        }
    }

    /// Listeden düştü: DDC servisi hâlâ duruyor mu (sonradan kaybolursa monitör çıkarılmış demektir; seri numarası gerekir)
    private func noteGone(_ p: ParkedMonitor) {
        seenGone.insert(p.displayID)
        if p.key.serial != 0, !p.serviceSeen, hasService(p.key) { updateRecord(p.displayID) { $0.serviceSeen = true } }
    }

    private func hasService(_ key: MonitorKey) -> Bool {
        environment.services().contains { $0.vendor == key.vendor && $0.product == key.product && $0.serial == key.serial }
    }

    // MARK: Onay (geçici kapatma)

    private func startConfirm(_ rec: ParkedMonitor, on ids: [CGDirectDisplayID]) {
        let token = UUID()
        pendingConfirm = PendingConfirm(displayID: rec.displayID, name: rec.name, shownOn: ids, remaining: confirmSeconds, token: token)
        environment.showParkConfirm(ids, self)
        confirmTick(token)
    }

    private func confirmTick(_ token: UUID) {
        environment.after(1) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, var c = self.pendingConfirm, c.token == token else { return }
                c.remaining -= 1
                self.pendingConfirm = c
                if c.remaining <= 0 { self.undoPark() } else { self.confirmTick(token) }
            }
        }
    }

    private func closeConfirm() {
        guard pendingConfirm != nil else { return }
        pendingConfirm = nil
        environment.hideParkConfirm()
    }

    /// "Kalsın": kapalı kalır; tıklanan ekran bundan sonra görünür sayılır
    func keepParked(clickedOn screenID: CGDirectDisplayID?) {
        guard pendingConfirm != nil else { return }
        closeConfirm()
        guard let screenID, let s = environment.screens().first(where: { $0.id == screenID }) else { return }
        let t = TrustedDisplay(key: screenKey(s), displayID: screenID)
        guard !trusted.contains(where: { $0.matches(t.key, t.displayID) }) else { return }
        trusted.append(t)
        TrustedDisplay.save(trusted, defaults)
    }

    /// "Geri al" ya da 15 sn içinde yanıt yok: ekran yeniden açılır (giriş değiştirilmez)
    func undoPark() {
        guard let c = pendingConfirm else { return }
        closeConfirm()
        unpark(id: c.displayID)
    }

    /// Profil unutulunca o monitörün "Kalsın"ları da unutulur
    func forgetTrust(_ key: MonitorKey) {
        trusted.removeAll { $0.key == key }
        TrustedDisplay.save(trusted, defaults)
    }

    // MARK: Geri açma

    /// Ekranı geri aç (DDC'ye dokunmadan). Açma başarısızsa kayıt kalır, "Geri gelmedi" görünür, sonra yeniden denenir.
    func unpark(id: CGDirectDisplayID) {
        guard isParked(id) else { return }
        updateRecord(id) { $0.wantsOn = true }
        if pendingConfirm?.displayID == id { closeConfirm() }
        displayOp(id, on: true) { [weak self] ok in
            guard let self, let p = self.parked.first(where: { $0.displayID == id }) else { return }
            if ok {
                if p.returnToMac { self.watchReturn(id, waited: 0) } else { self.dropRecord(id) }
            } else {
                self.parkNotes[id] = .didNotReturn      // her durumda: "Geri getir" yeniden tıklanabilir
                self.scheduleTimedRetry(id)
            }
        }
    }

    /// Bu monitörün (MonitorKey) tüm kayıtları: anahtar kapandı, profil unutuldu
    func unpark(key: MonitorKey) {
        for p in parked where p.key == key { unpark(id: p.displayID) }
    }

    /// Hepsini geri aç (özellik kapandı, kullanılabilir ekran kalmadı)
    func unparkAll() {
        closeConfirm()
        for p in parked { unpark(id: p.displayID) }
    }

    /// "Geri getir" (ya da kapalıyken Bu Mac'in girişi seçildi): önce durumu göster, sonra ekranı aç, listede görünmesini
    /// bekle, DDC'yi yeniden tara, sonra Bu Mac'in girişine geçir. DDC geçiremese de ekran açık kalır. Geç gelse de
    /// dönüş tamamlanır; dönen ekran bu yüzden yeniden kapatılmaz.
    func bringBack(_ id: CGDirectDisplayID) {
        guard isParked(id), parkNotes[id] != .returning else { return }
        updateRecord(id) { $0.wantsOn = true; $0.returnToMac = true }
        if pendingConfirm?.displayID == id { closeConfirm() }
        parkNotes[id] = .returning
        retryCounts[id] = 0          // tıklama yeni bir deneme dizisi başlatır
        displayOp(id, on: true) { [weak self] ok in
            guard let self, self.isParked(id) else { return }
            if ok {
                self.watchReturn(id, waited: 0)
            } else {
                self.parkNotes[id] = .didNotReturn
                self.scheduleTimedRetry(id)
            }
        }
    }

    private func watchReturn(_ id: CGDirectDisplayID, waited: TimeInterval) {
        guard let p = parked.first(where: { $0.displayID == id }) else { return }
        if case .present(let s) = presence(p, in: environment.screens()) {
            finishReturn(p, screen: s)
            return
        }
        guard waited < comebackTimeout else {
            parkNotes[id] = .didNotReturn      // kayıt istekle kalır: görününce dönüş tamamlanır
            return
        }
        parkNotes[id] = .returning
        environment.after(comebackPoll) { [weak self] in
            MainActor.assumeIsolated { self?.watchReturn(id, waited: waited + (self?.comebackPoll ?? 1)) }
        }
    }

    private func finishReturn(_ p: ParkedMonitor, screen: MonitorEnvironment.Screen) {
        dropRecord(p.displayID)
        guard p.returnToMac else { return }
        refresh(readValues: true, rescan: true)
        if let d = displays.first(where: { $0.id == screen.id }), d.ddc, inputs.macInput(for: d) != nil {
            inputs.returnToMac(d)
        }
    }

    /// Açılması istenen ama henüz açılamamış kayıtlar: yeniden dene (panel açıldı, ekran değişti, uyandı)
    private func retryPending() {
        for p in parked where p.wantsOn && parkNotes[p.displayID] != .returning && !enableQueued.contains(p.displayID) {
            retryEnable(p)
        }
    }

    /// Açmadan önce bak: ekran zaten görünüyor ya da bağlıysa çağrı yapılmaz (açık ekranı açmak hata verir)
    private func retryEnable(_ p: ParkedMonitor) {
        if case .present(let s) = presence(p, in: environment.screens()) { finishReturn(p, screen: s); return }
        if environment.onlineDisplays().contains(where: { $0.id == p.displayID }) {
            if p.returnToMac { watchReturn(p.displayID, waited: 0) } else { dropRecord(p.displayID) }
            return
        }
        unpark(id: p.displayID)
    }

    // MARK: Zamanlı yeniden deneme

    /// Açma başarısız olduğunda: 3 sn'de bir, bir dizide en çok 10 kez; sonra yalnız olaylarla. "Geri getir" diziyi sıfırlar.
    var timedRetryInterval: TimeInterval = 3
    var timedRetryLimit = 10
    private var retryCounts: [CGDirectDisplayID: Int] = [:]
    private var retryArmed: Set<CGDirectDisplayID> = []

    private func scheduleTimedRetry(_ id: CGDirectDisplayID) {
        guard isParked(id), !retryArmed.contains(id), retryCounts[id, default: 0] < timedRetryLimit else { return }
        retryArmed.insert(id)
        environment.after(timedRetryInterval) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.retryArmed.remove(id)
                guard let p = self.parked.first(where: { $0.displayID == id }), p.wantsOn,
                      self.parkNotes[id] == .didNotReturn, !self.enableQueued.contains(id) else { return }
                self.retryCounts[id, default: 0] += 1
                self.retryEnable(p)
            }
        }
    }

    // MARK: Kapalıyken giriş yoklaması

    /// Kapalı sayılan monitör kendi düğmesiyle Bu Mac'e döndürülürse: servisi listede ve tekse 4 sn'de bir 0x60 okunur;
    /// arka arkaya iki kez Bu Mac'in girişi okunursa ekran yalnızca açılır (giriş komutu yok). 5 kez üst üste
    /// okunamayan monitör artık yoklanmaz.
    var parkPollInterval: TimeInterval = 4
    var parkPollFailLimit = 5
    private struct PollState { var macHits = 0; var failures = 0; var inFlight = false }
    private var pollState: [CGDirectDisplayID: PollState] = [:]
    private var parkPollArmed = false

    private func pollTransport(_ p: ParkedMonitor) -> DDCTransport? {
        guard !p.wantsOn, pendingConfirm?.displayID != p.displayID, pollState[p.displayID]?.failures ?? 0 < parkPollFailLimit,
              inputs.profile(for: p.key)?.macInput != nil else { return nil }
        let matching = environment.services().filter { serviceMatches($0, p.key) }
        return matching.count == 1 ? matching[0].transport : nil
    }

    private func ensureParkPolling() {
        // Yoklanacak kayıt yoksa (hepsi açılmak isteniyor ya da 5 kez okunamadı) zamanlayıcı kurulmaz
        guard !parkPollArmed, parked.contains(where: { !$0.wantsOn && (pollState[$0.displayID]?.failures ?? 0) < parkPollFailLimit })
        else { return }
        parkPollArmed = true
        environment.after(parkPollInterval) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.parkPollArmed = false
                self.parkPollTick()
                self.ensureParkPolling()
            }
        }
    }

    private func parkPollTick() {
        for p in parked {
            let id = p.displayID
            guard pollState[id]?.inFlight != true, let t = pollTransport(p) else { continue }
            pollState[id, default: PollState()].inFlight = true
            let key = p.key
            io.async {
                let r = DDCOps.get(t, vcp: 0x60)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self.parkPollResult(id, key: key, r) }
                }
            }
        }
    }

    private func parkPollResult(_ id: CGDirectDisplayID, key: MonitorKey, _ r: VCPRead) {
        guard var st = pollState[id], let p = parked.first(where: { $0.displayID == id }), p.key == key else {
            pollState[id] = nil
            return
        }
        st.inFlight = false
        let prof = inputs.profile(for: key)
        if case .value(let c, _) = r {
            st.failures = 0
            let v = (prof?.method ?? .standard60).normalize(read: c & 0xFF, known: prof?.inputs.map(\.value) ?? [])
            st.macHits = (v == prof?.macInput) ? st.macHits + 1 : 0
        } else {
            st.failures += 1
            st.macHits = 0
        }
        pollState[id] = st
        guard st.macHits >= 2, !p.wantsOn, pendingConfirm?.displayID != id else { return }
        // Kullanıcı monitörü kendi düğmesiyle Bu Mac'e döndürdü: yalnızca ekranı aç
        updateRecord(id) { $0.returnToMac = false }
        pollState[id] = nil
        if let cur = parked.first(where: { $0.displayID == id }) { retryEnable(cur) }
    }

    // MARK: Sistem olayları

    private var eventScheduled = false
    private var wakePending = false

    /// Ekran değişti ya da Mac uyandı. Bildirimin içinde ekran ayarlanmaz: bir sonraki tura bırakılır, birleştirilir.
    func systemEvent(_ e: MonitorSystemEvent) {
        guard !parked.isEmpty else { return }
        if e == .wake { wakePending = true }
        guard !eventScheduled else { return }
        eventScheduled = true
        environment.after(0) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.eventScheduled = false
                self.processEvents()
            }
        }
    }

    /// Kullanılabilir ekran kaldı mı: kapalı sayılanlar ve aynalar dışında bağlı, açık ya da uyuyan bir ekran.
    /// Uyuyan ekran sayılır (boşta ekran uykusu kapatmayı bozmasın); kapağı kapalı dahili ekran ve çıkarılan kablo sayılmaz.
    private var noUsableDisplay: Bool {
        let parkedIDs = Set(parked.map(\.displayID))
        return !environment.onlineDisplays().contains { !parkedIDs.contains($0.id) && !$0.mirrorCopy && ($0.active || $0.asleep) }
    }

    private func processEvents() {
        guard !parked.isEmpty else { return }
        if noUsableDisplay { unparkAll(); return }
        checkParked()
        retryPending()
        if wakePending {
            wakePending = false
            environment.after(wakeSettle) { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, !self.parked.isEmpty else { return }
                    if self.noUsableDisplay { self.unparkAll(); return }
                    self.checkParked()
                    self.retryPending()
                }
            }
        }
    }

    /// Kapalı sayılanlara bak: listeden düşenler işaretlenir; servisi kaybolanlar açılmaya çalışılır (çıkarılmış);
    /// açılması istenmiş olan görününce dönüş tamamlanır; kendiliğinden geri gelen (uyanma, macOS) uzlaştırılır.
    private func checkParked() {
        let screens = environment.screens()
        for p in parked {
            switch presence(p, in: screens) {
            case .unresolved:
                // Aynı modelden başka bir monitör bağlandı ya da kimlik değişti ve kesin değil: tahmin edilmez.
                // Kayıttaki ekran açılır (giriş değiştirilmez); kayıt yalnız açma başarılı olunca silinir.
                if !p.wantsOn || parkNotes[p.displayID] == .didNotReturn { unpark(id: p.displayID) }
            case .absent:
                if !seenGone.contains(p.displayID) { noteGone(p) }
                if let cur = parked.first(where: { $0.displayID == p.displayID }), cur.serviceSeen, !cur.wantsOn,
                   !hasService(cur.key) {
                    unpark(id: cur.displayID)      // monitör çıkarılmış: açma başarılı olursa kayıt silinir
                }
            case .present(let s):
                if p.wantsOn { finishReturn(p, screen: s); continue }     // geç de gelse dönüş tamamlanır
                guard seenGone.contains(p.displayID), pendingConfirm?.displayID != p.displayID else { continue }
                reconcile(p, screen: s)
            }
        }
    }

    /// Kendiliğinden geri açıldı. Monitör hâlâ başka bir girişi gösteriyorsa (okunan Bu Mac değil) bir kez daha kapatılır,
    /// en az belli aralıkla ve sınırlı sayıda; Bu Mac'in girişindeyse ya da okunamıyorsa kayıt silinir, ekran açık kalır.
    private func reconcile(_ p: ParkedMonitor, screen: MonitorEnvironment.Screen) {
        let oldID = p.displayID, id = screen.id
        guard !reconciling.contains(oldID) else { return }
        reconciling.insert(oldID)
        seenGone.remove(oldID)
        refresh(readValues: false, rescan: true)
        guard let d = displays.first(where: { $0.id == id }), d.ddc else {
            reconciling.remove(oldID)
            dropRecord(oldID)
            return
        }
        readInput(id, fresh: true) { [weak self] read in
            guard let self else { return }
            self.reconciling.remove(oldID)
            guard let cur = self.parked.first(where: { $0.displayID == oldID }), !cur.wantsOn else { return }
            let mac = self.inputs.macInput(for: d)
            let t = self.now()
            let allowed = cur.autoReparks < self.autoReparkCap
                && (cur.lastAutoRepark.map { t.timeIntervalSince($0) >= self.autoReparkMinInterval } ?? true)
            self.dropRecord(oldID)       // ekran görünüyor
            guard let read, read != mac, allowed else { return }
            var carry = cur
            carry.autoReparks += 1
            carry.lastAutoRepark = t
            self.parkAfterSwitch(id: id, target: read, read: read, quiet: true, carry: carry)
        }
    }

    /// Özellik kapandı (MonitorSettings): çalışan örnek varsa o açar, yoksa kayıttan
    nonisolated static func featureTurnedOff() {
        if Thread.isMainThread {
            MainActor.assumeIsolated { releaseAllForFeatureOff() }
        } else {
            DispatchQueue.main.async { MainActor.assumeIsolated { releaseAllForFeatureOff() } }
        }
    }

    private static func releaseAllForFeatureOff() {
        if let m = Monitors.live { m.unparkAll() } else { _ = releaseParked(environment: .system, defaults: .standard) }
    }

    /// Çıkışta ve açılışta: kayıtta ne varsa geri aç (önceki çalışma çöktüyse ya da zorla kapatıldıysa). Açılamayanın
    /// kaydı kalır (bir sonraki fırsatta yeniden denenir). Kayıt boşsa hiçbir ekran çağrısı yapılmaz. Açılanları döndürür.
    @discardableResult
    nonisolated static func releaseParked(environment: MonitorEnvironment, defaults: UserDefaults) -> [CGDirectDisplayID] {
        let list = ParkedStore.load(defaults)
        guard !list.isEmpty else { return [] }
        var kept: [ParkedMonitor] = []
        var opened: [CGDirectDisplayID] = []
        let online = Set(environment.onlineDisplays().map(\.id))
        for p in list {
            if online.contains(p.displayID) { continue }      // zaten açık: çağrı yok (açık ekranı açmak hata verir)
            if environment.setDisplayEnabled(p.displayID, true) {
                opened.append(p.displayID)
            } else {
                var k = p
                k.wantsOn = true          // sonra yeniden denenir; görününce silinir
                k.returnToMac = false
                kept.append(k)
            }
        }
        ParkedStore.save(kept, defaults)
        return opened
    }
    /// Monitör listesini yenile; değerleri arka planda oku.
    /// rescan: donanım listesi baştan taranır (açılışta, ekran değişince). Menü açılırken monitörler
    /// aynıysa tarama atlanır, sadece güncel parlaklık / ses okunur.
    func refresh(readValues: Bool = true, rescan: Bool = false) {
        if !parked.isEmpty, !eventScheduled { environment.after(0) { [weak self] in MainActor.assumeIsolated { self?.retryPending() } } }
        let externals = environment.screens()
        if !rescan, !displays.isEmpty, Set(externals.map(\.id)) == Set(displays.map(\.id)) {
            if readValues { readAll(displays) }
            return
        }
        var services = environment.services()
        let allServices = services
        let parkedKeys = Set(parked.map(\.key))
        var list: [Display] = []
        for s in externals {
            let v = s.vendor, p = s.product, sn = s.serial
            var idx = services.firstIndex { $0.vendor == v && $0.product == p && (sn == 0 || $0.serial == 0 || $0.serial == sn) }
            // Aynı kimlikte kapalı sayılan monitör varsa: servisler ve ekranlar birebir eşleşmedikçe DDC verilmez
            // (kapalı monitörün servisi listede kalır; komutlar yanlış monitöre gitmesin)
            let k = MonitorKey(vendor: v, product: p, serial: sn)
            if parkedKeys.contains(k),
               externals.filter({ screenKey($0) == k }).count != allServices.filter({ serviceMatches($0, k) }).count {
                idx = nil
            }
            // Tek harici monitör: eşleştirmeye gerek yok (kapalı sayılan varken değil: kalan servis onun olabilir)
            if idx == nil, services.count == 1, parked.isEmpty { idx = 0 }
            let transport = idx.map { services.remove(at: $0).transport }
            var disp = Display(id: s.id, name: s.name, key: MonitorKey(vendor: v, product: p, serial: sn), transport: transport)
            if let old = displays.first(where: { $0.id == s.id }) {
                disp.brightness = old.brightness; disp.volume = old.volume
                disp.brightnessMax = old.brightnessMax; disp.volumeMax = old.volumeMax
                disp.volumeSupported = old.volumeSupported
                disp.volumeSeen = old.volumeSeen
                if old.key == disp.key { disp.input = old.input; disp.provisionalInput = old.provisionalInput }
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
            if inputs.profile(for: d.key) != nil { readInput(id) { _ in } }     // en çok 2 sn'de bir
        }
    }

    func setBrightness(_ value: Double, for id: CGDirectDisplayID) {
        guard let i = displays.firstIndex(where: { $0.id == id }) else { return }
        displays[i].brightness = value
        send(displays[i], vcp: 0x10, percent: value, max: displays[i].brightnessMax)
    }

    /// Ses kaydırıcısı görünsün mü (Ayarlar ve panel aynı kuralı kullanır). Profilde seçim yoksa ya da "otomatik"se:
    /// monitör sesi bir kez okunabildiyse (ya da henüz okunmadıysa). Bazı monitörler okumayı yanıtlamaz ama yazmayı
    /// uygular: kullanıcı "Hep göster" diyebilir.
    func showsVolume(_ d: Display) -> Bool {
        guard d.ddc else { return false }
        let cur = displays.first { $0.id == d.id } ?? d
        switch inputs.profile(for: d.key)?.volume ?? .auto {
        case .auto: return cur.volumeSupported
        case .show: return true
        case .hide: return false
        }
    }

    func setVolume(_ value: Double, for id: CGDirectDisplayID) {
        guard let i = displays.firstIndex(where: { $0.id == id }) else { return }
        displays[i].volume = value
        send(displays[i], vcp: 0x62, percent: value, max: displays[i].volumeMax)
    }

    /// Yalnız gösterilen düzeyi güncelle, monitöre yazma (ses düzeyi modeli yazımları kendisi seyreltir)
    func noteVolume(_ value: Double, for id: CGDirectDisplayID) {
        guard let i = displays.firstIndex(where: { $0.id == id }) else { return }
        displays[i].volume = value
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

    /// Giriş okumaları arasında en az bu kadar beklenir (monitör başına; arka plan yenilemeleri için)
    var minInputReadInterval: TimeInterval = 2
    private var inputReadAt: [CGDirectDisplayID: Date] = [:]
    private var inputWaiters: [CGDirectDisplayID: [(Int?) -> Void]] = [:]

    /// Şu anki girişi oku (0x60, ana iş parçacığı dışında). Aynı anda istenen okumalar birleşir.
    /// fresh: false ise son okuma 2 sn'den yeniyse yeniden okunmaz, son okunan döner.
    /// Okunursa `input` güncellenir ve geçici değer silinir; okunamazsa `input` nil olur (bilinmiyor).
    func readInput(_ id: CGDirectDisplayID, fresh: Bool = false, completion: @escaping (Int?) -> Void) {
        guard let d = displays.first(where: { $0.id == id }), let t = d.transport else { completion(nil); return }
        if inputWaiters[id] != nil { inputWaiters[id]!.append(completion); return }
        if !fresh, let at = inputReadAt[id], Date().timeIntervalSince(at) < minInputReadInterval {
            completion(d.input); return
        }
        inputWaiters[id] = [completion]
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
                    self.inputReadAt[id] = Date()
                    if let i = self.displays.firstIndex(where: { $0.id == id && $0.key == key }) {
                        self.displays[i].input = value
                        if value != nil { self.displays[i].provisionalInput = nil }
                    }
                    let waiters = self.inputWaiters.removeValue(forKey: id) ?? []
                    waiters.forEach { $0(value) }
                }
            }
        }
    }

    /// Tanımlı monitörlerin girişini yenile (2 sn'den sık değil)
    func refreshInputs() {
        for d in displays where d.ddc && inputs.profile(for: d.key) != nil { readInput(d.id) { _ in } }
    }

    /// Geçiş gönderildi: monitör muhtemelen bu girişte, ama okununcaya kadar geçici
    func noteInput(_ value: Int?, for id: CGDirectDisplayID) {
        lastSentInput[id] = value
        guard let i = displays.firstIndex(where: { $0.id == id }) else { return }
        displays[i].provisionalInput = value
    }

    /// Tanımlarken okunan değer gerçek bir okumadır
    func recordInputRead(_ value: Int?, for id: CGDirectDisplayID) {
        guard let i = displays.firstIndex(where: { $0.id == id }) else { return }
        displays[i].input = value
        displays[i].provisionalInput = nil
        inputReadAt[id] = Date()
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
