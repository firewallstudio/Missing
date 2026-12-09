import Foundation
import AppKit
import CoreGraphics
import CoreText
import CoreImage
import ImageIO

// MARK: - B-roll başlık kiti: çizim motoru
//
// Kurulum (tasarım + tuval başına bir kez, önbellekte): ağaç ölçülür ve yerleştirilir (birim = kısa kenarın %1'i ×
// kullanıcının boyutu; güvenli alana sığmazsa orantılı küçültülüp yeniden ölçülür), sonra her hareket parçası (bütün
// düğüm, satır, kelime, harf, kademeli çocuk) kendi küçük bitmap'ine (sprite) CG ile çizilir. Durgun hâl için bütün
// tasarım ayrıca tek bitmap'e çizilir: giriş bitip çıkış başlamadıysa ve döngü yoksa kare bu tek bitmap'tir.
// Karede yalnız Core Image grafiği kurulur: her parçaya içten dışa, kendi ve üst düğümlerinin hareketi uygulanır.

/// Kit tasarımının çizimi (TitleDesign)
final class KitTitleDesign: TitleDesign {
    private(set) var bounds: CGRect = .null
    private let inS: Double, outS: Double
    private var pieces: [KitPiece] = []
    private var flat: CIImage = .empty()
    private var hasLoops = false
    private var hasThen = false
    private let exitAll: TKAnim?
    private var unit: CGFloat = 1
    /// Bitmap baytı (önbellek bütçesi)
    private(set) var cost = 0
    /// Ölçüm döngüsünden sonra hâlâ güvenli alanı aşan tasarımın son, tek biçimli küçültmesi (dayanak çevresinde)
    private var fitScale: CGFloat = 1
    /// Görsel henüz çözülmemişti: yer tutucuyla kuruldu (önbellek bunu ana iş parçacığı dışına hiç vermez)
    private(set) var placeholder = false

    init(_ d: BrollTitleDesign, _ e: TitleEnv) {
        inS = max(0.05, d.enter)
        outS = max(0.05, d.exit)
        exitAll = d.exitAll
        let b = KitBuilder(d, e)
        // Çizim kapanışları KitBuilder'ı tutar, KitBuilder da parçaları: kurulum bitince döngüyü kır
        defer { b.pieces.forEach { $0.draw = nil }; b.pieces = [] }
        let laid = b.layout()
        placeholder = b.placeholder
        guard let root = laid else { return }
        unit = b.unit
        // Dayanak: kök kutunun solu / ortası / sağı, dikeyde ortası (0, 0)'a
        let f = root.frame
        let ax: CGFloat = d.anchor == .leading ? f.minX : (d.anchor == .trailing ? f.maxX : f.midX)
        root.shift(-ax.rounded(), -f.midY.rounded())
        b.emit(root, ctxs: [])
        pieces = b.pieces
        hasLoops = b.hasLoops
        // Kayan yazının kutusu kırpma alanıdır (tekrarlanan satır değil)
        for p in pieces { bounds = bounds.union(p.marquee.map { CGRect(x: $0.clip.minX, y: p.rect.minY, width: $0.clip.width, height: p.rect.height) } ?? p.rect) }
        if bounds.isNull { return }
        // Güvence: ne olursa olsun güvenli alanın içinde biter
        let k = min(1, (d.fullWidth ? e.W : b.safeW) / max(1, bounds.width), b.safeH / max(1, bounds.height))
        if k < 0.999 { fitScale = k * 0.995 }
        // Durgun hâlin tek bitmap'i
        // `then` ile girişte kaybolan parçalar durgun hâlde yoktur
        let settled = pieces.filter { p in !p.ctxs.contains { $0.motion.then != nil } }
        hasThen = settled.count != pieces.count
        let all = settled.reduce(CGRect.null) { $0.union($1.spriteRect) }
        let draws = settled.compactMap(\.draw)
        flat = TitleDraw.sprite(all) { ctx in draws.forEach { $0(ctx) } }
        func px(_ r: CGRect) -> Int { r.isNull || r.isInfinite ? 0 : Int(r.width * r.height) * 4 }
        cost = pieces.reduce(px(all)) { $0 + px($1.spriteRect) }
        if fitScale < 1 { bounds = bounds.applying(CGAffineTransform(scaleX: fitScale, y: fitScale)) }
    }

    func timing(_ d: Double) -> (inT: Double, outT: Double) { (inS, outS) }

    func frame(_ c: TitleClock) -> CIImage {
        guard !bounds.isNull else { return .empty() }
        let fIn = c.t / max(0.001, c.inT)
        let fOut = (c.t - (c.d - c.outT)) / max(0.001, c.outT)
        var out: CIImage
        if !hasLoops && fIn >= 1 && fOut <= 0 {
            out = flat
        } else {
            out = .empty()
            let k = KitFrame(fIn: fIn, fOut: fOut, t: c.t, frame: c.frameIndex, unit: unit)
            for p in pieces {
                let img = k.render(p)
                if !img.extent.isEmpty { out = img.over(out) }
            }
        }
        if fitScale < 1 { out = out.transformed(by: CGAffineTransform(scaleX: fitScale, y: fitScale)) }
        if let a = exitAll, fOut > 0 {
            let k = KitFrame(fIn: fIn, fOut: fOut, t: c.t, frame: c.frameIndex, unit: unit)
            out = k.applyWhole(out, a, rect: bounds)
        }
        return out
    }
}

// MARK: - Parça

/// Bir hareket düzeyi: hangi hareket, bu düzeyde parçanın kutusu ve sırası
struct KitCtx {
    let motion: TKMotion
    let rect: CGRect
    let index: Int
    let count: Int
    /// `spread` için bir em'in pikseli (yazıda yazı boyutu, kapta birim)
    let em: CGFloat
    /// Düğümün bütün kutusu: `by: .whole` olan bir hareket (ör. kelime kelime giriş, bütün çıkış) parçalara
    /// bölünmüş düğümde de tek parça gibi bu kutuyla ve kademesiz çalışır
    let whole: CGRect

    init(motion: TKMotion, rect: CGRect, index: Int, count: Int, em: CGFloat, whole: CGRect? = nil) {
        self.motion = motion; self.rect = rect; self.index = index; self.count = count; self.em = em
        self.whole = whole ?? rect
    }

    /// Bu hareket için kullanılacak bağlam
    func forAnim(_ a: TKAnim) -> KitCtx {
        guard a.by == .whole, count > 1 || whole != rect else { return self }
        return KitCtx(motion: motion, rect: whole, index: 0, count: 1, em: em, whole: whole)
    }
}

final class KitPiece {
    var sprite: CIImage
    /// İçerik kutusu (gölgesiz)
    let rect: CGRect
    let spriteRect: CGRect
    /// İçten dışa
    let ctxs: [KitCtx]
    /// Yalnız kurulumda (sprite ve durgun bitmap); sonra bırakılır: kapanış kurucuyu tutar
    var draw: ((CGContext) -> Void)?
    /// Kayan yazı: hız (px/sn), tekrar aralığı (px), görünen kutu
    var marquee: (speed: CGFloat, period: CGFloat, clip: CGRect)?
    /// Parıltılı ve tek eksende ölçeklenen şekil: ölçek sürerken gövde ve (ölçekle saydamlaşan) parıltı ayrı çizilir
    var alt: (body: CIImage, glow: CIImage)?

    init(rect: CGRect, pad: CGFloat, ctxs: [KitCtx], draw: @escaping (CGContext) -> Void) {
        self.rect = rect
        spriteRect = rect.insetBy(dx: -pad, dy: -pad)
        self.ctxs = ctxs
        self.draw = draw
        sprite = TitleDraw.sprite(spriteRect, draw)
    }
}

// MARK: - Ölçüm ve yerleşim

final class KitNode {
    enum Kind {
        case text(KitText), shape(TKShape), image(KitImage), stack(TKStack), layer(TKLayer), gap(CGFloat), offset(CGFloat, CGFloat)
    }
    let kind: Kind
    let motion: TKMotion
    var size: CGSize = .zero
    var fillW = false, fillH = false
    var children: [KitNode] = []
    /// Mutlak (tasarım koordinatı, y yukarı)
    var frame: CGRect = .zero
    var empty = false

    init(_ kind: Kind, _ motion: TKMotion) { self.kind = kind; self.motion = motion }

    func shift(_ dx: CGFloat, _ dy: CGFloat) {
        frame = frame.offsetBy(dx: dx, dy: dy)
        children.forEach { $0.shift(dx, dy) }
    }
}

struct KitText {
    let style: TKStyle
    let lines: [TitleLine]
    let size: CGFloat
    let cap: CGFloat
    let pitch: CGFloat
    let padX: CGFloat, padY: CGFloat
    /// Satırın kutu içindeki sol taban noktası
    var origins: [CGPoint]
    /// Satırın ilk kelimesinin genel sırası
    let wordBase: [Int]
    let marquee: CGFloat?
}

