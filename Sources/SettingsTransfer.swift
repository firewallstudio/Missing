import Cocoa
import SwiftUI
import CryptoKit
import IOKit
import UniformTypeIdentifiers

// MARK: - Ayarları Taşı (Ayarlar › Ayarları Taşı)
//
// Bütün kurulum tek dosyada: "Missing Ayarları.missingsettings". Başka bir Mac'te içe aktarınca ayarlar
// olduğu gibi gelir ve Missing yeniden açılır (her parça ayarı açılışta okur: canlı uygulamaktan daha güvenli).
//
// Dosya biçimi: XML property list (PropertyListSerialization). UserDefaults'ta kullanılan bütün türleri
// (Bool, Int, Double, String, Data, Date, dizi, sözlük) kayıpsız taşır, anahtarları sıralı yazar (diff alınabilir),
// metin düzenleyicide okunur. Üst düzey:
//   format         "com.firewallstudio.missing.settings"
//   formatVersion  1 (daha yenisi reddedilir, eskisi göç ettirilir)
//   appVersion     dışa aktaran Missing'in sürümü
//   exportedAt     tarih
//   machineNonce   her dışa aktarmada yeni rastgele sayı
//   machineProof   HMAC-SHA256(anahtar: donanım UUID'si, ileti: nonce), 16 bayt. Yalnızca dosyayı yazan Mac yeniden
//                  hesaplayıp eşleştirebilir ("aynı Mac mi"); iki dosya aynı Mac'e bağlanamaz, UUID yazılmaz
//   known          dışa aktaranın bildiği taşınır anahtarlar (dosyada olmayan ama bilinen ayar varsayılana döner;
//                  eski bir sürümün hiç bilmediği yeni anahtarlara dokunulmaz)
//   settings       anahtar → değer (plist türleriyle)
//   json           anahtar → metin: JSON olan Data değerleri okunabilsin diye metin olarak
//
// Ev klasörü: yalnızca yol tutan anahtarlarda, yolun başladığı her yerde (dizenin başı, "|" ardı, file:// ardı, JSON
// içinde her yerde, yüzde kodlu biçim dahil) işaretle yazılır ve içe aktarırken o Mac'in ev klasörüne açılır:
//   düz değerlerde "~" (düz "~" karakteri "~~" olarak kaçar; yüzde kodlu ev "~P~"),
//   JSON metninde "~" (JSONEncoder'ın "\/" biçimi), "~U~" (düz "/"), "~P~" / "~Q~" (yüzde kodlu); JSON'daki düz "~" ~ olur.

@MainActor enum SettingsTransfer {

    // MARK: Sınıflar ve izin listesi

    /// Bir ayarın dosyadaki yeri
    enum Travel: String {
        /// Her zaman taşınır
        case portable
        /// Cihaza bağlı ama o cihaz olmayan Mac'te zararsız (ses cihazları, ekolayzır, monitör, fare): taşınır;
        /// dosyada yoksa hedefteki bilgi kalır
        case device
        /// Bu Mac'in kablolaması, çalışma durumu, geçmiş ya da göç işareti: asla taşınmaz, içe aktarırken dokunulmaz
        case never
        /// Göç işareti: taşınmaz; tetikleyen anahtar içe aktarılınca true yazılır (eski göç yeni ayarın üstüne yeniden çalışmasın)
        case marker
    }

    /// Beklenen plist türü (içe aktarırken denetlenir; uymazsa dosya reddedilir)
    enum Kind: String { case bool, number, string, data, date, stringArray, array, dict }

    /// Yol tutan değerlerin biçimi
    enum PathShape {
        case array, dictKeys, pathToPaths, scopedArray, json
        /// Dizi; bu önekle başlayan öğelerin geri kalanı yol ("fav:" + yol), ötekiler olduğu gibi
        case prefixedArray(String)
    }

    /// Türün ötesinde değer denetimi: geçmeyen anahtar atlanır (sayılır), sayılar arayüzün verebileceği aralığa çekilir
    enum Rule {
        case none
        /// Aralık; integer: tam sayı yazılır
        case range(ClosedRange<Double>, integer: Bool)
        /// Seçicinin değerleri: en yakını
        case oneOf([Int])
        /// Bilinen ham değerler
        case strings([String])
        /// FeatureID ham değerleri (bilinmeyenler düşer)
        case featureIDs
        /// [ad: sayı ≥ 0]
        case counts
        /// MediaEditorTimelineHeight: ["broll"|"plain": 0...10000]
        case timelineHeights
        /// ShortcutBindings.sanitized; hiçbir şey kalmazsa anahtar silinir
        case shortcuts
        /// Ekran çekimi klasörü: ev klasöründe, var olan, ~/Library ve ~/Public dışında
        case captureFolder
        /// Yol tutan değer: ev klasöründe (~/Library hariç) ya da takılı bir diskte
        case paths(PathShape)

        var holdsPaths: Bool {
            switch self { case .captureFolder, .paths: return true; default: return false }
        }
    }

    struct Entry {
        /// Tam anahtar ya da "*" ile biten önek (öneklerin hepsi "never")
        let pattern: String
        let travel: Travel
        let kind: Kind
        let why: String
        var rule: Rule = .none
        /// marker için: hangi anahtar içe aktarılınca yazılır ("*": her içe aktarmada)
        var trigger: String? = nil

        var isPrefix: Bool { pattern.hasSuffix("*") }
        func matches(_ key: String) -> Bool {
            isPrefix ? key.hasPrefix(String(pattern.dropLast())) : key == pattern
        }
    }

    private static func p(_ k: String, _ kind: Kind, _ why: String, _ rule: Rule = .none) -> Entry {
        Entry(pattern: k, travel: .portable, kind: kind, why: why, rule: rule)
    }
    private static func dev(_ k: String, _ kind: Kind, _ why: String, _ rule: Rule = .none) -> Entry {
        Entry(pattern: k, travel: .device, kind: kind, why: why, rule: rule)
    }
    private static func never(_ k: String, _ why: String) -> Entry { Entry(pattern: k, travel: .never, kind: .data, why: why) }
    private static func marker(_ k: String, after trigger: String, _ why: String) -> Entry {
        Entry(pattern: k, travel: .marker, kind: .bool, why: why, trigger: trigger)
    }

    /// ⌘Tab ve ⌥Tab'ın ayrı ayarları (Switcher.Profile ve Favorites)
    private static let profileEntries: [Entry] = ["cmd", "opt"].flatMap { pr -> [Entry] in
        ["enabled", "previews", "showMinimized", "list", "grouped"].map { p("\(pr).\($0)", .bool, "switcher option") }
        + [p("\(pr).appFilter", .string, "switcher app filter (bundle id)"),
           p("\(pr).favorites.own", .bool, "switcher sidebar"),
           p("\(pr).favorites.finder", .bool, "switcher sidebar"),
           p("\(pr).favorites.files", .bool, "switcher sidebar"),
           p("\(pr).favorites.files.hidden", .stringArray, "switcher sidebar sections"),
           p("\(pr).favorites.folders", .stringArray, "favourite folders", .paths(.array))]
    }

    /// Ekran çekimi türlerinin klasörleri (yalnızca gerçek türler; başka sonek yazılmaz)
    private static let captureFolderEntries: [Entry] = CaptureKind.allCases.map {
        p($0.folderKey, .string, "save folder for this capture kind", .captureFolder)
    }

