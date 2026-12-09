import AppKit
import SwiftUI

// MARK: - Temizlik sekmesi · ortak model
//
// Ayarlar › Temizlik. Görünümler @MainActor görünüm modelleriyle, modeller köprüyle
// (MoleService) küçük bir protokol üzerinden konuşur; testler sahte bir arka uç verir.
//
// Ömür: CleanupController tek ve uzun ömürlüdür (görünüm kapanınca modeller yaşamaya devam
// eder). Sekme açılmadan hiçbir şey çalışmaz.
// - Sistem durumu akışı yalnız Temizlik sekmesi VE Sistem durumu bölümü görünürken, Ayarlar
//   penceresi ekrandayken (kapalı / küçültülmüş / tamamen örtülü değil) ve uygulama gizli
//   değilken çalışır.
// - Sekmeden çıkınca ya da Ayarlar kapanınca süren taramalar iptal edilir. Çöp Sepeti'ne
//   taşıma, kaldırma ve iyileştirme iptal edilmez; dönünce durumları görünür.
// - Aynı anda tek köprü işlemi: biri sürerken diğer bölümlerin düğmeleri kapalı.

/// Temizlik özelliği açık mı (kapalıyken sayfası ve menü kutucuğu yok, hiçbir parçası çalışmaz)
enum CleanupSettings {
    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "cleanup.enabled") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "cleanup.enabled") }
    }
}

/// Köprünün arayüzün kullandığı kısmı (MoleService bunu karşılar)
protocol CleanupBackend: AnyObject {
    var isAvailable: Bool { get }
    var homePath: String { get }
    /// Paketteki Mole klasörü (LICENSE, VERSION)
    var moleDirectoryURL: URL { get }
    func moleVersion() async throws -> String

    func statusStream(interval: Int) -> AsyncThrowingStream<MoleStatusSnapshot, Error>
    func stopStatusStream()

    func analyze(path: String) async throws -> MoleAnalyzeResult
    func cancelAnalyze()
    func trash(urls: [URL]) async throws -> MoleTrashReport

    func scanClean(progress: ((MoleCleanProgress) -> Void)?) async throws -> MoleCleanScan
    func trashCleanItems(_ items: [MoleCleanItem], progress: ((Int, Int) -> Void)?) async throws -> MoleTrashReport
    func cleanWhitelist() -> MoleCleanWhitelist
    func setCleanWhitelist(_ entries: [String]) throws

    func installedApps() async throws -> [MoleInstalledApp]
    func uninstallPlan(_ app: MoleInstalledApp) async throws -> MoleUninstallPlan
    func uninstallRefusal(for app: MoleInstalledApp) -> MoleUninstallRefusal?
    func uninstall(_ app: MoleInstalledApp, progress: ((String) -> Void)?) async -> MoleUninstallOutcome

    func scanPurge(progress: ((String) -> Void)?) async throws -> MolePurgeScan
    func trashPurgeArtifacts(_ artifacts: [MolePurgeArtifact], progress: ((Int, Int) -> Void)?) async throws -> MoleTrashReport
    func purgePaths() -> MoleConfigFile
    func setPurgePaths(_ paths: [String]) throws

    func optimizeCatalog() -> [MoleOptimizeCatalogTask]
    func optimizePlan() async throws -> MoleOptimizePlan
    func optimize(progress: ((MoleOptimizeProgress) -> Void)?) async throws -> MoleOptimizeResult
    func optimizeWhitelist() -> [String]
    func setOptimizeWhitelist(_ taskIDs: [String]) throws
}

extension MoleService: CleanupBackend {
    var homePath: String { environment.home }
    var moleDirectoryURL: URL { environment.moleDirectory }
}

// MARK: Dış dünya (testlerde değiştirilir)

struct CleanupConfirmation: Identifiable {
    let id = UUID()
    var title: String
    var message: String
    var confirmTitle: String
}

