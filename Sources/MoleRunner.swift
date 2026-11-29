import Foundation
import Darwin

// MARK: - Mole köprüsü · süreç çalıştırıcı
//
// Mole'u (ve köprü betiklerini) ayrı bir süreç olarak başlatır:
// - Ortam açıkça kurulur; Missing'in ortamı devralınmaz (MoleEnvironment.childEnvironment).
// - Çocuk kendi oturumunda başlar (POSIX_SPAWN_SETSID): süreç grubu = pid, denetim terminali yok.
//   Böylece iptal tüm gruba gider; Mole'un perl zaman aşımı yardımcıları kendi gruplarını
//   açsa da aynı oturumda kalırlar, iptalde oturumdaki ve soy ağacındaki her süreç süpürülür.
// - Missing'in açık dosya tanımlayıcıları çocuğa geçmez (POSIX_SPAWN_CLOEXEC_DEFAULT).
// - stdout / stderr satır satır (ANSI temizlenmiş) bir arka plan iş parçacığından bildirilir.
// - İptal: SIGINT (gruba) → 3 sn → SIGTERM (grup + oturum + soy) → 2 sn → SIGKILL. Sert zaman aşımı aynı yolu izler.
// - Sözde terminal kipi (openpty): stdin ve stdout terminal, stderr boru. Mole'un günlük
//   güncelleme denetimi yalnız üç tanımlayıcı da terminalse çalışır (lib/manage/update.sh
//   run_mole_command); stderr boru olduğu için çalışmaz. Kaldırma onayı yalnız stdin'in
//   terminal olmasını ister (lib/uninstall/batch.sh: `[[ ! -t 0 ]]`). Denetim terminali
//   olmadığı için /dev/tty açılamaz: sudo terminalden parola soramaz.
// Kayıt tutmaz; yolları sistem günlüğüne yazmaz.

/// Mole'un bulunduğu yer ve çocuğa verilecek ortam. Testlerde her şey değiştirilebilir.
struct MoleEnvironment {
    /// .../Contents/Resources/mole (içinde `mole`, bin/, lib/)
    var moleDirectory: URL
    /// .../Contents/Resources/mole-bridge (check-paths.sh, no-admin/sudo)
    var bridgeDirectory: URL
    var home: String
    var user: String
    /// Mole'un geçici dosyaları için Missing'e ait kök (TMPDIR)
    var tmpRoot: URL
    /// Temel PATH
    var basePath: [String] = ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]
    /// Varsa eklenen isteğe bağlı araç klasörleri (Homebrew)
    var optionalToolPaths: [String] = ["/opt/homebrew/bin", "/usr/local/bin"]
    /// no-admin/sudo kalkanını PATH'in başına koy (sudo hiçbir zaman çalışmasın)
    var useNoAdminShim = true
    /// Ek değişkenler (testler için)
    var extra: [String: String] = [:]

    var moleExecutable: URL { moleDirectory.appendingPathComponent("mole") }
    var checkPathsScript: URL { bridgeDirectory.appendingPathComponent("check-paths.sh") }

    /// Missing.app içindeki Mole
    static func live() -> MoleEnvironment {
        let res = Bundle.main.resourceURL ?? Bundle.main.bundleURL
        var home = NSHomeDirectory()
        var user = NSUserName()
        if let pw = getpwuid(getuid()) {
            home = String(cString: pw.pointee.pw_dir)
            user = String(cString: pw.pointee.pw_name)
        }
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("missing-mole", isDirectory: true)
        return MoleEnvironment(moleDirectory: res.appendingPathComponent("mole", isDirectory: true),
                               bridgeDirectory: res.appendingPathComponent("mole-bridge", isDirectory: true),
                               home: home, user: user, tmpRoot: tmp)
    }

    /// Ucuz kontrol: giriş betiği ve kütüphane yerinde mi
    var isAvailable: Bool {
        let fm = FileManager.default
        return fm.isExecutableFile(atPath: moleExecutable.path)
            && fm.fileExists(atPath: moleDirectory.appendingPathComponent("lib/core/common.sh").path)
    }

    var pathValue: String {
        var parts: [String] = []
        if useNoAdminShim { parts.append(bridgeDirectory.appendingPathComponent("no-admin").path) }
        parts += basePath
        for p in optionalToolPaths where FileManager.default.fileExists(atPath: p) && !parts.contains(p) { parts.append(p) }
        return parts.joined(separator: ":")
    }

    /// Çocuğun ortamı (Missing'inkinden hiçbir şey devralınmaz)
    func childEnvironment(tmpDir: String, pty: Bool, overrides: [String: String]) -> [String: String] {
        var env: [String: String] = [
            "HOME": home,
            "USER": user,
            "LOGNAME": user,
            "SHELL": "/bin/bash",
            "TMPDIR": tmpDir.hasSuffix("/") ? tmpDir : tmpDir + "/",
            // Mole'un kabuk komutları kendi içinde LC_ALL=C yapar; Go ikilileri dile bakmaz.
            // Ayrıştırıcılar İngilizce çıktıya göre yazıldı.
            "LANG": "en_US.UTF-8",
            "NO_COLOR": "1",
            "TERM": pty ? "xterm-256color" : "dumb",
            "PATH": pathValue,
            // Homebrew komutları ağdan güncelleme yapmasın, ipucu basmasın
            "HOMEBREW_NO_AUTO_UPDATE": "1",
            "HOMEBREW_NO_ENV_HINTS": "1",
            "HOMEBREW_NO_ANALYTICS": "1",
        ]
        for (k, v) in extra { env[k] = v }
        for (k, v) in overrides { env[k] = v }
        return env
    }
}