struct KitImage {
    let spec: TKImage
    let image: CGImage?
    /// Saydamlığı yok (fotoğraf): tek renge boyanmaz, düz bir kareye dönerdi
    var opaque = false
}

final class KitBuilder {
    let d: BrollTitleDesign
    let e: TitleEnv
    /// 1 birimin pikseli
    var unit: CGFloat
    let safeW: CGFloat, safeH: CGFloat
    var pieces: [KitPiece] = []
    var hasLoops = false
    /// Başlığın görseli vardı ama hazır değildi: yer tutucuyla (ya da yuvasız) kuruldu
    var placeholder = false

    init(_ d: BrollTitleDesign, _ e: TitleEnv) {
        self.d = d
        self.e = e
        unit = e.u / 100 * e.s
        let m = e.u * 0.03
        safeW = e.W - 2 * m
        safeH = e.H - 2 * m
    }

    /// Ölç, sığmazsa küçült, yerleştir
    func layout() -> KitNode? {
        let limitW = d.fullWidth ? e.W : safeW
        var root = measure(d.root, maxW: limitW, axis: nil)
        for _ in 0..<4 {
            if root.fillW { root.size.width = limitW }
            let k = min(1, limitW / max(1, root.size.width), safeH / max(1, root.size.height))
            if k >= 0.995 { break }
            unit *= k * 0.985
            root = measure(d.root, maxW: limitW, axis: nil)
        }
        if root.fillW { root.size.width = limitW }
        // Tam genişlik: kökteki katmanın `.fill` genişlikli çocukları (şerit) tuval boyunca
        if d.fullWidth, case .layer = root.kind, root.children.contains(where: { $0.fillW }) {
            root.size.width = max(root.size.width, limitW)
        }
        if root.fillH { root.size.height = min(safeH, 10 * unit) }
        guard !root.empty, root.size.width > 0, root.size.height > 0 else { return nil }
        place(root, CGRect(origin: .zero, size: root.size))
        return root
    }

    // Metin

    private func string(_ src: TKText.Source, _ casing: TKCase) -> String {
        let raw: String
        switch src {
        case .field(let i): raw = TitleText.clean(e.raw(i))
        case .fixed(let w): raw = TitleText.clean(w.current)
        }
        switch casing {
        case .user: return e.title.uppercase ? TitleText.upper(raw) : raw
        case .upper: return TitleText.upper(raw)
        case .lower: return raw.lowercased(with: Locale(identifier: TitleText.isTurkish(raw) ? "tr_TR" : "en_US"))
        case .asTyped: return raw
        }
    }

    func fontSpec(_ f: TKFont) -> TitleFontSpec {
        TitleFontSpec(family: f.family, weight: f.weight.rawValue, italic: f.italic, condensed: f.condensed)
    }

    func ctFont(_ f: TKFont, _ size: CGFloat) -> CTFont {
        TitleFonts.font(fontSpec(f), family: f.locked ? "" : e.title.font, size: size)
    }

    private func measureText(_ t: TKText, maxW: CGFloat) -> KitNode {
        let st = t.style
        let n = KitNode(.gap(0), t.motion)
        let s = string(t.source, st.casing)
        guard !s.isEmpty else { n.empty = true; return n }
        let size = st.size * unit
        let em = e.tracking(st.tracking)
        let marquee: CGFloat? = t.motion.loop.lazy.compactMap { if case .marquee(let v) = $0 { return v } else { return nil } }.first
        let boxPadX = (st.lineBox?.padX ?? 0), boxPadY = (st.lineBox?.padY ?? 0)
        var lines: [TitleLine]
        if marquee != nil {
            let f = ctFont(st.font, size)
            lines = [TitleLine(s.replacingOccurrences(of: "\n", with: " "), font: f, tracking: em * size)]
        } else {
            let mw = max(1, min(maxW, st.width * (d.fullWidth ? e.W : safeW)) - 2 * boxPadX * size)
            let mk: (CGFloat) -> CTFont = { [self] in ctFont(st.font, $0) }
            lines = TitleText.fit(s, size: size, tracking: em, maxWidth: mw, maxLines: st.lines, balance: true, font: mk)
            if st.floor, let first = lines.first {
                // Küçük etiket tabanı (TitleEnv.label ile aynı kural)
                let floorCap = 0.016 * e.u
                let capRatio = max(0.3, CTFontGetCapHeight(mk(100)) / 100)
                let sz = max(size, floorCap / capRatio)
                if sz > size || first.cap < floorCap - 0.5 {
                    let a = TitleText.fit(s, size: sz, tracking: em, maxWidth: mw, maxLines: st.lines, balance: true, font: mk)
                    let b = (a.first?.cap ?? 0) < floorCap - 0.5
                        ? TitleText.fit(s, size: sz, tracking: em, maxWidth: mw, maxLines: st.lines + 1, balance: true, font: mk) : a
                    lines = (b.first?.cap ?? 0) > (a.first?.cap ?? 0) ? b : a
                }
            }
        }
        guard let f = lines.first else { n.empty = true; return n }
        let sz = f.size, cap = f.cap
        let padX = boxPadX * sz, padY = boxPadY * sz
        // Kutusuz yazıda üstte ve altta pay: Türkçe noktalar / şapkalar ve inen harfler (ş, ç, g, y) kutunun içinde kalsın
        let air = st.lineBox == nil ? 0.17 * sz : 0
        var pitch = st.leading * sz
        if st.lineBox != nil { pitch = max(pitch, cap + 2 * padY + 0.1 * sz) }
        let widest = lines.map(\.width).max() ?? 0
        var bw = widest + 2 * padX
        if let m = marquee { _ = m; bw = min(maxW, st.width * (d.fullWidth ? e.W : safeW)) }
        let bh = cap + CGFloat(lines.count - 1) * pitch + 2 * padY + 2 * air
        var origins: [CGPoint] = []
        var wordBase: [Int] = []
        var words = 0
        for (i, l) in lines.enumerated() {
            let y = padY + air + CGFloat(lines.count - 1 - i) * pitch
            let x: CGFloat
            switch st.align {
            case .leading: x = padX
            case .center: x = (bw - l.width) / 2
            case .trailing: x = bw - padX - l.width
            }
            origins.append(CGPoint(x: marquee != nil ? 0 : x, y: y))
            wordBase.append(words)
            words += l.wordCount
        }
        let kt = KitText(style: st, lines: lines, size: sz, cap: cap, pitch: pitch, padX: padX, padY: padY,
                         origins: origins, wordBase: wordBase, marquee: marquee.map { $0 * unit })
        let node = KitNode(.text(kt), t.motion)
        node.size = CGSize(width: bw, height: bh)
        return node
    }

    // Ağaç

