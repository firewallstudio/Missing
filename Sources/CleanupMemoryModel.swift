import AppKit
import Darwin
import SwiftUI

// MARK: - Temizlik › Bellek · model
//
// En çok bellek kullanan uygulamaları canlı gösterir (yaklaşık 2 sn'de bir). Ölçüm yalnız
// Bellek bölümü, Temizlik sekmesi ve Ayarlar penceresi ekrandayken çalışır (CleanupController
// açıp kapatır). Mole'nin tek işlem kilidinden bağımsızdır: hiçbir işlemi beklemez, durdurmaz.
//
// Uygulama başına bellek: uygulamanın ana süreciyle, yürütülebilir dosyası uygulama paketinin
// içinde olan tüm süreçlerin (yardımcılar, çizim süreçleri) `phys_footprint` toplamı.
// İç içe paketler (paketin içindeki yardımcı .app'ler) en dıştaki çalışan uygulamaya katılır.
// Hiçbir çalışan uygulama paketine ait olmayan süreçler gösterilmez.

/// Çalışan bir uygulama (NSWorkspace'ten, ana iş parçacığında alınır)
struct MemoryApp: Equatable {
    var pid: pid_t
    var bundlePath: String
    var name: String
    var bundleID: String?
    /// Etkinleştirme kuralı .regular mı (Dock'ta görünen uygulama)
    var isRegular: Bool
}

/// Bir sürecin ölçümü
struct MemoryProcess: Equatable {
    var pid: pid_t
    /// Yürütülebilir dosyanın yolu (okunamadıysa nil)
    var path: String?
    /// phys_footprint (bayt)
    var footprint: UInt64
}

/// Sistem belleği
struct MemorySystem: Equatable {
    var used: UInt64
    var total: UInt64
    var fraction: Double { total > 0 ? min(1, Double(used) / Double(total)) : 0 }
}

/// Bir ölçüm turunun ham sonucu
struct MemoryRawSample {
    var system: MemorySystem?
    var processes: [MemoryProcess]
}

/// Bir uygulamanın toplamı
struct MemoryAppUsage: Equatable {
    var app: MemoryApp
    var bytes: UInt64
    var processCount: Int
}

/// Bellek bölümünün dış dünyası (testlerde sahteleri verilir; hiçbir gerçek uygulamaya dokunulmaz)
struct CleanupMemoryEnvironment {
    /// Çalışan uygulamalar (ana iş parçacığında çağrılır)
    var runningApps: () -> [MemoryApp] = CleanupMemoryEnvironment.liveRunningApps
    /// Süreçleri ve sistem belleğini ölçer (ana iş parçacığı dışında çağrılır)
    var sample: @Sendable () -> MemoryRawSample = { CleanupMemorySampler.sample() }
    /// Ölçüm ana iş parçacığı dışında mı yapılsın (testler: false, eşzamanlı)
    var offMain = true
    /// Missing'in kendi süreci
    var selfPID: pid_t = ProcessInfo.processInfo.processIdentifier
    /// Kapat (istek gönderilemezse false)
    var terminate: (pid_t) -> Bool = { NSRunningApplication(processIdentifier: $0)?.terminate() ?? false }
    /// Zorla kapat
    var forceTerminate: (pid_t) -> Bool = { NSRunningApplication(processIdentifier: $0)?.forceTerminate() ?? false }
    /// Uygulama hâlâ çalışıyor mu
    var isRunning: (pid_t) -> Bool = { pid in
        guard let a = NSRunningApplication(processIdentifier: pid) else { return false }
        return !a.isTerminated
    }
    /// Yenileme zamanlayıcısı (aralık, iş); dönen nesne durdurmak için
    var makeTimer: (TimeInterval, @escaping () -> Void) -> CleanupMemoryTimer = { interval, block in
        CleanupMemoryLiveTimer(interval: interval, block: block)
    }

    static func liveRunningApps() -> [MemoryApp] {
        NSWorkspace.shared.runningApplications.compactMap { a in
            guard !a.isTerminated, let url = a.bundleURL else { return nil }
            let name = a.localizedName ?? url.deletingPathExtension().lastPathComponent
            return MemoryApp(pid: a.processIdentifier, bundlePath: url.path, name: name,
                             bundleID: a.bundleIdentifier, isRegular: a.activationPolicy == .regular)
        }
    }
}

