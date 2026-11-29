import Foundation

// MARK: - Mole köprüsü · modeller
//
// Mole'un (tw93/Mole, GPL-3.0) çıktılarından okunan düz veri tipleri. Arayüz yok.
// JSON tipleri hoşgörülü çözülür: bilinmeyen anahtarlar yok sayılır, eksik ya da
// türü beklenmedik alanlar nil kalır (Mole'un bir alanı değiştirmesi bütün anlık
// görüntüyü düşürmesin). Metin ayrıştırmaları MoleParsers.swift'te.

// MARK: Hatalar

enum MoleError: Error, Equatable, LocalizedError {
    /// Paket içinde Mole yok ya da çalıştırılabilir değil
    case notAvailable
    /// Missing root olarak çalışıyor; Mole'u root olarak çalıştırmayız
    case runningAsRoot
    /// Başka bir işlem sürüyor (aynı anda tek işlem)
    case busy
    /// Mole sürümü ayrıştırıcıların yazıldığı sürüm değil (bulunan sürüm, okunamadıysa nil)
    case versionMismatch(found: String?)
    case timedOut
    case cancelled
    case launchFailed(errno: Int32)
    /// Mole sıfırdan farklı kodla çıktı (kod, stderr'in son satırları)
    case commandFailed(exitCode: Int32, detail: String)
    /// Çıktı beklenen biçimde değil (tanı için kısa açıklama, kullanıcıya gösterilmez)
    case invalidOutput(String)
    /// Ayar dosyası yazılamadı (dosya yolu tanı içindir)
    case configWriteFailed(String)
    /// Silme / kaldırma öncesi gereken tarama yapılmadı
    case notScanned

    var errorDescription: String? {
        switch self {
        case .notAvailable: return L("Mole bu kopyada bulunamadı")
        case .runningAsRoot: return L("Mole yönetici (root) olarak çalıştırılamaz")
        case .busy: return L("Başka bir işlem sürüyor")
        case .versionMismatch(let v): return L("Mole sürümü beklenenden farklı (%@)", v ?? "?")
        case .timedOut: return L("İşlem zaman aşımına uğradı")
        case .cancelled: return L("İşlem iptal edildi")
        case .launchFailed: return L("Mole başlatılamadı")
        case .commandFailed(let code, _): return L("Mole hata verdi (çıkış kodu %d)", Int(code))
        case .invalidOutput: return L("Mole'nin çıktısı okunamadı")
        case .configWriteFailed: return L("Ayar dosyası yazılamadı")
        case .notScanned: return L("Önce tarama yapılmalı")
        }
    }
}

// MARK: Hoşgörülü JSON çözümü

struct MoleAnyKey: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }
    init(_ s: String) { stringValue = s }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { return nil }
}

extension KeyedDecodingContainer where K == MoleAnyKey {
    /// Alan yoksa ya da türü uymuyorsa nil
    func soft<T: Decodable>(_ key: String, _ type: T.Type = T.self) -> T? {
        (try? decodeIfPresent(T.self, forKey: MoleAnyKey(key))) ?? nil
    }
    /// Sayı: JSON'da tam sayı da ondalık da olabilir
    func num(_ key: String) -> Double? { soft(key, Double.self) }
    func int(_ key: String) -> Int? {
        if let i = soft(key, Int.self) { return i }
        if let d = soft(key, Double.self), d.isFinite, abs(d) < 9e18 { return Int(d) }
        return nil
    }
    func i64(_ key: String) -> Int64? {
        if let i = soft(key, Int64.self) { return i }
        if let d = soft(key, Double.self), d.isFinite, abs(d) < 9e18 { return Int64(d) }
        return nil
    }
    /// Dizi: öğelerden çözülemeyenler atlanır
    func list<T: Decodable>(_ key: String, _ type: T.Type = T.self) -> [T]? {
        guard var arr = try? nestedUnkeyedContainer(forKey: MoleAnyKey(key)) else { return nil }
        var out: [T] = []
        while !arr.isAtEnd {
            if let v = try? arr.decode(T.self) { out.append(v) }
            else { _ = try? arr.decode(MoleSkip.self) }
        }
        return out
    }
}

/// Çözülemeyen bir dizi öğesini atlamak için
struct MoleSkip: Decodable { init(from decoder: Decoder) throws {} }

// MARK: Sistem durumu (status --json / --watch)

