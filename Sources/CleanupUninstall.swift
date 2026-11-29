import AppKit
import SwiftUI

// MARK: - Temizlik › Uygulama kaldır
//
// Liste ilk açılışta yüklenir. Bir uygulama seçilince Mole'nin planı (dry-run) gelir. Missing'in
// reddettiği uygulamalar listede kalır, düğme yerine nedeni görünür. Aynı anda tek kaldırma.

@MainActor
final class CleanupUninstallModel: CleanupSectionModel {
    enum ListState: Equatable { case idle, loading, loaded, failed(String) }
    enum PlanState {
        case none
        case loading
        /// Başka bir işlem sürüyor; bitince yeniden denenir
        case waitingBusy
        case loaded(MoleUninstallPlan)
        case failed(String)
    }
    enum RunState {
        case idle
        /// done: taşındığı görülen öğe sayısı, total: plandaki öğe sayısı, last: son taşınan öğenin adı
        case running(app: MoleInstalledApp, done: Int, total: Int, last: String?)
        case finished(app: MoleInstalledApp, outcome: MoleUninstallOutcome)
    }
    enum Sort: String { case name, size }

    @Published private(set) var listState: ListState = .idle
    @Published private(set) var apps: [MoleInstalledApp] = []
    @Published var filter = ""
    @Published var sort: Sort = .name
    @Published private(set) var selectedID: String?
    @Published private(set) var plan: PlanState = .none
    @Published private(set) var run: RunState = .idle
    /// Test: liste kaç kez yüklendi
    private(set) var loadCount = 0

    private var refusals: [String: MoleUninstallRefusal] = [:]
    private var icons: [String: NSImage] = [:]
    private var planTask: Task<Void, Never>?

    func onShow() {
        if listState == .idle { loadApps() }
        // Plan yüklenirken sekmeden çıkıldıysa yeniden yükle
        if case .none = plan, let app = selectedApp, !isRunning { loadPlan(app) }
    }

    func loadApps() {
        guard listState != .loading else { return }
        listState = .loading
        Task { [weak self] in
            guard let self else { return }
            do {
                let list = try await self.backend.installedApps()
                self.apps = list
                self.refusals = [:]
                for a in list { if let r = self.backend.uninstallRefusal(for: a) { self.refusals[a.id] = r } }
                self.listState = .loaded
                self.loadCount += 1
                if let id = self.selectedID, !list.contains(where: { $0.id == id }) {
                    self.selectedID = nil
                    self.plan = .none
                }
            } catch {
                self.listState = .failed(CleanupText.error(error))
            }
        }
    }

    var visibleApps: [MoleInstalledApp] {
        let q = filter.trimmingCharacters(in: .whitespaces).lowercased()
        let list = q.isEmpty ? apps : apps.filter { $0.name.lowercased().contains(q) || $0.bundleID.lowercased().contains(q) }
        switch sort {
        case .name: return list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .size: return list.sorted { ($0.approximateBytes ?? -1) > ($1.approximateBytes ?? -1) }
        }
    }

    var selectedApp: MoleInstalledApp? { apps.first { $0.id == selectedID } }

    func refusal(for app: MoleInstalledApp) -> MoleUninstallRefusal? { refusals[app.id] }

    func icon(for app: MoleInstalledApp) -> NSImage {
        if let i = icons[app.path] { return i }
        let i = env.appIcon(app.path)
        icons[app.path] = i
        return i
    }

    static func sourceBadge(_ app: MoleInstalledApp) -> String? {
        if app.isHomebrew { return "Homebrew" }
        if FileManager.default.fileExists(atPath: app.path + "/Contents/_MASReceipt/receipt") { return "App Store" }
        return nil
    }

    // MARK: Plan

    func select(_ app: MoleInstalledApp) {
        guard selectedID != app.id else { return }
        selectedID = app.id
        // Seçimde ret nedenini tazele (uygulama bu arada açılmış / kapanmış olabilir)
        if let r = backend.uninstallRefusal(for: app) { refusals[app.id] = r } else { refusals[app.id] = nil }
        planTask?.cancel()
        loadPlan(app)
    }

    private func loadPlan(_ app: MoleInstalledApp) {
        guard begin(.uninstall, .scan) else { plan = .waitingBusy; return }
        plan = .loading
        planTask = Task { [weak self] in
            guard let self else { return }
            do {
                let p = try await self.backend.uninstallPlan(app)
                if self.selectedID == app.id && !Task.isCancelled { self.plan = .loaded(p) }
            } catch {
                if self.selectedID == app.id {
                    if (error as? MoleError) == .busy { self.plan = .waitingBusy }
                    else if CleanupTrashListModel.isCancel(error) || Task.isCancelled { self.plan = .none }
                    else { self.plan = .failed(CleanupText.error(error)) }
                }
            }
            self.planTask = nil
            self.end(.uninstall)
        }
    }