protocol CleanupMemoryTimer: AnyObject {
    func invalidate()
}

final class CleanupMemoryLiveTimer: CleanupMemoryTimer {
    private var timer: Timer?

    init(interval: TimeInterval, block: @escaping () -> Void) {
        let t = Timer(timeInterval: interval, repeats: true) { _ in block() }
        t.tolerance = interval * 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func invalidate() {
        timer?.invalidate()
        timer = nil
    }

    deinit { timer?.invalidate() }
}

// MARK: Gerçek ölçüm (salt okuma; özel izin gerekmez)

enum CleanupMemorySampler {
    private static let host = mach_host_self()

    static func sample() -> MemoryRawSample {
        MemoryRawSample(system: system(), processes: processes())
    }

    /// Kullanılan bellek = etkin + kablolu (wired) + sıkıştırılmış sayfalar; toplam = fiziksel bellek
    static func system() -> MemorySystem? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &stats) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(host, HOST_VM_INFO64, $0, &count) }
        }
        guard r == KERN_SUCCESS else { return nil }
        let page = UInt64(vm_kernel_page_size)
        let used = (UInt64(stats.active_count) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
        return MemorySystem(used: used, total: ProcessInfo.processInfo.physicalMemory)
    }

    static func processes() -> [MemoryProcess] {
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(estimate) + 64)
        let n = pids.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
        guard n > 0 else { return [] }
        var out: [MemoryProcess] = []
        out.reserveCapacity(Int(n))
        var buf = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        for pid in pids.prefix(Int(min(n, Int32(pids.count)))) where pid > 0 {
            var info = rusage_info_v4()
            let ok = withUnsafeMutablePointer(to: &info) { p in
                p.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
            }
            guard ok == 0 else { continue }
            let len = proc_pidpath(pid, &buf, UInt32(buf.count))
            let path = len > 0 ? String(cString: buf) : nil
            out.append(MemoryProcess(pid: pid, path: path, footprint: info.ri_phys_footprint))
        }
        return out
    }
}

// MARK: Hesap (saf; her iş parçacığında çağrılabilir)

enum CleanupMemoryMath {
    static let gib: Double = 1_073_741_824
    static let mib: Double = 1_048_576

    /// Süreçleri uygulamalarına toplar. Bir süreç, yolunu içeren en dıştaki çalışan uygulama
    /// paketine ya da pid'i bir uygulamanınkiyse o uygulamaya (onun da en dıştakine) yazılır.
    static func group(apps: [MemoryApp], processes: [MemoryProcess],
                      resolve: (String) -> String = { ($0 as NSString).resolvingSymlinksInPath }) -> [MemoryAppUsage] {
        guard !apps.isEmpty else { return [] }
        let roots = apps.map { (app: $0, path: normalize(resolve($0.bundlePath))) }
        // Her uygulamanın en dıştaki çalışan atası (iç içe yardımcı .app'ler)
        func outermost(_ i: Int) -> Int {
            var best = i
            for (j, r) in roots.enumerated() where j != i && isInside(roots[i].path, r.path) {
                if roots[j].path.count < roots[best].path.count { best = j }
            }
            return best
        }
        let owner = (0..<roots.count).map(outermost)
        // Yalnız kendi en dıştakisi olanlar satır olur; yollar uzunluğa göre (kısa önce)
        let tops = (0..<roots.count).filter { owner[$0] == $0 }.sorted { roots[$0].path.count < roots[$1].path.count }
        let byPID = Dictionary(roots.indices.map { (roots[$0].app.pid, owner[$0]) }, uniquingKeysWith: { a, _ in a })
        var bytes = [UInt64](repeating: 0, count: roots.count)
        var counts = [Int](repeating: 0, count: roots.count)
        for p in processes {
            var idx = byPID[p.pid]
            if idx == nil, let path = p.path {
                let np = normalize(path)
                idx = tops.first { isInside(np, roots[$0].path) }
            }
            guard let i = idx else { continue }
            bytes[i] &+= p.footprint
            counts[i] += 1
        }
        return tops.map { MemoryAppUsage(app: roots[$0].app, bytes: bytes[$0], processCount: counts[$0]) }
    }