struct MoleStatusSnapshot: Decodable {
    var collectedAt: String?
    var host: String?
    var platform: String?
    var uptime: String?
    var uptimeSeconds: Double?
    var processCount: Int?
    var hardware: Hardware?
    var healthScore: Double?
    var healthMessage: String?
    var cpu: CPU?
    var gpus: [GPU]
    var memory: Memory?
    var disks: [Disk]
    var trashBytes: Int64?
    var trashSizeIsApproximate: Bool?
    var diskIO: DiskIO?
    var network: [NetworkInterface]
    var networkHistory: NetworkHistory?
    var proxy: Proxy?
    var batteries: [Battery]
    var thermal: Thermal?
    var bluetooth: [BluetoothDevice]
    var topProcesses: [Process]
    var zombieCount: Int?
    var processAlertCount: Int?

    struct Hardware: Decodable {
        var model, cpuModel, totalRAM, diskSize, osVersion, refreshRate: String?
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: MoleAnyKey.self)
            model = c.soft("model"); cpuModel = c.soft("cpu_model"); totalRAM = c.soft("total_ram")
            diskSize = c.soft("disk_size"); osVersion = c.soft("os_version"); refreshRate = c.soft("refresh_rate")
        }
    }
    struct CPU: Decodable {
        var usage: Double?
        var perCore: [Double]
        var perCoreEstimated: Bool?
        var load1, load5, load15: Double?
        var coreCount, logicalCPU, performanceCores, efficiencyCores: Int?
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: MoleAnyKey.self)
            usage = c.num("usage"); perCore = c.list("per_core", Double.self) ?? []
            perCoreEstimated = c.soft("per_core_estimated")
            load1 = c.num("load1"); load5 = c.num("load5"); load15 = c.num("load15")
            coreCount = c.int("core_count"); logicalCPU = c.int("logical_cpu")
            performanceCores = c.int("p_core_count"); efficiencyCores = c.int("e_core_count")
        }
    }
    struct GPU: Decodable {
        var name: String?
        /// -1: ölçülemedi (root olmadan powermetrics çalışmaz)
        var usage: Double?
        var memoryUsed, memoryTotal: Int64?
        var coreCount: Int?
        var note: String?
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: MoleAnyKey.self)
            name = c.soft("name"); usage = c.num("usage"); memoryUsed = c.i64("memory_used")
            memoryTotal = c.i64("memory_total"); coreCount = c.int("core_count"); note = c.soft("note")
        }
    }
    struct Memory: Decodable {
        var used, total, available, swapUsed, swapTotal, cached: Int64?
        var usedPercent: Double?
        var pressure: String?
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: MoleAnyKey.self)
            used = c.i64("used"); total = c.i64("total"); available = c.i64("available")
            swapUsed = c.i64("swap_used"); swapTotal = c.i64("swap_total"); cached = c.i64("cached")
            usedPercent = c.num("used_percent"); pressure = c.soft("pressure")
        }
    }
    struct Disk: Decodable {
        var mount, device, fileSystem, smartStatus: String?
        var used, total: Int64?
        var usedPercent: Double?
        var isExternal: Bool?
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: MoleAnyKey.self)
            mount = c.soft("mount"); device = c.soft("device"); fileSystem = c.soft("fstype")
            smartStatus = c.soft("smart_status"); used = c.i64("used"); total = c.i64("total")
            usedPercent = c.num("used_percent"); isExternal = c.soft("external")
        }
    }
    struct DiskIO: Decodable {
        var readRate, writeRate: Double?
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: MoleAnyKey.self)
            readRate = c.num("read_rate"); writeRate = c.num("write_rate")
        }
    }
    struct NetworkInterface: Decodable {
        var name, ip: String?
        /// MB/s
        var receiveRate, sendRate: Double?
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: MoleAnyKey.self)
            name = c.soft("name"); ip = c.soft("ip")
            receiveRate = c.num("rx_rate_mbs"); sendRate = c.num("tx_rate_mbs")
        }
    }
    struct NetworkHistory: Decodable {
        var receive, send: [Double]
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: MoleAnyKey.self)
            receive = c.list("rx_history", Double.self) ?? []; send = c.list("tx_history", Double.self) ?? []
        }
    }
    struct Proxy: Decodable {
        var enabled: Bool?
        var type, host: String?
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: MoleAnyKey.self)
            enabled = c.soft("enabled"); type = c.soft("type"); host = c.soft("host")
        }
    }
    struct Battery: Decodable {
        var percent: Double?
        var status, timeLeft, health: String?
        var cycleCount: Int?
        /// Kalan kapasite yüzdesi
        var capacity: Double?
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: MoleAnyKey.self)
            percent = c.num("percent"); status = c.soft("status"); timeLeft = c.soft("time_left")
            health = c.soft("health"); cycleCount = c.int("cycle_count"); capacity = c.num("capacity")
        }
    }
    struct Thermal: Decodable {
        var cpuTemperature, gpuTemperature, batteryTemperature: Double?
        var fanSpeed: Double?
        var fanCount: Int?
        var systemPower, adapterPower, batteryPower: Double?
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: MoleAnyKey.self)
            cpuTemperature = c.num("cpu_temp"); gpuTemperature = c.num("gpu_temp")
            batteryTemperature = c.num("battery_temp"); fanSpeed = c.num("fan_speed"); fanCount = c.int("fan_count")
            systemPower = c.num("system_power"); adapterPower = c.num("adapter_power"); batteryPower = c.num("battery_power")
        }
    }
    struct BluetoothDevice: Decodable {
        var name, battery: String?
        var connected: Bool?
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: MoleAnyKey.self)
            name = c.soft("name"); battery = c.soft("battery"); connected = c.soft("connected")
        }
    }
    struct Process: Decodable {
        var pid, parentPid: Int?
        var name, command: String?
        var cpu, memoryPercent: Double?
        var memoryBytes: Int64?
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: MoleAnyKey.self)
            pid = c.int("pid"); parentPid = c.int("ppid"); name = c.soft("name"); command = c.soft("command")
            cpu = c.num("cpu"); memoryPercent = c.num("memory"); memoryBytes = c.i64("memory_bytes")
        }
    }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: MoleAnyKey.self)
        collectedAt = c.soft("collected_at"); host = c.soft("host"); platform = c.soft("platform")
        uptime = c.soft("uptime"); uptimeSeconds = c.num("uptime_seconds"); processCount = c.int("procs")
        hardware = c.soft("hardware"); healthScore = c.num("health_score"); healthMessage = c.soft("health_score_msg")
        cpu = c.soft("cpu"); gpus = c.list("gpu", GPU.self) ?? []; memory = c.soft("memory")
        disks = c.list("disks", Disk.self) ?? []; trashBytes = c.i64("trash_size")
        trashSizeIsApproximate = c.soft("trash_approx"); diskIO = c.soft("disk_io")
        network = c.list("network", NetworkInterface.self) ?? []; networkHistory = c.soft("network_history")
        proxy = c.soft("proxy"); batteries = c.list("batteries", Battery.self) ?? []
        thermal = c.soft("thermal"); bluetooth = c.list("bluetooth", BluetoothDevice.self) ?? []
        topProcesses = c.list("top_processes", Process.self) ?? []
        zombieCount = c.int("zombie_count")
        processAlertCount = c.list("process_alerts", MoleSkip.self)?.count
    }
}