    func cancelPlanLoad() {
        guard case .loading = plan else { return }
        planTask?.cancel()
    }

    func retryIfWaiting() {
        if case .waitingBusy = plan, let app = selectedApp { loadPlan(app) }
    }

    func retryPlan() {
        if let app = selectedApp { loadPlan(app) }
    }

    /// Plandaki Çöp Sepeti'ne gidecek satırlar
    static func removedRows(_ p: MoleUninstallPlan) -> [MoleUninstallPlan.Row] {
        p.rows.filter { $0.kind == .app || $0.kind == .leftover || $0.kind == .personalDataRemoved }
    }

    static func totalBytes(_ p: MoleUninstallPlan) -> Int64 {
        removedRows(p).compactMap { $0.sizeText.flatMap(MoleParsers.parseHumanSize) }.reduce(0, +)
    }

    // MARK: Kaldırma

    var isRunning: Bool { if case .running = run { return true } else { return false } }

    func requestUninstall() {
        guard let app = selectedApp, case .loaded(let p) = plan, refusal(for: app) == nil, !isRunning else { return }
        let n = Self.removedRows(p).count
        confirm(CleanupConfirmation(
            title: L("%@ kaldırılsın mı?", app.name),
            message: L("Uygulama ve listelenen %d öğe Çöp Sepeti'ne taşınır. Giriş öğesi ve Dock simgesi de kaldırılır; Dock kısa süre yeniden başlayabilir.", n),
            confirmTitle: L("Kaldır"))) { [weak self] ok in
            if ok { self?.uninstallNow(app) }
        }
    }

    func uninstallNow(_ app: MoleInstalledApp) {
        guard !isRunning, refusal(for: app) == nil else { return }
        guard begin(.uninstall, .mutation) else { return }
        var total = 0
        if case .loaded(let p) = plan, p.app.id == app.id { total = Self.removedRows(p).count }
        run = .running(app: app, done: 0, total: total, last: nil)
        Task { [weak self] in
            guard let self else { return }
            let outcome = await self.backend.uninstall(app, progress: { [weak self] line in
                MainActor.assumeIsolated {
                    guard let self, case .running(let a, let done, let total, _) = self.run,
                          let name = Self.movedItemName(line) else { return }
                    self.run = .running(app: a, done: done + 1, total: max(total, done + 1), last: name)
                }
            })
            self.run = .finished(app: app, outcome: outcome)
            self.end(.uninstall)
            self.plan = .none
            if case .done = outcome { self.selectedID = nil }
            // Liste tazelenir (kaldırılan uygulama düşer)
            self.loadApps()
        }
    }

    /// Mole'nin bir satırı bir öğenin taşındığını söylüyorsa o öğenin adı; çevrilemeyen satırlar gösterilmez
    static func movedItemName(_ raw: String) -> String? {
        let t = MoleParsers.stripANSI(raw).trimmingCharacters(in: .whitespaces)
        guard t.hasPrefix("✓") else { return nil }
        guard let start = t.range(of: "~/") ?? t.range(of: "/") else { return nil }
        var path = String(t[start.lowerBound...])
        if let r = path.range(of: " to ", options: .backwards) { path = String(path[..<r.lowerBound]) }
        path = path.trimmingCharacters(in: .whitespaces)
        let name = (path as NSString).lastPathComponent
        return name.isEmpty || name == "/" || name == "~" ? nil : name
    }

    func dismissResult() {
        guard case .finished(let app, _) = run else { return }
        run = .idle
        if selectedID == app.id { plan = .none; loadPlan(app) }
    }
}

// MARK: Görünüm

struct CleanupUninstallView: View {
    @ObservedObject var model: CleanupUninstallModel
    @ObservedObject var controller: CleanupController
    @FocusState private var filterFocused: Bool

