import Foundation
import CoreGraphics
import CoreText
import CoreImage
import NaturalLanguage

// MARK: - B-roll başlıkları: çizim
//
// Her başlık bir "tasarım" nesnesine çevrilir (TitleDesign): yazı tipleri seçilir, metin sığdırılıp satırlara
// bölünür, harfler Core Text ile yola (CGPath) çevrilir ve kare kare değişmeyen her parça bir kez küçük bir
// bitmap'e (sprite) çizilir. Tasarımlar (başlık + tuval) başına önbellekte durur; konum (`center`) anahtarın
// parçası değildir, sürüklerken yeniden kurulmaz.
// Her karede yalnız Core Image grafiği kurulur: sprite'lar taşınır, kırpılır (maske), soldurulur, gölge ve
// parıltı için bulanıklaştırılır. CPU'da kare başına çizim yok, asıl iş GPU'da birleştiricinin bağlamında.
// Koordinatlar piksel, y yukarı; tasarımın yerel koordinatlarında dayanak noktası (0, 0).
// Bütün durum ya değişmez ya da kilit altında: birleştirici kuyruğu ile ana iş parçacığı aynı anda çağırabilir.

enum BrollTitleRenderer {
    /// Canvas-sized frame, transparent background, premultiplied alpha, extent == canvas rect.
    static func image(_ title: BrollTitle, canvas: CGSize, t: Double, duration: Double) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        let clear = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: rect)
        guard canvas.width >= 16, canvas.height >= 16, duration > 0, t >= 0, t < duration + 1e-6 else { return clear }
        let design = TitleDesignCache.shared.design(title, canvas: canvas)
        guard !design.bounds.isEmpty else { return clear }
        let timing = design.timing(duration)
        let clock = TitleClock(t: t, d: duration, inT: timing.inT, outT: timing.outT)
        let p = placement(design.bounds, title: title, canvas: canvas)
        let img = design.frame(clock).transformed(by: CGAffineTransform(translationX: p.x, y: p.y))
        return img.cropped(to: rect).composited(over: clear)
    }

    /// Dayanak noktasının tuvaldeki yeri: `center`, tasarım güvenli alanın dışına taşmasın diye kaydırılır.
    /// Tam piksele yuvarlanır (sprite'lar yeniden örneklenmeden, keskin)
    static func placement(_ b: CGRect, title: BrollTitle, canvas: CGSize) -> CGPoint {
        let W = canvas.width, H = canvas.height
        let m = min(W, H) * 0.03
        var x = title.preset.fullWidth ? W / 2 : CGFloat(title.center.x) * W
        var y = CGFloat(title.center.y) * H
        func fit(_ v: inout CGFloat, _ lo: CGFloat, _ hi: CGFloat, _ size: CGFloat) {
            if hi - lo > size - 2 * m { v = (size - (hi - lo)) / 2 - lo; return }
            if v + lo < m { v = m - lo }
            if v + hi > size - m { v = size - m - hi }
        }
        if !title.preset.fullWidth { fit(&x, b.minX, b.maxX, W) }
        fit(&y, b.minY, b.maxY, H)
        return CGPoint(x: x.rounded(), y: y.rounded())
    }

    /// Dayanak noktasının gerçekte çizildiği yer, `title.center` ile aynı biçimde (normalize, y yukarı): tam
    /// genişlikteki tasarımlarda x 0,5; güvenli alana kaydırılmış ve tam piksele yuvarlanmış. Bu değer `center`
    /// olarak geri yazılırsa çizim değişmez
    static func effectiveCenter(_ title: BrollTitle, canvas: CGSize) -> CGPoint {
        guard canvas.width >= 1, canvas.height >= 1 else { return title.center }
        let d = TitleDesignCache.shared.design(title, canvas: canvas)
        guard !d.bounds.isEmpty else { return title.preset.fullWidth ? CGPoint(x: 0.5, y: title.center.y) : title.center }
        let p = placement(d.bounds, title: title, canvas: canvas)
        return CGPoint(x: p.x / canvas.width, y: p.y / canvas.height)
    }

    /// Tasarımın dayanak noktası, tuvaldeki yeri (denetçi ve önizleme için)
    static func designBounds(_ title: BrollTitle, canvas: CGSize) -> CGRect {
        let d = TitleDesignCache.shared.design(title, canvas: canvas)
        let p = placement(d.bounds, title: title, canvas: canvas)
        return d.bounds.offsetBy(dx: p.x, dy: p.y)
    }
}

// MARK: - Zaman

struct TitleClock {
    let t: CGFloat, d: CGFloat, inT: CGFloat, outT: CGFloat

    init(t: Double, d: Double, inT: Double, outT: Double) {
        let d = max(0.05, d)
        var i = inT, o = outT
        // Kısa öğede giriş ve çıkış birlikte sürenin %70'ini geçmez
        let lim = d * 0.7
        if i + o > lim { let k = lim / (i + o); i *= k; o *= k }
        self.t = CGFloat(t); self.d = CGFloat(d); self.inT = CGFloat(max(0.01, i)); self.outT = CGFloat(max(0.01, o))
    }

    /// Girişin [a, b] diliminde ilerleme (girişin kesirleri olarak)
    func inP(_ a: CGFloat, _ b: CGFloat) -> CGFloat {
        clamp01((t - a * inT) / max(1e-6, (b - a) * inT))
    }
    /// Çıkışın [a, b] diliminde ilerleme
    func outP(_ a: CGFloat, _ b: CGFloat) -> CGFloat {
        clamp01((t - (d - outT) - a * outT) / max(1e-6, (b - a) * outT))
    }
    /// Giriş bittikten sonra geçen süre
    var hold: CGFloat { t - inT }
    /// Kare numarası (30 kare/sn)
    var frameIndex: Int { Int((t * 30).rounded(.down)) }
}

@inline(__always) func clamp01(_ x: CGFloat) -> CGFloat { min(1, max(0, x)) }

enum Ease {
    static func outCubic(_ x: CGFloat) -> CGFloat { let y = 1 - clamp01(x); return 1 - y * y * y }
    static func inCubic(_ x: CGFloat) -> CGFloat { let y = clamp01(x); return y * y * y }
    static func outQuart(_ x: CGFloat) -> CGFloat { let y = 1 - clamp01(x); return 1 - y * y * y * y }
    static func inOutCubic(_ x: CGFloat) -> CGFloat {
        let y = clamp01(x)
        return y < 0.5 ? 4 * y * y * y : 1 - pow(-2 * y + 2, 3) / 2
    }
    static func outBack(_ x: CGFloat, _ s: CGFloat = 1.6) -> CGFloat {
        let y = clamp01(x) - 1
        return 1 + (s + 1) * y * y * y + s * y * y
    }
}

/// Belirlenimci "rastgele" (aynı girdi, aynı sonuç): 0…1
func titleNoise(_ a: Int, _ b: Int) -> CGFloat {
    var h = UInt64(bitPattern: Int64(a &* 73856093 ^ b &* 19349663)) &+ 0x9E3779B97F4A7C15
    h = (h ^ (h >> 30)) &* 0xBF58476D1CE4E5B9
    h = (h ^ (h >> 27)) &* 0x94D049BB133111EB
    h ^= h >> 31
    return CGFloat(h % 10_000) / 10_000
}

// MARK: - Önbellek

/// Katalogda olmayan tasarım (ör. kaldırılmış paket): hiçbir şey çizilmez
final class EmptyTitleDesign: TitleDesign {
    var bounds: CGRect { .null }
    func timing(_ d: Double) -> (inT: Double, outT: Double) { (0.1, 0.1) }
    func frame(_ c: TitleClock) -> CIImage { .empty() }
}

protocol TitleDesign: AnyObject {
    /// Durgun hâldeki kapsam (yerel koordinat, dayanak (0, 0))
    var bounds: CGRect { get }
    func timing(_ d: Double) -> (inT: Double, outT: Double)
    func frame(_ c: TitleClock) -> CIImage
    /// Tuttuğu bitmap'lerin yaklaşık baytı (önbellek bütçesi için)
    var cost: Int { get }
}

extension TitleDesign {
    var cost: Int { 1_048_576 }
}

final class TitleDesignCache: @unchecked Sendable {
    static let shared = TitleDesignCache()
    private let lock = NSLock()
    private var store: [Key: TitleDesign] = [:]
    private var order: [Key] = []
    private let limit = 40
    /// Önbellekteki tasarımların bitmap bütçesi
    private let budget = 24 * 1_048_576
    private var total = 0

    private struct Key: Hashable {
        let title: BrollTitle
        /// Görsel dosyasının kimliği (yol + tarih + boy): yerinde değiştirilen dosya yeni tasarım verir
        let file: String?
        let w: CGFloat, h: CGFloat
    }

    func design(_ title: BrollTitle, canvas: CGSize) -> TitleDesign {
        var t = title
        t.center = .zero
        let file = title.logo.map { KitImages.fileKey($0) }
        let k = Key(title: t, file: file, w: canvas.width.rounded(), h: canvas.height.rounded())
        let main = Thread.isMainThread
        // Kurulmuş tasarım görsele hiç dokunmadan döner. Yer tutucuyla kurulmuş olan yalnız ana iş parçacığına ve
        // yalnız görsel hâlâ hazır değilken verilir; arka plan (çizim, dışa aktarma) gerçek görselle kurar
        func cached() -> TitleDesign? {
            guard let d = store[k] else { return nil }
            if (d as? KitTitleDesign)?.placeholder == true, let f = file, !KitImages.isUnreadable(f) {
                if !main || KitImages.isReady(f) { return nil }
            }
            if let i = order.firstIndex(of: k), i != order.count - 1 { order.remove(at: i); order.append(k) }
            return d
        }
        lock.lock()
        if let d = cached() { lock.unlock(); return d }
        lock.unlock()
        // Arka planda: görsel kilidin dışında çözülür ve kurulum bitene dek bellekte tutulur; ana iş parçacığı hiç çözmez
        let held = main ? nil : title.logo.map { KitImages.hold($0) }
        defer { if let h = held { KitImages.unhold(h) } }
        lock.lock(); defer { lock.unlock() }
        if let d = cached() { return d }
        if let old = store.removeValue(forKey: k) { total -= old.cost; order.removeAll { $0 == k } }
        let d = Self.make(TitleEnv(title, canvas: CGSize(width: k.w, height: k.h)))
        store[k] = d
        order.append(k)
        total += d.cost
        while order.count > 1 && (order.count > limit || total > budget) {
            if let old = store.removeValue(forKey: order.removeFirst()) { total -= old.cost }
        }
        return d
    }

    /// Bu görselin yer tutucusuyla kurulmuş tasarımları bırak (görsel hazır olunca)
    func drop(logo: URL) {
        lock.lock(); defer { lock.unlock() }
        order.removeAll { k in
            guard k.title.logo == logo, (store[k] as? KitTitleDesign)?.placeholder == true else { return false }
            if let old = store.removeValue(forKey: k) { total -= old.cost }
            return true
        }
    }

    /// Görselli bütün tasarımları bırak (`releaseImages`)
    func dropImageDesigns() {
        lock.lock(); defer { lock.unlock() }
        order.removeAll { k in
            guard k.title.logo != nil else { return false }
            if let old = store.removeValue(forKey: k) { total -= old.cost }
            return true
        }
    }

    /// Bu tuval boyundaki tasarımları bırak (galeri kapanınca küçük önizleme boyutu)
    func drop(canvas: CGSize) {
        let w = canvas.width.rounded(), h = canvas.height.rounded()
        lock.lock(); defer { lock.unlock() }
        order.removeAll { k in
            guard k.w == w && k.h == h else { return false }
            if let old = store.removeValue(forKey: k) { total -= old.cost }
            return true
        }
    }

    private static func make(_ e: TitleEnv) -> TitleDesign {
        guard let classic = e.title.preset.classic else {
            if let d = e.title.preset.design { return KitTitleDesign(d, e) }
            return EmptyTitleDesign()
        }
        switch classic {
        case .bigTitle: return BigTitleDesign(e)
        case .stack: return StackDesign(e)
        case .lowerThird: return LowerThirdDesign(e)
        case .typewriter: return TypewriterDesign(e)
        case .wordByWord: return WordByWordDesign(e)
        case .elegant: return ElegantDesign(e)
        case .frame: return FrameDesign(e)
        case .neon: return NeonDesign(e)
        case .glitch: return GlitchDesign(e)
        case .sticker: return StickerDesign(e)
        case .quote: return QuoteDesign(e)
        case .place: return PlaceDesign(e)
        case .ticker: return TickerDesign(e)
        case .highlight: return HighlightDesign(e)
        }
    }
}

// MARK: - Ortam: tuval, ölçüler, yazı tipi, metin

struct TitleFontSpec {
    var family: String
    /// Core Text ağırlığı: 0 normal, 0.23 orta, 0.3 yarı kalın, 0.4 kalın, 0.56 ağır, 0.62 siyah
    var weight: CGFloat
    var italic = false
    var condensed = false
}

