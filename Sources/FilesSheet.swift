import AppKit
import Foundation

// MARK: - Tablo belgesi (CSV / TSV / Excel .xlsx)
//
// Belge düzenleyicisinin tablo modeli. CSV kendi ayıracı, kodlaması, BOM'u ve satır sonuyla okunur, aynı biçimde
// yazılır. Excel dosyasında yalnız değiştirilen hücreler dosyanın kendi XML'ine işlenir; biçimler, grafikler, adlar,
// başka sayfalar olduğu gibi kalır. Excel açınca formülleri yeniden hesaplasın diye hesap zinciri silinir ve
// "açılışta hesapla" işaretlenir. Formül hesaplayan bir motor yok: önbellekteki sonuç gösterilir, yeni yazılan formül
// Excel / Numbers'ta açılınca hesaplanır. Paylaşılan / dizi formüllerin baş hücresi düzenlenmez (bağlı hücreler bozulur).

struct FilesCellRef: Hashable, Comparable {
    var r: Int
    var c: Int
    static func < (a: FilesCellRef, b: FilesCellRef) -> Bool { a.r != b.r ? a.r < b.r : a.c < b.c }
}

struct FilesSheetCell: Equatable {
    /// Ham değer: sayıda değişmez biçim ("1234.5"), yazıda olduğu gibi
    var value = ""
    /// Biçimlenmiş gösterim (tarih, yüzde, binlik); nil: value
    var shown: String?
    /// Formül ("=" olmadan)
    var formula: String?
    var number = false
    /// Tarih biçimli sayı (düzenlerken tarih olarak yazılır, geri tarihe çevrilir)
    var date = false
    /// Paylaşılan / dizi formül başı: düzenlenmez
    var locked = false

    static let empty = FilesSheetCell()
    var isEmpty: Bool { value.isEmpty && formula == nil }
    var display: String {
        if let shown { return shown }
        if value.isEmpty, let formula { return "=" + formula }
        return value
    }
}

final class FilesSheetPage {
    var name: String
    var rows: [[FilesSheetCell]] = []
    /// Sütun genişlikleri (nokta, yakınlaştırma 1); verilmeyen sütun `defaultWidth`
    var widths: [Int: CGFloat] = [:]
    var defaultWidth: CGFloat = 80
    /// Excel: sayfanın arşivdeki yolu ("xl/worksheets/sheet1.xml"); nil: grafik sayfası gibi düzenlenemez
    var path: String?
    /// Excel: değişen hücreler (kaydederken yalnız bunlar yazılır)
    var edited = Set<FilesCellRef>()
    private(set) var columnCount = 0

    init(name: String) { self.name = name }

    var rowCount: Int { rows.count }

    func cell(_ r: Int, _ c: Int) -> FilesSheetCell? {
        guard r >= 0, r < rows.count, c >= 0, c < rows[r].count else { return nil }
        let x = rows[r][c]
        return x.isEmpty ? nil : x
    }

    func width(_ c: Int) -> CGFloat { widths[c] ?? defaultWidth }

    func set(_ r: Int, _ c: Int, _ new: FilesSheetCell?) {
        let v = new ?? .empty
        if v.isEmpty, cell(r, c) == nil { return }
        while rows.count <= r { rows.append([]) }
        while rows[r].count <= c { rows[r].append(.empty) }
        rows[r][c] = v
        if v.isEmpty {
            // Satırın sonundaki boşlukları buda
            while let last = rows[r].last, last.isEmpty { rows[r].removeLast() }
            if c + 1 >= columnCount { recount() }
        } else {
            columnCount = max(columnCount, c + 1)
        }
        edited.insert(FilesCellRef(r: r, c: c))
    }

    func recount() { columnCount = rows.reduce(0) { max($0, $1.count) } }

    // MARK: Yapı (yalnız CSV)

    func insertRow(at r: Int) {
        guard r <= rows.count else { return }
        rows.insert([], at: r)
    }

    func deleteRow(at r: Int) {
        guard r < rows.count else { return }
        rows.remove(at: r)
        recount()
    }

    func insertColumn(at c: Int) {
        for i in rows.indices where rows[i].count > c { rows[i].insert(.empty, at: c) }
        var w: [Int: CGFloat] = [:]
        for (k, v) in widths { w[k >= c ? k + 1 : k] = v }
        widths = w
        recount()
    }

    func deleteColumn(at c: Int) {
        for i in rows.indices where rows[i].count > c {
            rows[i].remove(at: c)
            while let last = rows[i].last, last.isEmpty { rows[i].removeLast() }
        }
        var w: [Int: CGFloat] = [:]
        for (k, v) in widths where k != c { w[k > c ? k - 1 : k] = v }
        widths = w
        recount()
    }

    /// Sondaki boş satırlar
    func trimmedRowCount() -> Int {
        var n = rows.count
        while n > 0, rows[n - 1].allSatisfy(\.isEmpty) { n -= 1 }
        return n
    }
}

