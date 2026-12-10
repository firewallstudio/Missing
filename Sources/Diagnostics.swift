import AppKit
import Darwin

// Tanılama kayıtları: donma, yüksek işlemci, çökme ve düzgün kapanmayan çalışma. Hepsi yalnız bu Mac'te,
// ~/Library/Logs/Missing içinde durur; hiçbir yere gönderilmez. Dosya ve klasör adları yazılmaz (pencere
// başlıkları dahil), ev klasörü "~" olarak geçer.
//
//   missing.log / video.log   olay günlüğü (512 KB'ı geçince .1.log'a döner)
//   hang-….txt                ana iş parçacığı 2 sn yanıt vermeyince: o anki çağrı yığınları
//   cpu-….txt                 ana iş parçacığı 10 sn boyunca işlemcinin yarısından fazlasını kullanınca
//   crash-….txt               çökme anında yazılan kısa kayıt (macOS'un kendi raporu ayrıca system/ içine kopyalanır)
//
// Yığınlar süreç içinden alınır (başka program çalıştırılmaz, izin istenmez): bekçi iş parçacığı ana iş
// parçacığını çok kısa durdurur, çerçeve zincirini okur, sürdürür. Missing'in kendi fonksiyonları dosyada
// "Missing + 0x…" olarak geçer; adları tools/symbolicate.sh çıkarır.

enum Diag {
    enum Role: String { case missing, video }

    struct Config {
        var directory: URL
        /// Ana iş parçacığı bu kadar yanıt vermezse donma sayılır
        var hangAfter: TimeInterval = 2
        var tick: TimeInterval = 1
        /// Ana iş parçacığının işlemci payı bu oranı `cpuFor` boyunca geçerse kaydedilir
        var cpuShare = 0.5
        var cpuFor: TimeInterval = 10
        /// İki yüksek işlemci kaydı arasında en az
        var cpuEvery: TimeInterval = 600
        /// İki donma yığını arasında en az (satırı her donmada yazılır)
        var hangEvery: TimeInterval = 60
        /// Çalışma başına en çok yığın dosyası
        var maxStacks = 12
        /// Klasörde tutulan en çok rapor dosyası
        var maxReports = 20
        var maxLogBytes = 512 * 1024
        var markerEvery: TimeInterval = 30
        var statusEvery: TimeInterval = 3600
        var crashHandlers = true
        /// macOS'un kendi raporlarının arandığı klasörler
        var systemReports: [URL] = [
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports"),
            URL(fileURLWithPath: "/Library/Logs/DiagnosticReports"),
        ]
    }

    nonisolated(unsafe) private(set) static var engine: DiagEngine?

    static var defaultDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Missing", isDirectory: true)
    }

    static var directory: URL { engine?.cfg.directory ?? defaultDirectory }

    /// Açılışta bir kez, ana iş parçacığından
    @MainActor static func start(role: Role, config: Config? = nil) {
        guard engine == nil else { return }
        let e = DiagEngine(role: role, cfg: config ?? Config(directory: defaultDirectory))
        engine = e
        e.start()
    }

    /// Günlüğe bir satır (her iş parçacığından)
    static func note(_ s: String) { engine?.log("not", s) }

    /// Kayıt klasörünü göster (yoksa oluşturur)
    @MainActor static func reveal() {
        let dir = directory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.activateFileViewerSelecting([dir])
    }
}

// MARK: - Motor

final class DiagEngine: @unchecked Sendable {
    let role: Diag.Role
    let cfg: Diag.Config