enum MoleStream { case stdout, stderr }

struct MoleOutputLine {
    var stream: MoleStream
    /// ANSI kaçışları ve kontrol karakterleri temizlenmiş satır
    var text: String
}

struct MoleInvocation {
    /// Çalıştırılacak dosya (Mole'un giriş betiği ya da köprü betiği)
    var executable: String
    var arguments: [String]
    /// stdin + stdout sözde terminal, stderr boru
    var usePTY = false
    /// Boru kipinde stdin'e yazılacak veri; nil ise stdin /dev/null
    var stdinData: Data? = nil
    /// Sert zaman aşımı (sn)
    var timeout: TimeInterval = 120
    var environmentOverrides: [String: String] = [:]
    /// stdout'u ham bayt olarak da topla (NUL ayraçlı çıktılar için)
    var collectRawStdout = false
    /// Satırları sonuçta da biriktir (uzun akışlarda kapatılır)
    var keepLines = true
}

struct MoleRunResult {
    var pid: pid_t
    /// Normal çıkışta çıkış kodu; sinyalle ölümde 128 + sinyal
    var exitCode: Int32
    var stdoutLines: [String]
    var stderrLines: [String]
    var rawStdout: Data
    var timedOut: Bool
    var cancelled: Bool
    var duration: TimeInterval
    var stderrTail: String { stderrLines.suffix(5).joined(separator: "\n") }
}

/// Çalışan bir sürecin tutamacı
final class MoleRunHandle: @unchecked Sendable {
    let pid: pid_t
    fileprivate let lock = NSLock()
    fileprivate var stopReason: StopReason? = nil
    fileprivate var writeFD: Int32 = -1

    enum StopReason { case cancelled, timedOut }

    fileprivate init(pid: pid_t) { self.pid = pid }

    /// İptal: SIGINT → SIGTERM → SIGKILL basamakları G/Ç iş parçacığında işler
    func cancel() { requestStop(.cancelled) }

    fileprivate func requestStop(_ r: StopReason) {
        lock.lock(); if stopReason == nil { stopReason = r }; lock.unlock()
    }

    fileprivate var currentStop: StopReason? { lock.lock(); defer { lock.unlock() }; return stopReason }

