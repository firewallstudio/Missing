import AppKit
import SwiftUI

// MARK: - Dosyalar: toplu yeniden adlandırma
//
// İki ya da daha çok öğe seçiliyken "Yeniden adlandır" bu sayfayı açar: verilen ad + "-1", "-2", …
// (pencerede görünen sırayla). Dosyalar kendi uzantısını korur, klasörler uzantı almaz.
// Hepsi ya da hiçbiri: önce hepsi geçici adlara, sonra yeni adlara taşınır; bir adım bile başarısız olursa
// yapılan her şey geri çevrilir. Geri al (⌘Z) bütün adları tek adımda eski hâline getirir.

/// Toplu adlandırılacak bir öğe
struct FilesBatchRenameItem {
    let url: URL
    let isFolder: Bool
    /// Pencerede görünen ad (uzantısı gizliyse uzantısız)
    let displayName: String

    init(url: URL, isFolder: Bool, displayName: String? = nil) {
        self.url = url
        self.isFolder = isFolder
        self.displayName = displayName ?? url.lastPathComponent
    }

    init(_ f: FileItem) { self.init(url: f.url, isFolder: f.isFolder, displayName: f.name) }

    var name: String { url.lastPathComponent }
    var dir: URL { url.deletingLastPathComponent() }

    /// Korunacak uzantı. Klasörde yok; boşluk içeren "uzantı" ("Toplantı 3.5 notlar") uzantı sayılmaz
    var ext: String {
        guard !isFolder else { return "" }
        let e = (name as NSString).pathExtension
        return e.contains(where: \.isWhitespace) ? "" : e
    }

    /// Uzantı pencerede görünüyor mu (önizleme de öyle göstersin)
    var showsExtension: Bool {
        let e = ext
        return e.isEmpty || displayName == name || displayName.lowercased().hasSuffix("." + e.lowercased())
    }

    /// Uzantısız ad (alanın ilk değeri için)
    var stem: String {
        let e = ext
        return e.isEmpty ? name : String(name.dropLast(e.count + 1))
    }
}

enum FilesBatchRenameError: LocalizedError {
    /// Hedef ad klasörde başka bir öğede kullanılıyor (hiçbir şey değişmedi)
    case exists(String)
    /// Seçili bir öğe seçili başka bir klasörün içinde (hiçbir şey değişmedi)
    case nested
    /// Bir adım başarısız oldu; `restored`: yapılanlar geri çevrildi. `stuck`: eski adına dönemeyen öğelerin klasörü
    case failed(Error, restored: Bool, stuck: String? = nil)

    var errorDescription: String? {
        switch self {
        case .exists(let n): return L("“%@” bu klasörde zaten var.", n)
        case .nested: return FilesBatchRename.Problem.nested.message
        case .failed(let e, let restored, let stuck):
            if restored { return L("Adlar değiştirilemedi, hiçbir şey değişmedi. %@", e.localizedDescription) }
            if let stuck {
                return L("Adlar değiştirilemedi ve bazı öğeler “%@” klasöründe geçici adla kaldı. %@", stuck, e.localizedDescription)
            }
            return L("Adlar değiştirilemedi ve bazı öğeler eski adına dönemedi. %@", e.localizedDescription)
        }
    }
}

enum FilesBatchRename {
    /// Dosya adının sınırı (APFS / HFS+): ayrıştırılmış UTF-8 ile en çok 255 bayt
    static let maxNameBytes = 255

    struct Entry {
        let item: FilesBatchRenameItem
        /// Diskteki yeni ad (uzantı dahil)
        let newName: String
        /// Önizlemede gösterilecek ad (uzantı gizliyse uzantısız)
        let newDisplay: String
        var changes: Bool { newName != item.name }
        var newURL: URL { item.dir.appendingPathComponent(newName) }
    }

    enum Problem: Equatable {
        case emptyName, badCharacter, badNumber
        /// Seçili bir öğe seçili başka bir klasörün içinde
        case nested
        case tooLong(String)
        case exists(String)

