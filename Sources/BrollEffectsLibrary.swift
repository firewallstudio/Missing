import AppKit
import SwiftUI
import CoreImage

// MARK: - B-roll: efekt kitaplığı (sahnenin solunda)
//
// Arama, kategori çipleri ve iki sütunlu kart ızgarası. Kartta efektin seçili klibin küçük resmine (yoksa uygulamanın
// kendi örnek resmine) uygulanmış durgun karesi; imleç üstündeyken hareketli efekt 2 sn'lik döngüyle oynar.
// "+" ya da çift tıklama seçili klibe / öğeye ekler (`onAdd`); kart sürüklenebilir (`dragType`, kind.rawValue).
// Kareler arka planda, kart boyunda çizilir; bellek sınırlıdır (durgun kareler bütçeli, döngü yalnız bir kart).
// Liste `BrollEffectKind.allCases`'ten gelir: yeni efekt eklenince burada değişiklik gerekmez.

/// Kartların görüntüleri. Görünen kartın durgun karesi arka planda çizilir; en çok `stillBudget` bayt tutulur,
/// görünmeyenlerin en eskisi önce bırakılır. Ekrandan çıkan kartın bekleyen işi iptal edilir. Döngü yalnız imlecin
/// altındaki hareketli efekt için hazırlanır, imleç ayrılınca bırakılır
final class BrollEffectPreviewCache: @unchecked Sendable {
    static let fps = 15.0
    static let loopSeconds = 2.0
    static let loopFrames = Int(loopSeconds * fps)
    /// Durgun karelere ayrılan bellek (bayt); döngü bunun dışında en çok loopFrames kare
    static let stillBudget = 10 * 1_048_576

    /// Piksel boyu (kartın 2 katı)
    let size: CGSize
    let maxStills: Int
    private let sample: CGImage?
    private let lock = NSLock()
    private var stills: [BrollEffectKind: CGImage] = [:]
    private var recency: [BrollEffectKind] = []
    private var visible: Set<BrollEffectKind> = []
    private var pending: [BrollEffectKind] = []
    private var draining = false
    private var cancelled = false
    private var loop: (kind: BrollEffectKind, frames: [CGImage])?
    private var generation = 0
    private let context = CIContext(options: [.cacheIntermediates: false, .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])
    private let space = CGColorSpace(name: CGColorSpace.sRGB)!
    private let queue = DispatchQueue(label: "broll.effect.thumbs", qos: .userInitiated)
    /// Ölçeklenmiş örnek ve parlaklık izi: ilk isteyen iş parçacığı hazırlar (durgun kare kuyruğu ya da döngü),
    /// ötekisi bekler; ikisi de yalnız `prepLock` altında okunur / yazılır
    private let prepLock = NSLock()
    private var source: CIImage?
    private var base: [Float]?

    /// Ölçümler (deneme düzeneği), `lock` altında
    private var counted = (n: 0, seconds: 0.0)
    var renderCount: Int { lock.lock(); defer { lock.unlock() }; return counted.n }
    var renderSeconds: Double { lock.lock(); defer { lock.unlock() }; return counted.seconds }

    init(sample: CGImage?, size: CGSize, budget: Int = BrollEffectPreviewCache.stillBudget) {
        self.sample = sample
        self.size = size
        maxStills = max(8, budget / max(1, Int(size.width * size.height) * 4))
    }

    func still(_ k: BrollEffectKind) -> CGImage? {
        lock.lock(); defer { lock.unlock() }
        return stills[k]
    }

    func loopFrames(_ k: BrollEffectKind) -> [CGImage]? {
        lock.lock(); defer { lock.unlock() }
        return loop?.kind == k ? loop?.frames : nil
    }

    /// Tutulan kare sayısı ve bayt
    var stats: (stills: Int, loopFrames: Int, bytes: Int) {
        lock.lock(); defer { lock.unlock() }
        let px = Int(size.width * size.height) * 4
        let lf = loop?.frames.count ?? 0
        return (stills.count, lf, (stills.count + lf) * px)
    }

    var pendingCount: Int {
        lock.lock(); defer { lock.unlock() }
        return pending.count
    }

    /// Örnek resim değişti / kitaplık kapandı: bekleyen iş bırakılır
    func cancel() {
        lock.lock()
        cancelled = true
        pending.removeAll()
        generation += 1
        lock.unlock()
    }