    func measure(_ t: TKNode, maxW: CGFloat, axis: TKAxis?) -> KitNode {
        switch t {
        case .text(let x):
            return measureText(x, maxW: maxW)
        case .shape(let s):
            let n = KitNode(.shape(s), s.motion)
            if case .u(let v) = s.w { n.size.width = v * unit } else { n.fillW = true }
            if case .u(let v) = s.h { n.size.height = v * unit } else { n.fillH = true }
            return n
        case .image(let im):
            let n = KitNode(.gap(0), im.motion)
            let hPx = im.height * unit
            // Görsel dosya başına bir kez, ana iş parçacığı dışında çözülür; hazır değilse yer tutucu (ya da isteğe bağlı yuva yok)
            let entry = e.title.logo.flatMap { KitImages.entry($0, wait: !Thread.isMainThread) }
            let img = entry?.image
            if e.title.logo != nil && img == nil { placeholder = true }
            if img == nil && im.optional { n.empty = true; return n }
            var h = hPx, w = hPx
            if let g = img, !im.circle {
                let a = CGFloat(g.width) / CGFloat(max(1, g.height))
                w = h * a
                let mw = min(maxW, im.maxWidth * unit)
                if w > mw { w = mw; h = w / a }
            }
            let node = KitNode(.image(KitImage(spec: im, image: img, opaque: entry?.opaque ?? false)), im.motion)
            node.size = CGSize(width: w, height: h)
            return node
        case .gap(let v):
            let n = KitNode(.gap(v * unit), .none)
            if axis == .horizontal { n.size.width = v * unit } else { n.size.height = v * unit }
            return n
        case .offset(let c, let x, let y):
            let inner = measure(c, maxW: maxW, axis: axis)
            let n = KitNode(.offset(x * unit, y * unit), .none)
            n.children = [inner]
            n.size = inner.size; n.fillW = inner.fillW; n.fillH = inner.fillH; n.empty = inner.empty
            return n
        case .stack(let s):
            let n = KitNode(.stack(s), s.motion)
            let sp = s.spacing * unit
            var kids: [KitNode] = []
            if s.axis == .vertical {
                for c in s.children {
                    let k = measure(c, maxW: maxW, axis: .vertical)
                    if !k.empty { kids.append(k) }
                }
            } else {
                var used: CGFloat = 0
                for c in s.children {
                    let k = measure(c, maxW: max(1, maxW - used), axis: .horizontal)
                    if !k.empty { kids.append(k); used += k.size.width + sp }
                }
            }
            // Baştaki / sondaki boşluklar ve yalnız boşluk kalan yığın
            while let f = kids.first, case .gap = f.kind { kids.removeFirst() }
            while let l = kids.last, case .gap = l.kind { kids.removeLast() }
            let real = kids.filter { if case .gap = $0.kind { return false } else { return true } }
            guard real.contains(where: { !$0.fillW || !$0.fillH }) else { n.empty = true; return n }
            n.children = kids
            let spacings = CGFloat(max(0, kids.count - 1)) * sp
            if s.axis == .vertical {
                n.size.width = kids.filter { !$0.fillW }.map(\.size.width).max() ?? 0
                n.size.height = kids.map(\.size.height).reduce(0, +) + spacings
                for k in kids where k.fillW { k.size.width = n.size.width }
                n.fillW = kids.allSatisfy { $0.fillW }
            } else {
                n.size.height = kids.filter { !$0.fillH }.map(\.size.height).max() ?? 0
                n.size.width = kids.map(\.size.width).reduce(0, +) + spacings
                for k in kids where k.fillH { k.size.height = n.size.height }
                n.fillH = kids.allSatisfy { $0.fillH }
            }
            return n
        case .layer(let l):
            let n = KitNode(.layer(l), l.motion)
            let px = l.padX * unit, py = l.padY * unit
            let kids = l.children.map { measure($0, maxW: max(1, maxW - 2 * px), axis: nil) }.filter { !$0.empty }
            let content = kids.filter { !($0.fillW && $0.fillH) }
            guard !content.isEmpty else { n.empty = true; return n }
            let iw = content.filter { !$0.fillW }.map(\.size.width).max() ?? 0
            let ih = content.filter { !$0.fillH }.map(\.size.height).max() ?? 0
            n.size = CGSize(width: iw + 2 * px, height: ih + 2 * py)
            // Bütün çocuklar bir eksende `.fill`: katman da o eksende üstünün boyunu alır
            if content.allSatisfy({ $0.fillW }) { n.fillW = true }
            if content.allSatisfy({ $0.fillH }) { n.fillH = true }
            for k in kids {
                if k.fillW { k.size.width = n.size.width }
                if k.fillH { k.size.height = n.size.height }
            }
            n.children = kids
            return n
        }
    }

    /// Mutlak kutular (yukarıdan aşağı)
    func place(_ n: KitNode, _ r: CGRect) {
        n.frame = r
        switch n.kind {
        case .stack(let s):
            let sp = s.spacing * unit
            if s.axis == .vertical {
                var top = r.maxY
                for k in n.children {
                    if k.fillW { k.size.width = r.width }
                    let x: CGFloat
                    switch s.align {
                    case .leading: x = r.minX
                    case .center: x = r.midX - k.size.width / 2
                    case .trailing: x = r.maxX - k.size.width
                    }
                    place(k, CGRect(x: x, y: top - k.size.height, width: k.size.width, height: k.size.height))
                    top -= k.size.height + sp
                }
            } else {
                var x = r.minX
                for k in n.children {
                    if k.fillH { k.size.height = r.height }
                    let y: CGFloat
                    switch s.align {
                    case .leading: y = r.maxY - k.size.height
                    case .center: y = r.midY - k.size.height / 2
                    case .trailing: y = r.minY
                    }
                    place(k, CGRect(x: x, y: y, width: k.size.width, height: k.size.height))
                    x += k.size.width + sp
                }
            }
        case .layer(let l):
            let px = l.padX * unit
            for k in n.children {
                if k.fillW { k.size.width = r.width }
                if k.fillH { k.size.height = r.height }
                if k.fillW && k.fillH { place(k, r); continue }
                let x: CGFloat
                if k.fillW { x = r.minX } else {
                    switch l.align {
                    case .leading: x = r.minX + px
                    case .center: x = r.midX - k.size.width / 2
                    case .trailing: x = r.maxX - px - k.size.width
                    }
                }
                let y = k.fillH ? r.minY : r.midY - k.size.height / 2
                place(k, CGRect(x: x, y: y, width: k.size.width, height: k.size.height))
            }
        case .offset(let dx, let dy):
            if let c = n.children.first { place(c, r.offsetBy(dx: dx, dy: dy)) }
        default:
            break
        }
    }

    // MARK: Parçalara ayır

    private func split(_ m: TKMotion) -> TKUnit {
        let u = m.enter?.by ?? m.exit?.by ?? .whole
        return u
    }

    func emit(_ n: KitNode, ctxs: [KitCtx]) {
        if n.motion.loop.contains(where: { if case .marquee = $0 { return false } else { return true } }) { hasLoops = true }
        switch n.kind {
        case .stack, .layer:
            let kids = n.children.filter { if case .gap = $0.kind { return false } else { return true } }
            if n.motion.isNone {
                kids.forEach { emit($0, ctxs: ctxs) }
            } else if split(n.motion) == .whole {
                let c = KitCtx(motion: n.motion, rect: n.frame, index: 0, count: 1, em: unit)
                kids.forEach { emit($0, ctxs: [c] + ctxs) }
            } else {
                for (i, k) in kids.enumerated() {
                    let c = KitCtx(motion: n.motion, rect: k.frame, index: i, count: kids.count, em: unit, whole: n.frame)
                    emit(k, ctxs: [c] + ctxs)
                }
            }
        case .offset:
            n.children.forEach { emit($0, ctxs: ctxs) }
        case .gap:
            break
        case .shape(let s):
            // Tek eksende ölçeklenen şeklin parıltısı ayrı parça: bitmap'le birlikte sıkışıp düz renge dönmesin,
            // ölçekle birlikte belirsin
            // (Durgun hâl değişmez: yalnız ölçek sürerken gövde ve parıltı ayrı bitmap'lerden çizilir)
            emitDrawable(n, ctxs: ctxs) { [self] ctx, r in drawShape(ctx, s, r) }
            if s.glow != nil, Self.scalesOneAxis(n.motion) || ctxs.contains(where: { Self.scalesOneAxis($0.motion) }), let p = pieces.last {
                var glowOnly = s; glowOnly.fill = nil; glowOnly.stroke = nil; glowOnly.shadow = nil
                var body = s; body.glow = nil
                let r = n.frame
                p.alt = (TitleDraw.sprite(p.spriteRect) { [self] ctx in drawShape(ctx, body, r) },
                         TitleDraw.sprite(p.spriteRect) { [self] ctx in drawShape(ctx, glowOnly, r) })
            }
        case .image(let im):
            emitDrawable(n, ctxs: ctxs) { [self] ctx, r in drawImage(ctx, im, r) }
        case .text(let t):
            emitText(n, t, ctxs: ctxs)
        }
    }

    private func own(_ n: KitNode, _ rect: CGRect, _ i: Int = 0, _ count: Int = 1, em: CGFloat? = nil, whole: CGRect? = nil) -> [KitCtx] {
        n.motion.isNone ? [] : [KitCtx(motion: n.motion, rect: rect, index: i, count: count, em: em ?? unit, whole: whole)]
    }

    private func emitDrawable(_ n: KitNode, ctxs: [KitCtx], _ draw: @escaping (CGContext, CGRect) -> Void) {
        let r = n.frame
        guard r.width > 0.5, r.height > 0.5 else { return }
        let pad = padFor(shadow: shadowOf(n), glow: glowOf(n)) + 2 + strokeOf(n)
        let p = KitPiece(rect: r, pad: pad, ctxs: own(n, r) + ctxs) { ctx in draw(ctx, r) }
        pieces.append(p)
    }

    static func scalesOneAxis(_ m: TKMotion) -> Bool {
        [m.enter, m.then, m.exit].contains { a in
            a?.fx.contains { if case .scaleX = $0 { return true }; if case .scaleY = $0 { return true }; return false } ?? false
        }
    }

    private func shadowOf(_ n: KitNode) -> TKShadow? {
        switch n.kind {
        case .shape(let s): return s.shadow
        case .image(let i): return i.spec.shadow
        case .text(let t): return t.style.shadow
        default: return nil
        }
    }
    private func glowOf(_ n: KitNode) -> TKGlow? {
        switch n.kind {
        case .shape(let s): return s.glow
        case .text(let t): return t.style.glow
        default: return nil
        }
    }
    private func strokeOf(_ n: KitNode) -> CGFloat {
        switch n.kind {
        case .shape(let s): return (s.stroke?.width ?? 0) * unit
        case .image(let i): return (i.spec.stroke?.width ?? 0) * unit
        case .text(let t): return (t.style.stroke?.width ?? 0) * t.size
        default: return 0
        }
    }