        /// Sayfada gösterilecek metin (boş ad ve geçersiz sayıda yalnız düğme kapanır)
        var message: String? {
            switch self {
            case .emptyName, .badNumber: return nil
            case .badCharacter: return L("Ad “/” ya da “:” içeremez.")
            case .nested: return L("Seçili bir öğe, seçili başka bir klasörün içinde.")
            case .tooLong(let n): return L("“%@” çok uzun.", n)
            case .exists(let n): return L("“%@” bu klasörde zaten var.", n)
            }
        }
    }

    struct Preview {
        var entries: [Entry]
        var problem: Problem?
        /// Sorunlu satırlar (önizlemede kırmızı)
        var bad: Set<Int>
        var isValid: Bool { problem == nil && !entries.isEmpty }
    }

    /// Klasörlerdeki mevcut adlar (seçili öğeler hariç), çakışmaları her tuşta diske sormadan bulmak için.
    /// Büyük / küçük harf duyarsız disklerde anahtar küçük harftir.
    struct Taken {
        var names: [String: Set<String>] = [:]
        var caseInsensitive: [String: Bool] = [:]

        init(_ items: [FilesBatchRenameItem], fm: FileManager = .default) {
            let byDir = Dictionary(grouping: items, by: { $0.dir.fileKey })
            for (key, list) in byDir {
                let dir = list[0].dir
                let sensitive = (try? dir.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey]))?
                    .volumeSupportsCaseSensitiveNames ?? false
                caseInsensitive[key] = !sensitive
                let mine = Set(list.map { Self.norm($0.name, ci: !sensitive) })
                let all = (try? fm.contentsOfDirectory(atPath: dir.path)) ?? []
                names[key] = Set(all.map { Self.norm($0, ci: !sensitive) }).subtracting(mine)
            }
        }

        static func norm(_ s: String, ci: Bool) -> String {
            let n = s.precomposedStringWithCanonicalMapping
            return ci ? n.lowercased() : n
        }

        func contains(_ name: String, in dir: URL) -> Bool {
            let key = dir.fileKey
            return names[key]?.contains(Self.norm(name, ci: caseInsensitive[key] ?? true)) ?? false
        }
    }

    static func newName(for item: FilesBatchRenameItem, base: String, number: Int) -> String {
        let stem = "\(base)-\(number)"
        let e = item.ext
        return e.isEmpty ? stem : stem + "." + e
    }

    static func clean(_ base: String) -> String { base.trimmingCharacters(in: .whitespacesAndNewlines) }

    static func byteCount(_ name: String) -> Int { name.decomposedStringWithCanonicalMapping.utf8.count }

    /// Yazılan ada ve ilk numaraya göre önizleme + doğrulama
    static func preview(_ items: [FilesBatchRenameItem], base rawBase: String, start: String, taken: Taken) -> Preview {
        let base = clean(rawBase)
        let first = Int(start.trimmingCharacters(in: .whitespaces))
        let n0 = first ?? 1
        let entries = items.enumerated().map { i, item -> Entry in
            let name = newName(for: item, base: base, number: n0 + i)
            let display = item.showsExtension ? name : "\(base)-\(n0 + i)"
            return Entry(item: item, newName: name, newDisplay: display)
        }
        var p = Preview(entries: entries, problem: nil, bad: [])
        if base.isEmpty { p.problem = .emptyName; return p }
        if base.contains("/") || base.contains(":") { p.problem = .badCharacter; return p }
        guard let first, first >= 0 else { p.problem = .badNumber; return p }
        let inner = nestedIndexes(items.map(\.url))
        if !inner.isEmpty { p.problem = .nested; p.bad = inner; return p }
        for (i, e) in entries.enumerated() where byteCount(e.newName) > maxNameBytes {
            p.bad.insert(i)
            if p.problem == nil { p.problem = .tooLong(e.newDisplay) }
        }
        if p.problem != nil { return p }
        for (i, e) in entries.enumerated() where e.changes && taken.contains(e.newName, in: e.item.dir) {
            p.bad.insert(i)
            if p.problem == nil { p.problem = .exists(e.newDisplay) }
        }
        return p
    }

    /// Seçimdeki başka bir öğenin (klasörün) içinde kalan öğelerin sırası
    static func nestedIndexes(_ urls: [URL]) -> Set<Int> {
        let paths = urls.map { $0.standardizedFileURL.path }
        let all = Set(paths)
        var out = Set<Int>()
        for (i, p) in paths.enumerated() {
            var dir = (p as NSString).deletingLastPathComponent
            while dir != "/" && !dir.isEmpty {
                if all.contains(dir) { out.insert(i); break }
                dir = (dir as NSString).deletingLastPathComponent
            }
            if dir == "/", p != "/", all.contains("/") { out.insert(i) }
        }
        return out
    }

    /// Geçici ad: özgün ad + görünür ek (iş yarıda kalırsa öğe bulunabilsin). 255 baytı aşarsa özgün kısım
    /// karakter sınırından kısaltılır, ek korunur.
    static func tempName(for original: String, id: String = String(UUID().uuidString.prefix(8))) -> String {
        let suffix = ".missing-rename-" + id
        var stem = original
        while !stem.isEmpty && byteCount(stem + suffix) > maxNameBytes { stem.removeLast() }
        return stem + suffix
    }

    // MARK: Motor

    typealias Mover = (URL, URL) throws -> Void

    /// Adları iki aşamada değiştirir (önce geçici adlar): seçimdeki öğeler birbirinin adını alabilir.
    /// Bir adım başarısız olursa yapılanlar geri çevrilir ve hata fırlatılır. Yeni adresleri sırayla döner.
    @discardableResult
    static func apply(_ pairs: [(from: URL, to: URL)], fm: FileManager = .default, move: Mover? = nil) throws -> [URL] {
        let move: Mover = move ?? { try fm.moveItem(at: $0, to: $1) }
        let work = pairs.filter { $0.from.lastPathComponent != $0.to.lastPathComponent }
        guard !work.isEmpty else { return pairs.map(\.to) }
        // Bir öğe taşınan başka bir öğenin içindeyse yolu birinci aşamada kaybolur: hiç başlama
        guard nestedIndexes(pairs.map(\.from)).isEmpty else { throw FilesBatchRenameError.nested }

        // Son kontrol: hedef, seçimin dışındaki bir öğeyse hiç başlama
        func identity(_ u: URL) -> NSObject? {
            var u = u
            u.removeAllCachedResourceValues()
            return (try? u.resourceValues(forKeys: [.fileResourceIdentifierKey]))?.fileResourceIdentifier as? NSObject
        }
        let sources = work.compactMap { identity($0.from) }
        for p in work where fm.fileExists(atPath: p.to.path) {
            guard let id = identity(p.to), sources.contains(where: { $0.isEqual(id) }) else {
                throw FilesBatchRenameError.exists(p.to.lastPathComponent)
            }
        }

        var parked: [(from: URL, temp: URL)] = []
        var placed: [(temp: URL, to: URL)] = []
        do {
            for p in work {
                let temp = p.from.deletingLastPathComponent()
                    .appendingPathComponent(tempName(for: p.from.lastPathComponent))
                try move(p.from, temp)
                parked.append((p.from, temp))
            }
            for (i, p) in work.enumerated() {
                try move(parked[i].temp, p.to)
                placed.append((parked[i].temp, p.to))
            }
        } catch {
            // Geri çevir: önce yerine konanlar geçici ada, sonra hepsi eski adına
            var ok = true
            var stuck: String?
            for x in placed.reversed() {
                do { try move(x.to, x.temp) } catch { ok = false; stuck = stuck ?? x.to.deletingLastPathComponent().path }
            }
            for x in parked.reversed() {
                do { try move(x.temp, x.from) } catch {
                    // Doğrudan olmadıysa FileManager ile bir kez daha dene
                    if (try? fm.moveItem(at: x.temp, to: x.from)) == nil {
                        ok = false
                        stuck = stuck ?? x.temp.deletingLastPathComponent().path
                    }
                }
            }
            throw FilesBatchRenameError.failed(error, restored: ok, stuck: stuck)
        }
        return pairs.map(\.to)
    }

    /// Adları değiştirir ve tek adımlık geri al / yinele kaydeder. `after` yeni adreslerle çağrılır (seçim için)
    @MainActor @discardableResult
    static func perform(_ pairs: [(from: URL, to: URL)], undo: UndoManager?, window: NSWindow?,
                        move: Mover? = nil, after: @escaping ([URL]) -> Void) throws -> [URL] {
        let done = try apply(pairs, move: move)
        let changed = pairs.filter { $0.from.lastPathComponent != $0.to.lastPathComponent }
        changed.forEach { FileIcons.shared.forget($0.from) }
        if !changed.isEmpty { registerUndo(changed.map { ($0.to, $0.from) }, undo: undo, window: window, move: move, after: after) }
        after(done)
        return done
    }

    @MainActor private static func registerUndo(_ back: [(from: URL, to: URL)], undo: UndoManager?, window: NSWindow?,
                                                move: Mover?, after: @escaping ([URL]) -> Void) {
        undo?.registerUndo(withTarget: UndoTarget.shared) { _ in MainActor.assumeIsolated {
            do {
                let urls = try apply(back, move: move)
                back.forEach { FileIcons.shared.forget($0.from) }
                registerUndo(back.map { ($0.to, $0.from) }, undo: undo, window: window, move: move, after: after)
                after(urls)
            } catch {
                FilesDialog.error(error, in: window)
            }
        } }
        undo?.setActionName(L("Yeniden adlandır"))
    }

    // MARK: Sayfa

    /// Seçili öğeler (pencerenin sırasıyla) için sayfayı açar
    @MainActor static func present(_ items: [FileItem], on window: NSWindow, controller: FilesWindowController) {
        let list = items.map(FilesBatchRenameItem.init)
        let model = FilesBatchRenameModel(items: list)
        let after: ([URL]) -> Void = { [weak controller] urls in
            guard let t = controller?.tab else { return }
            t.pendingSelect = urls
            t.reload()
        }
        model.commit = { [weak window] base, start in
            let pairs = list.enumerated().map { i, it in (it.url, it.dir.appendingPathComponent(newName(for: it, base: base, number: start + i))) }
            try perform(pairs, undo: window?.undoManager, window: window, after: after)
        }
        FilesBatchRenameSheet.show(on: window, model: model)
    }
}

