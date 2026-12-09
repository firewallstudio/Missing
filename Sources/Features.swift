import SwiftUI

// MARK: - Özellik kaydı (Ayarlar › Özellikler)
//
// Uygulamadaki her özellik tek bir satır: zaten var olan ayar bayrağına bağlı. Kapalı özelliğin
// Ayarlar'da kartı, menü panelinde bölümü / kutucuğu, Kısayollar'da satırı olmaz; izin istemez,
// hiçbir parçası çalışmaz. Aç / kapa yalnızca Özellikler sayfasından yapılır.
// Bağlı özellik (requires) ana özelliği kapalıyken kapalı sayılır ve listede görünmez; ana özellik
// kapatılırken açık olan bağlı özellikler kapatılıp hatırlanır, ana özellik açılınca geri gelir.

enum FeatureGroup: String, CaseIterable, Identifiable {
    case windows, sound, screen, files, finder, mouse, system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .windows: return L("Pencereler")
        case .sound: return L("Ses")
        case .screen: return L("Ekran")
        case .files: return L("Dosyalar")
        case .finder: return L("Finder ve Dock")
        case .mouse: return L("Mouse")
        case .system: return L("Sistem")
        }
    }

    var icon: String {
        switch self {
        case .windows: return "rectangle.on.rectangle"
        case .sound: return "speaker.wave.2.fill"
        case .screen: return "camera.viewfinder"
        case .files: return "folder.fill"
        case .finder: return "dock.rectangle"
        case .mouse: return "computermouse.fill"
        case .system: return "gearshape.2.fill"
        }
    }

    /// Gruptaki özellikler, kayıttaki sırayla
    var features: [FeatureID] { FeatureID.allCases.filter { $0.group == self } }
}

/// Denemelerde değiştirilen bağlantılar: çalışan parçalara uygulama, Mouse bayrağı, donanım desteği.
enum FeatureEnv {
    /// Askıya alınan bağlı özellikler ve eski anahtarların taşınması bu kayıtta
    static var defaults: UserDefaults = .standard
    /// false: değişiklik çalışan parçalara (dinleyiciler, ses yolu, motorlar) uygulanmaz
    static var appliesChanges = true
    /// Mouse özelliğinin bayrağı (gerçeği MouseModel'de; açınca motoru başlatır)
    static var mouseGet: () -> Bool = { MainActor.assumeIsolated { MouseModel.shared.config.enabled } }
    static var mouseSet: (Bool) -> Void = { on in MainActor.assumeIsolated { MouseModel.shared.setEnabled(on) } }
    /// Denemelerde donanıma / sisteme bağlı destek sabitlenir
    static var supportOverride: [FeatureID: Bool] = [:]

    static let suspendedKey = "features.suspended"
    static let deepScanLastKey = "deepScan.lastScope"
}

