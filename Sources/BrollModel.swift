import AVFoundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// MARK: - B-roll: model
//
// B-roll projesi, düzenleyicinin sıradan zaman çizelgesidir (MediaSegment listesi); yalnız her parçada `clip`
// (BrollClip) dolu olur: durağan görsel mi, hız (sabit ya da eğri), görselin hareketi (Ken Burns) ve sonraki
// parçaya geçiş. Proje düzeyinde tuval (16:9 / 9:16 / 1:1), klip sesleri, geçiş biçimi (tek tür ya da karışık),
// tempo ve karıştırma tohumu (BrollSettings) durur. Geçişler iki parçayı üst üste bindirir: zaman çizelgesinde
// her parça geçişin yarısı kadar kısa görünür (giriş yarısı + çıkış yarısı), toplam süre = parçalar − geçişler.
// Bütün zamanlar 1/6000 sn ölçeğinde: 30 kare/sn'de bir kare 200, yarım kare 100 birim, toplamlar kesin.

enum BrollSettingsStore {
    static let enabledKey = "files.broll.enabled"
    /// Özellik bayrağı (Özellikler › Dosyalar › B-roll video); varsayılan açık
    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }
}

enum BrollTime {
    static let scale: CMTimeScale = 6000
    static let fps = 30
    static let frame = CMTime(value: 200, timescale: 6000)

    static func t(_ seconds: Double) -> CMTime {
        CMTime(value: CMTimeValue((max(0, seconds) * Double(scale)).rounded()), timescale: scale)
    }
    /// Tam kareye yuvarla
    static func frames(_ seconds: Double) -> CMTime {
        let n = (max(0, seconds) * Double(fps)).rounded()
        return CMTime(value: CMTimeValue(n) * 200, timescale: scale)
    }
    static func convert(_ t: CMTime) -> CMTime { CMTimeConvertScale(t, timescale: scale, method: .roundHalfAwayFromZero) }
    static func half(_ t: CMTime) -> CMTime {
        let c = convert(t)
        return CMTime(value: c.value / 2, timescale: scale)
    }
}

// MARK: Proje ayarları

enum BrollCanvas: String, CaseIterable, Identifiable, Equatable {
    case landscape, portrait, square
    var id: String { rawValue }
    var size: CGSize {
        switch self {
        case .landscape: return CGSize(width: 1920, height: 1080)
        case .portrait: return CGSize(width: 1080, height: 1920)
        case .square: return CGSize(width: 1080, height: 1080)
        }
    }
    var title: String {
        switch self {
        case .landscape: return L("Yatay")
        case .portrait: return L("Dikey")
        case .square: return L("Kare")
        }
    }
    var symbol: String {
        switch self {
        case .landscape: return "rectangle"
        case .portrait: return "rectangle.portrait"
        case .square: return "square"
        }
    }
}

enum BrollPace: String, CaseIterable, Identifiable, Equatable {
    case calm, balanced, fast
    var id: String { rawValue }
    var title: String {
        switch self {
        case .calm: return L("Sakin")
        case .balanced: return L("Dengeli")
        case .fast: return L("Hızlı")
        }
    }
    /// Durağan görselin ekranda kalma süresi (geçişler dahil)
    var stillSeconds: Double {
        switch self {
        case .calm: return 3.4
        case .balanced: return 2.7
        case .fast: return 2.0
        }
    }
    /// Videodan alınan parçanın zaman çizelgesindeki süresi
    var videoSeconds: Double {
        switch self {
        case .calm: return 4.0
        case .balanced: return 3.0
        case .fast: return 2.2
        }
    }
    /// Geçiş sürelerinin çarpanı
    var transitionFactor: Double {
        switch self {
        case .calm: return 1.2
        case .balanced: return 1.0
        case .fast: return 0.8
        }
    }
}

struct BrollSettings: Equatable {
    var canvas: BrollCanvas = .landscape
    /// Kliplerin kendi sesi (varsayılan kapalı)
    var clipAudio = false
    /// nil: karışık
    var style: BrollTransitionKind? = nil
    var pace: BrollPace = .balanced
    var seed: UInt64 = 1
}

// MARK: Geçişler