    private let io = DispatchQueue(label: "com.firewallstudio.missing.diag")
    private let lock = NSLock()
    private let home = NSHomeDirectory()
    private let mainPort: thread_t
    private let began = Date()
    private let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()
    private let fileStamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f
    }()

    // io kuyruğunda
    private var fd: Int32 = -1
    private var bytes = 0

    // lock altında
    private var recent: [String] = []
    private var windows: [String] = []
    private var seq = 0
    private var pingAt: Double?
    private var hangStart: Double?
    private var hangWall: Date?
    private var lastBeat = Date()
    private var stopped = false

    // yalnız ana iş parçacığında
    private var lastSnapshot = 0.0
    private var lastKey = ""

    init(role: Diag.Role, cfg: Diag.Config) {
        self.role = role
        self.cfg = cfg
        mainPort = pthread_mach_thread_np(pthread_self())
    }

    private var logURL: URL { cfg.directory.appendingPathComponent("\(role.rawValue).log") }
    private var markerURL: URL { cfg.directory.appendingPathComponent("running-\(role.rawValue).json") }
    private var pendingURL: URL { cfg.directory.appendingPathComponent("crash-\(role.rawValue).pending") }

    static func uptime() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }

    var identity: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "?"
        let b = info?["CFBundleVersion"] as? String ?? "?"
        let os = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "x86_64"
        #endif
        return "Missing \(v) (\(b)) · \(role.rawValue) · macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion) · \(arch) · pid \(getpid())"
    }

    // MARK: Başlangıç

    @MainActor func start() {
        try? FileManager.default.createDirectory(at: cfg.directory, withIntermediateDirectories: true)
        let previous = readMarker()
        let crash = takePendingCrash()
        io.sync { openLog() }
        log("başla", identity)
        if let crash { log("ÇÖKME", "önceki çalışma çöktü: \(crash.lastPathComponent)") }
        if let p = previous { reportUnclean(p, crashed: crash != nil) }
        writeMarker()
        if cfg.crashHandlers { installCrashHandlers() }
        observe()
        snapshotWindows(force: true)
        gDiagMarkerPath = strdup(markerURL.path)
        atexit {
            // Düzgün kapanış: işaret ve boş çökme dosyası kalkar (kalırlarsa sonraki açılış "düzgün kapanmadı" yazar)
            Diag.engine?.finish()
            if let p = gDiagMarkerPath { unlink(p) }
            if let p = gDiagPendingPath, gDiagCrashed == 0 { unlink(p) }
        }
        let t = Thread { [self] in watch() }
        t.name = "Missing.diag"
        t.qualityOfService = .utility
        t.start()
        io.asyncAfter(deadline: .now() + 3) { [self] in
            collectSystemReports()
            prune()
        }
    }

    /// Çıkarken son satır (kısa süre beklenir; çıkış bunun yüzünden asılı kalmaz)
    func finish() {
        // Kilit o an tutuluyorsa beklenmez (çıkış bir sinyal işleyicisinden de gelebilir): bekçi süreçle birlikte biter
        if lock.try() { stopped = true; lock.unlock() }
        let done = DispatchSemaphore(value: 0)
        log("bitir", "düzgün kapandı")
        io.async { done.signal() }
        _ = done.wait(timeout: .now() + 0.5)
    }

    // MARK: Günlük

    func scrub(_ s: String) -> String {
        home.count > 1 ? s.replacingOccurrences(of: home, with: "~") : s
    }

    func log(_ tag: String, _ message: String) {
        let now = Date()
        let text = scrub(message)
        io.async { [self] in
            let line = "\(stamp.string(from: now)) [\(tag)] \(text)\n"
            append(line)
            lock.lock()
            recent.append(line)
            if recent.count > 40 { recent.removeFirst(recent.count - 40) }
            lock.unlock()
        }
    }

    /// Kuyrukta bekleyen satırlar diske insin
    func flush() { io.sync {} }

    private func openLog() {
        fd = open(logURL.path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        var st = stat()
        bytes = fd >= 0 && fstat(fd, &st) == 0 ? Int(st.st_size) : 0
    }

    private func append(_ line: String) {
        guard fd >= 0 else { return }
        let data = Array(line.utf8)
        if bytes + data.count > cfg.maxLogBytes {
            close(fd)
            let old = cfg.directory.appendingPathComponent("\(role.rawValue).1.log")
            try? FileManager.default.removeItem(at: old)
            try? FileManager.default.moveItem(at: logURL, to: old)
            openLog()
            guard fd >= 0 else { return }
        }
        bytes += data.withUnsafeBytes { max(0, write(fd, $0.baseAddress, $0.count)) }
    }

    // MARK: Çalışıyor işareti

    private struct Marker: Codable {
        var pid: Int32
        var version: String
        var start: Date
        var beat: Date
        var hungSince: Date?
        /// Bu işaretin yazıldığı an (donma sürerken de yenilenir: donmanın en az ne kadar sürdüğü buradan)
        var written: Date?
    }

    private func writeMarker() {
        lock.lock()
        let m = Marker(pid: getpid(), version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?",
                       start: began, beat: lastBeat, hungSince: hangWall, written: Date())
        lock.unlock()
        let url = markerURL
        io.async {
            let enc = JSONEncoder()
            enc.dateEncodingStrategy = .iso8601
            if let d = try? enc.encode(m) { try? d.write(to: url, options: .atomic) }
        }
    }

    private func readMarker() -> Marker? {
        guard let d = try? Data(contentsOf: markerURL) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        guard let m = try? dec.decode(Marker.self, from: d) else { return nil }
        // Aynı kimlikle hâlâ çalışan bir süreç varsa (ör. kapanmakta olan eski kopya) önceki çalışma bitmemiştir
        if m.pid != getpid(), kill(m.pid, 0) == 0 { return nil }
        return m
    }

    private func reportUnclean(_ m: Marker, crashed: Bool) {
        var s = "önceki çalışma düzgün kapanmadı"
        s += crashed ? " (çökme)" : " (zorla kapatma, çökme ya da kapanan bilgisayar)"
        s += ": sürüm \(m.version), başlangıç \(stamp.string(from: m.start)), son işaret \(stamp.string(from: m.beat))"
        log("UYARI", s)
        if let h = m.hungSince {
            let secs = max(0, (m.written ?? m.beat).timeIntervalSince(h))
            log("DONMA", String(format: "önceki çalışma donmuşken kapandı: ana iş parçacığı %@ anından beri (en az %.0f sn) yanıt vermiyordu",
                                stamp.string(from: h), secs))
        }
    }

    // MARK: Olaylar

    @MainActor private func observe() {
        let nc = NotificationCenter.default
        let ws = NSWorkspace.shared.notificationCenter
        func on(_ c: NotificationCenter, _ n: Notification.Name, _ f: @escaping @MainActor (Notification) -> Void) {
            c.addObserver(forName: n, object: nil, queue: .main) { note in MainActor.assumeIsolated { f(note) } }
        }
        on(nc, NSApplication.didBecomeActiveNotification) { [weak self] _ in self?.log("uygulama", "öne geldi") }
        on(nc, NSApplication.didResignActiveNotification) { [weak self] _ in self?.log("uygulama", "arkaya geçti") }
        on(nc, NSApplication.didChangeScreenParametersNotification) { [weak self] _ in
            let list = NSScreen.screens.map { "\(Int($0.frame.width))x\(Int($0.frame.height))" }.joined(separator: ", ")
            self?.log("ekran", "ekranlar değişti: \(NSScreen.screens.count) (\(list))")
        }
        on(ws, NSWorkspace.willSleepNotification) { [weak self] _ in self?.log("güç", "uykuya geçiyor") }
        on(ws, NSWorkspace.didWakeNotification) { [weak self] _ in self?.log("güç", "uyandı") }
        on(nc, NSWindow.didBecomeKeyNotification) { [weak self] note in
            guard let self, let w = note.object as? NSWindow, let d = Self.describe(w), d != self.lastKey else { return }
            self.lastKey = d
            self.log("pencere", "öne: \(d)")
        }
        on(nc, NSWindow.willCloseNotification) { [weak self] note in
            guard let self, let w = note.object as? NSWindow, w.isVisible, let d = Self.describe(w) else { return }
            if d == self.lastKey { self.lastKey = "" }
            self.log("pencere", "kapandı: \(d)")
        }
    }

    /// Pencerenin türü ve boyu (başlık yazılmaz: klasör adı olabilir). Menü, ipucu gibi sistem pencereleri atlanır.
    @MainActor static func describe(_ w: NSWindow) -> String? {
        let type = String(describing: Swift.type(of: w))
        if type.hasPrefix("_") || type.contains("Menu") || type.contains("ToolTip") || type.contains("StatusBar") { return nil }
        var content = w.contentView.map { String(describing: Swift.type(of: $0)) } ?? "-"
        if content.count > 90 { content = String(content.prefix(90)) + "…" }
        let screen = w.screen.flatMap { NSScreen.screens.firstIndex(of: $0) }.map { " ekran \($0 + 1)" } ?? ""
        return "\(type) [\(content)] \(Int(w.frame.width))x\(Int(w.frame.height))\(screen)"
    }

    /// Görünen pencerelerin listesi: donma anında ana iş parçacığına sorulamaz, o yüzden çalışırken tutulur
    @MainActor private func snapshotWindows(force: Bool = false) {
        let now = Self.uptime()
        guard NSApp != nil, force || now - lastSnapshot >= 1 else { return }
        lastSnapshot = now
        var list: [String] = []
        for w in NSApp.windows where w.isVisible {
            guard let d = Self.describe(w) else { continue }
            list.append(d + (w.isKeyWindow ? " · anahtar" : "") + (w.occlusionState.contains(.visible) ? "" : " · örtülü"))
        }
        list.insert(NSApp.isActive ? "uygulama önde" : "uygulama arkada", at: 0)
        lock.lock(); windows = list; lock.unlock()
    }

    // MARK: Bekçi

    private func pong(_ s: Int) {
        let now = Self.uptime()
        lock.lock()
        guard s == seq else { lock.unlock(); return }
        pingAt = nil
        lastBeat = Date()
        let started = hangStart
        hangStart = nil
        hangWall = nil
        lock.unlock()
        if let started {
            log("DONMA", String(format: "bitti: ana iş parçacığı %.1f sn yanıt vermedi", now - started))
            writeMarker()
        }
        MainActor.assumeIsolated { snapshotWindows() }
    }

    private func watch() {
        var lastLoop = Self.uptime()
        var cpuPrev = mainCPUSeconds(), cpuAt = lastLoop
        var hotSince: Double?, hotReported = false, peak = 0.0
        var lastCPUReport = -Double.infinity, lastHangStack = -Double.infinity
        var lastMarker = lastLoop, lastStatus = lastLoop
        var stacksLeft = cfg.maxStacks

        while true {
            Thread.sleep(forTimeInterval: cfg.tick)
            lock.lock(); let stop = stopped; lock.unlock()
            if stop { return }
            var t = Self.uptime()
            // Biz de geç uyandıysak (süreç durduruldu, bilgisayar çok yüklü) ana iş parçacığını suçlama: bu tur sayılmaz
            let stalled = t - lastLoop > cfg.tick + 1.5
            lastLoop = t

            lock.lock()
            if stalled, hangStart == nil { seq += 1; pingAt = nil }
            var begin = false
            if pingAt == nil {
                seq += 1
                let s = seq
                pingAt = t
                DispatchQueue.main.async { [self] in pong(s) }
            } else if hangStart == nil, let p = pingAt, t - p >= cfg.hangAfter {
                hangStart = p
                hangWall = Date().addingTimeInterval(-(t - p))
                begin = true
            }
            let hung = hangStart != nil
            lock.unlock()

            if begin {
                log("DONMA", String(format: "ana iş parçacığı %.1f sn'dir yanıt vermiyor", cfg.hangAfter))
                writeMarker()
                if stacksLeft > 0, t - lastHangStack >= cfg.hangEvery {
                    stacksLeft -= 1
                    lastHangStack = t
                    let url = report(kind: "hang", title: String(format: "donma: ana iş parçacığı %.1f sn'dir yanıt vermiyor", cfg.hangAfter),
                                     samples: 10, every: 0.1)
                    log("DONMA", "yığın: \(url?.lastPathComponent ?? "yazılamadı")")
                }
                t = Self.uptime(); lastLoop = t
                cpuPrev = mainCPUSeconds(); cpuAt = t; hotSince = nil; hotReported = false
            }

            // Ana iş parçacığının işlemci payı (2 sn'lik dilimler)
            if stalled {
                cpuPrev = mainCPUSeconds(); cpuAt = t; hotSince = nil; hotReported = false
            } else if t - cpuAt >= 2 {
                let c = mainCPUSeconds()
                let share = (c - cpuPrev) / (t - cpuAt)
                if share >= cfg.cpuShare {
                    if hotSince == nil { hotSince = cpuAt; peak = 0 }
                    peak = max(peak, share)
                    if !hotReported, !hung, let h = hotSince, t - h >= cfg.cpuFor, t - lastCPUReport >= cfg.cpuEvery {
                        hotReported = true
                        lastCPUReport = t
                        let title = String(format: "yüksek işlemci: ana iş parçacığı %.0f sn'dir %%%.0f", t - h, share * 100)
                        log("İŞLEMCİ", title)
                        if stacksLeft > 0 {
                            stacksLeft -= 1
                            let url = report(kind: "cpu", title: title, samples: 20, every: 0.1)
                            log("İŞLEMCİ", "yığın: \(url?.lastPathComponent ?? "yazılamadı")")
                        }
                        t = Self.uptime(); lastLoop = t
                    }
                } else {
                    if hotReported, let h = hotSince {
                        log("İŞLEMCİ", String(format: "bitti: %.0f sn sürdü, en yüksek %%%.0f", cpuAt - h, peak * 100))
                    }
                    hotSince = nil; hotReported = false
                }
                cpuPrev = mainCPUSeconds(); cpuAt = t
            }

            if t - lastMarker >= cfg.markerEvery { lastMarker = t; writeMarker() }
            if t - lastStatus >= cfg.statusEvery {
                lastStatus = t
                log("durum", String(format: "bellek %.0f MB, çalışma süresi %.1f sa", memoryMB(), Date().timeIntervalSince(began) / 3600))
            }
        }
    }

    private func mainCPUSeconds() -> Double {
        var info = thread_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<thread_basic_info>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                thread_info(mainPort, thread_flavor_t(THREAD_BASIC_INFO), $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        return Double(info.user_time.seconds) + Double(info.user_time.microseconds) / 1e6
            + Double(info.system_time.seconds) + Double(info.system_time.microseconds) / 1e6
    }

    private func memoryMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }

    // MARK: Yığın raporu

    /// Ana iş parçacığından `samples` örnek, öbür iş parçacıklarından birer örnek; bekçi iş parçacığında çalışır
    @discardableResult
    func report(kind: String, title: String, samples: Int, every: TimeInterval) -> URL? {
        var stacks: [[UInt]] = []
        for i in 0..<max(1, samples) {
            if i > 0 { Thread.sleep(forTimeInterval: every) }
            stacks.append(DiagStack.capture(mainPort))
        }
        let others = DiagStack.otherThreads(excluding: mainPort)
        flush()
        lock.lock(); let wins = windows; let last = recent; lock.unlock()

        let now = Date()
        var out = identity + "\n"
        out += "Olay: \(title)\n"
        out += "Zaman: \(stamp.string(from: now))\n"
        out += "Missing'in kendi fonksiyonları \"Missing + 0x…\" olarak geçer (adları için: tools/symbolicate.sh <bu dosya>)\n"
        out += "\nGörünen pencereler:\n" + wins.map { "  \($0)\n" }.joined()
        out += "\nSon kayıtlar:\n" + last.suffix(25).map { "  \($0)" }.joined()
        out += "\nAna iş parçacığı (\(stacks.count) örnek, \(Int(every * 1000)) ms arayla; soldaki sayı kaç örnekte görüldüğü):\n"
        out += DiagStack.tree(stacks)
        if !others.isEmpty {
            out += "\nÖbür iş parçacıkları (birer örnek):\n"
            for (i, o) in others.enumerated() {
                out += "  İş parçacığı \(i + 1)\(o.name.isEmpty ? "" : " (\(o.name))"):\n"
                out += o.frames.prefix(48).map { "    \(DiagStack.describe($0))\n" }.joined()
            }
        }
        let url = cfg.directory.appendingPathComponent("\(kind)-\(fileStamp.string(from: now)).txt")
        do { try scrub(out).write(to: url, atomically: true, encoding: .utf8) } catch { return nil }
        io.async { [self] in prune() }
        // macOS kendi raporunu biraz sonra yazar (işlemci raporu gibi): onu da klasöre al
        io.asyncAfter(deadline: .now() + 180) { [self] in collectSystemReports() }
        return url
    }

    /// En eski rapor dosyalarını sil (io kuyruğunda)
    private func prune() {
        let fm = FileManager.default
        func trim(_ dir: URL, keep: Int, match: (String) -> Bool) {
            guard let all = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
            let mine = all.filter { match($0.lastPathComponent) }.sorted {
                let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return a > b
            }
            for u in mine.dropFirst(keep) { try? fm.removeItem(at: u) }
        }
        trim(cfg.directory, keep: cfg.maxReports) { n in
            n.hasSuffix(".txt") && (n.hasPrefix("hang-") || n.hasPrefix("cpu-") || n.hasPrefix("crash-"))
        }
        trim(cfg.directory.appendingPathComponent("system"), keep: 12) { _ in true }
    }

    // MARK: macOS'un raporları

    /// macOS'un Missing için yazdığı çökme / donma / işlemci raporlarını system/ içine kopyalar (bir kez; io kuyruğunda)
    private func collectSystemReports() {
        let fm = FileManager.default
        let seenURL = cfg.directory.appendingPathComponent("system-seen.txt")
        var seen = (try? String(contentsOf: seenURL, encoding: .utf8))?.split(separator: "\n").map(String.init) ?? []
        let known = Set(seen)
        let cutoff = Date().addingTimeInterval(-14 * 86400)
        let dest = cfg.directory.appendingPathComponent("system")
        var added = 0
        for dir in cfg.systemReports {
            guard let all = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]) else { continue }
            for u in all {
                let name = u.lastPathComponent
                guard name.hasPrefix("Missing"), !known.contains(name),
                      let d = try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, d > cutoff else { continue }
                seen.append(name)
                added += 1
                try? fm.createDirectory(at: dest, withIntermediateDirectories: true)
                if (try? fm.copyItem(at: u, to: dest.appendingPathComponent(name))) != nil {
                    log("sistem", "macOS raporu kopyalandı: system/\(name)")
                } else {
                    log("sistem", "macOS raporu var (kopyalanamadı): \(name)")
                }
            }
        }
        guard added > 0 else { return }
        try? seen.suffix(300).joined(separator: "\n").write(to: seenURL, atomically: true, encoding: .utf8)
        prune()
    }

    // MARK: Çökme

    /// Önceki çalışmanın çökme anında yazdığı dosya doluysa adını değiştirip döndürür
    private func takePendingCrash() -> URL? {
        let fm = FileManager.default
        guard let text = try? String(contentsOf: pendingURL, encoding: .utf8) else { return nil }
        defer { try? fm.removeItem(at: pendingURL) }
        guard text.contains("\nSIGNAL ") || text.contains("\nEXCEPTION ") else { return nil }
        let when = (try? pendingURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
        let url = cfg.directory.appendingPathComponent("crash-\(fileStamp.string(from: when)).txt")
        try? scrub(text).write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Çökme anında önceden açılmış dosyaya sinyal numarası ve çağrı yığını yazılır; sonra macOS'un olağan
    /// çökme raporu oluşsun diye sinyal kendi varsayılanına bırakılır (SA_RESETHAND)
    private func installCrashHandlers() {
        let path = pendingURL.path
        let f = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        guard f >= 0 else { return }
        let base = UInt(bitPattern: _dyld_get_image_header(0))
        let head = identity + "\nBaşlangıç: \(stamp.string(from: began))\n"
            + String(format: "Missing'in yüklendiği adres: 0x%lx (adres − bu = dosyadaki yer)\n", base)
        _ = head.withCString { write(f, $0, strlen($0)) }
        gDiagCrashFD = f
        gDiagPendingPath = strdup(path)

        var sa = sigaction()
        sa.__sigaction_u.__sa_sigaction = diagSignalHandler
        sa.sa_flags = SA_SIGINFO | SA_RESETHAND
        sigemptyset(&sa.sa_mask)
        for s in [SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGFPE] { sigaction(s, &sa, nil) }

        NSSetUncaughtExceptionHandler { e in
            guard gDiagCrashFD >= 0 else { return }
            gDiagCrashed = 1
            let text = "\nEXCEPTION \(e.name.rawValue): \(e.reason ?? "")\n" + e.callStackSymbols.joined(separator: "\n") + "\n"
            _ = text.withCString { write(gDiagCrashFD, $0, strlen($0)) }
        }
    }
}

// MARK: - Çökme anı (yalnız sinyal güvenli çağrılar)

nonisolated(unsafe) private var gDiagCrashFD: Int32 = -1
nonisolated(unsafe) private var gDiagCrashed: Int32 = 0
nonisolated(unsafe) private var gDiagMarkerPath: UnsafeMutablePointer<CChar>?
nonisolated(unsafe) private var gDiagPendingPath: UnsafeMutablePointer<CChar>?
nonisolated(unsafe) private let gDiagFrames = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(capacity: 128)
nonisolated(unsafe) private let gDiagDigits = UnsafeMutablePointer<UInt8>.allocate(capacity: 24)

private func diagWrite(_ s: StaticString) {
    _ = write(gDiagCrashFD, s.utf8Start, s.utf8CodeUnitCount)
}

private func diagWrite(number: Int) {
    var v = number < 0 ? 0 : number
    var i = 23
    repeat {
        gDiagDigits[i] = UInt8(48 + v % 10)
        v /= 10
        i -= 1
    } while v > 0 && i >= 0
    _ = write(gDiagCrashFD, gDiagDigits + i + 1, 23 - i)
}

private let diagSignalHandler: @convention(c) (Int32, UnsafeMutablePointer<__siginfo>?, UnsafeMutableRawPointer?) -> Void = { sig, _, _ in
    // Önce varsayılana dön: SA_RESETHAND SIGILL ve SIGTRAP'te (Swift'in hata durdurması) işlemez; dönmezsek
    // aynı komut yeniden çalışır, sinyal sonsuza dek buraya gelir ve süreç hiç kapanmaz
    signal(sig, SIG_DFL)
    guard gDiagCrashFD >= 0, gDiagCrashed == 0 else { return }
    gDiagCrashed = 1
    diagWrite("\nSIGNAL ")
    diagWrite(number: Int(sig))
    diagWrite(" unix ")
    diagWrite(number: time(nil))
    diagWrite("\n")
    let n = backtrace(gDiagFrames, 128)
    backtrace_symbols_fd(gDiagFrames, n, gDiagCrashFD)
    fsync(gDiagCrashFD)
}

// MARK: - Çağrı yığını

/// Bu sürecin iş parçacıklarının çağrı yığınını okur. Hedef iş parçacığı durmuşken bellek ayrılmaz, kilit
/// alınmaz (durdurulan iş parçacığı o kilidi tutuyor olabilir): yalnız çekirdek çağrıları ve hazır tampona yazma.
enum DiagStack {
    static let maxFrames = 160
    nonisolated(unsafe) private static let buffer = UnsafeMutablePointer<UInt>.allocate(capacity: maxFrames)
    nonisolated(unsafe) private static let pair = UnsafeMutablePointer<UInt>.allocate(capacity: 2)
    /// İşaretçi imzası bitlerini at (sistem kitaplıklarının dönüş adresleri imzalı olabilir)
    private static let addressMask: UInt = 0x0000_7FFF_FFFF_FFFF

    #if arch(arm64)
    nonisolated(unsafe) private static let state = UnsafeMutablePointer<arm_thread_state64_t>.allocate(capacity: 1)
    private static let stateCount = mach_msg_type_number_t(MemoryLayout<arm_thread_state64_t>.size / MemoryLayout<UInt32>.size)
    private static let flavor = ARM_THREAD_STATE64
    #else
    nonisolated(unsafe) private static let state = UnsafeMutablePointer<x86_thread_state64_t>.allocate(capacity: 1)
    private static let stateCount = mach_msg_type_number_t(MemoryLayout<x86_thread_state64_t>.size / MemoryLayout<UInt32>.size)
    private static let flavor = x86_THREAD_STATE64
    #endif
    nonisolated(unsafe) private static let stateWords = UnsafeMutableRawPointer(state).assumingMemoryBound(to: natural_t.self)

    /// Yalnız bekçi iş parçacığından çağrılır (tamponlar ortak)
    static func capture(_ thread: thread_t) -> [UInt] {
        // Gereken her şey durdurmadan önce alınır: durmuşken ilk kez okunan bir sabit bile kilit isteyebilir
        let buf = buffer, words = stateWords, st = state, pr = pair
        let fl = flavor, limit = maxFrames, mask = addressMask, task = mach_task_self_
        let scratch = vm_address_t(UInt(bitPattern: pr))
        var n = 0
        var count = stateCount
        guard thread_suspend(thread) == KERN_SUCCESS else { return [] }
        if thread_get_state(thread, fl, words, &count) == KERN_SUCCESS {
            #if arch(arm64)
            var pc = UInt(st.pointee.__pc), fp = UInt(st.pointee.__fp)
            #else
            var pc = UInt(st.pointee.__rip), fp = UInt(st.pointee.__rbp)
            #endif
            pc &= mask
            buf[0] = pc
            n = 1
            // Çerçeve zinciri: [fp] önceki çerçeve, [fp + 8] dönüş adresi
            while n < limit, fp != 0, fp & 7 == 0 {
                var got: vm_size_t = 0
                let kr = vm_read_overwrite(task, vm_address_t(fp), 16, scratch, &got)
                if kr != KERN_SUCCESS || got != 16 { break }
                let next = pr[0], ret = pr[1] & mask
                if ret == 0 { break }
                buf[n] = ret
                n += 1
                if next <= fp { break }
                fp = next
            }
        }
        thread_resume(thread)
        return Array(UnsafeBufferPointer(start: buf, count: n))
    }

    /// Ana ve çağıran dışındaki iş parçacıkları (boşta bekleyen işçiler atlanır)
    static func otherThreads(excluding main: thread_t) -> [(name: String, frames: [UInt])] {
        var list: thread_act_array_t?
        var count: mach_msg_type_number_t = 0
        guard task_threads(mach_task_self_, &list, &count) == KERN_SUCCESS, let list else { return [] }
        let me = mach_thread_self()
        var out: [(String, [UInt])] = []
        for i in 0..<Int(count) {
            let t = list[i]
            if t != main, t != me, out.count < 48 {
                let frames = capture(t)
                var name = ""
                if let p = pthread_from_mach_thread_np(t) {
                    var b = [CChar](repeating: 0, count: 64)
                    if pthread_getname_np(p, &b, b.count) == 0 { name = String(cString: b) }
                }
                if frames.count > 1, !isIdle(frames) { out.append((name, frames)) }
            }
            mach_port_deallocate(mach_task_self_, t)
        }
        mach_port_deallocate(mach_task_self_, me)
        vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: list)), vm_size_t(Int(count) * MemoryLayout<thread_t>.size))
        return out
    }

    private static func isIdle(_ frames: [UInt]) -> Bool {
        guard let leaf = frames.first else { return true }
        var info = Dl_info()
        guard dladdr(UnsafeRawPointer(bitPattern: leaf), &info) != 0, let s = info.dli_sname else { return false }
        return String(cString: s) == "__workq_kernreturn"
    }

    /// "Kitaplık + 0x… simge + n". Kendi programımızda yerel simgeler ayıklandığı için ad yaklaşıktır ("~" ile):
    /// doğrusu dosyadaki yerden (0x…) bulunur.
    static func describe(_ addr: UInt) -> String {
        var info = Dl_info()
        guard dladdr(UnsafeRawPointer(bitPattern: addr), &info) != 0, let base = info.dli_fbase else {
            return String(format: "0x%lx", addr)
        }
        let image = info.dli_fname.map { (String(cString: $0) as NSString).lastPathComponent } ?? "?"
        var s = image + String(format: " + 0x%lx", addr - UInt(bitPattern: base))
        if let n = info.dli_sname, let sa = info.dli_saddr {
            let own = base == UnsafeMutableRawPointer(mutating: _dyld_get_image_header(0))
            s += "  " + (own ? "~" : "") + String(cString: n) + " + \(addr - UInt(bitPattern: sa))"
        }
        return s
    }

    private final class Node {
        var count = 0
        var children: [UInt: Node] = [:]
    }

    /// Örnekleri kökten yaprağa birleştirir; girinti yalnız dallanınca artar
    static func tree(_ stacks: [[UInt]], maxLines: Int = 700) -> String {
        let root = Node()
        for s in stacks where !s.isEmpty {
            var node = root
            for a in s.reversed() {
                let next = node.children[a] ?? Node()
                node.children[a] = next
                next.count += 1
                node = next
            }
        }
        var out = ""
        var lines = 0
        // Derin yığınlarda özyineleme yerine açık yığın
        var work: [(Node, UInt, Int)] = root.children.sorted { $0.value.count > $1.value.count }.reversed().map { ($0.value, $0.key, 0) }
        while let (node, addr, depth) = work.popLast() {
            guard lines < maxLines else { out += "  … (kısaltıldı)\n"; break }
            out += "  " + String(repeating: "  ", count: min(depth, 30)) + "\(node.count)  " + describe(addr) + "\n"
            lines += 1
            let kids = node.children.sorted { $0.value.count > $1.value.count }
            let d = kids.count > 1 ? depth + 1 : depth
            for k in kids.reversed() { work.append((k.value, k.key, d)) }
        }
        return out.isEmpty ? "  (yığın okunamadı)\n" : out
    }
}