    /// Bütün anahtarlar. Yeni bir ayar eklenince buraya da eklenmeli (denemeler kaynaktaki her anahtarı burada arar).
    static let table: [Entry] = [
        // Genel
        p("app.language", .string, "app language", .strings(AppLanguage.allCases.map(\.rawValue))),
        p("update.auto", .bool, "automatic updates"),
        p("features.suspended", .stringArray, "child features remembered while their parent is off", .featureIDs),
        p("shortcuts.bindings", .data, "user-edited global shortcuts (sanitized by ShortcutBindings)", .shortcuts),
        // Pencereler
        p("favorites.own", .bool, "pre-2.4 shared switcher setting, still the fallback default"),
        p("favorites.finder", .bool, "pre-2.4 shared switcher setting, still the fallback default"),
        p("favorites.folders", .stringArray, "pre-2.4 shared favourite folders, still the fallback default", .paths(.array)),
        p("deepScan", .string, "find windows on other Spaces: scope (feature flag)", .strings(DeepScanScope.allCases.map(\.rawValue))),
        p("deepScan.extra", .stringArray, "extra apps for the deep scan (bundle ids)"),
        p("deepScan.lastScope", .string, "scope restored when the feature is turned back on", .strings(DeepScanScope.allCases.map(\.rawValue))),
        p("browserProfiles.enabled", .bool, "feature flag"),
        p("browserProfiles.labels", .dict, "custom names for browser profiles"),
        p("groups.bigFolders", .bool, "grouped view option"),
        p("groups.projectNames", .bool, "grouped view option"),
        p("groups.projectApps.added", .stringArray, "grouped view: apps added to Projects (bundle ids)"),
        p("groups.projectApps.removed", .stringArray, "grouped view: apps removed from Projects (bundle ids)"),
        p("tile.enabled", .bool, "feature flag"),
        p("tile.autoFill", .bool, "split screen option"),
        p("tile.askMonitor", .bool, "split screen option"),
        p("tile.gap", .number, "split screen gap (slider 0...24)", .range(0...24, integer: false)),
        p("snapBar.enabled", .bool, "feature flag"),
        p("snapBar.usage", .dict, "layout use counts (orders the snap bar)", .counts),
        // Ses
        p("hotkey.enabled", .bool, "feature flag"),
        p("autoSwitchByApp", .bool, "feature flag"),
        p("mode", .string, "audio hotkey mode", .strings(["cycle", "panel"])),
        p("hotkeyChoice", .string, "audio hotkey", .strings(["cmdShift", "cmdCaps"])),
        p("showHUD", .bool, "audio HUD"),
        p("selectOnRelease", .bool, "audio switcher option"),
        p("keepCapsLock", .bool, "audio switcher option"),
        p("panelShowAll", .bool, "audio panel option"),
        p("feature.equalizer", .bool, "feature flag"),
        p("feature.leveler", .bool, "feature flag"),
        p("monitorVolumeKeys.enabled", .bool, "feature flag"),
        dev("knownDevices", .data, "audio devices seen (uid, name, symbol); unknown uids are ignored, same-named devices are re-matched on a new port"),
        dev("cycleUIDs", .stringArray, "audio devices in the hotkey cycle (uids)"),
        dev("panelUIDs", .stringArray, "audio devices shown in the panel (uids)"),
        dev("appAudio", .dict, "app → audio device (bundle id → uid)"),
        dev("eq.profiles", .data, "equalizer / leveler per audio device (uid → profile)"),
        never("lastSelectedUID", "mirrors this Mac's current output device (runtime)"),
        never("eq.enabled", "pre-profile EQ, only read by a one-time migration"),
        never("eq.gains", "pre-profile EQ, only read by a one-time migration"),
        never("eq.preamp", "pre-profile EQ, only read by a one-time migration"),
        never("leveler.enabled", "pre-profile leveler, only read by a one-time migration"),
        never("leveler.level", "pre-profile leveler, only read by a one-time migration"),
        marker("eq.profiles.migrated", after: "eq.profiles", "imported profiles are already migrated"),
        // Ekran
        p("capture.enabled", .bool, "feature flag"),
        p("capture.key.screen", .bool, "capture shortcut on/off"),
        p("capture.key.area", .bool, "capture shortcut on/off"),
        p("capture.key.video", .bool, "capture shortcut on/off"),
        p("capture.key.scroll", .bool, "capture shortcut on/off"),
        p("capture.clipboard", .bool, "capture option"),
        p("capture.sound", .bool, "capture option"),
        p("capture.soundVolume", .number, "capture option", .range(0.05...1, integer: false)),
        p("capture.fps", .number, "recording option (30 / 60)", .oneOf([30, 60])),
        p("capture.quality", .number, "recording option", .range(0...3, integer: true)),
        p("capture.maxQuality", .bool, "old quality setting, still the fallback"),
        p("capture.format", .string, "recording option", .strings(VideoFormat.allCases.map(\.rawValue))),
        p("capture.audio", .bool, "recording option"),
        p("capture.cursor", .bool, "recording option"),
        p("monitors.menu", .bool, "feature flag (applied through MonitorSettings.showInMenu: turning it off brings parked displays back)"),
        dev("monitors.profiles", .data, "monitor input profiles by EDID identity; on another Mac the \"this Mac\" input and park-on-other-input are not carried over"),
        never("monitors.parked", "displays this Mac currently treats as off (runtime)"),
        never("monitors.trustedDisplays", "displays confirmed on this Mac's wiring"),
        // Dosyalar
        p("files.enabled", .bool, "feature flag"),
        p("files.tabSwitcher", .bool, "feature flag"),
        p("files.tabSwitcher.list", .bool, "tab switcher option"),
        p("files.tabSwitcher.favorites", .bool, "tab switcher option"),
        p("files.tabSwitcher.contents", .bool, "tab switcher option"),
        p("files.replaceFinder", .bool, "feature flag (applied through FinderReplacement.enabled: writes the system file viewer)"),
        p("files.finderDockClick", .bool, "feature flag"),
        p("files.broll.enabled", .bool, "feature flag"),
        p("files.folderSizes", .bool, "Files option"),
        p("files.showHidden", .bool, "Files option"),
        p("files.viewMode", .string, "Files option", .strings(["list", "grid", "columns"])),
        p("files.preview", .bool, "Files option"),
        p("files.sidebar", .bool, "Files option"),
        p("files.sidebarHidden", .stringArray, "Files sidebar: hidden sections and favourites (\"fav:\" + path)", .paths(.prefixedArray("fav:"))),
        p("files.theme", .string, "Files theme (also read by Missing Video)", .strings(FilesTheme.allCases.map(\.rawValue))),
        p("files.gridIconSize", .number, "Files icon size", .range(32...256, integer: false)),
        p("files.pinned", .stringArray, "pinned folders", .paths(.array)),
        p("files.folderView", .dict, "view mode per folder (path → mode)", .paths(.dictKeys)),
        p("files.sidebarGroups", .data, "custom sidebar groups (titles and folder paths)", .paths(.json)),
        p("files.sidebarExpanded", .stringArray, "open sidebar folders (\"scope|path\")", .paths(.scopedArray)),
        p("files.sidebarCollapsedSections", .stringArray, "Files sidebar sections"),
        p("files.sidebarShownChildren", .dict, "sidebar subfolders shown (path → paths)", .paths(.pathToPaths)),
        p("files.sidebarOrder", .stringArray, "Files sidebar section order"),
        p("MediaEditorTimelineHeight", .dict, "media editor layout", .timelineHeights),
        p("video.separateApp", .bool, "B-roll editor opens as Missing Video"),
        never("files.lastTabs", "session: open tabs on this Mac"),
        never("files.lastSelectedTab", "session: selected tab"),
        never("files.recentFolders", "history (private, and not a setting)"),
        // Finder ve Dock
        p("fileSearch.enabled", .bool, "feature flag"),
        p("finderMouseNav.enabled", .bool, "feature flag"),
        p("dockDrag.enabled", .bool, "feature flag"),
        never("fileSearch.picks", "history: typed queries and chosen files"),
        never("fileSearch.recents", "history: recently opened files"),
        // Mouse
        dev("mouse.config", .data, "Mouse settings incl. the feature flag, per-device / per-display / per-app layers (app paths)", .paths(.json)),
        p("optionZoom.enabled", .bool, "feature flag"),
        marker("mouse.autoImported", after: "mouse.config", "turning Mouse on later must not overwrite the imported settings with other mouse apps'"),
        // Sistem
        p("keepAwake.enabled", .bool, "feature flag"),
        p("keepAwake.allowDisplaySleep", .bool, "keep awake option"),
        p("keepAwake.defaultMinutes", .number, "keep awake option", .oneOf(KeepAwakeDuration.allCases.map(\.rawValue))),
        p("keepAwake.key", .bool, "keep awake option"),
        p("keepAwake.startAtLaunch", .bool, "keep awake option"),
        p("keepAwake.onlyOnPower", .bool, "keep awake option"),
        p("keepAwake.batteryStop", .bool, "keep awake option"),
        p("keepAwake.batteryThreshold", .number, "keep awake option", .oneOf([10, 20, 30, 50])),
        p("keepAwake.lidStop", .bool, "keep awake option"),
        p("keepAwake.lidAwake", .bool, "keep awake option"),
        p("keepAwake.lidPowerOnly", .bool, "keep awake option"),
        p("keepAwake.lidLimitMinutes", .number, "keep awake option", .oneOf([0, 30, 60, 120, 300])),
        p("keepAwake.notch", .bool, "keep awake option"),
        never("keepAwake.sleepDisabledByUs", "runtime: this Mac's pmset state"),
        p("power.enabled", .bool, "feature flag"),
        p("power.auto", .bool, "power profile option"),
        p("cleanup.enabled", .bool, "feature flag"),
        // Menü çubuğu
        dev("menuBar.layout", .data, "panel sections and tiles, plus chosen audio devices (uids)"),
        // Kurulum, göç ve durum
        never("onboarding.done", "written only by a successful import (the setup is then complete)"),
        never("onboarding.asked.*", "which permission panes were opened on this Mac"),
        marker("migratedFromGlassTabAudioHop", after: "*", "the one-time copy from the old apps must not fill keys an import reset"),
        marker("tile.gap.v2", after: "tile.gap", "imported gap is already migrated (else a gap of 8 would be reset to 0)"),
        never("update.notified", "which update this Mac already announced"),
        never("permissions.quiet", "features that never asked for a permission on this Mac before 4.10 (this Mac's permission history)"),
        marker("permissions.migrated410", after: "*", "the 4.10 first-launch step must not turn imported features off"),
        never("section.*", "4.x tab switches, only read by a one-time migration"),
    ] + profileEntries + captureFolderEntries

