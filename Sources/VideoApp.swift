import AppKit
import UniformTypeIdentifiers

// MARK: - Missing Video: düzenleyici ayrı bir program
//
// Video düzenleyici (FilesMediaEditor) Missing.app'in içindeki yardımcı uygulamada çalışır:
// Contents/Helpers/Missing Video.app (com.firewallstudio.audiotab.video). Çalıştırılabilir dosyası Missing'inkinin
// kopyasıdır; kip paketin kimliğinden (ve yerinden) anlaşılır. Yardımcının kimliğiyle çalışan süreç, nerede olursa
// olsun, hiçbir zaman menü çubuğu uygulaması olmaz. Yardımcı sıradan bir Dock uygulamasıdır: menü çubuğu, ⌘Tab'da
// yeri, son düzenleyici kapanınca kapanır. Menü çubuğu makinesinin (durum simgesi, olay yakalayıcıları, kısayollar,
// ⌘Tab, fare, ekolayzır, güncelleyici, kurulum, tek kopya) hiçbiri başlamaz.
//
// İstek: Missing gizli bir geçici klasöre küçük bir JSON dosyası yazar ("edit": tek dosya, "broll": dosya listesi,
// isteyen Dosyalar penceresi, istek kimliği) ve yalnız onu NSWorkspace ile yardımcıya açtırır. Yardımcı dosyayı
// okuyup siler (silebildiyse iş onundur). Yardımcı yoksa ya da istek birkaç saniye sonra hâlâ duruyorsa Missing isteği
// geri alır (silebildiyse iş onundur) ve düzenleyiciyi kendi içinde açar; o durumda düzenleyici açıkken de Dock'ta
// kalır, bu oturumda yardımcı bir daha denenmez.
//
// Ayarlar: yardımcıda UserDefaults.standard'a Missing'in alanı (com.firewallstudio.audiotab) eklenir: tema, dil ve
// özellik anahtarları oradan okunur. Yazılanlar yardımcının kendi alanına düşer; Missing'e ait anahtarlar orada
// tutulmaz (VideoDefaults.scrub).

// MARK: - Açılış kipi

enum StartupMode: Equatable {
    /// Menü çubuğu uygulaması (Missing)
    case menuBar
    /// Fare bekçisi (ana Missing çökerse imleç ayarlarını geri alır)
    case mouseGuard(pid_t)
    /// Missing Video (yardımcı uygulama; paketin dışına kopyalanmışsa da yalnız düzenleyici)
    case videoEditor

    /// Yardımcının kimliği her şeyden önce gelir; bayrak gerekmez, klasör adı tek başına bir şey değiştirmez
    static func decide(helperID: Bool, arguments: [String]) -> StartupMode {
        if helperID { return .videoEditor }
        if let i = arguments.firstIndex(of: "--mouse-guard"), i + 1 < arguments.count, let pid = pid_t(arguments[i + 1]) {
            return .mouseGuard(pid)
        }
        return .menuBar
    }

    static var current: StartupMode { decide(helperID: AppResources.runsAsHelperID, arguments: CommandLine.arguments) }
}

/// Açılışta sırayla yapılanlar (MissingMain.main bunları çalıştırır; denemeler listeyi sınar)
enum StartupStep: String, CaseIterable {
    // Missing Video
    case readMissingSettings      // UserDefaults'a Missing'in alanı
    case videoApp                 // VideoAppDelegate, normal Dock uygulaması
    // Fare bekçisi
    case mouseGuard
    // Menü çubuğu uygulaması
    case singleInstance           // ikinci Missing kendini kapatır / eskisini kapatır
    case restoreMouseLeftovers
    case restoreMonitorLeftovers  // önceki çalışmadan kalan "kapalı say"ı geri aç
    case onboardingPrepare
    case migrations               // GlassTab/AudioHop ve özellik anahtarları
    case videoListener            // Missing Video'nun "kaydedildi" haberi
    case menuBarApp               // AppDelegate: durum simgesi, yakalayıcılar, kısayollar, ⌘Tab, fare, ekolayzır, güncelleyici…

    static let menuBarOnly: Set<StartupStep> = [.singleInstance, .restoreMouseLeftovers, .restoreMonitorLeftovers, .onboardingPrepare, .migrations,
                                                .videoListener, .menuBarApp, .mouseGuard]

    static func plan(for mode: StartupMode) -> [StartupStep] {
        switch mode {
        case .videoEditor: return [.readMissingSettings, .videoApp]
        case .mouseGuard: return [.mouseGuard]
        case .menuBar: return [.singleInstance, .restoreMouseLeftovers, .restoreMonitorLeftovers, .onboardingPrepare, .migrations,
                               .videoListener, .menuBarApp]
        }
    }
}

// MARK: - Ayarlar

enum VideoDefaults {
    /// Missing'in ayar alanı (tema, dil, özellikler)
    static let mainDomain = AppResources.mainID
    static let helperID = AppResources.helperID

    /// Missing'e ait, düzenleyici yolunun okuduğu anahtarlar: yardımcının kendi alanında durmaz
    static let mainOwnedKeys = ["files.theme", "app.language", "files.enabled", "files.broll.enabled",
                                "optionZoom.enabled", "features.suspended"]

    /// Okumalar Missing'in alanından gelsin (yardımcıda, her şeyden önce)
    static func readMissingSettings(_ d: UserDefaults = .standard) {
        d.addSuite(named: mainDomain)
    }