enum BrollTransitionKind: String, CaseIterable, Identifiable, Equatable {
    case cut, dissolve, burn, seamless, whip, zoom, lightLeak, flash, glitch, spin
    // 4.10.4: sade geçişler (BrollTransitionsLuxe.swift)
    case filmDissolve, dipBlack, focusPull, lumaFade, softWipe, glide, veil, curtain

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cut: return L("Kesme")
        case .dissolve: return L("Çözülme")
        case .burn: return L("Film yanığı")
        case .seamless: return L("Kesintisiz")
        case .whip: return L("Hızlı kaydırma")
        case .zoom: return L("Yakınlaşma")
        case .lightLeak: return L("Işık sızması")
        case .flash: return L("Flaş")
        case .glitch: return L("Glitch")
        case .spin: return L("Dönme")
        case .filmDissolve: return L("Film çözülmesi")
        case .dipBlack: return L("Siyahtan geçiş")
        case .focusPull: return L("Odak geçişi")
        case .lumaFade: return L("Parlaklık geçişi")
        case .softWipe: return L("Yumuşak silme")
        case .glide: return L("Kayarak örtme")
        case .veil: return L("Işık tülü")
        case .curtain: return L("Perde")
        }
    }

    var symbol: String {
        switch self {
        case .cut: return "scissors"
        case .dissolve: return "circle.lefthalf.filled"
        case .burn: return "film"
        case .seamless: return "arrow.right.to.line"
        case .whip: return "wind"
        case .zoom: return "plus.magnifyingglass"
        case .lightLeak: return "sun.max"
        case .flash: return "bolt"
        case .glitch: return "waveform.path"
        case .spin: return "arrow.triangle.2.circlepath"
        case .filmDissolve: return "circle.righthalf.filled"
        case .dipBlack: return "moon.fill"
        case .focusPull: return "camera.aperture"
        case .lumaFade: return "sun.haze"
        case .softWipe: return "rectangle.lefthalf.inset.filled"
        case .glide: return "rectangle.on.rectangle"
        case .veil: return "sparkle"
        case .curtain: return "rectangle.split.2x1"
        }
    }

    /// Önerilen süre (sn)
    var defaultSeconds: Double {
        switch self {
        case .cut: return 0
        case .dissolve: return 0.8
        case .burn: return 1.0
        case .seamless: return 0.7
        case .whip: return 0.45
        case .zoom: return 0.5
        case .lightLeak: return 1.0
        case .flash: return 0.6
        case .glitch: return 0.5
        case .spin: return 0.6
        case .filmDissolve: return 1.2
        case .dipBlack: return 1.0
        case .focusPull: return 0.9
        case .lumaFade: return 1.1
        case .softWipe: return 1.0
        case .glide: return 0.9
        case .veil: return 1.1
        case .curtain: return 0.9
        }
    }

    /// Göze batan, arka arkaya gelmemesi gereken geçişler
    var isStrong: Bool {
        switch self {
        case .burn, .whip, .zoom, .flash, .glitch, .spin, .glide, .curtain: return true
        default: return false
        }
    }

    /// Sade takım: uzun eğriler, ışık patlaması ve titreme yok. "Karışık" yalnız bunlardan seçer
    static let luxe: [BrollTransitionKind] = [.filmDissolve, .focusPull, .lumaFade, .softWipe, .glide, .veil, .curtain, .dipBlack]

    /// Hız eğrisiyle hızlanarak girilmesi yakışan geçişler
    var isEnergetic: Bool {
        switch self {
        case .seamless, .whip, .zoom, .glitch, .spin, .flash: return true
        default: return false
        }
    }

    /// Diyalogdaki ve açılır penceredeki sıra
    static var gallery: [BrollTransitionKind] {
        luxe + [.dissolve, .seamless, .lightLeak, .burn, .zoom, .whip, .flash, .glitch, .spin, .cut]
    }
}

struct BrollTransition: Equatable {
    var kind: BrollTransitionKind
    /// İstenen süre (sn); kısa parçada etkin süre bundan kısa olabilir
    var seconds: Double
    /// Geçiş sesi (otomatik: geçişin türüne göre)
    var sound: BrollSFXChoice = .auto

    static let cut = BrollTransition(kind: .cut, seconds: 0)
    static func standard(_ k: BrollTransitionKind, pace: BrollPace = .balanced) -> BrollTransition {
        BrollTransition(kind: k, seconds: k == .cut ? 0 : (k.defaultSeconds * pace.transitionFactor * 30).rounded() / 30)
    }
}

enum BrollSFXChoice: Equatable { case auto, none, kind(BrollSFXKind) }

// MARK: Hız

