import AppKit
import SwiftUI

// MARK: - Temizlik › Disk analizi
//
// Bölüm ilk açılınca ev klasörünü tarar (öncesinde değil). Klasöre tıklayınca içine girer;
// yeni tarama eskisini iptal eder. Seçilenleri Missing Çöp Sepeti'ne taşır; köprü tehlikeli
// hedefleri reddeder, nedeni gösterilir.

@MainActor
final class CleanupAnalyzeModel: CleanupSectionModel {
    enum Mode: String { case entries, largeFiles }

    struct Item: Identifiable, Equatable {
        var id: String { path }
        var name: String
        var path: String
        var bytes: Int64
        var isDirectory: Bool
        var scanStatus: String?
    }

    @Published private(set) var result: MoleAnalyzeResult?
    @Published private(set) var currentPath: String?
    @Published private(set) var loadingPath: String?
    @Published private(set) var errorText: String?
    @Published private(set) var history: [String] = []
    @Published var mode: Mode = .entries
    @Published var selection: Set<String> = []
    @Published private(set) var moving = false
    @Published private(set) var lastReport: MoleTrashReport?
    @Published private(set) var notice: String?

    private var task: Task<Void, Never>?
    private var generation = 0
    private var started = false

    func onShow() {
        guard !started else { return }
        started = true
        load(backend.homePath, push: false)
    }

    var isLoading: Bool { loadingPath != nil }

    func load(_ path: String, push: Bool = true) {
        // Geçmişe yalnız tarama başarılı olunca eklenir (iptal edilen gezinme geri listesini bozmasın)
        let from = push ? currentPath : nil
        generation += 1
        let gen = generation
        task?.cancel()
        loadingPath = path
        errorText = nil
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let r = try await self.backend.analyze(path: path)
                guard gen == self.generation else { return }
                if let from, from != path { self.history.append(from) }
                self.result = r
                self.currentPath = path
                self.selection = []
                self.loadingPath = nil
            } catch {
                guard gen == self.generation else { return }
                self.loadingPath = nil
                if !CleanupTrashListModel.isCancel(error) { self.errorText = CleanupText.error(error) }
            }
        }
    }

    /// Süren taramayı iptal eder (sekmeden çıkınca)
    func cancelLoad() {
        guard loadingPath != nil else { return }
        generation += 1
        task?.cancel()
        backend.cancelAnalyze()
        loadingPath = nil
        if result == nil { started = false }
    }

    func open(_ item: Item) {
        guard item.isDirectory else { return }
        load(item.path)
    }

    func back() {
        guard let p = history.popLast() else { return }
        load(p, push: false)
    }

    var canGoUp: Bool { (currentPath ?? "/") != "/" }

    func up() {
        guard let c = currentPath, c != "/" else { return }
        load((c as NSString).deletingLastPathComponent)
    }

    func chooseFolder() {
        let start = URL(fileURLWithPath: currentPath ?? backend.homePath)
        guard let u = env.choose(L("Analiz et"), false, start) else { return }
        load(MoleService.normalize(u.path))
    }

    // MARK: Liste

    var items: [Item] {
        guard let r = result else { return [] }
        switch mode {
        case .entries:
            return r.entries.map { Item(name: $0.name, path: $0.path, bytes: $0.bytes, isDirectory: $0.isDirectory, scanStatus: $0.scanStatus) }
                .sorted { $0.bytes > $1.bytes }
        case .largeFiles:
            return r.largeFiles.map { Item(name: $0.name, path: $0.path, bytes: $0.bytes, isDirectory: false, scanStatus: nil) }
                .sorted { $0.bytes > $1.bytes }
        }
    }

    var maxBytes: Int64 { max(1, items.map(\.bytes).max() ?? 1) }

    private var allItems: [Item] {
        guard let r = result else { return [] }
        return r.entries.map { Item(name: $0.name, path: $0.path, bytes: $0.bytes, isDirectory: $0.isDirectory, scanStatus: $0.scanStatus) }
            + r.largeFiles.map { Item(name: $0.name, path: $0.path, bytes: $0.bytes, isDirectory: false, scanStatus: nil) }
    }

    var selectedItems: [Item] {
        var seen = Set<String>()
        return allItems.filter { selection.contains($0.path) && seen.insert($0.path).inserted }
    }

    var selectedBytes: Int64 {
        let paths = selectedItems.map(\.path)
        // İç içe seçimde iç öğe sayılmaz
        return selectedItems.filter { i in !paths.contains { $0 != i.path && i.path.hasPrefix($0 + "/") } }.reduce(0) { $0 + $1.bytes }
    }

    func toggle(_ item: Item) {
        if selection.contains(item.path) { selection.remove(item.path) } else { selection.insert(item.path) }
    }

    func reveal(_ paths: [String]) { env.reveal(paths.map { URL(fileURLWithPath: $0) }) }

    // MARK: Çöp Sepeti

    func requestTrash(_ only: [Item]? = nil) {
        let list = only ?? selectedItems
        guard !list.isEmpty, !moving else { return }
        let bytes = only == nil ? selectedBytes : list.reduce(0) { $0 + $1.bytes }
        confirm(CleanupConfirmation(title: L("%@ (%@) Çöp Sepeti'ne taşınsın mı?", CleanupText.items(list.count), CleanupText.size(bytes)),
                                    message: L("Çöp Sepeti'nden geri alınabilir. Yer, Çöp Sepeti boşaltılınca açılır."),
                                    confirmTitle: L("Taşı"))) { [weak self] ok in
            if ok { self?.trashNow(list.map(\.path)) }
        }
    }

    func trashNow(_ paths: [String]) {
        guard !paths.isEmpty, !moving else { return }
        guard begin(.analyze, .mutation) else { notice = L("Başka bir işlem sürüyor"); return }
        moving = true
        notice = nil
        Task { [weak self] in
            guard let self else { return }
            do {
                let r = try await self.backend.trash(urls: paths.map { URL(fileURLWithPath: $0) })
                self.lastReport = r
            } catch {
                self.notice = CleanupText.error(error)
            }
            self.moving = false
            self.end(.analyze)
            self.selection = []
            if let c = self.currentPath { self.load(c, push: false) }
        }
    }

    func dismissReport() { lastReport = nil; notice = nil }
}

