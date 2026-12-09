import Cocoa

/// ⌘⇧3 / ⌘⇧4 / ⌘⇧5 / ⌘⇧6 (ekran çekimi), ⌘< (ekran bölme) ve ⌘⇧< (uyanık tut).
///
/// Ortak event tap'ten çağrılır. Bizim olan tuşu yutar; macOS'taki karşılığı
/// `applyNative()` ile kapatılır, uygulama kapanınca geri açılır.
@MainActor final class ExtraKeys {
    var onScreenshot: (() -> Void)?      // ⌘⇧3
    var onArea: (() -> Void)?            // ⌘⇧4
    var onCaptureMenu: (() -> Void)?     // ⌘⇧5
    var onScrolling: (() -> Void)?       // ⌘⇧6
    var onTile: (() -> Void)?            // ⌘<
    var onFileSearch: (() -> Void)?      // ⌘Space: dosya ara
    var onKeepAwake: (() -> Void)?       // ⌘⇧<: uyanık tut
    /// true dönerse hiçbir şey yapılmaz (ör. ⌘Tab paneli açıkken)
    var isBlocked: (() -> Bool)?

    /// keyDown'unu yuttuğumuz tuşların keyUp'ını da yut
    private var swallowedUp = Set<Int64>()

    private static let key3: Int64 = 20, key4: Int64 = 21, key6: Int64 = 22, key5: Int64 = 23
    private static let keySpace: Int64 = 49
    private static let keyF: Int64 = 3

    func handle(_ type: CGEventType, _ code: Int64, _ flags: CGEventFlags, _ event: CGEvent) -> Bool {
        if type == .keyUp, swallowedUp.contains(code) {
            swallowedUp.remove(code)
            return true
        }
        guard type == .keyDown else { return false }
        if isBlocked?() == true { return false }

        let cmd = flags.contains(.maskCommand)
        let shift = flags.contains(.maskShift)
        guard cmd, !flags.contains(.maskControl), !flags.contains(.maskAlternate) else { return false }

        var action: (() -> Void)?
        if shift && KeepAwakeSettings.enabled && KeepAwakeSettings.key && Self.isShiftLessThan(event) {
            action = onKeepAwake
        } else if shift {
            if CaptureSettings.enabled {
                switch code {
                case Self.key3 where CaptureSettings.screenKey: action = onScreenshot
                case Self.key4 where CaptureSettings.areaKey: action = onArea
                case Self.key5 where CaptureSettings.videoKey: action = onCaptureMenu
                case Self.key6 where CaptureSettings.scrollKey: action = onScrolling
                default: break
                }
            }
        } else if code == Self.keySpace && Self.ownsCommandSpace {
            action = onFileSearch
        } else if TileSettings.enabled && Self.isLessThan(event) {
            action = onTile
        }
        guard let action else { return false }

        swallowedUp.insert(code)
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        if !isRepeat {
            // Tap'i bekletmemek için eylemi bir sonraki turda çalıştır
            DispatchQueue.main.async { MainActor.assumeIsolated { action() } }
        }
        return true
    }

    /// Klavye düzeninden bağımsız: basılan tuş "<" karakterini üretiyor mu (Türkçe Q'da sol ⇧ yanındaki tuş).
    private static func isLessThan(_ event: CGEvent) -> Bool {
        guard let ns = NSEvent(cgEvent: event), let ch = ns.charactersIgnoringModifiers else { return false }
        return ch == "<"
    }

    /// ⌘⇧<: Türkçe Q'da "<" tuşu (⇧ ile ">" olur), ABD düzeninde ⇧+virgül ("<")
    private static func isShiftLessThan(_ event: CGEvent) -> Bool {
        guard let ns = NSEvent(cgEvent: event) else { return false }
        if ns.characters(byApplyingModifiers: []) == "<" { return true }
        return ns.charactersIgnoringModifiers == "<"
    }

    /// Ayarlara göre macOS'un kendi kısayollarını kapat / geri aç.
    func applyNative() {
        let c = CaptureSettings.self
        setNativeHotkeys([28], enabled: !(c.enabled && c.screenKey))
        setNativeHotkeys([30], enabled: !(c.enabled && c.areaKey))
        setNativeHotkeys([184], enabled: !(c.enabled && c.videoKey))
        setNativeHotkeys([181], enabled: !(c.enabled && c.scrollKey))
        setNativeHotkeys([27], enabled: !TileSettings.enabled)
        applySpotlight()
        observeWindows()
    }

    /// ⌘Space yalnız Finder öndeyken ya da Missing'in Dosyalar penceresi (ya da ondan açılan arama) anahtar
    /// pencereyken bizim; başka her yerde (Missing'in diğer pencereleri dahil) Spotlight'ın
    static func ownsCommandSpace(searchOn: Bool, filesOn: Bool, finderFront: Bool, filesKey: Bool) -> Bool {
        searchOn && (finderFront || (filesOn && filesKey))
    }

    static var ownsCommandSpace: Bool {
        ownsCommandSpace(searchOn: FileSearchSettings.enabled, filesOn: FilesSettings.enabled,
                         finderFront: finderInFront, filesKey: filesWindowKey)
    }

    static var finderInFront: Bool {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
    }

    /// Missing önde ve anahtar pencere bir Dosyalar penceresi ya da ondan açılmış ⌘Space araması
    static var filesWindowKey: Bool {
        guard NSApp.isActive, let key = NSApp.keyWindow else { return false }
        if FilesManager.shared.windows.contains(where: { $0.window === key }) { return true }
        return FileSearchController.isFilesSearchPanel(key)
    }

    private var spotlightOff: Bool?
    /// Kısayollar bizdeyken (açılışta uygulandı, güvenli giriş yok, kapanmıyor)
    private var armed = false
    private var observing = false

    /// Öndeki uygulama ya da Missing'in anahtar penceresi değişince çağrılır: Spotlight kısayolunu yalnızca gerektiğinde kapat
    func applySpotlight() {
        let off = Self.ownsCommandSpace
        guard off != spotlightOff else { return }
        spotlightOff = off
        setNativeHotkeys([64], enabled: !off)
    }

    /// Dosyalar penceresi anahtar olunca / olmaktan çıkınca uygulama değişmez: pencereleri de izle
    private func observeWindows() {
        armed = true
        guard !observing else { return }
        observing = true
        let nc = NotificationCenter.default
        let names = [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
                     NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification]
        for n in names {
            nc.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in
                // Anahtar pencere bir tur sonra kesinleşir
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self, self.armed else { return }
                        self.applySpotlight()
                    }
                }
            }
        }
        nc.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.armed = false }
        }
    }

    /// Kısayollar macOS'a geri verildi (güvenli giriş vb.): bir dahaki seferde yeniden uygula
    func forgetNativeState() {
        spotlightOff = nil
        armed = false
    }
}