    static func normalize(_ path: String) -> String {
        var p = path
        while p.count > 1 && p.hasSuffix("/") { p.removeLast() }
        return p
    }

    /// `path`, `root` klasörünün içinde mi (kendisi değil)
    static func isInside(_ path: String, _ root: String) -> Bool {
        guard !root.isEmpty, root != "/" else { return false }
        return path.hasPrefix(root + "/")
    }

    /// En ağırdan hafife sıralar, ama liste küçük farklarla oynamaz: önceki sıra (yeniler boyutlarına
    /// göre araya girer) hiçbir çiftte belirgin (`margin`) bir ters durum yoksa korunur; varsa
    /// baştan boyuta göre sıralanır.
    static func order(_ usages: [MemoryAppUsage], previous: [pid_t], margin: Double = 0.10) -> [MemoryAppUsage] {
        let strict = usages.sorted(by: heavierFirst)
        let rank = Dictionary(previous.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        var list = usages.filter { rank[$0.app.pid] != nil }.sorted { rank[$0.app.pid]! < rank[$1.app.pid]! }
        guard !list.isEmpty else { return strict }
        for u in strict where rank[u.app.pid] == nil {
            let at = list.firstIndex { u.bytes > $0.bytes } ?? list.count
            list.insert(u, at: at)
        }
        for i in list.indices {
            for j in list.indices where j > i && Double(list[j].bytes) > Double(list[i].bytes) * (1 + margin) {
                return strict
            }
        }
        return list
    }

    static func heavierFirst(_ a: MemoryAppUsage, _ b: MemoryAppUsage) -> Bool {
        a.bytes != b.bytes ? a.bytes > b.bytes : a.app.name.localizedStandardCompare(b.app.name) == .orderedAscending
    }

    /// "2,4 GB", "380 MB" (1024 tabanlı; dilin ondalık ayracıyla)
    static func size(_ bytes: UInt64, language: AppLanguage = .active) -> String {
        let f = NumberFormatter()
        f.locale = locale(language)
        f.numberStyle = .decimal
        let b = Double(bytes)
        if b >= 1000 * mib {
            f.minimumFractionDigits = 0
            f.maximumFractionDigits = 1
            f.roundingMode = .halfUp
            let v = (b / gib * 10).rounded() / 10
            return (f.string(from: NSNumber(value: v)) ?? String(v)) + " GB"
        }
        f.maximumFractionDigits = 0
        let v = bytes == 0 ? 0 : max(1, (b / mib).rounded())
        return (f.string(from: NSNumber(value: v)) ?? String(Int(v))) + " MB"
    }

    static func locale(_ language: AppLanguage) -> Locale {
        if language == .tr { return Locale(identifier: "tr_TR") }
        let cur = Locale.current
        return cur.identifier.hasPrefix("en") ? cur : Locale(identifier: "en_US")
    }
}

// MARK: Görünüm modeli

@MainActor
final class CleanupMemoryModel: CleanupSectionModel {
    /// Yenileme aralığı (sn)
    static let interval: TimeInterval = 2
    /// Kapatma isteğinden sonra Zorla kapat önerilene kadar (sn)
    static let quitGrace: TimeInterval = 5
    static let maxRows = 10

    struct Row: Identifiable, Equatable {
        var id: pid_t
        var name: String
        var bundlePath: String
        var bytes: UInt64
        var processCount: Int
        var canQuit: Bool
    }

    enum QuitState: Equatable {
        /// Kapatma istendi (zaman)
        case quitting(Date)
        /// Hâlâ çalışıyor: Zorla kapat… önerilir
        case stuck
        /// Satırda Zorla kapat onayı bekleniyor
        case confirmForce
        /// Zorla kapatma istendi
        case forcing(Date)
    }