enum FeatureID: String, CaseIterable, Identifiable {
    // Pencereler
    case cmdTab, optTab, grouped, deepScan, browserProfiles, tile, snapBar
    // Ses
    case audioHotkey, appAudio, equalizer, leveler, monitorVolumeKeys
    // Ekran
    case capture, monitors
    // Dosyalar
    case files, filesTabSwitcher, finderReplacement, finderDock, broll
    // Finder ve Dock
    case fileSearch, finderMouseNav, dockDrag
    // Mouse
    case mouse, optionZoom
    // Sistem
    case keepAwake, power, cleanup

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cmdTab: return L("⌘Tab değiştirici")
        case .optTab: return L("⌥Tab önizlemeli değiştirici")
        case .grouped: return L("Gruplu görünüm")
        case .deepScan: return L("Pencereleri her zaman bul")
        case .browserProfiles: return L("Tarayıcı profilleri")
        case .tile: return L("Ekranı böl")
        case .snapBar: return L("Bölme çubuğu")
        case .audioHotkey: return L("Ses cihazı kısayolu")
        case .appAudio: return L("Uygulamaya göre ses cihazı")
        case .equalizer: return L("Ekolayzır")
        case .leveler: return L("Ses dengeleyici")
        case .monitorVolumeKeys: return L("Ses tuşlarıyla monitör sesi")
        case .capture: return L("Ekran görüntüsü ve kayıt")
        case .monitors: return L("Harici monitörler")
        case .files: return L("Dosyalar penceresi")
        case .filesTabSwitcher: return L("Sekme değiştirici")
        case .finderReplacement: return L("Finder yerine Dosyalar")
        case .finderDock: return L("Dock'taki Finder")
        case .broll: return L("B-roll video")
        case .fileSearch: return L("Dosya ara")
        case .finderMouseNav: return L("Finder'da fare tuşları")
        case .dockDrag: return L("Dock'a sürükle-bırak")
        case .mouse: return L("Mouse")
        case .optionZoom: return L("⌥ + tekerlekle yakınlaştır")
        case .keepAwake: return L("Uyanık tut")
        case .power: return L("Pil ve şarj profilleri")
        case .cleanup: return L("Temizlik")
        }
    }

    var icon: String {
        switch self {
        case .cmdTab: return "command"
        case .optTab: return "option"
        case .grouped: return "square.grid.3x1.below.line.grid.1x2"
        case .deepScan: return "scope"
        case .browserProfiles: return "person.crop.circle"
        case .tile: return "rectangle.split.3x1"
        case .snapBar: return "rectangle.topthird.inset.filled"
        case .audioHotkey: return "keyboard"
        case .appAudio: return "app.badge"
        case .equalizer: return "slider.vertical.3"
        case .leveler: return "waveform.path"
        case .monitorVolumeKeys: return "speaker.wave.3.fill"
        case .capture: return "camera.viewfinder"
        case .monitors: return "display.2"
        case .files: return "folder.fill"
        case .filesTabSwitcher: return "rectangle.stack.fill"
        case .finderReplacement: return "arrow.left.arrow.right.square"
        case .finderDock: return "dock.rectangle"
        case .broll: return "film.stack"
        case .fileSearch: return "magnifyingglass"
        case .finderMouseNav: return "computermouse"
        case .dockDrag: return "dock.arrow.up.rectangle"
        case .mouse: return "computermouse.fill"
        case .optionZoom: return "plus.magnifyingglass"
        case .keepAwake: return KeepAwake.symbol
        case .power: return "battery.75percent"
        case .cleanup: return "sparkles"
        }
    }

    var group: FeatureGroup {
        switch self {
        case .cmdTab, .optTab, .grouped, .deepScan, .browserProfiles, .tile, .snapBar: return .windows
        case .audioHotkey, .appAudio, .equalizer, .leveler, .monitorVolumeKeys: return .sound
        case .capture, .monitors: return .screen
        case .files, .filesTabSwitcher, .finderReplacement, .finderDock, .broll: return .files
        case .fileSearch, .finderMouseNav, .dockDrag: return .finder
        case .mouse, .optionZoom: return .mouse
        case .keepAwake, .power, .cleanup: return .system
        }
    }

    /// Ayarlarının durduğu sayfa
    var page: SettingsPage {
        if self == .monitorVolumeKeys { return .screen }   // monitör ayarlarının yanında
        if self == .optionZoom { return .shortcuts }        // ayarı yok; satırı Kısayollar'da (Mouse sayfası açılmasın)
        switch group {
        case .windows: return .switcher
        case .sound: return .audio
        case .screen: return .screen
        case .files: return .files
        case .finder: return .finder
        case .mouse: return .mouse
        case .system: return self == .keepAwake ? .awake : (self == .power ? .power : .cleanup)
        }
    }

    /// O sayfadaki kartın başlığı (Özellikler'den ya da aramadan gelince açılır)
    var cardTitle: String? {
        switch self {
        case .cmdTab: return Profile.cmd.title
        case .optTab: return Profile.opt.title
        case .tile: return L("Ekranı böl")
        case .snapBar, .mouse, .cleanup, .optionZoom: return nil   // bölme çubuğunun ayar kartı yok
        case .monitorVolumeKeys: return FeatureID.monitors.title
        default: return title
        }
    }

    /// Satırın ipucu (kısa açıklama)
    var help: String {
        switch self {
        case .cmdTab: return L("Kapatınca macOS'un kendi ⌘Tab'ı geri gelir")
        case .optTab: return L("Önizlemeli pencere değiştirici")
        case .grouped: return L("⌘Tab'da Tarayıcılar · Projeler · Uygulamalar · Klasörler bölümleri")
        case .deepScan: return L("Diğer masaüstlerindeki ve tam ekrandaki pencereler de ⌘Tab'da")
        case .browserProfiles: return L("⌘Tab kartlarında tarayıcı profilinin rozeti")
        case .tile: return L("⌘< ile pencereleri bölmelere yerleştir")
        case .snapBar: return L("Pencereyi başlığından tutup sürükleyince ekranın üst ortasında küçük bir çıkıntı belirir. Oraya götür, düzen ve bölmeyi seç, bırak: pencere oraya yerleşir (Windows'taki gibi).")
        case .audioHotkey: return L("%@ ile çıkış cihazını değiştir", DeviceStore.shared.hotkeyChoice.symbol)
        case .appAudio: return L("Uygulama öne gelince ses ona atadığın cihaza geçer")
        case .equalizer: return L("Sistemin sesi için 10 bant; sürücü gerekmez")
        case .leveler: return L("Kısık sesi açar, yüksek sesi kısar: her ses aynı yükseklikte")
        case .monitorVolumeKeys: return L("Ses monitörden çıkarken klavyenin ses tuşları monitörün sesini değiştirir")
        case .capture: return "⌘⇧3 · ⌘⇧4 · ⌘⇧5 · ⌘⇧6"
        case .monitors: return L("Menü çubuğunda parlaklık ve ses kaydırıcıları")
        case .files: return L("Missing'in kendi dosya penceresi: sekmeler, Quick Look, sürükle-bırak")
        case .filesTabSwitcher: return L("⌘\" ile sekmeler arasında, ⌘Tab gibi")
        case .finderReplacement: return L("Finder'da göster ve masaüstündeki klasörler Dosyalar'da açılır")
        case .finderDock: return L("Dock'ta Finder'a tıklayınca Dosyalar açılır")
        case .broll: return L("Seçili görsel ve videolardan geçişli kısa video; sağ tık menüsünde")
        case .fileSearch: return L("Finder öndeyken ⌘Space · Spotlight gibi, sadece dosya adları")
        case .finderMouseNav: return L("Farenin yan tuşlarıyla klasörlerde geri / ileri")
        case .dockDrag: return L("Dosyayı Dock'taki uygulamanın üstüne getirince hemen açılır")
        case .mouse: return L("Yumuşak kaydırma · imleç hızı · fare tuşları · uygulamaya göre ayar")
        case .optionZoom: return L("Chrome'da ve Dosyalar'da ⌥ basılıyken tekerlek, trackpad'deki iki parmak gibi yakınlaştırır")
        case .keepAwake: return L("Ekran kapanmasın, Mac uyumasın")
        case .power: return L("Fişten çekince tasarruf, şarja takınca tam performans")
        case .cleanup: return CleanupSection.allCases.map(\.title).joined(separator: " · ")
        }
    }

    /// Aramada eşleşen ek sözcükler (iki dilde; gösterilmez)
    var keywords: String {
        switch self {
        case .cmdTab: return "cmd tab command switcher pencere değiştirici app switcher alt tab"
        case .optTab: return "option alt tab önizleme preview thumbnail switcher değiştirici"
        case .grouped: return "grouped gruplu bölümler sections projeler projects tarayıcılar browsers"
        case .deepScan: return "deep scan masaüstü spaces desktop full screen tam ekran find windows"
        case .browserProfiles: return "browser profile chrome brave edge rozet badge"
        case .tile: return "tile split snap böl bölme layout düzen ⌘<"
        case .snapBar: return "snap bar drag sürükle bölme çubuğu windows"
        case .audioHotkey: return "audio sound output device hotkey shortcut ses çıkış cihaz kısayol hoparlör kulaklık"
        case .appAudio: return "app audio per app uygulama ses cihaz otomatik automatic"
        case .equalizer: return "eq equalizer ekolayzer ekolayzır equaliser bass bas tiz treble preamp kazanç"
        case .leveler: return "leveler loudness normalize dengeleyici ses seviyesi volume level compressor"
        case .monitorVolumeKeys: return "volume keys media keys ses tuşları klavye keyboard monitor monitör hdmi displayport ddc mute sessiz"
        case .capture: return "screenshot screen recording ekran görüntüsü kayıt video capture ⌘⇧3 ⌘⇧4 ⌘⇧5 ⌘⇧6 alıntı kaydırmalı scrolling"
        case .monitors: return "monitor display ddc brightness parlaklık harici external ekran ses volume"
        case .files: return "files finder dosya pencere window file manager quick look"
        case .filesTabSwitcher: return "tab switcher sekme değiştirici"
        case .finderReplacement: return "finder replace default varsayılan yerine reveal göster"
        case .finderDock: return "dock finder icon simge tıklama click"
        case .broll: return "broll b-roll video montaj edit slideshow slayt geçiş transition ken burns"
        case .fileSearch: return "file search spotlight dosya ara arama index indeks ⌘space"
        case .finderMouseNav: return "mouse buttons back forward fare tuş geri ileri finder"
        case .dockDrag: return "dock drag drop sürükle bırak spring loading"
        case .mouse: return "mouse fare scroll kaydırma cursor imleç pointer hız speed smooth yumuşak"
        case .optionZoom: return "zoom yakınlaştır pinch kıstır option alt wheel tekerlek chrome dosyalar files magnify"
        case .keepAwake: return "keep awake caffeine amphetamine sleep uyku uyanık ekran kapanmasın"
        case .power: return "battery power pil şarj güç low power mode tasarruf performans"
        case .cleanup: return "cleanup clean temizlik temizle cache önbellek uninstall kaldır disk memory bellek mole"
        }
    }

    /// Bağlı olduğu özellikler: en az biri açıkken sunulur
    var requires: [FeatureID] {
        switch self {
        case .grouped, .deepScan, .browserProfiles: return [.cmdTab, .optTab]
        case .filesTabSwitcher, .finderReplacement, .finderDock, .broll: return [.files]
        case .monitorVolumeKeys: return [.monitors]
        default: return []
        }
    }

    /// Bu Mac'te / bu macOS'ta çalışır mı
    var isSupported: Bool {
        if let v = FeatureEnv.supportOverride[self] { return v }
        switch self {
        case .equalizer, .leveler:
            // Equalizer.available ile aynı koşul (o ana iş parçacığına bağlı; bu her yerden okunur)
            if #available(macOS 14.2, *) { return true }
            return false
        case .power: return PowerProfiles.supported
        default: return true
        }
    }

    var children: [FeatureID] { FeatureID.allCases.filter { $0.requires.contains(self) } }

    /// Listede ana özelliğinin altında girintili mi (ana özellik başka gruptaysa girinti yok)
    var isNested: Bool { requires.contains { $0.group == group } }

    /// Ana özellik(ler)i açık mı
    var parentOn: Bool { requires.isEmpty || requires.contains { $0.isOn } }

    /// Özellikler listesinde gösterilir mi
    var isOffered: Bool { isSupported && parentOn }

    /// Gerçekten açık mı: destekleniyor, ana özelliği açık ve kendi bayrağı açık
    var isOn: Bool { isSupported && parentOn && rawOn }

    // MARK: Bayraklar (var olan ayarlar)

    var rawOn: Bool {
        switch self {
        case .cmdTab: return Profile.cmd.enabled
        case .optTab: return Profile.opt.enabled
        case .grouped: return Profile.allCases.contains { $0.enabled && $0.grouped && !$0.list }
        case .deepScan: return DeepScanScope.current != .off
        case .browserProfiles: return BrowserProfileSettings.enabled
        case .tile: return TileSettings.enabled
        case .snapBar: return SnapBarSettings.enabled
        case .audioHotkey: return DeviceStore.shared.hotkeyEnabled
        case .appAudio: return DeviceStore.shared.autoSwitchByApp
        case .equalizer: return EQFeature.equalizer
        case .leveler: return EQFeature.leveler
        case .monitorVolumeKeys: return VolumeKeySettings.enabled
        case .capture: return CaptureSettings.enabled
        case .monitors: return MonitorSettings.showInMenu
        case .files: return FilesSettings.enabled
        case .filesTabSwitcher: return FilesSettings.tabSwitcherEnabled
        case .finderReplacement: return UserDefaults.standard.object(forKey: Self.replaceFinderKey) as? Bool ?? false
        case .finderDock: return FinderDockSettings.enabled
        case .broll: return BrollSettingsStore.enabled
        case .fileSearch: return FileSearchSettings.enabled
        case .finderMouseNav: return FinderMouseNav.enabled
        case .dockDrag: return DockDragSettings.enabled
        case .mouse: return FeatureEnv.mouseGet()
        case .optionZoom: return OptionZoomSettings.enabled
        case .keepAwake: return KeepAwakeSettings.enabled
        case .power: return PowerProfileSettings.enabled
        case .cleanup: return CleanupSettings.enabled
        }
    }

    /// FinderReplacement.enabled'ın anahtarı (onun setter'ı sistemi hemen değiştirir; burada yalnız yazılır,
    /// sisteme uygulama apply adımında)
    private static let replaceFinderKey = "files.replaceFinder"

    private func writeRaw(_ on: Bool) {
        switch self {
        case .cmdTab: Profile.cmd.enabled = on
        case .optTab: Profile.opt.enabled = on
        case .grouped:
            if on {
                let p: Profile = Profile.cmd.enabled ? .cmd : .opt
                p.list = false; p.grouped = true; p.previews = true   // gruplu görünüm önizlemelerle tasarlandı
            } else {
                for p in Profile.allCases { p.grouped = false }
            }
        case .deepScan:
            let d = FeatureEnv.defaults
            if on {
                guard DeepScanScope.current == .off else { return }
                let last = DeepScanScope(rawValue: d.string(forKey: FeatureEnv.deepScanLastKey) ?? "") ?? .browsers
                DeepScanScope.current = last == .off ? .browsers : last
            } else {
                if DeepScanScope.current != .off { d.set(DeepScanScope.current.rawValue, forKey: FeatureEnv.deepScanLastKey) }
                DeepScanScope.current = .off
            }
        case .browserProfiles: BrowserProfileSettings.enabled = on
        case .tile: TileSettings.enabled = on
        case .snapBar: SnapBarSettings.enabled = on
        case .audioHotkey: DeviceStore.shared.hotkeyEnabled = on
        case .appAudio: DeviceStore.shared.autoSwitchByApp = on
        case .equalizer: EQFeature.equalizer = on
        case .leveler: EQFeature.leveler = on
        case .monitorVolumeKeys: VolumeKeySettings.enabled = on
        case .capture: CaptureSettings.enabled = on
        case .monitors: MonitorSettings.showInMenu = on
        case .files: FilesSettings.enabled = on
        case .filesTabSwitcher: FilesSettings.tabSwitcherEnabled = on
        case .finderReplacement: UserDefaults.standard.set(on, forKey: Self.replaceFinderKey)
        case .finderDock: FinderDockSettings.enabled = on
        case .broll: BrollSettingsStore.enabled = on
        case .fileSearch: FileSearchSettings.enabled = on
        case .finderMouseNav: FinderMouseNav.enabled = on
        case .dockDrag: DockDragSettings.enabled = on
        case .mouse: FeatureEnv.mouseSet(on)
        case .optionZoom: OptionZoomSettings.enabled = on
        case .keepAwake: KeepAwakeSettings.enabled = on
        case .power: PowerProfileSettings.enabled = on
        case .cleanup: CleanupSettings.enabled = on
        }
    }

    // MARK: Aç / kapa

    private static var suspended: Set<String> {
        // Artık bağlı olmayan (ör. eski sürümde bölme çubuğu) kimlikler yok sayılır
        get { Set((FeatureEnv.defaults.stringArray(forKey: FeatureEnv.suspendedKey) ?? []).filter { FeatureID(rawValue: $0).map { !$0.requires.isEmpty } ?? false }) }
        set {
            if newValue.isEmpty { FeatureEnv.defaults.removeObject(forKey: FeatureEnv.suspendedKey) }
            else { FeatureEnv.defaults.set(newValue.sorted(), forKey: FeatureEnv.suspendedKey) }
        }
    }

    /// Özelliği aç / kapat; bağlı özellikleri askıya al ya da geri getir, çalışan parçalara uygula
    func set(_ on: Bool, model: SettingsModel?) {
        guard isSupported else { return }
        var changed: Set<FeatureID> = []
        var susp = Self.suspended
        susp.remove(rawValue)   // elle açıldı ya da kapandı: artık askıda değil
        if rawOn != on { writeRaw(on); changed.insert(self) }
        if on {
            Self.resume(childrenOf: self, &susp, &changed)
        } else {
            Self.suspend(childrenOf: self, &susp, &changed)
        }
        Self.suspended = susp
        Self.apply(changed, model: model)
    }

    /// Kapanan özelliğe bağlı, başka açık ana özelliği kalmamış açık özellikler kapanır ve hatırlanır
    private static func suspend(childrenOf f: FeatureID, _ susp: inout Set<String>, _ changed: inout Set<FeatureID>) {
        for c in f.children where !c.parentOn && c.rawOn {
            susp.insert(c.rawValue)
            c.writeRaw(false)
            changed.insert(c)
            suspend(childrenOf: c, &susp, &changed)
        }
    }

    /// Açılan özelliğin askıdaki bağlı özellikleri geri gelir
    private static func resume(childrenOf f: FeatureID, _ susp: inout Set<String>, _ changed: inout Set<FeatureID>) {
        for c in f.children where susp.contains(c.rawValue) {
            susp.remove(c.rawValue)
            if !c.rawOn { c.writeRaw(true); changed.insert(c) }
            resume(childrenOf: c, &susp, &changed)
        }
    }

    /// Değişen bayrakları çalışan parçalara uygula (denemelerde kapalı)
    static func apply(_ ids: Set<FeatureID>, model: SettingsModel?) {
        guard !ids.isEmpty else { model?.refresh(); return }
        guard FeatureEnv.appliesChanges else { model?.refresh(); return }
        MainActor.assumeIsolated {
            for id in ids {
                switch id {
                case .cmdTab: model?.onNativeTabChanged(); model?.onPreviewsChanged()
                case .optTab, .grouped: model?.onPreviewsChanged()
                case .deepScan: model?.onDeepScanChanged()
                case .tile: model?.onShortcutsChanged()
                case .snapBar: model?.onSnapBarChanged()
                case .capture: model?.onShortcutsChanged(); model?.onPreviewsChanged()
                case .audioHotkey: model?.onHotkeyChanged()
                case .equalizer, .leveler: Equalizer.shared.apply()
                case .monitors:
                    if MonitorSettings.showInMenu { Monitors.shared.refresh(rescan: true) }
                    VolumeControl.shared.reevaluate()
                case .monitorVolumeKeys: VolumeControl.shared.reevaluate()   // ses tuşları kapıda açılır / kapanır
                case .optionZoom:
                    OptionZoomController.shared.refresh()   // süren hareket biter, kaydırma yakalayıcısı kurulur / kapanır
                case .files: model?.onFilesChanged()
                case .finderReplacement: FinderReplacement.apply()
                case .finderDock: FinderDockClick.shared.apply()
                case .fileSearch: model?.onFileSearchChanged()
                case .dockDrag: model?.onDockDragChanged()
                case .keepAwake: model?.onKeepAwakeChanged()
                case .power: model?.onPowerChanged()
                case .browserProfiles, .appAudio, .filesTabSwitcher, .finderMouseNav, .mouse, .cleanup, .broll: break
                }
            }
            MenuBarLayoutStore.shared.objectWillChange.send()   // panel ve Menü Çubuğu sayfası yeni duruma göre
        }
        model?.refresh()
    }
}

