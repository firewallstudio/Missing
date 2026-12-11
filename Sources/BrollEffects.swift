import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

// MARK: - B-roll efektleri (hareket ve görünüm)
//
// Her efekt tek bir `amount` (0…1) ve hareketliyse bir `speed` alır. Yalnız yerleşik Core Image süzgeçleri ve
// Swift'te hesaplanan küçük dokular (renk küpleri, dalga dokusu) kullanılır; derlenmiş Metal yoktur.
//  • Hareket efektleri resmin ortası çevresinde zamana bağlı dönüşümlerdir. `cover` (ana parça) iken boş köşe
//    görünmesin diye gereken en küçük büyütme hesaplanır; katman öğesinde öğenin kendisi hareket eder.
//  • Görünüm efektleri süzgeçtir; hareketli olanlar `t` ve `seed` ile belirlenir (aynı t ve seed aynı kare).
//  • `amount == 0`, `on == false` ya da boş liste: giriş resminin kendisi döner.
// Pahalı dokular kilitli önbellektedir; `apply` aynı anda birçok iş parçacığından çağrılabilir.

enum BrollEffectCategory: String, CaseIterable {
    case motion, color, light, blur, stylize, distort, retro

    var title: String {
        switch self {
        case .motion: return L("Hareket")
        case .color: return L("Renk")
        case .light: return L("Işık")
        case .blur: return L("Bulanıklık")
        case .stylize: return L("Stil")
        case .distort: return L("Çarpıtma")
        case .retro: return L("Retro")
        }
    }

    var symbol: String {
        switch self {
        case .motion: return "arrow.up.left.and.arrow.down.right"
        case .color: return "paintpalette"
        case .light: return "sun.max"
        case .blur: return "drop.fill"
        case .stylize: return "paintbrush"
        case .distort: return "tornado"
        case .retro: return "tv"
        }
    }
}

enum BrollEffectKind: String, CaseIterable, Equatable {
    // Hareket
    case zoomIn, zoomOut, punchZoom, slowPush, rotate, zoomRotate, shake, handheld, pulse, swing,
         bounceIn, popIn, slideInLeft, slideInRight, slideInTop, slideInBottom, tilt, flip3D, wobble, spinIn, drift
    // Renk
    case mono, sepia, warm, cool, tealOrange, faded, vivid, duotone, bleach, invert, xray, thermal
    // Işık
    case vignette, bloom, glow, lightRays, flareSweep, lightLeak, strobe, flicker
    // Bulanıklık
    case blur, motionBlur, zoomBlur, spinBlur, tiltShift, sharpen
    // Stil
    case pixelate, halftone, comic, posterize, edges, crystallize, sketch
    // Çarpıtma
    case mirror, kaleidoscope, tile, fisheye, pinch, twirl, ripple
    // Retro
    case rgbSplit, glitch, vhs, scanlines, filmGrain, oldFilm, letterbox

    var title: String {
        switch self {
        case .zoomIn: return L("Yakınlaş")
        case .zoomOut: return L("Uzaklaş")
        case .punchZoom: return L("Ani yakınlaşma")
        case .slowPush: return L("Yavaş itme")
        case .rotate: return L("Yavaş dönüş")
        case .zoomRotate: return L("Yakınlaş ve dön")
        case .shake: return L("Sarsıntı")
        case .handheld: return L("El kamerası")
        case .pulse: return L("Nabız")
        case .swing: return L("Salınım")
        case .bounceIn: return L("Zıplayarak gir")
        case .popIn: return L("Fırlayarak gir")
        case .slideInLeft: return L("Soldan kay")
        case .slideInRight: return L("Sağdan kay")
        case .slideInTop: return L("Yukarıdan kay")
        case .slideInBottom: return L("Aşağıdan kay")
        case .tilt: return L("3B eğim")
        case .flip3D: return L("3B çevirme")
        case .wobble: return L("Jöle")
        case .spinIn: return L("Dönerek gir")
        case .drift: return L("Süzülme")
        case .mono: return L("Siyah beyaz")
        case .sepia: return L("Sepya")
        case .warm: return L("Sıcak")
        case .cool: return L("Soğuk")
        case .tealOrange: return L("Turkuaz ve turuncu")
        case .faded: return L("Soluk")
        case .vivid: return L("Canlı renk")
        case .duotone: return L("Çift ton")
        case .bleach: return L("Ağartma")
        case .invert: return L("Ters renk")
        case .xray: return L("Röntgen")
        case .thermal: return L("Termal")
        case .vignette: return L("Vinyet")
        case .bloom: return L("Parlama")
        case .glow: return L("Yumuşak ışıma")
        case .lightRays: return L("Işık hüzmeleri")
        case .flareSweep: return L("Işık süpürme")
        case .lightLeak: return L("Işık sızıntısı efekti")
        case .strobe: return L("Stroboskop")
        case .flicker: return L("Titreme")
        case .blur: return L("Bulanık")
        case .motionBlur: return L("Hareket bulanıklığı")
        case .zoomBlur: return L("Yakınlaşma bulanıklığı")
        case .spinBlur: return L("Dönme bulanıklığı")
        case .tiltShift: return L("Minyatür")
        case .sharpen: return L("Keskinleştir")
        case .pixelate: return L("Pikselleştir")
        case .halftone: return L("Yarım ton")
        case .comic: return L("Çizgi roman")
        case .posterize: return L("Poster")
        case .edges: return L("Neon kenarlar")
        case .crystallize: return L("Kristal")
        case .sketch: return L("Karakalem")
        case .mirror: return L("Ayna")
        case .kaleidoscope: return L("Kaleydoskop")
        case .tile: return L("Döşe")
        case .fisheye: return L("Balık gözü")
        case .pinch: return L("İçe çek")
        case .twirl: return L("Girdap")
        case .ripple: return L("Dalgalanma")
        case .rgbSplit: return L("RGB ayrışma")
        case .glitch: return L("Glitch")
        case .vhs: return L("VHS")
        case .scanlines: return L("Tarama çizgileri")
        case .filmGrain: return L("Film greni")
        case .oldFilm: return L("Eski film")
        case .letterbox: return L("Sinema şeritleri")
        }
    }

    var symbol: String {
        switch self {
        case .zoomIn: return "plus.magnifyingglass"
        case .zoomOut: return "minus.magnifyingglass"
        case .punchZoom: return "bolt.circle"
        case .slowPush: return "arrow.up.forward.circle"
        case .rotate: return "arrow.clockwise"
        case .zoomRotate: return "arrow.triangle.2.circlepath"
        case .shake: return "waveform.path"
        case .handheld: return "hand.raised"
        case .pulse: return "heart"
        case .swing: return "metronome"
        case .bounceIn: return "arrow.down.to.line"
        case .popIn: return "sparkle"
        case .slideInLeft: return "arrow.right.square"
        case .slideInRight: return "arrow.left.square"
        case .slideInTop: return "arrow.down.square"
        case .slideInBottom: return "arrow.up.square"
        case .tilt: return "rotate.3d"
        case .flip3D: return "arrow.left.and.right.righttriangle.left.righttriangle.right"
        case .wobble: return "waveform"
        case .spinIn: return "tornado"
        case .drift: return "arrow.left.and.right"
        case .mono: return "circle.lefthalf.filled"
        case .sepia: return "photo"
        case .warm: return "thermometer.sun"
        case .cool: return "snowflake"
        case .tealOrange: return "camera.filters"
        case .faded: return "cloud.fog"
        case .vivid: return "paintpalette"
        case .duotone: return "circle.grid.2x1"
        case .bleach: return "film"
        case .invert: return "circle.righthalf.filled"
        case .xray: return "lungs"
        case .thermal: return "flame"
        case .vignette: return "circle.dashed"
        case .bloom: return "sun.min"
        case .glow: return "light.max"
        case .lightRays: return "rays"
        case .flareSweep: return "sun.haze"
        case .lightLeak: return "sun.dust"
        case .strobe: return "bolt"
        case .flicker: return "lightbulb"
        case .blur: return "drop.fill"
        case .motionBlur: return "wind"
        case .zoomBlur: return "scope"
        case .spinBlur: return "rotate.right"
        case .tiltShift: return "camera.macro"
        case .sharpen: return "triangle"
        case .pixelate: return "square.grid.3x3"
        case .halftone: return "circle.grid.3x3"
        case .comic: return "bubble.left"
        case .posterize: return "square.stack.3d.up"
        case .edges: return "scribble"
        case .crystallize: return "diamond"
        case .sketch: return "pencil"
        case .mirror: return "square.split.2x1"
        case .kaleidoscope: return "hexagon"
        case .tile: return "square.grid.2x2"
        case .fisheye: return "eye"
        case .pinch: return "arrow.down.right.and.arrow.up.left"
        case .twirl: return "hurricane"
        case .ripple: return "water.waves"
        case .rgbSplit: return "camera.aperture"
        case .glitch: return "exclamationmark.triangle"
        case .vhs: return "videoprojector"
        case .scanlines: return "line.3.horizontal"
        case .filmGrain: return "aqi.medium"
        case .oldFilm: return "film.stack"
        case .letterbox: return "rectangle.center.inset.filled"
        }
    }