    var body: some View {
        CleanupPanel {
            if model.apps.isEmpty, case .failed(let e) = model.listState {
                CleanupEmptyState(icon: "exclamationmark.triangle", title: e) {
                    Button(L("Yeniden dene")) { model.loadApps() }
                }
            } else if model.apps.isEmpty && model.listState != .loaded {
                CleanupEmptyState(icon: nil, title: L("Uygulamalar okunuyor…")) { EmptyView() }
            } else {
                HStack(spacing: 0) {
                    list.frame(width: 214)
                    Divider().opacity(0.4)
                    detail.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .background(
            Button("") { filterFocused = true }
                .keyboardShortcut("f", modifiers: .command)
                .opacity(0).allowsHitTesting(false).accessibilityHidden(true)
        )
    }

    // MARK: Liste

    private var list: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                    TextField(L("Ara"), text: $model.filter)
                        .textFieldStyle(.plain).font(.system(size: 12))
                        .focused($filterFocused)
                }
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.white.opacity(0.08)))
                Menu {
                    Picker("", selection: $model.sort) {
                        Text(L("Ada göre")).tag(CleanupUninstallModel.Sort.name)
                        Text(L("Boyuta göre")).tag(CleanupUninstallModel.Sort.size)
                    }
                    .pickerStyle(.inline).labelsHidden()
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden)
                .frame(width: 24)
                .help(L("Sırala"))
                .accessibilityLabel(L("Sırala"))
            }
            .padding(10)
            Divider().opacity(0.4)
            ScrollView {
                LazyVStack(spacing: 1) {
                    ForEach(model.visibleApps) { app in appRow(app) }
                }
                .padding(6)
            }
            if model.listState == .loading {
                HStack(spacing: 6) { ProgressView().controlSize(.mini); Text(L("Yenileniyor…")) }
                    .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)).padding(6)
            }
        }
    }

    private func appRow(_ app: MoleInstalledApp) -> some View {
        let selected = model.selectedID == app.id
        let refusal = model.refusal(for: app)
        return Button { model.select(app) } label: {
            HStack(spacing: 8) {
                Image(nsImage: model.icon(for: app)).resizable().frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name).font(.system(size: 12, weight: selected ? .semibold : .regular)).lineLimit(1)
                    HStack(spacing: 4) {
                        Text(app.approximateBytes.map { CleanupText.size($0) } ?? "—")
                            .font(.system(size: 10.5).monospacedDigit()).foregroundStyle(.white.opacity(0.45))
                        if let b = CleanupUninstallModel.sourceBadge(app) { CleanupBadge(text: b) }
                    }
                }
                Spacer(minLength: 4)
                if refusal != nil {
                    Image(systemName: "lock.fill").font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.35))
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(selected ? Brand.red.opacity(0.85) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(refusal.map(CleanupText.refusal) ?? app.path)
    }

    // MARK: Ayrıntı

    @ViewBuilder private var detail: some View {
        switch model.run {
        case .running(let app, let done, let total, let last):
            CleanupProgressBlock(title: L("%@ kaldırılıyor…", app.name),
                                 detail: last.map { L("%@ taşındı · %d / %d", $0, done, total) } ?? " ",
                                 fraction: total > 0 ? Double(done) / Double(total) : nil, onCancel: nil)
        case .finished(let app, let outcome):
            CleanupUninstallResultView(app: app, outcome: outcome, home: model.backend.homePath, env: controller.env) {
                model.dismissResult()
            }
        case .idle:
            if let app = model.selectedApp {
                planView(app)
            } else {
                CleanupEmptyState(icon: "xmark.app", title: nil) { EmptyView() }
            }
        }
    }

    @ViewBuilder private func planView(_ app: MoleInstalledApp) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: model.icon(for: app)).resizable().frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                    Text(CleanupText.tilde(app.path, home: model.backend.homePath)).font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.45)).lineLimit(1).truncationMode(.middle).help(app.path)
                }
                Spacer(minLength: 6)
                if case .loaded(let p) = model.plan, !p.warnings.isEmpty {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        .help(L("Bu uygulama için bir uyarı var; kaldırmadan önce dosyaları gözden geçir"))
                        .accessibilityLabel(L("Uyarı"))
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            Divider().opacity(0.4)
            switch model.plan {
            case .none, .loading:
                CleanupEmptyState(icon: nil, title: nil) { EmptyView() }
            case .waitingBusy:
                CleanupEmptyState(icon: "hourglass", title: controller.busyReason(for: .uninstall) ?? L("Başka bir işlem sürüyor")) {
                    Button(L("Yeniden dene")) { model.retryPlan() }.disabled(controller.operation != nil)
                }
            case .failed(let e):
                CleanupEmptyState(icon: "exclamationmark.triangle", title: e) {
                    Button(L("Yeniden dene")) { model.retryPlan() }
                }
            case .loaded(let p):
                planRows(p)
                Divider().opacity(0.4)
                actionBar(app, p)
            }
        }
    }

    private func planRows(_ p: MoleUninstallPlan) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(p.rows.enumerated()), id: \.offset) { _, r in
                    let removed = r.kind == .app || r.kind == .leftover || r.kind == .personalDataRemoved
                    HStack(spacing: 8) {
                        Image(systemName: r.kind == .app ? "app" : "doc").font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.45)).frame(width: 14)
                        VStack(alignment: .leading, spacing: 0) {
                            Text((r.displayPath as NSString).lastPathComponent).font(.system(size: 11.5)).lineLimit(1).truncationMode(.middle)
                            Text((r.displayPath as NSString).deletingLastPathComponent).font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.4)).lineLimit(1).truncationMode(.middle)
                        }
                        .help(r.path ?? r.displayPath)
                        Spacer(minLength: 8)
                        if let b = Self.badge(r.kind) { CleanupBadge(text: b) }
                        Text(r.sizeText.flatMap(MoleParsers.parseHumanSize).map { CleanupText.size($0) } ?? "—")
                            .font(.system(size: 11).monospacedDigit()).foregroundStyle(.white.opacity(0.7))
                            .frame(width: 64, alignment: .trailing)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 4)
                    .opacity(removed ? 1 : 0.5)
                }
            }
            .padding(.vertical, 4)
        }
    }

    static func badge(_ k: MoleUninstallPlan.Row.Kind) -> String? {
        switch k {
        case .app, .leftover: return nil
        case .personalDataRemoved: return L("kişisel veri")
        case .system: return L("yönetici gerekir")
        case .reviewOnly: return L("yalnız inceleme")
        case .personalDataKept: return L("korunur")
        }
    }

    private func actionBar(_ app: MoleInstalledApp, _ p: MoleUninstallPlan) -> some View {
        let n = CleanupUninstallModel.removedRows(p).count
        let busy = controller.busyReason(for: .uninstall)
        return HStack(spacing: 10) {
            Text(L("%@ · %@", CleanupText.items(n), CleanupText.size(CleanupUninstallModel.totalBytes(p))))
                .font(.system(size: 12, weight: .medium).monospacedDigit())
            Spacer()
            if let r = model.refusal(for: app) {
                Label(CleanupText.refusal(r), systemImage: "lock.fill")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.6))
            } else {
                Button(L("Kaldır…")) { model.requestUninstall() }
                    .buttonStyle(.borderedProminent)
                    .disabled(busy != nil || model.isRunning)
                    .help(busy ?? "")
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
    }
}