struct TitleEnv {
    let title: BrollTitle
    let W: CGFloat, H: CGFloat
    /// Kısa kenar: bütün ölçüler buna göre
    let u: CGFloat
    /// Kullanıcının boyut çarpanı
    let s: CGFloat

    init(_ title: BrollTitle, canvas: CGSize) {
        self.title = title
        W = canvas.width; H = canvas.height
        u = min(W, H)
        s = CGFloat(min(3, max(0.3, title.size.isFinite ? title.size : 1)))
    }

    var landscape: Bool { W > H * 1.05 }
    var portrait: Bool { H > W * 1.05 }
    var color: CGColor { title.color.cgColor }
    var accent: CGColor { title.accent.cgColor }

    /// Harf aralığı (em): tasarımın kendi değeri, kullanıcının çarpanıyla
    func tracking(_ base: CGFloat) -> CGFloat {
        let m = CGFloat(min(4, max(0, title.tracking.isFinite ? title.tracking : 1)))
        return base + (m - 1) * max(0.08, base)
    }

    func font(_ spec: TitleFontSpec, _ size: CGFloat) -> CTFont {
        TitleFonts.font(spec, family: title.font, size: size)
    }

    /// Ana metin: büyük harf seçiliyse büyük harfle
    /// Alanın metni, tasarımın harf sınırıyla (BrollTitlePreset.maxLength)
    func raw(_ i: Int) -> String { title.preset.limited(title.text(i), field: i) }

    func main(_ i: Int) -> String {
        let s = TitleText.clean(raw(i))
        return title.uppercase ? TitleText.upper(s) : s
    }
    /// Küçük etiketler: tasarım gereği hep büyük harf
    func caps(_ i: Int) -> String { TitleText.upper(TitleText.clean(raw(i))) }
    func plain(_ i: Int) -> String { TitleText.clean(raw(i)) }

    /// Küçük etiket (görev, tarih, köşe yazısı, künye…): büyük harf yüksekliği kısa kenarın %1,6'sının altına
    /// inmez; sığmazsa önce bir satır daha açılır, ancak o da yetmezse taşmamak için küçülür
    func label(_ text: String, _ spec: TitleFontSpec, size: CGFloat, tracking em: CGFloat, maxWidth: CGFloat,
               maxLines: Int) -> [TitleLine] {
        let floorCap = 0.016 * u
        let capRatio = max(0.3, CTFontGetCapHeight(font(spec, 100)) / 100)
        let sz = max(size, floorCap / capRatio)
        let a = fit(text, spec, size: sz, tracking: em, maxWidth: maxWidth, maxLines: maxLines)
        guard let f = a.first, f.cap < floorCap - 0.5 else { return a }
        let b = fit(text, spec, size: sz, tracking: em, maxWidth: maxWidth, maxLines: maxLines + 1)
        return (b.first?.cap ?? 0) > f.cap ? b : a
    }

    /// Satırlara bölünüp sığdırılmış metin (bkz. TitleText.fit)
    func fit(_ text: String, _ spec: TitleFontSpec, size: CGFloat, tracking em: CGFloat, maxWidth: CGFloat,
             maxLines: Int, balance: Bool = true) -> [TitleLine] {
        TitleText.fit(text, size: size, tracking: em, maxWidth: maxWidth, maxLines: maxLines, balance: balance) {
            font(spec, $0)
        }
    }
}

enum TitleFonts {
    private static let lock = NSLock()
    private static var cache: [String: CTFontDescriptor] = [:]

    /// Ailenin istenen ağırlığa / italiğe / darlığa en yakın üyesi; aile yoksa sistem yazı tipi
    static func font(_ spec: TitleFontSpec, family user: String, size: CGFloat) -> CTFont {
        let fam = user.trimmingCharacters(in: .whitespaces).isEmpty ? spec.family : user
        let key = "\(fam)|\(spec.weight)|\(spec.italic)|\(spec.condensed)"
        lock.lock()
        var d = cache[key]
        if d == nil {
            d = match(fam, spec) ?? (fam != spec.family ? match(spec.family, spec) : nil) ?? system(spec)
            cache[key] = d
        }
        lock.unlock()
        return CTFontCreateWithFontDescriptor(d!, max(1, size), nil)
    }

    private static func match(_ family: String, _ spec: TitleFontSpec) -> CTFontDescriptor? {
        let q = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: family] as CFDictionary)
        let mandatory: CFSet = [kCTFontFamilyNameAttribute] as NSSet
        guard let all = CTFontDescriptorCreateMatchingFontDescriptors(q, mandatory) as? [CTFontDescriptor], !all.isEmpty else { return nil }
        func score(_ d: CTFontDescriptor) -> CGFloat {
            let tr = CTFontDescriptorCopyAttribute(d, kCTFontTraitsAttribute) as? [CFString: Any] ?? [:]
            let w = (tr[kCTFontWeightTrait] as? NSNumber).map { CGFloat($0.doubleValue) } ?? 0
            let wd = (tr[kCTFontWidthTrait] as? NSNumber).map { CGFloat($0.doubleValue) } ?? 0
            let sym = (tr[kCTFontSymbolicTrait] as? NSNumber)?.uint32Value ?? 0
            let italic = sym & CTFontSymbolicTraits.traitItalic.rawValue != 0
            var s = abs(w - spec.weight) * 4
            s += italic == spec.italic ? 0 : 3
            s += abs(wd - (spec.condensed ? -0.25 : 0)) * 1.5
            return s
        }
        func name(_ d: CTFontDescriptor) -> String { CTFontDescriptorCopyAttribute(d, kCTFontNameAttribute) as? String ?? "" }
        return all.map { ($0, score($0), name($0)) }.min { $0.1 != $1.1 ? $0.1 < $1.1 : $0.2 < $1.2 }?.0
    }

    private static func system(_ spec: TitleFontSpec) -> CTFontDescriptor {
        let base = CTFontCreateUIFontForLanguage(.system, 12, nil) ?? CTFontCreateWithName("Helvetica" as CFString, 12, nil)
        var traits: [CFString: Any] = [kCTFontWeightTrait: spec.weight]
        if spec.italic { traits[kCTFontSymbolicTrait] = CTFontSymbolicTraits.traitItalic.rawValue }
        return CTFontDescriptorCreateCopyWithAttributes(CTFontCopyFontDescriptor(base), [kCTFontTraitsAttribute: traits] as CFDictionary)
    }

    /// Bu Mac'teki aileler (gizli sistem aileleri hariç), alfabetik
    static func families() -> [String] {
        let all = CTFontManagerCopyAvailableFontFamilyNames() as? [String] ?? []
        return all.filter { !$0.hasPrefix(".") }.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
}

/// Bir metin satırı: harfler yol olarak, satırın sol taban çizgisi (0, 0)
final class TitleLine {
    struct Glyph {
        let path: CGPath
        let char: Int
        let word: Int
    }
    let text: String
    let font: CTFont
    let size: CGFloat
    let width: CGFloat
    let cap: CGFloat
    let ascent: CGFloat
    let descent: CGFloat
    let path: CGPath
    let glyphs: [Glyph]
    /// k harften sonraki x (k = 0…harf sayısı)
    let stops: [CGFloat]
    var charCount: Int { stops.count - 1 }
    var wordCount: Int { (glyphs.map(\.word).max() ?? -1) + 1 }

    init(_ text: String, font: CTFont, tracking: CGFloat) {
        self.text = text
        self.font = font
        size = CTFontGetSize(font)
        cap = CTFontGetCapHeight(font)
        let line = TitleText.ctLine(text, font: font, tracking: tracking)
        var asc: CGFloat = 0, desc: CGFloat = 0, lead: CGFloat = 0
        let tw = CGFloat(CTLineGetTypographicBounds(line, &asc, &desc, &lead))
        ascent = asc; descent = desc
        width = max(0, tw - (text.isEmpty ? 0 : tracking))

        // Harf ve kelime sırası (UTF-16 konumundan)
        var starts: [Int] = []
        var charOf: [Int] = []
        var wordOf: [Int] = []
        var word = -1, inWord = false
        for (k, ch) in text.enumerated() {
            starts.append(charOf.count)
            let space = ch.isWhitespace
            if !space && !inWord { word += 1 }
            inWord = !space
            for _ in 0..<ch.utf16.count { charOf.append(k); wordOf.append(max(0, word)) }
        }
        starts.append(charOf.count)
        var st = starts.map { CTLineGetOffsetForStringIndex(line, $0, nil) }
        if !st.isEmpty { st[st.count - 1] = width }
        stops = st

        var gl: [Glyph] = []
        let all = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let n = CTRunGetGlyphCount(run)
            guard n > 0 else { continue }
            let attrs = CTRunGetAttributes(run) as NSDictionary
            let rf = attrs[kCTFontAttributeName as String].map { $0 as! CTFont } ?? font
            var gs = [CGGlyph](repeating: 0, count: n)
            var ps = [CGPoint](repeating: .zero, count: n)
            var idx = [CFIndex](repeating: 0, count: n)
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &gs)
            CTRunGetPositions(run, CFRange(location: 0, length: 0), &ps)
            CTRunGetStringIndices(run, CFRange(location: 0, length: 0), &idx)
            for i in 0..<n {
                var tr = CGAffineTransform(translationX: ps[i].x, y: ps[i].y)
                guard let p = CTFontCreatePathForGlyph(rf, gs[i], &tr), !p.isEmpty else { continue }
                let u = min(max(0, idx[i]), max(0, charOf.count - 1))
                gl.append(Glyph(path: p, char: charOf.isEmpty ? 0 : charOf[u], word: wordOf.isEmpty ? 0 : wordOf[u]))
                all.addPath(p)
            }
        }
        glyphs = gl
        path = all
    }

    /// Bir kelimenin harfleri tek yol olarak
    func wordPath(_ w: Int) -> CGPath {
        let p = CGMutablePath()
        for g in glyphs where g.word == w { p.addPath(g.path) }
        return p
    }
}

