import AppKit
import os

// MARK: - ⌥ + tekerlekle yakınlaştır
//
// Farenin tekerleği ⌥ basılıyken (başka değiştirici yok) çevrilince, işaretçinin altındaki pencere
// Google Chrome'unsa ya da Missing'in Dosyalar penceresiyse trackpad'deki iki parmak kıstırması yapılır.
// - Chrome: sentezlenmiş kıstırma hareketi (NSEventTypeGesture + kIOHIDEventTypeZoom, başladı / sürüyor / bitti).
// - Dosyalar: olay üretilmez; işaretçinin altındaki görünümün kıstırma yolu (magnify(with:)) doğrudan çağrılır.
// Başka her yerde, trackpad'de ve Magic Mouse'ta ⌥ + kaydırma bugünkü gibi davranır. En ufak şüphede olay geçer.
//
// Olay alanları (belgelenmemiş CGEventField numaraları; fare yardımcılarının kullandığı yol, Mac Mouse Fix
// TouchSimulator): 55 = olay türü (29 = NSEventTypeGesture), 110 = hareketin HID türü (8 = kIOHIDEventTypeZoom,
// Apple IOHIDFamily IOHIDEventTypes.h), 113 = büyütme miktarı, 132 = faz (IOHIDEventPhaseBits: 1 başladı,
// 2 sürüyor, 4 bitti). Denemede AppKit'in kendisi (NSEvent(cgEvent:)) bunları .magnify olarak çözer.

enum OptionZoomSettings {
    static let key = "optionZoom.enabled"
    /// Özellikler'deki anahtar (varsayılan açık)
    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

/// Sentezlenen kıstırma olayı
enum ZoomGestureEvent {
    enum Phase: Int64 { case began = 1, changed = 2, ended = 4 }

    static let gestureType: UInt32 = 29        // NSEventTypeGesture
    static let typeField: UInt32 = 55          // kCGSEventTypeField
    static let hidTypeField: UInt32 = 110      // kCGEventGestureHIDType
    static let zoomValueField: UInt32 = 113    // kCGEventGestureZoomValue
    static let phaseField: UInt32 = 132        // kCGEventGesturePhase
    static let hidZoom: Int64 = 8              // kIOHIDEventTypeZoom

    static func field(_ raw: UInt32) -> CGEventField { unsafeBitCast(raw, to: CGEventField.self) }

    /// Olayı kurar (göndermez)
    static func make(_ phase: Phase, magnification: Double, at p: CGPoint) -> CGEvent? {
        guard let e = CGEvent(source: nil) else { return nil }
        e.location = p
        e.setIntegerValueField(field(typeField), value: Int64(gestureType))
        e.setIntegerValueField(field(hidTypeField), value: hidZoom)
        e.setDoubleValueField(field(zoomValueField), value: magnification)
        e.setIntegerValueField(field(phaseField), value: phase.rawValue)
        e.setIntegerValueField(.eventSourceUserData, value: OptionZoom.syntheticTag)
        return e
    }
}

/// Kıstırmanın hedefi
enum ZoomTarget: Equatable {
    case chrome(pid_t)
    case files
}

/// Başladı → sürüyor… → bitti (kısa bir aradan sonra, ⌥ bırakılınca, hedef değişince ya da özellik kapanınca).
/// Her yoldan "bitti" gelir; "başladı" askıda kalmaz. Saat ve zamanlayıcı denemelerde sahtedir.
final class ZoomGestureMachine: @unchecked Sendable {
    typealias Sink = (ZoomTarget, ZoomGestureEvent.Phase, Double, CGPoint) -> Void
    static let idleEnd: TimeInterval = 0.15

    private let lock = NSLock()
    private let sink: Sink
    private let schedule: (TimeInterval, @escaping () -> Void) -> Void
    private var target: ZoomTarget?
    private var point = CGPoint.zero
    private var generation = 0

    init(sink: @escaping Sink, schedule: @escaping (TimeInterval, @escaping () -> Void) -> Void) {
        self.sink = sink
        self.schedule = schedule
    }

    var activeTarget: ZoomTarget? { lock.lock(); defer { lock.unlock() }; return target }