// MARK: - Sayfanın modeli

@MainActor final class FilesBatchRenameModel: ObservableObject {
    let items: [FilesBatchRenameItem]
    @Published var name: String { didSet { failure = nil } }
    @Published var start: String = "1" {
        didSet {
            failure = nil
            let digits = String(start.filter(\.isASCII).filter(\.isNumber).prefix(6))
            if digits != start { start = digits }
        }
    }
    /// Yeniden adlandırma başarısız olduysa (hepsi geri çevrildi) gösterilecek metin
    @Published var failure: String?
    /// (temiz ad, ilk numara) ile adları değiştirir
    var commit: (String, Int) throws -> Void = { _, _ in }
    var close: () -> Void = {}
    private let taken: FilesBatchRename.Taken

    init(items: [FilesBatchRenameItem], taken: FilesBatchRename.Taken? = nil) {
        self.items = items
        self.taken = taken ?? FilesBatchRename.Taken(items)
        // İlk öğenin adı ("foto-3" ise "foto"): yeniden numaralamak tek tuş
        var s = items.first.map { $0.showsExtension || $0.ext.isEmpty ? $0.stem : $0.displayName } ?? ""
        if let r = s.range(of: #"-\d+$"#, options: .regularExpression), r.lowerBound > s.startIndex { s.removeSubrange(r) }
        name = s
    }

    var preview: FilesBatchRename.Preview {
        FilesBatchRename.preview(items, base: name, start: start, taken: taken)
    }

    func submit() {
        guard preview.isValid, let n = Int(start) else { NSSound.beep(); return }
        do {
            try commit(FilesBatchRename.clean(name), n)
            close()
        } catch {
            failure = error.localizedDescription
        }
    }
}

// MARK: - Sayfa

@MainActor enum FilesBatchRenameSheet {
    /// Pencerenin üstünde sayfa olarak açar (her temada kendi görünümüyle; finder'da sistem düğmeleri)
    static func show(on window: NSWindow, model: FilesBatchRenameModel) {
        let panel = FilesKeyPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 300),
                                  styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.isOpaque = false
        panel.backgroundColor = .clear
        if FilesThemeStore.shared.theme == .missing { panel.appearance = NSAppearance(named: .darkAqua) }
        var finished = false
        model.close = { [weak window, weak panel] in
            guard let panel, !finished else { return }
            finished = true
            window?.endSheet(panel)
        }
        panel.onReturn = { [weak model] in model?.submit() }
        panel.onEscape = { [weak model] in model?.close() }
        let host = FilesDialog.makeHost(content(model: model))
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        panel.setContentSize(host.fittingSize)
        panel.contentView = host
        window.beginSheet(panel)
    }