    var category: BrollEffectCategory {
        switch self {
        case .zoomIn, .zoomOut, .punchZoom, .slowPush, .rotate, .zoomRotate, .shake, .handheld, .pulse, .swing,
             .bounceIn, .popIn, .slideInLeft, .slideInRight, .slideInTop, .slideInBottom, .tilt, .flip3D, .wobble,
             .spinIn, .drift:
            return .motion
        case .mono, .sepia, .warm, .cool, .tealOrange, .faded, .vivid, .duotone, .bleach, .invert, .xray, .thermal:
            return .color
        case .vignette, .bloom, .glow, .lightRays, .flareSweep, .lightLeak, .strobe, .flicker:
            return .light
        case .blur, .motionBlur, .zoomBlur, .spinBlur, .tiltShift, .sharpen:
            return .blur
        case .pixelate, .halftone, .comic, .posterize, .edges, .crystallize, .sketch:
            return .stylize
        case .mirror, .kaleidoscope, .tile, .fisheye, .pinch, .twirl, .ripple:
            return .distort
        case .rgbSplit, .glitch, .vhs, .scanlines, .filmGrain, .oldFilm, .letterbox:
            return .retro
        }
    }

    var animated: Bool {
        switch category {
        case .motion: return true
        default:
            switch self {
            case .flareSweep, .lightLeak, .strobe, .flicker, .kaleidoscope, .ripple, .glitch, .vhs, .filmGrain, .oldFilm:
                return true
            default: return false
            }
        }
    }

    var hasSpeed: Bool { animated }

    /// Kullanılan rastgelelik (aynı t ve seed aynı kare; başka seed başka kare)
    var seeded: Bool {
        switch self {
        case .shake, .handheld, .lightLeak, .flicker, .glitch, .vhs, .filmGrain, .oldFilm: return true
        default: return false
        }
    }

    var defaultAmount: Double {
        switch self {
        case .slideInLeft, .slideInRight, .slideInTop, .slideInBottom, .spinIn, .popIn, .bounceIn, .flip3D: return 1
        case .mono, .invert, .xray, .thermal, .comic, .sketch, .mirror, .kaleidoscope, .letterbox: return 1
        case .sepia, .edges, .duotone: return 0.8
        case .tealOrange, .faded, .bleach, .oldFilm, .vhs: return 0.7
        case .posterize, .vivid, .warm, .cool, .vignette, .bloom, .glow, .lightRays, .flareSweep, .lightLeak: return 0.6
        default: return 0.5
        }
    }
}

struct BrollEffect: Identifiable, Equatable {
    let id: UUID
    var kind: BrollEffectKind
    var amount: Double
    var speed: Double
    var on: Bool

    init(_ kind: BrollEffectKind) {
        id = UUID()
        self.kind = kind
        amount = kind.defaultAmount
        speed = 1
        on = true
    }
}

// MARK: - Uygulama

enum BrollEffects {
    /// Bir parçada / öğede en çok bu kadar efekt (fazlası eklenmez; eski bir listede ilk N'i çizilir)
    static let maxPerTarget = 6

    /// `image`: tuval uzayına yerleşmiş öğe (katman öğesinde tuvalden küçük olabilir). `t`: öğenin başından beri
    /// saniye; `duration`: öğenin uzunluğu; `cover`: ana parça ve resmi tuvalin tamamını opak örter (hareket boş köşe
    /// göstermez; örtmeyen ana parça katman öğesi gibi işlenir); `seed`: öğeye özgü. `content`: öğenin görünen
    /// içeriği resmin kapsamından küçükse (yazılar: tuval boyutunda resimde yazının kutusu) tuvaldeki dikdörtgeni;
    /// hareket efektleri bunun ortası çevresinde döner ve ölçülür.
    static func apply(_ effects: [BrollEffect], to image: CIImage, canvas: CGSize, t: Double, duration: Double,
                      cover: Bool, seed: UInt64, content: CGRect? = nil) -> CIImage {
        let active = effects.prefix(maxPerTarget).filter { $0.on && $0.amount.isFinite && $0.amount > 0.0005 }
        guard !active.isEmpty, canvas.width >= 2, canvas.height >= 2 else { return image }
        let canvasRect = CGRect(origin: .zero, size: canvas)
        var img = image.extent.isInfinite ? image.cropped(to: canvasRect) : image
        guard !img.extent.isEmpty else { return image }
        let tt = t.isFinite ? max(0, t) : 0
        let dur = duration.isFinite && duration > 0.05 ? duration : 5
        for (i, e) in active.enumerated() {
            let env = FXEnv(canvas: canvas, canvasRect: canvasRect, t: tt, duration: dur, cover: cover, content: cover ? nil : content,
                            seed: FXRand.mix(seed, UInt64(i) &* 0x51_7CC1_B727_220A &+ UInt64(e.kind.hashSalt)),
                            amount: min(1, e.amount), speed: e.kind.hasSpeed ? max(0.25, min(4, e.speed.isFinite ? e.speed : 1)) : 1)
            let out = FX.run(e.kind, img, env)
            img = FX.finite(out, env, item: img.extent)
        }
        if cover { img = img.cropped(to: canvasRect) }
        return img
    }
}

private extension BrollEffectKind {
    var hashSalt: Int { (BrollEffectKind.allCases.firstIndex(of: self) ?? 0) + 1 }
}

/// Bir efektin çalıştığı ortam
private struct FXEnv {
    let canvas: CGSize
    let canvasRect: CGRect
    let t: Double
    let duration: Double
    let cover: Bool
    /// Görünen içerik (bkz. `BrollEffects.apply`); nil: resmin kapsamı
    let content: CGRect?
    let seed: UInt64
    let amount: Double
    let speed: Double
    /// Piksel ölçüleri için: tuvalin kısa kenarı (1080p'de 1080)
    var ref: CGFloat { min(canvas.width, canvas.height) }
    var ts: Double { t * speed }
}

// MARK: - Rastgelelik (belirlenimli)

private enum FXRand {
    static func mix(_ a: UInt64, _ b: UInt64) -> UInt64 {
        var z = a &+ 0x9E37_79B9_7F4A_7C15 &+ b &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    /// 0…1
    static func unit(_ seed: UInt64, _ i: Int, _ salt: UInt64 = 0) -> Double {
        Double(mix(mix(seed, salt), UInt64(bitPattern: Int64(i))) >> 11) / Double(1 << 53)
    }
    /// −1…1
    static func signed(_ seed: UInt64, _ i: Int, _ salt: UInt64 = 0) -> Double { unit(seed, i, salt) * 2 - 1 }
    /// Yumuşak değer gürültüsü, −1…1
    static func noise(_ seed: UInt64, _ x: Double, _ salt: UInt64 = 0) -> Double {
        let i = Int(floor(x)), f = x - floor(x)
        let u = f * f * (3 - 2 * f)
        let a = signed(seed, i, salt), b = signed(seed, i + 1, salt)
        return a + (b - a) * u
    }
}

// MARK: - Yumuşatma eğrileri

private enum FXEase {
    static func c01(_ x: Double) -> Double { max(0, min(1, x)) }
    static func inOutCubic(_ x: Double) -> Double {
        let u = c01(x); return u < 0.5 ? 4 * u * u * u : 1 - pow(-2 * u + 2, 3) / 2
    }
    static func inOutSine(_ x: Double) -> Double { let u = c01(x); return -(cos(.pi * u) - 1) / 2 }
    static func outCubic(_ x: Double) -> Double { let u = c01(x); return 1 - pow(1 - u, 3) }
    static func outQuint(_ x: Double) -> Double { let u = c01(x); return 1 - pow(1 - u, 5) }
    static func outBack(_ x: Double, _ k: Double = 1.70158) -> Double {
        let u = c01(x), c3 = k + 1
        return 1 + c3 * pow(u - 1, 3) + k * pow(u - 1, 2)
    }
    static func outBounce(_ x: Double) -> Double {
        var u = c01(x)
        let n1 = 7.5625, d1 = 2.75
        if u < 1 / d1 { return n1 * u * u }
        if u < 2 / d1 { u -= 1.5 / d1; return n1 * u * u + 0.75 }
        if u < 2.5 / d1 { u -= 2.25 / d1; return n1 * u * u + 0.9375 }
        u -= 2.625 / d1; return n1 * u * u + 0.984375
    }
    static func outElastic(_ x: Double) -> Double {
        let u = c01(x)
        if u == 0 || u == 1 { return u }
        return pow(2, -10 * u) * sin((u * 10 - 0.75) * (2 * .pi / 3)) + 1
    }
}

// MARK: - Önbellek (renk küpleri, dokular)

private final class FXCache: @unchecked Sendable {
    static let shared = FXCache()
    private let lock = NSLock()
    private var cubes: [String: Data] = [:]
    private var images: [String: CIImage] = [:]
    let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

    func cube(_ key: String, _ make: () -> Data) -> Data {
        lock.lock(); defer { lock.unlock() }
        if let d = cubes[key] { return d }
        let d = make()
        cubes[key] = d
        return d
    }

    func image(_ key: String, _ make: () -> CIImage) -> CIImage {
        lock.lock(); defer { lock.unlock() }
        if let i = images[key] { return i }
        let i = make()
        images[key] = i
        return i
    }
}

// MARK: - Efektler

private enum FX {
    static let cubeSize = 32

    // MARK: Ortak yardımcılar

