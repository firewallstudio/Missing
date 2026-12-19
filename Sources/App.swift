import AppKit
import Combine
import ServiceManagement
import UserNotifications

// MARK: - Uygulama

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private let store = DeviceStore.shared
    private let switcher = Switcher()
    private let audioKeys = AudioKeys()
    private let hud = HUDController()
    private var panel: DevicePanelController!
    private var settings: SettingsWindowController!
    private var statusItem: NSStatusItem!
    private let extraKeys = ExtraKeys()
    private var capture: CaptureController!
    private let tiling = TilingController()
    private let zonePicker = ZonePickerController()
    private let dockDrag = DockDragAccelerator()
    private let snapBar = SnapBar()
    private let updatePopup = UpdatePopupController()
    private let onboarding = OnboardingController()
    private let menuPanel = MenuBarPanelController()
    private let finderSearch = FinderSearchHook()
    private var model: SettingsModel!
    private var fileSearch: FileSearchController!
    private var guardTimer: Timer?
    /// İzin, bekleme ve ortak tuş yakalayıcı: yalnız açık özellikler isterse (bkz. InputGate)
    private lazy var gate = InputGate(ops: .init(
        startSharedTap: { [weak self] in self?.startSharedTap() },
        stopSharedTap: { [weak self] in self?.stopSharedTap() },
        sharedTapRunning: { [weak self] in self?.sharedTapOn ?? false },
        syncListeners: { [weak self] in self?.syncListeners() },
        schedule: { interval, tick in
            let t = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { _ in MainActor.assumeIsolated { tick() } }
            return { t.invalidate() }
        }))
    /// Ortak tuş yakalayıcı kapı tarafından açıldı mı
    private var sharedTapOn = false
    private var secureActive = false
    private var lastSecureNotice = Date.distantPast
    private var bag = Set<AnyCancellable>()

    /// "Finder'da göster" isteği uygulama açılırken gelebilir: dinleyici açılıştan önce kurulur
    func applicationWillFinishLaunching(_ notification: Notification) {
        FinderReplacement.installHandlers()
    }

    /// Klasör açma (Dosyalar varsayılan klasör uygulamasıyken) ya da Missing'e bırakılan dosyalar
    func application(_ application: NSApplication, open urls: [URL]) {
        FinderReplacement.show(urls)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        listenForSecondLaunch()
        gSwitcher = switcher
        gAudioKeys = audioKeys
        gExtraKeys = extraKeys
        // Bir kez: yeni kurulumda her özellik kapalı yazılır (kurulumda tek tek seçilir); eski kurulumda güncelleme
        // yüzünden yeni izin sorulmasın diye eski sürümün sormadığı özellikler "sessiz" işaretlenir
        PermissionLegacy.run()
        // Önceki çalışma kısayolları kapalı bırakmış olabilir (çökme, zorla kapatma): önce hepsini aç,
        // Missing kısayolları dinlemeye başlayınca yalnızca gerekenler yeniden kapanır
        setNativeHotkeys(allManagedNativeHotkeys, enabled: true)
        // Kapattığımız macOS kısayollarını (⌘Tab, ⌘⇧3/4/5…) her durumda geri aç
        signal(SIGTERM) { _ in restoreNativeHotkeys(); exit(0) }
        signal(SIGINT) { _ in restoreNativeHotkeys(); exit(0) }

        // Menü çubuğu: Missing yaprağı; tıklayınca cam panel (kapalıyken beyaz, açıkken renkli)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggleMenuPanel)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        menuPanel.onVisibilityChanged = { [weak self] open in
            self?.menuOpen = open
            self?.updateIcon()
        }
        store.$current
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateIcon() }
            .store(in: &bag)
        updateIcon()

        // Ses paneli önceden kurulur → kısayolda anında açılır
        panel = DevicePanelController(store: store)

        let model = SettingsModel(store: store)
        self.model = model
        model.onOpenSetup = { [weak self] in self?.showSetup() }
        onboarding.settingsModel = model
        FeatureEnv.settingsModel = model
        // Özellik açılıp kapanınca: izin, bekleme ve yakalayıcı hemen yeni duruma
        FeatureEnv.onApplied = { [weak self] in
            guard let self, Onboarding.done else { return }
            self.gate.sync()
        }
        // Kısayol açıldı / kapandı / değişti (uyanık tut tuşu, çekim tuşları…): ihtiyaç değişmiş olabilir
        NotificationCenter.default.addObserver(forName: ShortcutBindings.didChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, Onboarding.done else { return }
                self.gate.sync()
            }
        }
        model.onEQChanged = { Equalizer.shared.apply() }
        model.onPowerChanged = {
            if PowerProfiles.active { PowerProfiles.shared.start() } else { PowerProfiles.shared.stop() }
        }
        model.onKeepAwakeChanged = { KeepAwake.shared.evaluate() }
        KeepAwake.shared.onChange = { [weak self] in
            self?.updateIcon()
            self?.model?.refresh()
            self?.menuPanel.actions.refresh()
        }
        KeepAwake.shared.onNotice = { [weak self] text, symbol in self?.hud.show(name: text, symbol: symbol) }
        model.onFilesChanged = {
            FilesManager.shared.settingsChanged()
            FinderDockClick.shared.apply()
            FinderReplacement.apply()
        }
        FinderReplacement.apply()
        FilesManager.shared.openSettings = { [weak self] in self?.settings.show(page: .files) }
        model.onNativeTabChanged = { [weak self] in
            if self?.secureActive == true { self?.refreshSecureFallback(); return }
            guard !Switcher.nativeCmdTabOn else { return }   // Güvenli Giriş ⌘Tab'ı macOS'a geri verdiyse dokunma
            self?.switcher.applyNative()
        }
        model.onDeepScanChanged = { [weak self] in self?.switcher.deepScopeChanged() }
        model.onDockDragChanged = { [weak self] in self?.dockDrag.start() }
        model.onHotkeyChanged = { [weak self] in self?.applyAudioKeySettings() }
        model.onPreviewsChanged = { [weak self, weak model] in
            guard let self, let model else { return }
            if Onboarding.done, model.anyPreviews { PermissionAccess.askScreenRecording() }
            if !model.anyPreviews { self.switcher.clearThumbs() }
        }
        model.onShortcutsChanged = { [weak self] in
            guard let self else { return }
            if Onboarding.done { self.gate.sync() }   // çekim tuşlarının hepsi kapandıysa ortak yakalayıcı gerekmeyebilir
            self.applyExtraNative()
        }
        model.onSnapBarChanged = { [weak self] in self?.applySnapBar() }
        model.onInstallUpdate = { [weak self] release in self?.installUpdate(release) }
        settings = SettingsWindowController(model: model)
        wireMenuPanel()

        // Ekran çekimi ve ekran bölme
        capture = CaptureController(hud: hud)
        capture.onRecordingChanged = { [weak self] _ in self?.updateIcon() }
        // Ayar dosyası kayıt sürerken alınmaz; 24 saatten eski geri al kaydı sayfa açılmadan silinir
        SettingsTransfer.env.isRecording = { [weak self] in self?.capture.isRecording ?? false }
        _ = SettingsTransfer.lastImport()
        extraKeys.onScreenshot = { [weak self] in self?.capture.screenshotCurrentScreen() }
        extraKeys.onArea = { [weak self] in self?.capture.screenshotArea() }
        extraKeys.onCaptureMenu = { [weak self] in self?.capture.paletteOrStop() }
        extraKeys.onScrolling = { [weak self] in self?.capture.scrollingScreenshot() }
        extraKeys.onTile = { [weak self] in self?.tiling.trigger() }
        extraKeys.onKeepAwake = { KeepAwake.shared.toggle() }
        // Harici monitör listesi (parlaklık / ses için; özellik kapalıyken taranmaz)
        if FeatureID.monitors.isOn { Monitors.shared.refresh(rescan: true) }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { if FeatureID.monitors.isOn { Monitors.shared.refresh(rescan: true) } }
        }
        // Ses düzeyi (panel satırı) ve ses monitörden çıkarken klavyenin ses tuşları
        VolumeKeys.hud = VolumeHUDController()
        VolumeControl.shared.start()
        // ⌥ + tekerlekle yakınlaştır (Chrome: yakalayıcıda; Dosyalar: uygulama içinde)
        OptionZoomController.shared.start()
        // ⌘Space dosya arama (indeks arka planda hazırlanır)
        fileSearch = FileSearchController()
        extraKeys.onFileSearch = { [weak self] in self?.fileSearch.toggle() }
        gFinderSearch = finderSearch
        model.onFileSearchChanged = { [weak self] in
            if FileSearchSettings.enabled {
                if self?.sharedTapOn == true { self?.finderSearch.start() }
            } else { self?.finderSearch.stop() }
            if FileSearchSettings.enabled { FileIndex.shared.start() } else {
                self?.fileSearch.close(restore: true)
                FileIndex.shared.stop()
            }
            self?.applyExtraNative()
        }
        extraKeys.isBlocked = { [weak self] in self?.switcher.isActive ?? false }
        tiling.itemsProvider = { [weak self] in self?.switcher.snapshotItems() ?? [] }
        switcher.onTileItem = { [weak self] item in self?.zonePicker.show(item) }

        // GitHub'dan güncelleme
        Updater.shared.onAvailable = { [weak self] info in
            self?.hud.show(name: L("Missing %@ hazır · menüden yükle", info.version), symbol: "arrow.down.circle.fill")
            UpdateNotifier.post(version: info.version)   // Bildirim Merkezi'ne de düşsün
        }
        updatePopup.onInstall = { [weak self] in self?.installUpdate() }
        UNUserNotificationCenter.current().delegate = self
        Updater.shared.start()

        // Ses kısayolu (pencere değiştiricinin tap'ini paylaşır)
        applyAudioKeySettings()
        audioKeys.onTrigger = { [weak self] in self?.audioHotkey() }
        audioKeys.onCommandReleased = { [weak self] in
            guard let self, self.store.mode == .panel, self.store.selectOnRelease else { return }
            self.panel.commitHighlighted()
        }
        audioKeys.isBlocked = { [weak self] in self?.switcher.isActive ?? false }

        // ⌘Tab kartlarında uygulamanın ses cihazı rozeti + panelde S ile atama
        switcher.audioFor = { [weak self] app in
            guard let dev = self?.store.device(forApp: app.bundleIdentifier) else { return nil }
            return (dev.symbol, dev.name)
        }
        switcher.onCycleAudio = { [weak self] app in
            guard let bid = app.bundleIdentifier else { NSSound.beep(); return }
            self?.store.cycleAppDevice(bundleID: bid)
        }

        // Uygulama öne gelince atanmış ses cihazına geç
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bid = app?.bundleIdentifier
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.sharedTapOn, !self.secureActive { self.extraKeys.applySpotlight() }
                guard let dev = self.store.applyAppDevice(bundleID: bid) else { return }
                if self.store.showHUD { self.hud.show(name: dev.name, symbol: dev.symbol) }
            }
        }

        startGuard()
        // İlk açılış: önce neleri kullanacağını sor, izinleri ancak ondan sonra iste
        if Onboarding.done { startFeatures() } else { showSetup() }
    }

    /// Kurulum ekranı (ilk açılışta ve Ayarlar › Genel'den)
    private func showSetup() {
        settings.close()
        let first = !Onboarding.done   // ayar dosyasından alınınca done yazılır: karar açılıştaki duruma göre
        onboarding.show { [weak self] in self?.finishSetup(first: first) }
    }

    private func finishSetup(first: Bool) {
        Onboarding.done = true
        applyFeatureSettings()
        OptionZoomController.shared.refresh()   // kurulum bitmeden ⌥ + tekerlek yakalayıcısı kurulmaz
        model.refresh()
        // Sonradan açılan kurulum: seçimler zaten uygulandı (sorular kurulumda susturulmuştu); izin ve dinleyiciler
        if first {
            startFeatures()
        } else {
            if PermissionNeeds.screenRecordingAtLaunch { PermissionAccess.askScreenRecording() }
            gate.launch()
        }
    }

    /// Kurulumda değişen açık/kapalı ayarlarını çalışan parçalara uygula
    private func applyFeatureSettings() {
        applyAudioKeySettings()
        if sharedTapOn { switcher.applyNative() }
        applyExtraNative()
        dockDrag.start()
        applySnapBar()
        model.onFilesChanged()
        if !model.anyPreviews { switcher.clearThumbs() }
        if FileSearchSettings.enabled { FileIndex.shared.start() } else {
            fileSearch.close(restore: true)
            FileIndex.shared.stop()
        }
    }

    /// İzinleri yalnızca açık özellikler gerektiriyorsa iste, sonra dinleyicileri başlat
    private func startFeatures() {
        startMouse()   // imleç ayarları izin istemez; kaydırma ve tuşlar izin gelince başlar
        if FileSearchSettings.enabled { FileIndex.shared.start() }
        PowerProfiles.shared.start()   // sadece MacBook Pro 14" M4 Pro'da bir şey yapar
        KeepAwake.shared.start()
        // Ekolayzır çıkış cihazını izler; cihaz değişince o cihazın ayarı yüklenir, açık ekranlar yenilenir
        Equalizer.shared.onProfileChanged = { [weak self] in
            self?.model?.refresh()
            self?.menuPanel.actions.refresh()
        }
        Equalizer.shared.activate()
        // 4.9'daki gibi açılışta yalnız pencere önizlemeleri için (ekran çekimi kullanırken sorar)
        if PermissionNeeds.screenRecordingAtLaunch { PermissionAccess.askScreenRecording() }
        // Erişilebilirlik: yalnız sorabilecek açık bir özellik isterse bir kez; hiçbiri istemiyorsa izin okunmaz,
        // bekleme zamanlayıcısı ve ortak tuş yakalayıcı kurulmaz
        gate.launch()
    }

    /// Ortak tuş yakalayıcı (⌘Tab, ses kısayolu, ekran çekimi, ⌘<, ⌘Space, ⌘⇧<, ⌘", ses tuşları, fare 4/5)
    private func startSharedTap() {
        if switcher.isRunning { switcher.applyNative() } else { switcher.start() }   // stop() yakalayıcıyı tamamen kaldırır
        sharedTapOn = switcher.isRunning
        guard sharedTapOn else { return }
        extraKeys.forgetNativeState()
        applyExtraNative()
        if FileSearchSettings.enabled { finderSearch.start() }
    }

    /// Ona ihtiyaç duyan son özellik kapandı: yakalayıcı durur, macOS'un kısayolları geri gelir
    private func stopSharedTap() {
        guard sharedTapOn else { return }
        sharedTapOn = false
        secureActive = false
        SecureHotkeys.shared.stop()
        Switcher.nativeCmdTabOn = false
        switcher.stop()
        restoreNativeHotkeys()
        extraKeys.forgetNativeState()
        finderSearch.stop()
    }

    /// Ortak yakalayıcı dışındaki dinleyiciler: her biri kendi bayrağına göre başlar ya da durur
    private func syncListeners() {
        startMouse()
        if FileSearchSettings.enabled && sharedTapOn { finderSearch.start() } else { finderSearch.stop() }
        OptionZoomController.shared.ensureTaps()   // ⌥ + tekerlek: kaydırma yakalayıcısı (kapalı başlar)
        applyExtraNative()
        dockDrag.start()
        FinderDockClick.shared.apply()
        applySnapBar()
    }

    /// Dinleyiciler başladı mı (izin geldikten sonra)
    private var inputStarted: Bool { gate.inputStarted }

    /// Bölme çubuğu yalnız özelliği (ve ekranı böl) açıkken sürüklemeleri dinler
    private func applySnapBar() {
        if FeatureID.snapBar.isOn && inputStarted { snapBar.start() } else { snapBar.stop() }
    }

    /// İkinci bir kopya açılmaya çalıştı ve kendini kapattı: bu kopya öne çıksın
    private func listenForSecondLaunch() {
        DistributedNotificationCenter.default().addObserver(forName: SingleInstance.reopenNote, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                _ = self.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
            }
        }
    }

    /// Dock simgesine tıklama ya da Missing'i yeniden açma: dosya penceresi
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if FilesSettings.enabled { FilesManager.shared.open() } else { settings.show() }
        return false
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        guard FilesSettings.enabled else { return nil }
        let m = NSMenu()
        let i = NSMenuItem(title: L("Yeni pencere"), action: #selector(FilesMenuTarget.newWindow), keyEquivalent: "")
        i.target = FilesMenuTarget.shared
        m.addItem(i)
        m.addItem(RecentFolders.menuItem())
        return m
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Kayıt sürüyorsa önce dosyayı düzgünce kapat
        guard capture?.isRecording == true else { return .terminateNow }
        capture.stopRecording { NSApp.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        MouseEngine.shared.stop()   // imleç ayarları sistemdekine dönsün
        KeepAwake.shared.shutdown()
        Equalizer.shared.stop()   // sistem sesi asıl çıkışa geri dönsün
        switcher.stop()
        restoreNativeHotkeys()
        FileIndex.shared.stop()
        Monitors.releaseParked(environment: .system, defaults: .standard)   // kapalı sayılan ekranlar geri açılır
    }

    /// Kilit sürerken ⌘Tab ayarı değişti: sistem kısayolu yedeğini yeniden kur
    private func refreshSecureFallback() {
        guard secureActive else { return }
        let cmdKept = SecureHotkeys.shared.start(Profile.allCases.filter(\.enabled)).contains(.cmd)
        setNativeHotkeys([1, 2], enabled: !cmdKept)
        Switcher.nativeCmdTabOn = !cmdKept && Profile.cmd.enabled
    }

    /// macOS'un ⌘⇧3/4/5/6 ve ⌘< kısayollarını ayarlara göre kapat/aç (sadece kısayol dinleyicisi çalışıyorsa)
    private func applyExtraNative() {
        guard sharedTapOn, !secureActive else { return }
        extraKeys.applyNative()
    }

    /// Hafif bekçi (1,5 sn): güvenli giriş kilidi, kapanmış olay dinleyicisi, sonradan verilen izin
    private func startGuard() {
        guardTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.guardTick() }
        }
        guardTimer?.tolerance = 0.5
    }

    // MARK: Mouse

    private var mouseWired = false
    private var mouseWarned = false
    private var mouseDisplay: String?

    private func startMouse() {
        if !mouseWired {
            mouseWired = true
            MouseActions.screenshot = { [weak self] in self?.capture.screenshotCurrentScreen() }
            MouseActions.screenshotArea = { [weak self] in self?.capture.screenshotArea() }
            MouseActions.record = { [weak self] in self?.capture.paletteOrStop() }
            MouseActions.scrollingCapture = { [weak self] in self?.capture.scrollingScreenshot() }
            MouseActions.tile = { [weak self] in self?.tiling.trigger() }
            let ws = NSWorkspace.shared.notificationCenter
            ws.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { MousePointer.shared.apply() }
            }
            ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated {
                    MouseDevices.shared.refresh()
                    MousePointer.shared.reapply()
                }
            }
            NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { MouseScreens.refresh(); MousePointer.shared.apply() }
            }
            DistributedNotificationCenter.default().addObserver(
                forName: NSNotification.Name("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"), object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { MouseKeys.refresh() }
            }
        }
        guard MouseEngine.shared.config.enabled else { return }
        MouseEngine.shared.start()
        if !mouseWarned, !MouseConflicts.running().isEmpty {
            mouseWarned = true
            hud.show(name: L("Başka bir fare uygulaması da çalışıyor · Mouse ayarları çakışabilir"),
                     symbol: "exclamationmark.triangle.fill")
        }
    }

    /// İmleç ayarı ekrana göre değişiyorsa: imleç başka ekrana geçince yeniden uygula
    private func mouseDisplayTick() {
        let engine = MouseEngine.shared
        guard engine.isRunning, engine.config.displays.contains(where: {
            $0.layer.pointerMode != nil || $0.layer.pointerAccel != nil || $0.layer.pointerSpeed != nil || $0.layer.disableAccel != nil
        }) else { return }
        let d = MouseScreens.nameUnderCursor()
        guard d != mouseDisplay else { return }
        mouseDisplay = d
        MousePointer.shared.apply()
    }

    private func guardTick() {
        mouseDisplayTick()
        // Yalnız açık özellikler için: izin var ama dinleyici kurulamamışsa yeniden dene (izin okunması da
        // ancak o özellik açıkken); hiçbir özellik Erişilebilirlik istemiyorsa izin okunmaz
        guard Onboarding.done else { return }
        if MouseEngine.shared.config.enabled, !MouseEngine.shared.isRunning, PermissionAccess.axTrusted() {
            startMouse()   // izin sonradan verildi: olay yakalayıcıyı da başlat
        }
        gate.guardTick()
        if !gate.isPolling { OptionZoomController.shared.ensureTaps() }
        guard sharedTapOn else { return }
        let on = SecureInput.isOn
        guard on != secureActive else { return }
        secureActive = on
        let who = SecureInput.ownerName()
        Diag.note(on ? "güvenli giriş açıldı: klavyeyi \(who ?? "bilinmeyen bir uygulama") kilitledi" : "güvenli giriş kapandı")
        if on {
            // Tuşlar yakalayıcıya ulaşamıyor. ⌘Tab (⌥Tab) sistem kısayolu olarak bizde kalır (kilitten etkilenmez);
            // kurulamazsa macOS'un ⌘Tab'ı geri gelir. Ekran görüntüsü kısayolları geçici olarak macOS'a döner.
            let kept = SecureHotkeys.shared.start(Profile.allCases.filter(\.enabled))
            let cmdKept = kept.contains(.cmd)
            setNativeHotkeys(allManagedNativeHotkeys.filter { !(cmdKept && ($0 == 1 || $0 == 2)) }, enabled: true)
            Switcher.nativeCmdTabOn = !cmdKept && Profile.cmd.enabled
            extraKeys.forgetNativeState()
            guard Date().timeIntervalSince(lastSecureNotice) > 600 else { return }   // en fazla 10 dakikada bir haber ver
            lastSecureNotice = Date()
            if cmdKept {
                hud.show(name: who.map { L("%@ klavyeyi kilitledi · ⌘Tab'da yalnız Tab ve oklar çalışır", $0) }
                              ?? L("Güvenli giriş açık · ⌘Tab'da yalnız Tab ve oklar çalışır"), symbol: "lock.fill")
            } else {
                hud.show(name: who.map { L("%@ klavyeyi kilitledi · ⌘Tab şimdilik macOS'unki", $0) }
                              ?? L("Güvenli giriş açık · ⌘Tab şimdilik macOS'unki"), symbol: "lock.fill")
            }
        } else {
            SecureHotkeys.shared.stop()
            Switcher.nativeCmdTabOn = false
            switcher.applyNative()
            applyExtraNative()
        }
    }

    // MARK: Ses

    private func applyAudioKeySettings() {
        audioKeys.choice = store.hotkeyChoice
        audioKeys.enabled = store.hotkeyEnabled
        audioKeys.restoreCapsLock = store.keepCapsLock
    }

    private func audioHotkey() {
        switch store.mode {
        case .cycle:
            guard let next = store.nextDevice() else {
                // Seçilenlerden tek cihaz takılı: geçiş yok, sadece hangisinde olduğunu göster
                if store.showHUD { showDeviceHUD() }
                return
            }
            store.switchTo(uid: next.uid)
            if store.showHUD { showDeviceHUD() }
        case .panel:
            panel.showOrAdvance()
        }
    }

    /// Alttaki bildirim: geçilen cihaz büyük, altında döngüdeki tüm cihazlar ve sıradaki
    private func showDeviceHUD() {
        let s = store.cycleState()
        guard let cur = s.current else { return }
        let list = s.devices.map { HUDDevice(name: $0.name, symbol: $0.symbol) }
        hud.show(name: s.devices[cur].name, symbol: s.devices[cur].symbol,
                 devices: list.count > 1 ? list : [], current: cur, next: s.next)
    }

    private func updateIcon() {
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        let symbol = store.current?.symbol ?? "speaker.wave.2"
        if capture?.isRecording == true {
            let rec = NSImage(systemSymbolName: "record.circle.fill", accessibilityDescription: L("Kaydediliyor"))?
                .withSymbolConfiguration(config)
            rec?.isTemplate = true
            statusItem.button?.image = rec
            statusItem.button?.contentTintColor = .systemRed
            statusItem.button?.toolTip = L("Missing · Kaydediliyor")
            return
        }
        statusItem.button?.contentTintColor = nil
        // Uyanık tutulurken (menü kapalıyken) yaprak yerine fincan
        if KeepAwake.shared.isHolding, !menuOpen,
           let cup = NSImage(systemSymbolName: KeepAwake.symbol, accessibilityDescription: L("Uyanık tutuluyor"))?
            .withSymbolConfiguration(config) {
            cup.isTemplate = true
            statusItem.button?.image = cup
            statusItem.button?.toolTip = L("Missing · Uyanık tutuluyor")
            return
        }
        // Missing ikonu: normalde menü çubuğu renginde (beyaz/siyah), menü açıkken renkli
        let image: NSImage?
        if menuOpen, let color = NSImage(named: "MenuIconColor") {
            color.size = NSSize(width: 18, height: 18)
            color.isTemplate = false
            image = color
        } else if let tpl = NSImage(named: "MenuIconTemplate") {
            tpl.size = NSSize(width: 18, height: 18)
            tpl.isTemplate = true
            image = tpl
        } else {
            image = (NSImage(systemSymbolName: symbol, accessibilityDescription: "Missing")
                     ?? NSImage(systemSymbolName: "speaker.wave.2", accessibilityDescription: "Missing"))?
                .withSymbolConfiguration(config)
            image?.isTemplate = true
        }
        statusItem.button?.image = image
        statusItem.button?.toolTip = store.current.map { "Missing · \($0.name)" } ?? "Missing"
    }

    private var menuOpen = false

    @objc private func toggleMenuPanel() {
        menuPanel.toggle(below: statusItem.button)
    }

    /// Panelin eylemleri
    private func wireMenuPanel() {
        let a = menuPanel.actions
        a.tile = { [weak self] in self?.tiling.trigger() }
        a.capture = { [weak self] act in self?.capture.perform(act) }
        a.stopRecording = { [weak self] in self?.capture.stopRecording() }
        a.openSettings = { [weak self] page in self?.settings.show(page: page) }
        a.openMouse = { [weak self] in self?.settings.show(page: .mouse) }
        a.checkUpdates = { [weak self] in self?.showUpdatePopup(check: true) }
        a.installUpdate = { [weak self] in self?.installUpdate() }
        a.quit = { NSApp.terminate(nil) }
        a.isRecording = { [weak self] in self?.capture.isRecording ?? false }
        a.eqChanged = { [weak self] in self?.model?.refresh() }
        a.openFiles = { FilesManager.shared.open() }
        a.openFileSearch = { [weak self] in self?.fileSearch.toggle() }
        a.nextAudioDevice = { [weak self] in
            guard let self, let next = self.store.nextDevice() else { return }
            self.store.switchTo(uid: next.uid)
            if self.store.showHUD { self.showDeviceHUD() }
        }
    }

    private func showUpdatePopup(check: Bool) {
        updatePopup.show(below: statusItem.button?.window?.frame, check: check)
    }

    // Bildirime tıklanınca güncelleme penceresi açılsın; uygulama öndeyken de bildirim görünsün
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        DispatchQueue.main.async { MainActor.assumeIsolated { self.showUpdatePopup(check: false) } }
        completionHandler()
    }

    /// Kayıt sürüyorsa önce dosyayı bitir, sonra güncelle ve yeniden aç
    private func installUpdate(_ release: ReleaseInfo? = nil) {
        Updater.shared.install(release: release) { [weak self] relaunch in
            MainActor.assumeIsolated {
                guard let self, self.capture.isRecording else { relaunch(); return }
                self.capture.stopRecording { relaunch() }
            }
        }
    }

}