    /// Yardımcının alanına yanlışlıkla yazılmış Missing anahtarlarını sil (okuma yeniden Missing'den gelir)
    static func scrub(_ d: UserDefaults = .standard, domain: String = helperID) {
        guard let own = d.persistentDomain(forName: domain) else { return }
        for k in mainOwnedKeys where own[k] != nil { d.removeObject(forKey: k) }
    }

    /// Missing'de değişen temayı al (yardımcı öne gelince)
    @MainActor static func syncTheme() {
        CFPreferencesAppSynchronize(mainDomain as CFString)
        let raw = CFPreferencesCopyAppValue("files.theme" as CFString, mainDomain as CFString) as? String
        let t = FilesTheme(rawValue: raw ?? "") ?? .missing
        if FilesThemeStore.shared.theme != t { FilesThemeStore.shared.theme = t }
        scrub()
    }
}

/// Dosyalar her yerde çözülmüş, sadeleştirilmiş yolla karşılaştırılır (bağlantılı klasörden gelse de aynı dosya)
enum VideoPaths {
    static func resolved(_ url: URL) -> URL { url.resolvingSymlinksInPath().standardizedFileURL }
    static func key(_ url: URL) -> String { resolved(url).path.precomposedStringWithCanonicalMapping }
    static func folderKey(of url: URL) -> String { key(resolved(url).deletingLastPathComponent()) }
}

// MARK: - İstek dosyası

struct VideoRequest: Codable, Equatable {
    enum Kind: String, Codable { case edit, broll }
    static let currentVersion = 1
    /// Yardımcının okuyacağı en büyük istek dosyası
    static let maxFileSize = 1 << 20

    var version = VideoRequest.currentVersion
    /// İstek kimliği: kaydedildi haberinde geri gelir, Missing yalnız kendi gönderdiklerini kabul eder
    var id: String
    var kind: Kind
    var paths: [String]
    /// İsteyen Dosyalar penceresinin numarası (kaydedince dosya orada seçilir)
    var window: Int?
    /// İsteyen Missing'in süreci (kaydedildi haberi ona gider)
    var pid: Int32
    /// Açılış canlandırmasının başladığı yer (ekran koordinatı: x, y, genişlik, yükseklik)
    var sourceFrame: [Double]?
    var created: Double

    init(kind: Kind, paths: [String], window: Int?, pid: Int32, sourceFrame: NSRect?, created: Date = Date(),
         id: String = UUID().uuidString) {
        self.id = id
        self.kind = kind
        self.paths = paths
        self.window = window
        self.pid = pid
        self.sourceFrame = sourceFrame.map { [Double($0.minX), Double($0.minY), Double($0.width), Double($0.height)] }
        self.created = created.timeIntervalSince1970
    }

    var urls: [URL] { paths.map { URL(fileURLWithPath: $0) } }
    var frame: NSRect? {
        guard let f = sourceFrame, f.count == 4, f.allSatisfy(\.isFinite) else { return nil }
        return NSRect(x: f[0], y: f[1], width: f[2], height: f[3])
    }
    /// Sonucun yazılabileceği (ve Missing'in gösterebileceği) klasörler: dosyaların klasörleri
    var folderKeys: Set<String> { Set(urls.map(VideoPaths.folderKey)) }

    /// Bu sürüm işleyebilir mi
    var isValid: Bool {
        guard version == Self.currentVersion, !id.isEmpty, id.count <= 64, paths.allSatisfy({ $0.hasPrefix("/") }) else { return false }
        switch kind {
        case .edit: return paths.count == 1
        case .broll: return paths.count >= 2 && paths.count <= 2000
        }
    }

    static let fileExtension = "missingvideo"
    static let folderName = "Missing-Video"

    /// Gizli klasör (yalnız bu kullanıcı): geçici klasörde
    static func folder(in tmp: URL = FileManager.default.temporaryDirectory) -> URL {
        tmp.appendingPathComponent(folderName, isDirectory: true)
    }

    func encoded() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return try e.encode(self)
    }

    static func decode(_ data: Data) -> VideoRequest? {
        guard data.count <= maxFileSize, let r = try? JSONDecoder().decode(VideoRequest.self, from: data), r.isValid else { return nil }
        return r
    }

    /// Klasöre yaz (önce eski, sahipsiz kalmış istekleri temizler)
    func write(into dir: URL) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        for name in (try? fm.contentsOfDirectory(atPath: dir.path)) ?? [] where name.hasSuffix("." + Self.fileExtension) {
            let u = dir.appendingPathComponent(name)
            if let d = (try? fm.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date, Date().timeIntervalSince(d) > 60 {
                try? fm.removeItem(at: u)
            }
        }
        let url = dir.appendingPathComponent("request-\(UUID().uuidString).\(Self.fileExtension)")
        try encoded().write(to: url, options: .atomic)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        return url
    }

    /// Uzantısı istek uzantısı mı (böyle bir dosya içeren açma olayı yalnız istekle yönetilir)
    static func looksLikeRequest(_ url: URL) -> Bool { url.isFileURL && url.pathExtension == fileExtension }

    static func isRequestFile(_ url: URL) -> Bool {
        looksLikeRequest(url) && url.deletingLastPathComponent().lastPathComponent == folderName
    }

    /// Yardımcı isteği alır: okur ve siler. Silemediyse (Missing geri aldıysa) nil: iş onun değil.
    /// Çok büyük ya da çözülemeyen dosya: silinir, hiçbir şey açılmaz.
    static func claim(_ url: URL) -> VideoRequest? {
        guard isRequestFile(url) else { return nil }
        let size = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.intValue ?? 0
        guard size <= maxFileSize else { _ = try? FileManager.default.removeItem(at: url); return nil }
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        guard (try? FileManager.default.removeItem(at: url)) != nil else { return nil }
        return decode(data)
    }

    /// Missing isteği geri alır. true: dosya hâlâ duruyordu ve silindi → düzenleyiciyi kendisi açar.
    static func reclaim(_ url: URL) -> Bool {
        (try? FileManager.default.removeItem(at: url)) != nil
    }
}