    static func color(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CIColor {
        CIColor(red: r, green: g, blue: b, alpha: a, colorSpace: FXCache.shared.srgb) ?? CIColor(red: r, green: g, blue: b, alpha: a)
    }

    static func matrix(_ i: CIImage, r: CIVector, g: CIVector, b: CIVector, a: CIVector = CIVector(x: 0, y: 0, z: 0, w: 1),
                       bias: CIVector = CIVector(x: 0, y: 0, z: 0, w: 0)) -> CIImage {
        i.applyingFilter("CIColorMatrix", parameters: ["inputRVector": r, "inputGVector": g, "inputBVector": b,
                                                       "inputAVector": a, "inputBiasVector": bias])
    }

    /// Önceden çarpılmış bütün kanalları `k` ile çarpar (CIColorMatrix çarpılmamış renkte çalışır: yalnız saydamlık ölçeklenir)
    static func weight(_ i: CIImage, _ k: Double) -> CIImage {
        matrix(i, r: CIVector(x: 1, y: 0, z: 0, w: 0), g: CIVector(x: 0, y: 1, z: 0, w: 0),
               b: CIVector(x: 0, y: 0, z: 1, w: 0), a: CIVector(x: 0, y: 0, z: 0, w: k))
    }

    /// Özgün ile işlenmiş arası (k = 1: işlenmiş)
    static func mix(_ orig: CIImage, _ fx: CIImage, _ k: Double) -> CIImage {
        if k >= 0.999 { return fx }
        return orig.applyingFilter("CIDissolveTransition", parameters: [kCIInputTargetImageKey: fx, kCIInputTimeKey: k])
    }

    /// Kenarları uzatılmış kaynak (uzamsal süzgeçler kenarda kararmasın); sonuç `area`ya kırpılmalı
    static func edgeSource(_ img: CIImage, _ e: FXEnv) -> CIImage {
        e.cover ? img.clampedToExtent() : img
    }

    /// Işığı (doğrusal ekleme) öğenin saydamlığına göre sınırlayıp ekler
    static func addLight(_ img: CIImage, _ light: CIImage) -> CIImage {
        let masked = light.cropped(to: img.extent).applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: img])
        return masked.applyingFilter("CILinearDodgeBlendMode", parameters: [kCIInputBackgroundImageKey: img])
    }

