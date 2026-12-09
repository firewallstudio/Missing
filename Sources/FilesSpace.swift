import Cocoa
import Combine

// MARK: - Diskteki boş alan
//
// `volumeAvailableCapacityForImportantUsage` birçok harici, APFS olmayan diskte, ağ paylaşımında ve disk
// görüntüsünde 0 ya da boş döner. Sırayla daha basit kaynaklara düşülür; gerçek olmayan bir sıfır gösterilmez.

enum VolumeSpace {
    struct Reading: Equatable, Sendable {
        var free: Int64?
        var total: Int64?
    }

    /// Okunan değerlerden boş alanı seç. Önce "önemli kullanım için" (APFS'te silinebilir alan dahil),
    /// sonra genel boş alan, en son dosya sisteminin kendi sayısı. Hepsi 0 ise yalnız iki bağımsız kaynak
    /// da 0 diyorsa ve disk yazılabilirse 0 (gerçekten dolu); yoksa bilinmiyor.
    static func pickFree(important: Int64?, available: Int64?, fsFree: Int64?, readOnly: Bool, total: Int64?) -> Int64? {
        func plausible(_ v: Int64?) -> Int64? {
            guard let v, v > 0 else { return nil }
            if let total, total > 0, v > total { return nil }
            return v
        }
        if let v = plausible(important) ?? plausible(available) ?? plausible(fsFree) { return v }
        if !readOnly, let total, total > 0, available == 0, fsFree == 0 { return 0 }
        return nil
    }

    /// Engelleyebilir (ağ paylaşımı): ana iş parçacığında çağırma.
    static func read(_ url: URL) -> Reading {
        let important = (try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage
        let v = try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey, .volumeTotalCapacityKey, .volumeIsReadOnlyKey])
        let available = v?.volumeAvailableCapacity.map(Int64.init)
        var total = v?.volumeTotalCapacity.map(Int64.init)
        if total == 0 { total = nil }
        var fsFree: Int64?
        if (important ?? 0) <= 0 && (available ?? 0) <= 0 || total == nil,
           let a = try? FileManager.default.attributesOfFileSystem(forPath: url.path) {
            fsFree = (a[.systemFreeSize] as? NSNumber)?.int64Value
            if total == nil, let t = (a[.systemSize] as? NSNumber)?.int64Value, t > 0 { total = t }
        }
        let free = pickFree(important: important, available: available, fsFree: fsFree,
                            readOnly: v?.volumeIsReadOnly ?? false, total: total)
        return Reading(free: free, total: total)
    }

    /// Kenar çubuğu için kısa biçim: "121 GB", "8,4 GB" (ince boşlukla, uzun disk adlarına yer kalsın)
    static func short(_ b: Int64) -> String {
        let units = ["KB", "MB", "GB", "TB", "PB"]
        var v = Double(max(b, 0)) / 1000
        var i = 0
        while v >= 999.5 && i < units.count - 1 { v /= 1000; i += 1 }
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = v < 9.95 ? 1 : 0
        f.minimumFractionDigits = 0
        return (f.string(from: NSNumber(value: v)) ?? String(Int(v))) + "\u{2009}" + units[i]
    }

    /// İpucu: "120 GB boş / 500 GB toplam"
    static func tooltip(_ r: Reading) -> String? {
        switch (r.free, r.total) {
        case let (f?, t?): return L("%@ boş / %@ toplam", FilesFormat.size(f), FilesFormat.size(t))
        case let (f?, nil): return L("%@ boş", FilesFormat.size(f))
        default: return nil
        }
    }
}

/// Kenar çubuğundaki disklerin boş alanı. Takılınca / çıkarılınca, pencere öne gelince ve dosya işlerinden sonra yenilenir.
@MainActor final class VolumeSpaceStore: ObservableObject {
    static let shared = VolumeSpaceStore()
    @Published private(set) var readings: [String: VolumeSpace.Reading] = [:]
    private var inFlight = Set<String>()
    private var soon: DispatchWorkItem?
    private var bag = Set<AnyCancellable>()
    private let queue = DispatchQueue(label: "missing.files.volumespace", qos: .utility, attributes: .concurrent)

