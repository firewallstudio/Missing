import AppKit
import SwiftUI

// MARK: - Temizlik › Proje artıkları
//
// `purge --dry-run` sonucunu projelere göre gösterir (node_modules, target, …). Seçilenler
// Temizle ile aynı yoldan Çöp Sepeti'ne gider. Son 7 günde değişen projeleri Mole listelemez.

@MainActor
final class CleanupPurgeModel: CleanupTrashListModel {
    @Published private(set) var scan: MolePurgeScan?
    @Published var showPaths = false
    @Published private(set) var paths: MoleConfigFile?
    @Published private(set) var pathsError: String?

    private var artifactsByID: [String: MolePurgeArtifact] = [:]
    private var found = 0

    init(backend: CleanupBackend) { super.init(backend: backend, section: .purge) }

    override func performScan(progress: @escaping (String) -> Void) async throws -> [CleanupListGroup] {
        found = 0
        let s = try await backend.scanPurge(progress: { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.found += 1
                progress(L("%d artık bulundu", self.found))
            }
        })
        scan = s
        artifactsByID = Dictionary(s.artifacts.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return Self.groups(for: s, home: backend.homePath, now: env.now())
    }

    override func performMove(_ ids: [String], progress: @escaping (Int, Int) -> Void) async throws -> MoleTrashReport {
        let artifacts = ids.compactMap { artifactsByID[$0] }.filter { $0.isSelectable && $0.path != nil }
        return try await backend.trashPurgeArtifacts(artifacts, progress: progress)
    }

    static func groups(for s: MolePurgeScan, home: String, now: Date) -> [CleanupListGroup] {
        s.projects.map { p in
            CleanupListGroup(
                id: "project:" + p.path,
                title: CleanupText.tilde(p.path, home: home),
                tooltip: p.path,
                rows: p.artifacts.map { a in
                    CleanupListRow(
                        id: a.id,
                        title: a.name,
                        detail: nil,
                        tooltip: a.path ?? a.displayPath,
                        bytes: a.approximateBytes,
                        sizeText: a.approximateBytes.map { CleanupText.size($0) } ?? "—",
                        extra: a.isSelectable ? CleanupText.age(a.modified, now: now) : nil,
                        selectable: a.isSelectable,
                        badge: a.isSelectable ? (a.isCloudSynced ? L("bulutta") : nil)
                            : (a.path == nil ? L("doğrulanamadı") : L("korunuyor")),
                        icon: "shippingbox")
                })
        }
    }

    // MARK: Taranan klasörler (purge_paths)

    func openPaths() {
        pathsError = nil
        paths = backend.purgePaths()
        showPaths = true
    }

    func addPath() {
        guard let u = env.choose(L("Ekle"), false, URL(fileURLWithPath: backend.homePath)) else { return }
        let home = backend.homePath
        var p = u.path
        if p.hasPrefix(home + "/") { p = "~" + p.dropFirst(home.count) }
        var entries = paths?.entries ?? []
        guard !entries.contains(p) else { return }
        entries.append(p)
        write(entries)
    }

    func removePath(_ p: String) {
        var entries = paths?.entries ?? []
        entries.removeAll { $0 == p }
        write(entries)
    }

    private func write(_ entries: [String]) {
        guard controller?.operation == nil else { pathsError = L("Başka bir işlem sürüyor"); return }
        do {
            try backend.setPurgePaths(entries)
            pathsError = nil
        } catch {
            pathsError = CleanupText.error(error)
        }
        paths = backend.purgePaths()
    }
}

// MARK: Görünüm

struct CleanupPurgeView: View {
    @ObservedObject var model: CleanupPurgeModel
    @ObservedObject var controller: CleanupController

    var body: some View {
        CleanupTrashListView(model: model, controller: controller, title: CleanupSection.purge.title, idleIcon: "shippingbox",
                             emptyTitle: L("Proje artığı bulunmadı"),
                             extraTitle: L("Taranan klasörler…"), extraAction: { model.openPaths() },
                             footnote: L("Son 7 günde değişen projeler listelenmez."))
            .sheet(isPresented: $model.showPaths) {
                CleanupPurgePathsSheet(model: model)
            }
    }
}

struct CleanupPurgePathsSheet: View {
    @ObservedObject var model: CleanupPurgeModel

    private var entries: [String] { model.paths?.entries ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L("Taranan klasörler")).font(.system(size: 15, weight: .bold))
                Spacer()
                Button(L("Kapat")) { model.showPaths = false }.keyboardShortcut(.cancelAction)
            }
            if model.paths?.exists == false {
                Text(L("Liste yok: ilk taramada proje klasörleri kendiliğinden bulunur."))
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            } else {
                Text(L("Ayrıca kurulu bir Mole varsa bu liste onunla ortaktır."))
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(entries, id: \.self) { e in
                        HStack(spacing: 8) {
                            Image(systemName: "folder").font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                            Text(e).font(.system(size: 12)).lineLimit(1).truncationMode(.middle).help(e)
                            Spacer(minLength: 8)
                            Button { model.removePath(e) } label: {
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
            HStack {
                Button(L("Klasör ekle…")) { model.addPath() }
                Spacer()
                if let e = model.pathsError { Text(e).font(.system(size: 11)).foregroundStyle(.orange) }
            }
        }
        .padding(18)
        .frame(width: 460, height: 360)
        .background(Color(white: 0.13))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .tint(Brand.red)
    }
}