    static func screen(_ img: CIImage, _ light: CIImage) -> CIImage {
        let masked = light.cropped(to: img.extent).applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: img])
        return masked.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: img])
    }

    /// Küçük çözünürlükte bulanıklaştırma (hızlı), sonra büyütme
    static func softBlur(_ src: CIImage, area: CGRect, sigma: CGFloat, down: CGFloat = 0.25) -> CIImage {
        let small = src.transformed(by: CGAffineTransform(scaleX: down, y: down))
            .cropped(to: area.applying(CGAffineTransform(scaleX: down, y: down)).insetBy(dx: -sigma * 3 * down - 2, dy: -sigma * 3 * down - 2))
        let b = small.applyingGaussianBlur(sigma: Double(max(0.5, sigma * down)))
        return b.transformed(by: CGAffineTransform(scaleX: 1 / down, y: 1 / down))
    }

    /// Sonucun kapsamı sonlu kalsın: ana parçada tuvale, katman öğesinde öğenin çevresine (taşma payıyla) kırpılır
    static func finite(_ out: CIImage, _ e: FXEnv, item: CGRect) -> CIImage {
        if e.cover {
            return out.extent.isInfinite ? out.cropped(to: e.canvasRect) : out
        }
        let pad = max(e.canvas.width, e.canvas.height)
        let limit = item.union(e.canvasRect).insetBy(dx: -pad, dy: -pad)
        return out.extent.isInfinite || !limit.contains(out.extent) ? out.cropped(to: limit) : out
    }

    // MARK: Dağıtım

    static func run(_ k: BrollEffectKind, _ img: CIImage, _ e: FXEnv) -> CIImage {
        switch k.category {
        case .motion: return FXMotion.run(k, img, e)
        case .color: return color(k, img, e)
        case .light: return light(k, img, e)
        case .blur: return blur(k, img, e)
        case .stylize: return stylize(k, img, e)
        case .distort: return distort(k, img, e)
        case .retro: return retro(k, img, e)
        }
    }

    // MARK: Renk

    static func lumaCube(_ key: String, _ f: @escaping (Float, Float, Float) -> (Float, Float, Float)) -> Data {
        FXCache.shared.cube(key) {
            let n = cubeSize
            var v = [Float](repeating: 0, count: n * n * n * 4)
            var o = 0
            for bi in 0..<n {
                for gi in 0..<n {
                    for ri in 0..<n {
                        let r = Float(ri) / Float(n - 1), g = Float(gi) / Float(n - 1), b = Float(bi) / Float(n - 1)
                        let (x, y, z) = f(r, g, b)
                        v[o] = max(0, min(1, x)); v[o + 1] = max(0, min(1, y)); v[o + 2] = max(0, min(1, z)); v[o + 3] = 1
                        o += 4
                    }
                }
            }
            return v.withUnsafeBufferPointer { Data(buffer: $0) }
        }
    }

    static func applyCube(_ img: CIImage, _ data: Data) -> CIImage {
        img.applyingFilter("CIColorCubeWithColorSpace", parameters: [
            "inputCubeDimension": cubeSize, "inputCubeData": data, "inputColorSpace": FXCache.shared.srgb,
        ])
    }

    static func luma(_ r: Float, _ g: Float, _ b: Float) -> Float { 0.2126 * r + 0.7152 * g + 0.0722 * b }
    static func smooth(_ x: Float) -> Float { let c = max(0, min(1, x)); return c * c * (3 - 2 * c) }
    static func lerp(_ a: Float, _ b: Float, _ k: Float) -> Float { a + (b - a) * k }

    static func cubeFor(_ k: BrollEffectKind) -> Data {
        switch k {
        case .tealOrange:
            return lumaCube("tealOrange") { r, g, b in
                let l = luma(r, g, b)
                // S eğrisi + gölgeler turkuaz, açık tonlar turuncu
                let ws = pow(1 - l, 2), wh = pow(l, 1.6)
                var x = r - 0.16 * ws + 0.16 * wh, y = g + 0.05 * ws + 0.02 * wh, z = b + 0.14 * ws - 0.2 * wh
                let m = luma(x, y, z)
                x = m + (x - m) * 1.15; y = m + (y - m) * 1.15; z = m + (z - m) * 1.15
                func s(_ v: Float) -> Float { lerp(v, smooth(v), 0.35) }
                return (s(x), s(y), s(z))
            }
        case .faded:
            return lumaCube("faded") { r, g, b in
                let l = luma(r, g, b)
                func f(_ v: Float, _ lift: Float) -> Float { lift + lerp(v, l, 0.35) * (0.86 - lift) }
                return (f(r, 0.11) + 0.015, f(g, 0.10) + 0.01, f(b, 0.12) + 0.02)
            }
        case .duotone:
            return lumaCube("duotone") { r, g, b in
                let l = smooth(pow(luma(r, g, b), 0.9) * 1.1 - 0.05)
                let dark: (Float, Float, Float) = (0.10, 0.06, 0.32), lit: (Float, Float, Float) = (1.0, 0.52, 0.48)
                return (lerp(dark.0, lit.0, l), lerp(dark.1, lit.1, l), lerp(dark.2, lit.2, l))
            }
        case .bleach:
            return lumaCube("bleach") { r, g, b in
                let l = luma(r, g, b)
                func f(_ v: Float) -> Float {
                    let d = lerp(v, l, 0.6)
                    let c = (d - 0.5) * 1.35 + 0.5
                    return lerp(c, smooth(c), 0.4) * 0.97 + 0.02
                }
                return (f(r), f(g), f(b) + 0.01)
            }
        case .invert:
            return lumaCube("invert") { r, g, b in (1 - r, 1 - g, 1 - b) }
        case .xray:
            return lumaCube("xray") { r, g, b in
                let v = pow(1 - luma(r, g, b), 1.6)
                let c = smooth(v * 1.15 - 0.05)
                return (c * 0.78 + 0.02, c * 0.93 + 0.04, c * 1.0 + 0.09)
            }
        case .thermal:
            return lumaCube("thermal") { r, g, b in
                let l = luma(r, g, b)
                let stops: [(Float, Float, Float)] = [(0.02, 0.0, 0.12), (0.22, 0.0, 0.55), (0.75, 0.0, 0.55),
                                                      (1.0, 0.3, 0.0), (1.0, 0.82, 0.0), (1.0, 1.0, 0.85)]
                let p = max(0, min(0.9999, l)) * Float(stops.count - 1)
                let i = Int(p), f = p - Float(i)
                let a = stops[i], c = stops[min(i + 1, stops.count - 1)]
                return (lerp(a.0, c.0, f), lerp(a.1, c.1, f), lerp(a.2, c.2, f))
            }
        default:
            return lumaCube("id") { ($0, $1, $2) }
        }
    }

    static func color(_ k: BrollEffectKind, _ img: CIImage, _ e: FXEnv) -> CIImage {
        let a = e.amount
        switch k {
        case .mono:
            let lr = 0.2126 * a, lg = 0.7152 * a, lb = 0.0722 * a, s = 1 - a
            let bw = matrix(img, r: CIVector(x: s + lr, y: lg, z: lb, w: 0), g: CIVector(x: lr, y: s + lg, z: lb, w: 0),
                            b: CIVector(x: lr, y: lg, z: s + lb, w: 0))
            return bw.applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: 1 + 0.12 * a])
        case .sepia:
            return img.applyingFilter("CISepiaTone", parameters: [kCIInputIntensityKey: a])
        case .warm:
            return matrix(img, r: CIVector(x: 1 + 0.3 * a, y: 0, z: 0, w: 0), g: CIVector(x: 0, y: 1 + 0.06 * a, z: 0, w: 0),
                          b: CIVector(x: 0, y: 0, z: 1 - 0.45 * a, w: 0))
        case .cool:
            return matrix(img, r: CIVector(x: 1 - 0.38 * a, y: 0, z: 0, w: 0), g: CIVector(x: 0, y: 1 + 0.04 * a, z: 0, w: 0),
                          b: CIVector(x: 0, y: 0, z: 1 + 0.35 * a, w: 0))
        case .vivid:
            return img.applyingFilter("CIVibrance", parameters: ["inputAmount": 0.9 * a])
                .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1 + 0.3 * a, kCIInputContrastKey: 1 + 0.06 * a])
        default:
            return mix(img, applyCube(img, cubeFor(k)), a)
        }
    }

    // MARK: Işık

    static func light(_ k: BrollEffectKind, _ img: CIImage, _ e: FXEnv) -> CIImage {
        let a = e.amount
        let area = img.extent
        let w = area.width, h = area.height
        let c = CGPoint(x: area.midX, y: area.midY)
        switch k {
        case .vignette:
            // Yumuşak, geniş kararma (eliptik: resmin oranına göre)
            let rr = 0.5 * Double(max(w, h))
            let g = CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": CIVector(x: 0, y: 0), "inputRadius0": rr * 0.55, "inputRadius1": rr * 1.15,
                "inputColor0": color(0, 0, 0, 0), "inputColor1": color(0, 0, 0, min(1, 0.95 * a)),
            ])!.outputImage!
            let sx = w >= h ? 1 : w / h, sy = w >= h ? h / w : 1
            let mask = g.transformed(by: CGAffineTransform(scaleX: sx, y: sy).concatenating(CGAffineTransform(translationX: c.x, y: c.y)))
                .cropped(to: area)
            return mask.applyingFilter("CISourceAtopCompositing", parameters: [kCIInputBackgroundImageKey: img])
        case .bloom:
            let src = edgeSource(img, e)
            let hi = matrix(src, r: CIVector(x: 1.6, y: 0, z: 0, w: 0), g: CIVector(x: 0, y: 1.6, z: 0, w: 0),
                            b: CIVector(x: 0, y: 0, z: 1.6, w: 0), bias: CIVector(x: -0.5, y: -0.5, z: -0.5, w: 0))
                .applyingFilter("CIColorClamp", parameters: ["inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                                                             "inputMaxComponents": CIVector(x: 4, y: 4, z: 4, w: 1)])
            let b = softBlur(hi, area: area, sigma: 0.03 * e.ref)
            let tinted = matrix(b, r: CIVector(x: 1.5 * a, y: 0, z: 0, w: 0), g: CIVector(x: 0, y: 1.3 * a, z: 0, w: 0),
                                b: CIVector(x: 0, y: 0, z: 1.1 * a, w: 0))
            return addLight(img, tinted)
        case .glow:
            let src = edgeSource(img, e)
            let b = softBlur(src, area: area, sigma: 0.028 * e.ref)
            let lit = weight(b.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.2]), min(1, 1.0 * a))
            let out = screen(img, lit)
            return out.applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: 1 + 0.08 * a])
        case .lightRays:
            // Açık bölgelerden, üst köşedeki kaynaktan dışa doğru ışınlar
            let d: CGFloat = 0.25
            let src = edgeSource(img, e)
            let small = src.transformed(by: CGAffineTransform(scaleX: d, y: d))
                .cropped(to: area.applying(CGAffineTransform(scaleX: d, y: d)))
            let hi = matrix(small, r: CIVector(x: 2.4, y: 0, z: 0, w: 0), g: CIVector(x: 0, y: 2.4, z: 0, w: 0),
                            b: CIVector(x: 0, y: 0, z: 2.4, w: 0), bias: CIVector(x: -1.15, y: -1.15, z: -1.15, w: 0))
                .applyingFilter("CIColorClamp", parameters: ["inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                                                             "inputMaxComponents": CIVector(x: 3, y: 3, z: 3, w: 1)])
            let origin = CGPoint(x: (area.minX + w * 0.68) * d, y: (area.minY + h * 0.78) * d)
            let rays = hi.applyingFilter("CIZoomBlur", parameters: [kCIInputCenterKey: CIVector(cgPoint: origin),
                                                                    kCIInputAmountKey: Double(0.3 * max(w, h) * d)])
                .transformed(by: CGAffineTransform(scaleX: 1 / d, y: 1 / d))
            let warm = matrix(rays, r: CIVector(x: 2.2 * a, y: 0, z: 0, w: 0), g: CIVector(x: 0, y: 1.8 * a, z: 0, w: 0),
                              b: CIVector(x: 0, y: 0, z: 1.2 * a, w: 0))
            return addLight(img, warm)
        case .flareSweep:
            // Çapraz, yumuşak bir ışık bandı soldan sağa geçer (her 2,4 sn'de bir)
            let period = 2.4
            let ph = (e.ts / period).truncatingRemainder(dividingBy: 1)
            let x = area.minX - 0.35 * w + CGFloat(FXEase.inOutSine(ph)) * 1.7 * w
            let band = CIFilter(name: "CIGaussianGradient", parameters: [
                "inputCenter": CIVector(x: 0, y: 0), "inputRadius": 100,
                "inputColor0": color(1, 0.86, 0.62, 1), "inputColor1": color(1, 0.86, 0.62, 0),
            ])!.outputImage!
            let tr = CGAffineTransform(translationX: x, y: c.y).rotated(by: -0.42)
                .scaledBy(x: 0.0024 * max(w, h), y: 0.03 * max(w, h))
            let core = CIFilter(name: "CIGaussianGradient", parameters: [
                "inputCenter": CIVector(x: 0, y: 0), "inputRadius": 100,
                "inputColor0": color(1, 1, 1, 1), "inputColor1": color(1, 1, 1, 0),
            ])!.outputImage!
                .transformed(by: CGAffineTransform(translationX: x, y: c.y).rotated(by: -0.42).scaledBy(x: 0.00035 * max(w, h), y: 0.03 * max(w, h)))
            let light = weight(band.transformed(by: tr), 0.6 * a).applyingFilter("CIAdditionCompositing",
                                                                                 parameters: [kCIInputBackgroundImageKey: weight(core, 0.3 * a)])
            return addLight(img, light.cropped(to: area))
        case .lightLeak:
            // Kenarlardan süzülen sıcak renkli ışık lekeleri
            var leak = CIImage.empty()
            let cols: [(Double, Double, Double)] = [(1.0, 0.42, 0.10), (1.0, 0.18, 0.32), (1.0, 0.72, 0.28)]
            let sd = e.seed
            for i in 0..<3 {
                let side = FXRand.unit(sd, i, 1)
                let speedK = 0.08 + 0.06 * FXRand.unit(sd, i, 2)
                let ang = 2 * .pi * (FXRand.unit(sd, i, 3) + e.ts * speedK)
                let px = side < 0.5 ? area.minX + w * CGFloat(0.05 + 0.15 * cos(ang)) : area.maxX - w * CGFloat(0.05 + 0.15 * cos(ang))
                let py = area.minY + h * CGFloat(0.5 + 0.45 * sin(ang * 0.7 + Double(i)))
                let r = Double(max(w, h)) * (0.28 + 0.12 * FXRand.unit(sd, i, 4)) * (0.9 + 0.1 * sin(e.ts * 1.3 + Double(i)))
                let col = cols[i]
                let g = CIFilter(name: "CIRadialGradient", parameters: [
                    "inputCenter": CIVector(x: px, y: py), "inputRadius0": 0, "inputRadius1": r,
                    "inputColor0": color(col.0, col.1, col.2, 0.9 * a), "inputColor1": color(col.0, col.1, col.2, 0),
                ])!.outputImage!
                leak = g.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: leak])
            }
            return screen(img, leak.cropped(to: area))
        case .strobe:
            // Vuruşta (dakikada 120) kısa beyaz parlama
            let ph = (e.ts * 2).truncatingRemainder(dividingBy: 1)
            let env = exp(-ph * 9)
            return img.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 2.4 * a * env])
                .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1 - 0.6 * a * env])
        case .flicker:
            // Eski ampul gibi düzensiz parlaklık
            let f = e.ts * 12
            let n = FXRand.noise(e.seed, f, 7) * 0.6 + FXRand.noise(e.seed, f * 2.7, 8) * 0.4
            let dip = FXRand.unit(e.seed, Int(floor(e.ts * 6)), 9) < 0.12 ? -0.6 : 0
            return img.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: a * (0.8 * n + dip)])
        default:
            return img
        }
    }

    // MARK: Bulanıklık

    static func blur(_ k: BrollEffectKind, _ img: CIImage, _ e: FXEnv) -> CIImage {
        let a = e.amount
        let area = img.extent
        let src = edgeSource(img, e)
        let c = CGPoint(x: area.midX, y: area.midY)
        let crop = e.cover ? area : area.insetBy(dx: -0.08 * e.ref, dy: -0.08 * e.ref)
        switch k {
        case .blur:
            let sigma = 0.035 * e.ref * CGFloat(a)
            if sigma < 6 { return src.applyingGaussianBlur(sigma: Double(sigma)).cropped(to: crop) }
            return softBlur(src, area: crop, sigma: sigma, down: sigma > 16 ? 0.25 : 0.5).cropped(to: crop)
        case .motionBlur:
            let d: CGFloat = 0.5
            let small = src.transformed(by: CGAffineTransform(scaleX: d, y: d))
            let r = 0.045 * e.ref * CGFloat(a) * d
            return small.applyingFilter("CIMotionBlur", parameters: [kCIInputRadiusKey: r, kCIInputAngleKey: 0])
                .transformed(by: CGAffineTransform(scaleX: 1 / d, y: 1 / d)).cropped(to: crop)
        case .zoomBlur:
            return src.applyingFilter("CIZoomBlur", parameters: [kCIInputCenterKey: CIVector(cgPoint: c),
                                                                 kCIInputAmountKey: 0.035 * e.ref * CGFloat(a)])
                .cropped(to: crop)
        case .spinBlur:
            let d: CGFloat = 0.5
            let n = 9
            let span = 0.16 * a
            var acc = CIImage.empty()
            let smallArea = area.applying(CGAffineTransform(scaleX: d, y: d))
            let small = src.transformed(by: CGAffineTransform(scaleX: d, y: d))
                .cropped(to: smallArea.insetBy(dx: -0.12 * max(smallArea.width, smallArea.height), dy: -0.12 * max(smallArea.width, smallArea.height)))
            let sc = CGPoint(x: c.x * d, y: c.y * d)
            for i in 0..<n {
                let ang = span * (Double(i) / Double(n - 1) - 0.5)
                let r = small.transformed(by: CGAffineTransform(translationX: sc.x, y: sc.y).rotated(by: ang).translatedBy(x: -sc.x, y: -sc.y))
                // Kayan ortalama (toplama birleştirmesi kenarlarda boşluk bırakıyordu)
                acc = i == 0 ? r : acc.applyingFilter("CIDissolveTransition", parameters: [kCIInputTargetImageKey: r, kCIInputTimeKey: 1.0 / Double(i + 1)])
            }
            let big = acc.cropped(to: crop.applying(CGAffineTransform(scaleX: d, y: d)))
                .transformed(by: CGAffineTransform(scaleX: 1 / d, y: 1 / d))
            // Ortası keskin kalır
            let rr = 0.5 * Double(min(area.width, area.height))
            let mask = CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": CIVector(cgPoint: c), "inputRadius0": rr * 0.08, "inputRadius1": rr * 0.6,
                "inputColor0": color(0, 0, 0, 0), "inputColor1": color(1, 1, 1, 1),
            ])!.outputImage!
            return big.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: img, kCIInputMaskImageKey: mask])
                .cropped(to: crop)
        case .tiltShift:
            let b = softBlur(src, area: crop, sigma: 0.012 * e.ref + 0.03 * e.ref * CGFloat(a), down: 0.25)
            let mid = area.minY + area.height * 0.45
            let band = area.height * 0.1, ramp = area.height * 0.22
            let top = CIFilter(name: "CISmoothLinearGradient", parameters: [
                "inputPoint0": CIVector(x: 0, y: mid + band), "inputPoint1": CIVector(x: 0, y: mid + band + ramp),
                "inputColor0": color(0, 0, 0, 1), "inputColor1": color(1, 1, 1, 1),
            ])!.outputImage!
            let bottom = CIFilter(name: "CISmoothLinearGradient", parameters: [
                "inputPoint0": CIVector(x: 0, y: mid - band), "inputPoint1": CIVector(x: 0, y: mid - band - ramp),
                "inputColor0": color(0, 0, 0, 1), "inputColor1": color(1, 1, 1, 1),
            ])!.outputImage!
            let mask = top.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: bottom])
            let sharp = img.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1 + 0.35 * a, kCIInputContrastKey: 1 + 0.06 * a])
            let soft = b.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1 + 0.35 * a])
            return soft.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: sharp, kCIInputMaskImageKey: mask])
                .cropped(to: area)
        case .sharpen:
            return src.applyingFilter("CIUnsharpMask", parameters: [kCIInputRadiusKey: 2.2 * e.ref / 1080, kCIInputIntensityKey: 1.6 * a])
                .cropped(to: area)
        default:
            return img
        }
    }

    // MARK: Stil

    static func stylize(_ k: BrollEffectKind, _ img: CIImage, _ e: FXEnv) -> CIImage {
        let a = e.amount
        let area = img.extent
        let src = edgeSource(img, e)
        let c = CIVector(x: area.midX, y: area.midY)
        func fit(_ x: CIImage) -> CIImage {
            let o = x.cropped(to: area)
            return e.cover ? o : o.applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: img])
        }
        switch k {
        case .pixelate:
            let s = max(2, 0.045 * e.ref * CGFloat(a))
            return fit(src.applyingFilter("CIPixellate", parameters: [kCIInputCenterKey: c, kCIInputScaleKey: s]))
        case .halftone:
            // Pop art: tek renk nokta ekranı (gama uzayında) resmin renkleriyle çarpılır
            let wdt = max(4, 0.016 * e.ref * CGFloat(a) + 3)
            let dots = src.applyingFilter("CILinearToSRGBToneCurve")
                .applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: 1.15])
                .applyingFilter("CIDotScreen", parameters: [kCIInputCenterKey: c, kCIInputWidthKey: wdt, kCIInputAngleKey: 0.4,
                                                            kCIInputSharpnessKey: 0.75])
                .applyingFilter("CISRGBToneCurveToLinear")
            let colour = src.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.35, kCIInputContrastKey: 1.05])
                .applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 0.35])
            let lifted = matrix(dots, r: CIVector(x: 0.85, y: 0, z: 0, w: 0), g: CIVector(x: 0, y: 0.85, z: 0, w: 0),
                                b: CIVector(x: 0, y: 0, z: 0.85, w: 0), bias: CIVector(x: 0.03, y: 0.03, z: 0.04, w: 0))
            // Miktar yalnız nokta boyunu değil efektin ağırlığını da belirler (küçük tuvalde nokta boyu alt sınıra
            // dayanıyor, kaydırıcı hiçbir şey değiştirmiyordu)
            return mix(img, fit(lifted.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: colour])),
                       min(1, 0.3 + a))
        case .comic:
            return mix(img, fit(src.applyingFilter("CIComicEffect")), a)
        case .posterize:
            let levels = (2 + 12 * pow(1 - a, 1.5)).rounded()
            let p = src.applyingFilter("CILinearToSRGBToneCurve")
                .applyingFilter("CIColorPosterize", parameters: ["inputLevels": levels])
                .applyingFilter("CISRGBToneCurveToLinear")
                .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1 + 0.25 * a])
            return fit(p)
        case .edges:
            let ed = src.applyingFilter("CIEdges", parameters: [kCIInputIntensityKey: 3 + 5 * a])
                .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.8])
            let glow = softBlur(ed, area: area, sigma: 0.006 * e.ref, down: 0.5)
            let lit = ed.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: weight(glow, 1.2)])
            let dark = matrix(img, r: CIVector(x: 1 - 0.9 * a, y: 0, z: 0, w: 0), g: CIVector(x: 0, y: 1 - 0.9 * a, z: 0, w: 0),
                              b: CIVector(x: 0, y: 0, z: 1 - 0.9 * a, w: 0))
            return addLight(dark, lit.cropped(to: area))
        case .crystallize:
            let r = max(2, 0.04 * e.ref * CGFloat(a))
            return fit(src.applyingFilter("CICrystallize", parameters: [kCIInputCenterKey: c, kCIInputRadiusKey: r]))
        case .sketch:
            // Kurşun kalem eskiz: kenar çizgileri, açık ve soluk kâğıt üstünde
            let lines = src.applyingFilter("CILinearToSRGBToneCurve")
                .applyingFilter("CILineOverlay", parameters: ["inputNRNoiseLevel": 0.05, "inputNRSharpness": 0.7,
                                                              "inputEdgeIntensity": 1.2, "inputThreshold": 0.12, "inputContrast": 40])
                .applyingFilter("CISRGBToneCurveToLinear")
            let paper = src.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0.35])
                .applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 1.1])
            return mix(img, fit(lines.composited(over: paper)), a)
        default:
            return img
        }
    }

    // MARK: Çarpıtma

    static func distort(_ k: BrollEffectKind, _ img: CIImage, _ e: FXEnv) -> CIImage {
        let a = e.amount
        let area = img.extent
        let src = edgeSource(img, e)
        let c = CIVector(x: area.midX, y: area.midY)
        let w = area.width, h = area.height
        func fit(_ x: CIImage) -> CIImage {
            let o = x.cropped(to: area)
            return e.cover ? o : o.applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: img])
        }
        switch k {
        case .mirror:
            let left = img.cropped(to: CGRect(x: area.minX, y: area.minY, width: w / 2, height: h))
            let flipped = left.transformed(by: CGAffineTransform(translationX: area.midX, y: 0).scaledBy(x: -1, y: 1).translatedBy(x: -area.midX, y: 0))
            return mix(img, flipped.composited(over: left).cropped(to: area), a)
        case .kaleidoscope:
            let ang = 0.18 * e.ts
            let kal = src.applyingFilter("CIKaleidoscope", parameters: ["inputCount": 6, kCIInputCenterKey: c, kCIInputAngleKey: ang])
            return mix(img, fit(kal), a)
        case .tile:
            let n = CGFloat(2 + Int((a * 3).rounded(.down)).clamped(0, 3))
            let base = img.cropped(to: area).transformed(by: CGAffineTransform(translationX: -area.minX, y: -area.minY))
            let f = CIFilter.affineTile()
            f.inputImage = base
            f.transform = CGAffineTransform(scaleX: 1 / n, y: 1 / n)
            let tiled = (f.outputImage ?? base).transformed(by: CGAffineTransform(translationX: area.minX, y: area.minY))
            return tiled.cropped(to: area)
        case .fisheye:
            let r = 0.62 * Double(hypot(w, h))
            return fit(src.applyingFilter("CIBumpDistortion", parameters: [kCIInputCenterKey: c, kCIInputRadiusKey: r,
                                                                            kCIInputScaleKey: 0.95 * a]))
        case .pinch:
            let r = 0.6 * Double(hypot(w, h))
            return fit(src.applyingFilter("CIPinchDistortion", parameters: [kCIInputCenterKey: c, kCIInputRadiusKey: r,
                                                                             kCIInputScaleKey: 0.75 * a]))
        case .twirl:
            let r = 0.5 * Double(min(w, h)) * 1.1
            return fit(src.applyingFilter("CITwirlDistortion", parameters: [kCIInputCenterKey: c, kCIInputRadiusKey: r,
                                                                             kCIInputAngleKey: 2.6 * .pi * a]))
        case .ripple:
            let tex = waveTexture()
            let period = 0.4 * e.ref
            let k = period / 256
            let drift = CGFloat(e.ts) * period * 0.45
            let disp = tex.transformed(by: CGAffineTransform(scaleX: k, y: k).concatenating(CGAffineTransform(translationX: drift, y: drift * 0.7)))
            let out = src.applyingFilter("CIDisplacementDistortion", parameters: ["inputDisplacementImage": disp,
                                                                                  kCIInputScaleKey: 0.7 * e.ref * CGFloat(a)])
            return fit(out)
        default:
            return img
        }
    }

    /// Kesintisiz döşenen 2B sinüs dokusu (kırmızı: y'ye, yeşil: x'e bağlı); renk yönetimi yok
    static func waveTexture() -> CIImage {
        FXCache.shared.image("wave") {
            let n = 256
            var px = [UInt8](repeating: 255, count: n * n * 4)
            for y in 0..<n {
                for x in 0..<n {
                    let fy = Double(y) / Double(n), fx = Double(x) / Double(n)
                    let r = 0.5 + 0.5 * sin(2 * .pi * (fy + 0.15 * sin(2 * .pi * fx)))
                    let g = 0.5 + 0.5 * sin(2 * .pi * (fx + 0.15 * sin(2 * .pi * fy)))
                    let o = (y * n + x) * 4
                    px[o] = UInt8(max(0, min(255, (r * 255).rounded())))
                    px[o + 1] = UInt8(max(0, min(255, (g * 255).rounded())))
                    px[o + 2] = 128
                }
            }
            let data = Data(px)
            let tile = CIImage(bitmapData: data, bytesPerRow: n * 4, size: CGSize(width: n, height: n), format: .RGBA8, colorSpace: nil)
            let f = CIFilter.affineTile()
            f.inputImage = tile
            f.transform = .identity
            return f.outputImage ?? tile.clampedToExtent()
        }
    }

    // MARK: Retro

    static func retro(_ k: BrollEffectKind, _ img: CIImage, _ e: FXEnv) -> CIImage {
        let a = e.amount
        let area = img.extent
        let src = edgeSource(img, e)
        let w = area.width, h = area.height
        switch k {
        case .rgbSplit:
            return rgbShift(img, src, area: area, dx: 0.03 * e.ref * CGFloat(a), dy: 0.005 * e.ref * CGFloat(a))
        case .glitch:
            return glitch(img, src, e)
        case .vhs:
            return vhs(img, src, e)
        case .scanlines:
            let pitch = max(4, (e.ref / 180).rounded())
            let lines = CIFilter(name: "CIStripesGenerator", parameters: [
                kCIInputCenterKey: CIVector(x: 0, y: 0), "inputColor0": color(0, 0, 0, 0.55 * a), "inputColor1": color(0, 0, 0, 0),
                kCIInputWidthKey: pitch / 2, kCIInputSharpnessKey: 0.35,
            ])!.outputImage!.transformed(by: CGAffineTransform(rotationAngle: .pi / 2)).cropped(to: area)
            let lifted = img.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 0.35 * a])
            return lines.applyingFilter("CISourceAtopCompositing", parameters: [kCIInputBackgroundImageKey: lifted])
        case .filmGrain:
            let frame = Int(floor(e.ts * 24))
            return grain(img, e, frame: frame, strength: 0.26 * a, size: e.ref / 900)
        case .oldFilm:
            return oldFilm(img, src, e)
        case .letterbox:
            let target = w / 2.39
            let bar = max(0, (h - target) / 2) * CGFloat(a)
            guard bar >= 0.5 else { return img }
            let black = CIImage(color: color(0, 0, 0, 1))
            let top = black.cropped(to: CGRect(x: area.minX, y: area.maxY - bar, width: w, height: bar))
            let bottom = black.cropped(to: CGRect(x: area.minX, y: area.minY, width: w, height: bar))
            let bars = top.composited(over: bottom)
            return bars.applyingFilter("CISourceAtopCompositing", parameters: [kCIInputBackgroundImageKey: img])
        default:
            return img
        }
    }

    static func rgbShift(_ img: CIImage, _ src: CIImage, area: CGRect, dx: CGFloat, dy: CGFloat) -> CIImage {
        let r = matrix(src, r: CIVector(x: 1, y: 0, z: 0, w: 0), g: CIVector(x: 0, y: 0, z: 0, w: 0),
                       b: CIVector(x: 0, y: 0, z: 0, w: 0))
            .transformed(by: CGAffineTransform(translationX: -dx, y: dy))
        let g = matrix(src, r: CIVector(x: 0, y: 0, z: 0, w: 0), g: CIVector(x: 0, y: 1, z: 0, w: 0),
                       b: CIVector(x: 0, y: 0, z: 0, w: 0))
        let b = matrix(src, r: CIVector(x: 0, y: 0, z: 0, w: 0), g: CIVector(x: 0, y: 0, z: 0, w: 0),
                       b: CIVector(x: 0, y: 0, z: 1, w: 0))
            .transformed(by: CGAffineTransform(translationX: dx, y: -dy))
        // Kanallar ayrık: en büyük değer birleştirmesi renkleri ve saydamlığı doğru toplar
        let sum = r.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: g])
            .applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: b])
        let pad = abs(dx) + abs(dy) + 2
        return sum.cropped(to: src.extent.isInfinite ? area : area.insetBy(dx: -pad, dy: -pad))
    }

    /// Renksiz, kareye göre değişen gren (yumuşak ışık karışımı)
    static func grain(_ img: CIImage, _ e: FXEnv, frame: Int, strength: Double, size: CGFloat) -> CIImage {
        let area = img.extent
        let ox = CGFloat((FXRand.unit(e.seed, frame, 11) * 4096).rounded()), oy = CGFloat((FXRand.unit(e.seed, frame, 12) * 4096).rounded())
        let s = max(1, size)
        let noise = CIFilter(name: "CIRandomGenerator")!.outputImage!
            .transformed(by: CGAffineTransform(translationX: -ox, y: -oy).concatenating(CGAffineTransform(scaleX: s, y: s)))
            .cropped(to: area)
        let k = strength
        let gray = matrix(noise, r: CIVector(x: k, y: 0, z: 0, w: 0), g: CIVector(x: k, y: 0, z: 0, w: 0),
                          b: CIVector(x: k, y: 0, z: 0, w: 0), a: CIVector(x: 0, y: 0, z: 0, w: 0),
                          bias: CIVector(x: 0.5 - k / 2, y: 0.5 - k / 2, z: 0.5 - k / 2, w: 1))
        let out = gray.applyingFilter("CISoftLightBlendMode", parameters: [kCIInputBackgroundImageKey: img])
        return out.applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: img])
    }

    static func glitch(_ img: CIImage, _ src: CIImage, _ e: FXEnv) -> CIImage {
        let a = e.amount
        let area = img.extent
        let w = area.width, h = area.height
        let frame = Int(floor(e.ts * 14))
        let sd = e.seed
        let burst = FXRand.unit(sd, frame, 21)
        let strong = burst < 0.7
        let k = CGFloat(a) * (strong ? 1.4 : 0.5)
        var out = rgbShift(img, src, area: area, dx: e.ref * 0.022 * k * CGFloat(FXRand.signed(sd, frame, 22) >= 0 ? 1 : -1),
                           dy: 0)
        let slices = strong ? 5 + Int(FXRand.unit(sd, frame, 23) * 4) : 2
        for i in 0..<slices {
            let y = area.minY + h * CGFloat(FXRand.unit(sd, frame * 31 + i, 24))
            let sh = h * CGFloat(0.015 + 0.09 * pow(FXRand.unit(sd, frame * 31 + i, 25), 1.5))
            let sv = FXRand.signed(sd, frame * 31 + i, 26)
            let dx = w * 0.07 * k * CGFloat((sv >= 0 ? 1 : -1) * (0.3 + 0.7 * abs(sv)))
            let strip = CGRect(x: area.minX, y: y, width: w, height: sh)
            var piece = src.cropped(to: strip.offsetBy(dx: -dx, dy: 0).insetBy(dx: -abs(dx), dy: 0))
                .transformed(by: CGAffineTransform(translationX: dx, y: 0))
            if FXRand.unit(sd, frame * 31 + i, 27) < 0.3 {
                let cyan = FXRand.unit(sd, frame * 31 + i, 28) < 0.5
                piece = matrix(piece, r: CIVector(x: cyan ? 0.2 : 1.2, y: 0, z: 0, w: 0), g: CIVector(x: 0, y: cyan ? 1.1 : 0.3, z: 0, w: 0),
                               b: CIVector(x: 0, y: 0, z: cyan ? 1.2 : 1.1, w: 0))
            }
            out = piece.cropped(to: strip.intersection(area)).composited(over: out)
        }
        return out.cropped(to: area)
    }

    static func vhs(_ img: CIImage, _ src: CIImage, _ e: FXEnv) -> CIImage {
        let a = e.amount
        let area = img.extent
        let w = area.width, h = area.height
        let frame = Int(floor(e.ts * 30))
        let sd = e.seed
        // Yumuşak, renk taşan görüntü
        let d: CGFloat = 0.5
        let soft = src.transformed(by: CGAffineTransform(scaleX: d, y: d))
            .applyingFilter("CIMotionBlur", parameters: [kCIInputRadiusKey: 0.004 * e.ref * d * CGFloat(1 + a), kCIInputAngleKey: 0])
            .transformed(by: CGAffineTransform(scaleX: 1 / d, y: 1 / d))
        var x = rgbShift(img, soft, area: area, dx: 0.006 * e.ref * CGFloat(a), dy: 0)
        x = x.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1 - 0.1 * a, kCIInputContrastKey: 1 - 0.05 * a,
                                                              kCIInputBrightnessKey: 0])
        x = matrix(x, r: CIVector(x: 1.03, y: 0, z: 0, w: 0), g: CIVector(x: 0, y: 1.0, z: 0, w: 0), b: CIVector(x: 0, y: 0, z: 1.06, w: 0),
                   bias: CIVector(x: 0.01 * a, y: 0.005 * a, z: 0.02 * a, w: 0))
        // Kayma bandı: aşağı doğru yavaşça iner, içinde satırlar yana kayar ve kar
        let bandH = h * 0.07
        let by = area.maxY - CGFloat(((e.ts * 0.18 + FXRand.unit(sd, 0, 31)).truncatingRemainder(dividingBy: 1))) * (h + bandH)
        let band = CGRect(x: area.minX, y: by, width: w, height: bandH).intersection(area)
        if !band.isNull, band.height > 1 {
            let dx = 0.02 * e.ref * CGFloat(a) * CGFloat(FXRand.signed(sd, frame, 32))
            let shifted = x.clampedToExtent().transformed(by: CGAffineTransform(translationX: dx, y: 0)).cropped(to: band)
            let ox = CGFloat((FXRand.unit(sd, frame, 33) * 2048).rounded())
            let snow = CIFilter(name: "CIRandomGenerator")!.outputImage!
                .transformed(by: CGAffineTransform(translationX: -ox, y: 0).concatenating(CGAffineTransform(scaleX: 6, y: 1)))
            let snowGray = matrix(snow, r: CIVector(x: 0.6 * a, y: 0, z: 0, w: 0), g: CIVector(x: 0.6 * a, y: 0, z: 0, w: 0),
                                  b: CIVector(x: 0.6 * a, y: 0, z: 0, w: 0), a: CIVector(x: 0, y: 0, z: 0, w: 0)).cropped(to: band)
            x = shifted.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: snowGray]).cropped(to: band).composited(over: x)
        }
        // Alt kenarda sürekli titreyen ince bozuk şerit
        let bottom = CGRect(x: area.minX, y: area.minY, width: w, height: h * 0.025)
        let bdx = 0.03 * e.ref * CGFloat(a) * CGFloat(FXRand.signed(sd, frame, 34))
        let tear = x.clampedToExtent().transformed(by: CGAffineTransform(translationX: bdx, y: 0)).cropped(to: bottom)
        x = tear.composited(over: x)
        // Satır çizgileri
        let lines = CIFilter(name: "CIStripesGenerator", parameters: [
            kCIInputCenterKey: CIVector(x: 0, y: 0), "inputColor0": color(0, 0, 0, 0.22 * a), "inputColor1": color(0, 0, 0, 0),
            kCIInputWidthKey: max(1.5, e.ref / 540), kCIInputSharpnessKey: 0.3,
        ])!.outputImage!.transformed(by: CGAffineTransform(rotationAngle: .pi / 2)).cropped(to: area)
        x = lines.composited(over: x)
        x = grain(x.cropped(to: area), e, frame: frame, strength: 0.08 * a, size: e.ref / 700)
        return x.applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: img]).cropped(to: area)
    }

    static func oldFilm(_ img: CIImage, _ src: CIImage, _ e: FXEnv) -> CIImage {
        let a = e.amount
        let area = img.extent
        let w = area.width, h = area.height
        let frame = Int(floor(e.ts * 18))
        let sd = e.seed
        // Kamera kapısı titremesi (kenarlar uzatılmış kaynaktan, boşluk kalmaz)
        let wy = CGFloat(FXRand.signed(sd, frame, 41)) * 0.003 * e.ref * CGFloat(a)
        let wx = CGFloat(FXRand.signed(sd, frame, 42)) * 0.0015 * e.ref * CGFloat(a)
        var x = (e.cover ? src.transformed(by: CGAffineTransform(translationX: wx, y: wy)).cropped(to: area)
                         : img.transformed(by: CGAffineTransform(translationX: wx, y: wy)))
        x = x.applyingFilter("CISepiaTone", parameters: [kCIInputIntensityKey: 0.75 * a])
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1 - 0.35 * a, kCIInputContrastKey: 1 + 0.1 * a])
        let flick = FXRand.noise(sd, e.ts * 14, 43) * 0.22 * a
        x = x.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: flick - 0.1 * a])
        let ext = x.extent
        // Çizikler
        var marks = CIImage.empty()
        let scratchCount = Int(FXRand.unit(sd, frame, 44) * 3.0)
        for i in 0..<scratchCount {
            let sx = ext.minX + ext.width * CGFloat(FXRand.unit(sd, frame * 7 + i, 45))
            let sw = max(1, e.ref / 900) * CGFloat(1 + FXRand.unit(sd, frame * 7 + i, 46))
            let bright = FXRand.unit(sd, frame * 7 + i, 47) < 0.6
            let line = CIImage(color: bright ? color(1, 0.96, 0.85, 0.35 * a) : color(0.05, 0.03, 0.0, 0.4 * a))
                .cropped(to: CGRect(x: sx, y: ext.minY, width: sw, height: ext.height))
            marks = line.composited(over: marks)
        }
        // Toz
        let dust = 2 + Int(FXRand.unit(sd, frame, 48) * 6)
        for i in 0..<dust {
            let px = ext.minX + ext.width * CGFloat(FXRand.unit(sd, frame * 13 + i, 49))
            let py = ext.minY + ext.height * CGFloat(FXRand.unit(sd, frame * 13 + i, 50))
            let r = Double(e.ref) * (0.0015 + 0.004 * FXRand.unit(sd, frame * 13 + i, 51))
            let speck = CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": CIVector(x: px, y: py), "inputRadius0": r * 0.4, "inputRadius1": r,
                "inputColor0": color(0.04, 0.03, 0.02, 0.75 * a), "inputColor1": color(0.04, 0.03, 0.02, 0),
            ])!.outputImage!.cropped(to: CGRect(x: px - CGFloat(r), y: py - CGFloat(r), width: CGFloat(2 * r), height: CGFloat(2 * r)))
            marks = speck.composited(over: marks)
        }
        x = marks.cropped(to: ext).applyingFilter("CISourceAtopCompositing", parameters: [kCIInputBackgroundImageKey: x])
        // Kenar kararması
        let rr = 0.5 * Double(max(w, h))
        let vig = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": CIVector(x: 0, y: 0), "inputRadius0": rr * 0.5, "inputRadius1": rr * 1.1,
            "inputColor0": color(0, 0, 0, 0), "inputColor1": color(0.05, 0.02, 0, 0.75 * a),
        ])!.outputImage!.transformed(by: CGAffineTransform(scaleX: w >= h ? 1 : w / h, y: w >= h ? h / w : 1)
            .concatenating(CGAffineTransform(translationX: area.midX, y: area.midY))).cropped(to: ext)
        x = vig.applyingFilter("CISourceAtopCompositing", parameters: [kCIInputBackgroundImageKey: x])
        return grain(x, e, frame: frame, strength: 0.42 * a, size: e.ref / 650)
    }
}

