import AppKit
import Carbon

// MARK: - Güvenli giriş sürerken ⌘Tab (sistem kısayolu yedeği)
//
// Bir uygulama klavyeyi kilitleyince (güvenli giriş: şifre alanı, KeePassXC, Terminal'in Güvenli Klavye Girişi,
// bazen kilidi bırakmayı unutan bir uygulama) olay yakalayıcı tuşları göremez. Sistem kısayolları (Carbon
// RegisterEventHotKey) ise pencere sunucusundan gelir ve kilitten etkilenmez. Kilit sürerken açık her değiştirici
// için ⌘Tab / ⌘⇧Tab (⌥Tab / ⌥⇧Tab) sistem kısayolu olarak kaydedilir; değiştirici açıkken ⌘Esc ve ⌘ + oklar da
// (yalnız panel açıkken, sonra hemen bırakılır). ⌘'nin bırakıldığı tuş durumundan (CGEventSource) okunur.
// Kilit sürerken harfle arama, Q / W / M gibi kart tuşları çalışmaz: kilit onları her uygulamadan saklar.

@MainActor final class SecureHotkeys {
    static let shared = SecureHotkeys()

    /// Kayıtlı değiştiriciler (kilit sürerken); boşsa yedek kapalı
    private(set) var profiles: [Profile] = []
    private var refs: [EventHotKeyRef] = []
    private var sessionRefs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private var watch: Timer?
    private var sessionProfile: Profile?

    private static let signature: OSType = 0x4D_49_53_53   // "MISS"
    /// Panel açıkken kaydedilen tuşlar: Esc ve oklar (Return / Space de seçer)
    private static let sessionKeys: [Int] = [kVK_Escape, kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow,
                                             kVK_Return, kVK_Space]

    var isOn: Bool { !profiles.isEmpty }

    /// Kilit başladı: açık değiştiricilerin kısayollarını kaydet. Kaydedilebilenleri döndürür; ⌘ yoksa macOS'un
    /// ⌘Tab'ı açılmalı.
    @discardableResult
    func start(_ wanted: [Profile]) -> [Profile] {
        stop()
        installHandler()
        guard handler != nil else { return [] }
        var ok: [Profile] = []
        for p in wanted {
            let mods = carbonMods(p)
            guard let a = register(kVK_Tab, mods, id: tabID(p, reverse: false)) else { continue }
            guard let b = register(kVK_Tab, mods | UInt32(shiftKey), id: tabID(p, reverse: true)) else {
                UnregisterEventHotKey(a)
                continue
            }
            refs += [a, b]
            ok.append(p)
        }
        profiles = ok
        Diag.note("güvenli giriş: ⌘Tab yedeği " + (ok.isEmpty ? "kurulamadı" : "kuruldu (\(ok.map(\.rawValue).joined(separator: ", ")))"))
        return ok
    }

    /// Kilit kalktı (ya da yedek artık istenmiyor): kısayolları bırak
    func stop() {
        endSession()
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        if !profiles.isEmpty { Diag.note("güvenli giriş: ⌘Tab yedeği kaldırıldı") }
        profiles = []
    }

    // MARK: Olaylar

    fileprivate func fired(_ id: UInt32) {
        guard let s = gSwitcher else { return }
        if id >= 1000 {   // panel açıkken: Esc / oklar / Return / Space
            guard s.isActive, let p = sessionProfile else { endSession(); return }
            _ = s.handle(.keyDown, Int64(id - 1000), p.flag)
            if !s.isActive { endSession() }
            return
        }
        let p: Profile = id / 10 == 0 ? .cmd : .opt
        let reverse = id % 10 == 1
        guard profiles.contains(p) else { return }
        var flags = p.flag
        if reverse { flags.insert(.maskShift) }
        _ = s.handle(.keyDown, 48, flags)
        if s.isActive { beginSession(p) }
    }

    private func beginSession(_ p: Profile) {
        guard sessionProfile == nil else { return }
        sessionProfile = p
        let mods = carbonMods(p)
        for k in Self.sessionKeys {
            if let r = register(k, mods, id: 1000 + UInt32(k)) { sessionRefs.append(r) }
        }
        // ⌘ (⌥) bırakılınca seç: kilit sürerken tuş değişimi olayı gelmeyebilir, tuş durumu okunur
        watch?.invalidate()
        watch = Timer.scheduledTimer(withTimeInterval: 0.025, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkRelease() }
        }
        RunLoop.main.add(watch!, forMode: .common)
    }

    private func checkRelease() {
        guard let p = sessionProfile, let s = gSwitcher, s.isActive else { endSession(); return }
        let flags = CGEventSource.flagsState(.combinedSessionState)
        guard !flags.contains(p.flag) else { return }
        _ = s.handle(.flagsChanged, 0, flags)
        if !s.isActive { endSession() }
    }

    private func endSession() {
        watch?.invalidate()
        watch = nil
        sessionRefs.forEach { UnregisterEventHotKey($0) }
        sessionRefs.removeAll()
        sessionProfile = nil
    }

    // MARK: Carbon

    private func tabID(_ p: Profile, reverse: Bool) -> UInt32 { (p == .cmd ? 0 : 10) + (reverse ? 1 : 0) }

    private func carbonMods(_ p: Profile) -> UInt32 { UInt32(p == .cmd ? cmdKey : optionKey) }

    private func register(_ key: Int, _ mods: UInt32, id: UInt32) -> EventHotKeyRef? {
        var ref: EventHotKeyRef?
        let err = RegisterEventHotKey(UInt32(key), mods, EventHotKeyID(signature: Self.signature, id: id),
                                      GetApplicationEventTarget(), 0, &ref)
        guard err == noErr, let ref else {
            Diag.note("güvenli giriş: kısayol kaydedilemedi (tuş \(key), hata \(err))")
            return nil
        }
        return ref
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        var h: EventHandlerRef?
        let err = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            guard let event else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let r = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                      nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard r == noErr, id.signature == SecureHotkeys.signature else { return OSStatus(eventNotHandledErr) }
            let n = id.id
            MainActor.assumeIsolated { SecureHotkeys.shared.fired(n) }
            return noErr
        }, 1, &spec, nil, &h)
        if err == noErr { handler = h } else { Diag.note("güvenli giriş: kısayol dinleyicisi kurulamadı (hata \(err))") }
    }
}