    func padFor(shadow: TKShadow?, glow: TKGlow?) -> CGFloat {
        var p: CGFloat = 0
        if let s = shadow { p = max(p, s.blur * unit * 2.2 + abs(s.y * unit)) }
        if let g = glow { p = max(p, g.blur * unit * 2.4) }
        return p
    }

    // Yazı parçaları

    private func emitText(_ n: KitNode, _ t: KitText, ctxs: [KitCtx]) {
        let st = t.style
        let base = n.frame.origin
        // Kelimelerin boyası
        func accent(_ word: Int) -> Bool {
            guard let w = st.accentWords else { return false }
            let total = t.lines.last.map { t.wordBase[t.lines.count - 1] + $0.wordCount } ?? 0
            switch w {
            case .first: return word == 0
            case .last: return word == total - 1
            case .index(let i): return word == i
            case .from(let i): return word >= i
            case .odd: return word % 2 == 1
            case .even: return word % 2 == 0
            }
        }
        struct G { let path: CGPath; let accent: Bool; let line: Int; let word: Int }
        var glyphs: [G] = []
        for (li, l) in t.lines.enumerated() {
            let o = t.origins[li]
            var tr = CGAffineTransform(translationX: base.x + o.x, y: base.y + o.y)
            for g in l.glyphs {
                guard let p = g.path.copy(using: &tr) else { continue }
                let w = t.wordBase[li] + g.word
                glyphs.append(G(path: p, accent: accent(w), line: li, word: w))
            }
        }
        guard !glyphs.isEmpty else { return }
        let fillRect = n.frame
        let pad = padFor(shadow: st.shadow, glow: st.glow) + (st.stroke?.width ?? 0) * t.size + 2
        // Satır kutuları
        var boxes: [(CGRect, Int)] = []
        if let b = st.lineBox {
            for (li, l) in t.lines.enumerated() {
                let o = t.origins[li]
                let r = CGRect(x: base.x + o.x - t.padX, y: base.y + o.y - t.padY, width: l.width + 2 * t.padX, height: t.cap + 2 * t.padY)
                boxes.append((r, li))
                _ = b
            }
        }
        let unitKind = split(n.motion)
        func drawBoxes(_ ctx: CGContext, _ which: [(CGRect, Int)]) {
            guard let b = st.lineBox else { return }
            for (r, _) in which {
                drawPath(ctx, roundedPath(r, corner: b.corner * t.size, skew: b.skew), fill: b.fill, stroke: nil, shadow: b.shadow,
                         glow: nil, paintRect: fillRect)
            }
        }
        func drawGlyphs(_ ctx: CGContext, _ gs: [G]) {
            let normal = CGMutablePath(), acc = CGMutablePath()
            for g in gs { (g.accent ? acc : normal).addPath(g.path) }
            let sw = (st.stroke?.width ?? 0) * t.size
            let stroke = st.stroke.map { TKStroke(sw, $0.ink) }
            if !normal.isEmpty { drawPath(ctx, normal, fill: st.fill, stroke: stroke, shadow: st.shadow, glow: st.glow, paintRect: fillRect, textStroke: true) }
            if !acc.isEmpty { drawPath(ctx, acc, fill: st.accentFill, stroke: stroke, shadow: st.shadow, glow: st.glow, paintRect: fillRect, textStroke: true) }
        }
        func bbox(_ gs: [G]) -> CGRect { gs.reduce(CGRect.null) { $0.union($1.path.boundingBoxOfPath) } }

        if let speed = t.marquee {
            // Kayan yazı: satır, düğümün genişliğini iki kez aşacak kadar tekrarlanır
            let line = t.lines[0]
            let gap = max(t.size * 1.2, 4 * unit)
            let period = line.width + gap
            let copies = Int(ceil((n.frame.width + period) / max(1, period))) + 1
            let path = CGMutablePath()
            for k in 0..<copies {
                var tr = CGAffineTransform(translationX: base.x + CGFloat(k) * period, y: base.y + t.origins[0].y)
                if let p = line.path.copy(using: &tr) { path.addPath(p) }
            }
            let r = path.boundingBoxOfPath
            let p = KitPiece(rect: r, pad: pad, ctxs: own(n, n.frame) + ctxs) { [self] ctx in
                drawPath(ctx, path, fill: st.fill, stroke: st.stroke.map { TKStroke($0.width * t.size, $0.ink) },
                         shadow: st.shadow, glow: st.glow, paintRect: r, textStroke: true)
            }
            p.marquee = (speed, period, n.frame.insetBy(dx: 0, dy: -pad))
            hasLoops = true
            pieces.append(p)
            return
        }

        let wholeRect = bbox(glyphs).union(boxes.reduce(CGRect.null) { $0.union($1.0) })
        switch unitKind {
        case .whole:
            let r = wholeRect
            pieces.append(KitPiece(rect: r, pad: pad, ctxs: own(n, r) + ctxs) { ctx in
                drawBoxes(ctx, boxes); drawGlyphs(ctx, glyphs)
            })
        case .line:
            for li in t.lines.indices {
                let gs = glyphs.filter { $0.line == li }
                let bx = boxes.filter { $0.1 == li }
                let r = bbox(gs).union(bx.reduce(CGRect.null) { $0.union($1.0) })
                guard !r.isNull else { continue }
                pieces.append(KitPiece(rect: r, pad: pad, ctxs: own(n, r, li, t.lines.count, em: t.size, whole: wholeRect) + ctxs) { ctx in
                    drawBoxes(ctx, bx); drawGlyphs(ctx, gs)
                })
            }
        case .word, .char:
            if !boxes.isEmpty {
                // Kutular satır satır, parçaların hareketinin pencere başıyla birlikte (kademesiz)
                for (r, li) in boxes {
                    let c = n.motion.isNone ? [] : [KitCtx(motion: n.motion, rect: r, index: li, count: boxes.count, em: t.size, whole: wholeRect)]
                    pieces.append(KitPiece(rect: r, pad: pad, ctxs: c + ctxs) { ctx in drawBoxes(ctx, [(r, li)]) })
                }
            }
            if unitKind == .word {
                let ws = Array(Set(glyphs.map(\.word))).sorted()
                for (i, w) in ws.enumerated() {
                    let gs = glyphs.filter { $0.word == w }
                    let r = bbox(gs)
                    pieces.append(KitPiece(rect: r, pad: pad, ctxs: own(n, r, i, ws.count, em: t.size, whole: wholeRect) + ctxs) { ctx in drawGlyphs(ctx, gs) })
                }
            } else {
                for (i, g) in glyphs.enumerated() {
                    let r = g.path.boundingBoxOfPath
                    pieces.append(KitPiece(rect: r, pad: pad, ctxs: own(n, r, i, glyphs.count, em: t.size, whole: wholeRect) + ctxs) { ctx in drawGlyphs(ctx, [g]) })
                }
            }
        }
    }

    // MARK: Çizim