@MainActor
struct CleanupEnvironment {
    /// Onay: nil ise Ayarlar penceresinin kendi uyarısı (SwiftUI .alert) gösterilir
    var confirm: ((CleanupConfirmation, @escaping (Bool) -> Void) -> Void)? = nil
    /// Klasör / dosya seçimi (başlık, dosyalar da seçilebilir mi, başlangıç klasörü)
    var choose: (_ prompt: String, _ allowFiles: Bool, _ start: URL?) -> URL? = CleanupEnvironment.openPanel
    /// Dosya ya da adres aç (lisans, kaynak)
    var open: (URL) -> Void = { NSWorkspace.shared.open($0) }
    /// Dosyalar açıksa Dosyalar'da, değilse Finder'da göster
    var reveal: ([URL]) -> Void = { FinderReplacement.show($0) }
    /// Çöp Sepeti'ni göster (Dosyalar açıksa onun Çöp Sepeti sayfası)
    var openTrash: () -> Void = CleanupEnvironment.showTrash
    /// "Dosyalar'da göster" mi "Finder'da göster" mi
    var revealInFiles: () -> Bool = { FilesSettings.enabled }
    /// Uygulama simgesi (paket yolundan)
    var appIcon: (String) -> NSImage = { NSWorkspace.shared.icon(forFile: $0) }
    /// Pencere ekranda görünüyor mu (tamamen örtülü değil)
    var windowIsVisible: (NSWindow) -> Bool = { $0.isVisible && !$0.isMiniaturized && $0.occlusionState.contains(.visible) }
    var now: () -> Date = { Date() }
    /// Bellek bölümü: ölçüm ve uygulama kapatma
    var memory = CleanupMemoryEnvironment()

    static func openPanel(prompt: String, allowFiles: Bool, start: URL?) -> URL? {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = allowFiles
        p.canCreateDirectories = false
        p.allowsMultipleSelection = false
        p.showsHiddenFiles = true
        p.treatsFilePackagesAsDirectories = false
        p.prompt = prompt
        p.directoryURL = start
        NSApp.activate(ignoringOtherApps: true)
        return p.runModal() == .OK ? p.url : nil
    }

    static func showTrash() {
        let trash = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash", isDirectory: true)
        if FilesSettings.enabled { FilesManager.shared.open(trash) } else { NSWorkspace.shared.open(trash) }
    }
}

// MARK: Bölümler

enum CleanupSection: String, CaseIterable, Identifiable {
    case status, memory, clean, uninstall, analyze, purge, optimize
    var id: String { rawValue }

    var title: String {
        switch self {
        case .status: return L("Sistem durumu")
        case .memory: return L("Bellek")
        case .clean: return L("Temizle")
        case .uninstall: return L("Uygulama kaldır")
        case .analyze: return L("Disk analizi")
        case .purge: return L("Proje artıkları")
        case .optimize: return L("İyileştir")
        }
    }

    /// Bölüm seçicideki kısa ad
    var shortTitle: String {
        switch self {
        case .status: return L("Durum")
        case .memory: return L("Bellek")
        case .clean: return L("Temizle")
        case .uninstall: return L("Kaldır")
        case .analyze: return L("Disk")
        case .purge: return L("Projeler")
        case .optimize: return L("İyileştir")
        }
    }

    var icon: String {
        switch self {
        case .status: return "gauge.medium"
        case .memory: return "memorychip"
        case .clean: return "sparkles"
        case .uninstall: return "xmark.app"
        case .analyze: return "chart.pie"
        case .purge: return "shippingbox"
        case .optimize: return "wand.and.stars"
        }
    }
}

/// Süren tek köprü işlemi
struct CleanupOperation: Equatable {
    enum Kind: Equatable { case scan, mutation }
    var section: CleanupSection
    var kind: Kind
}

// MARK: Denetleyici

@MainActor
final class CleanupController: ObservableObject {
    /// Uygulamanın tek denetleyicisi (testler ilk kullanımdan önce değiştirebilir)
    static var shared: CleanupController = CleanupController(backend: MoleService.shared)

    enum Availability: Equatable {
        case unknown
        case checking
        case ready(version: String)
        case unavailable(String)
    }

    let backend: CleanupBackend
    var env: CleanupEnvironment

    @Published var section: CleanupSection = .status {
        didSet { if oldValue != section { sectionChanged(from: oldValue) } }
    }
    @Published private(set) var availability: Availability = .unknown
    @Published private(set) var operation: CleanupOperation?
    /// Ayarlar penceresinin uyarısıyla gösterilecek onay
    @Published var pendingConfirmation: CleanupConfirmation?
    private var confirmationHandler: ((Bool) -> Void)?

    // Görünürlük
    private(set) var tabVisible = false
    private(set) var windowOpen = true
    private(set) var appHidden = false
    private weak var window: NSWindow?
    private var observers: [NSObjectProtocol] = []
    private var appObservers: [NSObjectProtocol] = []