private extension Int {
    func clamped(_ lo: Int, _ hi: Int) -> Int { Swift.max(lo, Swift.min(hi, self)) }
}

// MARK: - Hareket

private enum FXMotion {
    /// Bir andaki dönüşüm. Uzunluklar piksel (y yukarı), açılar radyan.
    struct Pose {
        var s = 1.0, sx = 1.0, sy = 1.0, rot = 0.0, dx = 0.0, dy = 0.0, yaw = 0.0, pitch = 0.0
        var isIdentity: Bool {
            abs(s - 1) < 1e-6 && abs(sx - 1) < 1e-6 && abs(sy - 1) < 1e-6 && abs(rot) < 1e-7 && abs(dx) < 1e-4 && abs(dy) < 1e-4
                && abs(yaw) < 1e-7 && abs(pitch) < 1e-7
        }
        var hasPerspective: Bool { abs(yaw) > 1e-6 || abs(pitch) > 1e-6 }
    }

    static func run(_ k: BrollEffectKind, _ img: CIImage, _ e: FXEnv) -> CIImage {
        let E = img.extent
        let region = e.cover ? E.intersection(e.canvasRect) : (e.content.map { $0.intersection(E) } ?? E)
        guard !region.isNull, region.width >= 1, region.height >= 1 else { return img }
        let p = pose(k, e, item: region)
        if p.isIdentity { return img }
        return place(img, p, e, region: region)
    }

