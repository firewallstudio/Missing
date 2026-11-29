import SwiftUI

// MARK: - Temizlik › İyileştir
//
// Bölüm açılınca görev listesi ve plan (`optimize --dry-run`) yüklenir. "Koru" anahtarı Mole'nin
// iyileştirme beyaz listesini düzenler (korunan görev atlanır). Gerçek çalıştırma onaydan sonra;
// bitince plan yeniden yüklenir.

@MainActor
final class CleanupOptimizeModel: CleanupSectionModel {
    enum PlanState: Equatable { case idle, loading, waitingBusy, loaded, failed(String) }
    enum RunState {
        case idle
        case running(current: String?, done: Set<String>)
        case finished(MoleOptimizeResult)
        case failed(String)
    }

    struct Row: Identifiable, Equatable {
        var id: String
        var title: String
        var description: String
        var state: MoleOptimizeTask.State?
    }

    @Published private(set) var planState: PlanState = .idle
    @Published private(set) var catalog: [MoleOptimizeCatalogTask] = []
    @Published private(set) var plan: MoleOptimizePlan?
    @Published private(set) var protected: Set<String> = []
    @Published private(set) var run: RunState = .idle
    @Published private(set) var whitelistError: String?
    /// Test: plan kaç kez yüklendi
    private(set) var planLoads = 0

    private var task: Task<Void, Never>?

    func onShow() {
        if catalog.isEmpty { catalog = backend.optimizeCatalog() }
        protected = Set(backend.optimizeWhitelist())
        if plan == nil, planState != .loading, !isRunning { loadPlan() }
    }

    var isRunning: Bool { if case .running = run { return true } else { return false } }