    /// Anahtarın kaydı (tam anahtar önekten önce gelir)
    static func entry(for key: String) -> Entry? {
        table.first { !$0.isPrefix && $0.pattern == key } ?? table.first { $0.isPrefix && $0.matches(key) }
    }

    /// Ayarlayıcısı sistemde de bir şey değiştiren anahtarlar: ham yazılmaz, sonunda ayarlayıcısıyla uygulanır
    nonisolated static let replaceFinderKey = "files.replaceFinder"
    nonisolated static let monitorsMenuKey = "monitors.menu"
    nonisolated static let filesEnabledKey = "files.enabled"
    nonisolated static let monitorProfilesKey = "monitors.profiles"
    nonisolated static let onboardingKey = "onboarding.done"

    // MARK: Ortam (denemelerde değiştirilir)

    /// İçe aktarmadan önce sorulan (Ayarlar sayfasından; ilk kurulumda sorulmaz)
    struct Confirmation: Equatable {
        let changing: Int
        let otherMac: Bool
        let fileViewerChanges: Bool

        var title: String { L("Ayarlar değişsin mi?") }
        var message: String {
            var lines = [L("%d ayar bu dosyadakilerle değişecek.", changing)]
            if otherMac { lines.append(L("Başka bir Mac'ten.")) }
            if fileViewerChanges { lines.append(L("Varsayılan dosya görüntüleyici değişecek.")) }
            return lines.joined(separator: "\n")
        }
    }

    struct Environment {
        var defaults: UserDefaults = .standard
        /// persistentDomain(forName:) için alan adı
        var domain: String = Bundle.main.bundleIdentifier ?? AppResources.mainID
        var home: String = NSHomeDirectory()
        var appVersion: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        var now: () -> Date = { Date() }
        /// HMAC anahtarı: donanım UUID'si (dosyaya hiç yazılmaz)
        var machineKey: () -> Data = { SettingsTransfer.hardwareKey() }
        /// Her dışa aktarmada yeni rastgele sayı
        var nonce: () -> Data = { Data((0..<16).map { _ in UInt8.random(in: 0...255) }) }
        var directoryExists: (String) -> Bool = { path in
            var isDir: ObjCBool = false
            return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
        }
        var readFile: (URL) throws -> Data = { url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if size > SettingsTransfer.maxFileSize { throw TransferError.tooLarge }
            return try Data(contentsOf: url)
        }
        var writeFile: (Data, URL) throws -> Void = { data, url in try data.write(to: url, options: .atomic) }
        /// Geri al kaydı (Application Support/Missing)
        var undoURL: URL = {
            let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Missing", isDirectory: true)
            return dir.appendingPathComponent("Settings Undo.plist")
        }()
        /// Dosya seçici: nil = vazgeçildi
        var pickImport: @MainActor (NSWindow?, @escaping (URL?) -> Void) -> Void = { w, done in SettingsTransfer.runOpenPanel(w, done) }
        var pickExport: @MainActor (NSWindow?, String, @escaping (URL?) -> Void) -> Void = { w, name, done in SettingsTransfer.runSavePanel(w, name, done) }
        /// İçe aktarma onayı (NSAlert)
        var confirm: @MainActor (NSWindow?, Confirmation, @escaping (Bool) -> Void) -> Void = { w, c, done in SettingsTransfer.runConfirm(w, c, done) }
        /// Ekran kaydı sürüyor mu (sürerken çıkış ertelenir, yeniden açılış Missing'i kapalı bırakabilir)
        var isRecording: @MainActor () -> Bool = { SettingsTransfer.captureIsRecording() }
        /// Kısayol ayarlarını ayıkla (bilinen kimlikler, geçerli ve çakışmayan tuşlar); nil: hiçbir şey kalmadı
        var sanitizeShortcuts: @MainActor (Data) -> Data? = { ShortcutBindings.sanitized($0) }
        /// Sistemi de değiştiren ayarlayıcılar (yalnızca değer değiştiyse çağrılır)
        var setReplaceFinder: @MainActor (Bool) -> Void = { FinderReplacement.enabled = $0 }
        var applyFileViewer: @MainActor () -> Void = { FinderReplacement.apply() }
        var setMonitorsMenu: @MainActor (Bool) -> Void = { MonitorSettings.showInMenu = $0 }
        /// Her anahtar yazılmadan hemen önce (denemelerde yarıda hata için)
        var willWrite: (String) throws -> Void = { _ in }
        /// İçe aktarmadan sonra Missing'i yeniden aç
        var relaunch: @MainActor () -> Void = { Updater.relaunchApp() }
        /// Bekleme (denemelerde hemen)
        var after: (Double, @escaping @MainActor () -> Void) -> Void = { s, f in
            DispatchQueue.main.asyncAfter(deadline: .now() + s) { MainActor.assumeIsolated { f() } }
        }
    }

    static var env = Environment()

    nonisolated static let formatID = "com.firewallstudio.missing.settings"
    nonisolated static let formatVersion = 1
    nonisolated static let fileExtension = "missingsettings"
    nonisolated static let maxFileSize = 8 * 1024 * 1024
    /// Tek bir değerin üst sınırı (en büyük gerçek blob birkaç KB)
    nonisolated static let maxValueSize = 512 * 1024
    /// Geri al bu kadar süre sunulur (sonra kayıt silinir: aylar sonra her şeyi sessizce geri almasın)
    nonisolated static let undoLifetime: TimeInterval = 24 * 3600
    /// Durum satırı görünsün diye yeniden açılıştan önceki kısa bekleme
    nonisolated static let relaunchDelay = 0.6

    enum TransferError: Error, Equatable {
        case empty, tooLarge, notSettingsFile, newerFormat(Int), wrongType(String), nothingToImport
        case readFailed(String), writeFailed(String), applyFailed(String), noUndo, recording

        var message: String {
            switch self {
            case .empty: return L("Dosya boş")
            case .tooLarge: return L("Dosya çok büyük")
            case .notSettingsFile: return L("Bu bir Missing ayar dosyası değil")
            case .newerFormat: return L("Dosya daha yeni bir Missing'den. Önce Missing'i güncelle.")
            case .wrongType(let k): return L("Dosya bozuk: %@", k)
            case .nothingToImport: return L("Dosyada alınacak ayar yok")
            case .readFailed(let e): return L("Okunamadı: %@", e)
            case .writeFailed(let e): return L("Kaydedilemedi: %@", e)
            case .applyFailed: return L("Ayarlar yazılamadı, öncekiler geri yüklendi")
            case .noUndo: return L("Geri alınacak bir içe aktarma yok")
            case .recording: return L("Kayıt sürerken içe aktarılamaz")
            }
        }
    }

    // MARK: Bu Mac mi (HMAC)

