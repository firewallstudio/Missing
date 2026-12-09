import AppKit
import SwiftUI

// MARK: - Ayarlar › Temizlik
//
// Üstte bölüm seçici, ortada bölüm, altta tek satır atıf. Sayfa Ayarlar'ın kaydırma alanına
// sabit yükseklikle oturur; listeler kendi içinde kayar, başlık ve işlem çubuğu hep görünür.

struct CleanupTab: View {
    @ObservedObject var controller: CleanupController

    /// Ayarlar sayfasında başlığın altında kalan yükseklik (620 − üst boşluk − başlık − alt boşluk)
    static let height: CGFloat = 508

    var body: some View {
        VStack(spacing: 10) {
            switch controller.availability {
            case .ready:
                switcher
                sectionContent.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                footer
            case .unavailable(let reason):
                CleanupEmptyState(icon: "sparkles", title: L("Temizlik bu kopyada kullanılamıyor")) { EmptyView() }
                    .help(reason)
            case .unknown, .checking:
                CleanupEmptyState(icon: nil, title: nil) { EmptyView() }
            }
        }
        .frame(height: CleanupTab.height)
        .background(CleanupWindowReader { controller.attach(window: $0) })
        .onAppear { controller.tabAppeared() }
        .onDisappear { controller.tabDisappeared() }
        .alert(controller.pendingConfirmation?.title ?? "", isPresented: confirmationShown) {
            Button(controller.pendingConfirmation?.confirmTitle ?? L("Tamam")) { controller.answerConfirmation(true) }
            Button(L("Vazgeç"), role: .cancel) { controller.answerConfirmation(false) }
        } message: {
            Text(controller.pendingConfirmation?.message ?? "")
        }
    }

    private var confirmationShown: Binding<Bool> {
        Binding(get: { controller.pendingConfirmation != nil }, set: { shown in
            guard !shown, let id = controller.pendingConfirmation?.id else { return }
            // Düğmenin kendi eylemi önce çalışmış olabilir; yanıtlanmadıysa vazgeç say
            DispatchQueue.main.async {
                if controller.pendingConfirmation?.id == id { controller.answerConfirmation(false) }
            }
        })
    }

    @ViewBuilder private var sectionContent: some View {
        switch controller.section {
        case .status: CleanupStatusView(model: controller.status)
        case .memory: CleanupMemoryView(model: controller.memory, env: controller.env)
        case .clean: CleanupCleanView(model: controller.clean, controller: controller)
        case .uninstall: CleanupUninstallView(model: controller.uninstall, controller: controller)
        case .analyze: CleanupAnalyzeView(model: controller.analyze, controller: controller)
        case .purge: CleanupPurgeView(model: controller.purge, controller: controller)
        case .optimize: CleanupOptimizeView(model: controller.optimize, controller: controller)
        }
    }

    /// Bölüm seçici: içeriğe göre genişleyen düğmeler, aralarında eşit boşluk. Simge yalnız seçili
    /// düğmede (yedi bölüm Ayarlar genişliğine iki dilde de rahat sığsın); yazının yeri kalın
    /// hâline göre ayrılır, seçim değişince yazılar kaymaz.
    private var switcher: some View {
        HStack(spacing: 0) {
            ForEach(Array(CleanupSection.allCases.enumerated()), id: \.element) { i, s in
                if i > 0 { Spacer(minLength: 4) }
                pill(s)
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 1))
    }