    // MARK: Çizim

    /// Kart boyunda, kaplayacak biçimde ölçeklenmiş örnek (bir kez)
    private func prepared() -> CIImage {
        prepLock.lock(); defer { prepLock.unlock() }
        if let s = source { return s }
        let rect = CGRect(origin: .zero, size: size)
        let cg = sample ?? BrollEffectSample.image
        let img = CIImage(cgImage: cg)
        let e = img.extent
        let k = max(size.width / max(1, e.width), size.height / max(1, e.height))
        let scaled = img.transformed(by: CGAffineTransform(scaleX: k, y: k))
        let moved = scaled.transformed(by: CGAffineTransform(translationX: (size.width - scaled.extent.width) / 2 - scaled.extent.minX,
                                                             y: (size.height - scaled.extent.height) / 2 - scaled.extent.minY))
            .clampedToExtent().cropped(to: rect)
        // Bir kez bitmap'e: her efekt büyük kaynağı yeniden ölçeklemesin
        let out = context.createCGImage(moved, from: rect, format: .RGBA8, colorSpace: space).map { CIImage(cgImage: $0) } ?? moved
        source = out
        return out
    }

    static func seed(_ k: BrollEffectKind) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in k.rawValue.utf8 { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }
        return h
    }

    private func output(_ k: BrollEffectKind, t: Double) -> CIImage {
        let rect = CGRect(origin: .zero, size: size)
        let src = prepared()
        let out = BrollEffects.apply([BrollEffect(k)], to: src, canvas: size, t: t, duration: Self.loopSeconds, cover: true, seed: Self.seed(k))
        return out.cropped(to: rect).composited(over: CIImage(color: .black).cropped(to: rect))
    }

    /// Hareket efektinin durgun karesi: önceki iki anın soluk izleri üstte (hareketin yönü görünsün)
    private func trail(_ k: BrollEffectKind, t: Double) -> CIImage {
        var img = output(k, t: t)
        for (dt, a) in [(0.5, 0.16), (0.25, 0.3)] where t - dt >= 0 {
            let ghost = output(k, t: t - dt).applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(a))])
            img = ghost.composited(over: img)
        }
        return img.cropped(to: CGRect(origin: .zero, size: size))
    }

    func frame(_ k: BrollEffectKind, t: Double, still: Bool = false) -> CGImage? {
        let t0 = CFAbsoluteTimeGetCurrent()
        let img = still && k.category == .motion ? trail(k, t: t) : output(k, t: t)
        let cg = context.createCGImage(img, from: CGRect(origin: .zero, size: size), format: .RGBA8, colorSpace: space)
        let dt = CFAbsoluteTimeGetCurrent() - t0
        lock.lock(); counted.n += 1; counted.seconds += dt; lock.unlock()
        return cg
    }

    /// Küçük (16 × 9) parlaklık izi: durgun kare seçimi için
    private func probe(_ img: CIImage) -> [Float] {
        let w = 16, h = 9
        let small = img.transformed(by: CGAffineTransform(scaleX: CGFloat(w) / size.width, y: CGFloat(h) / size.height))
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        context.render(small, toBitmap: &buf, rowBytes: w * 4, bounds: CGRect(x: 0, y: 0, width: w, height: h),
                       format: .RGBA8, colorSpace: space)
        var out = [Float](repeating: 0, count: w * h * 3)
        for i in 0..<(w * h) { for c in 0..<3 { out[i * 3 + c] = Float(buf[i * 4 + c]) / 255 } }
        return out
    }

    /// Hareketli efektin durgun karesi: döngünün, kaynaktan en çok ayrışan ama karanlığa gömülmemiş anı
    func stillTime(_ k: BrollEffectKind) -> Double {
        guard k.animated else { return 0 }
        let src = prepared()
        prepLock.lock()
        if base == nil { base = probe(src) }
        let b = base!
        prepLock.unlock()
        let baseLum = b.reduce(0, +) / Float(b.count)
        var best = (t: 1.0, score: -Float.greatestFiniteMagnitude)
        for t in [0.3, 0.6, 1.0, 1.4] {
            let p = probe(output(k, t: t))
            var diff: Float = 0
            for i in 0..<p.count { diff += abs(p[i] - b[i]) }
            diff /= Float(p.count)
            let lum = p.reduce(0, +) / Float(p.count)
            // Çoğu karanlık (giriş efektinin başı) olan kare seçilmesin
            let score = diff - (lum < baseLum * 0.55 ? 1 : 0)
            if score > best.score { best = (t, score) }
        }
        return best.t
    }

    // MARK: Sıra

    /// Kart göründü / kayboldu. Görünenin karesi yoksa sıraya girer; her kare bitince `ready`
    func setVisible(_ k: BrollEffectKind, _ on: Bool, ready: @escaping @Sendable (BrollEffectKind, Bool) -> Void) {
        lock.lock()
        if on {
            visible.insert(k)
            if stills[k] == nil, !pending.contains(k) { pending.append(k) }
        } else {
            visible.remove(k)
            pending.removeAll { $0 == k }
        }
        let start = !draining && !pending.isEmpty && !cancelled
        if start { draining = true }
        lock.unlock()
        if start { queue.async { [self] in drain(ready) } }
    }

    private func drain(_ ready: @escaping @Sendable (BrollEffectKind, Bool) -> Void) {
        while true {
            lock.lock()
            // İlk görünen önce (ızgaranın üstünden aşağı)
            guard !cancelled, !pending.isEmpty else { draining = false; lock.unlock(); return }
            let k = pending.removeFirst()
            lock.unlock()
            let cg = autoreleasepool { frame(k, t: stillTime(k), still: true) }
            guard let cg else { continue }
            var dropped: [BrollEffectKind] = []
            lock.lock()
            if cancelled { lock.unlock(); continue }
            stills[k] = cg
            recency.removeAll { $0 == k }
            recency.append(k)
            while stills.count > maxStills, let i = recency.firstIndex(where: { !visible.contains($0) }) {
                let old = recency.remove(at: i)
                stills[old] = nil
                dropped.append(old)
            }
            lock.unlock()
            dropped.forEach { ready($0, false) }
            ready(k, true)
        }
    }

    /// Yeni döngü isteği: önceki döngü hemen bırakılır
    func beginLoop() -> Int {
        lock.lock(); defer { lock.unlock() }
        generation += 1
        loop = nil
        return generation
    }

    /// Döngüyü hazırla (arka planda); istek bu arada eskidiyse bırakır
    func renderLoop(_ k: BrollEffectKind, generation g: Int) -> Bool {
        var out: [CGImage] = []
        out.reserveCapacity(Self.loopFrames)
        for f in 0..<Self.loopFrames {
            lock.lock(); let stale = generation != g; lock.unlock()
            if stale { return false }
            if let cg = autoreleasepool(invoking: { frame(k, t: Double(f) / Self.fps) }) { out.append(cg) }
        }
        lock.lock(); defer { lock.unlock() }
        guard generation == g else { return false }
        loop = (k, out)
        return true
    }
}