    /// Donanım UUID'si: yalnızca HMAC anahtarı, hiçbir yere yazılmaz
    nonisolated static func hardwareKey() -> Data {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        defer { if service != 0 { IOObjectRelease(service) } }
        let uuid = (service != 0 ? IORegistryEntryCreateCFProperty(service, kIOPlatformUUIDKey as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? String : nil) ?? ""
        return Data(uuid.utf8)
    }

    /// HMAC-SHA256(anahtar, nonce), ilk 16 bayt, onaltılık. Anahtar yoksa boş (hiçbir zaman "aynı Mac" sayılmaz).
    nonisolated static func proof(nonce: Data, key: Data) -> String {
        guard !key.isEmpty else { return "" }
        let mac = HMAC<SHA256>.authenticationCode(for: nonce, using: SymmetricKey(data: key))
        return Data(mac).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    nonisolated static func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined() }
    nonisolated static func unhex(_ s: String) -> Data? {
        guard s.count % 2 == 0, s.count <= 128 else { return nil }
        var out = Data(), i = s.startIndex
        while i < s.endIndex {
            let j = s.index(i, offsetBy: 2)
            guard let b = UInt8(s[i..<j], radix: 16) else { return nil }
            out.append(b); i = j
        }
        return out
    }

    // MARK: Plist türü

    static func kind(of v: Any) -> Kind? {
        let t = CFGetTypeID(v as CFTypeRef)
        if t == CFBooleanGetTypeID() { return .bool }
        if t == CFNumberGetTypeID() { return .number }
        if t == CFStringGetTypeID() { return .string }
        if t == CFDataGetTypeID() { return .data }
        if t == CFDateGetTypeID() { return .date }
        if t == CFArrayGetTypeID() { return .array }
        if t == CFDictionaryGetTypeID() { return .dict }
        return nil
    }

    static func conforms(_ v: Any, to k: Kind) -> Bool {
        guard let actual = kind(of: v) else { return false }
        switch k {
        case .stringArray:
            guard actual == .array, let a = v as? [Any] else { return false }
            return a.allSatisfy { kind(of: $0) == .string }
        case .array: return actual == .array
        default: return actual == k
        }
    }

    /// Değerin kabaca boyutu (üst sınır denetimi)
    static func size(of v: Any) -> Int {
        switch kind(of: v) {
        case .data: return (v as! Data).count
        case .string: return (v as! String).utf8.count
        case .bool, .number, .date: return 8
        default: return (try? PropertyListSerialization.data(fromPropertyList: v, format: .binary, options: 0).count) ?? Int.max
        }
    }

    static func same(_ a: Any?, _ b: Any?) -> Bool {
        guard let a, let b else { return a == nil && b == nil }
        guard CFGetTypeID(a as CFTypeRef) == CFGetTypeID(b as CFTypeRef) else { return false }
        return (a as! NSObject).isEqual(b)
    }

    // MARK: Ev klasörü ↔ işaret (yalnızca yol tutan anahtarlarda)

    /// `form`un `s` içindeki, yolun başladığı yerlerdeki geçişleri: önünde harf / rakam / . _ - ~ yok, ardında / \ | " ya da son
    private static func replacePathPrefix(_ s: String, _ form: String, with marker: String) -> String {
        guard !form.isEmpty, s.contains(form) else { return s }
        let chars = Array(s), f = Array(form)
        var out = "", i = 0
        func boundaryBefore(_ i: Int) -> Bool {
            guard i > 0 else { return true }
            let c = chars[i - 1]
            return !(c.isLetter || c.isNumber || c == "." || c == "_" || c == "-" || c == "~")
        }
        func boundaryAfter(_ j: Int) -> Bool {
            guard j < chars.count else { return true }
            return ["/", "\\", "|", "\""].contains(chars[j])
        }
        while i < chars.count {
            if i + f.count <= chars.count, Array(chars[i..<(i + f.count)]) == f, boundaryBefore(i), boundaryAfter(i + f.count) {
                out += marker; i += f.count
            } else {
                out.append(chars[i]); i += 1
            }
        }
        return out
    }

    private static func percentHome(_ home: String) -> String {
        home.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? home
    }

    /// Düz değer: "~" → "~~", yüzde kodlu ev → "~P~", ev → "~"
    static func encodeHome(_ s: String, home: String) -> String {
        guard home.count > 1 else { return s }
        var t = s.replacingOccurrences(of: "~", with: "~~")
        let ph = percentHome(home)
        if ph != home { t = replacePathPrefix(t, ph, with: "~P~") }
        return replacePathPrefix(t, home, with: "~")
    }

    static func decodeHome(_ s: String, home: String) -> String {
        guard s.contains("~") else { return s }
        let ph = percentHome(home)
        let c = Array(s)
        var out = "", i = 0
        while i < c.count {
            if c[i] == "~" {
                if i + 1 < c.count, c[i + 1] == "~" { out += "~"; i += 2; continue }
                if i + 2 < c.count, c[i + 1] == "P", c[i + 2] == "~" { out += ph; i += 3; continue }
                out += home; i += 1
            } else { out.append(c[i]); i += 1 }
        }
        return out
    }

    /// JSON metni: düz "~" → ~; "\/" biçimli ev → "~", düz ev → "~U~", yüzde kodlu → "~P~" ("\/") / "~Q~" (düz)
    static func encodeHomeJSON(_ s: String, home: String) -> String {
        guard home.count > 1 else { return s }
        let esc = home.replacingOccurrences(of: "/", with: "\\/")
        let ph = percentHome(home), pesc = ph.replacingOccurrences(of: "/", with: "\\/")
        var t = s.replacingOccurrences(of: "~", with: "\\u007e")
        if ph != home {
            t = replacePathPrefix(t, pesc, with: "~P~")
            t = replacePathPrefix(t, ph, with: "~Q~")
        }
        t = replacePathPrefix(t, esc, with: "~")
        return replacePathPrefix(t, home, with: "~U~")
    }

    static func decodeHomeJSON(_ s: String, home: String) -> String {
        let esc = home.replacingOccurrences(of: "/", with: "\\/")
        let ph = percentHome(home), pesc = ph.replacingOccurrences(of: "/", with: "\\/")
        let c = Array(s)
        var out = "", i = 0
        while i < c.count {
            if c[i] == "~" {
                if i + 2 < c.count, c[i + 2] == "~" {
                    switch c[i + 1] {
                    case "U": out += home; i += 3; continue
                    case "P": out += pesc; i += 3; continue
                    case "Q": out += ph; i += 3; continue
                    default: break
                    }
                }
                out += esc; i += 1
            } else { out.append(c[i]); i += 1 }
        }
        return out.replacingOccurrences(of: "\\u007e", with: "~")
    }

    /// Bir değerdeki bütün dizeler ve sözlük anahtarları
    static func mapStrings(_ v: Any, _ f: (String) -> String) -> Any {
        switch kind(of: v) {
        case .string: return f(v as! String)
        case .array: return (v as! [Any]).map { mapStrings($0, f) }
        case .dict:
            var out: [String: Any] = [:]
            for (k, x) in v as! [String: Any] { out[f(k)] = mapStrings(x, f) }
            return out
        default: return v
        }
    }

    // MARK: Yol denetimi

    /// Kabul edilen yol: ev klasöründe (~/Library hariç; ekran çekimi için ~/Public de hariç ve yalnızca ev),
    /// ya da takılı bir diskte (/Volumes/<ad>), ya da bir uygulama paketi (/Applications/…app). Standartlaştırılmış hâli döner.
    static func validPath(_ raw: String, capture: Bool = false) -> String? {
        var p = raw
        if p.hasPrefix("file://") {
            guard let u = URL(string: p), u.isFileURL else { return nil }
            p = u.path
        }
        guard p.hasPrefix("/"), !p.contains("\0") else { return nil }
        let s = URL(fileURLWithPath: p).standardizedFileURL.path
        let parts = s.split(separator: "/")
        guard !parts.contains("..") else { return nil }
        let home = env.home
        let ls = s.lowercased(), lh = home.lowercased()
        func under(_ base: String) -> Bool { ls == base || ls.hasPrefix(base + "/") }
        if home.count > 1, under(lh) {
            // iCloud Drive (~/Library/Mobile Documents) geçerli; ~/Library'nin geri kalanı değil
            if under(lh + "/library"), !under(lh + "/library/mobile documents") { return nil }
            if capture, under(lh + "/public") { return nil }
            return s
        }
        if capture { return nil }
        if parts.count >= 2, parts[0] == "Volumes", env.directoryExists("/Volumes/" + parts[1]) { return s }
        if s == "/Applications" || s == "/System/Applications" { return s }
        if (s.hasPrefix("/Applications/") || s.hasPrefix("/System/Applications/")), ls.contains(".app") { return s }
        return nil
    }

    private static func looksLikePath(_ s: String) -> Bool { s.hasPrefix("/") || s.hasPrefix("file://") }

    /// "kapsam|yol|yol…": yol gibi görünen her parça geçerli olmalı
    private static func validScoped(_ s: String) -> Bool {
        s.split(separator: "|", omittingEmptySubsequences: false).allSatisfy { seg in
            !looksLikePath(String(seg)) || validPath(String(seg)) != nil
        }
    }

    /// JSON içinde: dizilerdeki geçersiz yollar düşer, sözlüklerdeki "" olur. Değişmediyse nil.
    private static func cleanJSONPaths(_ v: Any, changed: inout Bool) -> Any {
        if let s = v as? String, kind(of: v) == .string {
            if looksLikePath(s), validPath(s) == nil { changed = true; return "" }
            return s
        }
        if let a = v as? [Any], kind(of: v) == .array {
            var out: [Any] = []
            for x in a {
                if let s = x as? String, kind(of: x) == .string, looksLikePath(s), validPath(s) == nil { changed = true; continue }
                out.append(cleanJSONPaths(x, changed: &changed))
            }
            return out
        }
        if let d = v as? [String: Any], kind(of: v) == .dict {
            var out: [String: Any] = [:]
            for (k, x) in d { out[k] = cleanJSONPaths(x, changed: &changed) }
            return out
        }
        return v
    }

    // MARK: Değer denetimi

    enum Sanitized { case keep(Any), skip, remove }

    /// Türü doğru bir değeri kurala göre temizle (aralık, bilinen değerler, yollar, boyut)
    static func sanitize(_ key: String, _ e: Entry, _ v: Any) -> Sanitized {
        guard size(of: v) <= maxValueSize else { return .skip }
        switch e.rule {
        case .none:
            return .keep(v)
        case .range(let r, let integer):
            let d = (v as! NSNumber).doubleValue
            guard d.isFinite else { return .skip }
            let c = min(max(d, r.lowerBound), r.upperBound)
            if c == d, !integer || d.rounded() == d { return .keep(v) }
            return .keep(integer ? Int(c.rounded()) as Any : c as Any)
        case .oneOf(let allowed):
            let d = (v as! NSNumber).doubleValue
            guard d.isFinite, let best = allowed.min(by: { abs(Double($0) - d) < abs(Double($1) - d) }) else { return .skip }
            if Double(best) == d { return .keep(v) }
            return .keep(best)
        case .strings(let allowed):
            return allowed.contains(v as! String) ? .keep(v) : .skip
        case .featureIDs:
            let a = v as! [String]
            let ok = a.filter { FeatureID(rawValue: $0) != nil }
            return .keep(ok.count == a.count ? v : ok)
        case .counts:
            var out: [String: Int] = [:], same = true
            for (k, x) in v as! [String: Any] {
                guard k.count <= 200, kind(of: x) == .number, let n = x as? NSNumber, n.doubleValue.isFinite else { same = false; continue }
                let c = Int(min(max(n.doubleValue, 0), 1_000_000).rounded())
                if Double(c) != n.doubleValue { same = false }
                out[k] = c
            }
            return .keep(same ? v : out)
        case .timelineHeights:
            var out: [String: Double] = [:], same = true
            for (k, x) in v as! [String: Any] {
                guard ["broll", "plain"].contains(k), kind(of: x) == .number, let n = x as? NSNumber,
                      n.doubleValue.isFinite, (0...10_000).contains(n.doubleValue) else { same = false; continue }
                out[k] = n.doubleValue
            }
            return .keep(same ? v : out)
        case .shortcuts:
            guard let clean = env.sanitizeShortcuts(v as! Data) else { return .remove }
            return .keep(clean)
        case .captureFolder:
            guard let s = validPath(v as! String, capture: true), env.directoryExists(s) else { return .skip }
            return .keep(s == (v as! String) ? v : s)
        case .paths(let shape):
            switch shape {
            case .array:
                let a = v as! [String]
                let ok = a.filter { validPath($0) != nil }
                return .keep(ok.count == a.count ? v : ok)
            case .prefixedArray(let prefix):
                let a = v as! [String]
                let ok = a.filter { !$0.hasPrefix(prefix) || validPath(String($0.dropFirst(prefix.count))) != nil }
                return .keep(ok.count == a.count ? v : ok)
            case .scopedArray:
                let a = v as! [String]
                let ok = a.filter(validScoped)
                return .keep(ok.count == a.count ? v : ok)
            case .dictKeys:
                let d = v as! [String: Any]
                let ok = d.filter { validPath($0.key) != nil }
                return .keep(ok.count == d.count ? v : ok)
            case .pathToPaths:
                let d = v as! [String: Any]
                var out: [String: Any] = [:], same = true
                for (k, x) in d {
                    guard validPath(k) != nil, let list = x as? [String], kind(of: x) == .array else { same = false; continue }
                    let ok = list.filter { validPath($0) != nil }
                    if ok.count != list.count { same = false }
                    out[k] = ok
                }
                return .keep(same ? v : out)
            case .json:
                guard let obj = try? JSONSerialization.jsonObject(with: v as! Data, options: [.fragmentsAllowed]) else { return .skip }
                var changed = false
                let clean = cleanJSONPaths(obj, changed: &changed)
                guard changed else { return .keep(v) }
                guard let d = try? JSONSerialization.data(withJSONObject: clean, options: [.sortedKeys]) else { return .skip }
                return .keep(d)
            }
        }
    }

    /// Data JSON metni mi (okunur biçimde yazılabilir mi)
    private static func jsonText(_ d: Data) -> String? {
        guard let first = d.first(where: { $0 != 0x20 && $0 != 0x0A && $0 != 0x09 && $0 != 0x0D }), first == 0x7B || first == 0x5B,
              let s = String(data: d, encoding: .utf8), Data(s.utf8) == d,
              (try? JSONSerialization.jsonObject(with: d, options: [.fragmentsAllowed])) != nil else { return nil }
        return s
    }

    // MARK: Dışa aktar

    struct Export {
        let data: Data
        let count: Int
    }

    /// Ayar alanındaki taşınır anahtarlar (sıralı)
    static func exportableKeys(_ domain: [String: Any]) -> [String] {
        domain.keys.filter { k in
            guard let e = entry(for: k) else { return false }
            return e.travel == .portable || e.travel == .device
        }.sorted()
    }

    static func makeExport() throws -> Export {
        let e = env
        let domain = e.defaults.persistentDomain(forName: e.domain) ?? [:]
        var settings: [String: Any] = [:]
        var json: [String: String] = [:]
        for k in exportableKeys(domain) {
            guard let v = domain[k], let ent = entry(for: k), conforms(v, to: ent.kind) else { continue }
            let paths = ent.rule.holdsPaths
            if let d = v as? Data, kind(of: v) == .data, let text = jsonText(d) {
                json[k] = paths ? encodeHomeJSON(text, home: e.home) : text
            } else {
                settings[k] = paths ? mapStrings(v) { encodeHome($0, home: e.home) } : v
            }
        }
        let known = table.filter { $0.travel == .portable || $0.travel == .device }.map(\.pattern).sorted()
        let nonce = e.nonce()
        let root: [String: Any] = [
            "format": formatID,
            "formatVersion": formatVersion,
            "appVersion": e.appVersion,
            "exportedAt": e.now(),
            "machineNonce": hex(nonce),
            "machineProof": proof(nonce: nonce, key: e.machineKey()),
            "known": known,
            "settings": settings,
            "json": json,
        ]
        let data: Data
        do { data = try PropertyListSerialization.data(fromPropertyList: root, format: .xml, options: 0) }
        catch { throw TransferError.writeFailed(error.localizedDescription) }
        // Yazdığımızı geri okuyabilmeliyiz (ör. XML'e sığmayan bir karakter)
        guard (try? PropertyListSerialization.propertyList(from: data, format: nil)) != nil else {
            throw TransferError.writeFailed("plist")
        }
        return Export(data: data, count: settings.count + json.count)
    }

    // MARK: İçe aktar: hazırla (hiçbir şey yazmaz)

    struct Plan {
        /// Yazılacaklar (ham), ayarlayıcıya gidenler hariç
        var set: [String: Any] = [:]
        /// Varsayılana dönecekler (dosyayı yazan sürüm biliyordu ama dosyada yok; ya da ayıklanınca boş kalan kısayollar)
        var remove: [String] = []
        /// Ayarlayıcıyla uygulanacaklar: nil = varsayılan
        var replaceFinder: Bool?? = .none
        var monitorsMenu: Bool?? = .none
        /// true yazılacak göç işaretleri
        var markers: [String] = []
        /// Dosyadan alınan ayar sayısı
        var count = 0
        /// Tanınmayan ya da taşınmayan anahtarlar (yazılmaz)
        var unknown = 0
        /// Geçersiz değerler, izin verilmeyen ya da bu Mac'te olmayan klasörler (yazılmaz)
        var skipped = 0
        /// Bu Mac'te gerçekten değişecek ayar sayısı (sıfırlananlar dahil; onayda gösterilir)
        var changing = 0
        /// Varsayılan dosya görüntüleyici değişecek mi
        var fileViewerChanges = false
        var sameMac = false
        var fileAppVersion = ""

        /// Değişecek her anahtar (geri al kaydı bunlardan alınır)
        var touchedKeys: [String] {
            var keys = Set(set.keys).union(remove).union(markers)
            if replaceFinder != nil { keys.insert(SettingsTransfer.replaceFinderKey) }
            if monitorsMenu != nil { keys.insert(SettingsTransfer.monitorsMenuKey) }
            keys.insert(SettingsTransfer.onboardingKey)
            return keys.sorted()
        }

        var confirmation: Confirmation { Confirmation(changing: changing, otherMac: !sameMac, fileViewerChanges: fileViewerChanges) }
    }

    static func prepareImport(_ data: Data) throws -> Plan {
        let e = env
        if data.isEmpty || data.allSatisfy({ $0 == 0x20 || $0 == 0x0A || $0 == 0x0D || $0 == 0x09 }) { throw TransferError.empty }
        if data.count > maxFileSize { throw TransferError.tooLarge }
        guard let root = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any],
              root["format"] as? String == formatID,
              let version = root["formatVersion"], kind(of: version) == .number, let v = version as? Int else {
            throw TransferError.notSettingsFile
        }
        if v > formatVersion { throw TransferError.newerFormat(v) }
        let migrated = try migrate(root, from: v)

        let settingsAny: Any = migrated["settings"] ?? [String: Any]()
        guard kind(of: settingsAny) == .dict, let settings = settingsAny as? [String: Any] else { throw TransferError.notSettingsFile }
        let jsonAny: Any = migrated["json"] ?? [String: Any]()
        guard kind(of: jsonAny) == .dict, let json = jsonAny as? [String: Any] else { throw TransferError.notSettingsFile }
        let knownAny: Any = migrated["known"] ?? [Any]()
        guard conforms(knownAny, to: .stringArray), let known = knownAny as? [String] else { throw TransferError.notSettingsFile }

        var plan = Plan()
        plan.fileAppVersion = migrated["appVersion"] as? String ?? ""
        if let n = (migrated["machineNonce"] as? String).flatMap(unhex), !n.isEmpty, let p = migrated["machineProof"] as? String, !p.isEmpty {
            plan.sameMac = proof(nonce: n, key: e.machineKey()) == p
        }

        // Değerleri topla: json bölümündeki metin → Data (bayt bayt); ev işaretleri yalnızca yol tutan anahtarlarda açılır
        var incoming: [String: Any] = [:]
        for (k, x) in json {
            guard let s = x as? String, kind(of: x) == .string else { throw TransferError.wrongType(k) }
            let paths = entry(for: k)?.rule.holdsPaths == true
            incoming[k] = Data((paths ? decodeHomeJSON(s, home: e.home) : s).utf8)
        }
        for (k, x) in settings where incoming[k] == nil {
            let paths = entry(for: k)?.rule.holdsPaths == true
            incoming[k] = paths ? mapStrings(x) { decodeHome($0, home: e.home) } : x
        }

        let current = e.defaults.persistentDomain(forName: e.domain) ?? [:]
        var imported = Set<String>()
        var seen = Set<String>()     // dosyada olan bilinen anahtarlar (atlansa da varsayılana döndürülmez)
        for k in incoming.keys.sorted() {
            let raw = incoming[k]!
            guard let ent = entry(for: k), !ent.isPrefix, ent.travel == .portable || ent.travel == .device else { plan.unknown += 1; continue }
            guard conforms(raw, to: ent.kind) else { throw TransferError.wrongType(k) }
            seen.insert(k)
            let value: Any
            switch sanitize(k, ent, raw) {
            case .skip: plan.skipped += 1; continue
            case .remove:
                if current[k] != nil { plan.remove.append(k) }
                continue
            case .keep(let v): value = v
            }
            imported.insert(k)
            plan.count += 1
            switch k {
            case replaceFinderKey: plan.replaceFinder = .some(value as? Bool)
            case monitorsMenuKey: plan.monitorsMenu = .some(value as? Bool)
            case monitorProfilesKey:
                plan.set[k] = plan.sameMac ? value : mergeMonitorProfiles(value as! Data, into: current[k] as? Data)
            default: plan.set[k] = value
            }
        }

        // Dosyayı yazan sürümün bildiği ama dosyada olmayan taşınır ayarlar varsayılana döner (cihaz bilgisi kalır)
        let knownEntries = known.compactMap { pat in table.first { $0.pattern == pat && $0.travel == .portable } }
        for k in current.keys.sorted() where !seen.contains(k) {
            guard let ent = entry(for: k), ent.travel == .portable, knownEntries.contains(where: { $0.matches(k) }) else { continue }
            switch k {
            case replaceFinderKey: plan.replaceFinder = .some(nil)
            case monitorsMenuKey: plan.monitorsMenu = .some(nil)
            default: plan.remove.append(k)
            }
        }

        guard plan.count > 0 || !plan.remove.isEmpty || plan.replaceFinder != nil || plan.monitorsMenu != nil else {
            throw TransferError.nothingToImport
        }

        for m in table where m.travel == .marker {
            if let t = m.trigger, t == "*" || imported.contains(t) { plan.markers.append(m.pattern) }
        }

        // Onay için: gerçekten değişecekler
        var changing = plan.set.filter { !same(current[$0.key], $0.value) }.count + plan.remove.filter { current[$0] != nil }.count
        func ownedChanges(_ v: Bool??, _ key: String) -> Bool {
            guard let v else { return false }
            return !same(current[key], v.map { $0 as Any })
        }
        if ownedChanges(plan.replaceFinder, replaceFinderKey) { changing += 1 }
        if ownedChanges(plan.monitorsMenu, monitorsMenuKey) { changing += 1 }
        plan.changing = changing
        let oldViewer = (current[replaceFinderKey] as? Bool ?? false) && (current[filesEnabledKey] as? Bool ?? true)
        let newReplace = plan.replaceFinder.map { $0 ?? false } ?? (current[replaceFinderKey] as? Bool ?? false)
        let newFiles: Bool = plan.set[filesEnabledKey].map { $0 as? Bool ?? true }
            ?? (plan.remove.contains(filesEnabledKey) ? true : current[filesEnabledKey] as? Bool ?? true)
        plan.fileViewerChanges = oldViewer != (newReplace && newFiles)
        return plan
    }