// MARK: - Sayfaların görünürlüğü

extension SettingsPage {
    /// Kenar çubuğunda görünür mü: özellik sayfası ancak içindeki bir özellik açıkken
    var isVisible: Bool {
        switch self {
        case .switcher, .audio, .screen, .files, .finder, .mouse, .awake, .power, .cleanup:
            return FeatureID.allCases.contains { $0.page == self && $0.isOn }
        case .shortcuts:
            // Canlı sahnesi olmayan kısayollar da (Fare, Dock, Finder) sayfada listelenir
            return !ShortcutCatalog.groups().isEmpty
        default:
            return true
        }
    }
}

// MARK: - Eski sekme anahtarlarının taşınması (4.x: section.<sekme>.enabled / .saved)

enum FeatureMigration {
    static let oldTabs = ["switcher", "sound", "screen", "files", "quick"]

    /// Bir kez: kapalı sekmenin içindekiler zaten kapalı; kalanları da kapat, eski anahtarları sil
    static func run(defaults d: UserDefaults = FeatureEnv.defaults, layout: MenuBarLayoutStore = .shared) {
        for tab in oldTabs {
            let flag = "section.\(tab).enabled", saved = "section.\(tab).saved"
            guard d.object(forKey: flag) != nil || d.object(forKey: saved) != nil else { continue }
            if d.object(forKey: flag) as? Bool == false {
                switch tab {
                case "quick":
                    EQFeature.equalizer = false
                    EQFeature.leveler = false
                    // Sekme kapatılırken ekolayzır / dengeleyici kapatılıp eski hali saklanmıştı. Genel bayrak artık
                    // kapalı tutuyor: cihaz ayarına eski hali yazılsın (cihaza göre ayara taşınmadan önce), özellik
                    // açılınca 4.5.3'teki gibi kapatmadan önceki ses geri gelsin.
                    if !d.bool(forKey: EQProfileStore.migratedKey),
                       let s = d.dictionary(forKey: saved) as? [String: Bool] {
                        if let v = s["eq"] { d.set(v, forKey: "eq.enabled") }
                        if let v = s["leveler"] { d.set(v, forKey: "leveler.enabled") }
                    }
                case "sound":
                    layout.setOn(section: .audio, false)
                default: break
                }
            }
            d.removeObject(forKey: flag)
            d.removeObject(forKey: saved)
        }
    }
}