/// Örnek resim yokken kullanılan, uygulamanın kendi çizdiği manzara (gün batımı, dağlar, göl, ağaçlar)
enum BrollEffectSample {
    static let image: CGImage = draw()

    private static func draw() -> CGImage {
        let w = 640, h = 360
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let W = CGFloat(w), H = CGFloat(h)
        func col(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: space, components: [r, g, b, a])! }
        // Gökyüzü
        let sky = CGGradient(colorsSpace: space, colors: [col(0.10, 0.16, 0.40), col(0.47, 0.30, 0.58), col(0.98, 0.56, 0.36), col(1.0, 0.80, 0.52)] as CFArray,
                             locations: [0, 0.45, 0.8, 1])!
        c.drawLinearGradient(sky, start: CGPoint(x: 0, y: H), end: CGPoint(x: 0, y: H * 0.36), options: [.drawsAfterEndLocation])
        // Güneş ve hâlesi
        let sun = CGPoint(x: W * 0.66, y: H * 0.50)
        let halo = CGGradient(colorsSpace: space, colors: [col(1, 0.9, 0.6, 0.85), col(1, 0.7, 0.45, 0)] as CFArray, locations: [0, 1])!
        c.drawRadialGradient(halo, startCenter: sun, startRadius: 0, endCenter: sun, endRadius: 120, options: [])
        c.setFillColor(col(1, 0.95, 0.78))
        c.fillEllipse(in: CGRect(x: sun.x - 34, y: sun.y - 34, width: 68, height: 68))
        // Bulut şeritleri
        c.setFillColor(col(1, 0.85, 0.80, 0.35))
        for (x, y, l) in [(0.08, 0.84, 0.30), (0.52, 0.78, 0.26), (0.30, 0.70, 0.18)] as [(CGFloat, CGFloat, CGFloat)] {
            c.fill(CGRect(x: W * x, y: H * y, width: W * l, height: 5))
            c.fill(CGRect(x: W * (x + 0.04), y: H * y + 8, width: W * l * 0.6, height: 4))
        }
        // Uzak dağlar
        c.setFillColor(col(0.36, 0.24, 0.44))
        c.move(to: CGPoint(x: 0, y: H * 0.36))
        for (x, y) in [(0.0, 0.52), (0.12, 0.62), (0.22, 0.50), (0.36, 0.66), (0.48, 0.48), (0.60, 0.42), (0.74, 0.58), (0.86, 0.47), (1.0, 0.56)] as [(CGFloat, CGFloat)] {
            c.addLine(to: CGPoint(x: W * x, y: H * y))
        }
        c.addLine(to: CGPoint(x: W, y: H * 0.36)); c.closePath(); c.fillPath()
        // Yakın tepeler
        c.setFillColor(col(0.14, 0.12, 0.24))
        c.move(to: CGPoint(x: 0, y: H * 0.34))
        for (x, y) in [(0.0, 0.44), (0.18, 0.40), (0.32, 0.47), (0.46, 0.38), (0.70, 0.40), (0.88, 0.45), (1.0, 0.40)] as [(CGFloat, CGFloat)] {
            c.addLine(to: CGPoint(x: W * x, y: H * y))
        }
        c.addLine(to: CGPoint(x: W, y: H * 0.34)); c.closePath(); c.fillPath()
        // Göl
        let lake = CGGradient(colorsSpace: space, colors: [col(0.95, 0.60, 0.42), col(0.20, 0.16, 0.36)] as CFArray, locations: [0, 1])!
        c.saveGState()
        c.clip(to: CGRect(x: 0, y: 0, width: W, height: H * 0.36))
        c.drawLinearGradient(lake, start: CGPoint(x: 0, y: H * 0.36), end: CGPoint(x: 0, y: 0), options: [])
        c.setFillColor(col(1, 0.92, 0.75, 0.55))
        for i in 0..<9 {
            let y = H * 0.33 - CGFloat(i) * 12, l = 70 - CGFloat(i) * 6
            c.fill(CGRect(x: sun.x - l / 2 + CGFloat(i % 3) * 4, y: y, width: l, height: 2.5))
        }
        c.restoreGState()
        // Kıyı ve çam ağaçları
        c.setFillColor(col(0.06, 0.06, 0.10))
        c.fill(CGRect(x: 0, y: H * 0.33, width: W * 0.34, height: H * 0.04))
        for (x, s) in [(0.03, 1.0), (0.08, 1.35), (0.13, 0.9), (0.19, 1.2), (0.25, 0.8)] as [(CGFloat, CGFloat)] {
            let bx = W * x, by = H * 0.35, th = 70 * s, tw = 26 * s
            for j in 0..<3 {
                let jy = by + th * CGFloat(j) * 0.28
                let jw = tw * (1 - CGFloat(j) * 0.25)
                c.move(to: CGPoint(x: bx - jw / 2, y: jy)); c.addLine(to: CGPoint(x: bx + jw / 2, y: jy))
                c.addLine(to: CGPoint(x: bx, y: jy + th * 0.5)); c.closePath(); c.fillPath()
            }
        }
        return c.makeImage()!
    }
}

