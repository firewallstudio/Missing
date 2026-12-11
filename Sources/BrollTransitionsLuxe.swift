import CoreImage
import Foundation

// MARK: - Sade geçişler (4.10.4)
//
// Reklam / moda filmi dili: ışık patlaması, titreme ve dönme yok. Hareket az, eğriler uzun ve yumuşak, parlaklık
// doğrusal ışıkta hesaplanır. Hepsi (p, variant)'tan belirlenir: paylaşılan durum yok, iş parçacığı güvenli.
// Girdiler tuval boyutunda ve opak; çıktı tuvale kırpılır (çağıran da kırpar).

extension BrollTransitions {
    /// Uçlarda hızı ve ivmesi sıfır olan eğri (smootherstep)
    static func luxeEase(_ x: Double) -> Double {
        let c = max(0, min(1, x))
        return c * c * c * (c * (c * 6 - 15) + 10)
    }

    /// Yavaş başlayıp uzun süre yavaşlayan eğri (kayan katmanlar için)
    static func luxeGlide(_ x: Double) -> Double {
        let c = max(0, min(1, x))
        return c < 0.5 ? 16 * pow(c, 5) : 1 - pow(-2 * c + 2, 5) / 2
    }

    private static func luxeGain(_ img: CIImage, _ r: Double, _ g: Double, _ b: Double) -> CIImage {
        img.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: r, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: g, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: b, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1)])
    }

    private static func luxeBlur(_ img: CIImage, _ sigma: Double, _ rect: CGRect) -> CIImage {
        sigma < 0.3 ? img : img.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: rect)
    }

    /// Merkez çevresinde ölçek ve kayma; kenarlar uzatılır (boş köşe görünmez)
    private static func luxePlace(_ img: CIImage, _ canvas: CGSize, scale s: Double = 1, dx: Double = 0, dy: Double = 0) -> CIImage {
        if abs(s - 1) < 1e-5, abs(dx) < 1e-3, abs(dy) < 1e-3 { return img }
        return img.clampedToExtent()
            .transformed(by: CGAffineTransform(translationX: -canvas.width / 2, y: -canvas.height / 2)
                .concatenating(CGAffineTransform(scaleX: s, y: s))
                .concatenating(CGAffineTransform(translationX: canvas.width / 2 + dx, y: canvas.height / 2 + dy)))
            .cropped(to: CGRect(origin: .zero, size: canvas))
    }

    private static func luxeAdd(_ a: CIImage, _ b: CIImage) -> CIImage {
        opaque(a.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: b]))
    }

    private static func luxeRamp(from p0: CGPoint, _ c0: CIColor, to p1: CGPoint, _ c1: CIColor, _ rect: CGRect) -> CIImage {
        CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: p0.x, y: p0.y), "inputColor0": c0,
            "inputPoint1": CIVector(x: p1.x, y: p1.y), "inputColor1": c1,
        ])!.outputImage!.cropped(to: rect)
    }

    private static let luxeWhite = CIColor(red: 1, green: 1, blue: 1, alpha: 1)
    private static let luxeBlack = CIColor(red: 0, green: 0, blue: 0, alpha: 1)

    // MARK: Film çözülmesi

    /// Uzun, doğrusal ışıkta çözülme. Giden kare çok hafif yaklaşır, gelen kare aynı hareketin sonunda yerine
    /// oturur; ortada parlak yerler biraz yayılır (optik baskıdaki çift pozlama gibi).
    static func filmDissolve(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        let ref = Double(min(canvas.width, canvas.height))
        let env = sin(.pi * p)
        let pa = luxePlace(a, canvas, scale: 1 + 0.028 * p * p)
        let pb = luxePlace(b, canvas, scale: 1 + 0.028 * (1 - p) * (1 - p))
        var img = dissolve(pa, pb, luxeEase(p)).cropped(to: rect)
        if env > 0.02 {
            img = img.clampedToExtent()
                .applyingFilter("CIBloom", parameters: [kCIInputRadiusKey: 0.022 * ref, kCIInputIntensityKey: 0.4 * env])
                .applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 0.08 * env])
        }
        return img.cropped(to: rect)
    }

    // MARK: Siyahtan geçiş

    /// Giden kare siyaha iner, tam ortada bir an karanlık kalır, gelen kare açılır. Kararma göze doğrusal gelsin
    /// diye doğrusal ışıkta üstel uygulanır.
    static func dipBlack(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize) -> CIImage {
        let out = p < 0.5
        let k = out ? 1 - luxeEase(p / 0.5) : luxeEase((p - 0.5) / 0.5)
        let g = pow(max(0, k), 1.7)
        let src = out ? luxePlace(a, canvas, scale: 1 + 0.02 * (p / 0.5)) : luxePlace(b, canvas, scale: 1 + 0.02 * ((1 - p) / 0.5))
        return luxeGain(src, g, g, g).cropped(to: CGRect(origin: .zero, size: canvas))
    }

    // MARK: Odak geçişi

    /// Netlik giden karede kaybolur, görüntü bulanıkken değişir, gelen karede geri gelir (objektifte odak çekme).
    static func focusPull(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        let ref = Double(min(canvas.width, canvas.height))
        let env = pow(sin(.pi * p), 1.15)
        let mix = luxeEase((p - 0.3) / 0.4)
        let pic = mix <= 0 ? a : (mix >= 1 ? b : dissolve(a, b, mix).cropped(to: rect))
        var img = luxeBlur(luxePlace(pic, canvas, scale: 1 + 0.035 * env), 0.038 * ref * env, rect)
        if env > 0.02 { img = img.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 0.16 * env]) }
        return img.cropped(to: rect)
    }

    // MARK: Parlaklık geçişi

    /// Gelen kare önce en parlak yerlerinden belirir, gölgeleri en son gelir.
    static func lumaFade(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        let ref = Double(min(canvas.width, canvas.height))
        let t = luxeEase(p)
        if t <= 0.001 { return a }
        if t >= 0.999 { return b }
        let soft = 0.55
        let thr = (1 + soft) * (1 - t) - soft
        let lum = CIVector(x: 0.2126, y: 0.7152, z: 0.0722, w: 0)
        let grey = b.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": lum, "inputGVector": lum, "inputBVector": lum, "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1)])
            .applyingFilter("CIColorClamp")
            .applyingFilter("CIGammaAdjust", parameters: ["inputPower": 0.45])
        let k = 1 / soft
        let mask = grey.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: k, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: k, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: k, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: -thr * k, y: -thr * k, z: -thr * k, w: 0)])
            .applyingFilter("CIColorClamp")
        let pb = luxePlace(b, canvas, scale: 1 + 0.02 * (1 - t))
        return pb.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: a, kCIInputMaskImageKey: luxeBlur(mask, 0.012 * ref, rect)]).cropped(to: rect)
    }

    // MARK: Yumuşak silme

    /// Geniş, yumuşak kenarlı silme; iki kare kenarla birlikte biraz kayar. `variant`: soldan, sağdan, alttan, çapraz.
    static func softWipe(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize, _ variant: Int) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        let dirs: [(Double, Double)] = [(1, 0), (-1, 0), (0, 1), (0.894, 0.447)]
        let d = dirs[abs(variant) % dirs.count]
        let e = luxeEase(p)
        // Tuvalin yön üzerindeki izdüşümü
        let corners = [CGPoint.zero, CGPoint(x: canvas.width, y: 0), CGPoint(x: 0, y: canvas.height), CGPoint(x: canvas.width, y: canvas.height)]
        let proj = corners.map { Double($0.x) * d.0 + Double($0.y) * d.1 }
        let lo = proj.min()!, hi = proj.max()!
        let feather = 0.46 * (hi - lo)
        let s = lo - feather / 2 + e * (hi - lo + feather)
        let mask = luxeRamp(from: CGPoint(x: d.0 * (s - feather / 2), y: d.1 * (s - feather / 2)), luxeWhite,
                            to: CGPoint(x: d.0 * (s + feather / 2), y: d.1 * (s + feather / 2)), luxeBlack, rect)
        let drift = 0.035 * (hi - lo)
        let pa = luxePlace(a, canvas, scale: 1.0, dx: d.0 * drift * e, dy: d.1 * drift * e)
        let pb = luxePlace(b, canvas, scale: 1.0, dx: -d.0 * drift * (1 - e), dy: -d.1 * drift * (1 - e))
        return pb.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: pa, kCIInputMaskImageKey: mask])
            .cropped(to: rect)
    }

    // MARK: Süzülme

    /// Gelen kare, gidenin üstüne süzülerek oturur; giden kare daha yavaş kayar ve kararır (derinlik), gelenin
    /// ön kenarında yumuşak bir gölge. `variant`: sağdan / soldan.
    static func glide(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize, _ variant: Int) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        let W = Double(canvas.width)
        let dir: Double = abs(variant) % 2 == 0 ? 1 : -1
        let e = luxeGlide(p)
        if e <= 0.0005 { return a }
        if e >= 0.9995 { return b }
        let dim = 1 - 0.38 * e
        let pa = luxeGain(luxePlace(a, canvas, scale: 1 - 0.0 * e, dx: -dir * 0.26 * W * e), dim, dim, dim)
        let off = dir * (1 - e) * W
        let pb = b.transformed(by: CGAffineTransform(translationX: off, y: 0))
        // Gölge: gelen karenin ön kenarının hemen dışında
        let edge = dir > 0 ? off : off + W
        let sw = 0.07 * W
        let alpha = 0.5 * (1 - e * e)
        let shadow = luxeRamp(from: CGPoint(x: edge, y: 0), CIColor(red: 0, green: 0, blue: 0, alpha: alpha),
                              to: CGPoint(x: edge - dir * sw, y: 0), CIColor(red: 0, green: 0, blue: 0, alpha: 0), rect)
        return pb.composited(over: shadow.composited(over: pa)).cropped(to: rect)
    }

    // MARK: Işık tülü

    /// Çözülmenin üstünden ılık, yumuşak bir ışık geçer: resim beyaza yanmaz, yalnız parlar ve yumuşar.
    static func veil(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        let ref = Double(min(canvas.width, canvas.height))
        let env = pow(sin(.pi * p), 1.3)
        let pic = dissolve(luxePlace(a, canvas, scale: 1 + 0.03 * p), luxePlace(b, canvas, scale: 1 + 0.03 * (1 - p)),
                           luxeEase((p - 0.18) / 0.64)).cropped(to: rect)
        guard env > 0.02 else { return pic }
        // Çeyrek çözünürlükte geniş hâle (büyük yarıçaplı bulanıklık ucuz olsun)
        let q = 0.25
        let small = pic.transformed(by: CGAffineTransform(scaleX: q, y: q))
        let sr = CGRect(x: 0, y: 0, width: (canvas.width * q).rounded(), height: (canvas.height * q).rounded())
        let halo = luxeBlur(small.cropped(to: sr), 0.07 * ref * q, sr).clampedToExtent().samplingLinear()
            .transformed(by: CGAffineTransform(scaleX: canvas.width / sr.width, y: canvas.height / sr.height)).cropped(to: rect)
        let k = 0.62 * env
        let lit = luxeAdd(luxeGain(halo, k, k * 0.90, k * 0.76), luxeGain(pic, 1 - 0.12 * env, 1 - 0.12 * env, 1 - 0.12 * env))
        return lit.cropped(to: rect)
    }

    // MARK: Perde

    /// Gelen kare ortadan iki yana açılır, kenarları yumuşak; giden kare biraz kararır, gelen yerine oturur.
    /// `variant`: dikey çizgiden / yatay çizgiden.
    static func curtain(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize, _ variant: Int) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        let vertical = abs(variant) % 2 == 0
        let span = Double(vertical ? canvas.width : canvas.height)
        let c = span / 2
        let e = luxeEase(p)
        if e <= 0.0005 { return a }
        if e >= 0.9995 { return b }
        let feather = 0.14 * span
        let r = -feather / 2 + e * (c + feather)
        func pt(_ v: Double) -> CGPoint { vertical ? CGPoint(x: v, y: 0) : CGPoint(x: 0, y: v) }
        let left = luxeRamp(from: pt(c - r - feather / 2), luxeBlack, to: pt(c - r + feather / 2), luxeWhite, rect)
        let right = luxeRamp(from: pt(c + r - feather / 2), luxeWhite, to: pt(c + r + feather / 2), luxeBlack, rect)
        let mask = left.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: right]).cropped(to: rect)
        let dim = 1 - 0.22 * e
        let pa = luxeGain(a, dim, dim, dim)
        let pb = luxePlace(b, canvas, scale: 1 + 0.045 * (1 - e))
        return pb.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: pa, kCIInputMaskImageKey: mask])
            .cropped(to: rect)
    }
}