// MARK: Disk analizi (analyze --json)

struct MoleAnalyzeResult: Decodable {
    /// complete | partial | unavailable
    var scanStatus: String?
    var path: String
    var isOverview: Bool
    var entries: [Entry]
    var largeFiles: [LargeFile]
    var totalBytes: Int64?
    var totalFiles: Int64?

    struct Entry: Decodable {
        var name: String
        var path: String
        var bytes: Int64
        var isDirectory: Bool
        var scanStatus: String?
        /// Mole bu öğe için bir öneri / bilgi gösteriyor
        var hasInsight: Bool
        /// Mole bu öğeyi temizlenebilir sayıyor (yalnız ipucu; silmeyi Missing yapar)
        var isCleanable: Bool
        var lastAccess: String?
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: MoleAnyKey.self)
            guard let p: String = c.soft("path") else { throw MoleError.invalidOutput("analyze entry without path") }
            path = p; name = c.soft("name") ?? (p as NSString).lastPathComponent
            bytes = c.i64("size") ?? 0; isDirectory = c.soft("is_dir") ?? false; scanStatus = c.soft("scan_status")
            hasInsight = c.soft("insight") ?? false; isCleanable = c.soft("cleanable") ?? false; lastAccess = c.soft("last_access")
        }
    }
    struct LargeFile: Decodable {
        var name: String
        var path: String
        var bytes: Int64
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: MoleAnyKey.self)
            guard let p: String = c.soft("path") else { throw MoleError.invalidOutput("large file without path") }
            path = p; name = c.soft("name") ?? (p as NSString).lastPathComponent; bytes = c.i64("size") ?? 0
        }
    }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: MoleAnyKey.self)
        guard let p: String = c.soft("path") else { throw MoleError.invalidOutput("analyze without path") }
        path = p; scanStatus = c.soft("scan_status"); isOverview = c.soft("overview") ?? false
        entries = c.list("entries", Entry.self) ?? []; largeFiles = c.list("large_files", LargeFile.self) ?? []
        totalBytes = c.i64("total_size"); totalFiles = c.i64("total_files")
    }
}