enum BrollCurve: String, CaseIterable, Identifiable, Equatable {
    case constant, fastIn, fastOut, fastSlowFast
    var id: String { rawValue }
    var title: String {
        switch self {
        case .constant: return L("Normal")
        case .fastIn: return L("Hızlı giriş")
        case .fastOut: return L("Hızlı çıkış")
        case .fastSlowFast: return L("Hızlı–yavaş–hızlı")
        }
    }

    private static func smooth(_ x: Double) -> Double {
        let c = max(0, min(1, x))
        return c * c * (3 - 2 * c)
    }

    /// Kaynak ilerlemesine (0…1) göre hız
    func speed(at x: Double) -> Double {
        switch self {
        case .constant: return 1
        case .fastIn: return 1 + 2 * (1 - Self.smooth(x / 0.45))
        case .fastOut: return 1 + 2 * Self.smooth((x - 0.55) / 0.45)
        case .fastSlowFast:
            let edge = max(1 - Self.smooth(x / 0.32), Self.smooth((x - 0.68) / 0.32))
            return 0.7 + 2.3 * edge
        }
    }

    /// Kaynak süresi / zaman çizelgesi süresi
    var averageSpeed: Double {
        guard self != .constant else { return 1 }
        let n = 400
        var inv = 0.0
        for i in 0..<n { inv += 1 / speed(at: (Double(i) + 0.5) / Double(n)) }
        return Double(n) / inv
    }
}

struct BrollSpeed: Equatable {
    var curve: BrollCurve = .constant
    /// Sabit hız (0,25…4); eğrilerde 1
    var rate: Double = 1

    static let normal = BrollSpeed()
    static let rates: [Double] = [0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4]

    var isNormal: Bool { curve == .constant && abs(rate - 1) < 0.001 }

    var title: String {
        if curve != .constant { return curve.title }
        if abs(rate - 1) < 0.001 { return L("Normal") }
        return Self.rateTitle(rate)
    }

    static func rateTitle(_ r: Double) -> String {
        let f = NumberFormatter()
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 2
        f.locale = AppLanguage.active.locale
        return (f.string(from: NSNumber(value: r)) ?? "\(r)") + "×"
    }

    var averageSpeed: Double { curve == .constant ? max(0.25, min(4, rate)) : curve.averageSpeed }
}

// MARK: Görselin hareketi

enum BrollMotion: String, CaseIterable, Identifiable, Equatable {
    case zoomIn, zoomOut, panLeft, panRight, panUp, panDown, still
    var id: String { rawValue }
    var title: String {
        switch self {
        case .zoomIn: return L("Yakınlaş")
        case .zoomOut: return L("Uzaklaş")
        case .panLeft: return L("Sola kaydır")
        case .panRight: return L("Sağa kaydır")
        case .panUp: return L("Yukarı kaydır")
        case .panDown: return L("Aşağı kaydır")
        case .still: return L("Sabit")
        }
    }
    var symbol: String {
        switch self {
        case .zoomIn: return "plus.magnifyingglass"
        case .zoomOut: return "minus.magnifyingglass"
        case .panLeft: return "arrow.left"
        case .panRight: return "arrow.right"
        case .panUp: return "arrow.up"
        case .panDown: return "arrow.down"
        case .still: return "pause"
        }
    }
}

// MARK: Parçanın B-roll bilgisi

struct BrollClip: Equatable {
    var isStill: Bool
    var speed: BrollSpeed = .normal
    /// Hız eğrisinin yayıldığı kaynak aralığı (bölünen parçanın iki yarısı aynı eğriyi sürdürür)
    var rampBase: CMTimeRange
    var motion: BrollMotion = .zoomIn
    /// Sonraki parçaya geçiş (son parçada kullanılmaz)
    var transition: BrollTransition = .cut
    /// Dönüşüm, kırpma, birleştirme (kimlik: 4.8.0 ile aynı çizim)
    var transform = BrollTransform.identity
    /// Efektler, sırayla
    var effects: [BrollEffect] = []
    /// Efekt saati (bölünen parçanın yarıları birlikte bölünmemiş parça gibi çizilsin)
    var fxTime = BrollFXTime()
}

/// Efektlerin zamanı ve rastgeleliği. Bölmede iki yarıya da yazılır: ikinci yarı ilkinin bittiği efekt anından
/// devam eder, ikisi de aynı tohumu ve özgün uzunluğu (süreye göre ilerleyen efektler için) kullanır.
/// Kimlik (`offset` 0, `span` ve `seed` nil): öğenin kendi başı, kendi uzunluğu, kendi kimliğinden tohum.
struct BrollFXTime: Equatable {
    /// Bu parçanın başında efekt saati (sn)
    var offset = 0.0
    /// Efektlerin süresi (sn); nil: parçanın kendi uzunluğu
    var span: Double?
    /// Efektlerin tohumu; nil: parçanın kimliğinden
    var seed: UInt64?
}

