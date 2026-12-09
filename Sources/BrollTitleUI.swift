import AppKit
import SwiftUI
import CoreImage
import UniformTypeIdentifiers

// MARK: - B-roll başlıkları: galeri ve denetçi
//
// Galeri: her tasarım bir kart; kartta tasarımın durgun karesi nötr koyu bir zeminin üstünde, imleç üstüne gelince
// döngüyle oynar (kareler gerçek çizim motoruyla, küçük boyda, arka planda; galeri kapanınca bırakılır). Tıklayınca seçilir.
// Denetçi: tek başlığın metinleri, yazı tipi, boyut, harf aralığı, büyük harf, renkler, konum ve tasarım değişimi.
// Her değişiklik `onChange` ile bildirilir (sürüklerken de, sürekli).

/// Galeri kartlarının görüntüleri. Bellek sınırlı: her kartın tek durgun karesi yalnız kart görünür olunca (arka
/// planda) çizilir; en çok `stillBudget` baytlık kare tutulur, görünmeyenlerin en eskisi önce bırakılır. Canlandırma
/// yalnız imlecin üstündeki kart için hazırlanır ve imleç ayrılınca bırakılır. Galeri kapanınca hepsi gider
final class BrollTitlePreviewFrames: @unchecked Sendable {
    static let fps = 15.0
    /// Döngü: 3 sn'lik öğe, ardından 0,5 sn boşluk
    static let itemSeconds = 3.0
    static let loopFrames = Int((itemSeconds + 0.5) * fps)
    /// Durgun kare: girişten sonra, tasarımın tam göründüğü an
    static let stillFrame = 24
    /// Durgun karelere ayrılan bellek (bayt)
    static let stillBudget = 9 * 1_048_576

    let canvas: BrollCanvas
    let size: CGSize
    private let lock = NSLock()
    private var stills: [BrollTitlePreset: CGImage] = [:]
    /// En son istenen en sonda
    private var recency: [BrollTitlePreset] = []
    private var visible: Set<BrollTitlePreset> = []
    private var pending: [BrollTitlePreset] = []
    private var draining = false
    private var loop: (preset: BrollTitlePreset, frames: [CGImage])?
    /// Canlandırma isteği sırası: imleç başka karta geçince eski iş yarıda bırakılır
    private var generation = 0
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let space = CGColorSpace(name: CGColorSpace.sRGB)!
    private let queue = DispatchQueue(label: "broll.title.thumbs", qos: .userInitiated)
    private lazy var bg: CIImage = background()
    private let stillAt: Int
    let maxStills: Int

    init(canvas: BrollCanvas, still: Int = BrollTitlePreviewFrames.stillFrame) {
        self.canvas = canvas
        let c = FilesBrollTitleGallery.cardSize(canvas)
        size = CGSize(width: c.width * 2, height: c.height * 2)
        stillAt = still
        maxStills = max(12, Self.stillBudget / max(1, Int(size.width * size.height) * 4))
    }

    deinit {
        // Önizleme boyundaki tasarımlar başka yerde kullanılmaz
        TitleDesignCache.shared.drop(canvas: size)
    }

    func still(_ p: BrollTitlePreset) -> CGImage? {
        lock.lock(); defer { lock.unlock() }
        return stills[p]
    }

    func loopFrames(_ p: BrollTitlePreset) -> [CGImage]? {
        lock.lock(); defer { lock.unlock() }
        return loop?.preset == p ? loop?.frames : nil
    }

    /// Tutulan durgun karelerin sayısı ve baytı (deneme düzeneği için)
    var stats: (stills: Int, bytes: Int) {
        lock.lock(); defer { lock.unlock() }
        let px = Int(size.width * size.height) * 4
        return (stills.count, stills.count * px + (loop?.frames.count ?? 0) * px)
    }