@main enum MissingMain {
    @MainActor static func main() {
        // Kip, paketin yerinden: Missing.app/Contents/Helpers/Missing Video.app içinden çalışıyorsa yalnız düzenleyici
        // (menü çubuğu makinesinin hiçbiri başlamaz, bkz. VideoApp.swift); "--mouse-guard <pid>" bekçi kipi
        let mode = StartupMode.current
        for step in StartupStep.plan(for: mode) {
            switch step {
            case .readMissingSettings: VideoDefaults.readMissingSettings()   // her ayar okumasından önce
            case .videoApp: VideoApp.run()
            // Bekçi kipi: ana Missing çökerse imleç ayarlarını sistemdekine geri al
            case .mouseGuard: if case .mouseGuard(let pid) = mode { MousePointer.runGuard(parent: pid) }
            // Aynı anda iki Missing çalışmasın (ör. /Applications'taki ve proje klasöründeki kopya)
            case .singleInstance: SingleInstance.ensure()
            // Önceki çalışma bekçisiz kapandıysa kalan imleç ayarlarını geri al
            case .restoreMouseLeftovers: MousePointer.restoreLeftovers()
            // Önceki çalışma çöktüyse "kapalı sayılan" monitörler geri açılır
            case .restoreMonitorLeftovers: Monitors.releaseParked(environment: .system, defaults: .standard)
            case .onboardingPrepare: Onboarding.prepare()   // eski kurulumlarda ilk kurulum ekranı çıkmasın
            case .migrations:
                Migration.run()   // eski GlassTab/AudioHop ayarlarını taşı (DeviceStore'dan önce)
                FeatureMigration.run()   // eski sekme anahtarları (section.*) → özellik başına bayraklar
            case .videoListener: VideoLauncher.listen()   // Missing Video kaydettiği dosyayı haber verir
            case .menuBarApp:
                let app = NSApplication.shared
                Diag.start(role: .missing)   // donma / çökme kayıtları (~/Library/Logs/Missing)
                let delegate = AppDelegate()
                app.delegate = delegate
                app.setActivationPolicy(.accessory)
                app.run()
            }
        }
    }
}