    /// Bir tekerlek adımı
    func tick(_ t: ZoomTarget, magnification m: Double, at p: CGPoint) {
        lock.lock()
        if let cur = target, cur != t { sink(cur, .ended, 0, point); target = nil }
        if target == nil {
            target = t
            sink(t, .began, 0, p)
        }
        point = p
        sink(t, .changed, m, p)
        generation += 1
        let g = generation
        lock.unlock()
        schedule(Self.idleEnd) { [weak self] in self?.end(ifGeneration: g) }
    }

    private func end(ifGeneration g: Int) {
        lock.lock(); defer { lock.unlock() }
        guard g == generation, let t = target else { return }
        target = nil
        sink(t, .ended, 0, point)
    }

    /// ⌥ bırakıldı, özellik kapandı ya da hedef artık geçerli değil
    func end() {
        lock.lock(); defer { lock.unlock() }
        guard let t = target else { return }
        generation += 1
        target = nil
        sink(t, .ended, 0, point)
    }
}

/// Saf kararlar (denemeler bunları sahtelerle sınar)
enum OptionZoomDecision: Equatable {
    case pass
    case chrome(pid_t)
    /// Missing'in kendi penceresi: yakalayıcı dokunmaz, uygulama içindeki dinleyici karar verir
    case own

    static let chromeIDs: Set<String> = ["com.google.Chrome", "com.google.Chrome.beta",
                                         "com.google.Chrome.dev", "com.google.Chrome.canary"]

    /// Yalnız ⌥ (Fn sayılmaz)
    static func optionOnly(_ f: CGEventFlags) -> Bool {
        f.intersection([.maskAlternate, .maskShift, .maskCommand, .maskControl]) == .maskAlternate
    }

    /// Gerçek tekerlek: faz yok (trackpad ve Magic Mouse faz taşır), dikey adım var, bizim üretmediğimiz
    static func isWheel(phase: Int64, momentum: Int64, scrollCount: Int64, vertical: Double, tag: Int64) -> Bool {
        phase == 0 && momentum == 0 && scrollCount == 0 && vertical != 0
            && tag != OptionZoom.syntheticTag && tag != mouseSyntheticTag
    }

    /// Yakalayıcıdaki karar. owner: işaretçinin altındaki pencerenin süreci (yalnız gerekirse sorulur)
    static func decide(featureOn: Bool, flags: CGEventFlags, isWheel: Bool, chromePIDs: Set<pid_t>, ownPID: pid_t,
                       owner: () -> pid_t?) -> OptionZoomDecision {
        guard featureOn, optionOnly(flags), isWheel else { return .pass }
        guard let pid = owner() else { return .pass }
        if pid == ownPID { return .own }
        return chromePIDs.contains(pid) ? .chrome(pid) : .pass
    }

    /// Mouse motoru açıkken: Dosyalar'a giden ⌥ + tekerlek olduğu gibi geçsin (motor hızlandırmasın / yumuşatmasın)
    static func engineShouldPass(featureOn: Bool, flags: CGEventFlags, isWheel: Bool, targetPID: pid_t, ownPID: pid_t,
                                 window: Int, filesWindows: Set<Int>) -> Bool {
        guard featureOn, optionOnly(flags), isWheel, targetPID == ownPID else { return false }
        return window == 0 || filesWindows.contains(window)
    }

    /// Bir tekerlek adımının büyütmesi: çentik başına %12, fiziksel yukarı = yakınlaştır
    static func magnification(lines: Double, inverted: Bool) -> Double {
        let up = inverted ? -lines : lines
        return min(max(up * 0.12, -0.5), 0.5)
    }
}

/// Yakalayıcı iş parçacığının okuduğu durum (ana iş parçacığı günceller)
struct OptionZoomState {
    var on = false
    var chromePIDs: Set<pid_t> = []
    var filesWindows: Set<Int> = []
}

enum OptionZoom {
    static let syntheticTag: Int64 = 0x4D49_535A_4F4F_4D31
    static let ownPID = ProcessInfo.processInfo.processIdentifier
    static let state = OSAllocatedUnfairLock(initialState: OptionZoomState())