    /// Sözde terminale tuş gönder (yalnız PTY kipi)
    @discardableResult
    func send(_ text: String) -> Bool {
        lock.lock(); let fd = writeFD; lock.unlock()
        guard fd >= 0 else { return false }
        let bytes = Array(text.utf8)
        return bytes.withUnsafeBufferPointer { write(fd, $0.baseAddress, $0.count) } == bytes.count
    }
}

final class MoleRunner: @unchecked Sendable {
    let environment: MoleEnvironment

    init(environment: MoleEnvironment) { self.environment = environment }

    var isAvailable: Bool { environment.isAvailable }

    // MARK: Başlat

    /// Süreci başlatır. `onLine` ve `onPartial` arka plan iş parçacığından çağrılır.
    /// `onPartial`: PTY kipinde satır sonu gelmemiş metin (onay istemleri satır sonu basmaz).
    func start(_ inv: MoleInvocation,
               onLine: ((MoleOutputLine) -> Void)? = nil,
               onPartial: ((String, MoleRunHandle) -> Void)? = nil,
               completion: @escaping (MoleRunResult) -> Void) throws -> MoleRunHandle {
        if geteuid() == 0 { throw MoleError.runningAsRoot }

        // Her çalıştırmaya ayrı geçici klasör (Mole kendi kayıt dosyalarını bırakabilir)
        let fm = FileManager.default
        try? fm.createDirectory(at: environment.tmpRoot, withIntermediateDirectories: true,
                                attributes: [.posixPermissions: 0o700])
        let runTmp = environment.tmpRoot.appendingPathComponent("run-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try? fm.createDirectory(at: runTmp, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])

        var env = environment.childEnvironment(tmpDir: runTmp.path, pty: inv.usePTY, overrides: inv.environmentOverrides)
        env["PWD"] = environment.home

        // Tanımlayıcılar
        var outRead: Int32 = -1, outWrite: Int32 = -1
        var errRead: Int32 = -1, errWrite: Int32 = -1
        var inRead: Int32 = -1, inWrite: Int32 = -1
        var ptyMaster: Int32 = -1, ptySlave: Int32 = -1
        func closeAll() {
            for fd in [outRead, outWrite, errRead, errWrite, inRead, inWrite, ptyMaster, ptySlave] where fd >= 0 { close(fd) }
        }
        var p = [Int32](repeating: -1, count: 2)
        guard pipe(&p) == 0 else { throw MoleError.launchFailed(errno: errno) }
        errRead = p[0]; errWrite = p[1]
        if inv.usePTY {
            var ws = winsize(ws_row: 40, ws_col: 160, ws_xpixel: 0, ws_ypixel: 0)
            guard openpty(&ptyMaster, &ptySlave, nil, nil, &ws) == 0 else { closeAll(); throw MoleError.launchFailed(errno: errno) }
            // Yankı kapalı: gönderdiğimiz tuşlar çıktıya geri dönmesin (yoksa "ilerleme" sanılır)
            var tio = termios()
            if tcgetattr(ptySlave, &tio) == 0 {
                tio.c_lflag &= ~tcflag_t(ECHO | ECHONL)
                _ = tcsetattr(ptySlave, TCSANOW, &tio)
            }
        } else {
            guard pipe(&p) == 0 else { closeAll(); throw MoleError.launchFailed(errno: errno) }
            outRead = p[0]; outWrite = p[1]
            if inv.stdinData != nil {
                guard pipe(&p) == 0 else { closeAll(); throw MoleError.launchFailed(errno: errno) }
                inRead = p[0]; inWrite = p[1]
                _ = fcntl(inWrite, F_SETNOSIGPIPE, 1)
            }
        }

        var fa: posix_spawn_file_actions_t? = nil
        var attr: posix_spawnattr_t? = nil
        posix_spawn_file_actions_init(&fa)
        posix_spawnattr_init(&attr)
        defer { posix_spawn_file_actions_destroy(&fa); posix_spawnattr_destroy(&attr) }

        if inv.usePTY {
            posix_spawn_file_actions_adddup2(&fa, ptySlave, 0)
            posix_spawn_file_actions_adddup2(&fa, ptySlave, 1)
        } else {
            if inRead >= 0 { posix_spawn_file_actions_adddup2(&fa, inRead, 0) }
            else { posix_spawn_file_actions_addopen(&fa, 0, "/dev/null", O_RDONLY, 0) }
            posix_spawn_file_actions_adddup2(&fa, outWrite, 1)
        }
        posix_spawn_file_actions_adddup2(&fa, errWrite, 2)
        posix_spawn_file_actions_addchdir_np(&fa, environment.home)

        var allSignals = sigset_t(); sigfillset(&allSignals)
        var noSignals = sigset_t(); sigemptyset(&noSignals)
        posix_spawnattr_setsigdefault(&attr, &allSignals)
        posix_spawnattr_setsigmask(&attr, &noSignals)
        let flags = Int32(POSIX_SPAWN_SETSID) | Int32(POSIX_SPAWN_CLOEXEC_DEFAULT) |
            Int32(POSIX_SPAWN_SETSIGDEF) | Int32(POSIX_SPAWN_SETSIGMASK)
        posix_spawnattr_setflags(&attr, Int16(truncatingIfNeeded: flags))

        let argv = [inv.executable] + inv.arguments
        let envp = env.map { "\($0.key)=\($0.value)" }
        var cArgs: [UnsafeMutablePointer<CChar>?] = argv.map { strdup($0) } + [nil]
        var cEnv: [UnsafeMutablePointer<CChar>?] = envp.map { strdup($0) } + [nil]
        defer { cArgs.forEach { free($0) }; cEnv.forEach { free($0) } }

        var pid: pid_t = 0
        let rc = posix_spawn(&pid, inv.executable, &fa, &attr, &cArgs, &cEnv)
        // Çocuğun uçlarını kapat
        for fd in [outWrite, errWrite, inRead, ptySlave] where fd >= 0 { close(fd) }
        outWrite = -1; errWrite = -1; inRead = -1; ptySlave = -1
        if rc != 0 {
            closeAll()
            try? fm.removeItem(at: runTmp)
            throw MoleError.launchFailed(errno: rc)
        }

        let handle = MoleRunHandle(pid: pid)
        if inv.usePTY { handle.writeFD = ptyMaster }

        // stdin verisi ayrı kuyrukta yazılır (çocuk çıktı yazarken tıkanmasın)
        if inWrite >= 0, let data = inv.stdinData {
            let fd = inWrite
            DispatchQueue.global(qos: .utility).async {
                data.withUnsafeBytes { buf in
                    var off = 0
                    while off < buf.count {
                        let n = write(fd, buf.baseAddress!.advanced(by: off), buf.count - off)
                        if n > 0 { off += n } else if n < 0 && errno == EINTR { continue } else { break }
                    }
                }
                close(fd)
            }
        }

        let readFDs: [(Int32, MoleStream)] = inv.usePTY ? [(ptyMaster, .stdout), (errRead, .stderr)]
                                                       : [(outRead, .stdout), (errRead, .stderr)]
        let started = Date()
        let thread = Thread { [runTmp] in
            let result = MoleRunner.ioLoop(handle: handle, inv: inv, fds: readFDs, started: started,
                                           onLine: onLine, onPartial: onPartial)
            handle.lock.lock(); handle.writeFD = -1; handle.lock.unlock()
            for (fd, _) in readFDs { close(fd) }
            try? FileManager.default.removeItem(at: runTmp)
            completion(result)
        }
        thread.name = "MoleRunner.io"
        thread.qualityOfService = .utility
        thread.start()
        return handle
    }

    /// async biçimi: Task iptali süreci de iptal eder. `onHandle` tutamacı hemen verir.
    func run(_ inv: MoleInvocation,
             onLine: ((MoleOutputLine) -> Void)? = nil,
             onPartial: ((String, MoleRunHandle) -> Void)? = nil,
             onHandle: ((MoleRunHandle) -> Void)? = nil) async throws -> MoleRunResult {
        let box = HandleBox()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<MoleRunResult, Error>) in
                do {
                    let h = try start(inv, onLine: onLine, onPartial: onPartial) { cont.resume(returning: $0) }
                    box.set(h)
                    onHandle?(h)
                } catch {
                    cont.resume(throwing: error)
                }
            }
        } onCancel: {
            box.cancel()
        }
    }

    private final class HandleBox: @unchecked Sendable {
        private let lock = NSLock()
        private var handle: MoleRunHandle?
        private var cancelled = false
        func set(_ h: MoleRunHandle) {
            lock.lock(); handle = h; let c = cancelled; lock.unlock()
            if c { h.cancel() }
        }
        func cancel() {
            lock.lock(); cancelled = true; let h = handle; lock.unlock()
            h?.cancel()
        }
    }

    // MARK: G/Ç döngüsü

    private final class LineBuffer {
        var bytes: [UInt8] = []
        func feed(_ chunk: UnsafeBufferPointer<UInt8>, emit: (String) -> Void) {
            for b in chunk {
                if b == 0x0A {
                    emit(String(decoding: bytes, as: UTF8.self)); bytes.removeAll(keepingCapacity: true)
                } else {
                    bytes.append(b)
                }
            }
        }
        var partial: String { String(decoding: bytes, as: UTF8.self) }
    }

    private static func ioLoop(handle: MoleRunHandle, inv: MoleInvocation, fds: [(Int32, MoleStream)], started: Date,
                               onLine: ((MoleOutputLine) -> Void)?, onPartial: ((String, MoleRunHandle) -> Void)?) -> MoleRunResult {
        let pid = handle.pid
        for (fd, _) in fds { _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK) }
        var open = fds.map { _ in true }
        let buffers = fds.map { _ in LineBuffer() }
        var outLines: [String] = [], errLines: [String] = []
        var raw = Data()
        var exited = false
        var exitStatus: Int32 = 0
        var exitTime = Date.distantFuture
        let deadline = started.addingTimeInterval(inv.timeout)
        var timedOut = false
        var stopStage = 0          // 0 yok, 1 INT, 2 TERM, 3 KILL
        var stageTime = Date.distantPast
        var chunk = [UInt8](repeating: 0, count: 65536)

        func emit(_ s: String, _ stream: MoleStream) {
            var line = s
            if line.hasSuffix("\r") { line.removeLast() }
            let clean = MoleParsers.stripANSI(line)
            if inv.keepLines { if stream == .stdout { outLines.append(clean) } else { errLines.append(clean) } }
            onLine?(MoleOutputLine(stream: stream, text: clean))
        }

        while true {
            var pfds = [pollfd]()
            var map = [Int]()
            for (i, (fd, _)) in fds.enumerated() where open[i] {
                pfds.append(pollfd(fd: fd, events: Int16(POLLIN), revents: 0)); map.append(i)
            }
            let n = pfds.isEmpty ? { usleep(50_000); return Int32(0) }() : poll(&pfds, nfds_t(pfds.count), 100)
            if n > 0 {
                for (k, pf) in pfds.enumerated() where pf.revents != 0 {
                    let i = map[k]
                    let (fd, stream) = fds[i]
                    let r = chunk.withUnsafeMutableBytes { read(fd, $0.baseAddress, $0.count) }
                    if r > 0 {
                        chunk.withUnsafeBufferPointer { buf in
                            let slice = UnsafeBufferPointer(rebasing: buf[0..<r])
                            if stream == .stdout && inv.collectRawStdout { raw.append(contentsOf: slice) }
                            buffers[i].feed(slice) { emit($0, stream) }
                        }
                        if stream == .stdout, let onPartial, !buffers[i].bytes.isEmpty {
                            onPartial(MoleParsers.stripANSI(buffers[i].partial), handle)
                        }
                    } else if r == 0 || (errno != EAGAIN && errno != EINTR) {
                        open[i] = false   // EOF; PTY'de çocuk kapanınca EIO
                    }
                }
            }

            if !exited {
                var st: Int32 = 0
                let w = waitpid(pid, &st, WNOHANG)
                if w == pid || (w < 0 && errno == ECHILD) {
                    exited = true; exitStatus = st; exitTime = Date()
                }
            }

            let now = Date()
            // Zaman aşımı / iptal basamakları
            if handle.currentStop == nil && now > deadline && !exited {
                timedOut = true
                handle.requestStop(.timedOut)
            }
            if handle.currentStop != nil {
                if stopStage == 0 {
                    if !exited { kill(-pid, SIGINT) }
                    stopStage = 1; stageTime = now
                } else if stopStage == 1 && (now.timeIntervalSince(stageTime) > 3 || exited) {
                    signalTree(leader: pid, SIGTERM)
                    stopStage = 2; stageTime = now
                } else if stopStage == 2 && now.timeIntervalSince(stageTime) > 2 {
                    signalTree(leader: pid, SIGKILL)
                    stopStage = 3; stageTime = now
                }
            }

            if exited {
                let allClosed = !open.contains(true)
                // Çocuk çıktıktan sonra torunlar boruyu açık tutabilir: en çok 1.5 sn daha oku
                if allClosed || now.timeIntervalSince(exitTime) > 1.5 {
                    if handle.currentStop != nil && stopStage < 3 {
                        signalTree(leader: pid, SIGTERM)
                        usleep(150_000)
                        signalTree(leader: pid, SIGKILL)
                    }
                    break
                }
            }
        }
        // Yarım kalan son satırlar
        for (i, (_, stream)) in fds.enumerated() where !buffers[i].bytes.isEmpty {
            emit(buffers[i].partial, stream)
        }
        let code: Int32
        if exitStatus & 0x7f == 0 { code = (exitStatus >> 8) & 0xff } else { code = 128 + (exitStatus & 0x7f) }
        let stop = handle.currentStop
        return MoleRunResult(pid: pid, exitCode: code, stdoutLines: outLines, stderrLines: errLines, rawStdout: raw,
                             timedOut: timedOut || stop == .timedOut, cancelled: stop == .cancelled,
                             duration: Date().timeIntervalSince(started))
    }

    // MARK: Süreç ağacı

    /// Liderin oturumundaki ve soy ağacındaki (lider hariç değil) bütün süreçler
    static func relatedProcesses(leader: pid_t) -> [pid_t] {
        let table = processTable()
        var set: Set<pid_t> = []
        for (p, _) in table where p > 1 && getsid(p) == leader { set.insert(p) }
        var changed = true
        var tree: Set<pid_t> = [leader]
        while changed {
            changed = false
            for (p, pp) in table where tree.contains(pp) && !tree.contains(p) { tree.insert(p); changed = true }
        }
        set.formUnion(tree)
        set.remove(getpid())
        return set.filter { $0 > 1 }.sorted()
    }

    static func signalTree(leader: pid_t, _ sig: Int32) {
        kill(-leader, sig)
        for p in relatedProcesses(leader: leader) {
            let g = getpgid(p)
            if g > 1 && g != getpgrp() { kill(-g, sig) }
            kill(p, sig)
        }
    }

    static func processTable() -> [(pid: pid_t, ppid: pid_t)] {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        var size = 0
        guard sysctl(&mib, 4, nil, &size, nil, 0) == 0, size > 0 else { return [] }
        let stride = MemoryLayout<kinfo_proc>.stride
        var count = size / stride + 32
        var procs = [kinfo_proc](repeating: kinfo_proc(), count: count)
        size = count * stride
        guard sysctl(&mib, 4, &procs, &size, nil, 0) == 0 else { return [] }
        count = size / stride
        return procs.prefix(count).map { ($0.kp_proc.p_pid, $0.kp_eproc.e_ppid) }
    }
}