// MARK: Görünüm

struct CleanupAnalyzeView: View {
    @ObservedObject var model: CleanupAnalyzeModel
    @ObservedObject var controller: CleanupController

    private var home: String { model.backend.homePath }

    var body: some View {
        CleanupPanel {
            pathBar
            Divider().opacity(0.4)
            if let r = model.lastReport { reportBanner(r); Divider().opacity(0.4) }
            if let n = model.notice, model.lastReport == nil { noticeBanner(n); Divider().opacity(0.4) }
            content
            Divider().opacity(0.4)
            actionBar
        }
    }

    // MARK: Yol çubuğu

    private var pathBar: some View {
        HStack(spacing: 6) {
            Button { model.back() } label: { Image(systemName: "chevron.left") }
                .disabled(model.history.isEmpty).help(L("Geri")).accessibilityLabel(L("Geri"))
            Button { model.up() } label: { Image(systemName: "arrow.up") }
                .disabled(!model.canGoUp).help(L("Üst klasör")).accessibilityLabel(L("Üst klasör"))
            crumbs
            Spacer(minLength: 6)
            if model.isLoading { ProgressView().controlSize(.small) }
            Picker("", selection: $model.mode) {
                Text(L("Klasör")).tag(CleanupAnalyzeModel.Mode.entries)
                Text(L("Büyük dosyalar")).tag(CleanupAnalyzeModel.Mode.largeFiles)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            Button { model.chooseFolder() } label: { Image(systemName: "folder.badge.plus") }
                .help(L("Başka bir klasörü analiz et")).accessibilityLabel(L("Başka bir klasörü analiz et"))
        }
        .controlSize(.small)
        .padding(.horizontal, 12).padding(.vertical, 9)
    }

    private var crumbs: some View {
        let path = model.loadingPath ?? model.currentPath ?? home
        var parts: [(String, String)] = []   // (ad, yol)
        if path == home || path.hasPrefix(home + "/") {
            parts.append(("~", home))
            var acc = home
            for c in path.dropFirst(home.count).split(separator: "/") { acc += "/" + c; parts.append((String(c), acc)) }
        } else {
            parts.append(("/", "/"))
            var acc = ""
            for c in path.split(separator: "/") { acc += "/" + c; parts.append((String(c), acc)) }
        }
        let shown = parts.count > 4 ? Array(parts.suffix(3)) : parts
        return HStack(spacing: 2) {
            if parts.count > 4 {
                Text("…").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.4))
                Image(systemName: "chevron.compact.right").font(.system(size: 9)).foregroundStyle(.white.opacity(0.3))
            }
            ForEach(Array(shown.enumerated()), id: \.offset) { i, p in
                if i > 0 { Image(systemName: "chevron.compact.right").font(.system(size: 9)).foregroundStyle(.white.opacity(0.3)) }
                Button { if p.1 != path { model.load(p.1) } } label: {
                    if p.0 == "~" {
                        Image(systemName: "house.fill").font(.system(size: 10.5))
                    } else {
                        Text(p.0).font(.system(size: 11.5, weight: i == shown.count - 1 ? .semibold : .regular))
                            .lineLimit(1).truncationMode(.middle)
                            .layoutPriority(i == shown.count - 1 ? 1 : 0)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(i == shown.count - 1 ? 0.95 : 0.6))
                .help(p.1)
                .accessibilityLabel(p.0 == "~" ? L("Ev klasörü") : p.0)
            }
        }
        .frame(maxWidth: 230, alignment: .leading)
    }