    /// Zemin: nötr koyu çapraz degrade
    private func background() -> CIImage {
        let r = CGRect(origin: .zero, size: size)
        return CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: size.height), "inputColor0": CIColor(red: 0.25, green: 0.26, blue: 0.29),
            "inputPoint1": CIVector(x: size.width, y: 0), "inputColor1": CIColor(red: 0.07, green: 0.07, blue: 0.09),
        ])?.outputImage?.cropped(to: r) ?? CIImage(color: CIColor(red: 0.12, green: 0.12, blue: 0.14)).cropped(to: r)
    }

    private func frame(_ title: BrollTitle, _ f: Int) -> CGImage? {
        let rect = CGRect(origin: .zero, size: size)
        let t = Double(f) / Self.fps
        let img = t < Self.itemSeconds
            ? BrollTitleRenderer.image(title, canvas: size, t: t, duration: Self.itemSeconds).composited(over: bg)
            : bg
        return context.createCGImage(img, from: rect, format: .RGBA8, colorSpace: space)
    }

    /// Kart göründü / kayboldu. Görünen kartın karesi yoksa sıraya girer; her kare bitince `ready`
    func setVisible(_ p: BrollTitlePreset, _ on: Bool, ready: @escaping @Sendable (BrollTitlePreset, Bool) -> Void) {
        lock.lock()
        if on {
            visible.insert(p)
            if stills[p] == nil, !pending.contains(p) { pending.append(p) }
        } else {
            visible.remove(p)
            pending.removeAll { $0 == p }
        }
        let start = !draining && !pending.isEmpty
        if start { draining = true }
        lock.unlock()
        if start { queue.async { [self] in drain(ready) } }
    }

    private func drain(_ ready: @escaping @Sendable (BrollTitlePreset, Bool) -> Void) {
        while true {
            lock.lock()
            // En son görünen önce (kaydırırken ekrandakiler)
            guard let p = pending.popLast() else { draining = false; lock.unlock(); return }
            lock.unlock()
            guard let cg = frame(p.make(), stillAt) else { continue }
            var dropped: [BrollTitlePreset] = []
            lock.lock()
            stills[p] = cg
            recency.removeAll { $0 == p }
            recency.append(p)
            // Bütçe: görünmeyenlerin en eskisi önce
            while stills.count > maxStills, let i = recency.firstIndex(where: { !visible.contains($0) }) {
                let old = recency.remove(at: i)
                stills[old] = nil
                dropped.append(old)
            }
            lock.unlock()
            dropped.forEach { ready($0, false) }
            ready(p, true)
        }
    }

    /// Yeni canlandırma isteği: önceki döngü hemen bırakılır, numarası döner
    func beginLoop() -> Int {
        lock.lock(); defer { lock.unlock() }
        generation += 1
        loop = nil
        return generation
    }

    /// Bir tasarımın döngüsünü hazırla (arka planda çağır); istek bu arada eskidiyse bırakır
    func renderLoop(_ p: BrollTitlePreset, generation g: Int) -> Bool {
        let title = p.make()
        var out: [CGImage] = []
        out.reserveCapacity(Self.loopFrames)
        for f in 0..<Self.loopFrames {
            if f % 8 == 0 {
                lock.lock(); let stale = generation != g; lock.unlock()
                if stale { return false }
            }
            if let cg = frame(title, f) { out.append(cg) }
        }
        lock.lock(); defer { lock.unlock() }
        guard generation == g else { return false }
        loop = (p, out)
        return true
    }
}

@MainActor final class FilesBrollTitleGalleryModel: ObservableObject {
    /// Durgun karesi hazır olanlar
    @Published private(set) var ready: Set<BrollTitlePreset> = []
    /// Döngüsü hazır olan (imlecin üstündeki) tasarım
    @Published private(set) var playing: BrollTitlePreset?
    private(set) var frames: BrollTitlePreviewFrames?
    private var hovered: BrollTitlePreset?
    private var shown: Set<BrollTitlePreset> = []

    func load(_ canvas: BrollCanvas) {
        guard frames?.canvas != canvas else { return }
        let f = BrollTitlePreviewFrames(canvas: canvas, still: FilesBrollTitleGallery.frozenFrame ?? BrollTitlePreviewFrames.stillFrame)
        frames = f
        ready = []
        playing = nil
        for p in shown { request(p, true) }
        if let h = hovered { hover(h, true) }
    }

    /// Kart ekrana girdi / çıktı
    func visible(_ p: BrollTitlePreset, _ on: Bool) {
        if on { shown.insert(p) } else { shown.remove(p) }
        request(p, on)
    }