    /// Eski biçimden bugüne (1 ilk biçim: eski dosyada "known" yoksa hiçbir şey varsayılana döndürülmez)
    static func migrate(_ root: [String: Any], from version: Int) throws -> [String: Any] {
        guard version >= 1 else { throw TransferError.notSettingsFile }
        return root
    }

    /// Başka bir Mac'ten gelen monitör profilleri: her monitörün girişleri, adları, yöntemi gelir; "Bu Mac" girişi ve
    /// "başka girişteyken kapalı say" o Mac'in kablolamasını anlatır: bu Mac aynı monitörü zaten tanıyorsa onunki kalır,
    /// tanımıyorsa ikisi de boş gelir (kullanıcı "Bu Mac bu girişte" ile seçer). Bu Mac'in bilip dosyada olmayan monitörler kalır.
    static func mergeMonitorProfiles(_ file: Data, into target: Data?) -> Data {
        guard var root = (try? JSONSerialization.jsonObject(with: file)) as? [String: Any],
              let incoming = root["profiles"] as? [String: Any] else { return file }
        let mine = target.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }?["profiles"] as? [String: Any] ?? [:]
        var out = mine
        for (key, raw) in incoming {
            guard var p = raw as? [String: Any] else { continue }
            if let t = mine[key] as? [String: Any], let mac = t["macInput"] {
                p["macInput"] = mac
                p["parkOnOtherInput"] = t["parkOnOtherInput"] ?? false
            } else {
                p.removeValue(forKey: "macInput")
                p["parkOnOtherInput"] = false
            }
            out[key] = p
        }
        root["profiles"] = out
        return (try? JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])) ?? file
    }

    // MARK: İçe aktar: uygula

    struct Snapshot {
        var values: [String: Any]
        var absent: [String]
        var count: Int
        var date: Date
        var otherMac: Bool
    }

    static func snapshot(of keys: [String], count: Int, otherMac: Bool) -> Snapshot {
        let d = env.defaults.persistentDomain(forName: env.domain) ?? [:]
        var values: [String: Any] = [:], absent: [String] = []
        for k in keys { if let v = d[k] { values[k] = v } else { absent.append(k) } }
        return Snapshot(values: values, absent: absent, count: count, date: env.now(), otherMac: otherMac)
    }

    static func encode(_ s: Snapshot) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: [
            "values": s.values, "absent": s.absent, "count": s.count, "date": s.date, "otherMac": s.otherMac,
        ] as [String: Any], format: .binary, options: 0)
    }

    static func decodeSnapshot(_ data: Data) -> Snapshot? {
        guard let r = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any],
              let values = r["values"] as? [String: Any], let absent = r["absent"] as? [String] else { return nil }
        return Snapshot(values: values, absent: absent, count: r["count"] as? Int ?? 0,
                        date: r["date"] as? Date ?? Date(timeIntervalSince1970: 0), otherMac: r["otherMac"] as? Bool ?? false)
    }

    /// Kayıttaki değerleri olduğu gibi geri yaz (ham)
    private static func restore(_ s: Snapshot, skipping skip: Set<String> = []) {
        let d = env.defaults
        for (k, v) in s.values where !skip.contains(k) { d.set(v, forKey: k) }
        for k in s.absent where !skip.contains(k) { d.removeObject(forKey: k) }
    }

    /// Ayarlayıcıya giden bir anahtarın kalıcı değeri: değer ya da (nil) varsayılan için silme
    private static func persist(_ v: Bool?, _ key: String) {
        if let v { env.defaults.set(v, forKey: key) } else { env.defaults.removeObject(forKey: key) }
    }

    /// Sistemi de değiştiren iki ayar: eski ve yeni etkin değer farklıysa ayarlayıcısıyla
    private struct SideState {
        var replaceFinder: Bool
        var filesEnabled: Bool
        var monitorsMenu: Bool
        static func read(_ d: UserDefaults) -> SideState {
            SideState(replaceFinder: d.object(forKey: SettingsTransfer.replaceFinderKey) as? Bool ?? false,
                      filesEnabled: d.object(forKey: SettingsTransfer.filesEnabledKey) as? Bool ?? true,
                      monitorsMenu: d.object(forKey: SettingsTransfer.monitorsMenuKey) as? Bool ?? true)
        }
    }

    private static func applySideEffects(before: SideState, replaceFinder: Bool, monitorsMenu: Bool) {
        let now = SideState.read(env.defaults)
        if replaceFinder != before.replaceFinder {
            env.setReplaceFinder(replaceFinder)
        } else if now.filesEnabled != before.filesEnabled, replaceFinder {
            env.applyFileViewer()   // Dosyalar açıldı / kapandı: varsayılan görüntüleyici ona uysun
        }
        if monitorsMenu != before.monitorsMenu { env.setMonitorsMenu(monitorsMenu) }
    }

    struct Result: Equatable {
        let count: Int
        let unknown: Int
        let skipped: Int
        let otherMac: Bool
    }

    /// Yaz: önce geri al kaydı (geçici dosyaya), sonra anahtarlar; yarıda hata olursa her şey eski haline döner
    /// ve önceki geri al kaydı yerinde kalır. Başarıda kurulum tamamlanmış sayılır.
    static func commit(_ plan: Plan) throws -> Result {
        let e = env
        let d = e.defaults
        let snap = snapshot(of: plan.touchedKeys, count: plan.count, otherMac: !plan.sameMac)
        let tmp = e.undoURL.deletingLastPathComponent().appendingPathComponent(".\(e.undoURL.lastPathComponent).new")
        do {
            try FileManager.default.createDirectory(at: e.undoURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try e.writeFile(try encode(snap), tmp)
        } catch {
            throw TransferError.writeFailed(error.localizedDescription)
        }
        let before = SideState.read(d)
        do {
            for k in plan.set.keys.sorted() { try e.willWrite(k); d.set(plan.set[k], forKey: k) }
            for k in plan.remove { try e.willWrite(k); d.removeObject(forKey: k) }
            for k in plan.markers { try e.willWrite(k); d.set(true, forKey: k) }
            try e.willWrite(onboardingKey)
            d.set(true, forKey: onboardingKey)
        } catch {
            restore(snap)
            try? FileManager.default.removeItem(at: tmp)
            throw TransferError.applyFailed(String(describing: error))
        }
        // Geri al kaydı artık geçerli
        _ = try? FileManager.default.removeItem(at: e.undoURL)
        try? FileManager.default.moveItem(at: tmp, to: e.undoURL)
        let newReplace: Bool = plan.replaceFinder.map { $0 ?? false } ?? before.replaceFinder
        let newMenu: Bool = plan.monitorsMenu.map { $0 ?? true } ?? before.monitorsMenu
        // Ayarlayıcıya giden anahtarlar ham yazılmadı: önce ayarlayıcı (değiştiyse), sonra dosyadaki hâliyle kalıcı değer
        applySideEffects(before: before, replaceFinder: newReplace, monitorsMenu: newMenu)
        if let v = plan.replaceFinder { persist(v, replaceFinderKey) }
        if let v = plan.monitorsMenu { persist(v, monitorsMenuKey) }
        d.synchronize()
        return Result(count: plan.count, unknown: plan.unknown, skipped: plan.skipped, otherMac: !plan.sameMac)
    }

    /// Son içe aktarmanın bilgisi: geri al kaydı varsa ve 24 saatten eskiyse değilse (eskiyse silinir)
    static func lastImport() -> Snapshot? {
        guard let data = try? Data(contentsOf: env.undoURL) else { return nil }
        guard let s = decodeSnapshot(data) else { try? FileManager.default.removeItem(at: env.undoURL); return nil }
        let age = env.now().timeIntervalSince(s.date)
        guard age <= undoLifetime, age > -undoLifetime else {
            try? FileManager.default.removeItem(at: env.undoURL)
            return nil
        }
        return s
    }

    /// Bir adım geri: içe aktarmadan önceki değerler (sistemi değiştirenler ayarlayıcısıyla), sonra kayıt silinir
    static func undo() throws {
        guard let s = lastImport() else { throw TransferError.noUndo }
        let d = env.defaults
        let before = SideState.read(d)
        let owned: Set<String> = [replaceFinderKey, monitorsMenuKey]
        restore(s, skipping: owned)
        func old(_ k: String) -> Bool?? { s.values[k].map { $0 as? Bool } ?? (s.absent.contains(k) ? .some(nil) : nil) }
        let oldReplace = old(replaceFinderKey), oldMenu = old(monitorsMenuKey)
        applySideEffects(before: before,
                         replaceFinder: oldReplace.map { $0 ?? false } ?? before.replaceFinder,
                         monitorsMenu: oldMenu.map { $0 ?? true } ?? before.monitorsMenu)
        if let v = oldReplace { persist(v, replaceFinderKey) }
        if let v = oldMenu { persist(v, monitorsMenuKey) }
        d.synchronize()
        try? FileManager.default.removeItem(at: env.undoURL)
    }

    // MARK: Paneller ve akış (sözleşme)

    static var suggestedName: String { L("Missing Ayarları") + "." + fileExtension }
    static var fileType: UTType { UTType(filenameExtension: fileExtension, conformingTo: .xmlPropertyList) ?? .propertyList }

    /// Dosya seç → doğrula → (Ayarlar'dan geliyorsa onay) → içe aktar → Missing'i yeniden aç.
    /// İlk kurulumda (onboarding.done yok / false) onay sorulmaz: kaybedilecek bir şey yok.
    /// `done(true)` yalnızca ayarlar alındıysa (hemen ardından yeniden açılır).
    static func importWithPanel(attachedTo window: NSWindow?, done: @escaping (Bool) -> Void) {
        let model = SettingsTransferModel.shared
        func fail(_ error: Error) {
            model.importState = .failed((error as? TransferError)?.message ?? error.localizedDescription)
            done(false)
        }
        guard !env.isRecording() else { fail(TransferError.recording); return }
        let inSetup = !(env.defaults.object(forKey: onboardingKey) as? Bool ?? false)
        env.pickImport(window) { url in
            guard let url else { done(false); return }
            let plan: Plan
            do {
                let data: Data
                do { data = try env.readFile(url) }
                catch let t as TransferError { throw t }
                catch { throw TransferError.readFailed(error.localizedDescription) }
                plan = try prepareImport(data)
            } catch { fail(error); return }
            let go = {
                guard !env.isRecording() else { fail(TransferError.recording); return }
                do {
                    let r = try commit(plan)
                    model.importState = .imported(r)
                    model.refreshUndo()
                    done(true)
                    env.after(relaunchDelay) { env.relaunch() }
                } catch { fail(error) }
            }
            if plan.changing == 0 {
                // Hiçbir şey değişmiyor: yazma, geri al kaydına dokunma, yeniden açma. İlk kurulumda kurulum yine tamamlanır.
                if inSetup {
                    env.defaults.set(true, forKey: onboardingKey)
                    done(true)
                } else {
                    model.importState = .unchanged
                    done(false)
                }
            } else if inSetup {
                go()
            } else {
                env.confirm(window, plan.confirmation) { ok in if ok { go() } else { done(false) } }
            }
        }
    }

    static func exportWithPanel(attachedTo window: NSWindow?) {
        let model = SettingsTransferModel.shared
        let export: Export
        do { export = try makeExport() } catch {
            model.exportState = .failed((error as? TransferError)?.message ?? error.localizedDescription)
            return
        }
        env.pickExport(window, suggestedName) { url in
            guard let url else { return }
            do {
                try env.writeFile(export.data, url)
                model.exportState = .saved(export.count, url.lastPathComponent)
            } catch {
                model.exportState = .failed(TransferError.writeFailed(error.localizedDescription).message)
            }
        }
    }

    static func undoWithRelaunch() {
        let model = SettingsTransferModel.shared
        do {
            guard !env.isRecording() else { throw TransferError.recording }
            try undo()
            model.importState = .undone
            model.refreshUndo()
            env.after(relaunchDelay) { env.relaunch() }
        } catch {
            model.importState = .failed((error as? TransferError)?.message ?? error.localizedDescription)
            model.refreshUndo()
        }
    }

    /// Ekran kaydı sürüyor mu: AppDelegate'in kayıt denetleyicisine yalnızca okuyarak bakılır
    static func captureIsRecording() -> Bool {
        guard let delegate = NSApp?.delegate else { return false }
        for child in Mirror(reflecting: delegate).children where child.label == "capture" {
            return (child.value as? CaptureController)?.isRecording ?? false
        }
        return false
    }

    fileprivate static func runConfirm(_ window: NSWindow?, _ c: Confirmation, _ done: @escaping (Bool) -> Void) {
        let a = NSAlert()
        a.messageText = c.title
        a.informativeText = c.message
        a.addButton(withTitle: L("İçe aktar"))
        a.addButton(withTitle: L("Vazgeç"))
        if let window {
            a.beginSheetModal(for: window) { done($0 == .alertFirstButtonReturn) }
        } else {
            done(a.runModal() == .alertFirstButtonReturn)
        }
    }

    fileprivate static func runOpenPanel(_ window: NSWindow?, _ done: @escaping (URL?) -> Void) {
        let p = NSOpenPanel()
        p.allowedContentTypes = [fileType]
        p.allowsMultipleSelection = false
        p.canChooseDirectories = false
        if let window {
            p.beginSheetModal(for: window) { done($0 == .OK ? p.url : nil) }
        } else {
            done(p.runModal() == .OK ? p.url : nil)
        }
    }

    fileprivate static func runSavePanel(_ window: NSWindow?, _ name: String, _ done: @escaping (URL?) -> Void) {
        let p = NSSavePanel()
        p.nameFieldStringValue = name
        p.allowedContentTypes = [fileType]
        p.canCreateDirectories = true
        if let window {
            p.beginSheetModal(for: window) { done($0 == .OK ? p.url : nil) }
        } else {
            done(p.runModal() == .OK ? p.url : nil)
        }
    }
}