    func color(_ i: TKInk) -> CGColor {
        let c = rgba(i)
        return CGColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: c.a)
    }

    func rgba(_ i: TKInk) -> BrollRGBA {
        switch i {
        case .text: return e.title.color
        case .accent: return e.title.accent
        case .tone: return e.title.tone
        case .white: return .white
        case .black: return .black
        case .rgb(let r, let g, let b): return BrollRGBA(r: r, g: g, b: b)
        case .alpha(let x, let a): var c = rgba(x); c.a *= a; return c
        case .mix(let x, let y, let k):
            let a = rgba(x), b = rgba(y)
            return BrollRGBA(r: a.r + (b.r - a.r) * k, g: a.g + (b.g - a.g) * k, b: a.b + (b.b - a.b) * k, a: a.a + (b.a - a.a) * k)
        case .gradient(let x, _, _): return rgba(x)
        }
    }

    /// Yol: dolgu (düz ya da degrade), kontur, gölge, parıltı
    func drawPath(_ ctx: CGContext, _ path: CGPath, fill: TKInk?, stroke: TKStroke?, shadow: TKShadow?, glow: TKGlow?,
                  paintRect: CGRect, textStroke: Bool = false) {
        guard !path.isEmpty else { return }
        let sw = stroke.map { textStroke ? $0.width : $0.width * unit } ?? 0
        // Gölge ve parıltı: şekil uzağa çizilir, yalnız gölgesi yerine düşer
        func castShadow(blur: CGFloat, dy: CGFloat, col: CGColor) {
            let far: CGFloat = 40000
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: -far, height: dy), blur: blur, color: col)
            ctx.translateBy(x: far, y: 0)
            ctx.addPath(path)
            ctx.setFillColor(gray: 0, alpha: 1)
            if fill == nil && sw > 0 {
                ctx.setLineWidth(sw); ctx.setLineJoin(.round); ctx.setStrokeColor(gray: 0, alpha: 1); ctx.strokePath()
            } else {
                ctx.fillPath()
                if sw > 0 { ctx.addPath(path); ctx.setLineWidth(sw); ctx.setLineJoin(.round); ctx.setStrokeColor(gray: 0, alpha: 1); ctx.strokePath() }
            }
            ctx.restoreGState()
        }
        if let g = glow {
            let c = rgba(g.ink)
            let col = CGColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: c.a * Double(g.opacity))
            castShadow(blur: g.blur * unit * 2, dy: 0, col: col)
            castShadow(blur: g.blur * unit * 0.8, dy: 0, col: col)
        }
        if let s = shadow {
            let c = rgba(s.ink)
            castShadow(blur: s.blur * unit * 2, dy: -s.y * unit, col: CGColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: c.a * Double(s.opacity)))
        }
        if let st = stroke, sw > 0 {
            ctx.saveGState()
            ctx.addPath(path)
            ctx.setLineWidth(fill == nil ? sw : sw * 2)
            ctx.setLineJoin(.round)
            ctx.setLineCap(.round)
            if case .gradient = st.ink {
                ctx.replacePathWithStrokedPath()
                ctx.clip()
                paint(ctx, st.ink, paintRect)
            } else {
                ctx.setStrokeColor(color(st.ink))
                ctx.strokePath()
            }
            ctx.restoreGState()
        }
        if let f = fill {
            ctx.saveGState()
            ctx.addPath(path)
            if case .gradient = f {
                ctx.clip()
                paint(ctx, f, paintRect)
            } else {
                ctx.setFillColor(color(f))
                ctx.fillPath()
            }
            ctx.restoreGState()
        }
    }

    /// Kırpılmış alanı boya (degrade düğümün kutusu boyunca)
    func paint(_ ctx: CGContext, _ ink: TKInk, _ r: CGRect) {
        guard case .gradient(let a, let b, let deg) = ink else {
            ctx.setFillColor(color(ink)); ctx.fill(r.insetBy(dx: -4000, dy: -4000)); return
        }
        let rad = deg * .pi / 180
        let dx = CGFloat(cos(rad)), dy = CGFloat(sin(rad))
        let half = (abs(dx) * r.width + abs(dy) * r.height) / 2
        let c = CGPoint(x: r.midX, y: r.midY)
        let p0 = CGPoint(x: c.x - dx * half, y: c.y - dy * half), p1 = CGPoint(x: c.x + dx * half, y: c.y + dy * half)
        guard let g = CGGradient(colorsSpace: TitleDraw.space, colors: [color(a), color(b)] as CFArray, locations: [0, 1]) else { return }
        ctx.drawLinearGradient(g, start: p0, end: p1, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    func roundedPath(_ r: CGRect, corner: CGFloat, skew: CGFloat) -> CGPath {
        let c = min(corner, min(r.width, r.height) / 2)
        let p = c > 0.2 ? CGPath(roundedRect: r, cornerWidth: c, cornerHeight: c, transform: nil) : CGPath(rect: r, transform: nil)
        guard abs(skew) > 0.01 else { return p }
        var t = CGAffineTransform(translationX: -r.midX, y: -r.midY)
            .concatenating(CGAffineTransform(a: 1, b: 0, c: tan(skew * .pi / 180), d: 1, tx: 0, ty: 0))
            .concatenating(CGAffineTransform(translationX: r.midX, y: r.midY))
        return p.copy(using: &t) ?? p
    }

    func drawShape(_ ctx: CGContext, _ s: TKShape, _ r: CGRect) {
        let path: CGPath
        switch s.kind {
        case .rect: path = roundedPath(r, corner: s.corner * unit, skew: s.skew)
        case .pill: path = roundedPath(r, corner: min(r.width, r.height) / 2, skew: s.skew)
        case .ellipse: path = CGPath(ellipseIn: r, transform: nil)
        case .brackets(let arm, let weight):
            let a = min(arm * unit, min(r.width, r.height) / 2), w = max(1, weight * unit)
            let m = CGMutablePath()
            for (cx, cy, sx, sy) in [(r.minX, r.minY, 1.0, 1.0), (r.maxX, r.minY, -1.0, 1.0), (r.minX, r.maxY, 1.0, -1.0), (r.maxX, r.maxY, -1.0, -1.0)] {
                let x0 = sx > 0 ? cx : cx - a, y0 = sy > 0 ? cy : cy - w
                m.addRect(CGRect(x: x0, y: y0, width: a, height: w))
                let x1 = sx > 0 ? cx : cx - w, y1 = sy > 0 ? cy : cy - a
                m.addRect(CGRect(x: x1, y: y1, width: w, height: a))
            }
            path = m
        case .triangle(let edge):
            let m = CGMutablePath()
            switch edge {
            case .trailing: m.addLines(between: [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.midY), CGPoint(x: r.minX, y: r.maxY)])
            case .leading: m.addLines(between: [CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.minX, y: r.midY), CGPoint(x: r.maxX, y: r.maxY)])
            case .top: m.addLines(between: [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.midX, y: r.maxY), CGPoint(x: r.maxX, y: r.minY)])
            case .bottom: m.addLines(between: [CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY)])
            }
            m.closeSubpath()
            path = m
        case .cross(let weight):
            let w = max(1, weight * unit)
            let m = CGMutablePath()
            m.addRect(CGRect(x: r.minX, y: r.midY - w / 2, width: r.width, height: w))
            m.addRect(CGRect(x: r.midX - w / 2, y: r.minY, width: w, height: r.height))
            path = m
        }
        drawPath(ctx, path, fill: s.fill, stroke: s.stroke, shadow: s.shadow, glow: s.glow, paintRect: r)
    }

    func drawImage(_ ctx: CGContext, _ im: KitImage, _ r: CGRect) {
        let s = im.spec
        let clip = s.circle ? CGPath(ellipseIn: r, transform: nil) : roundedPath(r, corner: s.corner * unit, skew: 0)
        guard let img = im.image else {
            // Yer tutucu: yuvarlak köşeli çerçeve, içinde daire ve eşkenar dörtgen (yazı rengiyle)
            let ink: TKInk = s.tint ?? .text
            drawPath(ctx, clip, fill: ink.opacity(0.14), stroke: TKStroke(max(0.25, r.height / unit * 0.035), ink.opacity(0.85)),
                     shadow: s.shadow, glow: nil, paintRect: r)
            let c = CGPoint(x: r.midX, y: r.midY), q = min(r.width, r.height) * 0.22
            let m = CGMutablePath()
            m.addEllipse(in: CGRect(x: c.x - q * 1.25, y: c.y - q * 0.5, width: q, height: q))
            m.addLines(between: [CGPoint(x: c.x + q * 0.25, y: c.y), CGPoint(x: c.x + q * 0.75, y: c.y + q * 0.5),
                                 CGPoint(x: c.x + q * 1.25, y: c.y), CGPoint(x: c.x + q * 0.75, y: c.y - q * 0.5)])
            m.closeSubpath()
            drawPath(ctx, m, fill: ink.opacity(0.9), stroke: nil, shadow: nil, glow: nil, paintRect: r)
            return
        }
        // Görsel: gölge (şeklin), kırpma, isteğe bağlı tek renk, kontur
        if let sh = s.shadow {
            let c = rgba(sh.ink)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -sh.y * unit), blur: sh.blur * unit * 2,
                          color: CGColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: c.a * Double(sh.opacity)))
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            drawImageBody(ctx, img, r, clip, s, opaque: im.opaque)
            ctx.endTransparencyLayer()
            ctx.restoreGState()
        } else {
            drawImageBody(ctx, img, r, clip, s, opaque: im.opaque)
        }
        if let st = s.stroke {
            ctx.saveGState()
            ctx.addPath(clip)
            ctx.setLineWidth(st.width * unit)
            ctx.setStrokeColor(color(st.ink))
            ctx.strokePath()
            ctx.restoreGState()
        }
    }

    private func drawImageBody(_ ctx: CGContext, _ img: CGImage, _ r: CGRect, _ clip: CGPath, _ s: TKImage, opaque: Bool) {
        ctx.saveGState()
        ctx.addPath(clip)
        ctx.clip()
        // Daire: kısa kenara göre ortadan kırp
        var dr = r
        if s.circle {
            let a = CGFloat(img.width) / CGFloat(max(1, img.height))
            dr = a > 1 ? CGRect(x: r.midX - r.height * a / 2, y: r.minY, width: r.height * a, height: r.height)
                       : CGRect(x: r.minX, y: r.midY - r.width / a / 2, width: r.width, height: r.width / a)
        }
        ctx.interpolationQuality = .high
        if let t = s.tint, !opaque {
            ctx.clip(to: dr, mask: img)
            ctx.setFillColor(color(t))
            ctx.fill(dr)
        } else {
            ctx.draw(img, in: dr)
        }
        ctx.restoreGState()
    }
}

// MARK: - Kare