enum FilesSheetError: LocalizedError {
    case tooBig, unreadable, notSpreadsheet
    var errorDescription: String? {
        switch self {
        case .tooBig: return L("Tablo düzenleyicide açılamayacak kadar büyük.")
        case .unreadable: return L("Dosya okunamadı.")
        case .notSpreadsheet: return L("Bu dosya bir Excel tablosu değil.")
        }
    }
}

final class FilesSheetDoc {
    enum Format: Equatable {
        case csv(delimiter: String, encoding: String.Encoding, bom: Bool, lineEnding: String, trailingNewline: Bool)
        case xlsx
    }

    let url: URL
    var format: Format
    var pages: [FilesSheetPage]
    /// Excel: 1904 tarih sistemi
    var date1904 = false

    static let maxCells = 4_000_000

    init(url: URL, format: Format, pages: [FilesSheetPage]) {
        self.url = url
        self.format = format
        self.pages = pages
    }

    var isCSV: Bool { if case .csv = format { return true }; return false }
    /// Satır / sütun eklemek, silmek: Excel'de formül, birleşik hücre ve ad başvuruları kayardı; yalnız CSV
    var canChangeStructure: Bool { isCSV }

    static func load(_ url: URL) throws -> FilesSheetDoc {
        if url.pathExtension.lowercased() == "xlsx" || url.pathExtension.lowercased() == "xlsm" { return try FilesXLSX.read(url) }
        return try FilesCSV.read(url)
    }

    func save(to dest: URL) throws {
        let data: Data
        switch format {
        case .csv: data = try FilesCSV.write(self)
        case .xlsx: data = try FilesXLSX.write(self)
        }
        try FilesDocFiles.replace(dest, with: data)
        for p in pages { p.edited.removeAll() }
    }

    // MARK: Düzenleme metni ↔ hücre

    /// Düzenleme alanında görünen metin
    func editText(_ cell: FilesSheetCell?) -> String {
        guard let cell else { return "" }
        if let f = cell.formula { return "=" + f }
        if isCSV { return cell.value }
        if cell.date, let s = cell.shown { return s }
        if cell.number { return cell.value.replacingOccurrences(of: ".", with: Self.decimal) }
        return cell.value
    }

    private static var decimal: String { Locale.current.decimalSeparator ?? "." }

    /// Yazılan metinden hücre; eski hücrenin biçimi (tarih) korunur. Değişmediyse nil
    func cell(from text: String, old: FilesSheetCell?) -> FilesSheetCell? {
        if text == editText(old) { return nil }
        var c = FilesSheetCell()
        if text.isEmpty { return c }
        if !isCSV, text.hasPrefix("="), text.count > 1 {
            c.formula = String(text.dropFirst())
            return c
        }
        if isCSV {
            c.value = text
            c.number = Self.looksNumeric(text)
            return c
        }
        if old?.date == true, let d = Self.parseDate(text) {
            c.value = Self.serial(d, date1904: date1904)
            c.shown = text
            c.number = true
            c.date = true
            return c
        }
        if let n = Self.parseNumber(text) {
            c.value = n
            c.number = true
            return c
        }
        c.value = text
        return c
    }

    static func looksNumeric(_ s: String) -> Bool {
        guard let f = s.unicodeScalars.first, CharacterSet(charactersIn: "0123456789-+.,").contains(f) else { return false }
        return Double(s) != nil || Double(s.replacingOccurrences(of: ",", with: ".")) != nil
    }

    /// "1,5" (yerel ondalık) ya da "1.5" → "1.5"; binlik ayırıcı kabul edilmez
    static func parseNumber(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, t.count < 40 else { return nil }
        var cand = t
        if decimal == ",", t.filter({ $0 == "," }).count == 1, !t.contains(".") { cand = t.replacingOccurrences(of: ",", with: ".") }
        guard let d = Double(cand), d.isFinite else { return nil }
        if d == d.rounded(), abs(d) < 1e15 { return String(Int64(d)) }
        return cand.hasPrefix("+") ? String(cand.dropFirst()) : cand
    }

    static func parseDate(_ s: String) -> Date? {
        for style in [DateFormatter.Style.short, .medium] {
            let f = DateFormatter()
            f.dateStyle = style
            f.timeStyle = .none
            if let d = f.date(from: s) { return d }
            f.timeStyle = .short
            if let d = f.date(from: s) { return d }
        }
        let iso = DateFormatter()
        iso.locale = Locale(identifier: "en_US_POSIX")
        for p in ["yyyy-MM-dd", "yyyy-MM-dd HH:mm", "dd.MM.yyyy", "dd/MM/yyyy"] {
            iso.dateFormat = p
            if let d = iso.date(from: s) { return d }
        }
        return nil
    }