// MARK: - Görünüm

struct FeaturesPage: View {
    @ObservedObject var model: SettingsModel

    /// İki sütun: soldakiler ve sağdakiler (satır sayıları dengeli)
    private static let left: [FeatureGroup] = [.windows, .screen, .files]
    private static let right: [FeatureGroup] = [.sound, .finder, .mouse, .system]

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            column(Self.left)
            column(Self.right)
        }
    }

    private func column(_ groups: [FeatureGroup]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(groups.filter { g in g.features.contains(where: \.isSupported) }) { g in
                FeatureGroupBlock(group: g, model: model)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

struct FeatureGroupBlock: View {
    let group: FeatureGroup
    @ObservedObject var model: SettingsModel

    var body: some View {
        let rows = group.features.filter(\.isOffered)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: group.icon).font(.system(size: 10, weight: .semibold))
                Text(group.title.uppercased(with: Locale(identifier: AppLanguage.active.rawValue))).font(.system(size: 10.5, weight: .bold))
            }
            .foregroundStyle(.white.opacity(0.45))
            .padding(.leading, 4)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element) { i, f in
                    if i > 0 { Divider().opacity(0.3).padding(.leading, f.isNested ? 58 : 40) }
                    FeatureRow(feature: f, model: model)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 1))
        }
    }
}