    /// Sayfanın içeriği (deneme düzeneği de bunu çizer)
    static func content(model: FilesBatchRenameModel) -> some View {
        FilesThemedRoot { _ in FilesBatchRenameView(model: model) }
    }
}

struct FilesBatchRenameView: View {
    @ObservedObject var model: FilesBatchRenameModel
    @Environment(\.filesPalette) private var p
    static let shown = 5

    var body: some View {
        Group {
            if p.theme == .windows { windows } else { standard }
        }
        .foregroundStyle(p.fg)
        .modifier(FilesDialogSurface())
    }

    private var title: String { L("%d öğeyi yeniden adlandır", model.items.count) }

    // missing / glass / finder
    private var standard: some View {
        let pv = model.preview
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                icons(40)
                Text(title).font(.system(size: p.theme == .finder ? 13 : 14, weight: .bold))
                Spacer(minLength: 0)
            }
            fields
            list(pv)
            message(pv)
            HStack(spacing: 10) {
                Spacer(minLength: 0)
                Button(L("Vazgeç")) { model.close() }
                    .filesButton(.cancel, p)
                    .keyboardShortcut(.cancelAction)
                Button(L("Yeniden adlandır")) { model.submit() }
                    .filesButton(.primary, p)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!pv.isValid)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 18)
        .frame(width: 420)
    }

    // Windows 11 ContentDialog: başlık, içerik, altta ayrı şeritte eşit düğmeler (birincil solda)
    private var windows: some View {
        let pv = model.preview
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    icons(36)
                    Text(title).font(.system(size: 17, weight: .semibold))
                    Spacer(minLength: 0)
                }
                fields
                list(pv)
                message(pv)
            }
            .padding(24)
            .background(p.winSurface)
            Rectangle().fill(p.dialogBorder).frame(height: 1)
            HStack(spacing: 8) {
                Button(L("Yeniden adlandır")) { model.submit() }
                    .filesButton(.primary, p, stretch: true)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!pv.isValid)
                Button(L("Vazgeç")) { model.close() }
                    .filesButton(.cancel, p, stretch: true)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .background(p.winBand)
        }
        .frame(width: 440)
    }

    /// Ad, tire, ilk numara: alanların dizilişi sonucun biçimini gösterir ("ad-1")
    private var fields: some View {
        HStack(spacing: 6) {
            FilesThemedField(text: $model.name, placeholder: L("Ad"), selection: .all) { model.submit() }
            Text("-").font(.system(size: 13, weight: .medium)).foregroundStyle(p.secondary)
            FilesThemedField(text: $model.start, placeholder: "1", autofocus: false) { model.submit() }
                .frame(width: 58)
                .help(L("İlk numara"))
        }
    }

    private func list(_ pv: FilesBatchRename.Preview) -> some View {
        let n = pv.entries.count
        return VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(pv.entries.prefix(Self.shown).enumerated()), id: \.offset) { i, e in
                row(e, bad: pv.bad.contains(i), empty: pv.problem == .emptyName)
            }
            if n > Self.shown {
                Text(L("… ve %d tane daha", n - Self.shown))
                    .font(.system(size: 11.5)).foregroundStyle(p.secondary)
                    .padding(.top, 1)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(listShape.fill(listFill))
        .overlay(listShape.strokeBorder(listStroke, lineWidth: 1))
    }

    private func row(_ e: FilesBatchRename.Entry, bad: Bool, empty: Bool) -> some View {
        HStack(spacing: 8) {
            Text(e.item.displayName)
                .foregroundStyle(p.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "arrow.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(p.secondary)
            Text(empty ? " " : e.newDisplay)
                .foregroundStyle(bad ? p.destructive : p.fg)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 12))
        .lineLimit(1)
        .truncationMode(.middle)
    }

    /// Hata satırı: yalnız hata varken yer kaplar (sayfa, barındırıcının boy kısıtlarıyla büyüyüp küçülür)
    @ViewBuilder private func message(_ pv: FilesBatchRename.Preview) -> some View {
        if let text = pv.problem?.message ?? model.failure {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10.5))
                Text(text).font(.system(size: 11.5)).lineLimit(2).truncationMode(.middle)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(p.destructive)
            .frame(maxWidth: .infinity, minHeight: 15, alignment: .leading)
            .padding(.top, -4)
        }
    }

    private var listShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: p.theme == .windows ? 4 : (p.theme == .glass ? 10 : 7), style: .continuous)
    }

    private var listFill: Color {
        switch p.theme {
        case .missing, .glass: return p.cardFill
        case .windows: return p.dark ? Color(white: 0.2) : Color(white: 0.975)
        case .finder: return Color(nsColor: .controlBackgroundColor)
        }
    }

    private var listStroke: Color {
        switch p.theme {
        case .missing, .glass: return p.cardStroke
        case .windows: return p.dialogBorder
        case .finder: return p.fg.opacity(0.10)
        }
    }

    /// İlk üç öğenin simgesi üst üste
    private func icons(_ s: CGFloat) -> some View {
        let urls = model.items.prefix(3).map(\.url)
        return ZStack {
            ForEach(Array(urls.enumerated().reversed()), id: \.offset) { i, u in
                Image(nsImage: NSWorkspace.shared.icon(forFile: u.path))
                    .resizable().interpolation(.high)
                    .frame(width: s, height: s)
                    .rotationEffect(.degrees(Double(i) * -7))
                    .offset(x: CGFloat(i) * -3)
                    .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
            }
        }
        .frame(width: s + 6, height: s)
    }
}