    func loadPlan() {
        guard planState != .loading else { return }
        guard begin(.optimize, .scan) else { planState = .waitingBusy; return }
        planState = .loading
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let p = try await self.backend.optimizePlan()
                self.plan = p
                self.planState = .loaded
                self.planLoads += 1
            } catch {
                if (error as? MoleError) == .busy { self.planState = .waitingBusy }
                else if CleanupTrashListModel.isCancel(error) { self.planState = self.plan == nil ? .idle : .loaded }
                else { self.planState = .failed(CleanupText.error(error)) }
            }
            self.task = nil
            self.end(.optimize)
        }
    }

    func cancelPlanLoad() {
        guard planState == .loading else { return }
        task?.cancel()
    }

    func retryIfWaiting() {
        if planState == .waitingBusy { loadPlan() }
    }

    // MARK: Satırlar

    var rows: [Row] {
        let tasks = plan?.tasks ?? []
        var out: [Row] = catalog.map { c in
            let t = tasks.first { $0.id == c.id } ?? tasks.first { $0.title == c.title }
            return Row(id: c.id, title: Self.title(c.id, fallback: c.title), description: Self.detail(c.id, fallback: c.description),
                       state: t?.state)
        }
        // Katalogda olmayan görevler (Mole yeni bir görev eklediyse)
        for t in tasks where !catalog.contains(where: { $0.id == t.id || $0.title == t.title }) {
            out.append(Row(id: t.id ?? t.title, title: L("Diğer görev"), description: "", state: t.state))
        }
        return out
    }

    /// Korunan görev atlanır
    func displayState(_ r: Row) -> MoleOptimizeTask.State? {
        protected.contains(r.id) ? .whitelisted : r.state
    }

    var wouldApplyCount: Int { rows.filter { displayState($0) == .wouldApply }.count }

    func setProtected(_ id: String, _ on: Bool) {
        guard controller?.operation == nil else { whitelistError = L("Başka bir işlem sürüyor"); return }
        var s = protected
        if on { s.insert(id) } else { s.remove(id) }
        // Katalog sırası; katalogda olmayan eski girdiler korunur
        let ordered = catalog.map(\.id).filter { s.contains($0) } + s.subtracting(catalog.map(\.id)).sorted()
        do {
            try backend.setOptimizeWhitelist(ordered)
            whitelistError = nil
        } catch {
            whitelistError = CleanupText.error(error)
        }
        protected = Set(backend.optimizeWhitelist())
    }

    // MARK: Çalıştırma

    func requestOptimize() {
        guard !isRunning, planState == .loaded else { return }
        confirm(CleanupConfirmation(
            title: L("İyileştirme başlasın mı?"),
            message: L("Sistem önbellekleri ve veritabanları yeniden kurulur, bazı servisler yeniden başlar. Kişisel dosyalar silinmez; yönetici gerektiren görevler atlanır."),
            confirmTitle: L("İyileştir"))) { [weak self] ok in
            if ok { self?.runNow() }
        }
    }

    func runNow() {
        guard !isRunning else { return }
        guard begin(.optimize, .mutation) else { return }
        run = .running(current: nil, done: [])
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let r = try await self.backend.optimize(progress: { [weak self] p in
                    MainActor.assumeIsolated {
                        guard let self, case .running(let cur, var done) = self.run else { return }
                        if case .taskStarted(let title, let id) = p {
                            if let cur { done.insert(cur) }
                            self.run = .running(current: id ?? title, done: done)
                        }
                    }
                })
                self.run = .finished(r)
            } catch {
                self.run = .failed(CleanupText.error(error))
            }
            self.task = nil
            self.end(.optimize)
            self.loadPlan()
        }
    }

    func dismissResult() {
        if case .running = run { return }
        run = .idle
    }

    /// Başarısız görevlerin adları
    func failedTitles(_ r: MoleOptimizeResult) -> [String] {
        let ids = Set(r.failedTaskIDs)
        var names = catalog.filter { ids.contains($0.id) }.map { Self.title($0.id, fallback: $0.title) }
        names += r.tasks.filter { $0.state == .failed && !ids.contains($0.id ?? "") }.map { t in
            t.id.map { Self.title($0, fallback: t.title) } ?? L("Diğer görev")
        }
        return names
    }

    // MARK: Görev adları (Mole'nin İngilizce adlarının karşılıkları)

    static func title(_ id: String, fallback: String) -> String {
        switch id {
        case "cache_refresh": return L("Finder önbelleği")
        case "saved_state_cleanup": return L("Uygulama durumları")
        case "fix_broken_configs": return L("Bozuk tercih dosyaları")
        case "network_optimization": return L("DNS önbelleği")
        case "sqlite_vacuum": return L("Veritabanı sıkıştırma")
        case "prevent_network_dsstore": return L(".DS_Store engelleme")
        case "legacy_overrides_audit": return L("Eski ayar kalıntıları")
        case "network_stack_optimize": return L("Ağ yığını")
        case "disk_permissions_repair": return L("İzin onarımı")
        case "spotlight_index_optimize": return L("Spotlight dizini")
        case "spotlight_orphan_rules_cleanup": return L("Spotlight artık kuralları")
        case "periodic_maintenance": return L("Dönemsel bakım")
        case "shared_file_list_repair": return L("Paylaşılan dosya listeleri")
        case "disk_verify": return L("Disk sağlığı")
        case "login_items_audit": return L("Giriş öğeleri")
        case "quarantine_cleanup": return L("Karantina geçmişi")
        case "launch_agents_cleanup": return L("Başlatma ajanları")
        case "notification_cleanup": return L("Bildirimler")
        case "coreduet_cleanup": return L("Kullanım verileri")
        default: return L("Diğer görev")
        }
    }

    static func detail(_ id: String, fallback: String) -> String {
        switch id {
        case "cache_refresh": return L("QuickLook küçük resimlerini ve simge önbelleğini yeniler")
        case "saved_state_cleanup": return L("30 günden eski kayıtlı uygulama durumlarını siler")
        case "fix_broken_configs": return L("Bozuk tercih dosyalarını onarır")
        case "network_optimization": return L("DNS önbelleğini yeniler")
        case "sqlite_vacuum": return L("Mail, Safari ve Mesajlar veritabanlarını sıkıştırır (uygulamalar açıksa atlar)")
        case "prevent_network_dsstore": return L("Ağ ve USB disklerde .DS_Store yazılmasını kalıcı olarak kapatır")
        case "legacy_overrides_audit": return L("Eski ince ayar araçlarının bıraktığı gizli App Nap ve disk görüntüsü ayarlarını kaldırır")
        case "network_stack_optimize": return L("Ağ sorunları için yönlendirme tablosunu ve ARP önbelleğini temizler")
        case "disk_permissions_repair": return L("Kullanıcı klasörü izin sorunlarını düzeltir")
        case "spotlight_index_optimize": return L("Arama yavaşsa dizini yeniden kurar")
        case "spotlight_orphan_rules_cleanup": return L("Artık yüklü olmayan uygulamaların Spotlight kurallarını kaldırır")
        case "periodic_maintenance": return L("macOS'in günlük / haftalık / aylık bakım betiklerini gecikmişse çalıştırır")
        case "shared_file_list_repair": return L("Bozuk Finder favorilerini ve son belgeleri onarır")
        case "disk_verify": return L("Dosya sistemi bütünlüğünü denetler")
        case "login_items_audit": return L("Bozuk giriş öğelerini denetler")
        case "quarantine_cleanup": return L("Gatekeeper indirme geçmişini temizler")
        case "launch_agents_cleanup": return L("Programı artık olmayan LaunchAgent'ları bildirir")
        case "notification_cleanup": return L("Eski bildirimleri temizleyip veritabanını küçültür")
        case "coreduet_cleanup": return L("Eski kullanım izleme verilerini temizler")
        default: return ""
        }
    }

    static func badge(_ s: MoleOptimizeTask.State?) -> (String, Color) {
        switch s {
        case .wouldApply: return (L("yapılacak"), Color(red: 1, green: 0.52, blue: 0.48))
        case .applied: return (L("yapıldı"), .green)
        case .unchanged: return (L("zaten iyi"), .green)
        case .skipped, .whitelisted: return (L("atlanacak"), .white)
        case .unavailable: return (L("kullanılamıyor"), .white)
        case .needsAdmin: return (L("yönetici gerekir"), .orange)
        case .attention: return (L("dikkat"), .orange)
        case .failed: return (L("başarısız"), .red)
        case .unknown, nil: return (L("bilinmiyor"), .white)
        }
    }
}