@MainActor final class FilesBrollEffectsLibraryModel: ObservableObject {
    @Published private(set) var ready: Set<BrollEffectKind> = []
    @Published private(set) var playing: BrollEffectKind?
    private(set) var cache: BrollEffectPreviewCache?
    private var sampleID: ObjectIdentifier??
    private var hovered: BrollEffectKind?
    private var shown: Set<BrollEffectKind> = []

    static var pixelSize: CGSize {
        CGSize(width: FilesBrollEffectsLibrary.cardWidth * 2, height: FilesBrollEffectsLibrary.previewHeight * 2)
    }

    /// Deneme düzeneği: en son açılan kitaplığın modeli
    static weak var current: FilesBrollEffectsLibraryModel?

    /// Örnek resim (nil: yerleşik) değişince bütün kareler yeniden çizilir
    func load(_ sample: CGImage?) {
        Self.current = self
        let id = sample.map { ObjectIdentifier($0) }
        if cache != nil, sampleID == .some(id) { return }
        cache?.cancel()
        sampleID = .some(id)
        cache = BrollEffectPreviewCache(sample: sample, size: Self.pixelSize)
        ready = []
        playing = nil
        for k in shown { request(k, true) }
        if let h = hovered { hover(h, true) }
    }

    /// Kitaplık kapandı
    func close() {
        cache?.cancel()
        cache = nil
        sampleID = nil
        ready = []
        playing = nil
    }