struct FeatureRow: View {
    let feature: FeatureID
    @ObservedObject var model: SettingsModel
    @State private var hover = false

    var body: some View {
        let on = feature.isOn
        let nested = feature.isNested
        HStack(spacing: 9) {
            Image(systemName: feature.icon)
                .font(.system(size: nested ? 10 : 11, weight: .semibold))
                .frame(width: nested ? 20 : 24, height: nested ? 20 : 24)
                .background(RoundedRectangle(cornerRadius: nested ? 6 : 7, style: .continuous)
                    .fill(on ? Brand.red.opacity(nested ? 0.6 : 0.85) : Color.white.opacity(0.10)))
                .foregroundStyle(on ? Color.white : Color.white.opacity(0.5))
            Button {
                guard on else { return }
                model.open(feature.page, card: feature.cardTitle)
            } label: {
                HStack(spacing: 4) {
                    Text(feature.title)
                        .font(.system(size: nested ? 12 : 12.5, weight: nested ? .regular : .medium))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                    if on && hover {
                        Image(systemName: "chevron.right").font(.system(size: 8.5, weight: .bold)).opacity(0.6)
                    }
                }
                .foregroundStyle(.white.opacity(on ? (hover ? 1 : 0.9) : 0.55))
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hover = $0 }
            BrandToggle(isOn: Binding(get: { feature.isOn }, set: { feature.set($0, model: model) }))
        }
        .padding(.leading, nested ? 18 : 0)
        .padding(.vertical, 4)
        .help(feature.help)
    }
}