    let status: CleanupStatusModel
    let memory: CleanupMemoryModel
    let clean: CleanupCleanModel
    let uninstall: CleanupUninstallModel
    let analyze: CleanupAnalyzeModel
    let purge: CleanupPurgeModel
    let optimize: CleanupOptimizeModel

    init(backend: CleanupBackend, env: CleanupEnvironment? = nil) {
        self.backend = backend
        self.env = env ?? CleanupEnvironment()
        status = CleanupStatusModel(backend: backend)
        memory = CleanupMemoryModel(backend: backend)
        clean = CleanupCleanModel(backend: backend)
        uninstall = CleanupUninstallModel(backend: backend)
        analyze = CleanupAnalyzeModel(backend: backend)
        purge = CleanupPurgeModel(backend: backend)
        optimize = CleanupOptimizeModel(backend: backend)
        for m in models { m.controller = self }
        let nc = NotificationCenter.default
        appObservers.append(nc.addObserver(forName: NSApplication.didHideNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.appHidden = true; self?.updateStream() }
        })
        appObservers.append(nc.addObserver(forName: NSApplication.didUnhideNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.appHidden = false; self?.updateStream() }
        })
    }

    private var models: [CleanupSectionModel] { [status, memory, clean, uninstall, analyze, purge, optimize] }

    var isReady: Bool { if case .ready = availability { return true } else { return false } }
    var version: String? { if case .ready(let v) = availability { return v } else { return nil } }

    // MARK: Görünürlük

    /// Temizlik sekmesi göründü
    func tabAppeared() {
        tabVisible = true
        checkAvailability()
        showCurrentSection()
        updateStream()
    }

    /// Temizlik sekmesinden çıkıldı: taramalar iptal, akış durur
    func tabDisappeared() {
        tabVisible = false
        cancelScans()
        updateStream()
    }

    /// Sekmenin içinde bulunduğu pencere (WindowReader verir)
    func attach(window w: NSWindow?) {
        guard w !== window else { return }
        let nc = NotificationCenter.default
        observers.forEach(nc.removeObserver)
        observers = []
        window = w
        guard let w else { return }
        windowOpen = true
        observers.append(nc.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.windowClosed() }
        })
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didBecomeMainNotification, NSWindow.didDeminiaturizeNotification,
                     NSWindow.didMiniaturizeNotification, NSWindow.didChangeOcclusionStateNotification] {
            observers.append(nc.addObserver(forName: name, object: w, queue: .main) { [weak self] n in
                MainActor.assumeIsolated {
                    if n.name != NSWindow.didMiniaturizeNotification { self?.windowOpen = true }
                    self?.updateStream()
                }
            })
        }
        updateStream()
    }

    private func windowClosed() {
        windowOpen = false
        cancelScans()
        updateStream()
    }

    /// Sistem durumu akışı şimdi çalışmalı mı
    var shouldStream: Bool { isOnScreen(.status) }
    /// Bellek ölçümü şimdi çalışmalı mı (Mole işlem kilidinden bağımsız)
    var shouldSampleMemory: Bool { isOnScreen(.memory) }

    private func isOnScreen(_ s: CleanupSection) -> Bool {
        guard isReady, tabVisible, section == s, windowOpen, !appHidden else { return false }
        if let window { return env.windowIsVisible(window) }
        return true
    }

    func updateStream() {
        if shouldStream { status.start() } else { status.stop() }
        if shouldSampleMemory { memory.start() } else { memory.stop() }
    }

    private func sectionChanged(from old: CleanupSection) {
        updateStream()
        if tabVisible { showCurrentSection() }
    }

    private func showCurrentSection() {
        guard tabVisible, isReady else { return }
        switch section {
        case .status, .memory: break
        case .clean: break
        case .uninstall: uninstall.onShow()
        case .analyze: analyze.onShow()
        case .purge: break
        case .optimize: optimize.onShow()
        }
    }

    /// Süren taramaları iptal eder (taşıma / kaldırma / iyileştirme sürer)
    func cancelScans() {
        clean.cancelScan()
        purge.cancelScan()
        analyze.cancelLoad()
        uninstall.cancelPlanLoad()
        optimize.cancelPlanLoad()
    }

    // MARK: Erişilebilirlik ve sürüm

    func checkAvailability() {
        switch availability {
        case .ready, .checking: return
        // Sürüm denetimi geçici bir hatayla düştüyse sekmeye her dönüşte yeniden dene
        case .unavailable: if !backend.isAvailable { return }
        case .unknown: break
        }
        guard backend.isAvailable else {
            availability = .unavailable(MoleError.notAvailable.localizedDescription)
            return
        }
        availability = .checking
        Task { [weak self, backend] in
            let result: Availability
            do {
                let v = try await backend.moleVersion()
                result = v == MoleService.expectedMoleVersion ? .ready(version: v)
                    : .unavailable(MoleError.versionMismatch(found: v).localizedDescription)
            } catch {
                result = .unavailable(CleanupText.error(error))
            }
            guard let self else { return }
            self.availability = result
            self.showCurrentSection()
            self.updateStream()
        }
    }

    // MARK: Tek işlem

    /// İşlemi başlatır; başka biri sürüyorsa false
    func begin(_ section: CleanupSection, _ kind: CleanupOperation.Kind) -> Bool {
        guard operation == nil else { return false }
        operation = CleanupOperation(section: section, kind: kind)
        return true
    }

    func end(_ section: CleanupSection) {
        guard operation?.section == section else { return }
        operation = nil
        // İşlem bitince "başka işlem sürüyor" diye bekleyen yüklemeleri yeniden dene
        if tabVisible {
            if self.section == .optimize { optimize.retryIfWaiting() }
            if self.section == .uninstall { uninstall.retryIfWaiting() }
        }
    }

    /// Bu bölümün düğmeleri başka bir işlem yüzünden kapalıysa ipucu metni
    func busyReason(for s: CleanupSection) -> String? {
        guard let op = operation, op.section != s else { return nil }
        return L("Başka bir işlem sürüyor: %@", op.section.title)
    }

    // MARK: Onay

    func requestConfirmation(_ c: CleanupConfirmation, then: @escaping (Bool) -> Void) {
        if let confirm = env.confirm { confirm(c, then); return }
        confirmationHandler?(false)
        confirmationHandler = then
        pendingConfirmation = c
    }

    /// SwiftUI uyarısı yanıtlandı
    func answerConfirmation(_ ok: Bool) {
        let h = confirmationHandler
        confirmationHandler = nil
        pendingConfirmation = nil
        h?(ok)
    }

    // MARK: Atıf

    var licenseURL: URL { backend.moleDirectoryURL.appendingPathComponent("LICENSE") }

    /// Paketteki VERSION dosyasındaki kaynak adresi (yoksa üst depo)
    var sourceURL: URL {
        let file = backend.moleDirectoryURL.appendingPathComponent("VERSION")
        if let text = try? String(contentsOf: file, encoding: .utf8) {
            for line in text.split(separator: "\n") where line.hasPrefix("source=") {
                if let u = URL(string: String(line.dropFirst("source=".count)).trimmingCharacters(in: .whitespaces)),
                   u.scheme == "https" { return u }
            }
        }
        return URL(string: "https://github.com/tw93/Mole")!
    }
}