// MARK: - Tek kopya

/// Missing'in aynı anda yalnızca bir kopyası çalışır. İkinci kopya açılınca:
/// - Güncelleme / yeniden başlatmada eski kopya zaten kapanıyordur: birkaç saniye beklenir.
/// - /Applications'taki kopya, başka yerden (İndirilenler, proje klasörü…) çalışan kopyayı kapatıp yerine geçer.
/// - Aksi halde yeni açılan kopya çalışan kopyayı öne çıkarır ve kendini kapatır.
enum SingleInstance {
    static let reopenNote = Notification.Name("com.firewallstudio.missing.reopen")

    static func isInApplications(_ url: URL?) -> Bool {
        guard let p = url?.resolvingSymlinksInPath().path else { return false }
        return p.hasPrefix("/Applications/")
    }

    @MainActor static func ensure() {
        guard let id = Bundle.main.bundleIdentifier else { return }
        let me = ProcessInfo.processInfo.processIdentifier
        // Fare bekçisi gibi arayüzsüz yardımcı süreçler sayılmaz
        func others() -> [NSRunningApplication] {
            NSRunningApplication.runningApplications(withBundleIdentifier: id).filter {
                $0.processIdentifier != me && $0.activationPolicy != .prohibited && kill($0.processIdentifier, 0) == 0
            }
        }
        func wait(_ seconds: Double) {
            let end = Date().addingTimeInterval(seconds)
            while !others().isEmpty, Date() < end { RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
        }
        guard !others().isEmpty else { return }
        wait(3)
        let list = others()
        guard !list.isEmpty else { return }
        if isInApplications(Bundle.main.bundleURL), list.allSatisfy({ !isInApplications($0.bundleURL) }) {
            list.forEach { $0.terminate() }
            wait(5)
            return
        }
        DistributedNotificationCenter.default().postNotificationName(reopenNote, object: nil, userInfo: nil, deliverImmediately: true)
        exit(0)
    }
}
