import AudioToolbox
import Combine
import CoreAudio
import CoreGraphics
import Foundation

// MARK: - Duyduğun çıkışın ses düzeyi
//
// Tek model: DeviceStore.current (gerçek cihaz; Missing'in birleşik cihazı ya da eqMac değil).
// - Cihazın yazılım sesi varsa (Core Audio ana / sanal ana ses + sessiz) o okunur ve yazılır;
//   dinleyicilerle klavye tuşları ve Denetim Merkezi anında izlenir.
// - Yoksa ve ses bir monitörden çıkıyorsa (HDMI / DisplayPort ya da adı uyan) ve DDC'li bir harici
//   monitörle eşlenebiliyorsa: o monitörün DDC sesi (Monitors'un durumu; panelin monitör kaydırıcısıyla aynı).
//   Sessiz = düzey hatırlanır, 0 yapılır, açınca geri gelir (VCP sessiz komutuna güvenilmez).
// - Hiçbiri değilse: yok (kaydırıcı gizli).

/// Core Audio yazılım sesi. Denemelerde sahtesi verilir.
protocol SystemVolumeBackend: AnyObject {
    /// Yazılabilir bir ses düzeyi var mı
    func hasVolume(_ id: AudioDeviceID) -> Bool
    /// 0…1
    func volume(_ id: AudioDeviceID) -> Double?
    func setVolume(_ value: Double, _ id: AudioDeviceID)
    /// nil: cihazın sessiz özelliği yok
    func muted(_ id: AudioDeviceID) -> Bool?
    /// false: cihazın yazılabilir sessiz özelliği yok
    @discardableResult func setMuted(_ on: Bool, _ id: AudioDeviceID) -> Bool
    /// Ses ya da sessiz değişince haber ver (ana kuyrukta). Dönen nesne bırakılınca dinleme biter.
    func observe(_ id: AudioDeviceID, _ changed: @escaping () -> Void) -> AnyObject?
}

/// Gerçek Core Audio yolu: önce sanal ana ses, yoksa ana öğe, yoksa 1. ve 2. kanal
final class CoreAudioVolume: SystemVolumeBackend {
    private static let virtualMain = kAudioHardwareServiceDeviceProperty_VirtualMainVolume
    private static let out = kAudioDevicePropertyScopeOutput