    // MARK: İçerik

    @ViewBuilder private var content: some View {
        if model.result == nil {
            if let e = model.errorText {
                CleanupEmptyState(icon: "exclamationmark.triangle", title: e) {
                    Button(L("Yeniden dene")) { model.load(model.loadingPath ?? model.currentPath ?? home, push: false) }
                }
            } else {
                CleanupEmptyState(icon: nil, title: L("Taranıyor…")) { EmptyView() }
            }
        } else if model.items.isEmpty {
            CleanupEmptyState(icon: "folder", title: model.mode == .entries ? L("Klasör boş") : L("Büyük dosya yok")) { EmptyView() }
                .opacity(model.isLoading ? 0.5 : 1)
        } else {
            VStack(spacing: 0) {
                if let e = model.errorText {
                    HStack { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange); Text(e).font(.system(size: 11)); Spacer() }
                        .padding(.horizontal, 14).padding(.vertical, 5)
                }
                summaryLine
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.items) { row($0) }
                    }
                    .padding(.vertical, 3)
                }
            }
            .opacity(model.isLoading ? 0.5 : 1)
            .allowsHitTesting(!model.isLoading)
        }
    }

    private var summaryLine: some View {
        let r = model.result
        var parts: [String] = []
        if let t = r?.totalBytes { parts.append(CleanupText.size(t)) }
        if let f = r?.totalFiles { parts.append(L("%d dosya", Int(f))) }
        return HStack(spacing: 6) {
            Text(parts.joined(separator: " · ")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            if let s = r?.scanStatus, let w = Self.statusWord(s) { CleanupBadge(text: w, color: .orange) }
            Spacer()
        }
        .padding(.horizontal, 14).padding(.top, 6).padding(.bottom, 2)
    }

    static func statusWord(_ s: String) -> String? {
        switch s {
        case "partial": return L("kısmi")
        case "unavailable": return L("okunamadı")
        default: return nil
        }
    }

    private func row(_ item: CleanupAnalyzeModel.Item) -> some View {
        HStack(spacing: 8) {
            CleanupCheckbox(state: model.selection.contains(item.path) ? .on : .off, label: item.name) { model.toggle(item) }
            Image(systemName: item.isDirectory ? "folder.fill" : "doc").font(.system(size: 11.5))
                .foregroundStyle(item.isDirectory ? Color.accentColor.opacity(0.9) : .white.opacity(0.5)).frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                if model.mode == .largeFiles {
                    Text(CleanupText.tilde((item.path as NSString).deletingLastPathComponent, home: home))
                        .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.4)).lineLimit(1).truncationMode(.middle)
                }
            }
            .frame(minWidth: 120, alignment: .leading)
            .help(item.path)
            if let s = item.scanStatus, let w = Self.statusWord(s) { CleanupBadge(text: w, color: .orange) }
            Spacer(minLength: 6)
            CleanupBar(fraction: Double(item.bytes) / Double(model.maxBytes)).frame(width: 90)
            Text(CleanupText.size(item.bytes)).font(.system(size: 11.5).monospacedDigit()).foregroundStyle(.white.opacity(0.8))
                .frame(width: 70, alignment: .trailing)
            Image(systemName: "chevron.right").font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(.white.opacity(item.isDirectory ? 0.4 : 0)).frame(width: 10)
        }
        .padding(.horizontal, 14).padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture { if item.isDirectory { model.open(item) } else { model.toggle(item) } }
        .contextMenu {
            if item.isDirectory { Button(L("Aç")) { model.open(item) } }
            Button(revealTitle) { model.reveal([item.path]) }
            Divider()
            Button(L("Çöp Sepeti'ne taşı…")) { model.requestTrash([item]) }
                .disabled(controller.busyReason(for: .analyze) != nil || model.moving)
        }
        .accessibilityElement(children: .contain)
    }

    private var revealTitle: String { controller.env.revealInFiles() ? L("Dosyalar'da göster") : L("Finder'da göster") }

    // MARK: Banner ve işlem çubuğu

    private func reportBanner(_ r: MoleTrashReport) -> some View {
        let skipped = r.results.filter { !$0.isMoved }
        return HStack(spacing: 8) {
            Image(systemName: r.movedCount > 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(r.movedCount > 0 ? Color.green : Color.orange)
            VStack(alignment: .leading, spacing: 1) {
                Text(L("%@ Çöp Sepeti'ne taşındı · %@", CleanupText.items(r.movedCount), CleanupText.size(r.movedBytes)))
                    .font(.system(size: 11.5, weight: .medium))
                if let first = skipped.first {
                    Text(skipped.count == 1
                         ? L("%@: %@", (first.path as NSString).lastPathComponent, CleanupText.outcome(first.outcome))
                         : L("%@ atlandı", CleanupText.items(skipped.count)))
                        .font(.system(size: 10.5)).foregroundStyle(.orange.opacity(0.9)).lineLimit(1).truncationMode(.middle)
                        .help(skipped.map { "\($0.path): \(CleanupText.outcome($0.outcome))" }.joined(separator: "\n"))
                }
            }
            Spacer()
            if r.movedCount > 0 { Button(L("Çöp Sepeti'ni aç")) { controller.env.openTrash() }.controlSize(.small) }
            Button { model.dismissReport() } label: { Image(systemName: "xmark") }
                .buttonStyle(.plain).foregroundStyle(.white.opacity(0.5))
                .accessibilityLabel(L("Kapat"))
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
        .background(Color.white.opacity(0.03))
    }

    private func noticeBanner(_ n: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(n).font(.system(size: 11.5))
            Spacer()
            Button { model.dismissReport() } label: { Image(systemName: "xmark") }
                .buttonStyle(.plain).foregroundStyle(.white.opacity(0.5)).accessibilityLabel(L("Kapat"))
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
    }

    private var actionBar: some View {
        let busy = controller.busyReason(for: .analyze)
        let n = model.selectedItems.count
        return HStack(spacing: 10) {
            if model.moving {
                ProgressView().controlSize(.small)
                Text(L("Çöp Sepeti'ne taşınıyor…")).font(.system(size: 12))
            } else {
                Text(CleanupText.selection(n, model.selectedBytes))
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(n == 0 ? 0.45 : 1))
            }
            Spacer()
            Button(revealTitle) { model.reveal(model.selectedItems.map(\.path)) }
                .disabled(n == 0)
            Button(L("Çöp Sepeti'ne taşı")) { model.requestTrash() }
                .buttonStyle(.borderedProminent)
                .disabled(n == 0 || busy != nil || model.moving)
                .help(busy ?? "")
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
    }
}