    /// Chrome'a gönderilen hareketler (gerçekte HID'e gönderilir; denemede değiştirilir)
    nonisolated(unsafe) static var post: (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) }
    /// İşaretçinin altındaki pencerenin süreci (gerçekte pencere listesi; denemede sahte)
    nonisolated(unsafe) static var ownerAt: (CGPoint, CGEvent) -> pid_t? = { p, e in WindowUnderPointer.owner(at: p, event: e) }

    static let machine = ZoomGestureMachine(
        sink: { _, phase, m, p in if let e = ZoomGestureEvent.make(phase, magnification: m, at: p) { OptionZoom.post(e) } },
        schedule: { d, w in DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + d, execute: w) })

    /// Kaydırma yakalayıcısını açıp kapayan kapı: yalnız ⌥ tek başına basılıyken ve Chrome açıkken açık
    static let control = ZoomTapControl(
        modifiers: { CGEventSource.flagsState(.combinedSessionState) },
        schedule: { d, w in DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + d, execute: w) },
        endGesture: { OptionZoom.machine.end() })

    private static let negative = OSAllocatedUnfairLock(initialState: (at: TimeInterval(-10), p: CGPoint.zero))

    /// Yakalayıcı iş parçacığı: kaydırma olayı. true: yutulur. Ana iş parçacığını hiç beklemez.
    static func handleScroll(_ e: CGEvent) -> Bool {
        let s = state.withLock { $0 }
        guard s.on, OptionZoomDecision.optionOnly(e.flags) else { return false }
        let wheel = OptionZoomDecision.isWheel(
            phase: e.getIntegerValueField(.scrollWheelEventScrollPhase),
            momentum: e.getIntegerValueField(.scrollWheelEventMomentumPhase),
            scrollCount: e.getIntegerValueField(.scrollWheelEventScrollCount),
            vertical: e.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
                + Double(e.getIntegerValueField(.scrollWheelEventDeltaAxis1)),
            tag: e.getIntegerValueField(.eventSourceUserData))
        guard wheel, !s.chromePIDs.isEmpty else { return false }
        let p = e.location
        let d = OptionZoomDecision.decide(featureOn: true, flags: e.flags, isWheel: true, chromePIDs: s.chromePIDs, ownPID: ownPID) {
            // Süren hareketin hedefi korunur; yakın zamanda "değil" denen yer yeniden sorulmaz
            if case .chrome(let pid)? = machine.activeTarget { return pid }
            let now = ProcessInfo.processInfo.systemUptime
            let n = negative.withLock { $0 }
            if now - n.at < 0.4, abs(n.p.x - p.x) < 4, abs(n.p.y - p.y) < 4 { return nil }
            let o = ownerAt(p, e)
            if o == nil || !s.chromePIDs.contains(o!) { negative.withLock { $0 = (now, p) } }
            return o
        }
        guard case .chrome(let pid) = d else { return false }
        var lines = e.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
        if lines == 0 { lines = Double(e.getIntegerValueField(.scrollWheelEventDeltaAxis1)) }
        let inverted = NSEvent(cgEvent: e)?.isDirectionInvertedFromDevice ?? false
        machine.tick(.chrome(pid), magnification: OptionZoomDecision.magnification(lines: lines, inverted: inverted), at: p)
        return true
    }

    /// Yakalayıcı iş parçacığı: değiştirici tuşlar değişti. ⌥ bırakıldıysa hareket biter. Olayı hiç yutmaz.
    static func flagsChanged(_ f: CGEventFlags) {
        if !OptionZoomDecision.optionOnly(f), machine.activeTarget != nil { machine.end() }   // önce hareket biter
        control.flags(f)                                                                      // sonra yakalayıcı kapanır
    }

    /// Mouse motoru (kendi iş parçacığında): Dosyalar'a giden ⌥ + tekerleğe dokunma
    static func engineShouldPass(_ e: CGEvent) -> Bool {
        let s = state.withLock { $0 }
        guard s.on else { return false }
        let wheel = OptionZoomDecision.isWheel(
            phase: e.getIntegerValueField(.scrollWheelEventScrollPhase),
            momentum: e.getIntegerValueField(.scrollWheelEventMomentumPhase),
            scrollCount: e.getIntegerValueField(.scrollWheelEventScrollCount),
            vertical: e.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
                + Double(e.getIntegerValueField(.scrollWheelEventDeltaAxis1)),
            tag: e.getIntegerValueField(.eventSourceUserData))
        return OptionZoomDecision.engineShouldPass(
            featureOn: true, flags: e.flags, isWheel: wheel,
            targetPID: pid_t(e.getIntegerValueField(.eventTargetUnixProcessID)), ownPID: ownPID,
            window: Int(e.getIntegerValueField(.mouseEventWindowUnderMousePointer)), filesWindows: s.filesWindows)
    }
}