    private func pill(_ s: CleanupSection) -> some View {
        let selected = controller.section == s
        return Button { controller.section = s } label: {
            HStack(spacing: 4) {
                if selected {
                    Image(systemName: s.icon).font(.system(size: 10.5, weight: .semibold))
                }
                ZStack {
                    Text(s.shortTitle).font(.system(size: 12, weight: .semibold)).hidden()
                    Text(s.shortTitle).font(.system(size: 12, weight: selected ? .semibold : .regular))
                }
                .lineLimit(1)
                .fixedSize()
                if controller.operation?.section == s && !selected {
                    Circle().fill(Brand.red).frame(width: 5, height: 5)
                }
            }
            .foregroundStyle(.white.opacity(selected ? 1 : 0.75))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(selected ? Brand.red.opacity(0.85) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(s.title)
        .accessibilityLabel(s.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Text(L("Mole %@ ile çalışır · GPL-3.0", controller.version ?? "?"))
            Text("·")
            Button(L("Lisans")) { controller.env.open(controller.licenseURL) }
                .buttonStyle(.plain).underline()
                .help(L("Mole'nin lisansını aç"))
            Button(L("Kaynak")) { controller.env.open(controller.sourceURL) }
                .buttonStyle(.plain).underline()
                .help(controller.sourceURL.absoluteString)
            Spacer()
        }
        .font(.system(size: 10.5))
        .foregroundStyle(.white.opacity(0.4))
    }
}

/// Görünümün penceresini bildirir
struct CleanupWindowReader: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let v = ReaderView()
        v.onWindow = onWindow
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? ReaderView)?.onWindow = onWindow
    }

    final class ReaderView: NSView {
        var onWindow: ((NSWindow?) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let w = window
            DispatchQueue.main.async { [weak self] in self?.onWindow?(w) }
        }
    }
}

// MARK: - Ortak parçalar

/// Ayarlar kartlarıyla aynı görünümde, bölümün tamamını kaplayan kutu
struct CleanupPanel<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Ortada simge, kısa başlık ve düğmeler (icon nil: dönen gösterge)
struct CleanupEmptyState<Actions: View>: View {
    let icon: String?
    let title: String?
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 12) {
            if let icon {
                Image(systemName: icon).font(.system(size: 30, weight: .light)).foregroundStyle(.white.opacity(0.35))
            } else {
                ProgressView().controlSize(.small)
            }
            if let title {
                Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            actions
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Bölüm kutusunun üst satırı
struct CleanupHeader<Trailing: View>: View {
    let title: String
    let detail: String?
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                if let detail {
                    Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

enum CleanupCheckState { case off, on, mixed }

/// Üç durumlu onay kutusu (klavyeyle ulaşılır)
struct CleanupCheckbox: View {
    let state: CleanupCheckState
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: state == .on ? "checkmark.square.fill" : state == .mixed ? "minus.square.fill" : "square")
                .font(.system(size: 14))
                .foregroundStyle(state == .off ? Color.white.opacity(0.45) : Brand.red)
                .background(state == .off ? nil : RoundedRectangle(cornerRadius: 3).fill(.white).padding(3))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(state == .on ? L("seçili") : state == .mixed ? L("kısmen seçili") : L("seçili değil"))
    }
}

/// Küçük durum rozeti
struct CleanupBadge: View {
    let text: String
    var color: Color = .white

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color == .white ? Color.white.opacity(0.75) : color)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(color == .white ? 0.12 : 0.2)))
    }
}

/// Belirli ilerleme: çubuk, "3 / 12" ve Vazgeç
struct CleanupProgressBlock: View {
    let title: String
    let detail: String?
    let fraction: Double?
    let onCancel: (() -> Void)?