// MARK: - Özellik iste

enum FeatureRequest {
    static var url: URL {
        URL(string: "https://github.com/\(UpdateConfig.repo)/issues/new?template=feature_request.yml")!
    }
}

struct RequestPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                Image(nsImage: Brand.leaf).resizable().frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("Mac'te sana ne eksik?")).font(.system(size: 18, weight: .bold))
                    Text(L("Unutulmuş, yarım kalmış ya da hiç olmamış bir özellik mi var? Bize yaz, Missing'e ekleyelim."))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.white.opacity(0.65))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                tip("lightbulb.fill", L("Neyi istediğini ve Mac'te şu an nasıl yaptığını yaz."))
                tip("keyboard", L("Bir kısayol aklındaysa onu da ekle."))
                tip("hand.thumbsup.fill", L("Başkasının önerisi hoşuna gittiyse 👍 ver: en çok istenenler önce gelir."))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.06)))
            HStack(spacing: 10) {
                Button(L("Özellik öner")) { NSWorkspace.shared.open(FeatureRequest.url) }
                    .buttonStyle(BrandButtonStyle())
                Button(L("Önerilere bak")) {
                    NSWorkspace.shared.open(URL(string: "https://github.com/\(UpdateConfig.repo)/issues?q=label%3Aidea")!)
                }
                .buttonStyle(GlassButtonStyle())
            }
            Text(L("GitHub'da açılır; bir GitHub hesabı gerekir."))
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.4))
        }
    }

    private func tip(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).font(.system(size: 12)).foregroundStyle(Brand.red).frame(width: 18)
            Text(text).font(.system(size: 12)).foregroundStyle(.white.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