struct KitFrame {
    let fIn: Double, fOut: Double, t: CGFloat, frame: Int, unit: CGFloat

    static func ease(_ e: TKEase, _ x: CGFloat) -> CGFloat {
        let p = clamp01(x)
        switch e {
        case .linear: return p
        case .inCubic: return p * p * p
        case .outCubic: return Ease.outCubic(p)
        case .inOutCubic: return Ease.inOutCubic(p)
        case .outQuart: return Ease.outQuart(p)
        case .inQuart: return p * p * p * p
        case .outExpo: return p >= 1 ? 1 : 1 - pow(2, -10 * p)
        case .inExpo: return p <= 0 ? 0 : pow(2, 10 * p - 10)
        case .inOutExpo:
            if p <= 0 { return 0 }; if p >= 1 { return 1 }
            return p < 0.5 ? pow(2, 20 * p - 10) / 2 : (2 - pow(2, -20 * p + 10)) / 2
        case .outBack: return Ease.outBack(p, 1.4)
        case .outBackStrong: return Ease.outBack(p, 2.6)
        case .outElastic:
            if p <= 0 { return 0 }; if p >= 1 { return 1 }
            return pow(2, -10 * p) * sin((p * 10 - 0.75) * (2 * .pi / 3)) + 1
        case .outBounce:
            let n: CGFloat = 7.5625, d: CGFloat = 2.75
            var x = p
            if x < 1 / d { return n * x * x }
            if x < 2 / d { x -= 1.5 / d; return n * x * x + 0.75 }
            if x < 2.5 / d { x -= 2.25 / d; return n * x * x + 0.9375 }
            x -= 2.625 / d; return n * x * x + 0.984375
        }
    }

    /// Parçanın penceresindeki ham ilerleme (0…1)
    static func progress(_ a: TKAnim, _ f: Double, _ i: Int, _ n: Int) -> CGFloat {
        let s = min(a.start, a.end), e = max(a.start + 0.001, a.end)
        if n <= 1 { return clamp01(CGFloat((f - s) / (e - s))) }
        let span = e - s
        let share = min(1, max(0.02, a.share))
        let len = span * share
        let step = (span - len) / Double(n - 1)
        let j: Double
        switch a.order {
        case .forward: j = Double(i)
        case .reverse: j = Double(n - 1 - i)
        case .center: j = abs(Double(i) - Double(n - 1) / 2) * 2
        case .random:
            // Sıranın belirlenimci karışımı
            let keys = (0..<n).map { titleNoise($0 &* 31, n) }
            j = Double(keys.filter { $0 < keys[i] }.count)
        }
        let st = s + min(j, Double(n - 1)) * step
        return clamp01(CGFloat((f - st) / max(0.0001, len)))
    }

    func render(_ p: KitPiece) -> CIImage {
        if let alt = p.alt, scalingOneAxis(p) {
            return render(p, alt.body, glowFade: false).over(render(p, alt.glow, glowFade: true))
        }
        return render(p, p.sprite, glowFade: false)
    }

    /// Parçanın bir tek eksen ölçeği şu an sürüyor mu
    private func scalingOneAxis(_ p: KitPiece) -> Bool {
        p.ctxs.contains { c in
            if let a = c.motion.enter, KitBuilder.scalesOneAxis(TKMotion(a)), Self.progress(a, fIn, c.index, c.count) < 1 { return true }
            if let a = c.motion.then, KitBuilder.scalesOneAxis(TKMotion(a)), Self.progress(a, fIn, c.index, c.count) > 0 { return true }
            if let a = c.motion.exit, fOut > 0, KitBuilder.scalesOneAxis(TKMotion(a)), Self.progress(a, fOut, c.index, c.count) > 0 { return true }
            return false
        }
    }

    private func render(_ p: KitPiece, _ sprite: CIImage, glowFade: Bool) -> CIImage {
        var img = sprite
        if let m = p.marquee {
            // Pozitif kalan: iki yönde de kayma [0, aralık) içinde, kopyalar her iki yanı örter
            let per = max(1, m.period)
            var shift = (m.speed * t).truncatingRemainder(dividingBy: per)
            if shift < 0 { shift += per }
            img = img.moved(-shift.rounded(), 0).cropped(to: m.clip)
        }
        var alpha: CGFloat = 1, blur: CGFloat = 0, glitch: CGFloat = 0
        for c0 in p.ctxs {
            if let a = c0.motion.enter {
                let c = c0.forAnim(a)
                let raw = Self.progress(a, fIn, c.index, c.count)
                if raw < 1 { img = apply(img, a, raw: raw, e: Self.ease(a.ease, raw), c, &alpha, &blur, &glitch, glowFade: glowFade) }
                if alpha <= 0.001 { return .empty() }
            }
            if let a = c0.motion.then {
                let c = c0.forAnim(a)
                let q = Self.progress(a, fIn, c.index, c.count)
                if q > 0 { img = apply(img, a, raw: 1 - q, e: 1 - Self.ease(a.ease, q), c, &alpha, &blur, &glitch, glowFade: glowFade) }
                if alpha <= 0.001 { return .empty() }
            }
            if let a = c0.motion.exit, fOut > 0 {
                let c = c0.forAnim(a)
                let q = Self.progress(a, fOut, c.index, c.count)
                if q > 0 { img = apply(img, a, raw: 1 - q, e: 1 - Self.ease(a.ease, q), c, &alpha, &blur, &glitch, glowFade: glowFade) }
                if alpha <= 0.001 { return .empty() }
            }
            let c = c0
            for l in c.motion.loop { img = loop(img, l, c.rect, &alpha, &glitch) }
        }
        if blur > 0.3 { img = img.blurred(blur) }
        if glitch > 0.4 { img = glitched(img, glitch) }
        return img.faded(alpha)
    }

    /// Bütün tasarıma (çıkış)
    func applyWhole(_ img: CIImage, _ a: TKAnim, rect: CGRect) -> CIImage {
        var alpha: CGFloat = 1, blur: CGFloat = 0, glitch: CGFloat = 0
        let q = Self.progress(a, fOut, 0, 1)
        guard q > 0 else { return img }
        let c = KitCtx(motion: .none, rect: rect, index: 0, count: 1, em: unit)
        var out = apply(img, a, raw: 1 - q, e: 1 - Self.ease(a.ease, q), c, &alpha, &blur, &glitch)
        if blur > 0.3 { out = out.blurred(blur) }
        if glitch > 0.4 { out = glitched(out, glitch) }
        return out.faded(alpha)
    }

    private func pivot(_ r: CGRect, _ p: TKPivot) -> CGPoint {
        switch p {
        case .center: return CGPoint(x: r.midX, y: r.midY)
        case .leading: return CGPoint(x: r.minX, y: r.midY)
        case .trailing: return CGPoint(x: r.maxX, y: r.midY)
        case .top: return CGPoint(x: r.midX, y: r.maxY)
        case .bottom: return CGPoint(x: r.midX, y: r.minY)
        }
    }