    /// Excel seri günü (yerel saat; 1900 sisteminde 1 Mart 1900'den önceki uydurma 29 Şubat hesaba katılır)
    static func serial(_ d: Date, date1904: Bool) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let local = d.addingTimeInterval(TimeInterval(TimeZone.current.secondsFromGMT(for: d)))
        let base = cal.date(from: DateComponents(year: date1904 ? 1904 : 1899, month: date1904 ? 1 : 12, day: date1904 ? 1 : 30))!
        let days = local.timeIntervalSince(base) / 86400
        let v = (days * 1e9).rounded() / 1e9
        return v == v.rounded() ? String(Int64(v)) : String(v)
    }

    static func date(serial: Double, date1904: Bool) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let base = cal.date(from: DateComponents(year: date1904 ? 1904 : 1899, month: date1904 ? 1 : 12, day: date1904 ? 1 : 30))!
        let utc = base.addingTimeInterval((serial * 86400).rounded())
        return utc.addingTimeInterval(-TimeInterval(TimeZone.current.secondsFromGMT(for: utc)))
    }
}

// MARK: - A1 başvuruları

enum FilesA1 {
    /// 0 → "A", 25 → "Z", 26 → "AA"
    static func column(_ c: Int) -> String {
        var n = c + 1
        var s = ""
        while n > 0 {
            let m = (n - 1) % 26
            s = String(UnicodeScalar(UInt8(65 + m))) + s
            n = (n - 1) / 26
        }
        return s
    }

    static func ref(_ r: Int, _ c: Int) -> String { column(c) + String(r + 1) }

    /// "AB12" → (11, 27)
    static func parse(_ s: String) -> FilesCellRef? {
        var col = 0, row = 0, letters = 0
        for u in s.utf8 {
            if u == 36 { continue }   // $
            if u >= 65 && u <= 90 { col = col * 26 + Int(u - 64); letters += 1 } else if u >= 97 && u <= 122 {
                col = col * 26 + Int(u - 96); letters += 1
            } else if u >= 48 && u <= 57 { row = row * 10 + Int(u - 48) } else { return nil }
        }
        guard letters > 0, row > 0 else { return nil }
        return FilesCellRef(r: row - 1, c: col - 1)
    }
}

// MARK: - Dosya yazma (atomik, sahiplik / izinler korunur)

enum FilesDocFiles {
    static func replace(_ dest: URL, with data: Data) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: dest.path) else { try data.write(to: dest, options: .atomic); return }
        let dir = dest.deletingLastPathComponent()
        let tmp = dir.appendingPathComponent(".\(dest.lastPathComponent).missing-\(UUID().uuidString.prefix(8))")
        try data.write(to: tmp)
        do {
            _ = try fm.replaceItemAt(dest, withItemAt: tmp, backupItemName: nil, options: [])
        } catch {
            try? fm.removeItem(at: tmp)
            throw error
        }
    }

    /// "ad kopya.uzantı" (varsa "ad kopya 2.uzantı")
    static func copyURL(for url: URL) -> URL {
        let dir = url.deletingLastPathComponent()
        let ext = url.pathExtension
        let base = url.deletingPathExtension().lastPathComponent + " " + L("kopya")
        var n = 1
        while true {
            let name = n == 1 ? base : "\(base) \(n)"
            let u = dir.appendingPathComponent(ext.isEmpty ? name : name + "." + ext)
            if !FileManager.default.fileExists(atPath: u.path) { return u }
            n += 1
        }
    }
}

// MARK: - CSV / TSV

enum FilesCSV {
    static let maxBytes = 120 * 1024 * 1024

    static func read(_ url: URL) throws -> FilesSheetDoc {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        guard data.count <= maxBytes else { throw FilesSheetError.tooBig }
        var bom = false
        var encoding = String.Encoding.utf8
        var text: String?
        let b = [UInt8](data.prefix(3))
        if b.count >= 3, b[0] == 0xEF, b[1] == 0xBB, b[2] == 0xBF {
            bom = true
            text = String(data: data.dropFirst(3), encoding: .utf8)
        } else if b.count >= 2, b[0] == 0xFF, b[1] == 0xFE {
            bom = true; encoding = .utf16LittleEndian
            text = String(data: data.dropFirst(2), encoding: encoding)
        } else if b.count >= 2, b[0] == 0xFE, b[1] == 0xFF {
            bom = true; encoding = .utf16BigEndian
            text = String(data: data.dropFirst(2), encoding: encoding)
        } else {
            text = String(data: data, encoding: .utf8)
            if text == nil { encoding = .windowsCP1254; text = String(data: data, encoding: encoding) }
            if text == nil { encoding = .isoLatin1; text = String(data: data, encoding: encoding) }
        }
        guard let s = text else { throw FilesSheetError.unreadable }
        let ext = url.pathExtension.lowercased()
        let delimiter = ext == "tsv" || ext == "tab" ? "\t" : guessDelimiter(s)
        let lineEnding = s.contains("\r\n") ? "\r\n" : (s.contains("\n") ? "\n" : (s.contains("\r") ? "\r" : "\n"))
        let trailing = s.unicodeScalars.last == "\n" || s.unicodeScalars.last == "\r"
        let page = FilesSheetPage(name: url.deletingPathExtension().lastPathComponent)
        page.rows = try parse(s, delimiter: delimiter.unicodeScalars.first!)
        page.recount()
        // Sütun genişliği: ilk 200 satırdaki en uzun değere göre (en çok 320 nokta)
        autoWidths(page)
        return FilesSheetDoc(url: url, format: .csv(delimiter: delimiter, encoding: encoding, bom: bom, lineEnding: lineEnding,
                                                    trailingNewline: trailing), pages: [page])
    }