    private init() {
        let nc = NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            nc.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in
                // FilesPlaces listeyi aynı bildirimde yeniliyor: sırası belli olmasın diye bir tur sonra
                MainActor.assumeIsolated { self?.refreshSoon(after: 0.3) }
            }
        }
        // Kopyalama / taşıma bitince
        FilesActivity.shared.$jobs.map(\.count).removeDuplicates().dropFirst()
            .sink { [weak self] _ in self?.refreshSoon() }
            .store(in: &bag)
    }

    func reading(_ url: URL) -> VolumeSpace.Reading? { readings[url.path] }

    /// Testler ve ekran görüntüleri için de kullanılır
    func store(_ r: VolumeSpace.Reading, for path: String) {
        if readings[path] != r { readings[path] = r }
    }

    func refresh() {
        let vols = FilesPlaces.shared.volumes.map(\.url)
        let live = Set(vols.map(\.path))
        if readings.keys.contains(where: { !live.contains($0) }) { readings = readings.filter { live.contains($0.key) } }
        for u in vols where !inFlight.contains(u.path) {
            let path = u.path
            inFlight.insert(path)
            queue.async { [weak self] in
                let r = VolumeSpace.read(u)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.inFlight.remove(path)
                        guard FilesPlaces.shared.volumes.contains(where: { $0.url.path == path }) else { return }
                        self.store(r, for: path)
                    }
                }
            }
        }
    }

    /// Art arda gelen değişiklikleri tek okumada topla
    func refreshSoon(after delay: TimeInterval = 1.0) {
        soon?.cancel()
        let w = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.refresh() } }
        soon = w
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: w)
    }
}

// MARK: - Klasör boyutu
//
// Bilgi al'daki gibi mantıksal boyut (dosyaların bayt toplamı). Arka planda, düşük öncelikle sayılır;
// sembolik bağlar izlenmez, başka disklere inilmez, sert bağlar bir kez sayılır, her an bırakılabilir.

final class MeasureFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    func cancel() { lock.lock(); value = true; lock.unlock() }
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return value }
}

/// macOS'un gizlilik izniyle (TCC) koruduğu yerler. Otomatik klasör sayımı bunlara ilk dokunan olmamalı:
/// Tam Disk Erişimi yoksa, sayılan klasör zaten içlerinde değilse bunlara inilmez ve sonuç "en az" olur.
enum ProtectedPlaces {
    /// Ev klasörüne göre korunan yerler
    static let homeRelative = [
        // Dosyalar ve Klasörler izni: ilk erişimde macOS sorar
        "Desktop", "Documents", "Downloads",
        // iCloud Drive ve Dosya Sağlayıcıları (Google Drive, OneDrive…)
        "Library/Mobile Documents", "Library/CloudStorage",
        // Başka uygulamaların verisi (macOS 14+: "diğer uygulamaların verilerine erişmek istiyor")
        "Library/Containers", "Library/Group Containers",
        // Fotoğraflar / Müzik / TV arşivleri (Medya ve Apple Music, Fotoğraflar izinleri)
        "Music/Music", "Movies/TV",
        // Tam Disk Erişimi isteyen kişisel veriler (izin yoksa okunamaz, sayı eksik kalırdı)
        "Library/Mail", "Library/Messages", "Library/Safari", "Library/Calendars", "Library/Cookies",
        "Library/HomeKit", "Library/Suggestions", "Library/IdentityServices",
        "Library/Application Support/AddressBook", "Library/Application Support/CallHistoryDB",
        "Library/Application Support/com.apple.TCC",
        ".Trash",
    ]
    /// Bu uzantılı paketler de korunur (Fotoğraflar arşivi nerede olursa olsun)
    static let protectedExtension = "photoslibrary"

    /// Sayıma `start`'tan başlanınca inilmeyecek yerler: korunan yerlerden ve başka kullanıcıların ev
    /// klasörlerinden `start`'ın ALTINDA kalanlar. `start` zaten birinin içindeyse o yer listede olmaz.
    static func blocked(start: String, home: String, otherHomes: [String]) -> Set<String> {
        var all = homeRelative.map { home + "/" + $0 } + otherHomes
        // Aynı yerler veri diskinin yolundan da görülebilir
        all += all.map { "/System/Volumes/Data" + $0 }
        return Set(all.filter { FolderSizeStore.isAncestor(start, of: $0) })
    }

    /// Bu bilgisayardaki diğer kullanıcıların ev klasörleri (/Users'ı listelemek izin istemez)
    static func otherHomes(home: String, usersDir: String = "/Users") -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: usersDir)) ?? []
        return names.filter { !$0.hasPrefix(".") && $0 != "Shared" }
            .map { usersDir + "/" + $0 }
            .filter { $0 != home }
    }

    /// `path` korunan bir Fotoğraflar arşivinin içinde mi (ya da kendisi mi)
    static func insidePhotosLibrary(_ path: String) -> Bool {
        path.split(separator: "/").contains { $0.hasSuffix("." + protectedExtension) }
    }
}

enum FolderMeasure {
    struct Total: Equatable, Sendable {
        var bytes: Int64 = 0
        var files = 0
        /// Korunan bir yer atlandı: gerçek boyut bundan büyük olabilir
        var partial = false
    }

    /// Sayımın atlayacakları. Tam Disk Erişimi varsa boş.
    struct Skips: Sendable {
        var paths: Set<String> = []
        var photosLibraries = false
        static let none = Skips()

