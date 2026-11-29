import AppKit
import SwiftUI

// MARK: - Temizle › Temizle
//
// `clean --dry-run` sonucunu Mole'nin bölümlerine göre gösterir; seçilenleri Missing Çöp
// Sepeti'ne taşır (Mole'nin kontrollerinden geçerek). Araç komutları (brew, pip, docker…) ve
// Çöp Sepeti'ni boşaltma yalnız Mole'nin tam çalıştırmasında olur: seçilemez, soluk görünür.

@MainActor
final class CleanupCleanModel: CleanupTrashListModel {
    @Published private(set) var scan: MoleCleanScan?
    @Published var showWhitelist = false
    @Published private(set) var whitelist: MoleCleanWhitelist?
    @Published private(set) var whitelistError: String?

    private var itemsByPath: [String: MoleCleanItem] = [:]

    init(backend: CleanupBackend) { super.init(backend: backend, section: .clean) }

    override func performScan(progress: @escaping (String) -> Void) async throws -> [CleanupListGroup] {
        let s = try await backend.scanClean(progress: { p in
            if case .section(let name) = p, let known = CleanupText.knownCleanSection(name) { progress(known) }
        })
        scan = s
        itemsByPath = Dictionary(s.items.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
        return Self.groups(for: s, home: backend.homePath)
    }

    override func performMove(_ ids: [String], progress: @escaping (Int, Int) -> Void) async throws -> MoleTrashReport {
        // Yalnız taramada seçilebilir olan öğeler
        let items = ids.compactMap { itemsByPath[$0] }.filter(\.isSelectable)
        return try await backend.trashCleanItems(items, progress: progress)
    }

    /// Başka bir seçili satırın içinde sayılan satır toplama girmez
    override func isCounted(_ id: String, in selection: Set<String>) -> Bool {
        guard let item = itemsByPath[id] else { return true }
        if let parent = item.coveredBy, selection.contains(parent) { return false }
        for other in selection where other != id && id.hasPrefix(other + "/") { return false }
        return true
    }

    /// Tarama sonucundan gruplar (Mole'nin bölüm sırası)
    static func groups(for s: MoleCleanScan, home: String) -> [CleanupListGroup] {
        var out: [CleanupListGroup] = []
        for section in s.sections {
            var rows: [CleanupListRow] = []
            for item in s.items where item.section == section {
                let parent = (item.path as NSString).deletingLastPathComponent
                rows.append(CleanupListRow(
                    id: item.path,
                    title: (item.path as NSString).lastPathComponent,
                    detail: CleanupText.tilde(parent, home: home),
                    tooltip: item.path,
                    bytes: item.approximateBytes,
                    sizeText: item.sizeText.flatMap(MoleParsers.parseHumanSize).map { CleanupText.size($0) } ?? "—",
                    extra: nil,
                    selectable: item.isSelectable,
                    badge: item.isSelectable ? nil : item.notSelectableReason.map(CleanupText.reason) ?? L("korunuyor"),
                    icon: item.itemCount > 1 ? "folder" : "doc"))
            }
            for row in s.screenRows where row.section == section && row.onlyInMolesFullRun {
                rows.append(CleanupListRow(
                    id: "screen:\(section):\(row.label)",
                    title: row.kind == .emptiesTrash ? L("Çöp Sepeti") : Self.toolTitle(row.label),
                    detail: nil,
                    tooltip: row.kind == .emptiesTrash ? L("Missing Çöp Sepeti'ni hiçbir zaman boşaltmaz") : nil,
                    bytes: nil, sizeText: "—", extra: nil, selectable: false,
                    badge: L("yalnız Mole'nin tam çalışmasında"),
                    icon: row.kind == .emptiesTrash ? "trash" : "terminal"))
            }
            guard !rows.isEmpty else { continue }
            out.append(CleanupListGroup(id: "section:" + section, title: CleanupText.cleanSection(section), tooltip: nil, rows: rows))
        }
        for name in s.needsAdmin {
            out.append(CleanupListGroup(id: "admin:" + name, title: CleanupText.cleanSection(name),
                                        tooltip: L("Missing yönetici parolası istemez; bu kısım atlanır"),
                                        rows: [], badge: L("yönetici gerekir")))
        }
        if !s.skippedRunningApps.isEmpty {
            out.append(CleanupListGroup(
                id: "running", title: L("Çalıştığı için atlananlar"), tooltip: nil,
                rows: s.skippedRunningApps.map {
                    CleanupListRow(id: "running:" + $0, title: $0, detail: nil, tooltip: nil, bytes: nil, sizeText: "—",
                                   extra: nil, selectable: false, badge: L("çalışıyor"), icon: "app")
                }))
        }
        return out
    }

    /// Araç komutu satırı: "pip cache" → "pip önbelleği"; çevrilemeyen etiket gösterilmez
    static func toolTitle(_ label: String) -> String {
        let l = label.trimmingCharacters(in: .whitespaces)
        if l.lowercased().hasSuffix(" cache") {
            let tool = String(l.dropLast(" cache".count)).trimmingCharacters(in: .whitespaces)
            // Araç adı (pip, npm, Homebrew…) özel addır; tek sözcükse olduğu gibi kalır
            if !tool.isEmpty, !tool.contains(" ") { return L("%@ önbelleği", tool) }
        }
        return L("Araç önbelleği")
    }

    // MARK: Korunanlar (Mole'nin beyaz listesi)

    func openWhitelist() {
        whitelistError = nil
        whitelist = backend.cleanWhitelist()
        showWhitelist = true
    }

    /// Yazılan ya da seçilen yolu ekler (ev klasörü ~ ile yazılır)
    func addWhitelist(_ raw: String) {
        var e = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !e.isEmpty, !e.contains("\n") else { return }
        let home = backend.homePath
        if e == home { e = "~" } else if e.hasPrefix(home + "/") { e = "~" + e.dropFirst(home.count) }
        var entries = whitelist?.entries ?? backend.cleanWhitelist().entries
        guard !entries.contains(e) else { return }
        entries.append(e)
        writeWhitelist(entries)
    }

    func removeWhitelist(_ e: String) {
        var entries = whitelist?.entries ?? []
        entries.removeAll { $0 == e }
        writeWhitelist(entries)
    }

    func chooseWhitelistItem() {
        guard let u = env.choose(L("Koru"), true, URL(fileURLWithPath: backend.homePath)) else { return }
        addWhitelist(u.path)
    }

    private func writeWhitelist(_ entries: [String]) {
        guard controller?.operation == nil else { whitelistError = L("Başka bir işlem sürüyor"); return }
        do {
            try backend.setCleanWhitelist(entries)
            whitelistError = nil
        } catch {
            whitelistError = CleanupText.error(error)
        }
        whitelist = backend.cleanWhitelist()
    }
}

// MARK: Görünüm

struct CleanupCleanView: View {
    @ObservedObject var model: CleanupCleanModel
    @ObservedObject var controller: CleanupController