    static func autoWidths(_ page: FilesSheetPage) {
        let font = NSFont.systemFont(ofSize: 12)
        var w: [Int: CGFloat] = [:]
        for row in page.rows.prefix(200) {
            for (c, cell) in row.enumerated() where !cell.isEmpty {
                let s = cell.display.prefix(60)
                let width = (String(s) as NSString).size(withAttributes: [.font: font]).width + 14
                w[c] = max(w[c] ?? 0, width)
            }
        }
        for (c, v) in w { page.widths[c] = min(320, max(page.defaultWidth, v.rounded(.up))) }
    }

    /// Ayırıcı: tırnak dışındaki virgül / noktalı virgül / sekme / dikey çizgi sayısı en çok olan (ilk 64 KB)
    static func guessDelimiter(_ s: String) -> String {
        var counts: [Character: Int] = [",": 0, ";": 0, "\t": 0, "|": 0]
        var quoted = false
        for ch in s.prefix(65536) {
            if ch == "\"" { quoted.toggle(); continue }
            if !quoted, counts[ch] != nil { counts[ch]! += 1 }
        }
        let best = counts.max { a, b in a.value != b.value ? a.value < b.value : a.key == "," }
        guard let best, best.value > 0 else { return "," }
        return String(best.key)
    }

    static func parse(_ s: String, delimiter: Unicode.Scalar) throws -> [[FilesSheetCell]] {
        var rows: [[FilesSheetCell]] = []
        var row: [FilesSheetCell] = []
        var field = String.UnicodeScalarView()
        var quoted = false
        var wasQuoted = false
        var cells = 0
        var it = s.unicodeScalars.makeIterator()
        var pending: Unicode.Scalar?

        func endField() {
            let v = String(field)
            var c = FilesSheetCell(value: v)
            c.number = !wasQuoted && FilesSheetDoc.looksNumeric(v)
            row.append(c)
            field = String.UnicodeScalarView()
            wasQuoted = false
        }
        func endRow() {
            endField()
            while let last = row.last, last.isEmpty { row.removeLast() }
            rows.append(row)
            cells += row.count
            row = []
        }

        while let u = pending ?? it.next() {
            pending = nil
            if quoted {
                if u == "\"" {
                    if let n = it.next() {
                        if n == "\"" { field.append("\"") } else { quoted = false; pending = n }
                    } else { quoted = false }
                } else {
                    field.append(u)
                }
                continue
            }
            switch u {
            case "\"" where field.isEmpty:
                quoted = true
                wasQuoted = true
            case delimiter:
                endField()
            case "\r":
                if let n = it.next(), n != "\n" { pending = n }
                endRow()
            case "\n":
                endRow()
            default:
                field.append(u)
            }
            if cells > FilesSheetDoc.maxCells { throw FilesSheetError.tooBig }
        }
        if !field.isEmpty || !row.isEmpty || wasQuoted { endRow() }
        return rows
    }

    static func write(_ doc: FilesSheetDoc) throws -> Data {
        guard case let .csv(delimiter, encoding, bom, lineEnding, trailing) = doc.format, let page = doc.pages.first else {
            throw FilesSheetError.unreadable
        }
        let n = page.trimmedRowCount()
        var lines: [String] = []
        lines.reserveCapacity(n)
        for r in 0..<n {
            lines.append(page.rows[r].map { quote($0.value, delimiter: delimiter) }.joined(separator: delimiter))
        }
        var s = lines.joined(separator: lineEnding)
        if trailing && n > 0 { s += lineEnding }
        guard var data = s.data(using: encoding, allowLossyConversion: false) else {
            // Kodlamaya sığmayan karakter (ör. Türkçe kodlamada emoji): UTF-8'e geç
            doc.format = .csv(delimiter: delimiter, encoding: .utf8, bom: true, lineEnding: lineEnding, trailingNewline: trailing)
            return try write(doc)
        }
        if bom {
            switch encoding {
            case .utf8: data.insert(contentsOf: [0xEF, 0xBB, 0xBF], at: 0)
            case .utf16LittleEndian: data.insert(contentsOf: [0xFF, 0xFE], at: 0)
            case .utf16BigEndian: data.insert(contentsOf: [0xFE, 0xFF], at: 0)
            default: break
            }
        }
        return data
    }

    static func quote(_ v: String, delimiter: String) -> String {
        guard v.contains(delimiter) || v.contains("\"") || v.contains("\n") || v.contains("\r") else { return v }
        return "\"" + v.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}

// MARK: - Excel (.xlsx)

enum FilesXLSX {
    static let mainNS = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"

    /// Hücre biçiminin türü (styles.xml › cellXfs › numFmtId)
    enum NumberStyle {
        case general
        case date(time: Bool, day: Bool)
        case percent(decimals: Int)
        case fixed(decimals: Int, grouping: Bool)
        case text
    }

    struct Workbook {
        var sheets: [(name: String, path: String?)] = []
        var date1904 = false
        var sharedStrings: String?
        var styles: String?
    }