// MARK: Çöp Sepeti'ne taşıma sonucu (Temizle, Proje artıkları, Disk analizi)

/// Bir öğenin neden taşınmadığı. Arayüz kendi metniyle söyler.
enum MoleSkipReason: String, Equatable {
    // Missing'in kendi korumaları
    case notInLastScan          // son taramada yoktu
    case outsideAllowedRoots    // ev klasörü / kullanıcı geçici klasörü dışında
    case protectedLocation      // ev, ~/Library, ~/Documents, ~/Desktop, ~/Downloads ya da bunların üst düzey öğesi
    case symlinkEscapes         // sembolik bağ izin verilen kökün dışına çıkıyor
    case insideTrash            // Çöp Sepeti'nin kendisi / içindeki bir öğe
    case notBrowsed             // Disk analizinde gezilen bir klasörün altında değil
    case dangerousTarget        // kök, sistem klasörü, birim kökü
    case notActionable          // satırın yolu kesin bilinmiyor
    case missing                // artık yok
    case changedSinceScan       // tarama sonrası türü / kimliği değişti
    // Mole'un kontrolleri (check-paths.sh)
    case moleProtected = "protected"
    case moleWhitelisted = "whitelisted"
    case moleCompiledModelCache = "compiled-model-cache"
    case moleInvalid = "invalid"
    case moleInUse = "in-use"
    case moleNotOwned = "not-owned"
    case moleOutsidePurgeRoots = "outside-purge-roots"
    case moleRecentlyModified = "recently-modified"
    case molePurgeProtected = "purge-protected"
    case moleUnverified = "unverified"
    case moleNoVerdict          // Mole bu yol için karar yazmadı
    case cancelled              // kullanıcı taşımayı yarıda kesti (bu öğeye sıra gelmedi)
    case unknown
}

struct MoleTrashItemResult: Equatable {
    enum Outcome: Equatable {
        /// Çöp Sepeti'ne taşındı; trashURL Çöp Sepeti'ndeki yeni konum
        case moved(trashURL: URL?, bytes: Int64)
        case skipped(MoleSkipReason)
        /// Taşıma denendi, olmadı (NSError kodu tanı içindir)
        case failed(code: Int)
    }
    var path: String
    var outcome: Outcome

    var isMoved: Bool { if case .moved = outcome { return true } else { return false } }
}

struct MoleTrashReport {
    var results: [MoleTrashItemResult]
    /// Taşınan öğelerin diskte kapladığı toplam (taşımadan hemen önce ölçülür)
    var movedBytes: Int64
    var movedCount: Int { results.filter(\.isMoved).count }
}

// MARK: Temizle (clean --dry-run)

struct MoleCleanItem: Identifiable, Hashable {
    var id: String { path }
    /// Mole'un clean-list.txt'ye yazdığı tam yol
    var path: String
    /// Bölüm başlığı (ör. "User essentials")
    var section: String
    /// Mole'un yazdığı boyut metni ("1.2MB"); bilinmiyorsa nil
    var sizeText: String?
    /// sizeText'ten çevrilmiş yaklaşık bayt (Mole ondalık birim kullanır: 1 MB = 1 000 000 B)
    var approximateBytes: Int64?
    var itemCount: Int
    /// Bu satır başka bir satırın içinde; boyutu o satırda sayılmış
    var coveredBy: String?
    /// Seçilebilir mi (Çöp Sepeti satırları ve izin verilmeyen konumlar seçilemez)
    var isSelectable: Bool
    var notSelectableReason: MoleSkipReason?
}