// MARK: Dönüşüm (DaVinci denetçisi: Transform + Cropping + Composite)

/// Kaynağın tuvale sığdırılışı. fill: 4.8.0 kuralı (varsayılan, "Otomatik": kaplar; oranı çok farklıysa bulanık
/// zeminde sığdırır); cover: tuvali tamamen kaplar, taşan kırpılır (bulanık zemin yok); fit: tamamı görünür,
/// çevresi boş; stretch: tuvale gerer
enum BrollFit: String, Equatable, CaseIterable { case fill, cover, fit, stretch }
enum BrollBlend: String, Equatable, CaseIterable { case normal, screen, add, multiply, overlay, softLight, darken, lighten, difference }

/// Kimlik = 4.8.0 çizimiyle aynı
struct BrollTransform: Equatable {
    var zoom = 1.0                       // uniform, 0.1…5
    var zoomX = 1.0, zoomY = 1.0         // extra per-axis factor ("width"/"height"), 0.1…5; both 1 = linked
    var position = CGPoint.zero          // offset in canvas fractions, +x right, +y down, −1…1
    var rotation = 0.0                   // degrees, −180…180, clockwise positive
    var flipH = false, flipV = false
    // Crop: fraction of the fitted, visible picture (after fit and Ken Burns, before zoom / rotation; titles: of the
    // title's own content box). The cut edge stays empty; the picture is not rescaled. 0…0.9 (L+R ≤ 0.95, T+B ≤ 0.95)
    var cropL = 0.0, cropR = 0.0, cropT = 0.0, cropB = 0.0
    var cropSoftness = 0.0               // 0…1 feathered crop edge
    var opacity = 1.0                    // 0…1
    var blend = BrollBlend.normal
    var fit = BrollFit.fill              // how the source is fitted before zoom
    var cornerRadius = 0.0               // 0…0.5 of the shorter side
    static let identity = BrollTransform()
    var isIdentity: Bool { self == .identity }

    /// Sınırlara çekilmiş kopya
    var clamped: BrollTransform {
        func c(_ v: Double, _ lo: Double, _ hi: Double, _ d: Double) -> Double { v.isFinite ? max(lo, min(hi, v)) : d }
        var t = self
        t.zoom = c(zoom, 0.1, 5, 1); t.zoomX = c(zoomX, 0.1, 5, 1); t.zoomY = c(zoomY, 0.1, 5, 1)
        t.position = CGPoint(x: c(Double(position.x), -1, 1, 0), y: c(Double(position.y), -1, 1, 0))
        var r = c(rotation, -1e6, 1e6, 0).truncatingRemainder(dividingBy: 360)
        if r > 180 { r -= 360 } else if r < -180 { r += 360 }
        t.rotation = r
        t.cropL = c(cropL, 0, 0.9, 0); t.cropR = c(cropR, 0, 0.9, 0); t.cropT = c(cropT, 0, 0.9, 0); t.cropB = c(cropB, 0, 0.9, 0)
        if t.cropL + t.cropR > 0.95 { let k = 0.95 / (t.cropL + t.cropR); t.cropL *= k; t.cropR *= k }
        if t.cropT + t.cropB > 0.95 { let k = 0.95 / (t.cropT + t.cropB); t.cropT *= k; t.cropB *= k }
        t.cropSoftness = c(cropSoftness, 0, 1, 0)
        t.opacity = c(opacity, 0, 1, 1)
        t.cornerRadius = c(cornerRadius, 0, 0.5, 0)
        return t
    }
    /// Kırpma, sığdırma, yakınlaştırma, döndürme, çevirme, konum ya da köşe değişmiş mi (saydamlık ve birleştirme hariç)
    var hasGeometry: Bool {
        var g = self
        g.opacity = 1; g.blend = .normal
        return !g.isIdentity
    }
}

// MARK: Zaman eşlemesi (hız)