    private func request(_ p: BrollTitlePreset, _ on: Bool) {
        guard let f = frames else { return }
        f.setVisible(p, on) { [weak self] q, has in
            Task { @MainActor in
                guard let self, self.frames === f else { return }
                if has { self.ready.insert(q) } else { self.ready.remove(q) }
            }
        }
    }

    /// İmleç bir kartın üstüne geldi ya da ayrıldı: döngü yalnız o kart için hazırlanır, ayrılınca bırakılır
    func hover(_ p: BrollTitlePreset, _ on: Bool) {
        if on { hovered = p } else if hovered == p { hovered = nil } else { return }
        guard let f = frames else { return }
        let g = f.beginLoop()
        playing = nil
        guard on, FilesBrollTitleGallery.frozenFrame == nil else { return }
        Task.detached(priority: .userInitiated) { [weak self] in
            guard f.renderLoop(p, generation: g) else { return }
            Task { @MainActor [weak self] in
                guard let self, self.frames === f, self.hovered == p else { return }
                self.playing = p
            }
        }
    }

    /// Kartın kareleri: imlecin altındaysa döngü, değilse tek durgun kare
    func images(_ p: BrollTitlePreset, canvas: BrollCanvas) -> [CGImage]? {
        guard let f = frames, f.canvas == canvas else { return nil }
        if playing == p, let l = f.loopFrames(p), !l.isEmpty { return l }
        return f.still(p).map { [$0] }
    }
}

// MARK: - Galeri

struct FilesBrollTitleGallery: View {
    let canvas: BrollCanvas
    let onPick: (BrollTitlePreset) -> Void
    @StateObject private var model = FilesBrollTitleGalleryModel()
    @State private var tab: BrollTitleCategory = .typography
    @State private var query = ""
    @Environment(\.filesPalette) private var p

    /// Deneme düzeneği: canlandırma yerine bu karede dursun
    @MainActor static var frozenFrame: Int?
    /// Deneme düzeneği: açılışta bu sekme / arama
    @MainActor static var initialTab: BrollTitleCategory?
    @MainActor static var initialQuery: String?
    /// Deneme düzeneği: açılışta bu kimlikteki karta kaydır
    @MainActor static var initialScrollTo: String?

    init(canvas: BrollCanvas, onPick: @escaping (BrollTitlePreset) -> Void) {
        self.canvas = canvas
        self.onPick = onPick
        _tab = State(initialValue: Self.initialTab ?? .typography)
        _query = State(initialValue: Self.initialQuery ?? "")
    }

    static let gap: CGFloat = 10
    /// Kaydırılan ızgaranın yüksekliği
    static let listHeight: CGFloat = 400

    static func cardSize(_ c: BrollCanvas) -> CGSize {
        switch c {
        case .landscape: return CGSize(width: 156, height: 88)
        case .square: return CGSize(width: 112, height: 112)
        case .portrait: return CGSize(width: 88, height: 156)
        }
    }

    static func columns(_ c: BrollCanvas) -> Int {
        switch c {
        case .landscape: return 4
        case .square: return 5
        case .portrait: return 6
        }
    }

    /// Izgaranın genişliği (kenar boşlukları hariç)
    static func gridWidth(_ c: BrollCanvas) -> CGFloat {
        let n = CGFloat(columns(c))
        return n * cardSize(c).width + (n - 1) * gap
    }

    private var items: [BrollTitlePreset] {
        let q = query.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty { return BrollTitlePreset.allCases.filter { $0.matches(q) } }
        return BrollTitleCatalog.presets(in: tab)
    }