    /// Etkileri uygula: `e` 0 başlangıç hâli, 1 yerinde (aşmalı yumuşatmada 1'i geçebilir)
    private func apply(_ src: CIImage, _ a: TKAnim, raw: CGFloat, e: CGFloat, _ c: KitCtx,
                       _ alpha: inout CGFloat, _ blur: inout CGFloat, _ glitch: inout CGFloat, glowFade: Bool = false) -> CIImage {
        var img = src
        let r = c.rect
        let k = 1 - e
        let big: CGFloat = 100000
        // 1. Maske etkileri (parçanın kendi kutusunda)
        for fx in a.fx {
            switch fx {
            case .rise(let edge):
                // Pay yalnız hareket ekseninin kendi boyuna göre (geniş satırda üstteki / alttaki komşuyu açmasın)
                switch edge {
                case .bottom, .top:
                    let pad = 0.05 * r.height + 1
                    let d = (r.height + pad * 2) * k * (edge == .bottom ? -1 : 1)
                    img = img.moved(0, d).cropped(to: CGRect(x: r.minX - big / 2, y: r.minY - pad, width: big, height: r.height + 2 * pad))
                case .leading, .trailing:
                    let pad = 0.05 * r.width + 1
                    let d = (r.width + pad * 2) * k * (edge == .leading ? -1 : 1)
                    img = img.moved(d, 0).cropped(to: CGRect(x: r.minX - pad, y: r.minY - big / 2, width: r.width + 2 * pad, height: big))
                }
            case .wipe(let edge):
                let f = clamp01(e)
                let pad = 0.08 * max(r.height, r.width) + 2
                let full = r.insetBy(dx: -pad, dy: -pad)
                let cr: CGRect
                switch edge {
                case .leading: cr = CGRect(x: full.minX, y: full.minY - big / 2, width: full.width * f, height: big)
                case .trailing: cr = CGRect(x: full.maxX - full.width * f, y: full.minY - big / 2, width: full.width * f, height: big)
                case .bottom: cr = CGRect(x: full.minX - big / 2, y: full.minY, width: big, height: full.height * f)
                case .top: cr = CGRect(x: full.minX - big / 2, y: full.maxY - full.height * f, width: big, height: full.height * f)
                }
                if f <= 0.001 { return .empty() }
                img = img.cropped(to: cr)
            default: break
            }
        }
        // 2. Yayılma, ölçek, döndürme, eğme (parçanın ortasından)
        for fx in a.fx {
            switch fx {
            case .spread(let em):
                guard c.count > 1 else { break }
                let off = (CGFloat(c.index) - CGFloat(c.count - 1) / 2) * em * c.em * k
                img = img.moved(off, 0)
            case .scale(let s0):
                let s = s0 + (1 - s0) * e
                if s <= 0.002 { return .empty() }
                img = img.scaled(s, about: CGPoint(x: r.midX, y: r.midY))
            case .scaleX(let s0, let pv):
                let s = max(0.0005, s0 + (1 - s0) * e)
                if glowFade { alpha *= clamp01(s) * clamp01(s) }
                let o = pivot(r, pv)
                img = img.transformed(by: CGAffineTransform(translationX: o.x, y: o.y).scaledBy(x: s, y: 1).translatedBy(x: -o.x, y: -o.y))
            case .scaleY(let s0, let pv):
                let s = max(0.0005, s0 + (1 - s0) * e)
                if glowFade { alpha *= clamp01(s) * clamp01(s) }
                let o = pivot(r, pv)
                img = img.transformed(by: CGAffineTransform(translationX: o.x, y: o.y).scaledBy(x: 1, y: s).translatedBy(x: -o.x, y: -o.y))
            case .rotate(let deg):
                img = img.rotated(deg * k * .pi / 180, about: CGPoint(x: r.midX, y: r.midY))
            case .skew(let deg):
                let sh = tan(deg * k * .pi / 180)
                img = img.transformed(by: CGAffineTransform(translationX: -r.midX, y: -r.midY)
                    .concatenating(CGAffineTransform(a: 1, b: 0, c: sh, d: 1, tx: 0, ty: 0))
                    .concatenating(CGAffineTransform(translationX: r.midX, y: r.midY)))
            default: break
            }
        }
        // 3. Kaydırma, saydamlık, bulanıklık, parazit
        for fx in a.fx {
            switch fx {
            case .move(let x, let y): img = img.moved(x * unit * k, y * unit * k)
            case .fade: alpha *= clamp01(e)
            case .appear: alpha *= raw > 0 ? 1 : 0
            case .blur(let b): blur += b * unit * max(0, k)
            case .glitch(let g): glitch += g * unit * max(0, k)
            default: break
            }
        }
        return img
    }

    private func loop(_ src: CIImage, _ l: TKLoop, _ r: CGRect, _ alpha: inout CGFloat, _ glitch: inout CGFloat) -> CIImage {
        let tt = Double(t)
        switch l {
        case .float(let a, let per):
            return src.moved(0, a * unit * CGFloat(sin(2 * .pi * tt / max(0.1, per))))
        case .pulse(let a, let per):
            return src.scaled(1 + a * CGFloat(sin(2 * .pi * tt / max(0.1, per))), about: CGPoint(x: r.midX, y: r.midY))
        case .sway(let deg, let per):
            return src.rotated(deg * CGFloat(sin(2 * .pi * tt / max(0.1, per))) * .pi / 180, about: CGPoint(x: r.midX, y: r.midY))
        case .blink(let per):
            alpha *= tt.truncatingRemainder(dividingBy: max(0.1, per)) < per / 2 ? 1 : 0
            return src
        case .flicker:
            let n = titleNoise(frame / 2, 77)
            if n < 0.05 { alpha *= 0.35 } else if n < 0.09 { alpha *= 0.75 }
            return src
        case .glitch(let g, let every):
            let ph = tt.truncatingRemainder(dividingBy: max(0.2, every))
            if ph < 0.14 { glitch += g * unit * (0.4 + titleNoise(frame, 5)) }
            return src
        case .shine(let per, let w):
            let ph = CGFloat(tt.truncatingRemainder(dividingBy: max(0.2, per)) / max(0.2, per))
            let sweep: CGFloat = 0.45
            guard ph < sweep else { return src }
            let bw = max(4, w * unit)
            let x = r.minX - bw * 2 + (r.width + bw * 4) * (ph / sweep)
            let band = shineBand(x: x, width: bw, rect: r)
            return band.applyingFilter("CISourceAtopCompositing", parameters: [kCIInputBackgroundImageKey: src])
        case .marquee:
            return src
        }
    }

    private func shineBand(x: CGFloat, width w: CGFloat, rect r: CGRect) -> CIImage {
        let clear = CIColor(red: 1, green: 1, blue: 1, alpha: 0), lit = CIColor(red: 1, green: 1, blue: 1, alpha: 0.55)
        let cover = r.insetBy(dx: -r.height, dy: -r.height * 0.5)
        guard let a = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: x - w, y: 0), "inputColor0": clear,
            "inputPoint1": CIVector(x: x, y: 0), "inputColor1": lit])?.outputImage,
              let b = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: x, y: 0), "inputColor0": lit,
            "inputPoint1": CIVector(x: x + w, y: 0), "inputColor1": clear])?.outputImage else { return .empty() }
        let left = a.cropped(to: CGRect(x: x - w, y: cover.minY, width: w, height: cover.height))
        let right = b.cropped(to: CGRect(x: x, y: cover.minY, width: w, height: cover.height))
        let band = right.over(left)
        // Çapraz
        return band.transformed(by: CGAffineTransform(translationX: 0, y: -r.midY)
            .concatenating(CGAffineTransform(a: 1, b: 0, c: 0.35, d: 1, tx: 0, ty: 0))
            .concatenating(CGAffineTransform(translationX: 0, y: r.midY)))
    }

    private func glitched(_ img: CIImage, _ g: CGFloat) -> CIImage {
        let j = (titleNoise(frame, 11) - 0.5) * g
        let red = img.tinted(BrollRGBA(r: 1, g: 0.12, b: 0.32), 0.75).moved((g * 0.9).rounded(), 0)
        let cyan = img.tinted(BrollRGBA(r: 0.1, g: 0.9, b: 1), 0.75).moved((-g * 0.9).rounded(), 0)
        return img.moved(j.rounded(), 0).over(red.over(cyan))
    }
}

// MARK: - Görseller (logo)

extension BrollTitleRenderer {
    /// Bir başlığın görseli (logo / avatar) çözülüp hazır olunca (nesne: dosya URL'si), hangi iş parçacığında
    /// çözülmüş olursa olsun bir kez. Görseli bekleyen başlığı gösteren görünüm bir kez yeniden çizmeli
    static let imageReady = Notification.Name("BrollTitleImageReady")

    /// Görselleri ve onlarla kurulmuş tasarımları bellekten bırak (düzenleyici penceresi kalmayınca).
    /// Yeniden gerekirse yeniden çözülür
    static func releaseImages() {
        TitleDesignCache.shared.dropImageDesigns()
        KitImages.purge()
    }

    /// Görsel dosyalarını yeniden yokla (dışa aktarma başlarken, düzenleyici öne gelince): yerinde değiştirilmiş
    /// bir dosya hemen yeni tasarım verir. Yoklanmasa da en geç `KitImages.stampTTL` saniyede görülür
    static func refreshImageFiles() { KitImages.refreshStamps() }

    /// Görseli şimdiden çöz (arka planda); hazır olunca `done(true)` ana iş parçacığında. Önceden hazırsa hemen
    static func prepareImage(_ url: URL, done: @escaping @MainActor (Bool) -> Void = { _ in }) { KitImages.preload(url, done: done) }
}

/// Kullanıcının görselleri: dosya başına (yol + değişiklik tarihi + boy) bir kez çözülür, en uzun kenarı en çok
/// `maxSide` piksellik tek bir çalışma bitmap'ine (ImageIO küçük resmi, büyük dosya hiç tam çözülmez; başlık bir
/// görseli hiçbir zaman tuvalden büyük çizmez). Her boyutta bu bitmap çizimde ölçeklenir; ölçüm hiç çözmez.
/// Bitmap yalnız tasarım kurulurken gerekir: kurulmuş tasarım kendi çizimlerini tutar ve önbellekten görsele
/// dokunmadan döner. Bellek bayt bütçesiyle sınırlı (en eski kullanılan çıkar; o an bir kurulumun kullandığı hiç
/// çıkmaz) ve uzun süre kullanılmazsa bırakılır
enum KitImages {
    struct Entry {
        let image: CGImage
        /// Hiç saydam pikseli yok (fotoğraf, JPEG)
        let opaque: Bool
        var bytes: Int { image.bytesPerRow * image.height }
    }
    static let maxSide = 1536
    static let budget = 48 * 1_048_576
    /// Bu kadar saniye kullanılmazsa hepsi bırakılır
    static let idle: TimeInterval = 300
    /// Dosya kimliği (tarih + boy) bu kadar saniye yeniden okunmaz
    static let stampTTL: TimeInterval = 0.5