enum TitleText {
    static func clean(_ s: String) -> String {
        let lines = s.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
            .map { $0.split(whereSeparator: { $0 == " " || $0 == "\t" }).joined(separator: " ") }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Büyük harf: Türkçe metinde Türkçe kuralıyla (i → İ), İngilizce metinde İngilizce (i → I)
    static func upper(_ s: String) -> String {
        s.uppercased(with: Locale(identifier: isTurkish(s) ? "tr_TR" : "en_US"))
    }

    /// Metnin dili: Türkçeye özgü harf (ğ ş ı İ) kesin kanıt; yoksa yalnız Türkçe ve İngilizce arasında
    /// NLLanguageRecognizer karar verir (ö ü ç Türkçeye yalnız ek kanıt olarak eğer; Almanca vb. de kullanır).
    /// Çok kısa ya da kararsız metinde Missing'in dili seçer
    static func isTurkish(_ s: String) -> Bool {
        if s.contains(where: { "ğĞşŞıİ".contains($0) }) { return true }
        let appTR = AppLanguage.active == .tr
        let letters = s.filter(\.isLetter).count
        guard letters >= 3 else { return appTR }
        // Açıkça üçüncü bir dil (Almanca "für immer" gibi): Türkçe kuralı uygulanmaz
        let any = NLLanguageRecognizer()
        any.processString(s)
        if let (lang, p) = any.languageHypotheses(withMaximum: 1).first, lang != .turkish, lang != .english, p >= 0.6 { return false }
        let r = NLLanguageRecognizer()
        r.languageConstraints = [.turkish, .english]
        r.processString(s)
        let h = r.languageHypotheses(withMaximum: 2)
        let tr = h[.turkish] ?? 0, en = h[.english] ?? 0
        // ö ü ç yalnız Türkçe öndeyken ek kanıt sayılır
        if tr > en && s.contains(where: { "öÖüÜçÇ".contains($0) }) { return true }
        // Tek kısa kelime ("film") ya da yakın olasılıklar: karar verilemez, Missing'in dili
        let margin: Double = letters < 6 ? 0.5 : 0.2
        if abs(tr - en) < margin { return appTR }
        return tr > en
    }

    static func ctLine(_ text: String, font: CTFont, tracking: CGFloat) -> CTLine {
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTKernAttributeName as String): tracking,
            NSAttributedString.Key(kCTLigatureAttributeName as String): 0,
        ]
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
    }

    static func measure(_ text: String, font: CTFont, tracking: CGFloat) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        let line = ctLine(text, font: font, tracking: tracking)
        return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)) - tracking
    }

    /// Küçülme adımları: `from`'dan başlayıp her adımda `factor` ile çarpılarak (eski döngülerle aynı değerler)
    static func steps(from start: CGFloat, factor: CGFloat, while ok: (CGFloat) -> Bool) -> [CGFloat] {
        var out: [CGFloat] = []
        var v = start
        while ok(v) && out.count < 200 { out.append(v); v *= factor }
        return out.isEmpty ? [start] : out
    }

    /// Sığan ilk adım: ilk birkaç adım tek tek (kısa metinde eski sonucun aynısı), sonrası ikili arama.
    /// En çok ~12 deneme; hiçbiri sığmazsa nil
    static func firstFit(_ n: Int, linear: Int = 6, _ fits: (Int) -> Bool) -> Int? {
        guard n > 0 else { return nil }
        let head = min(n, linear)
        for i in 0..<head where fits(i) { return i }
        guard n > head, fits(n - 1) else { return nil }
        var lo = head, hi = n - 1   // lo sığmıyor sayılır, hi sığıyor
        lo -= 1
        while hi - lo > 1 {
            let mid = (lo + hi) / 2
            if fits(mid) { hi = mid } else { lo = mid }
        }
        return hi
    }

    /// Kurulum süresi sınırlı kalsın diye bölünmeden uzun kelimenin üst sınırı (harf)
    static let longWord = 24

    /// Açgözlü satır bölme (elle girilen satır sonları korunur). Satıra sığmayan çok uzun kelime
    /// (24 harften uzun) harf harf bölünür
    static func wrap(_ text: String, maxWidth: CGFloat, measure: (String) -> CGFloat) -> [String] {
        var out: [String] = []
        for para in text.components(separatedBy: "\n") {
            var words: [String] = []
            for w in para.split(separator: " ") {
                if w.count > longWord, measure(String(w)) > maxWidth {
                    words += split(Array(w), maxWidth: maxWidth, measure: measure)
                } else {
                    words.append(String(w))
                }
            }
            guard !words.isEmpty else { continue }
            var cur = words[0]
            for w in words.dropFirst() {
                let cand = cur + " " + w
                if measure(cand) <= maxWidth { cur = cand } else { out.append(cur); cur = w }
            }
            out.append(cur)
        }
        return out
    }

    /// Uzun kelimeyi satıra sığan parçalara böl: parça boyu ortalama harf genişliğinden tahmin edilir,
    /// birkaç ölçümle düzeltilir
    private static func split(_ chars: [Character], maxWidth: CGFloat, measure: (String) -> CGFloat) -> [String] {
        var out: [String] = []
        let avg = max(0.01, measure(String(chars)) / CGFloat(chars.count))
        var i = 0
        while i < chars.count {
            let left = chars.count - i
            var n = min(left, max(1, Int(maxWidth / avg)))
            func w(_ k: Int) -> CGFloat { measure(String(chars[i..<(i + k)])) }
            if w(n) > maxWidth {
                while n > 1 && w(n) > maxWidth { n -= max(1, n / 12) }
            } else {
                while n < left && w(n + 1) <= maxWidth { n += 1 }
            }
            out.append(String(chars[i..<(i + n)]))
            i += n
        }
        return out
    }

    /// Metni sığdır: önce tek satırda biraz küçülerek, sonra satırlara bölerek, yine sığmazsa küçülterek.
    /// Satırlar dengelenir (son satırda tek kelime kalmasın)
    static func fit(_ text: String, size: CGFloat, tracking em: CGFloat, maxWidth: CGFloat, maxLines: Int,
                    balance: Bool, font mk: (CGFloat) -> CTFont) -> [TitleLine] {
        guard !text.isEmpty, maxWidth > 1 else { return [] }
        var scale: CGFloat = 1
        var font = mk(size)
        var lines: [String] = []
        func attempt(_ limit: Int) -> Bool {
            font = mk(size * scale)
            let tr = em * size * scale
            let f = font
            lines = wrap(text, maxWidth: maxWidth) { measure($0, font: f, tracking: tr) }
            let widest = lines.map { measure($0, font: f, tracking: tr) }.max() ?? 0
            return lines.count <= limit && widest <= maxWidth + 0.5
        }
        let hardBreaks = text.components(separatedBy: "\n").count
        var done = false
        // Tek satıra (ya da elle bölünmüş satırlara) %80'e kadar küçülerek sığıyorsa öyle kalsın
        let single = steps(from: 1, factor: 0.95) { $0 >= 0.8 }
        if let k = firstFit(single.count, { scale = single[$0]; return attempt(max(1, hardBreaks)) }) {
            scale = single[k]; done = attempt(max(1, hardBreaks))
        }
        if !done {
            let multi = steps(from: 1, factor: 0.94) { $0 > 0.08 }
            if let k = firstFit(multi.count, { scale = multi[$0]; return attempt(max(1, maxLines)) }) {
                scale = multi[k]; done = attempt(max(1, maxLines))
            } else {
                scale = multi[multi.count - 1]; _ = attempt(max(1, maxLines))
            }
        }
        let tr = em * size * scale
        if done && balance && lines.count > 1 && hardBreaks == 1 {
            let n = lines.count
            let f = font
            var lo = maxWidth * 0.3, hi = maxWidth
            var best = lines
            for _ in 0..<14 {
                let mid = (lo + hi) / 2
                let l = wrap(text, maxWidth: mid) { measure($0, font: f, tracking: tr) }
                let widest = l.map { measure($0, font: f, tracking: tr) }.max() ?? 0
                if l.count <= n && widest <= mid + 0.5 { hi = mid; best = l } else { lo = mid }
            }
            lines = best
        }
        return lines.map { TitleLine($0, font: font, tracking: tr) }
    }
}

// MARK: - Çizim yardımcıları

enum TitleDraw {
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    /// Bir dikdörtgene CG ile çiz, CIImage olarak (tam piksel kenarlı, yerel koordinatta)
    static func sprite(_ rect: CGRect, _ draw: (CGContext) -> Void) -> CIImage {
        let r = rect.integral
        let w = Int(r.width), h = Int(r.height)
        guard w > 0, h > 0, w < 16384, h < 16384,
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .empty() }
        ctx.translateBy(x: -r.minX, y: -r.minY)
        ctx.setShouldAntialias(true)
        draw(ctx)
        guard let img = ctx.makeImage() else { return .empty() }
        return CIImage(cgImage: img).transformed(by: CGAffineTransform(translationX: r.minX, y: r.minY))
    }

    /// Yolu doldur (isteğe bağlı altında kontur)
    static func pathSprite(_ path: CGPath, fill: CGColor?, stroke: CGFloat = 0, strokeColor: CGColor? = nil) -> CIImage {
        guard !path.isEmpty else { return .empty() }
        let pad = stroke + 2
        return sprite(path.boundingBoxOfPath.insetBy(dx: -pad, dy: -pad)) { ctx in
            if stroke > 0, let sc = strokeColor {
                ctx.addPath(path)
                ctx.setLineWidth(stroke)
                ctx.setLineJoin(.round)
                ctx.setLineCap(.round)
                ctx.setStrokeColor(sc)
                ctx.strokePath()
            }
            if let f = fill {
                ctx.addPath(path)
                ctx.setFillColor(f)
                ctx.fillPath()
            }
        }
    }

    static func moved(_ p: CGPath, _ x: CGFloat, _ y: CGFloat) -> CGPath {
        var t = CGAffineTransform(translationX: x, y: y)
        return p.copy(using: &t) ?? p
    }

    /// Düz renk dikdörtgen (CI üreteci; sprite gerekmez)
    static func rect(_ r: CGRect, _ c: BrollRGBA, alpha: CGFloat = 1) -> CIImage {
        guard r.width > 0, r.height > 0 else { return .empty() }
        let col = CIColor(red: c.r, green: c.g, blue: c.b, alpha: c.a * Double(clamp01(alpha)), colorSpace: space) ?? CIColor(red: c.r, green: c.g, blue: c.b)
        return CIImage(color: col).cropped(to: r)
    }

    static func color(_ c: BrollRGBA, alpha: CGFloat) -> CGColor {
        CGColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: c.a * Double(alpha))
    }
}

extension CIImage {
    func moved(_ dx: CGFloat, _ dy: CGFloat) -> CIImage {
        dx == 0 && dy == 0 ? self : transformed(by: CGAffineTransform(translationX: dx, y: dy))
    }
    func scaled(_ s: CGFloat, about c: CGPoint) -> CIImage {
        if abs(s - 1) < 0.0005 { return self }
        if s <= 0.001 { return .empty() }
        return transformed(by: CGAffineTransform(translationX: c.x, y: c.y).scaledBy(x: s, y: s).translatedBy(x: -c.x, y: -c.y))
    }
    func rotated(_ a: CGFloat, about c: CGPoint) -> CIImage {
        if abs(a) < 0.0001 { return self }
        return transformed(by: CGAffineTransform(translationX: c.x, y: c.y).rotated(by: a).translatedBy(x: -c.x, y: -c.y))
    }
    func faded(_ k: CGFloat) -> CIImage {
        if k >= 0.999 { return self }
        if k <= 0.001 { return .empty() }
        return applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: k)])
    }
    /// Aynı şekil, tek renk (gölge, parıltı)
    func tinted(_ c: BrollRGBA, _ alpha: CGFloat) -> CIImage {
        if alpha <= 0.001 { return .empty() }
        let z = CIVector(x: 0, y: 0, z: 0, w: 0)
        return applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": z, "inputGVector": z, "inputBVector": z,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: alpha * CGFloat(c.a)),
            "inputBiasVector": CIVector(x: c.r, y: c.g, z: c.b, w: 0),
        ])
    }
    func blurred(_ sigma: CGFloat) -> CIImage {
        sigma < 0.3 ? self : applyingGaussianBlur(sigma: Double(sigma))
    }
    func over(_ below: CIImage) -> CIImage { composited(over: below) }
    /// Okunurluk için yumuşak koyu gölge
    func shadow(_ sigma: CGFloat, _ alpha: CGFloat, dy: CGFloat = 0) -> CIImage {
        tinted(.black, alpha).blurred(sigma).moved(0, -dy)
    }
}

/// Yazının arkasında yumuşak, kenarsız koyu bir bulut (her görüntünün üstünde okunurluk)
func titleScrim(_ r: CGRect, sigma: CGFloat, alpha: CGFloat) -> CIImage {
    guard !r.isNull, !r.isEmpty else { return .empty() }
    return TitleDraw.rect(r, .black, alpha: alpha).blurred(sigma)
}

/// Üst üste koy (ilk en altta)
func titleStack(_ layers: [CIImage]) -> CIImage {
    layers.reduce(CIImage.empty()) { $1.over($0) }
}

// MARK: - 1. Büyük başlık

final class BigTitleDesign: TitleDesign {
    private struct Line { let sprite: CIImage; let mask: CGRect }
    private var lines: [Line] = []
    private(set) var bounds: CGRect = .null
    private let u: CGFloat

    init(_ e: TitleEnv) {
        u = e.u
        let spec = TitleFontSpec(family: "Avenir Next Condensed", weight: 0.56, condensed: true)
        let texts = (0..<3).map { e.main($0).replacingOccurrences(of: "\n", with: " ") }.filter { !$0.isEmpty }
        guard !texts.isEmpty else { return }
        let em = e.tracking(-0.005)
        let base = 0.2 * e.u * e.s
        let maxW = e.W * 0.86, maxH = e.H * 0.84
        // Ortak boyut: önce her alan tek satırda (%75'e kadar küçülerek), sığmazsa alanlar satırlara bölünür;
        // blok yüksekliği tuvalin %84'ünü geçmez
        var rows: [(String, Int)] = []
        var size = base
        func layout(_ wrapAll: Bool) -> Bool {
            let f = e.font(spec, size)
            let tr = em * size
            rows = []
            for (i, t) in texts.enumerated() {
                let parts = wrapAll ? TitleText.wrap(t, maxWidth: maxW) { TitleText.measure($0, font: f, tracking: tr) } : [t]
                rows += parts.map { ($0, i) }
            }
            let widest = rows.map { TitleText.measure($0.0, font: f, tracking: tr) }.max() ?? 0
            let cap = CTFontGetCapHeight(f)
            let total = cap + CGFloat(rows.count - 1) * (cap + 0.3 * size) + 0.5 * size
            return widest <= maxW + 0.5 && total <= maxH
        }
        var ok = false
        let one = TitleText.steps(from: base, factor: 0.95) { $0 >= base * 0.75 }
        if let k = TitleText.firstFit(one.count, { size = one[$0]; return layout(false) }) {
            size = one[k]; ok = layout(false)
        }
        if !ok {
            let many = TitleText.steps(from: base, factor: 0.94) { $0 > base * 0.08 }
            let k = TitleText.firstFit(many.count, { size = many[$0]; return layout(true) }) ?? many.count - 1
            size = many[k]; _ = layout(true)
        }
        let font = e.font(spec, size)
        let cap = CTFontGetCapHeight(font)
        let pitch = cap + 0.3 * size
        let total = cap + CGFloat(rows.count - 1) * pitch
        for (i, row) in rows.enumerated() {
            let l = TitleLine(row.0, font: font, tracking: em * size)
            let y = total / 2 - cap - CGFloat(i) * pitch
            let x = -l.width / 2
            let col = row.1 == 1 ? e.accent : e.color
            let sprite = TitleDraw.pathSprite(TitleDraw.moved(l.path, x, y), fill: col)
            let mask = CGRect(x: x - 0.15 * size, y: y - 0.27 * size, width: l.width + 0.3 * size, height: cap + 0.55 * size)
            lines.append(Line(sprite: sprite, mask: mask))
            bounds = bounds.union(mask)
        }
    }