    // MARK: Okuma

    static func read(_ url: URL) throws -> FilesSheetDoc {
        let zip: FilesZipReader
        do { zip = try FilesZipReader(url: url) } catch { throw FilesSheetError.notSpreadsheet }
        guard let wbData = try zip.read("xl/workbook.xml") else { throw FilesSheetError.notSpreadsheet }
        let wb = try workbook(wbData, rels: try zip.read("xl/_rels/workbook.xml.rels"))
        let strings = try wb.sharedStrings.flatMap { try zip.read($0) }.map(sharedStrings) ?? []
        let styles = try wb.styles.flatMap { try zip.read($0) }.map(numberStyles) ?? []
        var pages: [FilesSheetPage] = []
        var total = 0
        for s in wb.sheets {
            let page = FilesSheetPage(name: s.name)
            if let path = s.path, let xml = try zip.read(path), !path.contains("chartsheets") {
                page.path = path
                let parser = SheetParser(strings: strings, styles: styles, date1904: wb.date1904)
                try parser.parse(xml, into: page, budget: FilesSheetDoc.maxCells - total)
                total += parser.cells
            }
            page.recount()
            pages.append(page)
        }
        if pages.isEmpty { pages = [FilesSheetPage(name: "Sheet1")] }
        let doc = FilesSheetDoc(url: url, format: .xlsx, pages: pages)
        doc.date1904 = wb.date1904
        return doc
    }

    static func element(_ el: XMLElement, _ local: String) -> [XMLElement] {
        (el.children ?? []).compactMap { $0 as? XMLElement }.filter { ($0.localName ?? $0.name) == local }
    }

    static func attr(_ el: XMLElement, _ local: String) -> String? {
        if let a = el.attribute(forName: local) { return a.stringValue }
        return el.attributes?.first { ($0.localName ?? $0.name) == local }?.stringValue
    }

    /// Bir ilişki hedefini arşiv yoluna çevir (xl/ klasörüne göre ya da kökten)
    static func resolve(_ target: String, base: String = "xl/") -> String {
        if target.hasPrefix("/") { return String(target.dropFirst()) }
        var parts = (base + target).split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        var out: [String] = []
        for p in parts {
            if p == ".." { _ = out.popLast() } else if p != "." { out.append(p) }
        }
        parts = out
        return parts.joined(separator: "/")
    }

    static func workbook(_ data: Data, rels: Data?) throws -> Workbook {
        let doc = try XMLDocument(data: data, options: [])
        guard let root = doc.rootElement() else { throw FilesSheetError.notSpreadsheet }
        var targets: [String: (type: String, target: String)] = [:]
        if let rels, let rd = try? XMLDocument(data: rels, options: []), let rr = rd.rootElement() {
            for r in element(rr, "Relationship") {
                if let id = attr(r, "Id"), let t = attr(r, "Target") { targets[id] = (attr(r, "Type") ?? "", t) }
            }
        }
        var wb = Workbook()
        if let pr = element(root, "workbookPr").first, let v = attr(pr, "date1904") { wb.date1904 = v == "1" || v == "true" }
        for sheets in element(root, "sheets") {
            for s in element(sheets, "sheet") {
                let id = s.attributes?.first { ($0.localName ?? $0.name) == "id" }?.stringValue
                let path = id.flatMap { targets[$0] }.map { resolve($0.target) }
                wb.sheets.append((attr(s, "name") ?? "Sheet", path))
            }
        }
        for (_, t) in targets {
            if t.type.hasSuffix("/sharedStrings") { wb.sharedStrings = resolve(t.target) }
            if t.type.hasSuffix("/styles") { wb.styles = resolve(t.target) }
        }
        if wb.sharedStrings == nil { wb.sharedStrings = "xl/sharedStrings.xml" }
        if wb.styles == nil { wb.styles = "xl/styles.xml" }
        return wb
    }