/// Ekranda görünen ama listede yolu olmayan satırlar (yalnız bilgi)
struct MoleCleanScreenRow: Hashable {
    enum Kind: Hashable {
        /// "○ Etiket · 1.2MB dry": yolları listede (MoleCleanItem) var
        case sizedPreview
        /// "○ pip cache · would clean": bir araç komutu; yalnız Mole'un tam çalıştırmasında olur
        case toolCommand
        /// "○ Trash · would empty": Missing Çöp Sepeti'ni hiçbir zaman boşaltmaz
        case emptiesTrash
        /// "⊙ ..." büyük dosyalar / proje artıkları: yalnız inceleme
        case reviewOnly
        /// "◎ ..." uyarı
        case warning
        /// "• ..." bilgi
        case info
    }
    var section: String
    var kind: Kind
    var label: String
    var detail: String
    /// toolCommand ve emptiesTrash satırları Missing'den yapılamaz: yalnız Mole'un tam çalıştırmasında
    var onlyInMolesFullRun: Bool { kind == .toolCommand || kind == .emptiesTrash }
}

struct MoleCleanScan {
    var sections: [String]
    var items: [MoleCleanItem]
    var screenRows: [MoleCleanScreenRow]
    /// Yönetici gerektirdiği için atlanan kısımlar (ör. "System caches"); satır bazında yol bilinmez
    var needsAdmin: [String]
    /// "Skipped in this preview · Chrome": çalıştığı için atlanan uygulamalar
    var skippedRunningApps: [String]
    var potentialSpaceText: String?
    var listFileFound: Bool
    var unparsed: [String]
    var selectableItems: [MoleCleanItem] { items.filter(\.isSelectable) }
}

enum MoleCleanProgress {
    case section(String)
    case row(MoleCleanScreenRow)
}

// MARK: Uygulama kaldırma (uninstall)

struct MoleInstalledApp: Identifiable, Hashable {
    var id: String { path }
    var name: String
    var bundleID: String
    /// "App" | "Homebrew"
    var source: String
    /// Mole'a argüman olarak verilecek ad
    var uninstallName: String
    var path: String
    /// "59.9MB"; soğuk önbellekte "--" gelir, o zaman nil
    var sizeText: String?
    var approximateBytes: Int64?
    var isHomebrew: Bool { source.lowercased() == "homebrew" }
}

struct MoleUninstallPlan {
    struct Row: Hashable {
        enum Kind: Hashable {
            case app            // uygulama paketi
            case leftover       // kullanıcı tarafındaki artık (Çöp Sepeti'ne gider)
            case system         // "System:" yönetici gerektirir; Mole bu sürümde silmez, yalnız gösterir
            case reviewOnly     // "Review only:" silinmez
            case personalDataRemoved
            case personalDataKept
        }
        var kind: Kind
        /// Ekrandaki yol (~ kısaltmalı olabilir)
        var displayPath: String
        /// ~ açılmış tam yol; ekrandaki metinden kesin çıkarılamıyorsa nil
        var path: String?
        var sizeText: String?
    }
    var app: MoleInstalledApp
    var matchedAppCount: Int?
    var rows: [Row]
    var warnings: [String]
    var isBrewCask: Bool
    /// Paketin bulunduğu klasöre yazılamıyor (Mole bu durumda sudo ister)
    var needsAdmin: Bool
    var isRunning: Bool
    var hasPersonalData: Bool
    /// "requires the official X uninstaller" / "cannot be removed safely" gibi engeller
    var blockedByMole: Bool
    var unparsed: [String]
    var leftoverPaths: [String] { rows.filter { $0.kind == .leftover || $0.kind == .app }.compactMap(\.path) }
}

enum MoleUninstallRefusal: Equatable {
    case needsAdmin
    case homebrewCask
    case outsideApplications
    case missingItself
    case appleSystemApp
    case appRunning
    case blockedByMole
    case notMatched           // Mole uygulamayı bulmadı ya da birden çok eşleşme var
    case planChanged          // onay ekranındaki sayı/plan beklenenden farklı
}

struct MoleUninstallFileResult: Hashable {
    /// Mole'un deletions.log durumu: ok, dry-run, rejected, trash-failed, privacy-denied, ...
    var status: String
    var mode: String
    var sizeKB: Int64?
    var path: String
    var succeeded: Bool { status == "ok" || status == "dry-run" }
}

struct MoleUninstallReport {
    var files: [MoleUninstallFileResult]
    var exitCode: Int32
    var transcript: [String]
}

enum MoleUninstallOutcome {
    case done(MoleUninstallReport)
    case needsAdmin
    case cancelled
    case refused(MoleUninstallRefusal)
    case failed(MoleError, MoleUninstallReport?)
}