    var body: some View {
        VStack(spacing: 12) {
            Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1)
            Group {
                if let fraction {
                    ProgressView(value: min(1, max(0, fraction)))
                } else {
                    ProgressView().progressViewStyle(.linear)
                }
            }
            .frame(width: 280)
            if let detail {
                Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: 360)
            }
            if let onCancel {
                Button(L("Vazgeç"), action: onCancel).keyboardShortcut(.cancelAction)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Seçilebilir liste (Temizle ve Proje artıkları)

struct CleanupListRow: Identifiable, Equatable {
    var id: String
    var title: String
    /// İkinci satır (kısaltılmış yol)
    var detail: String?
    /// Tam yol (ipucu)
    var tooltip: String?
    var bytes: Int64?
    var sizeText: String
    /// Boyutun solunda küçük sütun (yaş)
    var extra: String?
    var selectable: Bool
    /// Seçilemeyen satırın kısa nedeni
    var badge: String?
    var icon: String = "folder"
}

struct CleanupListGroup: Identifiable, Equatable {
    var id: String
    var title: String
    var tooltip: String?
    var rows: [CleanupListRow]
    /// Satırsız grubun rozeti (ör. yönetici gerekir)
    var badge: String?
}

/// Tara → sonuçlar → Çöp Sepeti'ne taşı akışının ortak modeli
@MainActor
class CleanupTrashListModel: CleanupSectionModel {
    enum Phase: Equatable { case idle, scanning, results, moving, done, failed(String) }

    let section: CleanupSection
    @Published private(set) var phase: Phase = .idle
    /// Taramada şu an okunan bölüm / bulunan sayısı
    @Published private(set) var scanLabel = ""
    @Published private(set) var groups: [CleanupListGroup] = []
    @Published var selection: Set<String> = []
    @Published var collapsed: Set<String> = []
    @Published private(set) var moveDone = 0
    @Published private(set) var moveTotal = 0
    @Published private(set) var report: MoleTrashReport?
    /// Taşıma başarısız ya da yarıda bırakıldıysa kısa not
    @Published private(set) var notice: String?

    private var task: Task<Void, Never>?
    private var selectableIDs: Set<String> = []
    private var rowIndex: [String: CleanupListRow] = [:]

    init(backend: CleanupBackend, section: CleanupSection) {
        self.section = section
        super.init(backend: backend)
    }

    // Alt sınıfların dolduracağı kısımlar
    func performScan(progress: @escaping (String) -> Void) async throws -> [CleanupListGroup] { [] }
    func performMove(_ ids: [String], progress: @escaping (Int, Int) -> Void) async throws -> MoleTrashReport {
        MoleTrashReport(results: [], movedBytes: 0)
    }
    /// Seçimin toplamına girmeyecek satırlar (başka bir seçili satırın içinde sayılanlar)
    func isCounted(_ id: String, in selection: Set<String>) -> Bool { true }
    func scanCancelled() {}

    // MARK: Seçim

    var rows: [CleanupListRow] { groups.flatMap(\.rows) }
    var hasResults: Bool { !groups.isEmpty }

    /// Yalnız seçilebilir satırlar (seçilemeyenler hiçbir zaman köprüye gitmez)
    var selectedIDs: [String] { rows.filter { $0.selectable && selection.contains($0.id) }.map(\.id) }
    var selectedCount: Int { selectedIDs.count }
    var selectedBytes: Int64 { bytes(of: Set(selectedIDs)) }
    var totalBytes: Int64 { bytes(of: Set(rows.filter(\.selectable).map(\.id))) }
    var selectableCount: Int { selectableIDs.count }

    func bytes(of ids: Set<String>) -> Int64 {
        ids.reduce(0) { sum, id in
            guard isCounted(id, in: ids), let b = rowIndex[id]?.bytes else { return sum }
            return sum + b
        }
    }

    func groupBytes(_ g: CleanupListGroup) -> Int64 {
        let ids = Set(g.rows.filter(\.selectable).map(\.id))
        return bytes(of: ids)
    }

    func state(of g: CleanupListGroup) -> CleanupCheckState {
        let sel = g.rows.filter(\.selectable)
        guard !sel.isEmpty else { return .off }
        let n = sel.filter { selection.contains($0.id) }.count
        return n == 0 ? .off : n == sel.count ? .on : .mixed
    }

    func toggle(group g: CleanupListGroup) {
        let ids = g.rows.filter(\.selectable).map(\.id)
        if state(of: g) == .on { selection.subtract(ids) } else { selection.formUnion(ids) }
    }

    func toggle(row id: String) {
        guard selectableIDs.contains(id) else { return }
        if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
    }

    func selectAll() { selection = selectableIDs }
    func selectNone() { selection = [] }

    func toggleCollapsed(_ g: CleanupListGroup) {
        if collapsed.contains(g.id) { collapsed.remove(g.id) } else { collapsed.insert(g.id) }
    }

    // MARK: Tarama

    func startScan() {
        guard phase != .scanning, phase != .moving else { return }
        guard begin(section, .scan) else { return }
        let previous: Phase = hasResults ? .results : .idle
        phase = .scanning
        scanLabel = ""
        notice = nil
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let g = try await self.performScan(progress: { [weak self] text in
                    MainActor.assumeIsolated { self?.scanLabel = text }
                })
                if Task.isCancelled { throw MoleError.cancelled }
                self.apply(g)
                self.report = nil
                self.phase = .results
            } catch {
                if Self.isCancel(error) {
                    self.phase = previous
                    self.scanCancelled()
                } else {
                    self.phase = .failed(CleanupText.error(error))
                }
            }
            self.task = nil
            self.end(self.section)
        }
    }

