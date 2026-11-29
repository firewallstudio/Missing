import Foundation

// MARK: - Mole köprüsü · ayrıştırıcılar
//
// Hepsi saf işlev: metin / veri alır, model döndürür; diske, sürece dokunmaz
// (yolların diskte doğrulanması MoleService'te). Mole 1.75.0'ın çıktısına göre
// yazıldı; MoleService.expectedMoleVersion değişirse hepsi yeniden gözden geçirilmeli.
// Tanınmayan satırlar hata sayılmaz, `unparsed` içinde tanı için toplanır.
//
// İnsan için yazılmış metne dayanan yerler (kırılgan) her işlevin başında yazılı.

enum MoleParsers {

    // MARK: Genel

    /// ANSI kaçışlarını (CSI, OSC, tek karakterli ESC) ve TAB dışındaki kontrol
    /// karakterlerini atar. Satır içindeki \r: terminaldeki gibi son \r'den sonrası kalır.
    static func stripANSI(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        var it = s.unicodeScalars.makeIterator()
        var pending: Unicode.Scalar? = nil
        func next() -> Unicode.Scalar? {
            if let p = pending { pending = nil; return p }
            return it.next()
        }
        while let c = next() {
            if c == "\u{1B}" {
                guard let k = next() else { break }
                if k == "[" {                       // CSI: parametreler, sonra @-~ arası son bayt
                    while let x = next() { if (0x40...0x7E).contains(x.value) { break } }
                } else if k == "]" || k == "P" || k == "_" || k == "^" {   // OSC / DCS / APC / PM: BEL ya da ESC \ ile biter
                    while let x = next() {
                        if x == "\u{07}" { break }
                        if x == "\u{1B}" { if let y = next(), y != "\\" { pending = y }; break }
                    }
                } else if k == "(" || k == ")" {    // karakter kümesi seçimi: bir bayt daha
                    _ = next()
                }
                // diğer iki baytlık kaçışlar (ESC 7, ESC 8, ESC =, ...) atlanır
                continue
            }
            if c == "\r" {
                // satır içi \r: önceki metni sil (terminal davranışı); satır sonundaki \r yalnız atılır
                if let n = next() {
                    pending = n
                    out.removeAll()
                }
                continue
            }
            if c.value < 0x20 && c != "\t" { continue }
            if c.value == 0x7F { continue }
            out.append(c)
        }
        return String(out)
    }

    /// "Mole version 1.75.0" → "1.75.0"
    static func parseVersion(_ text: String) -> String? {
        for line in text.split(whereSeparator: \.isNewline) {
            let l = stripANSI(String(line)).trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("Mole version ") {
                let v = l.dropFirst("Mole version ".count).split(separator: " ").first.map(String.init)
                if let v, !v.isEmpty { return v }
            }
        }
        return nil
    }

