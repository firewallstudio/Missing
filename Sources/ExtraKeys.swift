import Cocoa

/// ⌘⇧3 / ⌘⇧4 / ⌘⇧5 / ⌘⇧6 (ekran çekimi), ⌘< (ekran bölme), ⌘Space (dosya ara) ve ⌘⇧< (uyanık tut);
/// tuşları Kısayollar sayfasından değiştirilebilir ya da kapatılabilir (ShortcutBindings).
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

    func handle(_ type: CGEventType, _ code: Int64, _ flags: CGEventFlags, _ event: CGEvent) -> Bool {
        if type == .keyUp, swallowedUp.contains(code) {
            swallowedUp.remove(code)
            return true
        }
        guard type == .keyDown else { return false }
        if isBlocked?() == true { return false }
        // Her kısayol ⌘ ya da ⌃ ister (varsayılanların hepsi ⌘'li): ötekiler için karakterlere hiç bakılmaz
        guard flags.contains(.maskCommand) || flags.contains(.maskControl) else { return false }
        guard let id = match(KeyInput.from(event)), let action = action(for: id) else { return false }

        swallowedUp.insert(code)
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        if !isRepeat {
            // Tap'i bekletmemek için eylemi bir sonraki turda çalıştır
            DispatchQueue.main.async { MainActor.assumeIsolated { action() } }
        }
        return true
    }

    /// ⌘Space'in o an bizim olup olmadığı (denemelerde değiştirilir)
    var commandSpaceOwned: () -> Bool = { ExtraKeys.ownsCommandSpace }

    /// Basış hangi kısayolun: ayarlar her basışta okunur (değişiklik hemen geçerli). Sıra bugünküyle aynı:
    /// ⌘⇧< önce, sonra ⌘⇧3/4/5/6, ⌘Space (yalnız Finder ya da Dosyalar öndeyken), ⌘<
    func match(_ k: KeyInput) -> ShortcutID? {
        for id in ShortcutID.extraKeysOrder where ShortcutBindings.isActive(id) && ShortcutBindings.matches(id, k) {
            if id == .fileSearch && !commandSpaceOwned() { continue }
            return id
        }
        return nil
    }

    private func action(for id: ShortcutID) -> (() -> Void)? {
        switch id {
        case .screen: return onScreenshot
        case .area: return onArea
        case .video: return onCaptureMenu
        case .scroll: return onScrolling
        case .tile: return onTile
        case .fileSearch: return onFileSearch
        case .keepAwake: return onKeepAwake
        default: return nil
        }
    }

    /// Bu dinleyicinin açıp kapattığı macOS kısayolları (⌘Tab Switcher'da, Spotlight applySpotlight'ta)
    static let nativeIDs: [Int32] = [28, 30, 184, 181, 27]

    /// Ayarlara göre macOS'un kendi kısayollarını kapat / geri aç.
    /// Bir macOS kısayolu yalnızca açık bir kısayolumuz tam onun tuşlarını kullanırken kapalı kalır
    /// (ekran görüntüsü başka tuşa alınır ya da kapatılırsa macOS'un ⌘⇧3'ü geri gelir).
    func applyNative() {
        let off = ShortcutBindings.liveNativeIDsToDisable(ownsCommandSpace: false)
        for id in Self.nativeIDs { setNativeHotkeys([id], enabled: !off.contains(id)) }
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
        let off = ShortcutBindings.liveNativeIDsToDisable(ownsCommandSpace: commandSpaceOwned()).contains(64)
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
        // Kısayol sağ tıkla değişti ya da kapandı: macOS'un kısayolları hemen ona göre (güvenli girişte değil)
        nc.addObserver(forName: ShortcutBindings.didChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.armed else { return }
                self.applyNative()
            }
        }
        // Klavye düzeni değişti: karakteriyle kaydedilmiş kısayolun tuşu da değişir, macOS kısayolları ona göre
        DistributedNotificationCenter.default().addObserver(forName: NSNotification.Name("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"),
                                                            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.armed else { return }
                self.applyNative()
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