    /// Yalnız tarama sürüyorsa iptal eder (taşıma sürer)
    func cancelScan() {
        guard phase == .scanning else { return }
        task?.cancel()
    }

    func apply(_ g: [CleanupListGroup]) {
        groups = g
        let all = g.flatMap(\.rows)
        rowIndex = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        selectableIDs = Set(all.filter(\.selectable).map(\.id))
        // Varsayılan: seçilebilen her şey seçili
        selection = selectableIDs
        collapsed = []
    }

    // MARK: Çöp Sepeti'ne taşıma

    func requestMove() {
        let ids = selectedIDs
        guard !ids.isEmpty, phase == .results else { return }
        let size = CleanupText.size(bytes(of: Set(ids)))
        confirm(CleanupConfirmation(title: L("%@ (%@) Çöp Sepeti'ne taşınsın mı?", CleanupText.items(ids.count), size),
                                    message: L("Çöp Sepeti'nden geri alınabilir. Yer, Çöp Sepeti boşaltılınca açılır."),
                                    confirmTitle: L("Taşı"))) { [weak self] ok in
            if ok { self?.move(ids) }
        }
    }

    func move(_ ids: [String]) {
        let ids = ids.filter { selectableIDs.contains($0) }
        guard !ids.isEmpty, phase == .results else { return }
        guard begin(section, .mutation) else { notice = L("Başka bir işlem sürüyor"); return }
        phase = .moving
        moveDone = 0
        moveTotal = ids.count
        notice = nil
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let r = try await self.performMove(ids, progress: { [weak self] d, t in
                    MainActor.assumeIsolated { self?.moveDone = d; self?.moveTotal = t }
                })
                self.report = r
                self.phase = .done
            } catch {
                // Mole'nin denetimi sırasında vazgeçildi ya da hata: hiçbir şey taşınmadı
                self.notice = Self.isCancel(error) ? L("Vazgeçildi, hiçbir şey taşınmadı") : CleanupText.error(error)
                self.phase = .results
            }
            self.task = nil
            self.end(self.section)
        }
    }

    func cancelMove() {
        guard phase == .moving else { return }
        task?.cancel()
    }

    static func isCancel(_ e: Error) -> Bool {
        e is CancellationError || (e as? MoleError) == .cancelled
    }
}

// MARK: Liste görünümü

struct CleanupTrashListView: View {
    @ObservedObject var model: CleanupTrashListModel
    @ObservedObject var controller: CleanupController
    let title: String
    let idleIcon: String
    let emptyTitle: String
    /// Başlıktaki ek düğme (Korunanlar… / Taranan klasörler…)
    let extraTitle: String
    let extraAction: () -> Void
    /// Altta tek satır not (Proje artıkları: son 7 gün)
    var footnote: String? = nil

    private var busy: String? { controller.busyReason(for: model.section) }

    var body: some View {
        CleanupPanel {
            switch model.phase {
            case .idle:
                header(detail: nil) { extraButton }
                Divider().opacity(0.4)
                CleanupEmptyState(icon: idleIcon, title: nil) {
                    scanButton(L("Tara"))
                    if let footnote { Text(footnote).font(.system(size: 11)).foregroundStyle(.white.opacity(0.45)) }
                    if let n = model.notice { noticeText(n) }
                }
            case .scanning:
                header(detail: nil) { EmptyView() }
                Divider().opacity(0.4)
                CleanupProgressBlock(title: L("Taranıyor…"), detail: model.scanLabel.isEmpty ? " " : model.scanLabel,
                                     fraction: nil, onCancel: { model.cancelScan() })
            case .results:
                if model.groups.isEmpty {
                    header(detail: nil) { extraButton; rescanButton }
                    Divider().opacity(0.4)
                    CleanupEmptyState(icon: "checkmark.circle", title: emptyTitle) {
                        if let footnote { Text(footnote).font(.system(size: 11)).foregroundStyle(.white.opacity(0.45)) }
                    }
                } else {
                    resultsHeader
                    Divider().opacity(0.4)
                    list
                    Divider().opacity(0.4)
                    actionBar
                }
            case .moving:
                header(detail: nil) { EmptyView() }
                Divider().opacity(0.4)
                CleanupProgressBlock(title: L("Çöp Sepeti'ne taşınıyor…"),
                                     detail: "\(model.moveDone) / \(model.moveTotal)",
                                     fraction: model.moveTotal > 0 ? Double(model.moveDone) / Double(model.moveTotal) : 0,
                                     onCancel: { model.cancelMove() })
            case .done:
                header(detail: nil) { rescanButton }
                Divider().opacity(0.4)
                if let r = model.report {
                    CleanupMoveResultView(report: r, home: model.backend.homePath, env: controller.env)
                }
            case .failed(let msg):
                header(detail: nil) { extraButton }
                Divider().opacity(0.4)
                CleanupEmptyState(icon: "exclamationmark.triangle", title: msg) { scanButton(L("Yeniden dene")) }
            }
        }
    }