/// İşaretçinin altındaki pencerenin süreci. Önce olaydaki pencere numarası (tek pencere sorgusu),
/// yoksa ekrandaki pencereler önden arkaya. Yalnız bir hareketin ilk adımında çağrılır.
enum WindowUnderPointer {
    static func owner(at p: CGPoint, event: CGEvent) -> pid_t? {
        let wid = event.getIntegerValueField(.mouseEventWindowUnderMousePointer)
        if wid > 0, let pid = owner(ofWindow: CGWindowID(wid)) { return pid }
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return nil }
        for w in list {
            let layer = w[kCGWindowLayer as String] as? Int ?? 0
            let alpha = w[kCGWindowAlpha as String] as? Double ?? 1
            guard layer >= 0, layer < 500, alpha > 0.01,
                  let b = w[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: b), r.contains(p) else { continue }
            return (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value
        }
        return nil
    }

    private static func owner(ofWindow id: CGWindowID) -> pid_t? {
        let arr = [UnsafeRawPointer(bitPattern: UInt(id))] as CFArray
        guard let d = (CGWindowListCreateDescriptionFromArray(arr) as? [[String: Any]])?.first else { return nil }
        return (d[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value
    }
}

// MARK: - Kaydırma yakalayıcısının aç / kapa kapısı

/// Yakalayıcının tutamağı (gerçekte CGEvent.tapEnable; denemede sahte)
protocol ZoomTapHandle: AnyObject {
    func setEnabled(_ on: Bool)
}

/// Sıradan kaydırma bu özellik için hiçbir şey ödemesin: kaydırma yakalayıcısı yalnız özellik açık, Chrome açık
/// ve ⌥ tek başına basılıyken açıktır. ⌥ bırakılınca önce hareket biter, sonra yakalayıcı kapanır. Değiştirici
/// olayı kaçarsa (uyku, güvenli giriş) açıkken yarım saniyede bir tuş durumu yeniden okunur.
final class ZoomTapControl: @unchecked Sendable {
    static let watchInterval: TimeInterval = 0.5

    private let lock = NSLock()
    private let modifiers: () -> CGEventFlags
    private let schedule: (TimeInterval, @escaping () -> Void) -> Void
    private let endGesture: () -> Void
    private var handle: ZoomTapHandle?
    private var featureOn = false
    private var chromeRunning = false
    private var altOnly = false
    private var enabled = false
    private var watchGeneration = 0

    init(modifiers: @escaping () -> CGEventFlags, schedule: @escaping (TimeInterval, @escaping () -> Void) -> Void,
         endGesture: @escaping () -> Void) {
        self.modifiers = modifiers
        self.schedule = schedule
        self.endGesture = endGesture
    }

    var isEnabled: Bool { lock.lock(); defer { lock.unlock() }; return enabled }
    var hasHandle: Bool { lock.lock(); defer { lock.unlock() }; return handle != nil }

    func attach(_ h: ZoomTapHandle) {
        lock.lock(); defer { lock.unlock() }
        handle = h
        h.setEnabled(false)
        enabled = false
        apply()
    }

    /// Özellik kapandı: yakalayıcı bırakılır (kapalı özellik hiçbir yakalayıcı tutmaz)
    func detach() {
        lock.lock()
        if enabled { endGesture() }
        handle?.setEnabled(false)
        let h = handle
        handle = nil
        enabled = false
        watchGeneration += 1
        lock.unlock()
        _ = h   // kilit dışında bırakılır
    }

    /// Özellik açıldı / kapandı, Chrome açıldı / kapandı (ana iş parçacığı). Tuş durumu da yeniden okunur.
    func setFeature(_ on: Bool, chrome: Bool) {
        lock.lock(); defer { lock.unlock() }
        featureOn = on
        chromeRunning = chrome
        altOnly = OptionZoomDecision.optionOnly(modifiers())
        apply()
    }

    /// Değiştirici tuşlar değişti (Switcher'ın ya da kendi dinleyicimizin iş parçacığı)
    func flags(_ f: CGEventFlags) {
        lock.lock(); defer { lock.unlock() }
        altOnly = OptionZoomDecision.optionOnly(f)
        apply()
    }

    /// macOS yakalayıcıyı kapattı (zaman aşımı / kullanıcı girişi): yalnız ⌥ hâlâ basılıysa yeniden aç
    func disabledBySystem() {
        lock.lock(); defer { lock.unlock() }
        enabled = false
        altOnly = OptionZoomDecision.optionOnly(modifiers())
        apply()
    }

    /// Kilit tutulurken
    private func apply() {
        let want = handle != nil && featureOn && chromeRunning && altOnly
        guard want != enabled, let h = handle else { return }
        if !want { endGesture() }   // hareket hiç yarım kalmaz
        h.setEnabled(want)
        enabled = want
        watchGeneration += 1
        if want { watch(watchGeneration) }
    }

    private func watch(_ g: Int) {
        schedule(Self.watchInterval) { [weak self] in
            guard let self else { return }
            self.lock.lock(); defer { self.lock.unlock() }
            guard g == self.watchGeneration, self.enabled else { return }
            self.altOnly = OptionZoomDecision.optionOnly(self.modifiers())
            self.apply()
            if self.enabled { self.watch(g) }
        }
    }
}

/// Gerçek yakalayıcılar: kendi iş parçacıkları; kaydırma yakalayıcısı Switcher'ınkiyle aynı yerde (oturum, başa)
/// olduğu için Mouse motorununkinden (açıklamalı oturum) önce gelir.
enum SystemZoomTaps {
    nonisolated(unsafe) static var flagsPort: CFMachPort?

    final class Handle: ZoomTapHandle {
        let port: CFMachPort
        init(_ p: CFMachPort) { port = p }
        func setEnabled(_ on: Bool) { CGEvent.tapEnable(tap: port, enable: on) }
        /// Özellik kapanınca bırakılır: yakalayıcı kalkar, iş parçacığının döngüsü kendiliğinden biter
        deinit {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
        }
    }

    /// Kaldırılınca yakalayıcıyı da kaldırır
    final class Owner {
        let port: CFMachPort
        init(_ p: CFMachPort) { port = p }
        deinit {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)   // kaynağı kalmayan iş parçacığı döngüsü kendiliğinden biter
            if SystemZoomTaps.flagsPort === port { SystemZoomTaps.flagsPort = nil }
        }
    }

    private static func run(_ port: CFMachPort, name: String, enabled: Bool) {
        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        let thread = Thread {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), src, .commonModes)
            CGEvent.tapEnable(tap: port, enable: enabled)
            CFRunLoopRun()
        }
        thread.name = name
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    static func makeScroll() -> ZoomTapHandle? {
        guard PermissionAccess.axTrusted(),
              let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                        eventsOfInterest: CGEventMask(1) << CGEventType.scrollWheel.rawValue,
                                        callback: zoomScrollCallback, userInfo: nil) else { return nil }
        CGEvent.tapEnable(tap: t, enable: false)
        run(t, name: "Missing.optionZoomTap", enabled: false)
        return Handle(t)
    }

    /// Yalnız dinleyen, yalnız değiştirici tuş olayları (Switcher'ın yakalayıcısı yokken)
    static func makeFlags() -> AnyObject? {
        guard PermissionAccess.axTrusted(),
              let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
                                        eventsOfInterest: CGEventMask(1) << CGEventType.flagsChanged.rawValue,
                                        callback: zoomFlagsCallback, userInfo: nil) else { return nil }
        flagsPort = t
        run(t, name: "Missing.optionZoomFlags", enabled: true)
        return Owner(t)
    }
}