    /// Paylaşılan yazılar: her <si> içindeki <t>'ler (okunuş <rPh> hariç) art arda
    static func sharedStrings(_ data: Data) -> [String] {
        final class P: NSObject, XMLParserDelegate {
            var out: [String] = []
            var cur = ""
            var inT = false
            var phonetic = 0
            func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                        attributes: [String: String] = [:]) {
                switch name {
                case "si": cur = ""
                case "t": inT = phonetic == 0
                case "rPh": phonetic += 1
                default: break
                }
            }
            func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
                switch name {
                case "si": out.append(cur)
                case "t": inT = false
                case "rPh": phonetic -= 1
                default: break
                }
            }
            func parser(_ parser: XMLParser, foundCharacters string: String) { if inT { cur += string } }
        }
        let p = P()
        let x = XMLParser(data: data)
        x.shouldProcessNamespaces = true
        x.delegate = p
        x.parse()
        return p.out
    }

    static func numberStyles(_ data: Data) -> [NumberStyle] {
        guard let doc = try? XMLDocument(data: data, options: []), let root = doc.rootElement() else { return [] }
        var codes: [Int: String] = [:]
        for nf in element(root, "numFmts").flatMap({ element($0, "numFmt") }) {
            if let id = attr(nf, "numFmtId").flatMap(Int.init), let code = attr(nf, "formatCode") { codes[id] = code }
        }
        let xfs = element(root, "cellXfs").flatMap { element($0, "xf") }
        return xfs.map { xf in
            let id = attr(xf, "numFmtId").flatMap(Int.init) ?? 0
            return style(id: id, code: codes[id])
        }
    }

    static func style(id: Int, code: String?) -> NumberStyle {
        switch id {
        case 0: return .general
        case 1: return .fixed(decimals: 0, grouping: false)
        case 2: return .fixed(decimals: 2, grouping: false)
        case 3: return .fixed(decimals: 0, grouping: true)
        case 4: return .fixed(decimals: 2, grouping: true)
        case 9: return .percent(decimals: 0)
        case 10: return .percent(decimals: 2)
        case 14...17: return .date(time: false, day: true)
        case 18...21, 45...47: return .date(time: true, day: false)
        case 22: return .date(time: true, day: true)
        case 49: return .text
        default: break
        }
        guard let code else { return .general }
        if code == "@" { return .text }
        // Tırnaklı ve köşeli parçaları at; ilk bölüm (pozitif sayılar)
        var plain = ""
        var inQuote = false, inBracket = false
        for ch in code {
            if ch == "\"" { inQuote.toggle(); continue }
            if inQuote { continue }
            if ch == "[" { inBracket = true; continue }
            if ch == "]" { inBracket = false; continue }
            if inBracket { continue }
            if ch == ";" { break }
            plain.append(ch)
        }
        let low = plain.lowercased()
        if low.contains("y") || low.contains("d") || (low.contains("m") && !low.contains("0") && !low.contains("#")) || low.contains("h") {
            let day = low.contains("y") || low.contains("d")
            let time = low.contains("h") || low.contains("s")
            return .date(time: time, day: day || !time)
        }
        let decimals: Int = {
            guard let dot = plain.firstIndex(of: ".") else { return 0 }
            return plain[plain.index(after: dot)...].prefix { $0 == "0" || $0 == "#" }.count
        }()
        if plain.contains("%") { return .percent(decimals: decimals) }
        if plain.contains("0") || plain.contains("#") { return .fixed(decimals: decimals, grouping: plain.contains(",")) }
        return .general
    }

    static func format(_ v: Double, _ style: NumberStyle, date1904: Bool) -> (String, Bool) {
        switch style {
        case .text, .general:
            return (general(v), false)
        case let .date(time, day):
            let d = FilesSheetDoc.date(serial: v, date1904: date1904)
            let f = DateFormatter()
            f.dateStyle = day ? .short : .none
            f.timeStyle = time ? .short : .none
            return (f.string(from: d), true)
        case let .percent(decimals):
            let f = NumberFormatter()
            f.numberStyle = .decimal
            f.minimumFractionDigits = decimals
            f.maximumFractionDigits = decimals
            return ((f.string(from: NSNumber(value: v * 100)) ?? general(v * 100)) + "%", false)
        case let .fixed(decimals, grouping):
            let f = NumberFormatter()
            f.numberStyle = .decimal
            f.usesGroupingSeparator = grouping
            f.minimumFractionDigits = decimals
            f.maximumFractionDigits = decimals
            return (f.string(from: NSNumber(value: v)) ?? general(v), false)
        }
    }

    /// Genel biçim: en çok 10 anlamlı basamak, yerel ondalık ayırıcı
    static func general(_ v: Double) -> String {
        if v == v.rounded(), abs(v) < 1e15 { return String(Int64(v)) }
        var s = String(format: "%.10g", v)
        if s.contains("e") { return s }
        if s.contains(".") {
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s.removeLast() }
        }
        return s.replacingOccurrences(of: ".", with: Locale.current.decimalSeparator ?? ".")
    }

    /// Sayfa XML'ini olay olay okur (büyük sayfalarda DOM kurmadan)
    final class SheetParser: NSObject, XMLParserDelegate {
        let strings: [String]
        let styles: [NumberStyle]
        let date1904: Bool
        private(set) var cells = 0
        private var page: FilesSheetPage!
        private var budget = 0
        private var row = -1
        private var col = -1
        private var type = ""
        private var styleIndex = 0
        private var value = ""
        private var formula: String?
        private var locked = false
        private var text: String?
        private var capture: String?   // "v" / "f" / "t"
        private var inIs = false
        private var phonetic = 0
        private var buffer = ""
        private var failure: Error?

        init(strings: [String], styles: [NumberStyle], date1904: Bool) {
            self.strings = strings
            self.styles = styles
            self.date1904 = date1904
        }

        func parse(_ data: Data, into page: FilesSheetPage, budget: Int) throws {
            self.page = page
            self.budget = budget
            let x = XMLParser(data: data)
            x.shouldProcessNamespaces = true
            x.delegate = self
            x.parse()
            if let failure { throw failure }
        }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                    attributes a: [String: String] = [:]) {
            switch name {
            case "sheetFormatPr":
                if let w = a["defaultColWidth"].flatMap(Double.init) { page.defaultWidth = FilesXLSX.points(w) }
            case "col":
                if let lo = a["min"].flatMap(Int.init), let hi = a["max"].flatMap(Int.init), let w = a["width"].flatMap(Double.init),
                   hi >= lo, hi - lo < 16384 {
                    let pt = FilesXLSX.points(w)
                    if hi - lo < 256 { for c in lo...hi { page.widths[c - 1] = pt } }
                }
            case "row":
                row = a["r"].flatMap(Int.init).map { $0 - 1 } ?? row + 1
                col = -1
            case "c":
                if let r = a["r"], let ref = FilesA1.parse(r) { col = ref.c; row = ref.r } else { col += 1 }
                type = a["t"] ?? "n"
                styleIndex = a["s"].flatMap(Int.init) ?? 0
                value = ""
                formula = nil
                locked = false
                text = nil
            case "v":
                capture = "v"; buffer = ""
            case "f":
                capture = "f"; buffer = ""
                if a["t"] == "array" || (a["t"] == "shared" && a["ref"] != nil) { locked = true }
            case "is":
                inIs = true
                text = ""
            case "t" where inIs && phonetic == 0:
                capture = "t"; buffer = ""
            case "rPh":
                phonetic += 1
            default:
                break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if capture != nil { buffer += string }
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            switch name {
            case "v":
                value = buffer; capture = nil
            case "f":
                if !buffer.isEmpty { formula = buffer }
                capture = nil
            case "t" where capture == "t":
                text = (text ?? "") + buffer; capture = nil
            case "is":
                inIs = false
            case "rPh":
                phonetic -= 1
            case "c":
                finishCell()
            default:
                break
            }
        }

        private func finishCell() {
            guard row >= 0, col >= 0, failure == nil else { return }
            var cell = FilesSheetCell()
            cell.formula = formula
            cell.locked = locked
            switch type {
            case "s":
                if let i = Int(value), i >= 0, i < strings.count { cell.value = strings[i] }
            case "inlineStr":
                cell.value = text ?? ""
            case "str", "e":
                cell.value = value
            case "b":
                cell.value = value == "1" ? "TRUE" : "FALSE"
            case "d":
                cell.value = value
                cell.shown = value.replacingOccurrences(of: "T", with: " ")
            default:
                if let d = Double(value) {
                    cell.value = value
                    cell.number = true
                    let st = styleIndex < styles.count ? styles[styleIndex] : .general
                    let (s, isDate) = FilesXLSX.format(d, st, date1904: date1904)
                    cell.date = isDate
                    if s != value { cell.shown = s }
                } else {
                    cell.value = value
                }
            }
            guard !cell.isEmpty || cell.locked else { return }
            while page.rows.count <= row { page.rows.append([]) }
            while page.rows[row].count <= col { page.rows[row].append(.empty) }
            page.rows[row][col] = cell
            cells += 1
            if cells > budget { failure = FilesSheetError.tooBig }
        }
    }

    /// Excel sütun genişliği (karakter) → nokta
    static func points(_ chars: Double) -> CGFloat { CGFloat((chars * 7 + 5).rounded()) }

    // MARK: Yazma: yalnız değişen hücreler

    static func write(_ doc: FilesSheetDoc) throws -> Data {
        let zip: FilesZipReader
        do { zip = try FilesZipReader(url: doc.url) } catch { throw FilesSheetError.notSpreadsheet }
        var replaced: [String: Data] = [:]
        var removed = Set<String>()
        var any = false
        for page in doc.pages where !page.edited.isEmpty {
            guard let path = page.path, let xml = try zip.read(path) else { continue }
            replaced[path] = try patchSheet(xml, page: page)
            any = true
        }
        if any {
            if let wb = try zip.read("xl/workbook.xml") { replaced["xl/workbook.xml"] = try markFullCalc(wb) }
            // Hesap zinciri: Excel yeniden kurar (değişen formül hücreleri zincirde kalırsa dosya "onarılır")
            if let relsData = try zip.read("xl/_rels/workbook.xml.rels"), let rd = try? XMLDocument(data: relsData, options: [.nodePreserveAll]),
               let rr = rd.rootElement() {
                for r in element(rr, "Relationship") where (attr(r, "Type") ?? "").hasSuffix("/calcChain") {
                    if let t = attr(r, "Target") { removed.insert(resolve(t)) }
                    r.detach()
                }
                if !removed.isEmpty { replaced["xl/_rels/workbook.xml.rels"] = rd.xmlData(options: [.nodePreserveAll]) }
            }
            if !removed.isEmpty, let ct = try zip.read("[Content_Types].xml"),
               let cd = try? XMLDocument(data: ct, options: [.nodePreserveAll]), let root = cd.rootElement() {
                for o in element(root, "Override") {
                    if let p = attr(o, "PartName"), removed.contains(String(p.drop { $0 == "/" })) { o.detach() }
                }
                replaced["[Content_Types].xml"] = cd.xmlData(options: [.nodePreserveAll])
            }
        }
        var w = FilesZipWriter()
        for e in zip.entries where !removed.contains(e.name) {
            if let d = replaced[e.name] { w.add(e.name, d) } else { try w.copy(e, from: zip) }
        }
        return w.finish()
    }

    static func markFullCalc(_ data: Data) throws -> Data {
        let doc = try XMLDocument(data: data, options: [.nodePreserveAll])
        guard let root = doc.rootElement() else { return data }
        if let calc = element(root, "calcPr").first {
            calc.removeAttribute(forName: "fullCalcOnLoad")
            calc.addAttribute(XMLNode.attribute(withName: "fullCalcOnLoad", stringValue: "1") as! XMLNode)
        } else {
            let calc = XMLElement(name: "calcPr")
            calc.addAttribute(XMLNode.attribute(withName: "fullCalcOnLoad", stringValue: "1") as! XMLNode)
            // Şemada sırası: sheets, functionGroups, externalReferences, definedNames'ten sonra
            let kids = (root.children ?? [])
            var at = kids.count
            for (i, k) in kids.enumerated() {
                if let e = k as? XMLElement, ["sheets", "functionGroups", "externalReferences", "definedNames"].contains(e.localName ?? e.name ?? "") {
                    at = i + 1
                }
            }
            root.insertChild(calc, at: at)
        }
        return doc.xmlData(options: [.nodePreserveAll])
    }

    static func patchSheet(_ data: Data, page: FilesSheetPage) throws -> Data {
        let doc = try XMLDocument(data: data, options: [.nodePreserveAll])
        guard let root = doc.rootElement(), let sheetData = element(root, "sheetData").first else { throw FilesSheetError.unreadable }
        // Satırlar: numara → öğe
        var rows: [Int: XMLElement] = [:]
        var last = 0
        for r in element(sheetData, "row") {
            let n = attr(r, "r").flatMap(Int.init) ?? last + 1
            last = n
            rows[n] = r
        }
        for ref in page.edited.sorted() {
            let rowNumber = ref.r + 1
            let cell = page.cell(ref.r, ref.c)
            let rowEl: XMLElement
            if let r = rows[rowNumber] {
                rowEl = r
            } else {
                guard cell != nil else { continue }
                rowEl = XMLElement(name: "row")
                rowEl.addAttribute(XMLNode.attribute(withName: "r", stringValue: String(rowNumber)) as! XMLNode)
                let kids = (sheetData.children ?? [])
                var at = kids.count
                for (i, k) in kids.enumerated() {
                    if let e = k as? XMLElement, (e.localName ?? e.name) == "row", let n = attr(e, "r").flatMap(Int.init), n > rowNumber {
                        at = i; break
                    }
                }
                sheetData.insertChild(rowEl, at: at)
                rows[rowNumber] = rowEl
            }
            let name = FilesA1.ref(ref.r, ref.c)
            var cellEl: XMLElement?
            var insertAt = rowEl.childCount
            var running = -1
            for (i, k) in (rowEl.children ?? []).enumerated() {
                guard let e = k as? XMLElement, (e.localName ?? e.name) == "c" else { continue }
                let c = attr(e, "r").flatMap(FilesA1.parse)?.c ?? running + 1
                running = c
                if c == ref.c { cellEl = e; break }
                if c > ref.c { insertAt = i; break }
            }
            if cellEl == nil {
                guard cell != nil else { continue }
                let e = XMLElement(name: "c")
                e.addAttribute(XMLNode.attribute(withName: "r", stringValue: name) as! XMLNode)
                rowEl.insertChild(e, at: insertAt)
                cellEl = e
            }
            guard let el = cellEl else { continue }
            for a in ["t", "vm", "cm"] { el.removeAttribute(forName: a) }
            el.setChildren(nil)
            guard let cell else {
                if el.attribute(forName: "s") == nil { el.detach() }
                continue
            }
            if let f = cell.formula {
                el.addChild(XMLElement(name: "f", stringValue: f))
            } else if cell.number {
                el.addChild(XMLElement(name: "v", stringValue: cell.value))
            } else {
                el.addAttribute(XMLNode.attribute(withName: "t", stringValue: "inlineStr") as! XMLNode)
                let t = XMLElement(name: "t", stringValue: cell.value)
                if cell.value.first?.isWhitespace == true || cell.value.last?.isWhitespace == true || cell.value.contains("\n") {
                    t.addAttribute(XMLNode.attribute(withName: "xml:space", stringValue: "preserve") as! XMLNode)
                }
                let inline = XMLElement(name: "is")
                inline.addChild(t)
                el.addChild(inline)
            }
        }
        // Boyut başvurusu
        if let dim = element(root, "dimension").first {
            var maxR = 0, maxC = 0
            for (r, row) in page.rows.enumerated() where row.contains(where: { !$0.isEmpty }) {
                maxR = r
                maxC = max(maxC, row.count - 1)
            }
            dim.removeAttribute(forName: "ref")
            dim.addAttribute(XMLNode.attribute(withName: "ref", stringValue: "A1:" + FilesA1.ref(maxR, max(0, maxC))) as! XMLNode)
        }
        return doc.xmlData(options: [.nodePreserveAll])
    }
}