// MARK: - Sayfa durumu

@MainActor final class SettingsTransferModel: ObservableObject {
    static let shared = SettingsTransferModel()

    enum ExportState: Equatable { case idle, saved(Int, String), failed(String) }
    enum ImportState: Equatable { case idle, imported(SettingsTransfer.Result), unchanged, undone, failed(String) }

    @Published var exportState: ExportState = .idle
    @Published var importState: ImportState = .idle
    /// Geri al kaydındaki içe aktarma (yeniden açılıştan sonra da, 24 saat boyunca görünür)
    @Published private(set) var last: (count: Int, otherMac: Bool)?

    init() { refreshUndo() }

    func refreshUndo() {
        last = SettingsTransfer.lastImport().map { ($0.count, $0.otherMac) }
    }
}

// MARK: - Sayfa

struct SettingsTransferPage: View {
    @ObservedObject var model: SettingsTransferModel = .shared

    var body: some View {
        Card(title: L("Bütün ayarlar"), icon: "shippingbox.fill",
             info: L("Bütün ayarlar tek bir dosyaya kaydedilir. Başka bir Mac'te bu dosyayı içe aktarınca hepsi gelir ve Missing yeniden açılır. Bu Mac'e özgü olanlar (açık sekmeler, geçmiş, kapalı sayılan ekranlar, verilen izinler) dosyaya girmez."),
             startOpen: true) {
            VStack(alignment: .leading, spacing: 4) {
                Row(L("Dosyaya kaydet"), L("Ev klasörünün yolu dosyaya yazılmaz. Cihaz, disk ve klasör adları yazılır.")) {
                    Button(L("Dışa aktar…")) { SettingsTransfer.exportWithPanel(attachedTo: NSApp.keyWindow) }
                }
                if let s = exportLine { status(s.0, s.1, help: s.2) }
            }
            Divider().opacity(0.4)
            VStack(alignment: .leading, spacing: 4) {
                Row(L("Dosyadan al"), L("Dosyadaki ayarlar bu Mac'tekilerin yerine geçer ve Missing yeniden açılır. İzin isteyen özellikler açılışta her zamanki gibi sorar.")) {
                    HStack(spacing: 8) {
                        if model.last != nil, model.importState != .undone {
                            Button(L("Geri al")) { SettingsTransfer.undoWithRelaunch() }
                                .help(L("İçe aktarmadan önceki ayarlara dön"))
                        }
                        Button(L("İçe aktar…")) { SettingsTransfer.importWithPanel(attachedTo: NSApp.keyWindow) { _ in } }
                    }
                }
                if let s = importLine { status(s.0, s.1, help: s.2) }
            }
        }
        .onAppear { model.refreshUndo() }
    }

