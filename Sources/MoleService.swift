import Foundation
import AppKit

// MARK: - Mole köprüsü · üst düzey API
//
// Missing.app/Contents/Resources/mole içindeki değiştirilmemiş Mole'u (tw93/Mole V1.75.0,
// GPL-3.0) ayrı bir süreç olarak sürer. Arayüz yok; Ayarlar'daki Mole sekmesi bunu çağırır.
//
// Genel kurallar
// - Bütün çağrılar async; iş ana iş parçacığı dışında yürür. `progress` geri çağrıları ana
//   iş parçacığında, geliş sırasıyla çağrılır (DispatchQueue.main).
// - Aynı anda tek işlem: tarama, silme, kaldırma, iyileştirme ve ayar yazma birbirini dışlar;
//   ikincisi `MoleError.busy` ile reddedilir. Sistem durumu akışı ve disk analizi ayrıca çalışabilir.
// - Silinen her şey Çöp Sepeti'ne gider; Missing Çöp Sepeti'ni hiçbir zaman boşaltmaz.
// - Yönetici yetkisi hiç kullanılmaz: PATH'in başındaki no-admin/sudo kalkanı Mole'un her sudo
//   çağrısını başarısız yapar; yönetici gerektiren adımlar "needsAdmin" olarak raporlanıp atlanır.
// - Değişiklik yapan işlemler Mole'un sürümü `expectedMoleVersion` değilse reddedilir
//   (`versionMismatch`): Mole güncellenince ayrıştırıcılar gözden geçirilmeli.
// - `avoidAutomationPrompts` (varsayılan açık): durum, taramalar, planlar ve iyileştirme
//   MOLE_TEST_NO_AUTH=1 ile çalışır. Bu Mole'un test anahtarıdır; yalnız AppleScript (System Events,
//   Finder), sudo ve Touch ID yollarını kapatır, böylece "Missing, System Events'i denetlemek
//   istiyor" gibi izin pencereleri açılmaz. Bedeli: status'ta Finder'dan okunan boş alan
//   (purgeable) yok, iyileştirmede Giriş Öğeleri denetimi atlanır, temizlikte AppleScript ile
//   yapılan sahipsiz veri taraması daha temkinli. Gerçek kaldırmada KULLANILMAZ (Mole o kipte
//   Çöp Sepeti'ne taşımayı da kapatır).
//
// Bölümler
// 1. Sistem durumu: `status()` tek seferlik, `statusStream(interval:)` NDJSON akışı, `stopStatusStream()`.
// 2. Disk analizi: `analyze(path:)` (yenisi öncekini iptal eder), `cancelAnalyze()`,
//    `trash(urls:)` Missing'in kendi FileManager.trashItem'ı ile; yalnız analiz edilmiş bir
//    klasörün altındaki öğeler, tehlikeli hedefler reddedilir.
// 3. Temizle: `scanClean(progress:)` = `clean --dry-run`; yollar ~/.config/mole/clean-list.txt'den.
//    `trashCleanItems(_:progress:)` yalnız son taramadaki seçilebilir yolları, her biri o anda
//    yeniden doğrulanarak Çöp Sepeti'ne taşır. `cleanWhitelist()` / `setCleanWhitelist(_:)`.
//    Not: beyaz liste, ayrıca kurulmuş bir Mole varsa onunla ORTAKTIR (~/.config/mole/whitelist).
// 4. Uygulama kaldırma: `installedApps()`, `uninstallPlan(_:)`, `uninstall(_:progress:)`.
//    Gerçek kaldırma Mole'un kendisiyle, sözde terminalde, Mole'un onay tuşuna Enter basılarak
//    yapılır (dosyalar Çöp Sepeti'ne; --permanent hiç kullanılmaz). Mole'un yan etkileri:
//    uygulama çalışıyorsa kapatır (Missing çalışan uygulamayı zaten reddeder), kullanıcının
//    LaunchAgent'larını durdurur, LaunchServices kaydını siler (lsregister -u), Giriş Öğeleri'nden
//    çıkarır (System Events'e AppleScript: ilk seferde Otomasyon izni penceresi), Dock'tan
//    çıkarır ve Dock'u yeniden başlatır (killall Dock), Homebrew cask için `brew uninstall`
//    (Missing cask'ları reddeder). macOS 13/14'te /usr/bin/trash olmadığından Mole her artığı
//    Finder'a AppleScript ile taşır: Finder için Otomasyon izni penceresi açılabilir.
// 5. Proje artıkları: `scanPurge(progress:)` = `purge --dry-run`; `trashPurgeArtifacts(_:progress:)`
//    Temizle ile aynı Çöp Sepeti yolu (izin listesi: son purge taramasının artıkları).
//    `purge --yes` hiç kullanılmaz (kalıcı siler, hepsi-ya-hiç). `purgePaths()` / `setPurgePaths(_:)`.
// 6. İyileştir: `optimizePlan()` = `optimize --dry-run`; `optimize(progress:)` gerçek çalıştırma
//    (onay yok; arayüz kendi onayını sormalı). Sistem durumunu gerçekten değiştirir: DNS / ağ
//    önbellekleri (yetkisiz atlanır), QuickLook / simge önbelleği, bozuk tercih dosyaları,
//    `defaults` yazımı, karantina geçmişi silme, Bildirim Merkezi'ni yeniden başlatma, Spotlight.
//    `optimizeWhitelist()` / `setOptimizeWhitelist(_:)`: korunan görev kimlikleri (ortak dosya).

final class MoleService: @unchecked Sendable {
    /// Ayrıştırıcıların yazıldığı Mole sürümü
    static let expectedMoleVersion = "1.75.0"

    static let shared = MoleService(environment: .live())