/// Bölüm modellerinin ortak tabanı
@MainActor
class CleanupSectionModel: ObservableObject {
    let backend: CleanupBackend
    weak var controller: CleanupController?

    init(backend: CleanupBackend) { self.backend = backend }

    var env: CleanupEnvironment { controller?.env ?? CleanupEnvironment() }

    func begin(_ s: CleanupSection, _ k: CleanupOperation.Kind) -> Bool { controller?.begin(s, k) ?? true }
    func end(_ s: CleanupSection) { controller?.end(s) }
    func busyReason(_ s: CleanupSection) -> String? { controller?.busyReason(for: s) }

    func confirm(_ c: CleanupConfirmation, then: @escaping (Bool) -> Void) {
        if let controller { controller.requestConfirmation(c, then: then) } else { then(false) }
    }
}

// MARK: Metinler

enum CleanupText {
    static func size(_ b: Int64?) -> String { FilesFormat.size(b) }

    static func error(_ e: Error) -> String {
        if let m = e as? MoleError { return m.localizedDescription }
        return e.localizedDescription
    }

    static func items(_ n: Int) -> String { n == 1 ? L("1 öğe") : L("%d öğe", n) }

    /// İşlem çubuğu: "3 öğe · 1,2 GB" (hiçbir şey seçili değilse yalnız "0 öğe")
    static func selection(_ n: Int, _ bytes: Int64) -> String {
        n == 0 || bytes <= 0 ? items(n) : L("%@ · %@", items(n), size(bytes))
    }