/// Kaldırma sonucu
struct CleanupUninstallResultView: View {
    let app: MoleInstalledApp
    let outcome: MoleUninstallOutcome
    let home: String
    let env: CleanupEnvironment
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: icon.0).font(.system(size: 22)).foregroundStyle(icon.1)
                Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(2)
            }
            if let files = report?.files, !files.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(files.enumerated()), id: \.offset) { _, f in
                            HStack(spacing: 8) {
                                Image(systemName: f.succeeded ? "checkmark" : "exclamationmark.triangle.fill")
                                    .font(.system(size: 10)).foregroundStyle(f.succeeded ? Color.green : Color.orange)
                                Text(CleanupText.tilde(f.path, home: home)).font(.system(size: 11)).lineLimit(1).truncationMode(.middle)
                                    .foregroundStyle(.white.opacity(0.7)).help(f.path)
                                Spacer(minLength: 6)
                                if !f.succeeded { CleanupBadge(text: L("taşınamadı"), color: .orange) }
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            if case .done = outcome {
                HStack(spacing: 8) {
                    Image(systemName: "trash").foregroundStyle(.white.opacity(0.5))
                    Text(L("Yer, Çöp Sepeti boşaltılınca açılır")).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.65))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 10) {
                Spacer()
                if case .done = outcome { Button(L("Çöp Sepeti'ni aç")) { env.openTrash() } }
                Button(L("Tamam"), action: onDismiss)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var report: MoleUninstallReport? {
        switch outcome {
        case .done(let r): return r
        case .failed(_, let r): return r
        default: return nil
        }
    }

    private var title: String {
        switch outcome {
        case .done: return L("%@ kaldırıldı", app.name)
        case .needsAdmin: return L("Yönetici izni gerekti; durduruldu")
        case .cancelled: return L("Vazgeçildi")
        case .refused(let r): return CleanupText.refusal(r)
        case .failed(let e, _): return e.localizedDescription
        }
    }

    private var icon: (String, Color) {
        switch outcome {
        case .done(let r): return r.files.allSatisfy(\.succeeded) ? ("checkmark.circle.fill", .green) : ("checkmark.circle", .orange)
        case .cancelled: return ("minus.circle", .white.opacity(0.5))
        default: return ("exclamationmark.triangle.fill", .orange)
        }
    }
}
