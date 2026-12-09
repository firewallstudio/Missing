import AppKit
import SwiftUI
import AVFoundation
import CoreImage

// "B-roll video oluştur…" penceresi: geçiş kartları (ilk iki öğeyle canlı önizleme), biçim, tempo.
// Oluştur'a basınca proje arka planda kurulur ve düzenleyicide açılır.

/// Önizleme kartlarının kareleri: ilk iki öğeden, gerçek çizim motoruyla, küçük boyda
final class BrollPreviewFrames: @unchecked Sendable {
    /// Döngü: A durur → geçiş → B durur. 15 kare/sn
    static let fps = 15.0
    static let holdFrames = 6
    static let transitionFrames = 16
    static var loopFrames: Int { holdFrames * 2 + transitionFrames }

    let canvas: BrollCanvas
    let size: CGSize
    private var store: [BrollTransitionKind: [CGImage]] = [:]
    private let lock = NSLock()

    func frames(_ kind: BrollTransitionKind) -> [CGImage]? {
        lock.lock(); defer { lock.unlock() }
        return store[kind]
    }

    init(canvas: BrollCanvas) {
        self.canvas = canvas
        let full = canvas.size
        let k = 200 / max(full.width, full.height)
        size = CGSize(width: (full.width * k).rounded(), height: (full.height * k).rounded())
    }

    /// Öğenin önizleme görüntüsü (görsel: küçültülmüş; video: ortasından tek kare)
    static func source(_ url: URL, canvas: CGSize) async -> CIImage? {
        if BrollMedia.isImage(url) { return BrollRenderer.shared.still(url, canvas: canvas) }
        let asset = AVURLAsset(url: url)
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: canvas.width * 2, height: canvas.width * 2)
        let d = (try? await asset.load(.duration).seconds) ?? 0
        let t = CMTime(seconds: d > 0 ? d * 0.4 : 0, preferredTimescale: 600)
        guard let img = try? await gen.image(at: t).image else { return nil }
        return CIImage(cgImage: img)
    }

    /// Bütün türlerin karelerini hazırla (iptal edilebilir; her tür bitince `ready` çağrılır)
    func render(a: CIImage, b: CIImage, kinds: [BrollTransitionKind], ready: @escaping @Sendable (BrollTransitionKind) -> Void) {
        let r = BrollRenderer.shared
        let n = Self.loopFrames
        for (ki, kind) in kinds.enumerated() {
            if Task.isCancelled { return }
            var out: [CGImage] = []
            for f in 0..<n {
                // Hareket bütün döngü boyunca sürer: A ilk yarıda, B ikinci yarıda
                let ua = min(1, Double(f) / Double(Self.holdFrames + Self.transitionFrames))
                let ub = max(0, Double(f - Self.holdFrames) / Double(Self.holdFrames + Self.transitionFrames))
                let ia = BrollFrame.compose(a, canvas: size, motion: .zoomIn, u: ua)
                let ib = BrollFrame.compose(b, canvas: size, motion: .zoomOut, u: ub)
                let img: CIImage
                if f < Self.holdFrames { img = ia }
                else if f >= Self.holdFrames + Self.transitionFrames { img = ib }
                else {
                    let p = (Double(f - Self.holdFrames) + 0.5) / Double(Self.transitionFrames)
                    img = BrollTransitions.render(kind, a: ia, b: ib, p: p, canvas: size, variant: ki, frame: f, frames: Self.transitionFrames)
                }
                if let cg = r.cgImage(img, size: size) { out.append(cg) }
            }
            lock.lock(); store[kind] = out; lock.unlock()
            ready(kind)
        }
    }
}

@MainActor final class FilesBrollModel: ObservableObject {
    let urls: [URL]
    @Published var style: BrollTransitionKind?
    @Published var canvas: BrollCanvas = .landscape { didSet { if canvas != oldValue { loadPreviews() } } }
    @Published var pace: BrollPace = .balanced
    @Published private(set) var previews: BrollPreviewFrames?
    @Published private(set) var readyKinds: Set<BrollTransitionKind> = []
    @Published var building = false
    @Published var progress: Double = 0
    @Published var failure: String?
    /// Deneme düzeneği: canlandırma yerine bu karede dursun
    var frozenFrame: Int?

    var close: () -> Void = {}
    var open: (MediaEditProject) -> Void = { _ in }
    private var previewTask: Task<Void, Never>?
    private var buildTask: Task<Void, Never>?

    init(urls: [URL]) {
        self.urls = urls.filter(BrollMedia.isUsable)
    }