    func timing(_ d: Double) -> (inT: Double, outT: Double) { (0.95, 0.55) }

    func frame(_ c: TitleClock) -> CIImage {
        var out = CIImage.empty()
        for (i, l) in lines.enumerated() {
            let st = lines.count > 1 ? min(0.14, 0.38 / CGFloat(lines.count - 1)) : 0
            let a = CGFloat(i) * st
            let pin = c.inP(a, a + 0.62)
            let b = CGFloat(i) * st * 0.7
            let pout = c.outP(b, b + 0.7)
            guard pin > 0, pout < 1 else { continue }
            let h = l.mask.height
            let dy = -h * (1 - Ease.outQuart(pin)) + h * Ease.inCubic(pout)
            out = l.sprite.moved(0, dy).cropped(to: l.mask).over(out)
        }
        return out.over(out.shadow(0.003 * u, 0.35, dy: 0.002 * u)).over(out.shadow(0.02 * u, 0.55, dy: 0.004 * u))
    }
}

// MARK: - 2. Yığın

final class StackDesign: TitleDesign {
    private var outline = CIImage.empty()
    private var filled = CIImage.empty()
    private var period: CGFloat = 1
    private var rows = 0
    private var rowH: CGFloat = 0
    private var bandH: CGFloat = 0
    private let W: CGFloat, u: CGFloat
    private let accent: BrollRGBA
    private(set) var bounds: CGRect = .null

    init(_ e: TitleEnv) {
        W = e.W; u = e.u
        accent = e.title.accent
        let word = e.main(0).replacingOccurrences(of: "\n", with: " ")
        guard !word.isEmpty else { return }
        let spec = TitleFontSpec(family: "Futura", weight: 0.62, condensed: true)
        rowH = 0.11 * e.u * e.s
        var n = Int((e.H * 0.6) / rowH)
        n = min(9, max(3, n))
        if n % 2 == 0 { n -= 1 }
        rows = n
        let probe = e.font(spec, 100)
        let capRatio = CTFontGetCapHeight(probe) / 100
        let size = rowH * 0.7 / max(0.3, capRatio)
        let font = e.font(spec, size)
        let line = TitleLine(word, font: font, tracking: e.tracking(0.02) * size)
        let cap = line.cap
        let gap = 0.5 * size
        period = max(line.width + gap, 0.2 * e.u)
        let copies = Int(ceil(e.W / period)) + 3
        let base = -cap / 2
        let dotR = max(2, 0.07 * size)
        let strip = CGMutablePath()
        let dots = CGMutablePath()
        for k in 0..<copies {
            let x = CGFloat(k) * period
            strip.addPath(TitleDraw.moved(line.path, x, base))
            dots.addEllipse(in: CGRect(x: x + line.width + gap / 2 - dotR, y: -dotR, width: 2 * dotR, height: 2 * dotR))
        }
        let sw = max(1.5, 0.03 * size)
        let rect = strip.boundingBoxOfPath.union(dots.boundingBoxOfPath).insetBy(dx: -sw - 2, dy: -sw - 2)
        let col = e.color
        outline = TitleDraw.sprite(rect) { ctx in
            ctx.addPath(strip)
            ctx.setLineWidth(sw)
            ctx.setLineJoin(.round)
            ctx.setStrokeColor(col)
            ctx.strokePath()
            ctx.addPath(dots)
            ctx.setFillColor(col)
            ctx.fillPath()
        }
        filled = TitleDraw.sprite(rect) { ctx in
            ctx.addPath(strip)
            ctx.addPath(dots)
            ctx.setFillColor(col)
            ctx.fillPath()
        }
        bandH = CGFloat(n) * rowH + 0.3 * rowH
        bounds = CGRect(x: -e.W / 2, y: -bandH / 2, width: e.W, height: bandH)
    }

    func timing(_ d: Double) -> (inT: Double, outT: Double) { (0.8, 0.55) }

    func frame(_ c: TitleClock) -> CIImage {
        guard rows > 0 else { return .empty() }
        let vis = Ease.outCubic(c.inP(0, 0.55)) * (1 - Ease.inCubic(c.outP(0.2, 1)))
        guard vis > 0.001 else { return .empty() }
        let band = CGRect(x: -W / 2, y: -bandH / 2 * vis, width: W, height: bandH * vis)
        var layer = TitleDraw.rect(band, accent)
        let speed = 0.055 * u
        let mid = rows / 2
        for j in 0..<rows {
            let y = (CGFloat(rows - 1) / 2 - CGFloat(j)) * rowH
            let dir: CGFloat = j % 2 == 0 ? -1 : 1
            let delay = CGFloat(abs(j - mid)) * 0.07
            let p = c.inP(0.1 + delay, 0.65 + delay)
            guard p > 0 else { continue }
            let extra = (1 - Ease.outCubic(p)) * 0.35 * W * dir
            var x = dir * speed * c.t + CGFloat(j) * 0.37 * period + extra
            x = x.truncatingRemainder(dividingBy: period)
            if x < 0 { x += period }
            let sx = (-W / 2 - period + x).rounded()
            let img = (j == mid ? filled : outline).moved(sx, y.rounded()).faded(min(1, p * 1.6))
            layer = img.over(layer)
        }
        return layer.cropped(to: band)
    }
}

// MARK: - 3. Alt bant

final class LowerThirdDesign: TitleDesign {
    private var name = CIImage.empty(), role = CIImage.empty()
    private var panel: CGRect = .zero
    private var barW: CGFloat = 0
    private var textW: CGFloat = 0
    private let accent: BrollRGBA
    private(set) var bounds: CGRect = .null

    init(_ e: TitleEnv) {
        accent = e.title.accent
        let nameSpec = TitleFontSpec(family: "Avenir Next", weight: 0.3)
        let roleSpec = TitleFontSpec(family: "Avenir Next", weight: 0.23)
        barW = max(3, (0.0075 * e.u).rounded())
        let padX = 0.03 * e.u, padY = 0.026 * e.u
        let maxW = (e.landscape ? 0.5 * e.W : 0.76 * e.W) - barW - 2 * padX
        let names = e.fit(e.main(0), nameSpec, size: 0.075 * e.u * e.s, tracking: e.tracking(0), maxWidth: maxW, maxLines: 2)
        let roles = e.label(e.caps(1), roleSpec, size: 0.032 * e.u * e.s, tracking: e.tracking(0.14), maxWidth: maxW, maxLines: 2)
        guard !names.isEmpty || !roles.isEmpty else { return }
        // Görev, adın inen harflerinin (g, y, ğ) altından başlar
        let gap = (names.last?.size ?? 0) * 0.32 + 0.006 * e.u
        textW = max(names.map(\.width).max() ?? 0, roles.map(\.width).max() ?? 0)
        // Yukarıdan aşağı: ad satırları, boşluk, görev satırları (büyük harf yüksekliğiyle)
        var y: CGFloat = 0
        var items: [(TitleLine, CGFloat, Bool)] = []
        for (i, l) in names.enumerated() {
            y -= i == 0 ? l.cap : l.size * 1.16
            items.append((l, y, true))
        }
        for (i, l) in roles.enumerated() {
            y -= i == 0 ? (names.isEmpty ? l.cap : gap + l.cap) : l.size * 1.5
            items.append((l, y, false))
        }
        let h = -y
        let x0 = barW + padX
        let namePath = CGMutablePath(), rolePath = CGMutablePath()
        for (l, ly, isName) in items {
            (isName ? namePath : rolePath).addPath(TitleDraw.moved(l.path, x0, ly + h / 2))
        }
        name = TitleDraw.pathSprite(namePath, fill: e.color)
        role = TitleDraw.pathSprite(rolePath, fill: TitleDraw.color(e.title.color, alpha: 0.82))
        panel = CGRect(x: barW, y: -h / 2 - padY, width: textW + 2 * padX, height: h + 2 * padY)
        bounds = CGRect(x: 0, y: panel.minY, width: panel.maxX, height: panel.height)
    }

    func timing(_ d: Double) -> (inT: Double, outT: Double) { (0.95, 0.6) }

    func frame(_ c: TitleClock) -> CIImage {
        guard !bounds.isNull else { return .empty() }
        let bar = Ease.outCubic(c.inP(0, 0.35)) * (1 - Ease.inCubic(c.outP(0.55, 1)))
        guard bar > 0 else { return .empty() }
        let pw = Ease.outCubic(c.inP(0.2, 0.65)) * (1 - Ease.inOutCubic(c.outP(0.3, 0.85)))
        let pn = Ease.outQuart(c.inP(0.35, 0.85)), on = Ease.inCubic(c.outP(0, 0.5))
        let pr = Ease.outQuart(c.inP(0.5, 1)), or = Ease.inCubic(c.outP(0.05, 0.55))
        let barRect = CGRect(x: 0, y: panel.minY, width: barW, height: panel.height * bar)
        let open = CGRect(x: panel.minX, y: panel.minY, width: panel.width * pw, height: panel.height)
        let travel = panel.width
        let n = name.moved(-travel * (1 - pn) - travel * on, 0).cropped(to: open)
        let r = role.moved(-travel * (1 - pr) - travel * or, 0).cropped(to: open)
        let back = TitleDraw.rect(open, BrollRGBA(r: 0.05, g: 0.05, b: 0.07), alpha: 0.62)
        let soft = back.shadow(0.012 * panel.height + 4, 0.25)
        return titleStack([soft, back, n, r, TitleDraw.rect(barRect, accent)])
    }
}

// MARK: - 4. Daktilo

final class TypewriterDesign: TitleDesign {
    private struct Line { let sprite: CIImage; let x: CGFloat; let y: CGFloat; let stops: [CGFloat]; let first: Int; let cap: CGFloat }
    private var lines: [Line] = []
    private var total = 0
    private var size: CGFloat = 0
    private var pitch: CGFloat = 0
    private let accent: BrollRGBA
    private(set) var bounds: CGRect = .null

    init(_ e: TitleEnv) {
        accent = e.title.accent
        let spec = TitleFontSpec(family: "Menlo", weight: 0)
        let maxW = e.landscape ? 0.76 * e.W : 0.86 * e.W
        let ls = e.fit(e.main(0), spec, size: 0.062 * e.u * e.s, tracking: e.tracking(0), maxWidth: maxW, maxLines: 5, balance: false)
        guard let f = ls.first else { return }
        size = f.size
        pitch = size * 1.6
        let blockW = ls.map(\.width).max() ?? 0
        let x0 = -blockW / 2
        let n = ls.count
        var count = 0
        for (i, l) in ls.enumerated() {
            let y = (CGFloat(n - 1) / 2 - CGFloat(i)) * pitch - l.cap / 2
            lines.append(Line(sprite: TitleDraw.pathSprite(TitleDraw.moved(l.path, x0, y), fill: e.color),
                              x: x0, y: y, stops: l.stops, first: count, cap: l.cap))
            count += l.charCount
        }
        total = count
        let padX = 0.4 * size
        let top = lines[0].y + lines[0].cap + (pitch - lines[0].cap) / 2
        let bottom = lines[n - 1].y - (pitch - lines[n - 1].cap) / 2
        bounds = CGRect(x: x0 - padX, y: bottom, width: blockW + 2 * padX + 0.3 * size, height: top - bottom)
    }

    func timing(_ d: Double) -> (inT: Double, outT: Double) {
        (min(2.8, max(0.5, Double(total) * 0.045)), 0.5)
    }

    func frame(_ c: TitleClock) -> CIImage {
        guard total > 0 else { return .empty() }
        let pin = c.inP(0, 1), pout = c.outP(0, 1)
        guard pout < 1 else { return .empty() }
        let k = Int((CGFloat(total) * min(pin, 1 - pout)).rounded(.down))
        let typing = pin < 1 || pout > 0
        let padX = 0.4 * size
        var boxes = CIImage.empty(), text = CIImage.empty()
        var cursor: CGPoint?
        for (i, l) in lines.enumerated() {
            let n = l.stops.count - 1
            let vis = min(n, max(0, k - l.first))
            let current = (k >= l.first && k < l.first + n) || (i == lines.count - 1 && k >= l.first + n) || (k == 0 && i == 0)
            guard vis > 0 || current else { continue }
            let right = l.stops[vis]
            if current { cursor = CGPoint(x: l.x + right, y: l.y) }
            let half = (pitch - l.cap) / 2
            let boxR = CGRect(x: l.x - padX, y: l.y - half, width: right + 2 * padX + (current ? 0.25 * size : 0), height: pitch)
            boxes = TitleDraw.rect(boxR, BrollRGBA(r: 0.04, g: 0.04, b: 0.05), alpha: 0.66).over(boxes)
            if vis > 0 {
                text = l.sprite.cropped(to: CGRect(x: l.x - size, y: l.y - pitch, width: right + size, height: 3 * pitch)).over(text)
            }
        }
        var layers = [boxes, text]
        if let p = cursor {
            let blink = typing || (c.hold).truncatingRemainder(dividingBy: 1.0) < 0.55
            if blink {
                let r = CGRect(x: p.x + 0.06 * size, y: p.y - 0.14 * size, width: max(2, 0.12 * size), height: size * 0.92)
                layers.append(TitleDraw.rect(r, accent))
            }
        }
        return titleStack(layers)
    }
}