    /// Hareketin zaman eğrisi: cover iken yer değiştirmeler tuvalin içinde kalacak kadar küçüktür
    static func pose(_ k: BrollEffectKind, _ e: FXEnv, item E: CGRect) -> Pose {
        let a = e.amount
        let W = Double(e.canvas.width), H = Double(e.canvas.height)
        let u = FXEase.c01(e.ts / e.duration)       // öğe boyunca 0…1
        func entry(_ secs: Double) -> Double { FXEase.c01(e.ts / secs) }
        var p = Pose()
        switch k {
        case .zoomIn:
            p.s = 1 + 0.45 * a * FXEase.inOutCubic(u)
        case .zoomOut:
            p.s = 1 + 0.45 * a * (1 - FXEase.inOutCubic(u))
        case .punchZoom:
            // Hızla içeri vurur, hafif taşıp oturur
            p.s = 1 + 0.32 * a * FXEase.outBack(entry(0.32), 2.2)
        case .slowPush:
            p.s = 1 + 0.14 * a * u
            p.dy = -0.025 * H * a * u
        case .rotate:
            p.rot = -(8 * .pi / 180) * a * (2 * u - 1)
        case .zoomRotate:
            let q = FXEase.inOutCubic(u)
            p.s = 1 + 0.55 * a * q
            p.rot = -(24 * .pi / 180) * a * q
        case .shake:
            let f = e.ts * 16
            p.dx = 0.022 * W * a * (FXRand.noise(e.seed, f, 1) * 0.75 + FXRand.noise(e.seed, f * 2.3, 2) * 0.25)
            p.dy = 0.022 * H * a * (FXRand.noise(e.seed, f, 3) * 0.75 + FXRand.noise(e.seed, f * 2.3, 4) * 0.25)
            p.rot = (1.4 * .pi / 180) * a * FXRand.noise(e.seed, f * 0.8, 5)
        case .handheld:
            let f = e.ts * 0.45
            p.dx = 0.018 * W * a * (FXRand.noise(e.seed, f, 1) * 0.8 + FXRand.noise(e.seed, f * 3.1, 2) * 0.2)
            p.dy = 0.016 * H * a * (FXRand.noise(e.seed, f * 1.1, 3) * 0.8 + FXRand.noise(e.seed, f * 2.9, 4) * 0.2)
            p.rot = (0.9 * .pi / 180) * a * FXRand.noise(e.seed, f * 0.9, 5)
            p.s = 1 + 0.015 * a * (FXRand.noise(e.seed, f * 0.5, 6) + 1)
        case .pulse:
            // Dakikada 120 vuruş: her vuruşta kısa bir büyüme
            let ph = (e.ts * 2).truncatingRemainder(dividingBy: 1)
            p.s = 1 + 0.16 * a * exp(-ph * 7) * min(1, ph * 30 + 0.2)
        case .swing:
            p.rot = (7 * .pi / 180) * a * sin(2 * .pi * e.ts / 1.8)
        case .bounceIn:
            let q = 1 - FXEase.outBounce(entry(1.1))
            p.dy = (e.cover ? 0.22 * H : max(Double(e.canvasRect.maxY - E.minY), Double(E.height)) + 0.02 * H) * a * q
        case .popIn:
            let q = FXEase.outBack(entry(0.5), 2.0)
            p.s = e.cover ? 1 + 0.5 * a * (1 - q) : max(0.001, 1 - a * (1 - q))
        case .slideInLeft, .slideInRight, .slideInTop, .slideInBottom:
            let q = 1 - FXEase.outQuint(entry(0.75))
            let horizontal = k == .slideInLeft || k == .slideInRight
            let dist: Double
            if e.cover {
                dist = (horizontal ? 0.3 * W : 0.3 * H) * a
            } else {
                switch k {
                case .slideInLeft: dist = Double(E.maxX - e.canvasRect.minX) * a + 0.01 * W
                case .slideInRight: dist = Double(e.canvasRect.maxX - E.minX) * a + 0.01 * W
                case .slideInTop: dist = Double(e.canvasRect.maxY - E.minY) * a + 0.01 * H
                default: dist = Double(E.maxY - e.canvasRect.minY) * a + 0.01 * H
                }
            }
            switch k {
            case .slideInLeft: p.dx = -dist * q
            case .slideInRight: p.dx = dist * q
            case .slideInTop: p.dy = dist * q
            default: p.dy = -dist * q
            }
        case .tilt:
            p.yaw = (13 * .pi / 180) * a * sin(2 * .pi * e.ts / 4.2)
            p.pitch = (8 * .pi / 180) * a * sin(2 * .pi * e.ts / 5.6 + 1.1)
        case .flip3D:
            let q = 1 - FXEase.outCubic(entry(0.85))
            p.yaw = (e.cover ? 55 : 88) * .pi / 180 * a * q
        case .wobble:
            let ph = 2 * .pi * e.ts * 2.2
            let amp = 0.11 * a * (0.55 + 0.45 * abs(sin(.pi * e.ts * 0.5)))
            p.sx = 1 + amp * sin(ph)
            p.sy = 1 - amp * sin(ph)
        case .spinIn:
            let q = FXEase.outCubic(entry(0.9))
            p.rot = 2 * .pi * a * (1 - q)
            if !e.cover { p.s = max(0.001, 1 - a * (1 - q)) }
        case .drift:
            p.dx = 0.05 * W * a * (2 * u - 1)
            p.s = 1 + 0.03 * a
        default:
            break
        }
        return p
    }