    func visible(_ k: BrollEffectKind, _ on: Bool) {
        if on { shown.insert(k) } else { shown.remove(k) }
        request(k, on)
    }

    private func request(_ k: BrollEffectKind, _ on: Bool) {
        guard let c = cache else { return }
        c.setVisible(k, on) { q, has in
            Task { @MainActor [weak self] in
                guard let self, self.cache === c else { return }
                if has { self.ready.insert(q) } else { self.ready.remove(q) }
            }
        }
    }

    /// İmleç kartın üstünde: hareketli efektin döngüsü hazırlanır, ayrılınca bırakılır
    func hover(_ k: BrollEffectKind, _ on: Bool) {
        if on { hovered = k } else if hovered == k { hovered = nil } else { return }
        guard let c = cache else { return }
        let g = c.beginLoop()
        playing = nil
        guard on, k.animated else { return }
        Task.detached(priority: .userInitiated) { [weak self] in
            guard c.renderLoop(k, generation: g) else { return }
            Task { @MainActor [weak self] in
                guard let self, self.cache === c, self.hovered == k else { return }
                self.playing = k
            }
        }
    }

    func images(_ k: BrollEffectKind) -> [CGImage]? {
        guard let c = cache else { return nil }
        if playing == k, let l = c.loopFrames(k), !l.isEmpty { return l }
        return c.still(k).map { [$0] }
    }
}

// MARK: - Kitaplık

struct FilesBrollEffectsLibrary: View {
    let sample: CGImage?
    let canAdd: Bool
    /// `canAdd` false iken "+" ipucu (ör. efekt sınırı); nil: "Önce bir klip seç"
    let addHint: String?
    let onAdd: (BrollEffectKind) -> Void
    @StateObject private var model = FilesBrollEffectsLibraryModel()
    @State private var category: BrollEffectCategory?
    @State private var query = ""
    @Environment(\.filesPalette) private var p

    static let dragType = NSPasteboard.PasteboardType("com.firewallstudio.audiotab.broll-effect")
    static let width: CGFloat = 264
    static let inset: CGFloat = 12
    static let gap: CGFloat = 8
    static let cardWidth: CGFloat = floor((width - inset * 2 - gap) / 2)
    static let previewHeight: CGFloat = round(cardWidth * 9 / 16)

    /// Deneme düzeneği: açılışta bu kategori / arama; imleç bu kartta, döngü bu karede donuk
    @MainActor static var initialCategory: BrollEffectCategory?
    @MainActor static var initialQuery: String?
    @MainActor static var previewHover: BrollEffectKind?
    @MainActor static var frozenTick: Int?

    init(sample: CGImage?, canAdd: Bool, addHint: String? = nil, onAdd: @escaping (BrollEffectKind) -> Void) {
        self.sample = sample
        self.canAdd = canAdd
        self.addHint = addHint
        self.onAdd = onAdd
        _category = State(initialValue: Self.initialCategory)
        _query = State(initialValue: Self.initialQuery ?? "")
    }

    // MARK: Süzme