    let environment: MoleEnvironment
    let runner: MoleRunner
    /// Yukarıdaki açıklamaya bakın
    var avoidAutomationPrompts = true
    /// Missing'in kendi kimliği (kendini kaldırmayı reddetmek için)
    var ownBundleIdentifier: String? = Bundle.main.bundleIdentifier
    var ownBundlePath: String = MoleService.normalize(Bundle.main.bundlePath)
    /// Uygulama çalışıyor mu (paket kimliğiyle). Testlerde değiştirilebilir.
    var isAppRunning: (String) -> Bool = { bundleID in
        guard !bundleID.isEmpty else { return false }
        return !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }
    /// Çöp Sepeti'ne taşıma (testlerde sarılabilir)
    var trashItem: (URL) throws -> URL? = { url in
        var res: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &res)
        return res as URL?
    }

    private let lock = NSLock()
    private var activeOperation: String?
    private var operationHandle: MoleRunHandle?
    private var cachedVersion: String?
    private var lastCleanPaths: Set<String>?
    private var lastPurgePaths: Set<String>?
    private var analyzedRoots: Set<String> = []
    private var analyzeHandle: MoleRunHandle?
    private var analyzeGeneration = 0
    private var statusHandle: MoleRunHandle?

    init(environment: MoleEnvironment) {
        self.environment = environment
        self.runner = MoleRunner(environment: environment)
    }

    /// Paket içinde Mole var mı (ucuz)
    var isAvailable: Bool { environment.isAvailable }

    private var home: String { environment.home }
    private var configDir: URL { URL(fileURLWithPath: home).appendingPathComponent(".config/mole", isDirectory: true) }
    private var noAuthEnv: [String: String] { avoidAutomationPrompts ? ["MOLE_TEST_NO_AUTH": "1"] : [:] }

    // MARK: Tek işlem kilidi

    private func beginOperation(_ name: String) throws {
        lock.lock(); defer { lock.unlock() }
        if activeOperation != nil { throw MoleError.busy }
        activeOperation = name
    }

    private func endOperation() {
        lock.lock(); activeOperation = nil; operationHandle = nil; lock.unlock()
    }

    private func exclusive<T>(_ name: String, _ body: () async throws -> T) async throws -> T {
        try beginOperation(name)
        defer { endOperation() }
        return try await body()
    }

    /// Süren işlem (varsa) adı
    var currentOperation: String? { lock.lock(); defer { lock.unlock() }; return activeOperation }

    /// Süren taramayı / silmeyi / kaldırmayı / iyileştirmeyi iptal eder (SIGINT → SIGTERM → SIGKILL)
    func cancelCurrentOperation() {
        lock.lock(); let h = operationHandle; lock.unlock()
        h?.cancel()
    }

    private func setOperationHandle(_ h: MoleRunHandle) {
        lock.lock(); operationHandle = h; lock.unlock()
    }

    private func locked<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock(); defer { lock.unlock() }
        return try body()
    }

    private func onMain(_ block: @escaping () -> Void) { DispatchQueue.main.async(execute: block) }

    // MARK: Çalıştırma yardımcıları

    private func runMole(_ args: [String], timeout: TimeInterval, env: [String: String] = [:], pty: Bool = false,
                         trackAsOperation: Bool = true, keepLines: Bool = true,
                         onLine: ((MoleOutputLine) -> Void)? = nil,
                         onPartial: ((String, MoleRunHandle) -> Void)? = nil) async throws -> MoleRunResult {
        guard isAvailable else { throw MoleError.notAvailable }
        var inv = MoleInvocation(executable: environment.moleExecutable.path, arguments: args)
        inv.timeout = timeout
        inv.environmentOverrides = env
        inv.usePTY = pty
        inv.keepLines = keepLines
        let r = try await runner.run(inv, onLine: onLine, onPartial: onPartial,
                                     onHandle: trackAsOperation ? { [weak self] in self?.setOperationHandle($0) } : nil)
        if r.timedOut { throw MoleError.timedOut }
        if r.cancelled { throw MoleError.cancelled }
        return r
    }

    /// `mole --version` (önbellekli)
    func moleVersion() async throws -> String {
        let c = locked { cachedVersion }
        if let c { return c }
        let r = try await runMole(["--version"], timeout: 30, trackAsOperation: false)
        guard let v = MoleParsers.parseVersion(r.stdoutLines.joined(separator: "\n")) else {
            throw MoleError.invalidOutput("version")
        }
        locked { cachedVersion = v }
        return v
    }

    private func requireExpectedVersion() async throws {
        let v: String
        do { v = try await moleVersion() } catch MoleError.invalidOutput { throw MoleError.versionMismatch(found: nil) }
        guard v == MoleService.expectedMoleVersion else { throw MoleError.versionMismatch(found: v) }
    }

    // MARK: 1. Sistem durumu

    /// Tek anlık görüntü (`status --json`, ~0,7 sn)
    func status() async throws -> MoleStatusSnapshot {
        let r = try await runMole(["status", "--json"], timeout: 30, env: noAuthEnv, trackAsOperation: false)
        guard r.exitCode == 0 else { throw MoleError.commandFailed(exitCode: r.exitCode, detail: r.stderrTail) }
        let text = r.stdoutLines.joined(separator: "\n")
        do { return try JSONDecoder().decode(MoleStatusSnapshot.self, from: Data(text.utf8)) }
        catch { throw MoleError.invalidOutput("status json") }
    }

    /// `status --watch --interval <n>s` akışı. Akış bırakılınca ya da `stopStatusStream()` ile çocuk süreç öldürülür.
    /// İlk anlık görüntü hemen gelir (donanım alanları boş olabilir), sonrakiler her aralıkta.
    /// Ölçüm: 2 sn aralıkta tek çekirdeğin ~%1-4'ü, 1 sn'de ~%9.
    func statusStream(interval: Int = 2) -> AsyncThrowingStream<MoleStatusSnapshot, Error> {
        AsyncThrowingStream { cont in
            guard isAvailable else { cont.finish(throwing: MoleError.notAvailable); return }
            stopStatusStream()
            var inv = MoleInvocation(executable: environment.moleExecutable.path,
                                     arguments: ["status", "--watch", "--interval", "\(max(1, interval))s"])
            inv.timeout = 7 * 24 * 3600
            inv.environmentOverrides = noAuthEnv
            inv.keepLines = false
            let decoder = JSONDecoder()
            do {
                let h = try runner.start(inv, onLine: { line in
                    guard line.stream == .stdout, line.text.hasPrefix("{"),
                          let snap = try? decoder.decode(MoleStatusSnapshot.self, from: Data(line.text.utf8)) else { return }
                    cont.yield(snap)
                }, completion: { r in
                    if r.cancelled || r.exitCode == 0 { cont.finish() }
                    else if r.timedOut { cont.finish(throwing: MoleError.timedOut) }
                    else { cont.finish(throwing: MoleError.commandFailed(exitCode: r.exitCode, detail: "")) }
                })
                lock.lock(); statusHandle = h; lock.unlock()
                cont.onTermination = { _ in h.cancel() }
            } catch {
                cont.finish(throwing: error)
            }
        }
    }

    func stopStatusStream() {
        lock.lock(); let h = statusHandle; statusHandle = nil; lock.unlock()
        h?.cancel()
    }

    // MARK: 2. Disk analizi

    /// `analyze --json <path>`. Yeni çağrı öncekini iptal eder (önceki `.cancelled` fırlatır).
    func analyze(path: String) async throws -> MoleAnalyzeResult {
        let target = MoleService.normalize(path)
        let (previous, generation): (MoleRunHandle?, Int) = locked {
            analyzeGeneration += 1
            return (analyzeHandle, analyzeGeneration)
        }
        previous?.cancel()
        guard isAvailable else { throw MoleError.notAvailable }
        var inv = MoleInvocation(executable: environment.moleExecutable.path, arguments: ["analyze", "--json", target])
        inv.timeout = 900
        let r = try await runner.run(inv, onHandle: { [weak self] h in
            guard let self else { return }
            self.lock.lock()
            if self.analyzeGeneration == generation { self.analyzeHandle = h } else { h.cancel() }
            self.lock.unlock()
        })
        locked { if analyzeGeneration == generation { analyzeHandle = nil } }
        if r.cancelled { throw MoleError.cancelled }
        if r.timedOut { throw MoleError.timedOut }
        guard r.exitCode == 0 else { throw MoleError.commandFailed(exitCode: r.exitCode, detail: r.stderrTail) }
        let result: MoleAnalyzeResult
        do { result = try JSONDecoder().decode(MoleAnalyzeResult.self, from: Data(r.stdoutLines.joined(separator: "\n").utf8)) }
        catch { throw MoleError.invalidOutput("analyze json") }
        locked { _ = analyzedRoots.insert(MoleService.physicalPath(target) ?? target) }
        return result
    }

    func cancelAnalyze() {
        lock.lock(); let h = analyzeHandle; analyzeGeneration += 1; analyzeHandle = nil; lock.unlock()
        h?.cancel()
    }

    /// Disk analizinde seçilenleri Çöp Sepeti'ne taşır (Mole değil, Missing yapar).
    /// Yalnız bu oturumda analiz edilmiş bir klasörün altındaki öğeler; kök, sistem klasörleri,
    /// birim kökleri, ev klasörü ve evin standart klasörleri reddedilir.
    func trash(urls: [URL]) async throws -> MoleTrashReport {
        try await exclusive("analyze-trash") {
            let roots = locked { analyzedRoots }
            var results: [MoleTrashItemResult] = []
            var moved: Int64 = 0
            for url in urls {
                let path = MoleService.normalize(url.path)
                // Vazgeçilirse kalan öğelere dokunulmaz (öğeler arasında iptal)
                if Task.isCancelled { results.append(.init(path: path, outcome: .skipped(.cancelled))); continue }
                if let reason = analyzeTrashRefusal(path, roots: roots) {
                    results.append(.init(path: path, outcome: .skipped(reason))); continue
                }
                let r = moveToTrash(path)
                if case .moved(_, let b) = r.outcome { moved += b }
                results.append(r)
            }
            return MoleTrashReport(results: results, movedBytes: moved)
        }
    }

    func analyzeTrashRefusal(_ path: String, roots: Set<String>) -> MoleSkipReason? {
        guard path.hasPrefix("/"), !path.contains("\0") else { return .notActionable }
        var st = stat()
        guard lstat(path, &st) == 0 else { return .missing }
        guard let phys = MoleService.physicalPath(path, resolveLeaf: false) else { return .missing }
        let h = MoleService.physicalPath(home) ?? home
        if MoleService.isInsideTrash(phys, home: h) { return .insideTrash }
        let dangerousExact: Set<String> = ["/", "/System", "/Library", "/Applications", "/Users", "/Volumes", "/private",
                                           "/usr", "/bin", "/sbin", "/etc", "/var", "/opt", "/cores", "/Network",
                                           "/private/var", "/private/etc", "/private/tmp", h]
        if dangerousExact.contains(phys) { return .dangerousTarget }
        let dangerousTrees = ["/System/", "/bin/", "/sbin/", "/usr/bin/", "/usr/sbin/", "/usr/lib/", "/usr/libexec/",
                              "/usr/share/", "/private/etc/", "/private/var/db/", "/Library/Apple/"]
        if dangerousTrees.contains(where: { phys.hasPrefix($0) }) { return .dangerousTarget }
        // Birim kökleri: /Volumes/X ve bağlama noktaları
        let comps = phys.split(separator: "/")
        if comps.count == 2 && comps[0] == "Volumes" { return .dangerousTarget }
        if let v = try? URL(fileURLWithPath: phys).resourceValues(forKeys: [.isVolumeKey]), v.isVolume == true { return .dangerousTarget }
        // Evin kendisi ve standart klasörleri
        let homeStd = ["Library", "Applications", "Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures", "Public"]
        if homeStd.contains(where: { phys == h + "/" + $0 }) { return .protectedLocation }
        // Analiz edilen bir kökün kesin altında olmalı
        guard roots.contains(where: { phys.hasPrefix($0.hasSuffix("/") ? $0 : $0 + "/") }) else { return .notBrowsed }
        return nil
    }

    // MARK: 3. Temizle

    /// `clean --dry-run` çalıştırır; ilerleme olarak bölüm adlarını ve ekran satırlarını bildirir.
    /// Ev klasörü büyüdükçe uzar (sahte evde ~3 sn; gerçek evde dakikalar sürebilir).
    func scanClean(progress: ((MoleCleanProgress) -> Void)? = nil) async throws -> MoleCleanScan {
        try await exclusive("clean-scan") {
            let listURL = configDir.appendingPathComponent("clean-list.txt")
            let started = Date()
            final class SectionBox { var name = "" }
            let box = SectionBox()
            let r = try await runMole(["clean", "--dry-run"], timeout: 3600, env: noAuthEnv, onLine: { [weak self] line in
                guard line.stream == .stdout, let self else { return }
                switch MoleParsers.classifyCleanLine(line.text, currentSection: box.name) {
                case .section(let s):
                    box.name = s
                    if let progress { self.onMain { progress(.section(s)) } }
                case .row(let row):
                    if let progress { self.onMain { progress(.row(row)) } }
                default: break
                }
            })
            guard r.exitCode == 0 else { throw MoleError.commandFailed(exitCode: r.exitCode, detail: r.stderrTail) }
            let screen = MoleParsers.parseCleanOutput(r.stdoutLines)

            // Liste dosyası bu çalıştırmada yazılmış olmalı
            var listText: String? = nil
            if let attrs = try? FileManager.default.attributesOfItem(atPath: listURL.path),
               let mod = attrs[.modificationDate] as? Date, mod >= started.addingTimeInterval(-2) {
                listText = try? String(contentsOf: listURL, encoding: .utf8)
            }
            let list = MoleParsers.parseCleanList(listText ?? "")
            var items: [MoleCleanItem] = []
            for row in list.rows {
                var item = MoleCleanItem(path: row.path, section: row.section, sizeText: row.sizeText,
                                         approximateBytes: row.sizeText.flatMap(MoleParsers.parseHumanSize),
                                         itemCount: row.count, coveredBy: row.coveredBy, isSelectable: true, notSelectableReason: nil)
                if let reason = homeTrashRefusal(row.path) {
                    item.isSelectable = false; item.notSelectableReason = reason
                }
                items.append(item)
            }
            let selectable = Set(items.filter(\.isSelectable).map(\.path))
            locked { lastCleanPaths = selectable }
            var sections = list.sections
            for s in screen.sections where !sections.contains(s) { sections.append(s) }
            return MoleCleanScan(sections: sections, items: items, screenRows: screen.rows, needsAdmin: screen.needsAdmin,
                                 skippedRunningApps: screen.skippedRunningApps,
                                 potentialSpaceText: screen.potentialSpaceText ?? list.potentialCleanupText,
                                 listFileFound: listText != nil, unparsed: screen.unparsed + list.unparsed)
        }
    }

    /// Seçilen Temizle öğelerini Çöp Sepeti'ne taşır. Her yol: son taramada seçilebilir olmalı,
    /// Missing'in korumalarından ve Mole'un kontrollerinden (check-paths.sh clean) geçmeli.
    /// `progress(bitti, toplam)` ana iş parçacığında.
    func trashCleanItems(_ items: [MoleCleanItem], progress: ((Int, Int) -> Void)? = nil) async throws -> MoleTrashReport {
        try await requireExpectedVersion()
        return try await exclusive("clean-trash") {
            let allowed = locked { lastCleanPaths }
            guard let allowed else { throw MoleError.notScanned }
            let report = try await trashThroughMole(items.map(\.path), allowed: allowed, mode: "clean", progress: progress)
            locked { for r in report.results where r.isMoved { lastCleanPaths?.remove(r.path) } }
            return report
        }
    }

    // MARK: Ortak Çöp Sepeti yolu (Temizle + Proje artıkları)

    private func trashThroughMole(_ paths: [String], allowed: Set<String>, mode: String,
                                  progress: ((Int, Int) -> Void)?) async throws -> MoleTrashReport {
        var outcomes: [String: MoleTrashItemResult.Outcome] = [:]
        var order: [String] = []
        var candidates: [String] = []
        for p in paths where !order.contains(p) {
            order.append(p)
            if !allowed.contains(p) { outcomes[p] = .skipped(.notInLastScan); continue }
            if let reason = homeTrashRefusal(p) { outcomes[p] = .skipped(reason); continue }
            candidates.append(p)
        }
        // Üst klasör önce gelsin; içindeki seçili öğe sonra "missing" olur
        candidates.sort()
        let verdicts = try await checkWithMole(candidates, mode: mode)
        var moved: Int64 = 0
        var done = 0
        let total = candidates.count
        for p in candidates {
            defer {
                done += 1
                if let progress { let d = done; onMain { progress(d, total) } }
            }
            if Task.isCancelled { outcomes[p] = .skipped(.cancelled); continue }
            guard let v = verdicts[p] else { outcomes[p] = .skipped(.moleNoVerdict); continue }
            if v.status != "OK" {
                outcomes[p] = .skipped(MoleSkipReason(rawValue: v.reason) ?? (v.reason == "missing" ? .missing : .unknown))
                continue
            }
            // Mole'un onayından sonra son bir kez Missing'in korumaları (arada değişmiş olabilir)
            if let reason = homeTrashRefusal(p) { outcomes[p] = .skipped(reason); continue }
            let r = moveToTrash(p)
            if case .moved(_, let b) = r.outcome { moved += b }
            outcomes[p] = r.outcome
        }
        return MoleTrashReport(results: order.map { MoleTrashItemResult(path: $0, outcome: outcomes[$0] ?? .skipped(.unknown)) },
                               movedBytes: moved)
    }

    struct MoleVerdict { var status: String; var reason: String }

    /// check-paths.sh ile Mole'un kontrolleri. Hiçbir şey silmez.
    func checkWithMole(_ paths: [String], mode: String) async throws -> [String: MoleVerdict] {
        guard !paths.isEmpty else { return [:] }
        let script = environment.checkPathsScript.path
        guard FileManager.default.fileExists(atPath: script) else { throw MoleError.notAvailable }
        guard isAvailable else { throw MoleError.notAvailable }
        var input = Data()
        for p in paths { input.append(Data(p.utf8)); input.append(0) }
        var inv = MoleInvocation(executable: "/bin/bash", arguments: [script, environment.moleDirectory.path, mode])
        inv.stdinData = input
        inv.collectRawStdout = true
        inv.keepLines = false
        inv.timeout = 600 + Double(paths.count) * 5
        inv.environmentOverrides = ["MOLE_TEST_NO_AUTH": "0"]
        let r = try await runner.run(inv, onHandle: { [weak self] in self?.setOperationHandle($0) })
        if r.cancelled { throw MoleError.cancelled }
        if r.timedOut { throw MoleError.timedOut }
        guard r.exitCode == 0 else { throw MoleError.commandFailed(exitCode: r.exitCode, detail: r.stderrTail) }
        return MoleService.parseVerdicts(r.rawStdout)
    }

    /// "DURUM\tNEDEN\tYOL\0" kayıtları
    static func parseVerdicts(_ data: Data) -> [String: MoleVerdict] {
        var out: [String: MoleVerdict] = [:]
        for rec in data.split(separator: 0, omittingEmptySubsequences: true) {
            let s = String(decoding: rec, as: UTF8.self)
            let f = s.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard f.count == 3 else { continue }
            out[String(f[2])] = MoleVerdict(status: String(f[0]), reason: String(f[1]))
        }
        return out
    }

    /// Bir yolu Çöp Sepeti'ne taşır; boyut taşımadan hemen önce ölçülür
    private func moveToTrash(_ path: String) -> MoleTrashItemResult {
        var st = stat()
        guard lstat(path, &st) == 0 else { return .init(path: path, outcome: .skipped(.missing)) }
        let bytes = MoleService.allocatedSize(path)
        do {
            let dest = try trashItem(URL(fileURLWithPath: path))
            return .init(path: path, outcome: .moved(trashURL: dest, bytes: bytes))
        } catch {
            return .init(path: path, outcome: .failed(code: (error as NSError).code))
        }
    }

    // MARK: Missing'in korumaları (ev klasörü içi)

    /// İzin verilen kökler: ev klasörü ve kullanıcının geçici / önbellek klasörleri
    private var allowedRoots: [String] {
        var roots = [MoleService.physicalPath(home) ?? home]
        for key in [_CS_DARWIN_USER_TEMP_DIR, _CS_DARWIN_USER_CACHE_DIR] {
            var buf = [CChar](repeating: 0, count: Int(PATH_MAX))
            if confstr(key, &buf, buf.count) > 0 {
                let p = String(cString: buf)
                if let phys = MoleService.physicalPath(p) { roots.append(phys) }
            }
        }
        return roots
    }

    /// Temizle / Proje artıkları için Missing'in kendi kontrolü; nil = izin verilir.
    func homeTrashRefusal(_ path: String) -> MoleSkipReason? {
        guard path.hasPrefix("/"), !path.contains("\0"), !path.contains("\n") else { return .notActionable }
        let comps = path.split(separator: "/", omittingEmptySubsequences: false)
        if comps.contains("..") || comps.dropFirst().contains(".") { return .notActionable }
        var st = stat()
        guard lstat(path, &st) == 0 else { return .missing }
        guard let phys = MoleService.physicalPath(path, resolveLeaf: false) else { return .missing }
        let h = MoleService.physicalPath(home) ?? home
        if MoleService.isInsideTrash(phys, home: h) || MoleService.isInsideTrash(path, home: home) { return .insideTrash }
        let roots = allowedRoots
        func under(_ p: String) -> Bool { roots.contains { p.hasPrefix($0 + "/") } }
        let protectedParents = [h, h + "/Library", h + "/Documents", h + "/Desktop", h + "/Downloads"]
        if protectedParents.contains(phys) || roots.contains(phys) { return .protectedLocation }
        if !under(phys) {
            let literalUnder = path.hasPrefix(home + "/") || roots.contains { path.hasPrefix($0 + "/") }
            return literalUnder ? .symlinkEscapes : .outsideAllowedRoots
        }
        // Öğenin kendisi sembolik bağsa hedefi de içeride olmalı (bağ taşınır, hedef değil; yine de kaçışa izin yok)
        if (st.st_mode & S_IFMT) == S_IFLNK, let target = MoleService.physicalPath(path, resolveLeaf: true), !under(target) {
            return .symlinkEscapes
        }
        let parent = (phys as NSString).deletingLastPathComponent
        if protectedParents.contains(parent) || roots.contains(parent) { return .protectedLocation }
        return nil
    }

    /// Yalın yol düzeltme: "//", "." ve ".." bileşenleri, sondaki "/". URL.standardizedFileURL'den
    /// farklı olarak "/private/tmp" → "/tmp" gibi takma ad çevirisi yapmaz (Mole'un yazdığı yollarla eşleşsin).
    static func normalize(_ path: String) -> String {
        let abs = path.hasPrefix("/") ? path : FileManager.default.currentDirectoryPath + "/" + path
        var out: [Substring] = []
        for c in abs.split(separator: "/", omittingEmptySubsequences: true) {
            if c == "." { continue }
            if c == ".." { if !out.isEmpty { out.removeLast() }; continue }
            out.append(c)
        }
        return "/" + out.joined(separator: "/")
    }

    static func isInsideTrash(_ path: String, home: String) -> Bool {
        let t = home + "/.Trash"
        return path == t || path.hasPrefix(t + "/") || path.contains("/.Trashes/") || path.hasSuffix("/.Trashes")
    }

    /// Fiziksel yol: üst klasörlerdeki sembolik bağlar çözülür; resolveLeaf ise son öğe de.
    static func physicalPath(_ path: String, resolveLeaf: Bool = true) -> String? {
        if resolveLeaf {
            var buf = [CChar](repeating: 0, count: Int(PATH_MAX) + 1)
            guard realpath(path, &buf) != nil else { return nil }
            return String(cString: buf)
        }
        let parent = (path as NSString).deletingLastPathComponent
        let leaf = (path as NSString).lastPathComponent
        guard let p = physicalPath(parent.isEmpty ? "/" : parent, resolveLeaf: true) else { return nil }
        return p == "/" ? "/" + leaf : p + "/" + leaf
    }

    /// Diskte kapladığı alan (bağlar izlenmez)
    static func allocatedSize(_ path: String) -> Int64 {
        let url = URL(fileURLWithPath: path)
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .isDirectoryKey, .isSymbolicLinkKey]
        guard let v = try? url.resourceValues(forKeys: keys) else { return 0 }
        if v.isDirectory == true && v.isSymbolicLink != true {
            var total: Int64 = 0
            if let en = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [], errorHandler: { _, _ in true }) {
                for case let u as URL in en {
                    if let rv = try? u.resourceValues(forKeys: [.totalFileAllocatedSizeKey]) { total += Int64(rv.totalFileAllocatedSize ?? 0) }
                }
            }
            return total
        }
        return Int64(v.totalFileAllocatedSize ?? 0)
    }

    // MARK: 4. Uygulama kaldırma

    /// `uninstall --list` (JSON). Mole /Applications ve ~/Applications'ı tarar; soğuk önbellekte boyutlar
    /// "--" gelir (nil), Mole arka planda doldurur, sonraki çağrıda gelir. 1-5 sn.
    func installedApps() async throws -> [MoleInstalledApp] {
        let r = try await runMole(["uninstall", "--list"], timeout: 180, env: noAuthEnv, trackAsOperation: false)
        guard r.exitCode == 0 else { throw MoleError.commandFailed(exitCode: r.exitCode, detail: r.stderrTail) }
        return try MoleParsers.parseInstalledApps(Data(r.stdoutLines.joined(separator: "\n").utf8))
    }

    /// `uninstall --dry-run <ad>` planı (hiçbir şey değişmez)
    func uninstallPlan(_ app: MoleInstalledApp) async throws -> MoleUninstallPlan {
        try await exclusive("uninstall-plan") { try await uninstallPlanUnlocked(app) }
    }

    private func uninstallPlanUnlocked(_ app: MoleInstalledApp) async throws -> MoleUninstallPlan {
        let r = try await runMole(["uninstall", "--dry-run", app.uninstallName], timeout: 300, env: noAuthEnv)
        guard r.exitCode == 0 else { throw MoleError.commandFailed(exitCode: r.exitCode, detail: r.stderrTail) }
        let p = MoleParsers.parseUninstallPlan(r.stdoutLines, home: home)
        let parent = (app.path as NSString).deletingLastPathComponent
        return MoleUninstallPlan(app: app, matchedAppCount: p.noMatch ? 0 : p.matchedCount, rows: p.rows, warnings: p.warnings,
                                 isBrewCask: p.isBrewCask || app.isHomebrew,
                                 needsAdmin: !FileManager.default.isWritableFile(atPath: parent),
                                 isRunning: isAppRunning(app.bundleID),
                                 hasPersonalData: p.rows.contains { $0.kind == .personalDataKept || $0.kind == .personalDataRemoved },
                                 blockedByMole: p.blocked, unparsed: p.unparsed)
    }

    /// Kaldırmadan önce Missing'in kendi ret kuralları (Mole çağrılmaz)
    func uninstallRefusal(for app: MoleInstalledApp) -> MoleUninstallRefusal? {
        let path = MoleService.normalize(app.path)
        let parent = (path as NSString).deletingLastPathComponent
        let appDirs = ["/Applications", home + "/Applications"]
        if !appDirs.contains(parent) { return .outsideApplications }
        if path == ownBundlePath || (ownBundleIdentifier != nil && app.bundleID == ownBundleIdentifier) { return .missingItself }
        if app.bundleID.lowercased().hasPrefix("com.apple.") { return .appleSystemApp }
        if app.isHomebrew { return .homebrewCask }
        if !FileManager.default.isWritableFile(atPath: parent) { return .needsAdmin }
        if isAppRunning(app.bundleID) { return .appRunning }
        return nil
    }

    /// Gerçek kaldırma: Mole, sözde terminalde; onay istemi görülünce Enter gönderilir.
    /// Önce plan yeniden alınır; plan yönetici, cask, engel ya da birden çok eşleşme gösterirse reddedilir.
    /// Bir parola / sudo istemi görülürse süreç öldürülür ve `.needsAdmin` döner (hiçbir zaman yanıtlanmaz).
    /// `progress` Mole'un ekran satırlarını (temizlenmiş) ana iş parçacığında verir.
    func uninstall(_ app: MoleInstalledApp, progress: ((String) -> Void)? = nil) async -> MoleUninstallOutcome {
        do { try await requireExpectedVersion() } catch let e as MoleError { return .failed(e, nil) } catch { return .failed(.invalidOutput("\(error)"), nil) }
        do { try beginOperation("uninstall") } catch { return .failed(.busy, nil) }
        defer { endOperation() }

        if let refusal = uninstallRefusal(for: app) { return .refused(refusal) }
        let plan: MoleUninstallPlan
        do { plan = try await uninstallPlanUnlocked(app) }
        catch let e as MoleError { return e == .cancelled ? .cancelled : .failed(e, nil) }
        catch { return .failed(.invalidOutput("\(error)"), nil) }
        if plan.matchedAppCount != 1 { return .refused(.notMatched) }
        if plan.isBrewCask { return .refused(.homebrewCask) }
        if plan.needsAdmin { return .refused(.needsAdmin) }
        if plan.blockedByMole { return .refused(.blockedByMole) }
        if plan.isRunning { return .refused(.appRunning) }
        if !plan.rows.contains(where: { $0.kind == .app && $0.path == MoleService.normalize(app.path) }) {
            return .refused(.planChanged)
        }
        return await runUninstallSession(arguments: ["uninstall", app.uninstallName], progress: progress)
    }

    /// Sözde terminal oturumu (test için ayrı): onay istemini bekler, tek uygulama ise Enter, değilse ESC.
    func runUninstallSession(arguments: [String], extraEnvironment: [String: String] = [:],
                             timeout: TimeInterval = 1800, progress: ((String) -> Void)? = nil) async -> MoleUninstallOutcome {
        let logURL = environment.tmpRoot.appendingPathComponent("deletions-\(UUID().uuidString).log")
        try? FileManager.default.createDirectory(at: environment.tmpRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: logURL) }
        let driver = UninstallDriver()
        var env = ["MOLE_DELETE_MODE": "trash", "MOLE_DELETE_LOG": logURL.path]
        for (k, v) in extraEnvironment { env[k] = v }
        var transcript: [String] = []
        let result: MoleRunResult
        do {
            result = try await runnerRunAllowingStop(arguments: arguments, env: env, timeout: timeout, onLine: { [weak self] line in
                driver.noteOutput()
                if UninstallDriver.isAdminPrompt(line.text) { driver.sawAdmin() }
                if line.stream == .stdout, let progress, let self, !line.text.trimmingCharacters(in: .whitespaces).isEmpty {
                    let t = line.text
                    self.onMain { progress(t) }
                }
            }, onPartial: { text, handle in
                driver.noteOutput()
                if UninstallDriver.isAdminPrompt(text) { driver.sawAdmin(); handle.cancel(); return }
                if text.contains("Enter confirm, ESC cancel") || text.contains("Enter confirm, ESC cancel:") {
                    driver.confirmIfNeeded(prompt: text, handle: handle)
                }
            }, onAdminCancel: driver)
            transcript = result.stdoutLines + result.stderrLines
        } catch let e as MoleError {
            return .failed(e, nil)
        } catch {
            return .failed(.invalidOutput("\(error)"), nil)
        }
        let logText = (try? String(contentsOf: logURL, encoding: .utf8)) ?? ""
        let report = MoleUninstallReport(files: MoleParsers.parseDeletionsLog(logText), exitCode: result.exitCode, transcript: transcript)
        if driver.adminSeen || transcript.contains(where: { $0.contains("Admin access denied") }) { return .needsAdmin }
        if driver.mismatch { return .refused(.planChanged) }
        if result.cancelled { return .cancelled }
        if result.timedOut { return .failed(.timedOut, report) }
        if !driver.confirmed { return .failed(.invalidOutput("no confirmation prompt"), report) }
        if result.exitCode == 0 { return .done(report) }
        return .failed(.commandFailed(exitCode: result.exitCode, detail: result.stderrTail), report)
    }

    private func runnerRunAllowingStop(arguments: [String], env: [String: String], timeout: TimeInterval,
                                       onLine: @escaping (MoleOutputLine) -> Void,
                                       onPartial: @escaping (String, MoleRunHandle) -> Void,
                                       onAdminCancel driver: UninstallDriver) async throws -> MoleRunResult {
        guard isAvailable else { throw MoleError.notAvailable }
        var inv = MoleInvocation(executable: environment.moleExecutable.path, arguments: arguments)
        inv.usePTY = true
        inv.timeout = timeout
        inv.environmentOverrides = env
        return try await runner.run(inv, onLine: { line in
            onLine(line)
            if driver.adminSeen { driver.handle?.cancel() }
        }, onPartial: onPartial, onHandle: { [weak self] h in
            driver.handle = h
            self?.setOperationHandle(h)
        })
    }

    /// Onay istemini yanıtlayan küçük durum makinesi (G/Ç iş parçacığından çağrılır)
    final class UninstallDriver: @unchecked Sendable {
        private let lock = NSLock()
        var handle: MoleRunHandle?
        private(set) var confirmed = false
        private(set) var mismatch = false
        private(set) var adminSeen = false
        private var outputCounter = 0
        private var sends = 0

        static func isAdminPrompt(_ text: String) -> Bool {
            let t = text.trimmingCharacters(in: .whitespaces)
            return t.hasSuffix("Password:") || t.contains("password for ") || t.contains("Enter your credentials")
                || t.contains("Admin required") || t.contains("Touch ID or password")
        }

        func noteOutput() { lock.lock(); outputCounter += 1; lock.unlock() }
        func sawAdmin() { lock.lock(); adminSeen = true; let h = handle; lock.unlock(); h?.cancel() }

        func confirmIfNeeded(prompt: String, handle: MoleRunHandle) {
            lock.lock()
            if confirmed || mismatch || adminSeen { lock.unlock(); return }
            guard MoleParsers.confirmationAppCount(prompt) == 1 else {
                mismatch = true; lock.unlock()
                handle.send("\u{1B}")          // ESC: vazgeç
                return
            }
            confirmed = true
            lock.unlock()
            // Mole istemi bastıktan sonra bekleyen girdiyi boşaltır (drain_pending_input, ~10 ms + perl):
            // tuşu biraz sonra gönder; ilerleme olmazsa (tuş yutulduysa) en çok iki kez daha.
            scheduleSend(handle: handle, delay: 0.5)
        }

        private func scheduleSend(handle: MoleRunHandle, delay: TimeInterval) {
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + delay) { [self] in
                lock.lock(); let before = outputCounter; sends += 1; let n = sends; lock.unlock()
                handle.send("\r")
                guard n < 3 else { return }
                DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 2.5) { [self] in
                    lock.lock(); let progressed = outputCounter != before; lock.unlock()
                    if !progressed { scheduleSend(handle: handle, delay: 0) }
                }
            }
        }
    }

    // MARK: 5. Proje artıkları

    /// `purge --dry-run`. Terminalsiz kipte Mole son 7 günde değişen projeleri listelemez.
    /// Mole, ~/.config/mole/purge_paths yoksa ilk taramada keşfettiği klasörleri oraya yazar.
    func scanPurge(progress: ((String) -> Void)? = nil) async throws -> MolePurgeScan {
        try await exclusive("purge-scan") {
            let r = try await runMole(["purge", "--dry-run"], timeout: 1800, env: noAuthEnv, onLine: { [weak self] line in
                guard line.stream == .stdout, let progress, let self, line.text.contains("[DRY RUN]") else { return }
                let t = line.text
                self.onMain { progress(t) }
            })
            guard r.exitCode == 0 else { throw MoleError.commandFailed(exitCode: r.exitCode, detail: r.stderrTail) }
            let parsed = MoleParsers.parsePurgeOutput(r.stdoutLines + r.stderrLines.filter { $0.hasPrefix("◎") }, home: home)
            let targets = purgeTargetNames()
            var artifacts: [MolePurgeArtifact] = []
            for row in parsed.rows {
                var a = MolePurgeArtifact(displayPath: row.displayPath, path: nil,
                                          name: (row.displayPath as NSString).lastPathComponent, projectPath: nil,
                                          sizeText: row.sizeText, approximateBytes: row.sizeText.flatMap(MoleParsers.parseHumanSize),
                                          isCloudSynced: row.cloud, modified: nil, isSelectable: false)
                // Ekrandaki yol ancak diskte birebir doğrulanırsa kullanılır
                if let cand = row.candidatePath {
                    var st = stat()
                    let isRealDir = lstat(cand, &st) == 0 && (st.st_mode & S_IFMT) == S_IFDIR
                    if isRealDir && targets.contains((cand as NSString).lastPathComponent) {
                        a.path = cand
                        a.projectPath = (cand as NSString).deletingLastPathComponent
                        a.modified = (try? FileManager.default.attributesOfItem(atPath: cand))?[.modificationDate] as? Date
                        a.isSelectable = homeTrashRefusal(cand) == nil
                    }
                }
                artifacts.append(a)
            }
            let allowed = Set(artifacts.filter(\.isSelectable).compactMap(\.path))
            locked { lastPurgePaths = allowed }
            var groups: [String: [MolePurgeArtifact]] = [:]
            var order: [String] = []
            for a in artifacts {
                let key = a.projectPath ?? (a.displayPath as NSString).deletingLastPathComponent
                if groups[key] == nil { order.append(key) }
                groups[key, default: []].append(a)
            }
            return MolePurgeScan(artifacts: artifacts, projects: order.map { MolePurgeProject(path: $0, artifacts: groups[$0] ?? []) },
                                 totalText: parsed.totalText, itemCountText: parsed.itemCount, notes: parsed.notes, unparsed: parsed.unparsed)
        }
    }

    /// Seçilen artıkları Çöp Sepeti'ne taşır (Temizle ile aynı yol, check-paths.sh purge)
    func trashPurgeArtifacts(_ artifacts: [MolePurgeArtifact], progress: ((Int, Int) -> Void)? = nil) async throws -> MoleTrashReport {
        try await requireExpectedVersion()
        return try await exclusive("purge-trash") {
            let allowed = locked { lastPurgePaths }
            guard let allowed else { throw MoleError.notScanned }
            var paths: [String] = []
            var notActionable: [MoleTrashItemResult] = []
            for a in artifacts {
                if let p = a.path { paths.append(p) } else { notActionable.append(.init(path: a.displayPath, outcome: .skipped(.notActionable))) }
            }
            var report = try await trashThroughMole(paths, allowed: allowed, mode: "purge", progress: progress)
            report.results += notActionable
            locked { for r in report.results where r.isMoved { lastPurgePaths?.remove(r.path) } }
            return report
        }
    }

    /// Mole'un artık adları (lib/clean/purge_shared.sh; okunamazsa 1.75.0 listesi)
    func purgeTargetNames() -> Set<String> {
        let url = environment.moleDirectory.appendingPathComponent("lib/clean/purge_shared.sh")
        if let text = try? String(contentsOf: url, encoding: .utf8) {
            let names = MoleParsers.parsePurgeTargets(text)
            if !names.isEmpty { return Set(names) }
        }
        return ["node_modules", "target", "build", "dist", "venv", ".venv", ".pytest_cache", ".mypy_cache", ".tox", ".nox",
                ".ruff_cache", ".gradle", ".terragrunt-cache", "__pycache__", ".next", ".nuxt", ".output", "vendor", "bin", "obj",
                ".turbo", ".parcel-cache", ".dart_tool", ".zig-cache", "zig-out", ".angular", ".svelte-kit", ".astro", "coverage",
                "DerivedData", "Pods", ".cxx", ".expo", ".build"]
    }

    // MARK: 6. İyileştir

    /// lib/optimize/catalog.sh'den görev listesi
    func optimizeCatalog() -> [MoleOptimizeCatalogTask] {
        let url = environment.moleDirectory.appendingPathComponent("lib/optimize/catalog.sh")
        return MoleParsers.parseOptimizeCatalog((try? String(contentsOf: url, encoding: .utf8)) ?? "")
    }

    /// `optimize --dry-run` (~3 sn). Yönetici gerektiren görevler `.needsAdmin` işaretlenir.
    func optimizePlan() async throws -> MoleOptimizePlan {
        try await exclusive("optimize-plan") {
            let started = Date()
            let r = try await runMole(["optimize", "--dry-run"], timeout: 600, env: noAuthEnv)
            let failed = Set(failedOptimizeTasks(pid: r.pid, since: started))
            let p = MoleParsers.parseOptimizeOutput(r.stdoutLines, catalog: optimizeCatalog(), dryRun: true, failedTaskIDs: failed)
            if r.exitCode != 0 && r.exitCode != 1 { throw MoleError.commandFailed(exitCode: r.exitCode, detail: r.stderrTail) }
            return MoleOptimizePlan(tasks: p.tasks, wouldApplyCount: p.appliedOrWouldApplyCount, outcomeCounts: p.outcomeCounts,
                                    exitCode: r.exitCode, unparsed: p.unparsed)
        }
    }

    /// Gerçek `optimize`. Onay sormaz; arayüz önce kendi onayını almalı. Yönetici gerektiren
    /// görevler atlanır. Herhangi bir görev başarısızsa Mole 1 ile çıkar: `failedTaskIDs`.
    func optimize(progress: ((MoleOptimizeProgress) -> Void)? = nil) async throws -> MoleOptimizeResult {
        try await requireExpectedVersion()
        return try await exclusive("optimize") {
            let started = Date()
            let catalog = optimizeCatalog()
            final class TitleBox { var title = "" }
            let box = TitleBox()
            let r = try await runMole(["optimize"], timeout: 1800, env: noAuthEnv, onLine: { [weak self] line in
                guard line.stream == .stdout, let self, let progress else { return }
                let t = line.text.trimmingCharacters(in: .whitespaces)
                if t.hasPrefix("➤ ") {
                    let title = String(t.dropFirst(2)); box.title = title
                    let id = catalog.first { $0.title == title }?.id
                    self.onMain { progress(.taskStarted(title: title, id: id)) }
                } else if !box.title.isEmpty, let f = t.unicodeScalars.first, "✓○◎-☻•".unicodeScalars.contains(f) {
                    let msg = MoleOptimizeTask.Message(symbol: String(f), text: String(t.dropFirst(String(f).count)).trimmingCharacters(in: .whitespaces))
                    let title = box.title
                    self.onMain { progress(.message(taskTitle: title, msg)) }
                }
            })
            let failed = failedOptimizeTasks(pid: r.pid, since: started)
            let p = MoleParsers.parseOptimizeOutput(r.stdoutLines, catalog: catalog, dryRun: false, failedTaskIDs: Set(failed))
            return MoleOptimizeResult(tasks: p.tasks, appliedCount: p.appliedOrWouldApplyCount, outcomeCounts: p.outcomeCounts,
                                      failedTaskIDs: failed, adminSkipped: p.adminSkipped, exitCode: r.exitCode, unparsed: p.unparsed)
        }
    }

    /// operations.log'un sonundan bu çalıştırmanın (pid) TASK_FAILED görevleri
    private func failedOptimizeTasks(pid: pid_t, since: Date) -> [String] {
        let url = URL(fileURLWithPath: home).appendingPathComponent("Library/Logs/mole/operations.log")
        guard let fh = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? fh.close() }
        let size = (try? fh.seekToEnd()) ?? 0
        let start = size > 512_000 ? size - 512_000 : 0
        try? fh.seek(toOffset: start)
        let data = (try? fh.readToEnd()) ?? Data()
        return MoleParsers.failedOptimizeTasks(operationsLog: String(decoding: data, as: UTF8.self), pid: pid)
    }

    // MARK: Ayar dosyaları
    //
    // Mole'un kendi dosyaları, kendi biçiminde. Yorumlar ve tanınmayan satırlar korunur;
    // yazım atomik (aynı klasörde geçici dosya + rename; dosya bir bağsa bağın gösterdiği dosya
    // yazılır, Mole'un save_whitelist_patterns'ı gibi). Ayrıca kurulu bir Mole ile ORTAKTIR.

    static let cleanWhitelistDefaults: [String] = [
        "~/Library/Caches/ms-playwright*", "~/Library/Caches/camoufox*", "~/Library/Caches/Cypress*",
        "~/.gradle/caches/*", "~/.gradle/daemon/*", "~/.ollama/models/*",
        "~/Library/Caches/com.nssurge.surge-mac/*", "~/Library/Application Support/com.nssurge.surge-mac/*",
        "~/Library/Caches/org.R-project.R/R/renv/*", "~/Library/Caches/JetBrains*", "~/Library/Caches/com.jetbrains.toolbox*",
        "~/Library/Caches/tealdeer/tldr-pages", "~/Library/Application Support/JetBrains*",
        "~/Library/Caches/com.apple.finder", "~/Library/Mobile Documents*",
    ]
    private static let cleanWhitelistHeader = [
        "# Mole Whitelist - Protected paths won't be deleted",
        "# Saved selections replace optional defaults; built-in safety protections still apply.",
        "# Add one pattern per line to keep items safe.",
    ]
    private static let optimizeWhitelistHeader = ["# Mole Optimization Whitelist - These checks will be skipped during optimization"]
    private static let purgePathsHeader = ["# Mole Purge Paths", "# Add one path per line (supports ~ for home directory)"]

    private var cleanWhitelistURL: URL { configDir.appendingPathComponent("whitelist") }
    private var optimizeWhitelistURL: URL { configDir.appendingPathComponent("whitelist_optimize") }
    private var purgePathsURL: URL { configDir.appendingPathComponent("purge_paths") }

    private func readConfig(_ url: URL, kind: MoleParsers.ConfigKind) -> MoleConfigFile {
        MoleParsers.parseConfig(try? String(contentsOf: url, encoding: .utf8), kind: kind)
    }

    /// Temizle beyaz listesi. Dosya yoksa Mole'un varsayılanları döner (`fileExists == false`).
    func cleanWhitelist() -> MoleCleanWhitelist {
        let f = readConfig(cleanWhitelistURL, kind: .cleanWhitelist)
        if !f.exists {
            return MoleCleanWhitelist(fileExists: false, entries: MoleService.cleanWhitelistDefaults, preservedLines: ["FINDER_METADATA"])
        }
        return MoleCleanWhitelist(fileExists: true, entries: f.entries, preservedLines: f.preservedLines)
    }

    /// Girdileri yazar. Dosya yoksa Mole'un başlığı ve FINDER_METADATA ile oluşturulur
    /// (varsayılanların kalması isteniyorsa `entries` onları içermeli; `cleanWhitelist()` zaten döndürür).
    func setCleanWhitelist(_ entries: [String]) throws {
        try beginOperation("config"); defer { endOperation() }
        var f = readConfig(cleanWhitelistURL, kind: .cleanWhitelist)
        if !f.exists {
            f = MoleConfigFile(lines: MoleService.cleanWhitelistHeader.map { .comment($0) } + [.preserved("FINDER_METADATA")], exists: true)
        }
        try writeConfigAtomically(MoleParsers.renderConfig(f, newEntries: entries, header: []), to: cleanWhitelistURL)
    }

    func optimizeWhitelist() -> [String] { readConfig(optimizeWhitelistURL, kind: .optimizeWhitelist).entries }

    func setOptimizeWhitelist(_ taskIDs: [String]) throws {
        try beginOperation("config"); defer { endOperation() }
        let f = readConfig(optimizeWhitelistURL, kind: .optimizeWhitelist)
        try writeConfigAtomically(MoleParsers.renderConfig(f, newEntries: taskIDs, header: MoleService.optimizeWhitelistHeader),
                                  to: optimizeWhitelistURL)
    }

    /// Proje artığı tarama klasörleri. Dosya yoksa `exists == false` (Mole ilk taramada keşfeder).
    func purgePaths() -> MoleConfigFile { readConfig(purgePathsURL, kind: .purgePaths) }

    func setPurgePaths(_ paths: [String]) throws {
        try beginOperation("config"); defer { endOperation() }
        let f = readConfig(purgePathsURL, kind: .purgePaths)
        try writeConfigAtomically(MoleParsers.renderConfig(f, newEntries: paths, header: MoleService.purgePathsHeader), to: purgePathsURL)
    }

    func writeConfigAtomically(_ text: String, to url: URL) throws {
        let fm = FileManager.default
        var target = url
        for _ in 0..<16 {
            guard let dest = try? fm.destinationOfSymbolicLink(atPath: target.path) else { break }
            target = URL(fileURLWithPath: MoleService.normalize(dest.hasPrefix("/") ? dest : target.deletingLastPathComponent().path + "/" + dest))
        }
        let dir = target.deletingLastPathComponent()
        do { try fm.createDirectory(at: dir, withIntermediateDirectories: true) }
        catch { throw MoleError.configWriteFailed(target.path) }
        let mode = ((try? fm.attributesOfItem(atPath: target.path))?[.posixPermissions] as? NSNumber)?.int16Value ?? 0o644
        let tmp = dir.appendingPathComponent(".\(target.lastPathComponent).missing-\(UUID().uuidString.prefix(8))")
        guard fm.createFile(atPath: tmp.path, contents: Data(text.utf8), attributes: [.posixPermissions: mode]) else {
            throw MoleError.configWriteFailed(target.path)
        }
        if rename(tmp.path, target.path) != 0 {
            try? fm.removeItem(at: tmp)
            throw MoleError.configWriteFailed(target.path)
        }
    }
}