    /// Duruşu uygular; cover iken bölgeyi örtmeye yetecek en küçük büyütmeyi ekler
    static func place(_ img: CIImage, _ p: Pose, _ e: FXEnv, region R: CGRect) -> CIImage {
        let E = img.extent
        let c = CGPoint(x: R.midX, y: R.midY)   // cover: tuvalin ortası; değilse içeriğin ortası
        // Ana parçada kenar pikselleri 2 px uzatılır: döndürmede kenar yumuşatması boşluk bırakmaz
        let src = e.cover ? img.clampedToExtent().cropped(to: E.insetBy(dx: -2, dy: -2)) : img
        if !p.hasPerspective {
            var S = p.s
            if e.cover { S = max(S, minCoverScale(p, E: E, R: R, c: c)) }
            let t = CGAffineTransform(translationX: c.x + CGFloat(p.dx), y: c.y + CGFloat(p.dy))
                .rotated(by: CGFloat(p.rot))
                .scaledBy(x: CGFloat(S * p.sx), y: CGFloat(S * p.sy))
                .translatedBy(x: -c.x, y: -c.y)
            return src.transformed(by: t)
        }
        // 3B: köşeler döndürülüp perspektifle yansıtılır
        func quad(_ S: Double) -> [CGPoint] { corners(of: src.extent, p, c: c, S: S, depthRef: max(E.width, E.height)) }
        var S = max(0.001, p.s)
        if e.cover {
            let target = R.insetBy(dx: -1, dy: -1)
            let pts = [CGPoint(x: target.minX, y: target.minY), CGPoint(x: target.maxX, y: target.minY),
                       CGPoint(x: target.maxX, y: target.maxY), CGPoint(x: target.minX, y: target.maxY)]
            func covers(_ s: Double) -> Bool { let q = quad(s); return pts.allSatisfy { inside($0, q) } }
            if !covers(S) {
                var lo = S, hi = max(S, 1) * 2
                var n = 0
                while !covers(hi) && n < 8 { hi *= 2; n += 1 }
                for _ in 0..<24 { let m = (lo + hi) / 2; if covers(m) { hi = m } else { lo = m } }
                S = hi
            }
        }
        let q = quad(S)   // sol alt, sağ alt, sağ üst, sol üst
        return src.applyingFilter("CIPerspectiveTransform", parameters: [
            "inputBottomLeft": CIVector(cgPoint: q[0]), "inputBottomRight": CIVector(cgPoint: q[1]),
            "inputTopRight": CIVector(cgPoint: q[2]), "inputTopLeft": CIVector(cgPoint: q[3]),
        ])
    }