// MARK: - 5. Kelime kelime

final class WordByWordDesign: TitleDesign {
    private struct Word { let normal: CIImage; let lit: CIImage; let center: CGPoint }
    private var words: [Word] = []
    private let u: CGFloat
    private(set) var bounds: CGRect = .null

    init(_ e: TitleEnv) {
        u = e.u
        let spec = TitleFontSpec(family: "Avenir Next", weight: 0.56)
        let maxW = e.landscape ? 0.74 * e.W : 0.86 * e.W
        let ls = e.fit(e.main(0), spec, size: 0.068 * e.u * e.s, tracking: e.tracking(0.005), maxWidth: maxW, maxLines: e.landscape ? 3 : (e.portrait ? 5 : 4))
        guard let f = ls.first else { return }
        let pitch = f.size * 1.18
        let stroke = max(3, 0.15 * f.size)
        let ink = CGColor(srgbRed: 0.02, green: 0.02, blue: 0.03, alpha: 0.9)
        let n = ls.count
        for (i, l) in ls.enumerated() {
            let y = (CGFloat(n - 1) / 2 - CGFloat(i)) * pitch - l.cap / 2
            let x = -l.width / 2
            for w in 0..<l.wordCount {
                let p = TitleDraw.moved(l.wordPath(w), x, y)
                guard !p.isEmpty else { continue }
                let b = p.boundingBoxOfPath
                words.append(Word(normal: TitleDraw.pathSprite(p, fill: e.color, stroke: stroke, strokeColor: ink),
                                  lit: TitleDraw.pathSprite(p, fill: e.accent, stroke: stroke, strokeColor: ink),
                                  center: CGPoint(x: b.midX, y: y + l.cap / 2)))
                bounds = bounds.union(b.insetBy(dx: -stroke, dy: -stroke))
            }
        }
    }

    func timing(_ d: Double) -> (inT: Double, outT: Double) { (min(2.5, 0.3 * Double(max(1, words.count))), 0.4) }

    func frame(_ c: TitleClock) -> CIImage {
        guard !words.isEmpty else { return .empty() }
        // Kelimeler giriş ve bekleme boyunca sırayla gelir (en çok 0,34 sn arayla)
        let span = max(0.1, c.d - c.outT - 0.35)
        let step = min(0.34, span * 0.8 / CGFloat(words.count))
        let current = min(words.count - 1, max(0, Int(((c.t - 0.04) / step).rounded(.down))))
        let o = c.outP(0, 1)
        guard o < 1 else { return .empty() }
        var layer = CIImage.empty()
        for (i, w) in words.enumerated() {
            let ti = 0.04 + CGFloat(i) * step
            guard c.t >= ti else { break }
            let p = clamp01((c.t - ti) / 0.22)
            // Kısa öğede kelimeler üst üste biner: büyüme payı yalnız aralık yeterliyse
            let scale = step < 0.12 ? 0.8 + 0.2 * Ease.outCubic(p) : 0.7 + 0.3 * Ease.outBack(p, 1.7)
            let img = (i == current ? w.lit : w.normal).scaled(scale, about: w.center).faded(min(1, p * 3))
            layer = img.over(layer)
        }
        let out = layer.over(layer.shadow(0.012 * u, 0.35, dy: 0.004 * u))
        return out.moved(0, 0.025 * u * Ease.inCubic(o)).faded(1 - Ease.inOutCubic(o))
    }
}

// MARK: - 6. Zarif

final class ElegantDesign: TitleDesign {
    private struct Glyph { let sprite: CIImage; let k: CGFloat; let sub: Bool }
    private var glyphs: [Glyph] = []
    private var titleSize: CGFloat = 0, subSize: CGFloat = 0
    private var maxExtra: CGFloat = 0, maxExtraSub: CGFloat = 0
    private var hairY: CGFloat = 0, hairW: CGFloat = 0
    private let u: CGFloat
    private let accent: BrollRGBA
    private(set) var bounds: CGRect = .null

    init(_ e: TitleEnv) {
        u = e.u
        accent = e.title.accent
        let tSpec = TitleFontSpec(family: "Didot", weight: 0)
        let sSpec = TitleFontSpec(family: "Avenir Next", weight: 0.23)
        let maxW = e.landscape ? 0.78 * e.W : 0.86 * e.W
        let titles = e.fit(e.main(0), tSpec, size: 0.145 * e.u * e.s, tracking: e.tracking(0.1), maxWidth: maxW, maxLines: 2)
        let subs = e.label(e.caps(1), sSpec, size: 0.03 * e.u * e.s, tracking: e.tracking(0.42), maxWidth: maxW, maxLines: 2)
        guard !titles.isEmpty || !subs.isEmpty else { return }
        titleSize = titles.first?.size ?? 0
        subSize = subs.first?.size ?? 0
        // Yukarıdan aşağı yerleşim
        var y: CGFloat = 0
        var placed: [(TitleLine, CGFloat, Bool)] = []
        for (i, l) in titles.enumerated() {
            y -= i == 0 ? l.cap : l.size * 1.12
            placed.append((l, y, false))
        }
        if !titles.isEmpty && !subs.isEmpty {
            y -= 0.04 * e.u
            hairY = y
            y -= 0.04 * e.u
        }
        for (i, l) in subs.enumerated() {
            y -= l.cap + (i == 0 ? 0 : l.size * 0.9)
            placed.append((l, y, true))
        }
        let h = -y
        var widest: CGFloat = 0
        for (l, ly, sub) in placed {
            let yy = ly + h / 2
            let x = -l.width / 2
            let n = CGFloat(max(1, l.charCount - 1))
            widest = max(widest, l.width)
            for g in l.glyphs {
                let p = TitleDraw.moved(g.path, x, yy)
                glyphs.append(Glyph(sprite: TitleDraw.pathSprite(p, fill: e.color), k: CGFloat(g.char) - n / 2, sub: sub))
            }
            bounds = bounds.union(CGRect(x: x, y: yy - 0.3 * l.size, width: l.width, height: l.cap + 0.6 * l.size))
        }
        hairY += h / 2
        hairW = min(0.22 * e.u, max(0.08 * e.u, (titles.map(\.width).max() ?? 0) * 0.35))
        // Açılırken harf aralığı genişten oturur; tuvalden taşmayacak kadar
        let tChars = CGFloat(max(1, (titles.map(\.charCount).max() ?? 1) - 1))
        let tW = titles.map(\.width).max() ?? 0
        maxExtra = min(0.45 * titleSize, max(0, (e.W * 0.95 - tW) / tChars))
        let sChars = CGFloat(max(1, (subs.map(\.charCount).max() ?? 1) - 1))
        let sW = subs.map(\.width).max() ?? 0
        maxExtraSub = min(0.6 * subSize, max(0, (e.W * 0.95 - sW) / sChars))
        _ = widest
    }

    func timing(_ d: Double) -> (inT: Double, outT: Double) { (1.4, 0.8) }

    func frame(_ c: TitleClock) -> CIImage {
        guard !glyphs.isEmpty else { return .empty() }
        let o = c.outP(0, 1)
        guard o < 1 else { return .empty() }
        let settle = 1 - Ease.outCubic(c.inP(0, 1))
        let widen = Ease.inCubic(o) * 0.35
        let ext = maxExtra * (settle + widen), extSub = maxExtraSub * (1 - Ease.outCubic(c.inP(0.3, 1)) + widen)
        let aT = Ease.inOutCubic(c.inP(0, 0.75)), aS = Ease.inOutCubic(c.inP(0.35, 1))
        var title = CIImage.empty(), sub = CIImage.empty()
        for g in glyphs {
            if g.sub { sub = g.sprite.moved(g.k * extSub, 0).over(sub) } else { title = g.sprite.moved(g.k * ext, 0).over(title) }
        }
        var layer = title.faded(aT).over(sub.faded(aS))
        if hairW > 0 {
            let w = hairW * Ease.outCubic(c.inP(0.3, 0.9))
            let th = max(1, (0.002 * u).rounded())
            layer = TitleDraw.rect(CGRect(x: -w / 2, y: hairY - th / 2, width: w, height: th), accent, alpha: 0.95).over(layer)
        }
        let a = max(aT, aS)
        let scrim = titleScrim(bounds.insetBy(dx: 0.03 * u, dy: 0.01 * u), sigma: 0.07 * u, alpha: 0.5 * a)
        let soft = layer.shadow(0.02 * u, 0.5).over(layer.shadow(0.003 * u, 0.45, dy: 0.002 * u))
        return layer.over(soft).over(scrim).faded(1 - Ease.inOutCubic(o))
    }
}

// MARK: - 7. Çerçeve

final class FrameDesign: TitleDesign {
    private var words: [(sprite: CIImage, mask: CGRect)] = []
    private var labels = CIImage.empty()
    private var marks = CIImage.empty()
    private var fw: CGFloat = 0, fh: CGFloat = 0, th: CGFloat = 0
    private let u: CGFloat
    private let color: BrollRGBA
    private(set) var bounds: CGRect = .null

    init(_ e: TitleEnv) {
        u = e.u
        color = e.title.color
        let k = min(1.3, max(0.7, e.s))
        fw = min(e.W * 0.94, e.W * (e.landscape ? 0.56 : 0.8) * k).rounded()
        fh = min(e.H * 0.94, e.H * (e.landscape ? 0.52 : (e.portrait ? 0.42 : 0.58)) * k).rounded()
        th = max(1.5, (0.0028 * e.u).rounded())
        let bigSpec = TitleFontSpec(family: "Futura", weight: 0.23)
        let labSpec = TitleFontSpec(family: "Avenir Next", weight: 0.3)
        let probe = e.font(bigSpec, 100)
        let capRatio = CTFontGetCapHeight(probe) / 100
        let bigSize = min(0.44 * fh / capRatio, 0.34 * e.u) * e.s / k
        let inset = 0.035 * e.u
        let labSize = 0.026 * e.u * min(1.4, e.s)
        // Orta yazı köşe etiketlerine değmesin
        let availH = fh - 2 * (inset + 1.6 * labSize + 0.02 * e.u)
        var ws = e.fit(e.main(0), bigSpec, size: bigSize, tracking: e.tracking(0.06), maxWidth: fw * 0.8, maxLines: 2)
        if let f = ws.first {
            let total = f.cap + CGFloat(ws.count - 1) * (f.cap + 0.3 * f.size) + 0.5 * f.size
            if total > availH {
                ws = e.fit(e.main(0), bigSpec, size: f.size * availH / total, tracking: e.tracking(0.06), maxWidth: fw * 0.8, maxLines: 2)
            }
        }
        if let f = ws.first {
            let pitch = f.cap + 0.3 * f.size
            let n = ws.count
            let total = f.cap + CGFloat(n - 1) * pitch
            for (i, l) in ws.enumerated() {
                let y = total / 2 - l.cap - CGFloat(i) * pitch
                let x = -l.width / 2
                words.append((TitleDraw.pathSprite(TitleDraw.moved(l.path, x, y), fill: e.color),
                              CGRect(x: x - 0.1 * l.size, y: y - 0.28 * l.size, width: l.width + 0.2 * l.size, height: l.cap + 0.56 * l.size)))
            }
        }
        let tl = e.label(e.caps(1), labSpec, size: labSize, tracking: e.tracking(0.24), maxWidth: fw * 0.42, maxLines: 1)
        let br = e.label(e.caps(2), labSpec, size: labSize, tracking: e.tracking(0.24), maxWidth: fw * 0.42, maxLines: 1)
        let lp = CGMutablePath()
        if let l = tl.first { lp.addPath(TitleDraw.moved(l.path, -fw / 2 + inset, fh / 2 - inset - l.cap)) }
        if let l = br.first { lp.addPath(TitleDraw.moved(l.path, fw / 2 - inset - l.width, -fh / 2 + inset)) }
        labels = TitleDraw.pathSprite(lp, fill: TitleDraw.color(e.title.color, alpha: 0.9))
        // Boş köşelerde küçük artı işaretleri (vurgu rengi)
        let arm = 0.012 * e.u
        let mp = CGMutablePath()
        for c in [CGPoint(x: fw / 2 - inset - arm, y: fh / 2 - inset - arm), CGPoint(x: -fw / 2 + inset + arm, y: -fh / 2 + inset + arm)] {
            mp.addRect(CGRect(x: c.x - arm, y: c.y - th / 2, width: 2 * arm, height: th))
            mp.addRect(CGRect(x: c.x - th / 2, y: c.y - arm, width: th, height: 2 * arm))
        }
        marks = TitleDraw.pathSprite(mp, fill: e.accent)
        bounds = CGRect(x: -fw / 2, y: -fh / 2, width: fw, height: fh)
    }

    func timing(_ d: Double) -> (inT: Double, outT: Double) { (1.1, 0.6) }