/// Missing'in gönderdiği istekler (kaydedildi haberi yalnız bunlar için kabul edilir): sınırlı, süresi dolar
struct VideoSentRequests {
    struct Entry { let folders: Set<String>; let window: Int?; let created: Date }
    static let limit = 32
    static let lifetime: TimeInterval = 24 * 3600
    private(set) var entries: [String: Entry] = [:]

    mutating func remember(_ r: VideoRequest, now: Date = Date()) {
        prune(now: now)
        entries[r.id] = Entry(folders: r.folderKeys, window: r.window, created: now)
        while entries.count > Self.limit, let oldest = entries.min(by: { $0.value.created < $1.value.created })?.key {
            entries[oldest] = nil
        }
    }

    mutating func forget(_ id: String) { entries[id] = nil }

    mutating func prune(now: Date = Date()) {
        entries = entries.filter { now.timeIntervalSince($0.value.created) < Self.lifetime }
    }

    /// Haber geçerli mi: bilinen istek ve yazılan dosya o isteğin dosyalarının klasöründe. Geçerliyse isteği kullanır.
    mutating func accept(id: String, written: URL, now: Date = Date()) -> Entry? {
        prune(now: now)
        guard let e = entries[id], e.folders.contains(VideoPaths.folderKey(of: written)) else { return nil }
        entries[id] = nil
        return e
    }
}

// MARK: - Missing tarafı: isteği gönder, olmazsa kendinde aç

@MainActor enum VideoLauncher {
    static let savedNote = Notification.Name("com.firewallstudio.audiotab.video.saved")
    /// Gizli anahtar: false ise düzenleyici hep Missing'in içinde açılır (sorun olursa elle kapatmak için)
    static let separateAppKey = "video.separateApp"
    /// Yardımcı çalışıyorsa / ilk kez açılıyorsa isteği alması için beklenen süre
    static let waitRunning: TimeInterval = 4
    static let waitLaunching: TimeInterval = 6
    /// Bu oturumda yardımcı bir isteği almadı: bir daha denenmez (Missing yeniden açılınca sıfırlanır)
    static var helperUnresponsive = false
    static var sent = VideoSentRequests()

    /// Yardımcı paketi kullanılabilir mi: çalıştırılabilir dosya ve doğru kimlikli Info.plist (imza burada denetlenmez)
    static func usableHelper(at app: URL) -> Bool {
        let exe = app.appendingPathComponent("Contents/MacOS/Missing Video")
        guard FileManager.default.isExecutableFile(atPath: exe.path),
              let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
              info["CFBundleIdentifier"] as? String == VideoDefaults.helperID,
              info["CFBundleExecutable"] as? String == "Missing Video" else { return false }
        // Karantinadaki ya da taşınmadan açılmış (App Translocation) kopyada Gatekeeper yardımcıyı sorabilir: kendinde aç
        if app.path.contains("/AppTranslocation/") || getxattr(app.path, "com.apple.quarantine", nil, 0, 0, 0) >= 0 { return false }
        return true
    }

    /// Denemelerde sahtesi verilir
    static var helperURL: () -> URL? = {
        guard UserDefaults.standard.object(forKey: separateAppKey) as? Bool ?? true else { return nil }
        let app = AppResources.bundle.bundleURL.appendingPathComponent("Contents/Helpers/Missing Video.app", isDirectory: true)
        return usableHelper(at: app) ? app : nil
    }
    static var isHelperRunning: () -> Bool = {
        !NSRunningApplication.runningApplications(withBundleIdentifier: VideoDefaults.helperID).isEmpty
    }
    /// İsteği yardımcıya açtır; hata olursa `done(false)`
    static var openWithHelper: ([URL], URL, @escaping (Bool) -> Void) -> Void = { urls, app, done in
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = true
        NSWorkspace.shared.open(urls, withApplicationAt: app, configuration: cfg) { _, error in
            DispatchQueue.main.async { done(error == nil) }
        }
    }
    static var after: (TimeInterval, @escaping () -> Void) -> Void = { d, f in
        DispatchQueue.main.asyncAfter(deadline: .now() + d) { MainActor.assumeIsolated { f() } }
    }
    static var requestFolder: () -> URL = { VideoRequest.folder() }

    /// Dosyayı düzenle (Dosyalar'daki makas, sağ tık › Düzenle…)
    static func edit(_ url: URL, from c: FilesWindowController?, sourceFrame: NSRect?) {
        let real = VideoPaths.resolved(url)
        // Missing'de açık kalmış (yardımcı yokken açılan) düzenleyici
        if let e = FilesMediaEditor.editor(for: url) ?? FilesMediaEditor.editor(for: real)
            ?? FilesMediaEditor.editors.values.first(where: { !$0.isBroll && !$0.isClosed && VideoPaths.key($0.url) == VideoPaths.key(real) }) {
            e.bringToFront()
            return
        }
        let req = VideoRequest(kind: .edit, paths: [real.path], window: c?.window?.windowNumber, pid: getpid(), sourceFrame: sourceFrame)
        send(req) { [weak c] in
            FilesMediaEditor.open(url, from: c, sourceFrame: sourceFrame)
            inProcessEditorsChanged()
        }
    }