// MARK: Proje artıkları (purge)

struct MolePurgeArtifact: Identifiable, Hashable {
    var id: String { displayPath }
    /// Ekrandaki yol (~ kısaltmalı)
    var displayPath: String
    /// Tam yol; ~ açılıp diskte doğrulanamadıysa nil (o zaman seçilemez)
    var path: String?
    /// Artık klasörünün adı (node_modules, target, ...)
    var name: String
    /// Projenin klasörü (artığın bir üstü)
    var projectPath: String?
    var sizeText: String?
    var approximateBytes: Int64?
    /// Bulut eşitlemeli bir klasörde; Mole terminalsiz gerçek çalıştırmada bunları atlar
    var isCloudSynced: Bool
    /// Artık klasörünün kendi değişiklik tarihi (Mole'un "yaş" ölçüsü içindeki dosyaların en yenisidir; bu yaklaşık)
    var modified: Date?
    var isSelectable: Bool
}

struct MolePurgeProject: Hashable {
    var path: String
    var artifacts: [MolePurgeArtifact]
}

struct MolePurgeScan {
    var artifacts: [MolePurgeArtifact]
    var projects: [MolePurgeProject]
    var totalText: String?
    var itemCountText: Int?
    /// Terminalsiz kipte Mole son 7 günde değişen projeleri hiç listelemez; bu yüzden burada yoklar.
    var recentProjectsAreHidden: Bool { true }
    var notes: [String]
    var unparsed: [String]
}

// MARK: İyileştir (optimize)

struct MoleOptimizeCatalogTask: Hashable {
    var id: String
    var title: String
    var whitelistName: String
    var description: String
}

struct MoleOptimizeTask: Hashable {
    enum State: Hashable {
        case wouldApply
        case applied
        case unchanged
        case skipped
        case whitelisted
        case needsAdmin
        case unavailable
        case attention
        case failed
        case unknown
    }
    struct Message: Hashable {
        /// ✓ ○ ◎ - •
        var symbol: String
        var text: String
    }
    var id: String?
    var title: String
    var description: String?
    var state: State
    var messages: [Message]
}

struct MoleOptimizePlan {
    var tasks: [MoleOptimizeTask]
    var wouldApplyCount: Int?
    /// "12 unchanged | 2 skipped | ..." satırının sayıları
    var outcomeCounts: [String: Int]
    var exitCode: Int32
    var unparsed: [String]
}

struct MoleOptimizeResult {
    var tasks: [MoleOptimizeTask]
    var appliedCount: Int?
    var outcomeCounts: [String: Int]
    /// operations.log'daki TASK_FAILED satırlarından (bu çalıştırmaya ait)
    var failedTaskIDs: [String]
    var adminSkipped: Bool
    var exitCode: Int32
    var unparsed: [String]
    var succeeded: Bool { exitCode == 0 }
}

enum MoleOptimizeProgress {
    case taskStarted(title: String, id: String?)
    case message(taskTitle: String, MoleOptimizeTask.Message)
}

// MARK: Ayar dosyaları (beyaz listeler, purge_paths)

/// Satır satır okunan bir Mole ayar dosyası. Yorumlar, boş satırlar ve tanınmayan
/// satırlar yerinde korunur; yalnız girdiler değiştirilir.
struct MoleConfigFile: Equatable {
    enum Line: Equatable {
        case comment(String)
        case blank(String)
        case entry(String)
        /// Mole'un kabul ettiği ama Missing'in düzenlemediği satır (ör. FINDER_METADATA)
        case preserved(String)
    }
    var lines: [Line]
    var exists: Bool
    var entries: [String] { lines.compactMap { if case .entry(let e) = $0 { return e } else { return nil } } }
    var preservedLines: [String] { lines.compactMap { if case .preserved(let e) = $0 { return e } else { return nil } } }
}

/// Temizle beyaz listesinin durumu
struct MoleCleanWhitelist {
    /// Dosya var mı. Yoksa Mole kendi 16 isteğe bağlı varsayılanını kullanır.
    var fileExists: Bool
    /// Düzenlenebilir girdiler (dosya yoksa Mole'un varsayılanları, ~ biçiminde)
    var entries: [String]
    /// Missing'in düzenlemediği ama koruduğu satırlar (FINDER_METADATA vb.)
    var preservedLines: [String]
}