    func frame(_ c: TitleClock) -> CIImage {
        guard fw > 0 else { return .empty() }
        let o = c.outP(0, 1)
        guard o < 1 else { return .empty() }
        let pf = Ease.inOutCubic(c.inP(0, 0.6)) * (1 - Ease.inCubic(c.outP(0.25, 1)))
        let L = pf * (fw + fh)
        let top = min(L, fw), side = max(0, L - fw)
        var lines: [CIImage] = [
            TitleDraw.rect(CGRect(x: -fw / 2, y: fh / 2 - th, width: top, height: th), color),
            TitleDraw.rect(CGRect(x: fw / 2 - top, y: -fh / 2, width: top, height: th), color),
        ]
        if side > 0 {
            lines.append(TitleDraw.rect(CGRect(x: fw / 2 - th, y: fh / 2 - side, width: th, height: side), color))
            lines.append(TitleDraw.rect(CGRect(x: -fw / 2, y: -fh / 2, width: th, height: side), color))
        }
        let inner = CGRect(x: -fw / 2, y: -fh / 2, width: fw, height: fh)
        let fill = TitleDraw.rect(inner, .black, alpha: 0.3 * c.inP(0.2, 0.7) * (1 - c.outP(0, 0.8)))
        var word = CIImage.empty()
        for (i, w) in words.enumerated() {
            let a = 0.3 + CGFloat(i) * 0.1
            let p = c.inP(a, min(1, a + 0.55))
            guard p > 0 else { continue }
            word = w.sprite.moved(0, -w.mask.height * (1 - Ease.outQuart(p))).cropped(to: w.mask).over(word)
        }
        let wo = 1 - Ease.inCubic(c.outP(0, 0.6))
        word = word.faded(wo)
        let lp = c.inP(0.6, 1)
        let lab = labels.moved(0, -0.01 * u * (1 - Ease.outCubic(lp))).faded(lp * wo)
        let mk = marks.faded(c.inP(0.5, 0.9) * wo)
        let shade = word.over(lab).shadow(0.01 * u, 0.45)
        return titleStack([fill] + lines + [shade, word, lab, mk])
    }
}

// MARK: - 8. Neon

final class NeonDesign: TitleDesign {
    private var tubes: [CIImage] = [], cores: [CIImage] = [], dead: [CIImage] = []
    private let u: CGFloat
    private(set) var bounds: CGRect = .null

    init(_ e: TitleEnv) {
        u = e.u
        let spec = TitleFontSpec(family: "Futura", weight: 0.23)
        let maxW = e.landscape ? 0.76 * e.W : 0.84 * e.W
        let ls = e.fit(e.main(0), spec, size: 0.13 * e.u * e.s, tracking: e.tracking(0.05), maxWidth: maxW, maxLines: 2)
        guard let f = ls.first else { return }
        let pitch = f.size * 1.22
        let tubeW = max(2, 0.065 * f.size), coreW = max(1, 0.024 * f.size)
        let n = ls.count
        for (i, l) in ls.enumerated() {
            let y = (CGFloat(n - 1) / 2 - CGFloat(i)) * pitch - l.cap / 2
            let p = TitleDraw.moved(l.path, -l.width / 2, y)
            tubes.append(TitleDraw.pathSprite(p, fill: nil, stroke: tubeW, strokeColor: e.accent))
            cores.append(TitleDraw.pathSprite(p, fill: nil, stroke: coreW, strokeColor: e.color))
            dead.append(TitleDraw.pathSprite(p, fill: nil, stroke: tubeW, strokeColor: CGColor(srgbRed: 0.55, green: 0.55, blue: 0.6, alpha: 0.4)))
            bounds = bounds.union(p.boundingBoxOfPath.insetBy(dx: -tubeW, dy: -tubeW))
        }
    }

    func timing(_ d: Double) -> (inT: Double, outT: Double) { (0.9, 0.45) }

    private static let onPattern: [CGFloat] = [0, 0, 0.85, 0, 0, 0.5, 1, 0, 0, 1, 0.35, 1, 1, 1]
    private static let offPattern: [CGFloat] = [1, 0.4, 1, 0, 0.7, 0, 0, 0.25, 0, 0]
    private static let blip: [CGFloat] = [1, 0.15, 1, 0.05, 0.6, 1]

    func frame(_ c: TitleClock) -> CIImage {
        guard !tubes.isEmpty else { return .empty() }
        let pin = c.inP(0, 1), pout = c.outP(0, 1)
        guard pout < 1 else { return .empty() }
        var lit: CGFloat = 1
        if pin < 1 { lit = Self.onPattern[min(Self.onPattern.count - 1, Int(pin * CGFloat(Self.onPattern.count)))] }
        if pout > 0 { lit = min(lit, Self.offPattern[min(Self.offPattern.count - 1, Int(pout * CGFloat(Self.offPattern.count)))]) }
        let deadA = min(1, c.t / max(0.05, 0.2 * c.inT)) * (1 - pout)
        // Tabela arkasında yumuşak koyu bulut: parlak görüntüde de okunsun
        var layers: [CIImage] = [titleScrim(bounds.insetBy(dx: 0.03 * u, dy: 0.01 * u), sigma: 0.06 * u, alpha: 0.6 * max(deadA, lit))]
        for i in tubes.indices {
            var l = lit
            // Bekleme sırasında son satır bir kez kısa titrer
            let tb = c.t - c.inT - (c.d - c.inT - c.outT) * 0.55
            if pin >= 1 && pout == 0 && i == tubes.count - 1 && tb >= 0 {
                let f = Int(tb * 30)
                if f < Self.blip.count { l = min(l, Self.blip[f]) }
            }
            let tube = tubes[i]
            layers.append(tube.shadow(0.01 * u, 0.85 * max(l, deadA * 0.6)))
            layers.append(dead[i].faded(deadA))
            if l > 0 {
                layers.append(tube.blurred(0.03 * u).faded(0.7 * l))
                layers.append(tube.blurred(0.008 * u).faded(0.9 * l))
                layers.append(tube.faded(l))
                layers.append(cores[i].faded(l))
            }
        }
        return titleStack(layers)
    }
}

// MARK: - 9. Parazit

final class GlitchDesign: TitleDesign {
    private var main = CIImage.empty(), sub = CIImage.empty()
    private var mainRect: CGRect = .null
    private let u: CGFloat
    private let accent: BrollRGBA, comp: BrollRGBA
    private(set) var bounds: CGRect = .null

    init(_ e: TitleEnv) {
        u = e.u
        let a = e.title.accent
        accent = a
        comp = BrollRGBA(r: 1 - a.r, g: 1 - a.g, b: 1 - a.b)
        let mSpec = TitleFontSpec(family: "Helvetica Neue", weight: 0.62, condensed: true)
        let sSpec = TitleFontSpec(family: "Menlo", weight: 0)
        let maxW = e.landscape ? 0.84 * e.W : 0.88 * e.W
        let ms = e.fit(e.main(0), mSpec, size: 0.17 * e.u * e.s, tracking: e.tracking(0.01), maxWidth: maxW, maxLines: 2)
        let ss = e.label(e.caps(1), sSpec, size: 0.034 * e.u * e.s, tracking: e.tracking(0.26), maxWidth: 0.7 * e.W, maxLines: 1)
        guard !ms.isEmpty || !ss.isEmpty else { return }
        var y: CGFloat = 0
        let mp = CGMutablePath()
        for (i, l) in ms.enumerated() {
            y -= i == 0 ? l.cap : l.cap + 0.24 * l.size
            mp.addPath(TitleDraw.moved(l.path, -l.width / 2, y))
        }
        var subRect: CGRect = .null
        var subPath: CGPath?
        var sq: CGRect = .null
        if let l = ss.first {
            let padX = 0.6 * l.size, padY = 0.5 * l.size
            let sqS = l.cap
            let w = sqS + 0.7 * l.size + l.width
            y -= (ms.isEmpty ? 0 : 0.05 * e.u) + padY + l.cap
            let x = -w / 2
            sq = CGRect(x: x, y: y, width: sqS, height: sqS)
            subPath = TitleDraw.moved(l.path, x + sqS + 0.7 * l.size, y)
            subRect = CGRect(x: x - padX, y: y - padY, width: w + 2 * padX, height: l.cap + 2 * padY)
            y -= padY
        }
        let h = -y
        let mpc = TitleDraw.moved(mp, 0, h / 2)
        main = TitleDraw.pathSprite(mpc, fill: e.color)
        mainRect = mpc.isEmpty ? .null : mpc.boundingBoxOfPath
        if let sp = subPath {
            let r = subRect.offsetBy(dx: 0, dy: h / 2), q = sq.offsetBy(dx: 0, dy: h / 2)
            let p = TitleDraw.moved(sp, 0, h / 2)
            let col = e.color, acc = e.accent
            sub = TitleDraw.sprite(r) { ctx in
                ctx.setFillColor(CGColor(srgbRed: 0.03, green: 0.03, blue: 0.04, alpha: 0.82))
                ctx.fill(r)
                ctx.setFillColor(acc)
                ctx.fill(q)
                ctx.addPath(p)
                ctx.setFillColor(col)
                ctx.fillPath()
            }
            bounds = bounds.union(r)
        }
        if !mainRect.isNull { bounds = bounds.union(mainRect.insetBy(dx: -0.02 * e.u, dy: -0.01 * e.u)) }
    }

    func timing(_ d: Double) -> (inT: Double, outT: Double) { (0.7, 0.5) }

    func frame(_ c: TitleClock) -> CIImage {
        guard !bounds.isNull else { return .empty() }
        let pin = c.inP(0, 1), pout = c.outP(0, 1)
        guard pin > 0, pout < 1 else { return .empty() }
        let f = c.frameIndex
        var g = max(1 - Ease.outCubic(pin), Ease.inCubic(pout))
        if pin >= 1 && pout == 0 {
            let cyc = c.hold.truncatingRemainder(dividingBy: 1.9)
            if c.hold > 0.6 && cyc < 0.1 { g = 0.4 }
        }
        var layers: [CIImage] = []
        if !mainRect.isNull {
            let dx = 0.003 * u + 0.035 * u * g
            let j = (titleNoise(f, 3) - 0.5) * 0.01 * u * g
            let red = main.tinted(accent, 0.9).moved(-dx, j)
            let cyan = main.tinted(comp, 0.9).moved(dx * (0.6 + 0.8 * titleNoise(f, 5)), -j)
            var m = main.over(cyan.over(red))
            if g > 0.05 {
                let k = 7
                let bh = mainRect.height / CGFloat(k)
                var sliced = CIImage.empty()
                for s in 0..<k {
                    let band = CGRect(x: mainRect.minX - 0.2 * u, y: mainRect.minY + CGFloat(s) * bh, width: mainRect.width + 0.4 * u, height: bh)
                    let off = titleNoise(s, f) > 0.45 ? (titleNoise(f, s + 11) - 0.5) * 0.16 * u * g : 0
                    sliced = m.cropped(to: band).moved(off.rounded(), 0).over(sliced)
                }
                m = sliced
            }
            // Giriş ve çıkışta bazı kareler boş kalır
            let hide = g > 0.3 && titleNoise(f, 17) < g * 0.35
            if !hide {
                layers.append(main.shadow(0.02 * u, 0.5))
                layers.append(main.shadow(0.003 * u, 0.4, dy: 0.002 * u))
                layers.append(m)
            }
        }
        let sp = c.inP(0.3, 0.8) * (1 - c.outP(0, 0.7))
        if sp > 0 {
            let off = g > 0.1 ? (titleNoise(f, 29) - 0.5) * 0.03 * u * g : 0
            layers.append(sub.moved(off.rounded(), 0).faded(sp))
        }
        return titleStack(layers)
    }
}

// MARK: - 10. Çıkartma

final class StickerDesign: TitleDesign {
    private struct Piece { let sprite: CIImage; let center: CGPoint }
    private var pieces: [Piece] = []
    private let u: CGFloat
    private(set) var bounds: CGRect = .null

    init(_ e: TitleEnv) {
        u = e.u
        let spec = TitleFontSpec(family: "Arial Rounded MT Bold", weight: 0.4)
        let border = max(3, 0.011 * e.u)
        let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        let maxW = e.landscape ? 0.56 * e.W : 0.74 * e.W

        /// Yuvarlak köşeli etiket: beyaz kesim payı, zemin, yazı; kendi merkezinde döndürülmüş
        func pill(_ ls: [TitleLine], fill: CGColor, ink: CGColor, angle: CGFloat, at c: CGPoint) -> (CIImage, CGRect)? {
            guard let f = ls.first else { return nil }
            let pitch = f.size * 1.12
            let tw = ls.map(\.width).max() ?? 0
            let th = f.cap + CGFloat(ls.count - 1) * pitch
            let padX = 0.5 * f.size, padY = 0.42 * f.size
            let w = tw + 2 * padX, h = th + 2 * padY
            let r = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
            let rad = min(h / 2, 0.62 * f.size)
            let text = CGMutablePath()
            for (i, l) in ls.enumerated() {
                text.addPath(TitleDraw.moved(l.path, -l.width / 2, th / 2 - l.cap - CGFloat(i) * pitch))
            }
            var tf = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: angle)
            let shape = CGPath(roundedRect: r, cornerWidth: rad, cornerHeight: rad, transform: &tf)
            let outer = CGPath(roundedRect: r.insetBy(dx: -border, dy: -border), cornerWidth: rad + border, cornerHeight: rad + border, transform: &tf)
            let tp = text.copy(using: &tf) ?? text
            let box = outer.boundingBoxOfPath.insetBy(dx: -2, dy: -2)
            let img = TitleDraw.sprite(box) { ctx in
                ctx.addPath(outer); ctx.setFillColor(white); ctx.fillPath()
                ctx.addPath(shape); ctx.setFillColor(fill); ctx.fillPath()
                ctx.addPath(tp); ctx.setFillColor(ink); ctx.fillPath()
            }
            return (img, outer.boundingBoxOfPath)
        }