/// Kaydırma yakalayıcısı: yalnız ⌥ basılıyken açık. Karar OptionZoom.handleScroll'da; şüphede olay geçer.
let zoomScrollCallback: CGEventTapCallBack = { _, type, event, _ in
    let pass = Unmanaged.passUnretained(event)
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        OptionZoom.control.disabledBySystem()
        return pass
    }
    guard type == .scrollWheel else { return pass }
    return OptionZoom.handleScroll(event) ? nil : pass
}

/// Değiştirici dinleyicisi (yalnız dinler)
let zoomFlagsCallback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let p = SystemZoomTaps.flagsPort { CGEvent.tapEnable(tap: p, enable: true) }
    } else if type == .flagsChanged {
        OptionZoom.flagsChanged(event.flags)
    }
    return Unmanaged.passUnretained(event)
}

// MARK: - Ana iş parçacığı: durum ve Dosyalar penceresi

@MainActor final class OptionZoomController {
    static let shared = OptionZoomController()

    /// Dosyalar pencereleri (sınıf adına göre: ana pencere, video düzenleyici, önizleme)
    static let filesWindowClasses: Set<String> = ["FilesNSWindow", "FilesMediaEditorWindow", "FilesPreviewWindow"]
    static func isFilesWindow(_ w: NSWindow) -> Bool { filesWindowClasses.contains(String(describing: type(of: w))) }