/// Kaynak aralığının zaman çizelgesindeki karşılığı: parça parça sabit hız. Kompozisyon da tam bu parçalarla
/// ölçeklenir (scaleTimeRange), böylece önizleme, dışa aktarma ve hesap aynı eşlemeyi kullanır.
struct BrollTimeMap: Equatable {
    struct Piece: Equatable {
        let src: CMTimeRange
        let dur: CMTime        // zaman çizelgesinde, 1/6000
    }
    let pieces: [Piece]
    let total: CMTime

    static func make(range: CMTimeRange, speed: BrollSpeed, base: CMTimeRange) -> BrollTimeMap {
        guard range.duration > .zero else { return BrollTimeMap(pieces: [], total: .zero) }
        if speed.curve == .constant {
            let r = max(0.25, min(4, speed.rate))
            let d = BrollTime.t(range.duration.seconds / r)
            return BrollTimeMap(pieces: [Piece(src: range, dur: max(d, CMTime(value: 1, timescale: BrollTime.scale)))], total: d)
        }
        let b = base.duration > .zero ? base : range
        let bs = b.start.seconds, bl = b.duration.seconds
        let k = max(8, min(48, Int(bl * 15)))
        // Taban parçalarının sınırları (kaynak zamanı); aralık tabandan taşarsa uç hızlarıyla uzatılır
        var bounds: [Double] = (0...k).map { bs + bl * Double($0) / Double(k) }
        let rs = range.start.seconds, re = range.end.seconds
        if rs < bounds[0] { bounds.insert(rs, at: 0) }
        if re > bounds[bounds.count - 1] { bounds.append(re) }
        var pieces: [Piece] = []
        var total = CMTime.zero
        let ts: CMTimeScale = max(range.start.timescale, 600)
        func ct(_ s: Double) -> CMTime { CMTime(seconds: s, preferredTimescale: max(ts, 6000)) }
        for i in 0..<(bounds.count - 1) {
            let a = max(rs, bounds[i]), z = min(re, bounds[i + 1])
            guard z - a > 1e-6 else { continue }
            let mid = ((bounds[i] + bounds[i + 1]) / 2 - bs) / max(bl, 1e-6)
            let s = speed.curve.speed(at: max(0, min(1, mid)))
            let start = a <= rs + 1e-9 ? range.start : ct(a)
            let end = z >= re - 1e-9 ? range.end : ct(z)
            guard end > start else { continue }
            let d = BrollTime.t((end - start).seconds / s)
            guard d > .zero else { continue }
            pieces.append(Piece(src: CMTimeRange(start: start, end: end), dur: d))
            total = total + d
        }
        return BrollTimeMap(pieces: pieces, total: total)
    }

    /// Zaman çizelgesindeki konum (parçanın başından) → kaynak zamanı
    func source(at tl: CMTime) -> CMTime {
        guard let first = pieces.first else { return .zero }
        if tl <= .zero { return first.src.start }
        var cum = CMTime.zero
        for p in pieces {
            let e = cum + p.dur
            if tl < e {
                let f = (tl - cum).seconds / max(p.dur.seconds, 1e-9)
                return p.src.start + CMTime(seconds: p.src.duration.seconds * f, preferredTimescale: 60000)
            }
            cum = e
        }
        return pieces.last!.src.end
    }

    /// Kaynak zamanı → zaman çizelgesindeki konum (parçanın başından)
    func timeline(at src: CMTime) -> CMTime {
        guard let first = pieces.first else { return .zero }
        if src <= first.src.start { return .zero }
        var cum = CMTime.zero
        for p in pieces {
            if src < p.src.end {
                let f = (src - p.src.start).seconds / max(p.src.duration.seconds, 1e-9)
                return cum + BrollTime.t(p.dur.seconds * f)
            }
            cum = cum + p.dur
        }
        return total
    }
}

// MARK: Yerleşim (geçiş bindirmeleri)

struct BrollSpan {
    let index: Int
    /// Parçanın içeriğinin zaman çizelgesindeki başı (bir önceki geçişin başı)
    let contentStart: CMTime
    /// İçeriğin süresi (hızdan sonra)
    let content: CMTime
    /// Etkin giriş / çıkış geçişi
    let inT: CMTime
    let outT: CMTime
    let inKind: BrollTransitionKind
    let outKind: BrollTransitionKind
    let map: BrollTimeMap?

    /// Zaman çizelgesinde görünen başlangıç ve süre (geçişlerin yarısı komşuya sayılır)
    var start: CMTime { contentStart + BrollTime.half(inT) }
    var duration: CMTime { content - BrollTime.half(inT) - BrollTime.half(outT) }
    var contentEnd: CMTime { contentStart + content }