    /// B-roll (en az iki görsel / video): pencere Missing Video'da açılır; olmazsa Dosyalar penceresinin sayfası,
    /// o pencere kapanmış / küçültülmüşse ayrı pencere
    static func broll(_ urls: [URL], from c: FilesWindowController?, window: NSWindow) {
        let req = VideoRequest(kind: .broll, paths: urls.map { VideoPaths.resolved($0).path }, window: c?.window?.windowNumber,
                               pid: getpid(), sourceFrame: nil)
        send(req) { [weak c, weak window] in
            watchInProcessEditors()
            if let window, window.isVisible, !window.isMiniaturized, window.attachedSheet == nil {
                FilesBrollSheet.show(on: window, urls: urls, controller: c)
            } else {
                FilesBrollSheet.showStandalone(urls: urls)
            }
        }
    }

    /// Sonuç: yardımcı aldı mı (denemeler için)
    enum Outcome: Equatable {
        case helper, fallbackNoHelper, fallbackUnresponsive, fallbackOpenFailed, fallbackTimeout, fallbackWriteFailed
    }

    /// Yalnız istek dosyası açtırılır (dosyaların kendisi değil): yardımcı istekten başka bir şeye bakmaz,
    /// aynı dosya iki yerde açılamaz
    static func send(_ req: VideoRequest, fallback: @escaping () -> Void, finished: @escaping (Outcome) -> Void = { _ in }) {
        if helperUnresponsive { fallback(); finished(.fallbackUnresponsive); return }
        guard let app = helperURL() else { fallback(); finished(.fallbackNoHelper); return }
        guard let file = try? req.write(into: requestFolder()) else { fallback(); finished(.fallbackWriteFailed); return }
        sent.remember(req)
        let wait = isHelperRunning() ? waitRunning : waitLaunching
        var settled = false
        func settle(_ o: Outcome) {
            guard !settled else { return }
            settled = true
            if o != .helper {
                sent.forget(req.id)
                helperUnresponsive = true   // bu oturumda bekletmeden kendinde aç
                fallback()
            }
            finished(o)
        }
        openWithHelper([file], app) { ok in
            if !ok, VideoRequest.reclaim(file) { settle(.fallbackOpenFailed) }
        }
        after(wait) {
            if VideoRequest.reclaim(file) { settle(.fallbackTimeout) } else { settle(.helper) }
        }
    }

    // MARK: Kaydedildi haberi

    /// Missing açılırken bir kez: yardımcı kaydettiği dosyayı haber verir, Dosyalar'da seçili gösterilir
    static func listen() {
        DistributedNotificationCenter.default().addObserver(forName: savedNote, object: nil, queue: .main) { note in
            let info = note.userInfo ?? [:]
            guard let path = info["path"] as? String, path.hasPrefix("/"), let id = info["request"] as? String,
                  (info["pid"] as? NSNumber)?.int32Value == getpid() else { return }
            let last = (info["last"] as? NSNumber)?.boolValue ?? true
            MainActor.assumeIsolated { received(id: id, written: URL(fileURLWithPath: path), last: last) }
        }
    }

    /// Bilinmeyen istek ya da isteğin klasörü dışındaki dosya: yok sayılır
    static func received(id: String, written: URL, last: Bool) {
        guard let e = sent.accept(id: id, written: written) else { return }
        helperSaved(written, window: e.window, last: last)
    }

    /// Süreç içindeki düzenleyicinin kaydedince yaptığının aynısı (FilesMediaEditorController.saved)
    static func helperSaved(_ written: URL, window: Int?, last: Bool) {
        let dir = written.deletingLastPathComponent()
        if let n = window, let c = FilesManager.shared.windowController(number: n), c.window?.isVisible == true,
           VideoPaths.key(c.tab.url) == VideoPaths.key(dir) {
            FileIcons.shared.forget(written)
            c.tab.pendingSelect = [written]
            c.tab.reload()
            return
        }
        // Yardımcıda başka düzenleyici açıksa Dosyalar öne gelip onu örtmesin
        if last, FilesManager.shared.hasWindows { FilesManager.shared.reveal(written) }
    }

    // MARK: Süreç içindeki düzenleyici: Dock'ta kal

    private static var watching = false

    /// Düzenleyici penceresi kapanınca Dock durumu yeniden hesaplanır
    static func watchInProcessEditors() {
        guard !watching else { return }
        watching = true
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { note in
            guard note.object is FilesMediaEditorWindow else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { FilesManager.shared.editorsChanged() } }
        }
        // B-roll sayfasından açılan düzenleyici: pencere öne gelince
        NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { note in
            guard note.object is FilesMediaEditorWindow else { return }
            MainActor.assumeIsolated { FilesManager.shared.editorsChanged() }
        }
    }

    static func inProcessEditorsChanged() {
        watchInProcessEditors()
        FilesManager.shared.editorsChanged()
    }
}