    /// Yerel kıstırma (Dosyalar): olay üretilmez, görünümün magnify(with:)'ı çağrılır
    lazy var local = ZoomGestureMachine(
        sink: { [weak self] _, phase, m, _ in
            let deliver: () -> Void = { MainActor.assumeIsolated { self?.deliver(phase, m) } }
            if Thread.isMainThread { deliver() } else { DispatchQueue.main.async { deliver() } }
        },
        schedule: { d, w in DispatchQueue.main.asyncAfter(deadline: .now() + d, execute: w) })

    private var localMonitor: Any?
    private var flagsMonitor: Any?
    private var observers: [NSObjectProtocol] = []
    private weak var localView: NSView?
    private var localWindowPoint = CGPoint.zero
    private weak var localWindow: NSWindow?

    func start() {
        let ws = NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(ws.addObserver(forName: n, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { OptionZoomController.shared.refresh() }
            })
        }
        let nc = NotificationCenter.default
        for n in [NSWindow.didBecomeKeyNotification, NSWindow.didBecomeMainNotification, NSWindow.willCloseNotification,
                  NSWindow.didDeminiaturizeNotification] {
            observers.append(nc.addObserver(forName: n, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { OptionZoomController.shared.refreshWindows() }
            })
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { e in
            MainActor.assumeIsolated { OptionZoomController.shared.handleLocal(e) ? nil : e }
        }
        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { e in
            MainActor.assumeIsolated {
                if e.modifierFlags.intersection([.option, .shift, .command, .control]) != .option {
                    OptionZoomController.shared.local.end()
                }
            }
            return e
        }
        refresh()
    }

    /// Chrome yakalayıcıları yalnız özellik açıkken ve kurulum bittikten sonra (öncesinde izin okunmaz, yakalayıcı yok)
    static var active: Bool { FeatureID.optionZoom.isOn && Onboarding.done }

    /// Özellik açıldı / kapandı, Chrome açıldı / kapandı
    func refresh() {
        let on = Self.active
        let pids = Set(NSWorkspace.shared.runningApplications
            .filter { OptionZoomDecision.chromeIDs.contains($0.bundleIdentifier ?? "") }.map(\.processIdentifier))
        OptionZoom.state.withLock { $0.on = on; $0.chromePIDs = pids }
        if !on { OptionZoom.machine.end(); local.end() }
        ensureTaps()
        OptionZoom.control.setFeature(on, chrome: !pids.isEmpty)
        refreshWindows()
    }

    // MARK: Yakalayıcılar