        static func forStart(_ start: String, fullDiskAccess: Bool, home: String = NSHomeDirectory(),
                             otherHomes: [String]? = nil) -> Skips {
            guard !fullDiskAccess else { return .none }
            let others = otherHomes ?? ProtectedPlaces.otherHomes(home: home)
            return Skips(paths: ProtectedPlaces.blocked(start: start, home: home, otherHomes: others),
                         photosLibraries: !ProtectedPlaces.insidePhotosLibrary(start))
        }
    }

    /// Klasörün altını dolaşır. İptal edilirse nil. `progress` arka planda, `every` saniyede bir çağrılır.
    static func walk(_ path: String, flag: MeasureFlag, skips: Skips = .none, every: TimeInterval = 0.25,
                     progress: (Total) -> Void = { _ in }) -> Total? {
        guard let cpath = strdup(path) else { return nil }
        defer { free(cpath) }
        var argv: [UnsafeMutablePointer<CChar>?] = [cpath, nil]
        // FTS_PHYSICAL: bağlar izlenmez (döngü olmaz); FTS_XDEV: başka bir diske inilmez
        guard let fts = fts_open(&argv, FTS_PHYSICAL | FTS_XDEV | FTS_NOCHDIR, nil) else { return nil }
        defer { fts_close(fts) }
        var total = Total()
        var seenLinks = Set<UInt64>()
        var n = 0
        var last = Date()
        let checkDirs = !skips.paths.isEmpty || skips.photosLibraries
        let suffix = "." + ProtectedPlaces.protectedExtension
        while let ent = fts_read(fts) {
            n += 1
            if n & 255 == 0 {
                if flag.isCancelled { return nil }
                if Date().timeIntervalSince(last) >= every {
                    last = Date()
                    progress(total)
                }
            }
            let info = Int32(ent.pointee.fts_info)
            if info == FTS_D {
                guard checkDirs, ent.pointee.fts_level > 0 else { continue }
                // Yalnız klasörlerde (dosyalardan çok daha az) yol karşılaştırılır
                guard let cp = ent.pointee.fts_path else { continue }
                let dir = String(cString: cp)
                let skip = skips.paths.contains(dir) || (skips.photosLibraries && dir.hasSuffix(suffix))
                if skip {
                    fts_set(fts, ent, FTS_SKIP)
                    total.partial = true
                }
                continue
            }
            guard info == FTS_F, let st = ent.pointee.fts_statp?.pointee else { continue }
            if st.st_nlink > 1 {
                // Aynı dosyaya giden sert bağlar bir kez
                let key = (UInt64(UInt32(bitPattern: st.st_dev)) << 40) ^ UInt64(st.st_ino)
                guard seenLinks.insert(key).inserted else { continue }
            }
            total.bytes += Int64(st.st_size)
            total.files += 1
        }
        return flag.isCancelled ? nil : total
    }
}

/// Klasör boyutları: bir süre önbellekte durur, klasör değişince yeniden sayılır.
/// Aynı klasörü gösteren sekmeler tek sayımı paylaşır; izleyen kalmayınca sayım bırakılır.
@MainActor final class FolderSizeStore {
    static let shared = FolderSizeStore()

    struct Value: Equatable {
        /// Henüz bir şey sayılmadıysa nil
        var bytes: Int64?
        var done: Bool
        /// Tam Disk Erişimi olmadığından korunan yerler atlandı: gerçek boyut en az bu kadar
        var partial = false
    }

    final class Token {
        fileprivate let id = UUID()
        fileprivate let path: String
        fileprivate weak var store: FolderSizeStore?
        fileprivate init(path: String, store: FolderSizeStore) { self.path = path; self.store = store }
        @MainActor func cancel() { store?.unsubscribe(self) }
        deinit {
            let id = id, path = path, store = store
            DispatchQueue.main.async { MainActor.assumeIsolated { store?.unsubscribe(id: id, path: path) } }
        }
    }

    private struct Entry { var total: FolderMeasure.Total; var date: Date }
    private final class Job: @unchecked Sendable { let flag = MeasureFlag(); var latest: Int64?; var partial = false }

    /// Tam Disk Erişimi denetimi (Kurulum'daki ile aynı); testler değiştirebilir
    nonisolated(unsafe) static var fullDiskAccess: @Sendable () -> Bool = { OnboardingModel.hasFullDiskAccess }

    /// Önbellek ömrü (alt klasörlerdeki değişiklikler izlenmediği için)
    var ttl: TimeInterval = 600
    /// Değişiklikten sonra yeniden saymadan önce bekleme (kopyalama sürerken her olayda baştan başlamasın)
    var restartDelay: TimeInterval = 1.0
    private var cache: [String: Entry] = [:]
    private var jobs: [String: Job] = [:]
    private var subscribers: [String: [UUID: (Value) -> Void]] = [:]
    private var restarts: [String: DispatchWorkItem] = [:]
    private let queue: OperationQueue = {
        let q = OperationQueue()
        q.name = "missing.files.foldersize"
        q.qualityOfService = .utility
        q.maxConcurrentOperationCount = 2
        return q
    }()