    var body: some View {
        CleanupTrashListView(model: model, controller: controller, title: CleanupSection.clean.title, idleIcon: "sparkles",
                             emptyTitle: L("Temizlenecek bir şey yok"),
                             extraTitle: L("Korunanlar…"), extraAction: { model.openWhitelist() })
            .sheet(isPresented: $model.showWhitelist) {
                CleanupWhitelistSheet(model: model)
            }
    }
}

/// Temizle'nin korunan yolları
struct CleanupWhitelistSheet: View {
    @ObservedObject var model: CleanupCleanModel
    @State private var typed = ""

    private var entries: [String] { model.whitelist?.entries ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L("Korunanlar")).font(.system(size: 15, weight: .bold))
                Spacer()
                Button(L("Kapat")) { model.showWhitelist = false }.keyboardShortcut(.cancelAction)
            }
            Text(L("Ayrıca kurulu bir Mole varsa bu liste onunla ortaktır."))
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(entries, id: \.self) { e in
                        HStack(spacing: 8) {
                            Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(.white.opacity(0.4))
                            Text(e).font(.system(size: 12)).lineLimit(1).truncationMode(.middle).help(e)
                            if MoleService.cleanWhitelistDefaults.contains(e) { CleanupBadge(text: L("varsayılan")) }
                            Spacer(minLength: 8)
                            Button { model.removeWhitelist(e) } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.5))
                            }
                            .buttonStyle(.plain)
                            .help(L("Listeden çıkar"))
                            .accessibilityLabel(L("Listeden çıkar: %@", e))
                        }
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        Divider().opacity(0.25)
                    }
                    if entries.isEmpty {
                        Text(L("Liste boş")).font(.system(size: 12)).foregroundStyle(.white.opacity(0.45)).padding(12)
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.05)))
            HStack(spacing: 8) {
                TextField(L("~/Library/Caches/örnek"), text: $typed)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { add() }
                Button(L("Ekle")) { add() }.disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
                Button(L("Seç…")) { model.chooseWhitelistItem() }
            }
            if let e = model.whitelistError {
                Text(e).font(.system(size: 11)).foregroundStyle(.orange)
            }
        }
        .padding(18)
        .frame(width: 480, height: 400)
        .background(Color(white: 0.13))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .tint(Brand.red)
    }

    private func add() {
        model.addWhitelist(typed)
        typed = ""
    }
}