    /// Görünen aralıktaki konum → içerikteki konum
    func contentOffset(_ off: CMTime) -> CMTime { off + BrollTime.half(inT) }
}

enum BrollLayout {
    /// Geçişin etkin süresi: istenen, ama iki komşunun her birinin en çok %45'i; üç kareden kısaysa kesme
    static func effective(_ t: BrollTransition, _ a: CMTime, _ b: CMTime) -> CMTime {
        guard t.kind != .cut, t.seconds > 0 else { return .zero }
        let want = Int((t.seconds * Double(BrollTime.fps)).rounded())
        let limit = Int((min(a.seconds, b.seconds) * 0.45 * Double(BrollTime.fps)).rounded(.down))
        let n = min(want, limit)
        return n < 3 ? .zero : CMTime(value: CMTimeValue(n) * 200, timescale: BrollTime.scale)
    }

    static func contentDuration(_ s: MediaSegment) -> (CMTime, BrollTimeMap?) {
        guard let c = s.clip, !c.isStill else { return (BrollTime.convert(s.range.duration), nil) }
        let m = BrollTimeMap.make(range: s.range, speed: c.speed, base: c.rampBase)
        return (m.total, m)
    }

    static func spans(_ segs: [MediaSegment]) -> [BrollSpan] {
        let contents = segs.map(contentDuration)
        var trans: [CMTime] = []
        for i in 0..<max(0, segs.count - 1) {
            let t = segs[i].clip?.transition ?? .cut
            trans.append(effective(t, contents[i].0, contents[i + 1].0))
        }
        var out: [BrollSpan] = []
        var cs = CMTime.zero
        for i in segs.indices {
            let inT = i > 0 ? trans[i - 1] : .zero
            let outT = i < trans.count ? trans[i] : .zero
            let inK: BrollTransitionKind = i > 0 && inT > .zero ? (segs[i - 1].clip?.transition.kind ?? .cut) : .cut
            let outK: BrollTransitionKind = outT > .zero ? (segs[i].clip?.transition.kind ?? .cut) : .cut
            out.append(BrollSpan(index: i, contentStart: cs, content: contents[i].0, inT: inT, outT: outT,
                                 inKind: inK, outKind: outK, map: contents[i].1))
            cs = cs + contents[i].0 - outT
        }
        return out
    }
}

// MARK: Dosya türleri

enum BrollMedia {
    /// Görsel mi (JPEG, PNG, HEIC, TIFF, WebP, GIF, RAW…)
    static func isImage(_ url: URL) -> Bool {
        guard let t = type(url) else { return false }
        return t.conforms(to: .image) && !t.conforms(to: .pdf)
    }

    static func isVideo(_ url: URL) -> Bool {
        guard let t = type(url) else { return false }
        return t.conforms(to: .movie) || t.conforms(to: .video)
    }

    static func isUsable(_ url: URL) -> Bool { isImage(url) || isVideo(url) }

    private static func type(_ url: URL) -> UTType? {
        guard let v = try? url.resourceValues(forKeys: [.contentTypeKey, .isDirectoryKey]), v.isDirectory != true else {
            return UTType(filenameExtension: url.pathExtension)
        }
        return v.contentType ?? UTType(filenameExtension: url.pathExtension)
    }
}

/// Durağan görselin bilgisi (yönlendirme uygulanmış boyut)
struct BrollStillInfo: Equatable {
    let pixelSize: CGSize

    static func read(_ url: URL) -> BrollStillInfo? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(src) > 0,
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else { return nil }
        let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue ?? 0
        let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue ?? 0
        guard w >= 1, h >= 1 else { return nil }
        let o = (props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let swap = o >= 5 && o <= 8
        return BrollStillInfo(pixelSize: swap ? CGSize(width: h, height: w) : CGSize(width: w, height: h))
    }
}

// MARK: Tekrarlanabilir rastgelelik

struct BrollRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func int(_ n: Int) -> Int { n <= 1 ? 0 : Int(next() % UInt64(n)) }

    /// Dosya adlarından kararlı tohum (FNV-1a)
    static func seed(for urls: [URL]) -> UInt64 {
        var h: UInt64 = 0xCBF2_9CE4_8422_2325
        for u in urls {
            for b in u.lastPathComponent.utf8 { h = (h ^ UInt64(b)) &* 0x100_0000_01B3 }
            h = (h ^ 0x2F) &* 0x100_0000_01B3
        }
        return h == 0 ? 1 : h
    }
}