    private func addr(_ sel: AudioObjectPropertySelector, _ element: UInt32 = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: sel, mScope: Self.out, mElement: element)
    }

    private func settable(_ id: AudioDeviceID, _ a: AudioObjectPropertyAddress) -> Bool {
        var a = a
        guard AudioObjectHasProperty(id, &a) else { return false }
        var s: DarwinBoolean = false
        return AudioObjectIsPropertySettable(id, &a, &s) == noErr && s.boolValue
    }

    /// Ses düzeyinin yazıldığı adresler (boş: yazılım sesi yok)
    private func volumeAddresses(_ id: AudioDeviceID) -> [AudioObjectPropertyAddress] {
        let v = addr(Self.virtualMain)
        if settable(id, v) { return [v] }
        let m = addr(kAudioDevicePropertyVolumeScalar)
        if settable(id, m) { return [m] }
        let ch = [addr(kAudioDevicePropertyVolumeScalar, 1), addr(kAudioDevicePropertyVolumeScalar, 2)].filter { settable(id, $0) }
        return ch
    }

    func hasVolume(_ id: AudioDeviceID) -> Bool { !volumeAddresses(id).isEmpty }

    private func readFloat(_ id: AudioDeviceID, _ a: AudioObjectPropertyAddress) -> Float32? {
        var a = a
        var v: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &v) == noErr ? v : nil
    }

    func volume(_ id: AudioDeviceID) -> Double? {
        let values = volumeAddresses(id).compactMap { readFloat(id, $0) }
        guard !values.isEmpty else { return nil }
        return Double(values.reduce(0, +)) / Double(values.count)
    }

    func setVolume(_ value: Double, _ id: AudioDeviceID) {
        var v = Float32(min(max(value, 0), 1))
        for var a in volumeAddresses(id) {
            _ = AudioObjectSetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
        }
    }

    private var muteAddress: AudioObjectPropertyAddress { addr(kAudioDevicePropertyMute) }

    func muted(_ id: AudioDeviceID) -> Bool? {
        var a = muteAddress
        guard AudioObjectHasProperty(id, &a) else { return nil }
        var v: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &v) == noErr ? v != 0 : nil
    }

    func setMuted(_ on: Bool, _ id: AudioDeviceID) -> Bool {
        var a = muteAddress
        guard settable(id, a) else { return false }
        var v: UInt32 = on ? 1 : 0
        return AudioObjectSetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &v) == noErr
    }

    /// Dinleyiciler: nesne bırakılınca kaldırılır
    private final class Token {
        let id: AudioDeviceID
        var items: [(AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
        init(id: AudioDeviceID) { self.id = id }
        deinit {
            for (a, b) in items {
                var a = a
                AudioObjectRemovePropertyListenerBlock(id, &a, DispatchQueue.main, b)
            }
        }
    }

    func observe(_ id: AudioDeviceID, _ changed: @escaping () -> Void) -> AnyObject? {
        let token = Token(id: id)
        for a in volumeAddresses(id) + [muteAddress] {
            var a = a
            guard AudioObjectHasProperty(id, &a) else { continue }
            let block: AudioObjectPropertyListenerBlock = { _, _ in changed() }
            if AudioObjectAddPropertyListenerBlock(id, &a, DispatchQueue.main, block) == noErr { token.items.append((a, block)) }
        }
        return token
    }
}

// MARK: - Monitör sesini çıkışla eşleme

enum MonitorAudioMatch {
    static func isMonitorTransport(_ t: UInt32) -> Bool {
        t == kAudioDeviceTransportTypeHDMI || t == kAudioDeviceTransportTypeDisplayPort
    }

    private static func tokens(_ s: String) -> [String] {
        s.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).filter { $0.count >= 2 }
    }

    /// 0…1: aynı ad 1, biri ötekini içeriyorsa 0,8, ortak sözcükler oranında en çok 0,7
    static func score(_ a: String, _ b: String) -> Double {
        let ta = tokens(a), tb = tokens(b)
        guard !ta.isEmpty, !tb.isEmpty else { return 0 }
        let ja = ta.joined(), jb = tb.joined()
        if ja == jb { return 1 }
        if ja.contains(jb) || jb.contains(ja) { return 0.8 }
        let common = Set(ta).intersection(tb).count
        return 0.7 * Double(common) / Double(min(Set(ta).count, Set(tb).count))
    }

    /// Ses çıkışının sesini veren DDC'li monitör. `displays`: sesi gösterilen DDC'li monitörler.
    /// Ses bir monitörden çıkmıyorsa (HDMI / DisplayPort değil ve adı da uymuyorsa) ya da eşleşme yoksa nil.
    /// `otherExternals`: bağlı ama aday olmayan (DDC'siz ya da sesi okunamayan) harici ekran sayısı. Varsa ses
    /// onlardan birinden (ör. HDMI'lı TV) çıkıyor olabilir: tek aday da adıyla uymalı.
    static func match(deviceName: String, transport: UInt32, displays: [(id: CGDirectDisplayID, name: String)],
                      otherExternals: Int = 0) -> CGDirectDisplayID? {
        guard !displays.isEmpty else { return nil }
        let scored = displays.map { ($0.id, score(deviceName, $0.name)) }
        let best = scored.max { $0.1 < $1.1 }!
        let fromMonitor = isMonitorTransport(transport) || best.1 >= 0.5
        guard fromMonitor else { return nil }
        if displays.count == 1 && otherExternals == 0 { return displays[0].id }
        // Birden çok monitör: adı en çok uyan; hiçbiri uymuyorsa bilinmiyor
        guard best.1 > 0 else { return nil }
        // Eşit puanlı iki monitör: hangisi olduğu bilinmiyor
        if scored.filter({ $0.1 == best.1 }).count > 1 { return nil }
        return best.0
    }
}