/// Missing'in Dock'ta (normal uygulama) durup durmayacağı: Dosyalar penceresi ya da düzenleyici açıkken durur
enum VideoDockPresence {
    static func wantsRegular(filesWindows: Int, editors: Int) -> Bool { filesWindows > 0 || editors > 0 }
    @MainActor static var openEditors: () -> Int = { FilesMediaEditor.editors.count + FilesDocEditor.openCount }
}

// MARK: - Kaydedince

extension FilesMediaEditor {
    /// Yardımcıda: kaydedilen dosyayı Missing'e haber ver (Dosyalar penceresi bu süreçte yok). nil: süreç içi davranış.
    static var revealSaved: ((URL, FilesMediaEditorController) -> Void)?
}

// MARK: - Çıkış: kaydedilmemiş değişiklikler

/// ⌘Q: önce değişmiş düzenleyicilerin her biri için düzenleyicinin kendi sorusu, sırayla. Hepsi kaydedilip ya da
/// kaydedilmeden kapanınca uygulama kapanır (değişmemişler ancak o zaman). Herhangi birinde Vazgeç, kaydetme
/// penceresinden vazgeçme ya da başarısız / iptal edilen kayıt: çıkış biter, bütün pencereler açık kalır.
/// Saf durum makinesi: denetleyici her çeyrek saniyede o anki düzenleyicinin durumunu verir.
struct VideoQuitSequence: Equatable {
    struct Snapshot: Equatable {
        var id: String
        var modified = false
        var closed = false
        var hasSheet = false
        var overlay = false
        var saving = false
    }
    enum Action: Equatable {
        case terminate            // hepsi çözüldü: kapan
        case refuse(String)       // şimdi sorulamaz (kayıt sürüyor, soru / kaydet penceresi zaten açık): öne getir, bip
        case ask(String)          // bu düzenleyicinin kapatma sorusu (performClose)
        case wait
        case abort(String?)       // vazgeçildi: çıkış biter
    }

    private(set) var pending: [String]
    /// Sorusu gösterilen düzenleyici (sıradakiler henüz sorulmadı)
    private(set) var asked: String?
    private(set) var sawPrompt = false
    private(set) var idleTicks = 0
    /// Soru hiç görünmezse (~1 sn) çıkış biter
    static let maxIdleTicks = 4

    var current: String? { pending.first }

    static func start(_ editors: [Snapshot]) -> (VideoQuitSequence?, Action) {
        let open = editors.filter { !$0.closed }
        if let busy = open.first(where: { $0.saving }) { return (nil, .refuse(busy.id)) }
        let modified = open.filter(\.modified)
        guard let first = modified.first else { return (nil, .terminate) }
        if let blocked = open.first(where: { $0.hasSheet || $0.overlay }) { return (nil, .refuse(blocked.id)) }
        return (VideoQuitSequence(pending: modified.map(\.id), asked: first.id), .ask(first.id))
    }

    /// `all`: şu an açık bütün düzenleyiciler (sıra bitince sonradan değişmiş olanlar da sorulur);
    /// `lookup`: düzenleyicinin şimdiki durumu (nil: kapanmış, gitmiş)
    mutating func tick(all: [String] = [], _ lookup: (String) -> Snapshot?) -> Action {
        while true {
            if pending.isEmpty {
                // Sorulanlar bitti: bu arada değişmiş (ya da yeniden değişmiş) açık düzenleyici kaldıysa o da sorulur
                let more = all.filter { id in lookup(id).map { !$0.closed && $0.modified } ?? false }
                guard !more.isEmpty else { return .terminate }
                pending = more
            }
            let id = pending[0]
            guard let s = lookup(id), !s.closed else {
                // Çözüldü (kaydedildi ya da kaydedilmeden kapandı) ya da kullanıcı kapattı: sıradaki
                pending.removeFirst()
                if asked == id { asked = nil }
                sawPrompt = false
                idleTicks = 0
                continue
            }
            if asked != id {
                // Sırası geldi: değişikliği kalmadıysa (geri alındı) iş bitti; soru / kaydet penceresi açıksa sorulamaz
                if !s.modified { pending.removeFirst(); continue }
                if s.hasSheet || s.overlay || s.saving { return .abort(id) }
                asked = id
                sawPrompt = false
                idleTicks = 0
                return .ask(id)
            }
            if s.hasSheet || s.overlay || s.saving { sawPrompt = true; idleTicks = 0; return .wait }
            if sawPrompt { return .abort(id) }          // soru ya da kaydet penceresi kapandı, pencere açık
            idleTicks += 1
            return idleTicks > Self.maxIdleTicks ? .abort(id) : .wait
        }
    }
}

// MARK: - Missing Video uygulaması

@MainActor enum VideoApp {
    private static var delegate: VideoAppDelegate?

    /// Yardımcının girişi: Missing'in alanından okumaya başla, sonra uygulama
    static func run() {
        // Pencereler geri getirilmez (yalnız bu süreçte geçerli kayıt; hiçbir alana yazılmaz)
        UserDefaults.standard.register(defaults: ["NSQuitAlwaysKeepsWindows": false])
        let app = NSApplication.shared
        Diag.start(role: .video)   // donma / çökme kayıtları (Missing'inkilerle aynı klasörde, video.log)
        let d = VideoAppDelegate()
        delegate = d
        app.delegate = d
        app.setActivationPolicy(.regular)
        app.run()
    }
}