    private func header<T: View>(detail: String?, @ViewBuilder trailing: () -> T) -> some View {
        CleanupHeader(title: title, detail: detail, trailing: trailing)
    }

    private var resultsHeader: some View {
        let n = model.rows.count
        let detail = L("%@ · %@ bulundu", CleanupText.items(n), CleanupText.size(model.totalBytes))
        return header(detail: detail) {
            extraButton
            rescanButton
        }
    }

    private var extraButton: some View {
        Button(extraTitle, action: extraAction).controlSize(.small)
            .disabled(controller.operation != nil)
            .help(busy ?? "")
    }

    private var rescanButton: some View {
        Button { model.startScan() } label: { Image(systemName: "arrow.clockwise") }
            .controlSize(.small)
            .disabled(busy != nil)
            .help(busy ?? L("Yeniden tara"))
            .accessibilityLabel(L("Yeniden tara"))
    }

    private func scanButton(_ title: String) -> some View {
        Button(title) { model.startScan() }
            .buttonStyle(.borderedProminent)
            .disabled(busy != nil)
            .help(busy ?? "")
    }

    private func noticeText(_ n: String) -> some View {
        Text(n).font(.system(size: 11)).foregroundStyle(.orange.opacity(0.9))
    }

    private var list: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: []) {
                ForEach(model.groups) { g in
                    groupHeader(g)
                    if !model.collapsed.contains(g.id) {
                        ForEach(g.rows) { r in row(r) }
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func groupHeader(_ g: CleanupListGroup) -> some View {
        let selectable = g.rows.contains(where: \.selectable)
        let open = !model.collapsed.contains(g.id)
        return HStack(spacing: 8) {
            Button { model.toggleCollapsed(g) } label: {
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(g.rows.isEmpty ? 0.15 : 0.5))
                    .rotationEffect(.degrees(open ? 90 : 0))
                    .frame(width: 12)
            }
            .buttonStyle(.plain)
            .disabled(g.rows.isEmpty)
            .accessibilityLabel(open ? L("Daralt") : L("Genişlet"))
            if selectable {
                CleanupCheckbox(state: model.state(of: g), label: g.title) { model.toggle(group: g) }
            } else {
                Color.clear.frame(width: 14, height: 14)
            }
            Text(g.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                .help(g.tooltip ?? g.title)
            if let b = g.badge { CleanupBadge(text: b, color: .orange) }
            Spacer(minLength: 8)
            if !g.rows.isEmpty {
                Text(CleanupText.items(g.rows.count)).font(.system(size: 11)).foregroundStyle(.white.opacity(0.4))
                Text(selectable ? CleanupText.size(model.groupBytes(g)) : "—")
                    .font(.system(size: 11.5, weight: .medium).monospacedDigit()).foregroundStyle(.white.opacity(0.75))
                    .frame(width: 72, alignment: .trailing)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.03))
        .contentShape(Rectangle())
        .onTapGesture { model.toggleCollapsed(g) }
    }

    private func row(_ r: CleanupListRow) -> some View {
        HStack(spacing: 8) {
            Color.clear.frame(width: 12)
            if r.selectable {
                CleanupCheckbox(state: model.selection.contains(r.id) ? .on : .off, label: r.title) { model.toggle(row: r.id) }
            } else {
                Color.clear.frame(width: 14, height: 14)
            }
            Image(systemName: r.icon).font(.system(size: 11)).foregroundStyle(.white.opacity(0.45)).frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text(r.title).font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                if let d = r.detail {
                    Text(d).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.4)).lineLimit(1).truncationMode(.middle)
                }
            }
            .help(r.tooltip ?? r.title)
            Spacer(minLength: 8)
            if let b = r.badge { CleanupBadge(text: b) }
            if let e = r.extra {
                Text(e).font(.system(size: 11)).foregroundStyle(.white.opacity(0.45)).frame(width: 56, alignment: .trailing)
            }
            Text(r.sizeText).font(.system(size: 11.5).monospacedDigit()).foregroundStyle(.white.opacity(0.75))
                .frame(width: 72, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .opacity(r.selectable ? 1 : 0.5)
        .contentShape(Rectangle())
        .onTapGesture { model.toggle(row: r.id) }
    }

    private var actionBar: some View {
        HStack(spacing: 10) {
            Text(CleanupText.selection(model.selectedCount, model.selectedBytes))
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .lineLimit(1)
            Button(L("Tümünü seç")) { model.selectAll() }.controlSize(.small)
                .disabled(model.selectedCount == model.selectableCount)
            Button(L("Hiçbirini seçme")) { model.selectNone() }.controlSize(.small)
                .disabled(model.selectedCount == 0)
            if let n = model.notice { noticeText(n).lineLimit(1) }
            Spacer(minLength: 6)
            Button(L("Çöp Sepeti'ne taşı")) { model.requestMove() }
                .buttonStyle(.borderedProminent)
                .disabled(model.selectedCount == 0 || busy != nil)
                .help(busy ?? "")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

/// Taşıma sonucu: taşınan sayı ve boyut, atlananlar (açılır), Çöp Sepeti notu
struct CleanupMoveResultView: View {
    let report: MoleTrashReport
    let home: String
    let env: CleanupEnvironment
    @State private var showSkipped: Bool

    init(report: MoleTrashReport, home: String, env: CleanupEnvironment, showSkipped: Bool = false) {
        self.report = report
        self.home = home
        self.env = env
        _showSkipped = State(initialValue: showSkipped)
    }

    private var skipped: [MoleTrashItemResult] { report.results.filter { !$0.isMoved } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: report.movedCount > 0 ? "checkmark.circle.fill" : "minus.circle")
                    .font(.system(size: 22)).foregroundStyle(report.movedCount > 0 ? Color.green : Color.white.opacity(0.5))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("%@ Çöp Sepeti'ne taşındı", CleanupText.items(report.movedCount)))
                        .font(.system(size: 14, weight: .semibold))
                    Text(CleanupText.size(report.movedBytes)).font(.system(size: 12).monospacedDigit()).foregroundStyle(.white.opacity(0.6))
                }
            }
            if !skipped.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) { showSkipped.toggle() }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
                                .rotationEffect(.degrees(showSkipped ? 90 : 0))
                            Text(L("%@ atlandı", CleanupText.items(skipped.count))).font(.system(size: 12, weight: .medium))
                        }
                        .foregroundStyle(.white.opacity(0.75))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if showSkipped {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(Array(skipped.enumerated()), id: \.offset) { _, r in
                                    HStack(spacing: 8) {
                                        Text(CleanupText.tilde(r.path, home: home)).font(.system(size: 11))
                                            .foregroundStyle(.white.opacity(0.6)).lineLimit(1).truncationMode(.middle)
                                            .help(r.path)
                                        Spacer(minLength: 8)
                                        CleanupBadge(text: CleanupText.outcome(r.outcome), color: .orange)
                                    }
                                }
                            }
                        }
                        .frame(maxHeight: 170)
                    }
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Image(systemName: "trash").foregroundStyle(.white.opacity(0.5))
                Text(L("Yer, Çöp Sepeti boşaltılınca açılır")).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                Spacer()
                Button(L("Çöp Sepeti'ni aç")) { env.openTrash() }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