    /// Arama için katlama: Türkçe İ/ı/I/i aynı, aksan ve büyük harf yok sayılır
    static func fold(_ s: String) -> String {
        s.lowercased(with: Locale(identifier: "tr_TR"))
            .replacingOccurrences(of: "ı", with: "i")
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    /// Her kelime adda, kategoride ya da efektin kodunda geçmeli
    static func matches(_ k: BrollEffectKind, _ query: String) -> Bool {
        let words = fold(query).split(whereSeparator: { $0.isWhitespace })
        guard !words.isEmpty else { return true }
        let hay = fold(k.title + " " + k.category.title + " " + k.rawValue)
        return words.allSatisfy { hay.contains($0) }
    }

    static func items(category: BrollEffectCategory?, query: String) -> [BrollEffectKind] {
        BrollEffectKind.allCases.filter { (category == nil || $0.category == category) && matches($0, query) }
    }

    /// Kartın sürükleme yükü: `dragType` altında kind.rawValue (UTF-8); NSPasteboard.string(forType:) ile okunur
    static func dragProvider(_ k: BrollEffectKind) -> NSItemProvider {
        let item = NSItemProvider()
        item.registerDataRepresentation(forTypeIdentifier: dragType.rawValue, visibility: .all) { done in
            done(Data(k.rawValue.utf8), nil)
            return nil
        }
        item.suggestedName = k.title
        return item
    }

    // MARK: Görünüm

    var body: some View {
        let list = Self.items(category: category, query: query)
        VStack(alignment: .leading, spacing: 10) {
            FilesThemedField(text: $query, placeholder: L("Efekt ara"), autofocus: false)
            BrollEffectChipFlow(spacing: 5) {
                chip(nil)
                ForEach(BrollEffectCategory.allCases, id: \.self) { chip($0) }
            }
            ScrollView(.vertical, showsIndicators: true) {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(Self.cardWidth), spacing: Self.gap), count: 2),
                          alignment: .leading, spacing: 12) {
                    ForEach(list, id: \.self) { k in
                        FilesBrollEffectCard(model: model, kind: k, canAdd: canAdd, addHint: addHint, onAdd: onAdd)
                    }
                }
                .padding(.bottom, 12)
                if list.isEmpty {
                    Text(L("Sonuç yok"))
                        .font(.system(size: 12))
                        .foregroundStyle(p.theme == .finder ? p.secondary : p.fg.opacity(0.55))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 30)
                }
            }
        }
        .padding(.horizontal, Self.inset)
        .padding(.top, Self.inset)
        .frame(width: Self.width, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .top)
        .foregroundStyle(p.fg)
        .onAppear { model.load(sample) }
        .onDisappear { model.close() }
        .onChange(of: sample.map { ObjectIdentifier($0) }) { _ in model.load(sample) }
    }

    private func chip(_ c: BrollEffectCategory?) -> some View {
        let on = category == c
        return Button { category = c } label: {
            Text(c?.title ?? L("Tümü"))
                .font(.system(size: 11.5, weight: on ? .semibold : .regular))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 9)
                .frame(height: 22)
                .background(RoundedRectangle(cornerRadius: p.theme == .glass ? 11 : (p.theme == .windows ? 4 : 6), style: .continuous)
                    .fill(on ? p.accent.opacity(0.22) : p.controlFill))
                .foregroundStyle(on ? Color(nsColor: p.brollInk) : p.fg.opacity(0.82))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct FilesBrollEffectCard: View {
    @ObservedObject var model: FilesBrollEffectsLibraryModel
    let kind: BrollEffectKind
    let canAdd: Bool
    var addHint: String? = nil
    let onAdd: (BrollEffectKind) -> Void
    @Environment(\.filesPalette) private var p
    @State private var hover = false

    /// Eklenemezken gösterilen ipucu
    static func addHelp(canAdd: Bool, hint: String?) -> String { canAdd ? L("Ekle") : (hint ?? L("Önce bir klip seç")) }

    /// Bütün ekleme yolları ("+", çift tık) buradan geçer: eklenemezken hiçbir şey yapmaz
    static func add(_ k: BrollEffectKind, canAdd: Bool, _ onAdd: (BrollEffectKind) -> Void) -> Bool {
        guard canAdd else { return false }
        onAdd(k)
        return true
    }

    private var radius: CGFloat { p.theme == .windows ? 4 : (p.theme == .glass ? 10 : 7) }
    private var hot: Bool { hover || FilesBrollEffectsLibrary.previewHover == kind }

    var body: some View {
        let w = FilesBrollEffectsLibrary.cardWidth, h = FilesBrollEffectsLibrary.previewHeight
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        VStack(spacing: 5) {
            thumb
                .frame(width: w, height: h)
                .background(Color.black)
                .clipShape(shape)
                .overlay(shape.strokeBorder(hot ? p.accent : p.fg.opacity(0.10), lineWidth: hot ? 2 : 1))
                .overlay(alignment: .bottomLeading) {
                    if kind.animated, model.playing != kind {
                        Image(systemName: "play.fill")
                            .font(.system(size: 6.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.9))
                            .frame(width: 15, height: 15)
                            .background(Circle().fill(.black.opacity(0.45)))
                            .padding(5)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if hot { addButton.padding(5) }
                }
            Text(kind.title)
                .font(.system(size: 11, weight: hot ? .semibold : .regular))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: w)
                .foregroundStyle(hot ? Color(nsColor: p.brollInk) : p.fg.opacity(0.85))
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { _ = Self.add(kind, canAdd: canAdd, onAdd) }
        .onDrag { FilesBrollEffectsLibrary.dragProvider(kind) }
        .onHover { on in
            hover = on
            model.hover(kind, on)
        }
        .onAppear {
            model.visible(kind, true)
            if FilesBrollEffectsLibrary.previewHover == kind { model.hover(kind, true) }
        }
        .onDisappear { model.visible(kind, false) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(kind.title)
        .accessibilityAddTraits(.isButton)
    }

    private var addButton: some View {
        Button { _ = Self.add(kind, canAdd: canAdd, onAdd) } label: {
            Image(systemName: "plus")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(canAdd ? p.onAccent : Color.white.opacity(0.75))
                .frame(width: 20, height: 20)
                .background(Circle().fill(canAdd ? p.accent : Color.black.opacity(0.45)))
                .overlay(Circle().strokeBorder(Color.white.opacity(canAdd ? 0 : 0.35), lineWidth: 1))
                .opacity(canAdd ? 1 : 0.7)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(Self.addHelp(canAdd: canAdd, hint: addHint))
    }

    @ViewBuilder private var thumb: some View {
        if model.playing == kind, FilesBrollEffectsLibrary.frozenTick == nil {
            TimelineView(.periodic(from: .now, by: 1 / BrollEffectPreviewCache.fps)) { ctx in
                image(at: Int(ctx.date.timeIntervalSinceReferenceDate * BrollEffectPreviewCache.fps))
            }
        } else {
            image(at: FilesBrollEffectsLibrary.frozenTick ?? 0)
        }
    }

    @ViewBuilder private func image(at tick: Int) -> some View {
        if model.ready.contains(kind) || model.playing == kind, let frames = model.images(kind), !frames.isEmpty {
            Image(decorative: frames[((tick % frames.count) + frames.count) % frames.count], scale: 2)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            Image(systemName: kind.symbol)
                .font(.system(size: 16, weight: .light))
                .foregroundStyle(Color.white.opacity(0.35))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Çipleri satırlara dizer, sığmayanı alt satıra geçirir
struct BrollEffectChipFlow: Layout {
    var spacing: CGFloat = 5
    var lineSpacing: CGFloat = 5

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> [[(Int, CGSize)]] {
        var out: [[(Int, CGSize)]] = [[]]
        var x: CGFloat = 0
        for (i, s) in subviews.enumerated() {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0, x + sz.width > width { out.append([]); x = 0 }
            out[out.count - 1].append((i, sz))
            x += sz.width + spacing
        }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let r = rows(width, subviews)
        let h = r.reduce(CGFloat(0)) { $0 + ($1.map { $0.1.height }.max() ?? 0) } + CGFloat(max(0, r.count - 1)) * lineSpacing
        let w = r.map { row in row.reduce(CGFloat(0)) { $0 + $1.1.width } + CGFloat(max(0, row.count - 1)) * spacing }.max() ?? 0
        return CGSize(width: proposal.width ?? w, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(bounds.width, subviews) {
            var x = bounds.minX
            let h = row.map { $0.1.height }.max() ?? 0
            for (i, sz) in row {
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
                x += sz.width + spacing
            }
            y += h + lineSpacing
        }
    }
}