    var body: some View {
        let size = Self.cardSize(canvas)
        let list = items
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(BrollTitleCategory.allCases) { c in tabButton(c) }
                Spacer(minLength: 8)
                FilesThemedField(text: $query, placeholder: L("Tasarım ara"), autofocus: false)
                    .frame(width: min(200, Self.gridWidth(canvas) * 0.4))
            }
            ScrollViewReader { proxy in ScrollView(.vertical, showsIndicators: true) {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(size.width), spacing: Self.gap), count: Self.columns(canvas)),
                          alignment: .leading, spacing: Self.gap) {
                    ForEach(list) { preset in
                        FilesBrollTitleCard(model: model, preset: preset, canvas: canvas, size: size)
                            .id(preset.id)
                            .onTapGesture { onPick(preset) }
                    }
                }
                .padding(.vertical, 2)
                if list.isEmpty {
                    Text(L("Sonuç yok"))
                        .font(.system(size: 12))
                        .foregroundStyle(p.titleSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                }
            }
            .onAppear { if let id = Self.initialScrollTo { proxy.scrollTo(id, anchor: .top) } }
            }
            .frame(width: Self.gridWidth(canvas), height: Self.listHeight)
        }
        .frame(width: Self.gridWidth(canvas))
        .onAppear { model.load(canvas) }
        .onChange(of: canvas) { model.load($0) }
    }

    private func tabButton(_ c: BrollTitleCategory) -> some View {
        let on = query.trimmingCharacters(in: .whitespaces).isEmpty && tab == c
        return Button { tab = c; query = "" } label: {
            Text(c.title)
                .font(.system(size: 12, weight: on ? .semibold : .regular))
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(RoundedRectangle(cornerRadius: p.theme == .glass ? 12 : 6, style: .continuous)
                    .fill(on ? p.accent.opacity(0.22) : p.controlFill))
                .foregroundStyle(on ? Color(nsColor: p.brollInk) : p.fg.opacity(0.85))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct FilesBrollTitleCard: View {
    @ObservedObject var model: FilesBrollTitleGalleryModel
    let preset: BrollTitlePreset
    let canvas: BrollCanvas
    let size: CGSize
    @Environment(\.filesPalette) private var p
    @State private var hover = false

    private var radius: CGFloat { p.theme == .windows ? 4 : (p.theme == .glass ? 10 : 8) }

    var body: some View {
        VStack(spacing: 6) {
            thumb
                .frame(width: size.width, height: size.height)
                .background(LinearGradient(colors: [Color(white: 0.25), Color(white: 0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(hover ? p.accent : p.fg.opacity(0.10), lineWidth: hover ? 2 : 1))
            Text(preset.title)
                .font(.system(size: 11.5, weight: hover ? .semibold : .regular))
                .lineLimit(1)
                .frame(width: size.width)
                .foregroundStyle(hover ? Color(nsColor: p.brollInk) : p.fg.opacity(0.85))
        }
        .contentShape(Rectangle())
        .onHover { h in
            hover = h
            model.hover(preset, h)
        }
        .onAppear { model.visible(preset, true) }
        .onDisappear { model.visible(preset, false) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder private var thumb: some View {
        if model.playing == preset, FilesBrollTitleGallery.frozenFrame == nil {
            TimelineView(.periodic(from: .now, by: 1 / BrollTitlePreviewFrames.fps)) { ctx in
                image(at: Int(ctx.date.timeIntervalSinceReferenceDate * BrollTitlePreviewFrames.fps))
            }
        } else {
            image(at: 0)
        }
    }

    @ViewBuilder private func image(at tick: Int) -> some View {
        if model.ready.contains(preset) || model.playing == preset, let frames = model.images(preset, canvas: canvas), !frames.isEmpty {
            Image(decorative: frames[((tick % frames.count) + frames.count) % frames.count], scale: 2)
                .resizable()
                .aspectRatio(contentMode: .fit)
        } else {
            Image(systemName: preset.symbol)
                .font(.system(size: 16, weight: .light))
                .foregroundStyle(p.fg.opacity(0.35))
        }
    }
}

// MARK: - Denetçi

/// Denetçideki bir değişikliğin alanı: geri almayı gruplamak için sabit anahtar
enum BrollTitleEditKey: Hashable {
    case text(Int), color(BrollTitleColorSlot), logo, uppercase, design, font, size, tracking, position

    /// Kalıcı ad: "text.0", "color.tone", "logo", "uppercase", "design", "font", "size", "tracking", "position"
    var name: String {
        switch self {
        case .text(let i): return "text.\(i)"
        case .color(let s): return "color.\(s.rawValue)"
        case .logo: return "logo"
        case .uppercase: return "uppercase"
        case .design: return "design"
        case .font: return "font"
        case .size: return "size"
        case .tracking: return "tracking"
        case .position: return "position"
        }
    }
}

/// Bir düzenleme olayı. Her `onChange`'den hemen önce `ended == false` ile gelir; aynı anahtarın düzenleme dizisi
/// bitince bir kez `ended == true` ile (onChange'siz) gelir: sürgü bırakıldı, metin alanında Return ya da 1 sn duraklama,
/// renk kuyusunda 0,6 sn duraklama, başka bir alan düzenlenmeye başladı, denetçi kapandı. Tek tıklık denetimler (renk
/// örneği, logo seç / kaldır, büyük harf, tasarım, yazı tipi, yeri sıfırla) değişikliğin hemen ardından biter
struct BrollTitleEdit: Equatable {
    let key: BrollTitleEditKey
    let ended: Bool
}

struct FilesBrollTitleInspector: View {
    let title: BrollTitle
    let onChange: (BrollTitle) -> Void
    let onEdit: (BrollTitleEdit) -> Void
    @State private var t: BrollTitle
    @State private var clipTick = 0
    @State private var run = EditRun()
    @Environment(\.filesPalette) private var p

    static let width: CGFloat = 288

    init(title: BrollTitle, onChange: @escaping (BrollTitle) -> Void, onEdit: @escaping (BrollTitleEdit) -> Void = { _ in }) {
        self.title = title
        self.onChange = onChange
        self.onEdit = onEdit
        _t = State(initialValue: title)
    }

    /// Açık düzenleme dizisi
    final class EditRun {
        var key: BrollTitleEditKey?
        var timer: DispatchWorkItem?
    }

    /// Dizi ne zaman biter
    private enum EditEnd { case now, after(Double), manual }

    static let swatches: [BrollRGBA] = [
        .white,
        BrollRGBA(r: 0.08, g: 0.08, b: 0.10),
        BrollRGBA(r: 1, g: 0.86, b: 0.16),
        BrollRGBA(r: 1, g: 0.55, b: 0.22),
        BrollRGBA(r: 0.93, g: 0.20, b: 0.20),
        BrollRGBA(r: 1, g: 0.45, b: 0.70),
        BrollRGBA(r: 0.25, g: 0.62, b: 1),
        BrollRGBA(r: 0.30, g: 0.88, b: 0.62),
    ]

    /// Önerilen aileler (macOS 13 ile gelir); bu Mac'te olmayan gösterilmez
    /// Hepsi Türkçe harfleri içerir
    static let suggested = ["Avenir Next", "Avenir Next Condensed", "Helvetica Neue", "Futura", "DIN Condensed", "DIN Alternate",
                            "Optima", "Didot", "Bodoni 72", "Baskerville", "Georgia", "Charter", "American Typewriter",
                            "Menlo", "Impact"]

    private static var familyCache: [String]?
    private static func families() -> [String] {
        if let f = familyCache { return f }
        let f = TitleFonts.families()
        familyCache = f
        return f
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            presetMenu
            ForEach(Array(t.preset.fields.enumerated()), id: \.offset) { i, label in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        caption(label)
                        Spacer(minLength: 0)
                        limitBadge(i)
                    }
                    FilesThemedField(text: textBinding(i), placeholder: label, autofocus: false, onSubmit: { finish() })
                }
            }
            divider
            row(L("Yazı tipi")) { fontMenu }
            row(L("Boyut")) {
                slider(Binding(get: { t.size }, set: { v in edit(.size, end: .manual) { $0.size = v } }), 0.5...2, percent: t.size)
            }
            .help(L("Tasarımın kendi boyutuna göre. Uzun metin yine de tuvale sığacak kadar küçülür"))
            row(L("Harf aralığı")) {
                slider(Binding(get: { t.tracking }, set: { v in edit(.tracking, end: .manual) { $0.tracking = v } }), 0...3, percent: t.tracking)
            }
            if t.preset.hasUppercase { row(L("Büyük harf")) {
                HStack {
                    Spacer(minLength: 0)
                    Toggle("", isOn: Binding(get: { t.uppercase }, set: { v in edit(.uppercase) { $0.uppercase = v } }))
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .labelsHidden()
                        .tint(p.accent)
                }
            }
            .help(L("Küçük etiketler tasarım gereği hep büyük harfle yazılır")) }
            if t.preset.usesImage {
                divider
                logoRow
            }
            divider
            ForEach(t.preset.colorSlots, id: \.self) { slot in
                switch slot {
                case .text: colorRow(slot, \.color)
                case .accent: colorRow(slot, \.accent)
                        .help(L("Çubuk, şerit, imleç, işaretleyici ve etiket zemini"))
                case .tone: colorRow(slot, \.tone)
                }
            }
            divider
            positionRows
        }
        .padding(14)
        .frame(width: Self.width, alignment: .leading)
        .foregroundStyle(p.fg)
        .onChange(of: title) { if $0 != t { t = $0 } }
        .onDisappear { finish() }
    }

    // MARK: Parçalar

    private func edit(_ key: BrollTitleEditKey, end: EditEnd = .now, _ change: (inout BrollTitle) -> Void) {
        var n = t
        change(&n)
        guard n != t else { return }
        if let open = run.key, open != key { finish() }
        run.key = key
        onEdit(BrollTitleEdit(key: key, ended: false))
        t = n
        onChange(n)
        switch end {
        case .now: finish()
        case .after(let s):
            run.timer?.cancel()
            let w = DispatchWorkItem { [run, onEdit] in
                guard let k = run.key, k == key else { return }
                run.key = nil; run.timer = nil
                onEdit(BrollTitleEdit(key: k, ended: true))
            }
            run.timer = w
            DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: w)
        case .manual: break
        }
    }

    /// Açık düzenleme dizisini bitir
    private func finish() {
        run.timer?.cancel(); run.timer = nil
        guard let k = run.key else { return }
        run.key = nil
        onEdit(BrollTitleEdit(key: k, ended: true))
    }

    private func textBinding(_ i: Int) -> Binding<String> {
        Binding(get: { t.preset.limited(t.text(i), field: i) }, set: { v in
            let cut = t.preset.limited(v, field: i)
            // Sınırı aşan yazı alanda kalmasın: değer değişmese de alan yeniden çizilsin
            if cut != v { clipTick &+= 1 }
            edit(.text(i), end: .after(1.0)) { x in
                while x.texts.count <= i { x.texts.append("") }
                x.texts[i] = cut
            }
        })
    }

    private var divider: some View {
        Rectangle().fill(p.fg.opacity(p.dark ? 0.10 : 0.09)).frame(height: 1)
    }

    /// Sınıra yaklaşınca harf sayısı (çizilen metin en çok bu kadardır)
    @ViewBuilder private func limitBadge(_ i: Int) -> some View {
        let n = t.preset.limited(t.text(i), field: i).count, m = t.preset.maxLength(i)
        if n * 10 >= m * 8 || clipTick < 0 {
            Text("\(n)/\(m)")
                .font(.system(size: 10.5).monospacedDigit())
                .foregroundStyle(n >= m ? Color(nsColor: p.brollInk) : p.titleSecondary)
                .help(L("Bu alana en çok bu kadar harf yazılır"))
        }
    }

    private func caption(_ s: String) -> some View {
        Text(s).font(.system(size: 11.5)).foregroundStyle(p.titleSecondary).lineLimit(1)
    }

    private func row<C: View>(_ label: String, @ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 10) {
            caption(label).frame(width: 82, alignment: .leading)
            c().frame(maxWidth: .infinity)
        }
        .frame(minHeight: 22)
    }

    private func slider(_ value: Binding<Double>, _ range: ClosedRange<Double>, percent v: Double) -> some View {
        HStack(spacing: 8) {
            Slider(value: value, in: range, onEditingChanged: { editing in if !editing { finish() } })
                .controlSize(.small)
                .tint(p.accent)
            Text(LPercent(Int((v * 100).rounded())))
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(p.fg.opacity(0.75))
                .frame(width: 38, alignment: .trailing)
        }
    }

    private func chip(_ text: String, symbol: String? = nil) -> some View {
        HStack(spacing: 6) {
            if let s = symbol { Image(systemName: s).font(.system(size: 11, weight: .medium)).frame(width: 14) }
            Text(text).font(.system(size: 12)).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 4)
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)).opacity(0.55)
        }
        .padding(.horizontal, 9)
        .frame(height: p.theme == .windows ? 28 : 26)
        .background(RoundedRectangle(cornerRadius: p.theme == .glass ? 13 : (p.theme == .windows ? 4 : 6), style: .continuous)
            .fill(p.controlFill))
        .contentShape(Rectangle())
    }

    private var presetMenu: some View {
        Button {
            // Kategori başına alt menü
            let items = BrollTitleCategory.allCases.compactMap { c -> BrollTitleMenu.Item? in
                let list = BrollTitleCatalog.presets(in: c)
                guard !list.isEmpty else { return nil }
                return BrollTitleMenu.Item(title: c.title, checked: t.preset.category == c, sub: list.map { pr in
                    BrollTitleMenu.Item(title: pr.title, symbol: pr.symbol, checked: pr == t.preset) {
                        guard pr != t.preset else { return }
                        edit(.design) { $0 = $0.switched(to: pr) }
                    }
                })
            }
            BrollTitleMenu.pop(items)
        } label: {
            chip(t.preset.title, symbol: t.preset.symbol)
        }
        .buttonStyle(.plain)
        .help(L("Başka bir tasarıma geç. Metinler kalır"))
    }

    private var fontMenu: some View {
        Button {
            let installed = Set(Self.families())
            var items = [BrollTitleMenu.Item(title: L("Tasarımın yazı tipi"), checked: t.font.isEmpty) { edit(.font) { $0.font = "" } }, .separator]
            items += Self.suggested.filter { installed.contains($0) }.map { f in
                BrollTitleMenu.Item(title: f, font: f, checked: f == t.font) { edit(.font) { $0.font = f } }
            }
            items.append(.separator)
            items.append(BrollTitleMenu.Item(title: L("Bütün yazı tipleri"), sub: Self.families().map { f in
                BrollTitleMenu.Item(title: f, checked: f == t.font) { edit(.font) { $0.font = f } }
            }))
            BrollTitleMenu.pop(items)
        } label: {
            chip(t.font.isEmpty ? L("Tasarımın yazı tipi") : t.font)
        }
        .buttonStyle(.plain)
        .help(L("Tasarımın kalınlığına en yakın biçimi kullanılır"))
    }

    private func colorRow(_ slot: BrollTitleColorSlot, _ key: WritableKeyPath<BrollTitle, BrollRGBA>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            caption(slot.label)
            HStack(spacing: 5) {
                ForEach(Self.swatches.indices, id: \.self) { i in
                    let c = Self.swatches[i]
                    let on = Self.same(c, t[keyPath: key])
                    Button { edit(.color(slot)) { $0[keyPath: key] = c } } label: {
                        Circle()
                            .fill(Color(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: 1))
                            .overlay(Circle().strokeBorder(p.fg.opacity(0.25), lineWidth: 0.5))
                            .padding(on ? 3 : 1)
                            .overlay(Circle().strokeBorder(on ? p.accent : .clear, lineWidth: 1.5))
                            .frame(width: 19, height: 19)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
                Spacer(minLength: 0)
                ColorPicker("", selection: colorBinding(slot, key), supportsOpacity: false)
                    .labelsHidden()
                    .frame(width: 44, height: 22)
                    .fixedSize()
                    .help(L("Başka bir renk"))
            }
        }
    }

    private static func same(_ a: BrollRGBA, _ b: BrollRGBA) -> Bool {
        abs(a.r - b.r) < 0.01 && abs(a.g - b.g) < 0.01 && abs(a.b - b.b) < 0.01
    }

    private func colorBinding(_ slot: BrollTitleColorSlot, _ key: WritableKeyPath<BrollTitle, BrollRGBA>) -> Binding<Color> {
        Binding(get: {
            let c = t[keyPath: key]
            return Color(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: 1)
        }, set: { col in
            guard let ns = NSColor(col).usingColorSpace(.sRGB) else { return }
            let c = BrollRGBA(r: Double(ns.redComponent), g: Double(ns.greenComponent), b: Double(ns.blueComponent))
            // Renk kuyusunun kapandığı bilinmez: 0,6 sn duraklamada dizi biter
            edit(.color(slot), end: .after(0.6)) { $0[keyPath: key] = c }
        })
    }

    /// Logo / görsel: seçilen dosyanın adı, seç ve kaldır
    private var logoRow: some View {
        HStack(spacing: 8) {
            caption(L("Logo"))
            Spacer(minLength: 4)
            Button {
                // Görsel arka planda çözülür, hazır olunca seçilir (yer tutucu o ana kadar kalır)
                Self.pickImage { url in
                    BrollTitleRenderer.prepareImage(url) { ok in if ok { edit(.logo) { $0.logo = url } } }
                }
            } label: {
                chip(t.logo?.lastPathComponent ?? L("Görsel seç"), symbol: "photo")
            }
            .buttonStyle(.plain)
            .frame(maxWidth: 170)
            .help(L("PNG, JPEG, HEIC, PDF ya da SVG. Seçmezsen yerine boş bir işaret çizilir"))
            if t.logo != nil {
                Button { edit(.logo) { $0.logo = nil } } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .foregroundStyle(p.fg.opacity(0.6))
                .help(L("Görseli kaldır"))
            }
        }
    }

    /// Deneme düzeneği bunu değiştirir: gerçek açma paneli yalnız uygulamada
    @MainActor static var imagePicker: (@escaping (URL) -> Void) -> Void = { done in
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .heic, .pdf, .svg, .image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.begin { r in
            if r == .OK, let u = panel.url { done(u) }
        }
    }

    private static func pickImage(_ done: @escaping (URL) -> Void) { imagePicker(done) }

    @ViewBuilder private var positionRows: some View {
        HStack {
            caption(L("Yerleşim"))
            Spacer()
            Button {
                edit(.position) { $0.center = $0.preset.defaultCenter }
            } label: {
                Image(systemName: "arrow.counterclockwise").font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.plain)
            .foregroundStyle(p.fg.opacity(0.7))
            .disabled(t.center == t.preset.defaultCenter)
            .help(L("Tasarımın kendi yerine al"))
        }
        if !t.preset.fullWidth {
            row(L("Yatay")) {
                slider(Binding(get: { Double(t.center.x) }, set: { v in edit(.position, end: .manual) { $0.center.x = CGFloat(v) } }), 0...1, percent: Double(t.center.x))
            }
        }
        row(L("Dikey")) {
            slider(Binding(get: { Double(t.center.y) }, set: { v in edit(.position, end: .manual) { $0.center.y = CGFloat(v) } }), 0...1, percent: Double(t.center.y))
        }
        .help(L("Tasarım her zaman görüntünün içinde kalır"))
    }
}