@MainActor final class VideoAppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    /// Düzenleyicinin geldiği istek ve Missing'in süreci (düzenleyici anahtarına göre)
    private struct Origin { let request: String; let pid: Int32 }
    private var origins: [String: Origin] = [:]
    private var receivedOpen = false
    private var choosing = false
    private var quit: VideoQuitSequence?
    private var quitTimer: Timer?
    private var quitApproved = false
    private var monitors: [Any] = []

    /// Başlatılan parçalar (denemeler: menü çubuğu makinesinin hiçbiri yok)
    static let subsystems = ["mainMenu", "requestHandler", "optionZoomInApp", "themeSync", "quitWhenIdle"]

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Oturum açılışında kendiliğinden yeniden açılmasın (açıkken çıkış yapıldıysa)
        NSApp.disableRelaunchOnLogin()
        VideoDefaults.scrub()
        NSApp.mainMenu = VideoMenu.make(target: self)
        NSApp.windowsMenu = NSApp.mainMenu?.item(withTag: VideoMenu.windowTag)?.submenu
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        FilesMediaEditor.revealSaved = { [weak self] url, editor in self?.saved(url, editor) }
        installOptionZoom()
        let nc = NotificationCenter.default
        nc.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { VideoAppDelegate.current?.scheduleIdleCheck() }
        }
        for n in [NSWindow.didBecomeKeyNotification, NSWindow.didBecomeMainNotification] {
            nc.addObserver(forName: n, object: nil, queue: .main) { note in
                MainActor.assumeIsolated { (note.object as? NSWindow)?.isRestorable = false }
            }
        }
        nc.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { VideoDefaults.syncTheme() }
        }
        nc.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { VideoDefaults.scrub() }
        }
        // İstekle açıldıysa application(_:open:) çoktan geldi. Elle açıldıysa (Spotlight, Finder): dosya seçtir
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                if !self.receivedOpen, FilesMediaEditor.editors.isEmpty { self.choose() } else { self.quitIfIdle() }
            }
        }
    }

    private static var current: VideoAppDelegate? { NSApp.delegate as? VideoAppDelegate }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
    func application(_ app: NSApplication, shouldSaveSecureApplicationState coder: NSCoder) -> Bool { false }
    func application(_ app: NSApplication, shouldRestoreSecureApplicationState coder: NSCoder) -> Bool { false }

    // MARK: İstekler

    /// Olayda bir istek dosyası varsa olayı yalnız istek yönetir: yanındaki her şey yok sayılır; istek alınamadıysa
    /// (Missing geri aldı, bozuk, büyük) hiçbir şey açılmaz. İstek yoksa: Dock'a bırakılan dosyalar.
    func application(_ application: NSApplication, open urls: [URL]) {
        receivedOpen = true
        switch Self.route(urls) {
        case .requests(let files):
            let taken = files.compactMap(VideoRequest.claim)
            for r in taken { handle(r) }
            if taken.isEmpty { scheduleIdleCheck() }
        case .files(let media):
            openFiles(media)
        }
    }

    enum OpenRoute: Equatable { case requests([URL]), files([URL]) }

    /// Açma olayının yolu (denemeler sınar)
    static func route(_ urls: [URL]) -> OpenRoute {
        if urls.contains(where: VideoRequest.looksLikeRequest) { return .requests(urls.filter(VideoRequest.isRequestFile)) }
        var seen = Set<String>()
        return .files(urls.map(VideoPaths.resolved).filter { seen.insert(VideoPaths.key($0)).inserted })
    }

    /// Bu dosya için açık düzenleyici (bağlantılı yoldan gelse de)
    private func openEditor(for url: URL) -> FilesMediaEditorController? {
        let k = VideoPaths.key(url)
        return FilesMediaEditor.editors.values.first { !$0.isBroll && !$0.isClosed && VideoPaths.key($0.url) == k }
    }

    /// Düzenleyiciyi aç ya da açıksa öne getir
    @discardableResult
    private func edit(_ url: URL, frame: NSRect?) -> FilesMediaEditorController? {
        if let e = openEditor(for: url) { e.bringToFront(); return e }
        let real = VideoPaths.resolved(url)
        FilesMediaEditor.open(real, from: nil, sourceFrame: frame)
        return FilesMediaEditor.editor(for: real)
    }

    private func handle(_ r: VideoRequest) {
        NSApp.activate(ignoringOtherApps: true)
        let origin = Origin(request: r.id, pid: r.pid)
        switch r.kind {
        case .edit:
            guard let url = r.urls.first, let e = edit(url, frame: r.frame) else { scheduleIdleCheck(); return }
            origins[e.key] = origin
        case .broll:
            FilesBrollSheet.showStandalone(urls: r.urls) { [weak self] e in self?.origins[e.key] = origin }
        }
    }

    /// Dock'a bırakılan ya da seçilen dosyalar: tek ses / video düzenlenir, birden çok görsel / video B-roll olur
    private func openFiles(_ urls: [URL]) {
        let editable = urls.filter(FilesMediaEditor.canEdit)
        let broll = urls.filter(BrollMedia.isUsable)
        if urls.count >= 2, broll.count >= 2, FeatureID.broll.isOn {
            NSApp.activate(ignoringOtherApps: true)
            FilesBrollSheet.showStandalone(urls: broll)
        } else if !editable.isEmpty {
            NSApp.activate(ignoringOtherApps: true)
            for u in editable.prefix(5) { edit(u, frame: nil) }
        } else {
            NSSound.beep()
        }
        scheduleIdleCheck()
    }

    /// Dosya seç (elle açılınca, Dock'a tıklanınca, Dosya › Aç…)
    @objc func openDocument(_ sender: Any?) { choose() }

    private func choose() {
        guard !choosing else { return }
        choosing = true
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.audiovisualContent, .image]
        panel.prompt = L("Aç")
        panel.message = L("Düzenlenecek dosyaları seç")
        let ok = panel.runModal() == .OK
        choosing = false
        if ok, !panel.urls.isEmpty { openFiles(Self.route(panel.urls).filesOrEmpty) } else { scheduleIdleCheck() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag, FilesMediaEditor.editors.isEmpty { choose() }
        return true
    }

    // MARK: Kaydedince Missing'e haber

    private func saved(_ url: URL, _ editor: FilesMediaEditorController) {
        guard let o = origins.removeValue(forKey: editor.key) else { return }   // elle açılan dosya: haber yok
        let last = FilesMediaEditor.editors.values.allSatisfy { $0 === editor || $0.isClosed }
        let info: [String: Any] = ["path": url.path, "request": o.request, "pid": NSNumber(value: o.pid),
                                   "last": NSNumber(value: last)]
        DistributedNotificationCenter.default().postNotificationName(VideoLauncher.savedNote, object: nil,
                                                                     userInfo: info, deliverImmediately: true)
    }

    // MARK: ⌥ + tekerlek (yalnız uygulama içi dinleyici; yakalayıcı yok)

    private func installOptionZoom() {
        if let m = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel, handler: { e in
            MainActor.assumeIsolated { OptionZoomController.shared.handleLocal(e) ? nil : e }
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged, handler: { e in
            MainActor.assumeIsolated {
                if e.modifierFlags.intersection([.option, .shift, .command, .control]) != .option {
                    OptionZoomController.shared.local.end()
                }
            }
            return e
        }) { monitors.append(m) }
    }

    // MARK: Kapanış

    private func scheduleIdleCheck() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            MainActor.assumeIsolated { self?.quitIfIdle() }
        }
    }

    /// Son düzenleyici (ve B-roll penceresi) kapandı: uygulama kapanır
    private func quitIfIdle() {
        guard quit == nil, !choosing, FilesMediaEditor.editors.isEmpty, NSApp.modalWindow == nil,
              !NSApp.windows.contains(where: { $0.isVisible && $0.styleMask.contains(.titled) }) else { return }
        NSApp.terminate(nil)
    }

    private func editor(_ key: String) -> FilesMediaEditorController? {
        FilesMediaEditor.editors[key].flatMap { $0.isClosed ? nil : $0 }
    }

    private func snapshot(_ e: FilesMediaEditorController) -> VideoQuitSequence.Snapshot {
        .init(id: e.key, modified: e.state.project?.isModified == true, closed: e.isClosed,
              hasSheet: e.window.attachedSheet != nil, overlay: e.state.overlay != nil, saving: e.isSaving)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if quitApproved { return .terminateNow }
        if let q = quit {
            // Sıra sürüyor: ikinci soru yok, o anki düzenleyici öne gelir
            if let id = q.current { editor(id)?.bringToFront() }
            return .terminateCancel
        }
        let (seq, action) = VideoQuitSequence.start(FilesMediaEditor.editors.values.map(snapshot))
        quit = seq
        if perform(action) { return .terminateNow }
        guard quit != nil else { return .terminateCancel }
        // Sorular sürüyor: yanıt sıra bitince (oturum kapatma / yeniden başlatma da o zaman sürer ya da iptal olur)
        replyPending = true
        replyDeadline?.cancel()
        let w = DispatchWorkItem { MainActor.assumeIsolated { VideoAppDelegate.current?.replyTimedOut() } }
        replyDeadline = w
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.replyTimeout, execute: w)
        return .terminateLater
    }

    /// Kapanma isteğine yanıt en geç bu kadar bekler; sonra çıkış iptal (pencereler açık kalır, hiçbir şey kaybolmaz)
    static let replyTimeout: TimeInterval = 60
    private var replyPending = false
    private var replyDeadline: DispatchWorkItem?

    private func reply(_ quit: Bool) {
        replyDeadline?.cancel()
        replyDeadline = nil
        guard replyPending else {
            if quit { NSApp.terminate(nil) }
            return
        }
        replyPending = false
        NSApp.reply(toApplicationShouldTerminate: quit)
    }

    private func replyTimedOut() {
        guard replyPending else { return }
        if let id = quit?.current { editor(id)?.bringToFront() }
        endQuit()
        reply(false)
    }

    /// true: hemen kapan
    private func perform(_ action: VideoQuitSequence.Action) -> Bool {
        switch action {
        case .terminate:
            endQuit()
            quitApproved = true
            return true
        case .refuse(let id):
            endQuit()
            editor(id)?.bringToFront()
            NSSound.beep()
        case .ask(let id):
            guard let e = editor(id), e.window.attachedSheet == nil, e.state.overlay == nil else {
                endQuit()
                editor(id)?.bringToFront()
                return false
            }
            e.bringToFront()
            e.window.performClose(nil)
            startQuitTimer()
        case .wait:
            break
        case .abort(let id):
            endQuit()
            if let id { editor(id)?.bringToFront() }
        }
        return false
    }

    private func startQuitTimer() {
        guard quitTimer == nil else { return }
        let t = Timer(timeInterval: 0.25, repeats: true) { _ in
            MainActor.assumeIsolated { VideoAppDelegate.current?.quitTick() }
        }
        RunLoop.main.add(t, forMode: .common)
        quitTimer = t
    }

    private func quitTick() {
        guard var q = quit else { endQuit(); return }
        let all = FilesMediaEditor.editors.values.filter { !$0.isClosed }.map(\.key).sorted()
        let action = q.tick(all: all) { [weak self] id in
            guard let e = FilesMediaEditor.editors[id] else { return nil }
            return self?.snapshot(e)
        }
        if quit != nil { quit = q }
        if perform(action) {
            reply(true)
        } else if quit == nil {
            reply(false)   // vazgeçildi / sorulamadı
        }
    }

    private func endQuit() {
        quit = nil
        quitTimer?.invalidate()
        quitTimer = nil
    }

    func applicationWillTerminate(_ notification: Notification) {
        BrollPlaceholder.cleanUp()
        VideoDefaults.scrub()
    }

    // MARK: Menü eylemleri (pencere zincirinde karşılanmayanlar buraya gelir)

    private var keyEditor: FilesMediaEditorController? {
        let w = NSApp.keyWindow ?? NSApp.mainWindow
        return FilesMediaEditor.editors.values.first { $0.window === w && !$0.isClosed }
    }

    /// Yazı alanı odaktaysa geri alma onun (NSWindow undo:'yu kendisi karşıladığı için ayrı seçici)
    private var textUndo: UndoManager? {
        guard let tv = NSApp.keyWindow?.firstResponder as? NSTextView else { return nil }
        return tv.undoManager
    }

    @objc func videoUndo(_ sender: Any?) {
        if let u = textUndo { if u.canUndo { u.undo() } } else { keyEditor?.undo() }
    }
    @objc func videoRedo(_ sender: Any?) {
        if let u = textUndo { if u.canRedo { u.redo() } } else { keyEditor?.redo() }
    }
    @objc func saveDocument(_ sender: Any?) { keyEditor?.showSave() }

    @objc func showAbout(_ sender: Any?) {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.applicationName: "Missing Video"])
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(videoUndo(_:)):
            if let u = textUndo { return u.canUndo }
            return keyEditor?.state.project?.canUndo == true && keyEditor?.state.overlay == nil
        case #selector(videoRedo(_:)):
            if let u = textUndo { return u.canRedo }
            return keyEditor?.state.project?.canRedo == true && keyEditor?.state.overlay == nil
        case #selector(saveDocument(_:)): return keyEditor?.state.project != nil && keyEditor?.isSaving == false
        default: return true
        }
    }
}