// MARK: - DDC yazımlarını seyreltme

/// En çok `interval`de bir gönderir; arada gelenlerin yalnız sonuncusu, süre dolunca gider.
final class ThrottledSender {
    let interval: TimeInterval
    private let now: () -> TimeInterval
    private let after: (TimeInterval, @escaping () -> Void) -> Void
    private let send: (Double) -> Void
    private var lastSent = -Double.infinity
    private var pending: Double?
    private var scheduled = false

    init(interval: TimeInterval, now: @escaping () -> TimeInterval,
         after: @escaping (TimeInterval, @escaping () -> Void) -> Void, send: @escaping (Double) -> Void) {
        self.interval = interval
        self.now = now
        self.after = after
        self.send = send
    }

    func submit(_ value: Double) {
        pending = value
        guard !scheduled else { return }
        let wait = lastSent + interval - now()
        if wait <= 0 { flush(); return }
        scheduled = true
        after(wait) { [weak self] in
            self?.scheduled = false
            self?.flush()
        }
    }

    private func flush() {
        guard let v = pending else { return }
        pending = nil
        lastSent = now()
        send(v)
    }
}

// MARK: - Model

/// Modelin dünyayla bağı. Denemelerde sahte Core Audio, sahte monitörler ve sanal saat verilir.
struct VolumeEnvironment {
    var backend: SystemVolumeBackend
    var monitors: Monitors
    var now: () -> TimeInterval
    var after: (TimeInterval, @escaping () -> Void) -> Void
    /// Harici monitörler özelliği açık mı (kapalıyken DDC yolu kullanılmaz)
    var monitorsOn: () -> Bool
    /// "Ses tuşlarıyla monitör sesi" açık mı
    var keysOn: () -> Bool

    @MainActor static var system: VolumeEnvironment {
        VolumeEnvironment(
            backend: CoreAudioVolume(),
            monitors: .shared,
            now: { ProcessInfo.processInfo.systemUptime },
            after: { d, work in DispatchQueue.main.asyncAfter(deadline: .now() + d, execute: work) },
            monitorsOn: { FeatureID.monitors.isOn },
            keysOn: { FeatureID.monitorVolumeKeys.isOn })
    }
}

/// Klavyenin ses tuşlarından gelen komut
enum VolumeKeyAction: Equatable {
    case up(fine: Bool)
    case down(fine: Bool)
    case mute
}

@MainActor final class VolumeControl: ObservableObject {
    /// Denemelerde sahte model (gerçeği hiç kurulmaz)
    static var override: VolumeControl?
    private static var systemInstance: VolumeControl?
    static var shared: VolumeControl {
        if let o = override { return o }
        if let s = systemInstance { return s }
        let s = VolumeControl(env: .system)
        systemInstance = s
        return s
    }

    enum Source: Equatable {
        case none
        case software(AudioDeviceID)
        case monitor(CGDirectDisplayID)
    }

    /// Tuşla değişen adım: macOS gibi 16 adım, ⌥⇧ ile dörtte biri
    static let step = 100.0 / 16
    static let fineStep = step / 4
    /// DDC yazımları en çok bu sıklıkta
    static let ddcInterval: TimeInterval = 0.1

    @Published private(set) var source: Source = .none
    private(set) var device: AudioDevice?

    let env: VolumeEnvironment
    private var bag = Set<AnyCancellable>()
    private var listener: AnyObject?
    private var swLevel: Double = 0
    private var swMuted = false
    /// Sessiz özelliği olmayan cihazda kapatmadan önceki düzey
    private var swMemory: Double?
    /// Monitörü sessize alırken hatırlanan düzey (monitör başına)
    private var monitorMemory: [CGDirectDisplayID: Double] = [:]
    private var senders: [CGDirectDisplayID: ThrottledSender] = [:]
    private var readRequested = Set<CGDirectDisplayID>()
    private var started = false