    /// Önizleme kareleri (biçim değişince yeniden)
    func loadPreviews() {
        previewTask?.cancel()
        let frames = BrollPreviewFrames(canvas: canvas)
        previews = frames
        readyKinds = []
        guard urls.count >= 2 else { return }
        let a = urls[0], b = urls[1]
        let kinds = BrollTransitionKind.gallery
        previewTask = Task.detached(priority: .utility) { [weak self] in
            guard let ia = await BrollPreviewFrames.source(a, canvas: frames.size),
                  let ib = await BrollPreviewFrames.source(b, canvas: frames.size) else { return }
            frames.render(a: ia, b: ib, kinds: kinds) { kind in
                Task { @MainActor [weak self] in
                    guard let self, self.previews === frames else { return }
                    self.readyKinds.insert(kind)
                }
            }
        }
    }

    /// Önizleme kartı için hazır kareler
    func frames(for kind: BrollTransitionKind) -> [CGImage]? {
        guard readyKinds.contains(kind) else { return nil }
        return previews?.frames(kind)
    }

    func build() {
        guard !building, urls.count >= 2 else { NSSound.beep(); return }
        building = true
        progress = 0
        failure = nil
        let urls = urls, style = style, canvas = canvas, pace = pace
        buildTask = Task { @MainActor [weak self] in
            do {
                let project = try await BrollBuilder.makeProject(urls, style: style, canvas: canvas, pace: pace) { f in
                    Task { @MainActor [weak self] in self?.progress = f }
                }
                guard let self, !Task.isCancelled else { return }
                self.stop()
                self.close()
                self.open(project)
            } catch is CancellationError {
                self?.building = false
            } catch {
                self?.building = false
                self?.failure = error.localizedDescription
            }
        }
    }

    func cancel() {
        if building {
            buildTask?.cancel()
            buildTask = nil
            building = false
            return
        }
        stop()
        close()
        // Vazgeçildi ve açık B-roll düzenleyicisi yok: önizlemenin çözdüğü görseller ve geçici klasör bırakılır
        if !FilesMediaEditor.editors.values.contains(where: { $0.isBroll }) { BrollPlaceholder.cleanUp() }
    }

    func stop() {
        previewTask?.cancel()
        previewTask = nil
    }
}

// MARK: - Sayfa

@MainActor enum FilesBrollSheet {
    static func show(on window: NSWindow, urls: [URL], controller: FilesWindowController?) {
        let model = FilesBrollModel(urls: urls)
        let panel = FilesKeyPanel(contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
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
        model.open = { [weak controller] project in
            FilesMediaEditor.openBroll(project, from: controller)
        }
        panel.onReturn = { [weak model] in model?.build() }
        panel.onEscape = { [weak model] in model?.cancel() }
        let host = FilesDialog.makeHost(content(model: model))
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        panel.setContentSize(host.fittingSize)
        panel.contentView = host
        model.loadPreviews()
        window.beginSheet(panel)
    }

    /// Ayrı pencere (Missing Video'da: bağlanacak Dosyalar penceresi yok). `opened`: oluşturulan düzenleyici
    @discardableResult
    static func showStandalone(urls: [URL], opened: @escaping (FilesMediaEditorController) -> Void = { _ in }) -> NSWindow {
        let model = FilesBrollModel(urls: urls)
        let panel = FilesKeyPanel(contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
                                  styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.title = L("B-roll video")
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false      // başka uygulamaya geçince kaybolmasın
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        if FilesThemeStore.shared.theme == .missing { panel.appearance = NSAppearance(named: .darkAqua) }
        let closer = FilesBrollStandaloneCloser(model: model)
        panel.delegate = closer
        FilesBrollStandaloneCloser.live.append(closer)
        var finished = false
        model.close = { [weak panel] in
            guard let panel, !finished else { return }
            finished = true
            panel.close()
        }
        model.open = { project in opened(FilesMediaEditor.openBroll(project, from: nil)) }
        panel.onReturn = { [weak model] in model?.build() }
        panel.onEscape = { [weak model] in model?.cancel() }
        let host = FilesDialog.makeHost(content(model: model))
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        panel.setContentSize(host.fittingSize)
        panel.contentView = host
        panel.center()
        model.loadPreviews()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        return panel
    }

    /// Sayfanın içeriği (deneme düzeneği de bunu çizer)
    static func content(model: FilesBrollModel) -> some View {
        FilesThemedRoot { _ in FilesBrollView(model: model) }
    }
}

/// Ayrı B-roll penceresinin kapatma düğmesi: Vazgeç gibi (sürüyorsa oluşturmayı da durdurur)
@MainActor final class FilesBrollStandaloneCloser: NSObject, NSWindowDelegate {
    static var live: [FilesBrollStandaloneCloser] = []
    let model: FilesBrollModel

    init(model: FilesBrollModel) { self.model = model }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if model.building { model.cancel() }
        model.cancel()   // önizlemeyi durdurur, pencereyi kapatır, geçici klasörü bırakır
        return false
    }

    func windowWillClose(_ notification: Notification) {
        (notification.object as? NSWindow)?.delegate = nil
        Self.live.removeAll { $0 === self }
    }
}

struct FilesBrollView: View {
    @ObservedObject var model: FilesBrollModel
    @Environment(\.filesPalette) private var p