// MARK: - Komut

extension FilesWindowController {
    /// Tek öğe: yerinde yeniden adlandır; birden çok: toplu yeniden adlandırma sayfası
    @objc func renameItems(_ sender: Any?) {
        let sel = browser.selectedItems
        if sel.count == 1 { renameSelection(sender); return }
        guard sel.count >= 2, let window else { NSSound.beep(); return }
        FilesBatchRename.present(sel, on: window, controller: self)
    }
}

/// Uygulama menüsündeki "Yeniden adlandır": seçim sayısına göre başlığı ve etkinliği ayarlar
@MainActor final class FilesRenameMenuTarget: NSObject, NSMenuItemValidation {
    static let shared = FilesRenameMenuTarget()

    private var controller: FilesWindowController? {
        (NSApp.mainWindow ?? NSApp.keyWindow)?.windowController as? FilesWindowController
    }

    @objc func renameItems(_ sender: Any?) { controller?.renameItems(sender) }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        let n = controller?.browser.selectedItems.count ?? 0
        item.title = Self.title(for: n)
        return n >= 1
    }

    static func title(for count: Int) -> String {
        count >= 2 ? L("%d öğeyi yeniden adlandır…", count) : L("Yeniden adlandır")
    }

    /// Dosya menüsüne konacak satır
    static func menuItem() -> NSMenuItem {
        let i = NSMenuItem(title: L("Yeniden adlandır"), action: #selector(renameItems(_:)), keyEquivalent: "")
        i.target = shared
        return i
    }
}