    /// Döndürme/kaydırma/eksen ölçeği varken R'yi E'nin dönüşmüş hâliyle örtmek için gereken en küçük ölçek
    static func minCoverScale(_ p: Pose, E: CGRect, R: CGRect, c: CGPoint) -> Double {
        let pureScale = abs(p.rot) < 1e-7 && abs(p.dx) < 1e-4 && abs(p.dy) < 1e-4 && abs(p.sx - p.sy) < 1e-7
        let m: CGFloat = pureScale ? 0 : 1
        let T = R.insetBy(dx: -m, dy: -m)
        let cr = cos(-p.rot), sr = sin(-p.rot)
        let right = Double(E.maxX - c.x), left = Double(c.x - E.minX), top = Double(E.maxY - c.y), bottom = Double(c.y - E.minY)
        guard right > 0, left > 0, top > 0, bottom > 0 else { return 1 }
        var need = 0.0
        for q in [CGPoint(x: T.minX, y: T.minY), CGPoint(x: T.maxX, y: T.minY), CGPoint(x: T.maxX, y: T.maxY), CGPoint(x: T.minX, y: T.maxY)] {
            let x = Double(q.x - c.x) - p.dx, y = Double(q.y - c.y) - p.dy
            let vx = (x * cr - y * sr) / p.sx, vy = (x * sr + y * cr) / p.sy
            need = max(need, vx > 0 ? vx / right : -vx / left, vy > 0 ? vy / top : -vy / bottom)
        }
        return need
    }

    static func corners(of r: CGRect, _ p: Pose, c: CGPoint, S: Double, depthRef: CGFloat) -> [CGPoint] {
        let D = 2.2 * Double(depthRef)
        let cy = cos(p.yaw), sy = sin(p.yaw), cp = cos(p.pitch), sp = sin(p.pitch)
        let cr = cos(p.rot), sr = sin(p.rot)
        return [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)].map { pt in
            let x = Double(pt.x - c.x), y = Double(pt.y - c.y)
            let x1 = x * cy, z1 = x * sy
            let y2 = y * cp - z1 * sp, z2 = y * sp + z1 * cp
            let f = D / max(D * 0.05, D + z2)
            let px = x1 * f * S * p.sx, py = y2 * f * S * p.sy
            return CGPoint(x: Double(c.x) + p.dx + px * cr - py * sr, y: Double(c.y) + p.dy + px * sr + py * cr)
        }
    }

    /// Dışbükey dörtgenin içinde mi (köşeler sırayla)
    static func inside(_ pt: CGPoint, _ q: [CGPoint]) -> Bool {
        var sign = 0.0
        for i in 0..<4 {
            let a = q[i], b = q[(i + 1) % 4]
            let cr = Double((b.x - a.x) * (pt.y - a.y) - (b.y - a.y) * (pt.x - a.x))
            if abs(cr) < 1e-9 { continue }
            if sign == 0 { sign = cr > 0 ? 1 : -1 } else if (cr > 0 ? 1.0 : -1.0) != sign { return false }
        }
        return true
    }
}