    static let columns = 4
    static let cardWidth: CGFloat = 166
    static let gap: CGFloat = 10
    static var gridWidth: CGFloat { CGFloat(columns) * cardWidth + CGFloat(columns - 1) * gap }

    var body: some View {
        Group {
            if p.theme == .windows { windows } else { standard }
        }
        .foregroundStyle(p.fg)
        .modifier(FilesDialogSurface())
    }

    private var title: String { L("B-roll video oluştur") }

    private var standard: some View {
        VStack(alignment: .leading, spacing: 14) {
            header(size: p.theme == .finder ? 13 : 14, weight: .bold)
            grid
            options
            if let f = model.failure { failureText(f) }
            HStack(spacing: 10) {
                progressView
                Spacer(minLength: 0)
                Button(L("Vazgeç")) { model.cancel() }
                    .filesButton(.cancel, p)
                    .keyboardShortcut(.cancelAction)
                Button(L("Oluştur")) { model.build() }
                    .filesButton(.primary, p)
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.building || model.urls.count < 2)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 18)
        .frame(width: Self.gridWidth + 40)
    }

    private var windows: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                header(size: 17, weight: .semibold)
                grid
                options
                if let f = model.failure { failureText(f) }
                progressView
            }
            .padding(24)
            .background(p.winSurface)
            Rectangle().fill(p.dialogBorder).frame(height: 1)
            HStack(spacing: 8) {
                Button(L("Oluştur")) { model.build() }
                    .filesButton(.primary, p, stretch: true)
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.building || model.urls.count < 2)
                Button(L("Vazgeç")) { model.cancel() }
                    .filesButton(.cancel, p, stretch: true)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .background(p.winBand)
        }
        .frame(width: Self.gridWidth + 48)
    }

    /// Başlık ve öğe sayısı (Dosyalar penceresindeki sırayla)
    private func header(size: CGFloat, weight: Font.Weight) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(size: size, weight: weight))
            Spacer(minLength: 12)
            Text(L("%d öğe", model.urls.count))
                .font(.system(size: 12))
                .foregroundStyle(p.secondary)
                .lineLimit(1)
                .fixedSize()
                .help(L("Dosyalar penceresindeki sırayla"))
        }
    }

    // MARK: Kartlar

    private var grid: some View {
        let cards: [BrollTransitionKind?] = [nil] + BrollTransitionKind.gallery
        let rows = stride(from: 0, to: cards.count, by: Self.columns).map { Array(cards[$0..<min(cards.count, $0 + Self.columns)]) }
        return VStack(alignment: .leading, spacing: Self.gap) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: Self.gap) {
                    ForEach(rows[r].indices, id: \.self) { i in
                        let kind = rows[r][i]
                        FilesBrollCard(model: model, kind: kind, selected: model.style == kind)
                            .onTapGesture { if !model.building { model.style = kind } }
                    }
                }
            }
        }
        .fixedSize()
        .disabled(model.building)
    }

    // MARK: Seçenekler

    private var options: some View {
        HStack(spacing: 20) {
            labeled(L("Biçim")) {
                Picker("", selection: $model.canvas) {
                    ForEach(BrollCanvas.allCases) { c in Text(c.title).tag(c) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help(L("Yatay 16:9, dikey 9:16, kare 1:1"))
            }
            labeled(L("Tempo")) {
                Picker("", selection: $model.pace) {
                    ForEach(BrollPace.allCases) { c in Text(c.title).tag(c) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help(L("Parçaların ve geçişlerin uzunluğu"))
            }
            Spacer(minLength: 0)
        }
        .disabled(model.building)
    }

    private func labeled<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 12)).foregroundStyle(p.secondary).fixedSize()
            c()
        }
        .fixedSize()
    }

    @ViewBuilder private var progressView: some View {
        if model.building {
            HStack(spacing: 8) {
                ProgressView(value: max(0.02, model.progress))
                    .progressViewStyle(.linear)
                    .tint(p.accent)
                    .frame(width: 180)
                Text(L("Hazırlanıyor…")).font(.system(size: 12)).foregroundStyle(p.secondary)
            }
        }
    }

    private func failureText(_ s: String) -> some View {
        Text(s).font(.system(size: 12)).foregroundStyle(Color(nsColor: .systemRed)).lineLimit(2)
    }
}