    private static let lock = NSLock()
    private static var cache: [String: Entry] = [:]
    private static var order: [String] = []
    /// Okunamayan dosyalar (kimliğiyle): her karede yeniden denenmez
    private static var failed: Set<String> = []
    /// O an bir tasarım kurulumunun kullandıkları (çıkarılmaz)
    private static var pins: [String: Int] = [:]
    private static var stamps: [String: (key: String, at: CFAbsoluteTime)] = [:]
    private static var loading: [String: [@MainActor (Bool) -> Void]] = [:]
    private static var lastUse = Date()
    private static var sweepScheduled = false
    private static let queue = DispatchQueue(label: "broll.title.images", qos: .userInitiated)

    /// Yol, değişiklik tarihi, dosya boyu (her çağrıda dosyadan okunur)
    static func key(_ url: URL) -> String {
        let v = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        return "\(url.path)|\(v?.contentModificationDate?.timeIntervalSince1970 ?? 0)|\(v?.fileSize ?? 0)"
    }

    /// `key` ama en çok `stampTTL` saniyede bir dosyadan okunur (her karede değil)
    static func fileKey(_ url: URL) -> String {
        let now = CFAbsoluteTimeGetCurrent()
        lock.lock()
        if let s = stamps[url.path], now - s.at < stampTTL { lock.unlock(); return s.key }
        lock.unlock()
        let k = key(url)
        lock.lock(); stamps[url.path] = (k, now); lock.unlock()
        return k
    }

    static func refreshStamps() { lock.lock(); stamps.removeAll(); lock.unlock() }

    /// Bu kimlikteki görsel hazır mı
    static func isReady(_ k: String) -> Bool { lock.lock(); defer { lock.unlock() }; return cache[k] != nil }
    /// Bu kimlikteki dosya okunamadı mı
    static func isUnreadable(_ k: String) -> Bool { lock.lock(); defer { lock.unlock() }; return failed.contains(k) }

    /// Hazırsa görsel. Değilse: `wait` ise burada çözer (arka plandaki çizim, dışa aktarma), değilse arka planda
    /// çözmeye başlar ve nil döner (ana iş parçacığı hiç beklemez)
    static func entry(_ url: URL, wait: Bool) -> Entry? {
        let k = fileKey(url)
        lock.lock()
        lastUse = Date()
        if let e = cache[k] {
            if let i = order.firstIndex(of: k), i != order.count - 1 { order.remove(at: i); order.append(k) }
            lock.unlock()
            return e
        }
        let bad = failed.contains(k)
        lock.unlock()
        if bad { return nil }
        if wait { return decodeNow(url, k) }
        start(url, k, nil)
        return nil
    }

    /// Bir tasarım kurulumu için: görseli (gerekirse burada çözerek) hazırla ve kurulum bitene dek çıkarılmasın.
    /// Dönen kimlik `unhold` ile bırakılır
    static func hold(_ url: URL) -> String {
        let k = fileKey(url)
        lock.lock(); pins[k, default: 0] += 1; lock.unlock()
        _ = entry(url, wait: true)
        return k
    }

    static func unhold(_ k: String) {
        lock.lock()
        if let n = pins[k] { pins[k] = n > 1 ? n - 1 : nil }
        lock.unlock()
    }

    static func preload(_ url: URL, done: @escaping @MainActor (Bool) -> Void) {
        let k = fileKey(url)
        lock.lock()
        let ready = cache[k] != nil
        lock.unlock()
        if ready { Task { @MainActor in done(true) }; return }
        start(url, k, done)
    }

    /// Burada (çağıranın iş parçacığında) çöz, sakla, haber ver
    private static func decodeNow(_ url: URL, _ k: String) -> Entry? {
        let e = decode(url)
        lock.lock()
        if e == nil { failed.insert(k) }
        lock.unlock()
        // İki iş parçacığı aynı anda çözdüyse haber bir kez
        if let e, store(k, e) { announce(url) }
        return e
    }

    private static func start(_ url: URL, _ k: String, _ done: (@MainActor (Bool) -> Void)?) {
        lock.lock()
        if loading[k] != nil {
            if let done { loading[k]?.append(done) }
            lock.unlock()
            return
        }
        loading[k] = done.map { [$0] } ?? []
        lock.unlock()
        queue.async {
            // Bu arada başka bir iş parçacığı çözmüş olabilir
            lock.lock()
            let have = cache[k] != nil
            lock.unlock()
            let ok = have || decodeNow(url, k) != nil
            lock.lock()
            let waiters = loading.removeValue(forKey: k) ?? []
            lock.unlock()
            Task { @MainActor in waiters.forEach { $0(ok) } }
        }
    }

    /// Görsel çözüldü: yer tutucuyla kurulmuş tasarımlar çıksın, görünüm yeniden çizsin (ana iş parçacığında, bir kez)
    private static func announce(_ url: URL) {
        Task { @MainActor in
            TitleDesignCache.shared.drop(logo: url)
            NotificationCenter.default.post(name: BrollTitleRenderer.imageReady, object: url)
        }
    }

    /// Yeni geldiyse true
    @discardableResult private static func store(_ k: String, _ e: Entry) -> Bool {
        lock.lock()
        let fresh = cache[k] == nil
        if fresh { order.append(k); cache[k] = e }
        var total = cache.values.reduce(0) { $0 + $1.bytes }
        // En eski kullanılan çıkar; o an bir kurulumun tuttuğu ve yeni gelen kalır
        var i = 0
        while total > budget, i < order.count {
            let old = order[i]
            if old == k || pins[old] != nil { i += 1; continue }
            order.remove(at: i)
            total -= cache.removeValue(forKey: old)?.bytes ?? 0
        }
        lastUse = Date()
        let schedule = !sweepScheduled
        sweepScheduled = true
        lock.unlock()
        if schedule { sweep() }
        return fresh
    }

    /// Uzun süre kullanılmayan görselleri bırak
    private static func sweep() {
        queue.asyncAfter(deadline: .now() + idle) {
            lock.lock()
            let stale = Date().timeIntervalSince(lastUse) >= idle && pins.isEmpty
            if stale { cache.removeAll(); order.removeAll(); failed.removeAll(); stamps.removeAll(); sweepScheduled = false }
            let again = !stale && !cache.isEmpty
            if !again && !stale { sweepScheduled = false }
            lock.unlock()
            if again { sweep() }
        }
    }

    static func purge() {
        lock.lock()
        cache = cache.filter { pins[$0.key] != nil }
        order.removeAll { cache[$0] == nil }
        failed.removeAll(); stamps.removeAll()
        lock.unlock()
    }

    /// Tutulan bayt (deneme düzeneği)
    static var bytes: Int {
        lock.lock(); defer { lock.unlock() }
        return cache.values.reduce(0) { $0 + $1.bytes }
    }

    private static func decode(_ url: URL) -> Entry? {
        let ext = url.pathExtension.lowercased()
        var img: CGImage?
        if ext != "pdf" && ext != "svg",
           let src = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
           CGImageSourceGetCount(src) > 0 {
            let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: maxSide,
                                         kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true]
            img = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
        }
        if img == nil {
            // Vektör (PDF, SVG) ve öbürleri: NSImage ile, en uzun kenarı maxSide olan bitmap'e
            guard let ns = NSImage(contentsOf: url), ns.size.width > 0, ns.size.height > 0 else { return nil }
            let a = ns.size.width / ns.size.height
            let px = CGFloat(maxSide)
            let w = a >= 1 ? Int(px) : max(1, Int(px * a)), h = a >= 1 ? max(1, Int(px / a)) : Int(px)
            guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: TitleDraw.space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            let g = NSGraphicsContext(cgContext: ctx, flipped: false)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = g
            ns.draw(in: NSRect(x: 0, y: 0, width: w, height: h), from: .zero, operation: .copy, fraction: 1)
            NSGraphicsContext.restoreGraphicsState()
            img = ctx.makeImage()
        }
        guard let img else { return nil }
        return Entry(image: img, opaque: isOpaque(img))
    }

    /// Saydamlık kanalı yoksa ya da 16×16 küçültmede her piksel tam örtükse
    private static func isOpaque(_ img: CGImage) -> Bool {
        switch img.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return true
        default: break
        }
        let n = 16
        var buf = [UInt8](repeating: 0, count: n * n * 4)
        guard let c = CGContext(data: &buf, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: TitleDraw.space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        c.interpolationQuality = .low
        c.draw(img, in: CGRect(x: 0, y: 0, width: n, height: n))
        return stride(from: 3, to: buf.count, by: 4).allSatisfy { buf[$0] >= 250 }
    }
}