    private static let sizeRegex = try! NSRegularExpression(pattern: #"^(\d+(?:\.\d+)?)\s*(B|KB|MB|GB|TB)$"#)

    /// Mole'un bytes_to_human çıktısı ("1.2MB", "422KB", "3.44GB") → yaklaşık bayt.
    /// Mole ondalık birim kullanır (lib/core/base.sh bytes_to_human: 1 KB = 1000 B).
    static func parseHumanSize(_ text: String) -> Int64? {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard let m = sizeRegex.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
              let nr = Range(m.range(at: 1), in: t), let ur = Range(m.range(at: 2), in: t),
              let value = Double(t[nr]) else { return nil }
        let mult: Double
        switch t[ur] {
        case "B": mult = 1
        case "KB": mult = 1e3
        case "MB": mult = 1e6
        case "GB": mult = 1e9
        default: mult = 1e12
        }
        return Int64((value * mult).rounded())
    }

    /// "~/x" → "<home>/x", "~" → home, mutlak yol aynen. Kısaltılmış ("…") ya da göreli metin → nil.
    /// Mole'un mole_tilde_path'i yalnız yol sınırında HOME'u ~ yapar; tersi kesindir.
    static func expandTilde(_ display: String, home: String) -> String? {
        if display.contains("…") || display.contains("...") { return nil }
        let h = home.hasSuffix("/") && home.count > 1 ? String(home.dropLast()) : home
        if display == "~" { return h }
        if display.hasPrefix("~/") { return h + String(display.dropFirst(1)) }
        if display.hasPrefix("/") { return display }
        return nil
    }

    // MARK: Temizle · clean-list.txt
    //
    // Biçim (bin/clean.sh render_clean_preview_from_ledger):
    //   === <Bölüm> ===
    //   <mutlak yol>  # <boyut>[, N items][, counted under <yol>]
    //   <mutlak yol>  # size unknown[...]
    //   # Potential cleanup: 8.7MB · # Items: 8 · # Categories: 3
    // Yolda satır sonu varsa satır bölünür; o parçalar `unparsed`e düşer (seçilemez).

    private static let cleanRowRegex = try! NSRegularExpression(
        pattern: #"^(/.*?)  # (size unknown|\d+(?:\.\d+)?(?:B|KB|MB|GB|TB))(?:, (\d+) items)?(?:, counted under (/.*))?$"#)

    struct CleanListResult {
        var sections: [String]
        var rows: [(section: String, path: String, sizeText: String?, count: Int, coveredBy: String?)]
        var potentialCleanupText: String?
        var itemCount: Int?
        var unparsed: [String]
    }

    static func parseCleanList(_ text: String) -> CleanListResult {
        var r = CleanListResult(sections: [], rows: [], potentialCleanupText: nil, itemCount: nil, unparsed: [])
        var section = "Uncategorized"
        for raw in text.components(separatedBy: "\n") {
            let line = raw.hasSuffix("\r") ? String(raw.dropLast()) : raw
            if line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            if line.hasPrefix("#") {
                if line.hasPrefix("# Potential cleanup: ") {
                    r.potentialCleanupText = String(line.dropFirst("# Potential cleanup: ".count))
                } else if line.hasPrefix("# Items: ") {
                    r.itemCount = Int(line.dropFirst("# Items: ".count).trimmingCharacters(in: .whitespaces))
                }
                continue
            }
            if line.hasPrefix("=== ") && line.hasSuffix(" ===") && line.count > 8 {
                section = String(line.dropFirst(4).dropLast(4))
                if !r.sections.contains(section) { r.sections.append(section) }
                continue
            }
            let ns = NSRange(line.startIndex..., in: line)
            guard let m = cleanRowRegex.firstMatch(in: line, range: ns),
                  let pr = Range(m.range(at: 1), in: line), let sr = Range(m.range(at: 2), in: line) else {
                r.unparsed.append(line); continue
            }
            let sizeText = String(line[sr])
            let count = Range(m.range(at: 3), in: line).flatMap { Int(line[$0]) } ?? 1
            let covered = Range(m.range(at: 4), in: line).map { String(line[$0]) }
            if !r.sections.contains(section) { r.sections.append(section) }
            r.rows.append((section, String(line[pr]), sizeText == "size unknown" ? nil : sizeText, count, covered))
        }
        return r
    }

    // MARK: Temizle · ekran çıktısı (clean --dry-run, borulu)
    //
    // İnsan metni (kırılgan). Dayanılan satırlar (bin/clean.sh, lib/core/base.sh):
    //   "➤ <Bölüm>"                       bölüm başlığı
    //   "  ○ <Etiket> · <ayrıntı> dry"     yolları clean-list.txt'de olan satır
    //   "  ○ <Etiket> · would <fiil>..."   araç komutu (pip/brew/docker...) ya da "Trash · would empty"
    //   "  ✓ Nothing to clean"             boş bölüm
    //   "  ⊙ ...", "  ◎ ...", "  • ..."    inceleme / uyarı / bilgi
    //   "◎ System caches need sudo, ..."  ya da "  • System-level cleanup skipped, requires sudo"
    //   "Potential space: 3.6MB · 7 items", "Skipped in this preview · Chrome, ..."

    struct CleanOutputResult {
        var sections: [String]
        var rows: [MoleCleanScreenRow]
        var needsAdmin: [String]
        var skippedRunningApps: [String]
        var potentialSpaceText: String?
        var unparsed: [String]
    }

    /// Tek satırı yorumlar (akış sırasında ilerleme için de kullanılır)
    enum CleanLine {
        case section(String)
        case row(MoleCleanScreenRow)
        case needsAdmin(String)
        case skippedRunning([String])
        case potentialSpace(String)
        case ignored
        case unknown
    }

    static func classifyCleanLine(_ rawLine: String, currentSection: String) -> CleanLine {
        let line = stripANSI(rawLine)
        let t = line.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return .ignored }
        if t.hasPrefix("➤ ") { return .section(String(t.dropFirst(2)).trimmingCharacters(in: .whitespaces)) }
        if t.hasPrefix("◎ System caches need sudo") || t.contains("System-level cleanup skipped, requires sudo") {
            return .needsAdmin("System caches")
        }
        if t.hasPrefix("Potential space: ") {
            let v = t.dropFirst("Potential space: ".count)
            return .potentialSpace(v.components(separatedBy: " · ").first ?? String(v))
        }
        if t.hasPrefix("Skipped in this preview · ") {
            let v = t.dropFirst("Skipped in this preview · ".count)
            return .skippedRunning(v.components(separatedBy: ", ").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
        }
        let ignoredPrefixes = ["Clean Your Mac", "Dry Run Mode", "Dry run complete", "Detailed file list:", "====",
                               "⚙ ", "Running in non-interactive mode", "Clean complete", "Removed: ", "Free space",
                               "Space freed", "Run without", "✓ Nothing to clean", "• System-level cleanup enabled",
                               "Whitelist:", "Mole "]
        if ignoredPrefixes.contains(where: { t.hasPrefix($0) }) { return .ignored }
        guard let first = t.unicodeScalars.first else { return .unknown }
        let symbol = String(first)
        let body = String(t.dropFirst(symbol.count)).trimmingCharacters(in: .whitespaces)
        switch symbol {
        case "○", "✓":
            let parts = body.components(separatedBy: " · ")
            let label = parts.first ?? body
            let detail = parts.dropFirst().joined(separator: " · ")
            let kind: MoleCleanScreenRow.Kind
            if detail.hasPrefix("would empty") || label == "Trash" { kind = .emptiesTrash }
            else if detail.hasPrefix("would ") { kind = .toolCommand }
            else { kind = .sizedPreview }
            return .row(MoleCleanScreenRow(section: currentSection, kind: kind, label: label, detail: detail))
        case "⊙":
            let parts = body.components(separatedBy: " · ")
            return .row(MoleCleanScreenRow(section: currentSection, kind: .reviewOnly, label: parts.first ?? body,
                                           detail: parts.dropFirst().joined(separator: " · ")))
        case "◎", "☻":
            return .row(MoleCleanScreenRow(section: currentSection, kind: .warning, label: body, detail: ""))
        case "•", "↳":
            return .row(MoleCleanScreenRow(section: currentSection, kind: .info, label: body, detail: ""))
        default:
            return .unknown
        }
    }

    static func parseCleanOutput(_ lines: [String]) -> CleanOutputResult {
        var r = CleanOutputResult(sections: [], rows: [], needsAdmin: [], skippedRunningApps: [], potentialSpaceText: nil, unparsed: [])
        var section = ""
        for raw in lines {
            switch classifyCleanLine(raw, currentSection: section) {
            case .section(let s): section = s; r.sections.append(s)
            case .row(let row): r.rows.append(row)
            case .needsAdmin(let s): if !r.needsAdmin.contains(s) { r.needsAdmin.append(s) }
            case .skippedRunning(let apps): r.skippedRunningApps += apps
            case .potentialSpace(let s): r.potentialSpaceText = s
            case .ignored: break
            case .unknown: r.unparsed.append(stripANSI(raw))
            }
        }
        return r
    }

    // MARK: Proje artıkları · purge --dry-run (borulu)
    //
    // İnsan metni (kırılgan). lib/clean/project.sh:
    //   "✓ [DRY RUN] <~ kısaltmalı yol>, <boyut|unknown>"     (bulut eşitlemeli olanlarda yolun önünde "[cloud] ")
    //   "Would free approximately: 2.5MB | Items: 1 | Free: ..."
    //   "◎ Skipped ..." / "◎ Could not ..." uyarıları
    // Yol, mole_tilde_path ile yalnız HOME → ~ çevrilerek yazılır; kısaltılmaz.
    // Ama `echo -e` ile basıldığından ters bölü içeren yollar bozulabilir: yol diskte doğrulanmadan seçilemez.

    private static let purgeRowRegex = try! NSRegularExpression(
        pattern: #"^✓ \[DRY RUN\] (.+), (unknown|\d+(?:\.\d+)?(?:B|KB|MB|GB|TB))$"#)

    struct PurgeOutputResult {
        var rows: [(displayPath: String, candidatePath: String?, sizeText: String?, cloud: Bool)]
        var totalText: String?
        var itemCount: Int?
        var notes: [String]
        var unparsed: [String]
    }

    static func parsePurgeOutput(_ lines: [String], home: String) -> PurgeOutputResult {
        var r = PurgeOutputResult(rows: [], totalText: nil, itemCount: nil, notes: [], unparsed: [])
        for raw in lines {
            let t = stripANSI(raw).trimmingCharacters(in: .whitespaces)
            if t.isEmpty { continue }
            let ns = NSRange(t.startIndex..., in: t)
            if let m = purgeRowRegex.firstMatch(in: t, range: ns),
               let pr = Range(m.range(at: 1), in: t), let sr = Range(m.range(at: 2), in: t) {
                var display = String(t[pr])
                var cloud = false
                if display.hasPrefix("[cloud] ") { cloud = true; display = String(display.dropFirst("[cloud] ".count)) }
                let size = String(t[sr])
                r.rows.append((display, expandTilde(display, home: home), size == "unknown" ? nil : size, cloud))
                continue
            }
            if t.hasPrefix("Would free approximately: ") {
                let parts = t.dropFirst("Would free approximately: ".count).components(separatedBy: " | ")
                r.totalText = parts.first
                if let items = parts.first(where: { $0.hasPrefix("Items: ") }) {
                    r.itemCount = Int(items.dropFirst("Items: ".count))
                }
                continue
            }
            if t.hasPrefix("◎ ") || t.hasPrefix("No items selected") || t.hasPrefix("Use 'mo purge") {
                r.notes.append(t); continue
            }
            let ignored = ["○ DRY RUN MODE", "Purge Project Artifacts", "====", "Dry run complete", "Found ", "First run:",
                           "━━━", "Debug session log", "[DEBUG]"]
            if ignored.contains(where: { t.hasPrefix($0) }) { continue }
            r.unparsed.append(t)
        }
        return r
    }

    /// lib/clean/purge_shared.sh içindeki MOLE_PURGE_TARGETS=( ... ) bloğundan artık adları
    static func parsePurgeTargets(_ shellText: String) -> [String] {
        guard let start = shellText.range(of: "MOLE_PURGE_TARGETS=(") else { return [] }
        let rest = shellText[start.upperBound...]
        guard let end = rest.range(of: "\n)") else { return [] }
        var names: [String] = []
        for line in rest[..<end.lowerBound].split(separator: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("\"") else { continue }
            let afterQuote = t.dropFirst()
            if let q = afterQuote.firstIndex(of: "\"") { names.append(String(afterQuote[..<q])) }
        }
        return names
    }

    // MARK: Kaldırma · uninstall --list (JSON)

    static func parseInstalledApps(_ data: Data) throws -> [MoleInstalledApp] {
        struct Row: Decodable {
            var name, bundle_id, source, uninstall_name, path, size: String?
        }
        // Mole JSON'u elle basıyor; başta/sonda başka metin olursa diziyi ayıkla
        var slice = data
        if let open = data.firstIndex(of: UInt8(ascii: "[")), let close = data.lastIndex(of: UInt8(ascii: "]")), open < close {
            slice = data[open...close]
        }
        let rows: [Row]
        do { rows = try JSONDecoder().decode([Row].self, from: slice) }
        catch { throw MoleError.invalidOutput("uninstall --list JSON: \(error)") }
        return rows.compactMap { r in
            guard let path = r.path, !path.isEmpty, let name = r.name else { return nil }
            let sizeText = (r.size == nil || r.size == "--" || r.size == "") ? nil : r.size
            return MoleInstalledApp(name: name, bundleID: r.bundle_id ?? "", source: r.source ?? "App",
                                    uninstallName: r.uninstall_name ?? name, path: path,
                                    sizeText: sizeText, approximateBytes: sizeText.flatMap(parseHumanSize))
        }
    }

    // MARK: Kaldırma · uninstall --dry-run <ad> (borulu)
    //
    // İnsan metni (kırılgan). lib/uninstall/batch.sh _batch_preview_and_confirm:
    //   "◎ Matched N app(s):"  ·  "Files to be removed:"
    //   "◎ <Ad>[ [Brew]] · <boyut>"           uygulama başlığı
    //   "  ✓ <yol>[ · <boyut>]"               ilk satır uygulama paketi, sonrakiler artıklar
    //   "  ◎ System: <yol>"  "  ◎ Review only: <yol>"   silinmeyen satırlar
    //   "Personal data to remove[:...]" / "Personal data kept[:...]" ardından "  ✓ <yol>" / "  ⊙ <yol>"
    //   "◎ <Ad> requires the official <X> uninstaller" / "... cannot be removed safely by Mole ..."
    //   "No matching applications found."
    // Yollar mole_tilde_path ile ~ kısaltmalı; kesilmez.

    struct UninstallPlanResult {
        var matchedCount: Int?
        var rows: [MoleUninstallPlan.Row]
        var warnings: [String]
        var isBrewCask: Bool
        var blocked: Bool
        var noMatch: Bool
        var unparsed: [String]
    }

    private static let trailingSizeRegex = try! NSRegularExpression(pattern: #"^(.*) · (\d+(?:\.\d+)?(?:B|KB|MB|GB|TB))$"#)

    static func splitPathAndSize(_ s: String) -> (path: String, size: String?) {
        let ns = NSRange(s.startIndex..., in: s)
        if let m = trailingSizeRegex.firstMatch(in: s, range: ns),
           let pr = Range(m.range(at: 1), in: s), let sr = Range(m.range(at: 2), in: s) {
            return (String(s[pr]), String(s[sr]))
        }
        return (s, nil)
    }

    static func parseUninstallPlan(_ lines: [String], home: String) -> UninstallPlanResult {
        var r = UninstallPlanResult(matchedCount: nil, rows: [], warnings: [], isBrewCask: false, blocked: false, noMatch: false, unparsed: [])
        enum Block { case none, files, personalRemove, personalKeep }
        var block = Block.none
        var expectAppRow = false
        for raw in lines {
            let line = stripANSI(raw)
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { continue }
            let indented = line.hasPrefix("  ")
            if t.hasPrefix("◎ Matched ") {
                let digits = t.dropFirst("◎ Matched ".count).prefix { $0.isNumber }
                r.matchedCount = Int(digits); continue
            }
            if t == "No matching applications found." { r.noMatch = true; continue }
            if t.hasPrefix("Files to be removed") { block = .files; continue }
            if t.hasPrefix("Personal data to remove") { block = .personalRemove; continue }
            if t.hasPrefix("Personal data kept") { block = .personalKeep; continue }
            if t.hasPrefix("○ DRY RUN MODE") || t.hasPrefix("Dry run complete") || t.hasPrefix("Uninstall confirmation") ||
                t.hasPrefix("Run mo uninstall") || t.hasPrefix("➤ Remove ") { continue }
            if !indented, let f = t.first, f.isNumber, t.contains(". ") { continue }  // "1. Barrier  59.9MB  |  Last: 8m ago"
            if t.contains("requires the official") || t.contains("cannot be removed safely") {
                r.blocked = true; r.warnings.append(t); continue
            }
            if t.hasPrefix("• Move it to Trash in Finder") { r.warnings.append(t); continue }
            if !indented && t.hasPrefix("◎ ") && block != .none {
                // uygulama başlığı
                if t.contains("[Brew]") { r.isBrewCask = true }
                expectAppRow = true
                block = .files
                continue
            }
            if indented {
                if t.hasPrefix("✓ ") {
                    let (disp, size) = splitPathAndSize(String(t.dropFirst(2)))
                    let kind: MoleUninstallPlan.Row.Kind
                    switch block {
                    case .personalRemove: kind = .personalDataRemoved
                    case .personalKeep: kind = .personalDataKept
                    default: kind = expectAppRow ? .app : .leftover
                    }
                    expectAppRow = false
                    r.rows.append(.init(kind: kind, displayPath: disp, path: expandTilde(disp, home: home), sizeText: size))
                    continue
                }
                if t.hasPrefix("◎ System: ") {
                    let (disp, size) = splitPathAndSize(String(t.dropFirst("◎ System: ".count)))
                    r.rows.append(.init(kind: .system, displayPath: disp, path: expandTilde(disp, home: home), sizeText: size)); continue
                }
                if t.hasPrefix("◎ Review only: ") {
                    let (disp, size) = splitPathAndSize(String(t.dropFirst("◎ Review only: ".count)))
                    r.rows.append(.init(kind: .reviewOnly, displayPath: disp, path: expandTilde(disp, home: home), sizeText: size)); continue
                }
                if t.hasPrefix("⊙ ") {
                    let disp = String(t.dropFirst(2))
                    r.rows.append(.init(kind: .personalDataKept, displayPath: disp, path: expandTilde(disp, home: home), sizeText: nil)); continue
                }
                if t.hasPrefix("◎ ") { r.warnings.append(String(t.dropFirst(2))); continue }
            }
            r.unparsed.append(t)
        }
        return r
    }

    /// Mole'un onay satırı: "➤ Remove 1 app, 59.9MB  Enter confirm, ESC cancel: " → 1
    static func confirmationAppCount(_ text: String) -> Int? {
        let t = stripANSI(text)
        guard let r = t.range(of: "Remove ") else { return nil }
        let digits = t[r.upperBound...].prefix { $0.isNumber }
        return Int(digits)
    }

    /// deletions.log (TSV): zaman, kip, KB, durum, yol
    static func parseDeletionsLog(_ text: String) -> [MoleUninstallFileResult] {
        text.split(separator: "\n", omittingEmptySubsequences: true).compactMap { line in
            let f = line.split(separator: "\t", maxSplits: 4, omittingEmptySubsequences: false)
            guard f.count == 5 else { return nil }
            return MoleUninstallFileResult(status: String(f[3]), mode: String(f[1]), sizeKB: Int64(f[2]), path: String(f[4]))
        }
    }

    // MARK: İyileştir
    //
    // lib/optimize/catalog.sh: _optimize_catalog_register <id> <işleyici> "<başlık>" "<beyaz liste adı>" "<açıklama>" true

    static func parseOptimizeCatalog(_ shellText: String) -> [MoleOptimizeCatalogTask] {
        var tasks: [MoleOptimizeCatalogTask] = []
        // Kayıt komutları ters bölü ile birden çok satıra bölünmüş; birleştir
        let joined = shellText.replacingOccurrences(of: "\\\n", with: " ")
        for line in joined.split(separator: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("_optimize_catalog_register ") else { continue }
            let fields = shellWords(String(t.dropFirst("_optimize_catalog_register ".count)))
            guard fields.count >= 5 else { continue }
            tasks.append(MoleOptimizeCatalogTask(id: fields[0], title: fields[2], whitelistName: fields[3], description: fields[4]))
        }
        return tasks
    }

    /// Basit kabuk sözcük bölme: çift / tek tırnak, boşluk
    static func shellWords(_ s: String) -> [String] {
        var words: [String] = []
        var cur = ""
        var inWord = false
        var quote: Character? = nil
        for ch in s {
            if let q = quote {
                if ch == q { quote = nil } else { cur.append(ch) }
            } else if ch == "\"" || ch == "'" {
                quote = ch; inWord = true
            } else if ch == " " || ch == "\t" {
                if inWord { words.append(cur); cur = ""; inWord = false }
            } else {
                cur.append(ch); inWord = true
            }
        }
        if inWord { words.append(cur) }
        return words
    }

    /// 1.75.0'da yönetici yetkisi isteyen iyileştirmeler (lib/optimize/tasks.sh: optimize_sudo_available / sudo).
    /// Kuru çalıştırma bunları "uygulanacak" gösterir; yetkisiz gerçek çalıştırmada atlanırlar.
    static let optimizeAdminTaskIDs: Set<String> = [
        "network_optimization", "network_stack_optimize", "disk_permissions_repair",
        "spotlight_index_optimize", "periodic_maintenance", "coreduet_cleanup",
    ]

    struct OptimizeOutputResult {
        var tasks: [MoleOptimizeTask]
        var appliedOrWouldApplyCount: Int?
        var outcomeCounts: [String: Int]
        var adminSkipped: Bool
        var unparsed: [String]
    }

    /// İnsan metni (kırılgan). Görev başına sonuç Mole'da makine okunur değil; ileti
    /// cümlelerinden çıkarılır (lib/optimize/tasks.sh'deki opt_msg / uyarı metinleri):
    ///   "➤ <Görev başlığı>" sonra "  ○|✓|◎|-|☻ <ileti>"
    ///   "Would apply N optimizations" / "Applied N optimizations..."
    ///   "12 unchanged | 2 skipped | 2 unavailable | 1 failed"
    /// Belirsiz cümleler (ör. "App saved states optimized") .unknown kalır.
    static func parseOptimizeOutput(_ lines: [String], catalog: [MoleOptimizeCatalogTask], dryRun: Bool,
                                    failedTaskIDs: Set<String> = []) -> OptimizeOutputResult {
        var r = OptimizeOutputResult(tasks: [], appliedOrWouldApplyCount: nil, outcomeCounts: [:], adminSkipped: false, unparsed: [])
        var current: MoleOptimizeTask? = nil
        var inSummary = false
        func flush() {
            if var c = current {
                c.state = optimizeState(for: c, dryRun: dryRun, failedTaskIDs: failedTaskIDs)
                r.tasks.append(c)
            }
            current = nil
        }
        let symbols: Set<String> = ["✓", "○", "◎", "-", "☻", "•", "↳"]
        for raw in lines {
            let line = stripANSI(raw)
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { continue }
            if t.hasPrefix("====") { flush(); inSummary = true; continue }
            if t.contains("admin access not granted") { r.adminSkipped = true; continue }
            if t.hasPrefix("➤ ") {
                flush()
                let title = String(t.dropFirst(2))
                let cat = catalog.first { $0.title == title }
                current = MoleOptimizeTask(id: cat?.id, title: title, description: cat?.description, state: .unknown, messages: [])
                continue
            }
            if inSummary || current == nil {
                if let n = leadingInt(after: "Would apply ", in: t) ?? leadingInt(after: "Applied ", in: t) {
                    r.appliedOrWouldApplyCount = n; continue
                }
                if t.contains(" | ") || t.hasSuffix(" unchanged") || t.hasSuffix(" failed") || t.hasSuffix(" skipped") {
                    var parsedAny = false
                    for part in t.components(separatedBy: " | ") {
                        let w = part.split(separator: " ", maxSplits: 1)
                        if w.count == 2, let n = Int(w[0]) { r.outcomeCounts[String(w[1])] = n; parsedAny = true }
                    }
                    if parsedAny { continue }
                }
                let ignored = ["Optimize", "○ DRY RUN MODE", "⚙ ", "Performance diagnosis", "Dry Run Complete", "Optimization Complete",
                               "Run without", "Review the warnings", "Optimization pass complete", "Missing dependency", "Install with"]
                if ignored.contains(where: { t.hasPrefix($0) }) { continue }
                if current == nil, let f = t.unicodeScalars.first, symbols.contains(String(f)) { continue }  // tanı satırları
                r.unparsed.append(t); continue
            }
            if let f = t.unicodeScalars.first, symbols.contains(String(f)) {
                let sym = String(f)
                current?.messages.append(.init(symbol: sym, text: String(t.dropFirst(sym.count)).trimmingCharacters(in: .whitespaces)))
            } else {
                // "Indexing will continue in background" gibi simgesiz satırlar
                current?.messages.append(.init(symbol: "", text: t))
            }
        }
        flush()
        return r
    }

    private static func leadingInt(after prefix: String, in t: String) -> Int? {
        guard t.hasPrefix(prefix) else { return nil }
        let digits = t.dropFirst(prefix.count).prefix { $0.isNumber }
        guard !digits.isEmpty, t.dropFirst(prefix.count + digits.count).hasPrefix(" optimization") else { return nil }
        return Int(digits)
    }

    static func optimizeState(for task: MoleOptimizeTask, dryRun: Bool, failedTaskIDs: Set<String>) -> MoleOptimizeTask.State {
        if let id = task.id, failedTaskIDs.contains(id) { return .failed }
        let msgs = task.messages
        func any(_ pred: (MoleOptimizeTask.Message) -> Bool) -> Bool { msgs.contains(where: pred) }
        func has(_ s: String) -> Bool { any { $0.text.lowercased().contains(s) } }
        if has("skipped (whitelisted)") { return .whitelisted }
        if has("admin access required") || has("requires sudo") { return .needsAdmin }
        if any({ $0.symbol == "◎" || $0.symbol == "☻" }) {
            if has("failed") || has("timed out") || has("could not") || has("incomplete") || has("not recognized") ||
                has("point at a missing") || has("database busy") { return .failed }
            if has("close these apps") { return .skipped }
            return .attention
        }
        if any({ $0.symbol == "-" }) || has("not available on this macos") || has("unavailable") { return .unavailable }
        if has("skipped") || has("indexing is disabled") { return .skipped }
        let ambiguous = ["app saved states optimized"]
        if msgs.count == 1, ambiguous.contains(msgs[0].text.lowercased()) { return .unknown }
        let unchangedMarkers = ["already", "valid", "not found", "healthy", "verified", "no legacy", "no login items",
                                "no databases", "no sustained", "nothing to"]
        if !msgs.isEmpty, msgs.allSatisfy({ m in unchangedMarkers.contains(where: { m.text.lowercased().contains($0) }) }) {
            return .unchanged
        }
        if msgs.isEmpty { return .unknown }
        let applied: MoleOptimizeTask.State = dryRun ? .wouldApply : .applied
        if dryRun, let id = task.id, optimizeAdminTaskIDs.contains(id) { return .needsAdmin }
        return applied
    }

    /// operations.log'dan bu sürecin (run=<zaman>-<pid>-...) TASK_FAILED görev kimlikleri
    static func failedOptimizeTasks(operationsLog: String, pid: Int32) -> [String] {
        var ids: [String] = []
        let marker = "-\(pid)-"
        for line in operationsLog.split(separator: "\n") {
            guard line.contains(" TASK_FAILED "), let runRange = line.range(of: " run=") else { continue }
            let runID = line[runRange.upperBound...].prefix { $0 != "]" }
            guard runID.contains(marker) else { continue }
            if let r = line.range(of: " TASK_FAILED ") {
                let id = line[r.upperBound...].prefix { $0 != " " }
                if !id.isEmpty { ids.append(String(id)) }
            }
        }
        return ids
    }

    // MARK: Ayar dosyaları

    enum ConfigKind {
        /// ~/.config/mole/whitelist: mutlak yol / ~ / $HOME desenleri; FINDER_METADATA belirteci korunur
        case cleanWhitelist
        /// ~/.config/mole/whitelist_optimize: görev kimlikleri (ve tanı yolu desenleri)
        case optimizeWhitelist
        /// ~/.config/mole/purge_paths: tarama klasörleri (~ olabilir)
        case purgePaths
    }

    static func parseConfig(_ text: String?, kind: ConfigKind) -> MoleConfigFile {
        guard let text else { return MoleConfigFile(lines: [], exists: false) }
        var lines: [MoleConfigFile.Line] = []
        var parts = text.components(separatedBy: "\n")
        if parts.last == "" { parts.removeLast() }
        for raw in parts {
            let t = raw.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { lines.append(.blank(raw)); continue }
            if t.hasPrefix("#") { lines.append(.comment(raw)); continue }
            switch kind {
            case .cleanWhitelist, .purgePaths:
                if t.hasPrefix("/") || t.hasPrefix("~") || t.hasPrefix("$HOME") || t.hasPrefix("${HOME}") {
                    lines.append(.entry(t))
                } else {
                    lines.append(.preserved(raw))
                }
            case .optimizeWhitelist:
                lines.append(.entry(t))
            }
        }
        return MoleConfigFile(lines: lines, exists: true)
    }

    /// Yeni girdi kümesini mevcut dosyaya uygular: yorum, boş ve korunan satırlar yerinde
    /// kalır; kalan girdiler yerinde kalır, çıkarılanlar silinir, yeniler sona eklenir.
    static func renderConfig(_ file: MoleConfigFile, newEntries: [String], header: [String]) -> String {
        var seen = Set<String>()
        let wanted = newEntries.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && !$0.contains("\n") }
        let wantedSet = Set(wanted)
        var out: [String] = []
        if !file.exists { out += header }
        for line in file.lines {
            switch line {
            case .comment(let s), .blank(let s), .preserved(let s): out.append(s)
            case .entry(let e):
                if wantedSet.contains(e) && !seen.contains(e) { out.append(e); seen.insert(e) }
            }
        }
        for e in wanted where !seen.contains(e) { out.append(e); seen.insert(e) }
        return out.joined(separator: "\n") + "\n"
    }
}