        let mainLines = e.fit(e.main(0), spec, size: 0.1 * e.u * e.s, tracking: e.tracking(0), maxWidth: maxW, maxLines: 2)
        guard let main = pill(mainLines, fill: e.accent, ink: e.color, angle: -0.05, at: .zero) else { return }
        pieces.append(Piece(sprite: main.0, center: .zero))
        bounds = main.1
        let mr = main.1
        let smallLines = e.label(e.main(1), spec, size: 0.048 * e.u * e.s, tracking: e.tracking(0.02), maxWidth: maxW * 0.6, maxLines: 1)
        if let probe = pill(smallLines, fill: e.color, ink: e.accent, angle: 0, at: .zero) {
            let w = probe.1.width, h = probe.1.height
            let c = CGPoint(x: max(mr.maxX - 0.3 * w, mr.minX + 0.45 * mr.width + w / 2), y: mr.maxY + 0.05 * h)
            if let small = pill(smallLines, fill: e.color, ink: e.accent, angle: 0.12, at: c) {
                pieces.append(Piece(sprite: small.0, center: c))
                bounds = bounds.union(small.1)
            }
        }
        // Yıldız: sol alt köşede
        let R = 0.06 * e.u * min(1.6, e.s)
        let sc = CGPoint(x: mr.minX + R * 0.55, y: mr.minY + R * 0.2)
        let star = CGMutablePath()
        for i in 0..<10 {
            let a = CGFloat(i) * .pi / 5 + .pi / 2 + 0.25
            let r = i % 2 == 0 ? R : R * 0.46
            let p = CGPoint(x: sc.x + cos(a) * r, y: sc.y + sin(a) * r)
            if i == 0 { star.move(to: p) } else { star.addLine(to: p) }
        }
        star.closeSubpath()
        let acc = e.accent
        let starImg = TitleDraw.sprite(star.boundingBoxOfPath.insetBy(dx: -border - 2, dy: -border - 2)) { ctx in
            ctx.addPath(star); ctx.setLineWidth(2 * border); ctx.setLineJoin(.round); ctx.setStrokeColor(white); ctx.strokePath()
            ctx.addPath(star); ctx.setFillColor(acc); ctx.fillPath()
        }
        pieces.append(Piece(sprite: starImg, center: sc))
        bounds = bounds.union(star.boundingBoxOfPath.insetBy(dx: -border, dy: -border))
    }

    func timing(_ d: Double) -> (inT: Double, outT: Double) { (0.75, 0.4) }

    func frame(_ c: TitleClock) -> CIImage {
        guard !pieces.isEmpty else { return .empty() }
        let ins: [(CGFloat, CGFloat)] = [(0, 0.6), (0.25, 0.85), (0.4, 1)]
        let outs: [(CGFloat, CGFloat)] = [(0.35, 1), (0.15, 0.8), (0, 0.6)]
        var layers: [CIImage] = []
        for (i, p) in pieces.enumerated() {
            let pi = c.inP(ins[i].0, ins[i].1), po = c.outP(outs[i].0, outs[i].1)
            guard pi > 0, po < 1 else { continue }
            let s = Ease.outBack(pi, 2.0) * (1 - Ease.inCubic(po))
            var img = p.sprite.scaled(s, about: p.center)
            if i == 2 { img = img.rotated(0.08 * sin(c.t * 2 * .pi / 3), about: p.center) }
            img = img.faded(min(1, pi * 4))
            layers.append(img)
        }
        let all = titleStack(layers)
        return all.over(all.shadow(0.01 * u, 0.35, dy: 0.007 * u))
    }
}

// MARK: - 11. Alıntı

final class QuoteDesign: TitleDesign {
    private var mark = CIImage.empty()
    private var markCenter: CGPoint = .zero
    private var lines: [CIImage] = []
    private var author = CIImage.empty()
    private var rule: CGRect = .zero
    private let u: CGFloat
    private let accent: BrollRGBA
    private(set) var bounds: CGRect = .null

    init(_ e: TitleEnv) {
        u = e.u
        accent = e.title.accent
        let tSpec = TitleFontSpec(family: "Baskerville", weight: 0, italic: true)
        let aSpec = TitleFontSpec(family: "Avenir Next", weight: 0.3)
        let mSpec = TitleFontSpec(family: "Georgia", weight: 0.4)
        let maxW = e.landscape ? 0.66 * e.W : 0.84 * e.W
        let ts = e.fit(e.main(0), tSpec, size: 0.088 * e.u * e.s, tracking: e.tracking(0), maxWidth: maxW, maxLines: 6)
        let ruleW = 0.05 * e.u, ruleGap = 0.016 * e.u
        let au = e.label(e.caps(1), aSpec, size: 0.028 * e.u * e.s, tracking: e.tracking(0.22), maxWidth: maxW - ruleW - ruleGap, maxLines: 1)
        guard !ts.isEmpty || !au.isEmpty else { return }
        let size = ts.first?.size ?? 0.088 * e.u * e.s
        let pitch = size * 1.32
        let authorRowW = (au.first.map { $0.width + ruleW + ruleGap }) ?? 0
        let blockW = max(ts.map(\.width).max() ?? 0, authorRowW)
        let x0 = -blockW / 2
        // Tırnak işareti: ilk satırın üstünde, solda
        let mFont = e.font(mSpec, size * 3.6)
        let mLine = TitleLine("\u{201C}", font: mFont, tracking: 0)
        let mb = mLine.path.boundingBoxOfPath
        var y: CGFloat = 0
        var mPath: CGPath?
        if !mb.isNull && !mb.isEmpty && !ts.isEmpty {
            mPath = TitleDraw.moved(mLine.path, x0 - mb.minX - 0.04 * size, -mb.maxY)
            y -= mb.height + 0.3 * size
        }
        var placed: [(TitleLine, CGFloat)] = []
        for (i, l) in ts.enumerated() {
            y -= i == 0 ? l.cap : pitch
            placed.append((l, y))
        }
        var aY: CGFloat = 0
        if let a = au.first {
            y -= (ts.isEmpty ? 0 : 0.055 * e.u) + a.cap
            aY = y
        }
        let h = -y
        let dy = h / 2
        for (l, ly) in placed {
            let p = TitleDraw.moved(l.path, x0, ly + dy)
            lines.append(TitleDraw.pathSprite(p, fill: e.color))
            bounds = bounds.union(CGRect(x: x0, y: ly + dy - 0.3 * l.size, width: l.width, height: l.cap + 0.6 * l.size))
        }
        if let mp = mPath {
            let p = TitleDraw.moved(mp, 0, dy)
            mark = TitleDraw.pathSprite(p, fill: e.accent)
            markCenter = CGPoint(x: p.boundingBoxOfPath.midX, y: p.boundingBoxOfPath.midY)
            bounds = bounds.union(p.boundingBoxOfPath)
        }
        if let a = au.first {
            let ay = aY + dy
            let th = max(1.5, (0.003 * e.u).rounded())
            rule = CGRect(x: x0, y: ay + a.cap / 2 - th / 2, width: ruleW, height: th)
            author = TitleDraw.pathSprite(TitleDraw.moved(a.path, x0 + ruleW + ruleGap, ay), fill: TitleDraw.color(e.title.color, alpha: 0.85))
            bounds = bounds.union(CGRect(x: x0, y: ay - 0.3 * a.size, width: authorRowW, height: a.cap + 0.6 * a.size))
        }
    }

    func timing(_ d: Double) -> (inT: Double, outT: Double) { (1.2, 0.6) }

    func frame(_ c: TitleClock) -> CIImage {
        guard !bounds.isNull else { return .empty() }
        let o = c.outP(0, 1)
        guard o < 1 else { return .empty() }
        var layers: [CIImage] = []
        let pm = c.inP(0, 0.45)
        if pm > 0 { layers.append(mark.scaled(0.7 + 0.3 * Ease.outBack(pm), about: markCenter).faded(min(1, pm * 2))) }
        let n = CGFloat(max(1, lines.count))
        for (i, l) in lines.enumerated() {
            let a = 0.15 + 0.35 * CGFloat(i) / n
            let p = c.inP(a, a + 0.45)
            guard p > 0 else { continue }
            layers.append(l.moved(0, -0.022 * u * (1 - Ease.outCubic(p))).faded(Ease.inOutCubic(p)))
        }
        let pa = c.inP(0.6, 1)
        if pa > 0 {
            let r = CGRect(x: rule.minX, y: rule.minY, width: rule.width * Ease.outCubic(pa), height: rule.height)
            layers.append(TitleDraw.rect(r, accent))
            layers.append(author.moved(-0.02 * u * (1 - Ease.outCubic(pa)), 0).faded(pa))
        }
        let all = titleStack(layers)
        let scrim = titleScrim(bounds.insetBy(dx: 0.03 * u, dy: 0.01 * u), sigma: 0.07 * u, alpha: 0.5 * c.inP(0, 0.5))
        return all.over(all.shadow(0.006 * u, 0.5, dy: 0.002 * u)).over(scrim).moved(0, 0.012 * u * Ease.inCubic(o)).faded(1 - Ease.inOutCubic(o))
    }
}

// MARK: - 12. Yer ve tarih

final class PlaceDesign: TitleDesign {
    private var place = CIImage.empty(), date = CIImage.empty(), dot = CIImage.empty(), ring = CIImage.empty()
    private var dotC: CGPoint = .zero
    private var ringR: CGFloat = 0
    private var line: CGRect = .zero
    private var placeMask: CGRect = .zero, dateMask: CGRect = .zero
    private let u: CGFloat
    private let color: BrollRGBA
    private(set) var bounds: CGRect = .null

    init(_ e: TitleEnv) {
        u = e.u
        color = e.title.color
        let pSpec = TitleFontSpec(family: "Avenir Next", weight: 0.3)
        let dSpec = TitleFontSpec(family: "Avenir Next", weight: 0.23)
        let r = max(3, 0.014 * e.u * min(1.5, e.s))
        let x0 = 2 * r + 0.02 * e.u
        let maxW = (e.landscape ? 0.6 * e.W : 0.84 * e.W) - x0
        let ps = e.fit(e.main(0), pSpec, size: 0.07 * e.u * e.s, tracking: e.tracking(0.14), maxWidth: maxW, maxLines: 2)
        let ds = e.label(e.caps(1), dSpec, size: 0.03 * e.u * e.s, tracking: e.tracking(0.3), maxWidth: maxW, maxLines: 1)
        guard !ps.isEmpty || !ds.isEmpty else { return }
        let th = max(1.5, (0.0024 * e.u).rounded())
        var y: CGFloat = 0
        var placed: [(TitleLine, CGFloat)] = []
        for (i, l) in ps.enumerated() {
            y -= i == 0 ? l.cap : l.size * 1.15
            placed.append((l, y))
        }
        let firstCapMid = (ps.first.map { -$0.cap / 2 }) ?? 0
        let placeBottom = y
        y -= ps.isEmpty ? 0 : 0.022 * e.u
        let lineY = y
        y -= th
        var dY: CGFloat = 0
        if let d = ds.first {
            y -= 0.022 * e.u + d.cap
            dY = y
        }
        let h = -y
        let dy = h / 2
        let pp = CGMutablePath()
        for (l, ly) in placed { pp.addPath(TitleDraw.moved(l.path, x0, ly + dy)) }
        place = TitleDraw.pathSprite(pp, fill: e.color)
        let textW = max(ps.map(\.width).max() ?? 0, ds.map(\.width).max() ?? 0)
        line = CGRect(x: x0, y: lineY + dy - th, width: textW, height: th)
        placeMask = CGRect(x: x0 - 0.02 * e.u, y: line.maxY + 1, width: textW + 0.04 * e.u, height: dy - line.maxY + 0.04 * e.u)
        if let d = ds.first {
            date = TitleDraw.pathSprite(TitleDraw.moved(d.path, x0, dY + dy), fill: TitleDraw.color(e.title.color, alpha: 0.85))
            dateMask = CGRect(x: x0 - 0.02 * e.u, y: -dy - 0.03 * e.u, width: textW + 0.04 * e.u, height: line.minY + dy + 0.03 * e.u - 1)
        }
        dotC = CGPoint(x: r, y: ps.isEmpty ? line.midY : firstCapMid + dy)
        let acc = e.accent
        let dc = dotC
        dot = TitleDraw.sprite(CGRect(x: dc.x - r - 2, y: dc.y - r - 2, width: 2 * r + 4, height: 2 * r + 4)) { ctx in
            ctx.setFillColor(acc)
            ctx.fillEllipse(in: CGRect(x: dc.x - r, y: dc.y - r, width: 2 * r, height: 2 * r))
        }
        ringR = 3 * r
        let rr = ringR, rw = max(1.5, 0.3 * r)
        ring = TitleDraw.sprite(CGRect(x: dc.x - rr - rw, y: dc.y - rr - rw, width: 2 * (rr + rw), height: 2 * (rr + rw))) { ctx in
            ctx.setStrokeColor(acc)
            ctx.setLineWidth(rw)
            ctx.strokeEllipse(in: CGRect(x: dc.x - rr + rw / 2, y: dc.y - rr + rw / 2, width: 2 * rr - rw, height: 2 * rr - rw))
        }
        _ = placeBottom
        bounds = CGRect(x: 0, y: -dy, width: x0 + textW, height: h).union(CGRect(x: dc.x - rr, y: dc.y - rr, width: 2 * rr, height: 2 * rr))
    }