extension VideoAppDelegate.OpenRoute {
    var filesOrEmpty: [URL] { if case .files(let u) = self { return u } else { return [] } }
}

// MARK: - Menü çubuğu

@MainActor enum VideoMenu {
    static let windowTag = 7001

    static func make(target: AnyObject) -> NSMenu {
        let main = NSMenu()
        func item(_ title: String, _ action: Selector?, _ key: String = "", _ mods: NSEvent.ModifierFlags = [.command],
                  target t: AnyObject? = nil) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.keyEquivalentModifierMask = key.isEmpty ? [] : mods
            i.target = t
            return i
        }
        func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
            let top = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let m = NSMenu(title: title)
            items.forEach(m.addItem)
            top.submenu = m
            main.addItem(top)
            return top
        }

        _ = submenu("Missing Video", [
            item(L("Missing Video Hakkında"), #selector(VideoAppDelegate.showAbout(_:)), target: target),
            .separator(),
            item(L("Missing Video'yu gizle"), #selector(NSApplication.hide(_:)), "h"),
            item(L("Diğerlerini gizle"), #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item(L("Tümünü göster"), #selector(NSApplication.unhideAllApplications(_:))),
            .separator(),
            item(L("Missing Video'dan çık"), #selector(NSApplication.terminate(_:)), "q"),
        ])
        // Kısayollar düzenleyici penceresinde de karşılanır (⌘Z / ⌘S / ⌘W önce ona gider); menü tıklama için
        _ = submenu(L("Dosya"), [
            item(L("Aç…"), #selector(VideoAppDelegate.openDocument(_:)), "o", target: target),
            .separator(),
            item(L("Kapat"), #selector(NSWindow.performClose(_:)), "w"),
            item(L("Kaydet…"), #selector(VideoAppDelegate.saveDocument(_:)), "s", target: target),
        ])
        _ = submenu(L("Düzen"), [
            item(L("Geri al"), #selector(VideoAppDelegate.videoUndo(_:)), "z", target: target),
            item(L("Yinele"), #selector(VideoAppDelegate.videoRedo(_:)), "z", [.command, .shift], target: target),
            .separator(),
            item(L("Kes"), #selector(NSText.cut(_:)), "x"),
            item(L("Kopyala"), #selector(NSText.copy(_:)), "c"),
            item(L("Yapıştır"), #selector(NSText.paste(_:)), "v"),
            item(L("Tümünü seç"), #selector(NSText.selectAll(_:)), "a"),
        ])
        _ = submenu(L("Görünüm"), [
            item(L("Tam ekran"), #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ])
        let window = submenu(L("Pencere"), [
            item(L("Dock'a küçült"), #selector(NSWindow.performMiniaturize(_:)), "m"),
            item(L("Büyüt"), #selector(NSWindow.performZoom(_:))),
            .separator(),
            item(L("Tümünü öne getir"), #selector(NSApplication.arrangeInFront(_:))),
        ])
        window.tag = windowTag
        return main
    }
}