    /// Önbellekte taze bir değer varsa
    func cached(_ path: String) -> FolderMeasure.Total? {
        guard let e = cache[path], Date().timeIntervalSince(e.date) < ttl else { return nil }
        return e.total
    }

    /// Klasörün boyutunu izle; değer geldikçe `update` çağrılır (taze önbellekte varsa hemen).
    func observe(_ path: String, update: @escaping (Value) -> Void) -> Token {
        let t = Token(path: path, store: self)
        subscribers[path, default: [:]][t.id] = update
        if let e = cache[path] {
            let fresh = Date().timeIntervalSince(e.date) < ttl
            update(Value(bytes: e.total.bytes, done: fresh, partial: e.total.partial))
            if fresh { return t }
        } else if let j = jobs[path], let b = j.latest {
            update(Value(bytes: b, done: false, partial: j.partial))
        }
        start(path)
        return t
    }

    fileprivate func unsubscribe(_ t: Token) { unsubscribe(id: t.id, path: t.path) }

    fileprivate func unsubscribe(id: UUID, path: String) {
        guard subscribers[path]?.removeValue(forKey: id) != nil else { return }
        if subscribers[path]?.isEmpty == true {
            subscribers[path] = nil
            jobs.removeValue(forKey: path)?.flag.cancel()
            restarts.removeValue(forKey: path)?.cancel()
        }
    }

    /// Klasörün içeriği değişti: kendisinin ve üst klasörlerinin önbelleği silinir, izleyen varsa yeniden sayılır
    func invalidate(_ path: String) {
        let stale = cache[path]?.total.bytes ?? jobs[path]?.latest
        let stalePartial = cache[path]?.total.partial ?? jobs[path]?.partial ?? false
        // Silinmez, eskimiş sayılır: yeniden sayılırken son bilinen değer soluk gösterilebilsin
        for key in cache.keys where key == path || Self.isAncestor(key, of: path) { cache[key]?.date = .distantPast }
        guard subscribers[path] != nil else { return }
        jobs.removeValue(forKey: path)?.flag.cancel()
        deliver(path, Value(bytes: stale, done: false, partial: stalePartial))
        restarts[path]?.cancel()
        let w = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.restarts[path] = nil
                if self.subscribers[path] != nil { self.start(path) }
            }
        }
        restarts[path] = w
        DispatchQueue.main.asyncAfter(deadline: .now() + restartDelay, execute: w)
    }

    nonisolated static func isAncestor(_ a: String, of b: String) -> Bool {
        a == "/" ? b != "/" : b.hasPrefix(a + "/")
    }

    private func start(_ path: String) {
        guard jobs[path] == nil, restarts[path] == nil else { return }
        let job = Job()
        jobs[path] = job
        let flag = job.flag
        queue.addOperation { [weak self] in
            guard !flag.isCancelled else { return }
            // Tam Disk Erişimi yoksa korunan yerlere ilk dokunan otomatik sayım olmasın
            let skips = FolderMeasure.Skips.forStart(path, fullDiskAccess: FolderSizeStore.fullDiskAccess())
            let r = FolderMeasure.walk(path, flag: flag, skips: skips) { t in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self, self.jobs[path] === job else { return }
                        job.latest = t.bytes
                        job.partial = t.partial
                        self.deliver(path, Value(bytes: t.bytes, done: false, partial: t.partial))
                    }
                }
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.jobs[path] === job else { return }
                    self.jobs[path] = nil
                    guard let r else { return }
                    self.cache[path] = Entry(total: r, date: Date())
                    if self.cache.count > 400 {
                        // En eskileri at
                        for (k, _) in self.cache.sorted(by: { $0.value.date < $1.value.date }).prefix(100) { self.cache[k] = nil }
                    }
                    self.deliver(path, Value(bytes: r.bytes, done: true, partial: r.partial))
                }
            }
        }
    }

    private func deliver(_ path: String, _ v: Value) {
        for h in (subscribers[path] ?? [:]).values { h(v) }
    }

    /// Testler için: sayım sürüyor mu
    func isMeasuring(_ path: String) -> Bool { jobs[path] != nil || restarts[path] != nil }
}

/// Durum çubuğunda klasörün yanında gösterilen boyut
struct FolderSizeInfo: Equatable {
    var bytes: Int64?
    var counting: Bool
    /// Korunan yerler atlandı: "≥" ile gösterilir
    var partial = false
    /// Diskin kökü: klasör dolaşılmaz, diskte kullanılan alan gösterilir
    var volumeUsed = false
}