    func timing(_ d: Double) -> (inT: Double, outT: Double) { (1.0, 0.6) }

    func frame(_ c: TitleClock) -> CIImage {
        guard !bounds.isNull else { return .empty() }
        let pd = c.inP(0, 0.35), od = c.outP(0.5, 1)
        guard pd > 0, od < 1 else { return .empty() }
        var layers: [CIImage] = []
        let lw = Ease.inOutCubic(c.inP(0.15, 0.6)) * (1 - Ease.inCubic(c.outP(0.2, 0.9)))
        layers.append(TitleDraw.rect(CGRect(x: line.minX, y: line.minY, width: line.width * lw, height: line.height), color, alpha: 0.9))
        let pp = c.inP(0.3, 0.8), op = c.outP(0, 0.6)
        if pp > 0 && op < 1 {
            let off = -placeMask.height * (1 - Ease.outQuart(pp)) - placeMask.height * Ease.inCubic(op)
            layers.append(place.moved(0, off).cropped(to: placeMask))
        }
        let pdt = c.inP(0.45, 1), odt = c.outP(0, 0.55)
        if pdt > 0 && odt < 1 {
            let off = dateMask.height * (1 - Ease.outQuart(pdt)) + dateMask.height * Ease.inCubic(odt)
            layers.append(date.moved(0, off).cropped(to: dateMask))
        }
        let text = titleStack(layers)
        let scrim = titleScrim(bounds.insetBy(dx: 0.02 * u, dy: 0), sigma: 0.045 * u, alpha: 0.45 * c.inP(0.15, 0.6) * (1 - c.outP(0.2, 1)))
        var out = text.over(text.shadow(0.003 * u, 0.4, dy: 0.002 * u)).over(text.shadow(0.012 * u, 0.5, dy: 0.002 * u)).over(scrim)
        // Nabız gibi atan halka (bekleme boyunca)
        if pd >= 1 {
            let ph = (c.t - c.inT * 0.4).truncatingRemainder(dividingBy: 1.8) / 1.8
            if ph >= 0 {
                let rg = ring.scaled(0.35 + 0.65 * Ease.outCubic(ph), about: dotC).faded((1 - ph) * 0.8 * (1 - od))
                out = rg.over(out)
            }
        }
        let dotImg = dot.scaled(Ease.outBack(pd, 2.2) * (1 - Ease.inCubic(od)), about: dotC)
        return dotImg.over(dotImg.shadow(0.006 * u, 0.4)).over(out)
    }
}

// MARK: - 13. Kayan yazı

final class TickerDesign: TitleDesign {
    private var strip = CIImage.empty()
    private var label = CIImage.empty()
    private var period: CGFloat = 1
    private var bh: CGFloat = 0
    private var textLeft: CGFloat = 0
    private var lead: CGFloat = 0
    private let W: CGFloat, u: CGFloat
    private let accent: BrollRGBA
    private(set) var bounds: CGRect = .null

    init(_ e: TitleEnv) {
        W = e.W; u = e.u
        accent = e.title.accent
        let tSpec = TitleFontSpec(family: "Avenir Next Condensed", weight: 0.3, condensed: true)
        let lSpec = TitleFontSpec(family: "Avenir Next Condensed", weight: 0.56, condensed: true)
        bh = max(24, (0.085 * e.u * e.s).rounded())
        let probe = e.font(tSpec, 100)
        let size = 0.36 * bh / (CTFontGetCapHeight(probe) / 100)
        let text = e.main(0).replacingOccurrences(of: "\n", with: " ")
        let lab = e.caps(1).replacingOccurrences(of: "\n", with: " ")
        guard !text.isEmpty || !lab.isEmpty else { return }
        let inset = max(0.04 * e.W, 0.03 * e.u)
        textLeft = -e.W / 2
        if !lab.isEmpty {
            let lf = e.font(lSpec, size)
            var ll = TitleLine(lab, font: lf, tracking: e.tracking(0.1) * size)
            if ll.width > 0.3 * e.W { ll = TitleLine(lab, font: e.font(lSpec, size * 0.3 * e.W / ll.width), tracking: e.tracking(0.1) * size * 0.3 * e.W / ll.width) }
            let right = -e.W / 2 + inset + ll.width + 0.45 * size
            let slant = 0.35 * bh
            let poly = CGMutablePath()
            poly.move(to: CGPoint(x: -e.W / 2, y: -bh / 2))
            poly.addLine(to: CGPoint(x: right, y: -bh / 2))
            poly.addLine(to: CGPoint(x: right + slant, y: bh / 2))
            poly.addLine(to: CGPoint(x: -e.W / 2, y: bh / 2))
            poly.closeSubpath()
            let tp = TitleDraw.moved(ll.path, -e.W / 2 + inset, -ll.cap / 2)
            let acc = e.accent, col = e.color
            label = TitleDraw.sprite(poly.boundingBoxOfPath) { ctx in
                ctx.addPath(poly); ctx.setFillColor(acc); ctx.fillPath()
                ctx.addPath(tp); ctx.setFillColor(col); ctx.fillPath()
            }
            textLeft = right + slant
        } else {
            textLeft = -e.W / 2 + inset - 0.3 * size
        }
        if !text.isEmpty {
            let font = e.font(tSpec, size)
            let tl = TitleLine(text, font: font, tracking: e.tracking(0.02) * size)
            let gap = 0.9 * size
            lead = 0.6 * size
            period = max(tl.width + 2 * gap, 0.1 * e.W)
            let copies = Int(ceil(e.W / period)) + 3
            let dotR = max(2, 0.09 * size)
            let tp = CGMutablePath(), dp = CGMutablePath()
            for k in 0..<copies {
                let x = CGFloat(k) * period
                tp.addPath(TitleDraw.moved(tl.path, x, -tl.cap / 2))
                dp.addEllipse(in: CGRect(x: x + tl.width + gap - dotR, y: -dotR, width: 2 * dotR, height: 2 * dotR))
            }
            let col = e.color, acc = e.accent
            strip = TitleDraw.sprite(CGRect(x: 0, y: -bh / 2, width: CGFloat(copies) * period, height: bh)) { ctx in
                ctx.addPath(tp); ctx.setFillColor(col); ctx.fillPath()
                ctx.addPath(dp); ctx.setFillColor(acc); ctx.fillPath()
            }
        }
        let lineH = max(2, (0.004 * e.u).rounded())
        bounds = CGRect(x: -e.W / 2, y: -bh / 2, width: e.W, height: bh + lineH)
    }

    func timing(_ d: Double) -> (inT: Double, outT: Double) { (0.6, 0.45) }

    func frame(_ c: TitleClock) -> CIImage {
        guard !bounds.isNull else { return .empty() }
        let pin = Ease.inOutCubic(c.inP(0, 0.7)), pout = Ease.inCubic(c.outP(0, 1))
        let left = -W / 2 + W * pout, right = -W / 2 + W * pin
        guard right > left else { return .empty() }
        let vis = CGRect(x: left, y: bounds.minY - 1, width: right - left, height: bounds.height + 2)
        let lineH = bounds.height - bh
        let band = TitleDraw.rect(CGRect(x: -W / 2, y: -bh / 2, width: W, height: bh), BrollRGBA(r: 0.04, g: 0.04, b: 0.05), alpha: 0.74)
        let top = TitleDraw.rect(CGRect(x: -W / 2, y: bh / 2, width: W, height: lineH), accent)
        // Metin sağdan sola akar; ilk karede etiketin hemen sağından başlar
        let v = 0.14 * u
        var x = (lead - v * c.t).truncatingRemainder(dividingBy: period)
        if x < 0 { x += period }
        let sx = (textLeft + x - period).rounded()
        let textArea = CGRect(x: textLeft, y: -bh / 2, width: W / 2 - textLeft, height: bh)
        let moving = strip.moved(sx, 0).cropped(to: textArea)
        let lp = c.inP(0.35, 0.85)
        let lab = label.moved(-0.04 * u * (1 - Ease.outCubic(lp)), 0)
        let all = titleStack([band, top, moving, lab]).cropped(to: vis)
        return all.over(band.cropped(to: vis).shadow(0.012 * u, 0.3))
    }
}

// MARK: - 14. Fosforlu

final class HighlightDesign: TitleDesign {
    private struct Line { let marker: CIImage; let text: CIImage; let x0: CGFloat; let x1: CGFloat }
    private var lines: [Line] = []
    private let u: CGFloat
    private(set) var bounds: CGRect = .null

    init(_ e: TitleEnv) {
        u = e.u
        let spec = TitleFontSpec(family: "Rockwell", weight: 0.4)
        let maxW = e.landscape ? 0.72 * e.W : 0.82 * e.W
        let ls = e.fit(e.main(0), spec, size: 0.072 * e.u * e.s, tracking: e.tracking(0), maxWidth: maxW, maxLines: 3)
        guard let f = ls.first else { return }
        let pitch = f.size * 1.36
        let n = ls.count
        for (i, l) in ls.enumerated() {
            let y = (CGFloat(n - 1) / 2 - CGFloat(i)) * pitch - l.cap / 2
            let x = -l.width / 2
            let ext = 0.24 * l.size
            let x0 = x - ext, x1 = x + l.width + ext
            let y0 = y - 0.24 * l.size, y1 = y + l.cap + 0.22 * l.size
            // Fosforlu kalem izi: hafif eğik, uçları düzensiz
            let j = { (k: Int) in (titleNoise(i, k) - 0.5) * 0.12 * l.size }
            let poly = CGMutablePath()
            poly.move(to: CGPoint(x: x0 + j(1), y: y0 + j(2) * 0.3))
            poly.addLine(to: CGPoint(x: x1 + j(3), y: y0 + 0.04 * l.size))
            poly.addLine(to: CGPoint(x: x1 - 0.05 * l.size + j(4), y: (y0 + y1) / 2))
            poly.addLine(to: CGPoint(x: x1 + j(5), y: y1 + 0.03 * l.size))
            poly.addLine(to: CGPoint(x: x0 + j(6), y: y1 - 0.02 * l.size))
            poly.addLine(to: CGPoint(x: x0 + 0.05 * l.size + j(7), y: (y0 + y1) / 2))
            poly.closeSubpath()
            let marker = TitleDraw.pathSprite(poly, fill: e.accent)
            let text = TitleDraw.pathSprite(TitleDraw.moved(l.path, x, y), fill: e.color)
            let pb = poly.boundingBoxOfPath
            lines.append(Line(marker: marker, text: text, x0: pb.minX - 1, x1: pb.maxX + 1))
            bounds = bounds.union(pb)
        }
    }

    func timing(_ d: Double) -> (inT: Double, outT: Double) { (0.6 + 0.2 * Double(max(1, lines.count)), 0.5) }

    func frame(_ c: TitleClock) -> CIImage {
        guard !lines.isEmpty else { return .empty() }
        let n = lines.count
        let step: CGFloat = n > 1 ? 0.4 / CGFloat(n - 1) : 0
        var marks = CIImage.empty(), texts = CIImage.empty()
        for (i, l) in lines.enumerated() {
            let a = CGFloat(i) * step
            let p = Ease.inOutCubic(c.inP(a, a + 0.6))
            let o = Ease.inOutCubic(c.outP(a * 0.6, a * 0.6 + 0.76))
            guard p > 0, o < 1 else { continue }
            let w = l.x1 - l.x0
            let r = CGRect(x: l.x0 + w * o, y: bounds.minY - 0.05 * u, width: w * (p - o), height: bounds.height + 0.1 * u)
            guard r.width > 0 else { continue }
            marks = l.marker.cropped(to: r).over(marks)
            texts = l.text.cropped(to: r).over(texts)
        }
        return titleStack([marks.shadow(0.01 * u, 0.3, dy: 0.004 * u), marks, texts])
    }
}