    /// Kaydırma yakalayıcısını kur (kapalı başlar). Denemede sahtesi verilir; nil: kurulamadı (izin yok).
    static var makeScrollTap: () -> ZoomTapHandle? = { SystemZoomTaps.makeScroll() }
    /// ⌥ durumunu dinleyen yakalayıcı (yalnız Switcher'ın yakalayıcısı yokken); dönen nesne bırakılınca kalkar
    static var makeFlagsTap: () -> AnyObject? = { SystemZoomTaps.makeFlags() }
    /// Switcher'ın yakalayıcısı çalışıyor mu (değiştirici olaylarını o iletir)
    static var switcherRunning: () -> Bool = { gSwitcher?.isRunning == true }
    private var flagsTap: AnyObject?

    /// Ucuz: eksik yakalayıcıyı kurar, gereksizini kaldırır (bekçi her turda çağırır)
    func ensureTaps() {
        let on = Self.active
        if on, !OptionZoom.control.hasHandle, let h = Self.makeScrollTap() { OptionZoom.control.attach(h) }
        if !on, OptionZoom.control.hasHandle { OptionZoom.control.detach() }
        let needFlags = on && !Self.switcherRunning()
        if needFlags, flagsTap == nil { flagsTap = Self.makeFlagsTap() }
        if !needFlags, flagsTap != nil { flagsTap = nil }
    }

    func refreshWindows() {
        let ids = Set(NSApp.windows.filter { Self.isFilesWindow($0) }.map(\.windowNumber))
        OptionZoom.state.withLock { $0.filesWindows = ids }
    }

    // MARK: Dosyalar

    /// Uygulama içindeki ⌥ + tekerlek: Dosyalar penceresinde kıstırmanın yaptığını yap. true: yutulur.
    func handleLocal(_ e: NSEvent) -> Bool {
        guard FeatureID.optionZoom.isOn,
              e.modifierFlags.intersection([.option, .shift, .command, .control]) == .option,
              e.phase == [], e.momentumPhase == [], e.scrollingDeltaY != 0,
              let w = e.window, Self.isFilesWindow(w),
              let target = Self.pinchTarget(in: w, at: e.locationInWindow) else { return false }
        if localView !== target { local.end() }
        localView = target
        localWindow = w
        localWindowPoint = e.locationInWindow
        // Satır cinsinden adım (pürüzsüz farelerde piksel / 10)
        let lines = e.hasPreciseScrollingDeltas ? e.scrollingDeltaY / 10 : e.scrollingDeltaY
        local.tick(.files, magnification: OptionZoomDecision.magnification(lines: lines, inverted: e.isDirectionInvertedFromDevice),
                   at: e.locationInWindow)
        return true
    }

    /// Kıstırmayı karşılayan görünüm: işaretçinin altından yukarı, magnify(with:)'ı kendisi yazan ilk görünüm.
    /// Büyütmesi kapalı kaydırma görünümleri ve SwiftUI barındırıcıları sayılmaz. Yoksa nil: olay geçer.
    static func pinchTarget(in w: NSWindow, at p: CGPoint) -> NSView? {
        guard let root = w.contentView?.superview ?? w.contentView, let hit = root.hitTest(p) else { return nil }
        return pinchTarget(from: hit)
    }

    static func pinchTarget(from hit: NSView) -> NSView? {
        let sel = #selector(NSResponder.magnify(with:))
        let base = class_getMethodImplementation(NSView.self, sel)
        var v: NSView? = hit
        while let cur = v {
            defer { v = cur.superview }
            guard class_getMethodImplementation(type(of: cur), sel) != base else { continue }
            if let s = cur as? NSScrollView, !s.allowsMagnification { continue }
            if NSStringFromClass(type(of: cur)).contains("SwiftUI") { continue }
            return cur
        }
        return nil
    }

    private func deliver(_ phase: ZoomGestureEvent.Phase, _ m: Double) {
        guard let v = localView, let w = localWindow, v.window === w else { return }
        // AppKit'in kendi kıstırma olayı: aynı alanlardan NSEvent; konum pencere içindeki nokta olsun
        let screenH = NSScreen.screens.first?.frame.height ?? 0
        let p = CGPoint(x: localWindowPoint.x, y: screenH - localWindowPoint.y)
        guard let cg = ZoomGestureEvent.make(phase, magnification: m, at: p),
              let ev = NSEvent(cgEvent: cg), ev.type == .magnify else { return }
        v.magnify(with: ev)
        if phase == .ended { localView = nil; localWindow = nil }
    }
}