    @Published private(set) var rows: [Row] = []
    @Published private(set) var system: MemorySystem?
    @Published private(set) var quitStates: [pid_t: QuitState] = [:]
    @Published private(set) var isSampling = false
    /// İlk ölçüm geldi mi
    @Published private(set) var loaded = false

    /// Test ve tanı
    private(set) var startCount = 0
    private(set) var stopCount = 0
    private(set) var refreshCount = 0

    private var timer: CleanupMemoryTimer?
    private var generation = 0
    private var inFlight = false
    private var order: [pid_t] = []

    private var menv: CleanupMemoryEnvironment { env.memory }

    // MARK: Akış

    func start() {
        guard timer == nil else { return }
        startCount += 1
        generation += 1
        isSampling = true
        inFlight = false
        timer = menv.makeTimer(Self.interval) { [weak self] in
            MainActor.assumeIsolated { self?.refresh() }
        }
        refresh()
    }

    func stop() {
        guard timer != nil || isSampling else { return }
        stopCount += 1
        generation += 1
        timer?.invalidate()
        timer = nil
        inFlight = false
        isSampling = false
    }

    func refresh() {
        guard isSampling, !inFlight else { return }
        refreshCount += 1
        updateQuitStates()
        let gen = generation
        let apps = menv.runningApps()
        let sample = menv.sample
        let work: @Sendable () -> (MemorySystem?, [MemoryAppUsage]) = {
            let raw = sample()
            return (raw.system, CleanupMemoryMath.group(apps: apps, processes: raw.processes))
        }
        guard menv.offMain else {
            let r = work()
            apply(system: r.0, usages: r.1, generation: gen)
            return
        }
        inFlight = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let r = work()
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.apply(system: r.0, usages: r.1, generation: gen) }
            }
        }
    }

    private func apply(system s: MemorySystem?, usages: [MemoryAppUsage], generation gen: Int) {
        guard gen == generation else { return }
        inFlight = false
        let ordered = CleanupMemoryMath.order(usages, previous: order)
        order = ordered.map(\.app.pid)
        let top = ordered.prefix(Self.maxRows).map { u in
            Row(id: u.app.pid, name: u.app.name, bundlePath: u.app.bundlePath, bytes: u.bytes,
                processCount: u.processCount, canQuit: canQuit(u.app))
        }
        system = s
        if loaded {
            withAnimation(.easeInOut(duration: 0.35)) { rows = Array(top) }
        } else {
            rows = Array(top)
            loaded = true
        }
        updateQuitStates()
    }

    /// Missing'in kendisi, Finder ve Dock'ta görünmeyen uygulamalar kapatılmaz
    func canQuit(_ a: MemoryApp) -> Bool {
        a.isRegular && a.pid != menv.selfPID && a.bundleID != "com.apple.finder"
    }

    // MARK: Kapatma

    func quit(_ id: pid_t) {
        guard quitStates[id] == nil, rows.first(where: { $0.id == id })?.canQuit == true else { return }
        quitStates[id] = menv.terminate(id) ? .quitting(env.now()) : .stuck
    }

    /// Zorla kapat…: satırda onay ister
    func askForce(_ id: pid_t) {
        guard quitStates[id] == .stuck else { return }
        quitStates[id] = .confirmForce
    }

    func cancelForce(_ id: pid_t) {
        guard quitStates[id] == .confirmForce else { return }
        quitStates[id] = .stuck
    }

    func confirmForce(_ id: pid_t) {
        guard quitStates[id] == .confirmForce else { return }
        quitStates[id] = menv.forceTerminate(id) ? .forcing(env.now()) : .stuck
    }

    /// Kapananları siler; süresi dolan istekleri Zorla kapat…'a çevirir
    func updateQuitStates() {
        guard !quitStates.isEmpty else { return }
        let now = env.now()
        var next = quitStates
        for (pid, s) in quitStates {
            if !menv.isRunning(pid) { next[pid] = nil; continue }
            switch s {
            case .quitting(let d), .forcing(let d):
                if now.timeIntervalSince(d) >= Self.quitGrace { next[pid] = .stuck }
            case .stuck, .confirmForce:
                break
            }
        }
        if next != quitStates { quitStates = next }
    }
}