// MARK: Görünüm

struct CleanupOptimizeView: View {
    @ObservedObject var model: CleanupOptimizeModel
    @ObservedObject var controller: CleanupController

    var body: some View {
        CleanupPanel {
            header
            Divider().opacity(0.4)
            if case .finished(let r) = model.run { resultBanner(r); Divider().opacity(0.4) }
            if case .failed(let e) = model.run { failedBanner(e); Divider().opacity(0.4) }
            content
            Divider().opacity(0.4)
            actionBar
        }
    }

    private var header: some View {
        CleanupHeader(title: CleanupSection.optimize.title, detail: nil) {
            if model.planState == .loading { ProgressView().controlSize(.small) }
            Button { model.loadPlan() } label: { Image(systemName: "arrow.clockwise") }
                .controlSize(.small)
                .disabled(controller.operation != nil)
                .help(controller.busyReason(for: .optimize) ?? L("Planı yenile"))
                .accessibilityLabel(L("Planı yenile"))
        }
    }

    @ViewBuilder private var content: some View {
        if model.plan == nil && !model.isRunning {
            switch model.planState {
            case .failed(let e):
                CleanupEmptyState(icon: "exclamationmark.triangle", title: e) { Button(L("Yeniden dene")) { model.loadPlan() } }
            case .waitingBusy:
                CleanupEmptyState(icon: "hourglass", title: controller.busyReason(for: .optimize) ?? L("Başka bir işlem sürüyor")) { EmptyView() }
            default:
                CleanupEmptyState(icon: nil, title: L("Plan hazırlanıyor…")) { EmptyView() }
            }
        } else {
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Text(L("Koru")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.45))
                        .frame(width: 44)
                        .help(L("Korunan görevler atlanır. Ayrıca kurulu bir Mole varsa bu liste onunla ortaktır."))
                }
                .padding(.horizontal, 14).padding(.top, 5)
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.rows) { row($0) }
                    }
                    .padding(.bottom, 4)
                }
            }
        }
    }

    private func row(_ r: CleanupOptimizeModel.Row) -> some View {
        let state = model.displayState(r)
        let (text, color) = CleanupOptimizeModel.badge(state)
        return HStack(spacing: 10) {
            runIcon(r.id)
            Text(r.title).font(.system(size: 12.5)).lineLimit(1).help(r.description)
            Spacer(minLength: 8)
            if model.planState == .loaded || model.plan != nil {
                CleanupBadge(text: text, color: color)
            }
            BrandToggle(isOn: Binding(get: { model.protected.contains(r.id) }, set: { model.setProtected(r.id, $0) }))
                .disabled(controller.operation != nil)
                .scaleEffect(0.8)
                .frame(width: 44)
                .accessibilityLabel(L("Koru: %@", r.title))
        }
        .padding(.horizontal, 14).padding(.vertical, 4)
        .opacity(model.protected.contains(r.id) ? 0.6 : 1)
    }

    @ViewBuilder private func runIcon(_ id: String) -> some View {
        if case .running(let cur, let done) = model.run {
            if cur == id { ProgressView().controlSize(.mini).frame(width: 14) }
            else if done.contains(id) { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.green).frame(width: 14) }
            else { Color.clear.frame(width: 14, height: 14) }
        } else {
            Image(systemName: "wand.and.stars").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.35)).frame(width: 14)
        }
    }

    private func resultBanner(_ r: MoleOptimizeResult) -> some View {
        let failed = model.failedTitles(r)
        return HStack(spacing: 8) {
            Image(systemName: failed.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(failed.isEmpty ? Color.green : Color.orange)
            VStack(alignment: .leading, spacing: 1) {
                Text(L("%d iyileştirme yapıldı", r.appliedCount ?? r.tasks.filter { $0.state == .applied }.count))
                    .font(.system(size: 12, weight: .medium))
                if !failed.isEmpty {
                    Text(L("Başarısız: %@", failed.joined(separator: ", "))).font(.system(size: 11)).foregroundStyle(.orange)
                        .lineLimit(2)
                }
                if r.adminSkipped {
                    Text(L("Yönetici gerektirenler atlandı")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                }
            }
            Spacer()
            Button(L("Tamam")) { model.dismissResult() }.controlSize(.small)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Color.white.opacity(0.03))
    }

    private func failedBanner(_ e: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(e).font(.system(size: 12))
            Spacer()
            Button(L("Tamam")) { model.dismissResult() }.controlSize(.small)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
    }

    private var actionBar: some View {
        let busy = controller.busyReason(for: .optimize)
        let n = model.wouldApplyCount
        return HStack(spacing: 10) {
            if model.isRunning {
                ProgressView().controlSize(.small)
                Text(L("İyileştiriliyor…")).font(.system(size: 12))
            } else {
                Text(model.plan == nil ? " " : L("%d görev yapılacak", n)).font(.system(size: 12, weight: .medium))
                if let e = model.whitelistError { Text(e).font(.system(size: 11)).foregroundStyle(.orange).lineLimit(1) }
            }
            Spacer()
            Button(L("İyileştir")) { model.requestOptimize() }
                .buttonStyle(.borderedProminent)
                .disabled(busy != nil || model.isRunning || model.planState != .loaded || n == 0)
                .help(busy ?? (n == 0 && model.plan != nil ? L("Yapılacak bir şey yok") : ""))
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
    }
}