    private var exportLine: (String, Bool, String?)? {
        switch model.exportState {
        case .idle: return nil
        case .saved(let n, let name): return (L("%d ayar kaydedildi", n), false, name)
        case .failed(let m): return (m, true, nil)
        }
    }

    private var importLine: (String, Bool, String?)? {
        switch model.importState {
        case .imported(let r):
            var help: [String] = []
            if r.unknown > 0 { help.append(L("%d bilinmeyen ayar atlandı", r.unknown)) }
            if r.skipped > 0 { help.append(L("%d geçersiz ayar atlandı", r.skipped)) }
            if r.otherMac { help.append(L("Başka bir Mac'ten: monitörlerde \"Bu Mac\" girişini yeniden seç")) }
            return (L("%d ayar alındı. Missing yeniden açılıyor…", r.count), false, help.isEmpty ? nil : help.joined(separator: "\n"))
        case .unchanged: return (L("Değişen ayar yok"), false, nil)
        case .undone: return (L("Önceki ayarlar geri geldi. Missing yeniden açılıyor…"), false, nil)
        case .failed(let m): return (m, true, nil)
        case .idle:
            guard let last = model.last else { return nil }
            return (L("%d ayar alındı", last.count), false,
                    last.otherMac ? L("Başka bir Mac'ten: monitörlerde \"Bu Mac\" girişini yeniden seç") : nil)
        }
    }

    private func status(_ text: String, _ isError: Bool, help: String?) -> some View {
        HStack(spacing: 5) {
            Image(systemName: isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? Color.orange : Color.green)
            Text(text).foregroundStyle(.white.opacity(isError ? 0.85 : 0.6)).lineLimit(1)
        }
        .font(.system(size: 11.5))
        .help(help ?? "")
    }
}