    /// "~/Library/Caches/x" (ev klasörü kısaltılır)
    static func tilde(_ path: String, home: String) -> String {
        if path == home { return "~" }
        if path.hasPrefix(home + "/") { return "~" + path.dropFirst(home.count) }
        return path
    }

    /// Bir öğenin neden taşınmadığı / seçilemediği (kısa)
    static func reason(_ r: MoleSkipReason) -> String {
        switch r {
        case .notInLastScan: return L("son taramada yok")
        case .outsideAllowedRoots: return L("ev klasörü dışında")
        case .protectedLocation, .moleProtected, .molePurgeProtected: return L("korunuyor")
        case .symlinkEscapes: return L("bağ dışarı çıkıyor")
        case .insideTrash: return L("Çöp Sepeti'nde")
        case .notBrowsed: return L("gezilen klasörde değil")
        case .dangerousTarget: return L("sistem konumu")
        case .notActionable, .moleUnverified, .moleNoVerdict: return L("doğrulanamadı")
        case .missing: return L("artık yok")
        case .changedSinceScan: return L("taramadan sonra değişti")
        case .moleWhitelisted: return L("korunanlarda")
        case .moleCompiledModelCache: return L("model önbelleği")
        case .moleInvalid: return L("geçersiz yol")
        case .moleInUse: return L("kullanımda")
        case .moleNotOwned: return L("sahibi başka")
        case .moleOutsidePurgeRoots: return L("taranan klasörlerin dışında")
        case .moleRecentlyModified: return L("yakında değişti")
        case .cancelled: return L("vazgeçildi")
        case .unknown: return L("bilinmiyor")
        }
    }

    static func outcome(_ o: MoleTrashItemResult.Outcome) -> String {
        switch o {
        case .moved: return L("taşındı")
        case .skipped(let r): return reason(r)
        case .failed: return L("taşınamadı")
        }
    }

    static func refusal(_ r: MoleUninstallRefusal) -> String {
        switch r {
        case .needsAdmin: return L("Yönetici gerekir")
        case .homebrewCask: return L("Homebrew ile kurulmuş")
        case .outsideApplications: return L("Uygulamalar klasöründe değil")
        case .missingItself: return L("Missing'in kendisi")
        case .appleSystemApp: return L("Apple sistem uygulaması")
        case .appRunning: return L("Önce uygulamayı kapat")
        case .blockedByMole: return L("Kendi kaldırıcısı gerekir")
        case .notMatched: return L("Uygulama bulunamadı")
        case .planChanged: return L("Plan değişti, yeniden dene")
        }
    }

    /// Yaş: "12 gün", "3 ay", "2 yıl"
    static func age(_ d: Date?, now: Date) -> String {
        guard let d else { return "—" }
        let days = max(0, Int(now.timeIntervalSince(d) / 86_400))
        if days < 1 { return L("bugün") }
        if days < 60 { return L("%d gün", days) }
        if days < 730 { return L("%d ay", days / 30) }
        return L("%d yıl", days / 365)
    }

    /// Mole'nin bölüm adları (bilinmeyen bölüm: "Diğer"; Mole'nin metni gösterilmez)
    static func cleanSection(_ name: String) -> String { knownCleanSection(name) ?? L("Diğer") }

    static func knownCleanSection(_ name: String) -> String? {
        switch name {
        case "User essentials": return L("Temel kullanıcı öğeleri")
        case "App caches": return L("Uygulama önbellekleri")
        case "Browsers": return L("Tarayıcılar")
        case "Cloud & Office": return L("Bulut ve ofis")
        case "Developer tools": return L("Geliştirici araçları")
        case "Apps & utilities": return L("Uygulamalar ve araçlar")
        case "Virtualization": return L("Sanallaştırma")
        case "Application Support": return L("Uygulama desteği")
        case "App leftovers": return L("Uygulama artıkları")
        case "Apple Silicon updates": return L("Apple Silicon güncellemeleri")
        case "Device backups & firmware": return L("Aygıt yedekleri ve yazılımları")
        case "Time Machine": return "Time Machine"
        case "Large files": return L("Büyük dosyalar")
        case "Project artifacts": return L("Proje artıkları")
        case "System caches": return L("Sistem önbellekleri")
        default: return nil
        }
    }
}