/// Bir geçiş kartı: canlı önizleme ve adı. Karışık kartı türleri sırayla gösterir
struct FilesBrollCard: View {
    @ObservedObject var model: FilesBrollModel
    let kind: BrollTransitionKind?
    let selected: Bool
    @Environment(\.filesPalette) private var p
    @State private var hover = false

    static var thumbHeight: CGFloat { (FilesBrollView.cardWidth * 9 / 16).rounded() }

    private var radius: CGFloat { p.theme == .windows ? 4 : (p.theme == .glass ? 10 : 8) }

    var body: some View {
        VStack(spacing: 6) {
            thumb
                .frame(width: FilesBrollView.cardWidth, height: Self.thumbHeight)
                .background(Color.black.opacity(p.dark ? 0.35 : 0.85))
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(selected ? p.accent : p.fg.opacity(hover ? 0.25 : 0.10), lineWidth: selected ? 2 : 1))
            HStack(spacing: 4) {
                Image(systemName: kind?.symbol ?? "sparkles").font(.system(size: 10, weight: .medium))
                Text(kind?.title ?? L("Karışık")).font(.system(size: 11.5, weight: selected ? .semibold : .regular)).lineLimit(1)
            }
            .foregroundStyle(selected ? p.accent : p.fg.opacity(0.85))
        }
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .help(kind == nil ? L("Her birleşimde farklı bir geçiş") : (kind?.title ?? ""))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder private var thumb: some View {
        if let frozen = model.frozenFrame {
            image(at: frozen)
        } else {
            TimelineView(.periodic(from: .now, by: 1 / BrollPreviewFrames.fps)) { ctx in
                image(at: Int(ctx.date.timeIntervalSinceReferenceDate * BrollPreviewFrames.fps))
            }
        }
    }

    @ViewBuilder private func image(at tick: Int) -> some View {
        let n = BrollPreviewFrames.loopFrames
        let k = kind ?? mixedKind(loop: tick / n)
        if let frames = model.frames(for: k), !frames.isEmpty {
            Image(decorative: frames[tick % frames.count], scale: 1)
                .resizable()
                .aspectRatio(contentMode: .fit)
        } else {
            ProgressView().controlSize(.small)
        }
    }

    /// Karışık: her döngüde başka bir geçiş (kesme hariç)
    private func mixedKind(loop: Int) -> BrollTransitionKind {
        let kinds = BrollTransitionKind.gallery.filter { $0 != .cut }
        return kinds[((loop % kinds.count) + kinds.count) % kinds.count]
    }
}

// MARK: - Menü

@MainActor final class FilesBrollMenuTarget: NSObject, NSMenuItemValidation {
    static let shared = FilesBrollMenuTarget()

    private var controller: FilesWindowController? {
        (NSApp.mainWindow ?? NSApp.keyWindow)?.windowController as? FilesWindowController
    }

    /// Seçimdeki görsel ve videolar (Dosyalar'daki sırayla)
    static func usable(_ urls: [URL]) -> [URL] { urls.filter(BrollMedia.isUsable) }

    /// Menüde görünsün mü: özellik açık ve en az iki görsel / video seçili
    static func available(_ urls: [URL]) -> Bool {
        BrollSettingsStore.enabled && usable(urls).count >= 2
    }

    @objc func makeBroll(_ sender: Any?) {
        guard let c = controller, let w = c.window else { return }
        let urls = Self.usable(c.browser.selectedURLs)
        guard urls.count >= 2 else { NSSound.beep(); return }
        VideoLauncher.broll(urls, from: c, window: w)   // Missing Video'da (yoksa bu pencerenin sayfası)
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        let ok = Self.available(controller?.browser.selectedURLs ?? [])
        item.isHidden = !BrollSettingsStore.enabled
        return ok
    }

    static func menuItem() -> NSMenuItem {
        let i = NSMenuItem(title: L("B-roll video oluştur…"), action: #selector(makeBroll(_:)), keyEquivalent: "")
        i.target = shared
        i.isHidden = !BrollSettingsStore.enabled
        shared.track(i)
        return i
    }

    /// Dosya menüsündeki satırlar: özellik açılıp kapanınca menü yeniden kurulmadan gizlenir / görünür
    private var items: [WeakItem] = []
    private var observer: NSObjectProtocol?
    private struct WeakItem { weak var item: NSMenuItem? }

    private func track(_ item: NSMenuItem) {
        items.removeAll { $0.item == nil }
        items.append(WeakItem(item: item))
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { FilesBrollMenuTarget.shared.featureChanged() }
        }
    }

    func featureChanged() {
        let hidden = !BrollSettingsStore.enabled
        for w in items { if let i = w.item, i.isHidden != hidden { i.isHidden = hidden } }
    }
}