    init(env: VolumeEnvironment) {
        self.env = env
    }

    /// Uygulamada: çıkış cihazını ve monitörleri izle
    func start() {
        guard !started else { return }
        started = true
        DeviceStore.shared.$current
            .receive(on: DispatchQueue.main)
            .sink { [weak self] dev in MainActor.assumeIsolated { self?.setDevice(dev) } }
            .store(in: &bag)
        observeMonitors()
        setDevice(DeviceStore.shared.current)
    }

    /// Monitör durumu değişince (liste, ses düzeyi) model de değişir
    func observeMonitors() {
        env.monitors.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.reevaluate() } }
            }
            .store(in: &bag)
    }

    func setDevice(_ dev: AudioDevice?) {
        guard dev != device else { reevaluate(); return }
        device = dev
        listener = nil
        source = .none
        readRequested.removeAll()   // çıkış değişti: okunamamış monitör sesi yeniden denenir
        reevaluate()
        if source == .none { retryRead(alreadyReading: false) }
    }

    /// Panel açıldı ya da çıkış değişti: monitörün sesi henüz hiç okunamadıysa bir kez daha oku (yoklama yok).
    /// `alreadyReading`: çağıran monitörleri zaten okuyor (yalnız işaret temizlenir).
    func retryRead(alreadyReading: Bool) {
        readRequested.removeAll()
        guard !alreadyReading, let dev = device, env.monitorsOn() else { return }
        let m = env.monitors
        switch source {
        case .monitor(let id):
            requestRead(id)
        case .none:
            // İlk okuma başarısızsa monitör aday sayılmaz (ses desteklenmiyor gibi görünür): monitörden çıkan
            // seste, sesi hiç okunamamış DDC'li bir monitör varsa bir kez daha oku
            guard !env.backend.hasVolume(dev.id), MonitorAudioMatch.isMonitorTransport(dev.transport),
                  m.displays.contains(where: { $0.ddc && !$0.volumeSeen }) else { return }
            m.refresh()
        case .software:
            return
        }
    }

    /// Kaynağı yeniden belirle (cihaz, monitör listesi ya da özellik değişince)
    func reevaluate() {
        let new = computeSource()
        if new != source {
            listener = nil
            source = new
            switch new {
            case .software(let id):
                listener = env.backend.observe(id) { [weak self] in MainActor.assumeIsolated { self?.readSoftware() } }
                readSoftware()
            case .monitor(let id):
                requestRead(id)
            case .none: break
            }
        }
        VolumeKeyGate.set(interceptsKeys)
    }

    private func computeSource() -> Source {
        guard let dev = device else { return .none }
        if env.backend.hasVolume(dev.id) { return .software(dev.id) }
        guard env.monitorsOn() else { return .none }
        let m = env.monitors
        let candidates = m.displays.filter { $0.ddc && m.showsVolume($0) }.map { (id: $0.id, name: $0.name) }
        return MonitorAudioMatch.match(deviceName: dev.name, transport: dev.transport, displays: candidates,
                                       otherExternals: m.displays.count - candidates.count).map { .monitor($0) } ?? .none
    }

    /// Monitörün sesi henüz okunmadıysa bir kez oku (yazma yok)
    private func requestRead(_ id: CGDirectDisplayID) {
        guard !readRequested.contains(id), let d = env.monitors.displays.first(where: { $0.id == id }), !d.volumeSeen else { return }
        readRequested.insert(id)
        env.monitors.refresh()
    }

    private func readSoftware() {
        guard case .software(let id) = source else { return }
        swLevel = (env.backend.volume(id) ?? 0) * 100
        if let m = env.backend.muted(id) { swMuted = m } else { swMuted = swMemory != nil && swLevel < 0.5 }
        objectWillChange.send()
    }

    // MARK: Okuma

    var isAvailable: Bool { source != .none }
    var isMonitor: Bool { if case .monitor = source { return true } else { return false } }
    /// Ses tuşları Missing'de mi
    var interceptsKeys: Bool { isMonitor && env.keysOn() }

    private var display: Monitors.Display? {
        guard case .monitor(let id) = source else { return nil }
        return env.monitors.displays.first { $0.id == id }
    }

    /// Sesi veren monitörün adı (monitör yolundaysa)
    var monitorName: String? { display?.name }

    /// 0…100
    var level: Double {
        switch source {
        case .none: return 0
        case .software: return swLevel
        case .monitor: return display?.volume ?? 0
        }
    }

    var muted: Bool {
        switch source {
        case .none: return false
        case .software: return swMuted
        case .monitor(let id): return monitorMemory[id] != nil && level < 0.5
        }
    }

    // MARK: Yazma

    func setLevel(_ value: Double) {
        let v = min(max(value, 0), 100)
        switch source {
        case .none: return
        case .software(let id):
            env.backend.setVolume(v / 100, id)
            swLevel = v
            if swMuted && v > 0 {
                if env.backend.setMuted(false, id) == false { swMemory = nil }
                swMuted = false
            }
            objectWillChange.send()
        case .monitor(let id):
            if v > 0 { monitorMemory[id] = nil }
            env.monitors.noteVolume(v, for: id)
            sender(id).submit(v)
        }
    }

    func toggleMute() {
        switch source {
        case .none: return
        case .software(let id):
            if env.backend.muted(id) != nil, env.backend.setMuted(!swMuted, id) {
                swMuted.toggle()
                objectWillChange.send()
                return
            }
            // Sessiz özelliği yok: düzeyi hatırla, 0 yap
            if swMuted {
                let back = swMemory ?? 50
                swMemory = nil
                swMuted = false
                env.backend.setVolume(back / 100, id)
                swLevel = back
            } else {
                swMemory = swLevel
                swMuted = true
                env.backend.setVolume(0, id)
                swLevel = 0
            }
            objectWillChange.send()
        case .monitor(let id):
            if muted {
                let back = monitorMemory.removeValue(forKey: id) ?? 50
                write(back, to: id)
            } else {
                monitorMemory[id] = level
                write(0, to: id)
            }
        }
    }

    private func write(_ v: Double, to id: CGDirectDisplayID) {
        env.monitors.noteVolume(v, for: id)
        sender(id).submit(v)
    }

    private func sender(_ id: CGDirectDisplayID) -> ThrottledSender {
        if let s = senders[id] { return s }
        let m = env.monitors
        let s = ThrottledSender(interval: Self.ddcInterval, now: env.now, after: env.after) { v in
            MainActor.assumeIsolated { m.setVolume(v, for: id) }
        }
        senders[id] = s
        return s
    }

    /// Tuşla bir adım: 16'lık ızgaraya oturur (52 → yukarı 56,25, aşağı 50)
    static func stepped(_ level: Double, up: Bool, fine: Bool) -> Double {
        let s = fine ? fineStep : step
        let n = up ? (level / s + 1e-6).rounded(.down) + 1 : (level / s - 1e-6).rounded(.up) - 1
        return min(max(n * s, 0), 100)
    }

    /// Ses tuşu (yalnız monitör yolunda). false: işlenmedi
    @discardableResult func handleKey(_ a: VolumeKeyAction) -> Bool {
        guard case .monitor(let id) = source else { return false }
        switch a {
        case .mute:
            toggleMute()
        case .up(let fine), .down(let fine):
            var base = level
            if muted { base = monitorMemory.removeValue(forKey: id) ?? base }
            let up: Bool = { if case .up = a { return true } else { return false } }()
            monitorMemory[id] = nil
            write(Self.stepped(base, up: up, fine: fine), to: id)
        }
        return true
    }
}