/// Denetçinin çiplerinin açtığı sistem menüsü (imlecin altında), alt menü destekli
@MainActor enum BrollTitleMenu {
    struct Item {
        var title = ""
        var symbol: String?
        var font: String?
        var checked = false
        var action: (() -> Void)?
        var sub: [Item]?
        var isSeparator = false
        init(title: String, symbol: String? = nil, font: String? = nil, checked: Bool = false, action: @escaping () -> Void) {
            self.title = title; self.symbol = symbol; self.font = font; self.checked = checked; self.action = action
        }
        init(title: String, checked: Bool = false, sub: [Item]) { self.title = title; self.checked = checked; self.sub = sub }
        private init() { isSeparator = true }
        static var separator: Item { Item() }
    }

    final class Target: NSObject {
        let action: () -> Void
        init(_ a: @escaping () -> Void) { action = a }
        @objc func run(_ sender: Any?) { action() }
    }

    private static func build(_ items: [Item], _ targets: inout [Target]) -> NSMenu {
        let menu = NSMenu()
        for it in items {
            if it.isSeparator { menu.addItem(.separator()); continue }
            let mi = NSMenuItem(title: it.title, action: nil, keyEquivalent: "")
            if let sub = it.sub {
                mi.submenu = build(sub, &targets)
            } else {
                let t = Target(it.action ?? {})
                targets.append(t)
                mi.action = #selector(Target.run(_:))
                mi.target = t
            }
            mi.state = it.checked ? .on : .off
            if let s = it.symbol { mi.image = NSImage(systemSymbolName: s, accessibilityDescription: nil) }
            if let f = it.font, let nf = NSFont(name: f, size: 13) ?? NSFontManager.shared.font(withFamily: f, traits: [], weight: 5, size: 13) {
                mi.attributedTitle = NSAttributedString(string: it.title, attributes: [.font: nf])
            }
            menu.addItem(mi)
        }
        return menu
    }

    static func pop(_ items: [Item]) {
        var targets: [Target] = []
        let menu = build(items, &targets)
        withExtendedLifetime(targets) {
            menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
    }
}

extension FilesPalette {
    /// İkincil metin: Missing temasında açık varyantta da okunur (her zaman beyaz olan `secondary` yerine); Finder'da sistem rengi
    var titleSecondary: Color { theme == .finder ? secondary : fg.opacity(0.55) }
}
