import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import Metal

// MARK: - B-roll: kare çizimi (Core Image, Metal)
//
// Önizleme, dışa aktarma, diyalogdaki küçük canlı önizlemeler ve testler aynı işlevleri kullanır:
//  • `BrollFrame.compose`: kaynağı tuvale yerleştirir (oranı yakınsa doldurarak kırpar, çok farklıysa kendisinin
//    bulanık hâlinin üstüne sığdırır) ve durağan görselde Ken Burns hareketini uygular;
//  • `BrollTransitions.render`: iki hazır kareden geçiş karesi (yalnız yerleşik Core Image süzgeçleri).
// Renk: çalışma uzayı doğrusal (extended linear sRGB), çıkış ITU-R 709. Kaynak kareler etiketlerine göre
// (etiketsizse 709 sayılır) dönüştürülür; HDR kaynaklar AVFoundation'da SDR'a eşlenmiş gelir (compositor
// `supportsHDRSourceFrames` = false).

final class BrollRenderer: @unchecked Sendable {
    static let shared = BrollRenderer()

    let context: CIContext
    let workingSpace = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!
    /// 709 etiketli karelerin renk uzayı. CGColorSpace.itur_709 değil: Core Media 709 etiketini ekran
    /// gamasıyla (≈1,96) çözer; gelen kareyle giden karede aynı uzay kullanılmazsa görüntü açılır
    let videoSpace: CGColorSpace = BrollRenderer.coreMedia709()

    static func coreMedia709() -> CGColorSpace {
        let att: [String: Any] = [
            kCVImageBufferColorPrimariesKey as String: kCVImageBufferColorPrimaries_ITU_R_709_2,
            kCVImageBufferTransferFunctionKey as String: kCVImageBufferTransferFunction_ITU_R_709_2,
            kCVImageBufferYCbCrMatrixKey as String: kCVImageBufferYCbCrMatrix_ITU_R_709_2,
        ]
        if let cs = CVImageBufferCreateColorSpaceFromAttachments(att as CFDictionary)?.takeRetainedValue() { return cs }
        return CGColorSpace(name: CGColorSpace.itur_709)!
    }
    let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

    private let lock = NSLock()
    private var stills: [String: CIImage] = [:]
    private var order: [String] = []
    /// Görsellerin boyutu (her karede dosyayı yeniden açmamak için)
    private var infos: [String: BrollStillInfo] = [:]

    private init() {
        let opts: [CIContextOption: Any] = [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!,
            .workingFormat: CIFormat.RGBAh,
            .cacheIntermediates: false,
            .name: "missing.broll",
        ]
        if let dev = MTLCreateSystemDefaultDevice() {
            context = CIContext(mtlDevice: dev, options: opts)
        } else {
            context = CIContext(options: opts)
        }
    }

    // MARK: Durağan görseller (küçültülerek çözülür, en çok 8 tanesi bellekte)

    /// Görsel; yönlendirme uygulanmış, başlangıcı (0,0). Tuvali Ken Burns payıyla örtecek kadar büyük çözülür.
    func still(_ url: URL, canvas: CGSize) -> CIImage? {
        lock.lock()
        var cachedInfo = infos[url.path]
        lock.unlock()
        if cachedInfo == nil, let i = BrollStillInfo.read(url) {
            cachedInfo = i
            lock.lock()
            if infos.count > 512 { infos.removeAll() }
            infos[url.path] = i
            lock.unlock()
        }
        guard let info = cachedInfo else { return nil }
        let need = Self.decodeSize(info.pixelSize, canvas: canvas)
        let key = url.path + "#\(need)"
        lock.lock()
        if let img = stills[key] {
            order.removeAll { $0 == key }
            order.append(key)
            lock.unlock()
            return img
        }
        lock.unlock()
        guard let cg = Self.decode(url, maxPixel: need) else { return nil }
        let img = CIImage(cgImage: cg)
        lock.lock()
        stills[key] = img
        order.append(key)
        while order.count > 8 { stills[order.removeFirst()] = nil }
        lock.unlock()
        return img
    }

    /// Ken Burns'ün en büyük yakınlaşmasında bile tuvali piksel piksel karşılayacak en uzun kenar
    static func decodeSize(_ px: CGSize, canvas: CGSize) -> Int {
        // Oranı çok farklı görsel tuvale sığdırılarak çizilir (arkası bulanık, küçük): sığdırma boyu yeter.
        // Doldurma boyuyla çözülse panorama on binlerce piksel genişlikte çözülürdü
        let scale = BrollFrame.isOffAspect(px, canvas: canvas)
            ? min(canvas.width / px.width, canvas.height / px.height) * 1.1
            : max(canvas.width / px.width, canvas.height / px.height) * 1.18
        let long = max(px.width, px.height) * min(1, scale)
        return max(64, Int((long / 64).rounded(.up)) * 64)
    }

    static func decode(_ url: URL, maxPixel: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }

    /// Önbellekleri boşalt (son B-roll düzenleyicisi kapanınca)
    func clear() {
        lock.lock()
        stills.removeAll()
        order.removeAll()
        infos.removeAll()
        lock.unlock()
        context.clearCaches()
    }

    // MARK: Çizim

    /// Bir kareyi CGImage olarak (önizleme kartları ve testler için)
    func cgImage(_ img: CIImage, size: CGSize) -> CGImage? {
        context.createCGImage(img, from: CGRect(origin: .zero, size: size), format: .RGBA8, colorSpace: srgb)
    }

    /// Kareyi video arabelleğine yazar (709 etiketiyle)
    func render(_ img: CIImage, to pb: CVPixelBuffer, size: CGSize) {
        CVBufferSetAttachment(pb, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate)
        CVBufferSetAttachment(pb, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2, .shouldPropagate)
        CVBufferSetAttachment(pb, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
        context.render(img, to: pb, bounds: CGRect(origin: .zero, size: size), colorSpace: videoSpace)
    }

    /// Video karesi: etiketine göre (etiketsizse 709) ve izin yönüne göre döndürülmüş, başlangıcı (0,0)
    static func videoImage(_ pb: CVPixelBuffer, orientation: CGImagePropertyOrientation) -> CIImage {
        let tagged = CVBufferCopyAttachment(pb, kCVImageBufferColorPrimariesKey, nil) != nil
        let img = tagged ? CIImage(cvPixelBuffer: pb)
                         : CIImage(cvPixelBuffer: pb, options: [.colorSpace: BrollRenderer.shared.videoSpace])
        let o = img.oriented(orientation)
        return o.transformed(by: CGAffineTransform(translationX: -o.extent.minX, y: -o.extent.minY))
    }

    /// İzin preferredTransform'undan yön (telefon videoları 90° / 270° döner)
    static func orientation(_ t: CGAffineTransform) -> CGImagePropertyOrientation {
        let a = t.a.rounded(), b = t.b.rounded(), c = t.c.rounded(), d = t.d.rounded()
        switch (a, b, c, d) {
        case (0, 1, -1, 0): return .right
        case (0, -1, 1, 0): return .left
        case (-1, 0, 0, -1): return .down
        case (-1, 0, 0, 1): return .upMirrored
        case (1, 0, 0, -1): return .downMirrored
        case (0, 1, 1, 0): return .leftMirrored
        case (0, -1, -1, 0): return .rightMirrored
        default: return .up
        }
    }
}

// MARK: - Yerleştirme ve Ken Burns

enum BrollFrame {
    /// Oranı çok farklı mı (sığdırılıp arkasına kendisinin bulanığı konur)
    static func isOffAspect(_ size: CGSize, canvas: CGSize) -> Bool {
        guard size.width > 0, size.height > 0 else { return false }
        let a = size.width / size.height, c = canvas.width / canvas.height
        return max(a / c, c / a) > 2.0   // 1:1 → 16:9 (1,78) hâlâ doldurulur; 9:16 → 16:9 (3,16) bulanık zeminde
    }

    /// Yumuşak hareket: doğrusal ile sinüs yumuşatmasının karışımı (uçlarda durmaz, ortada akar)
    static func ease(_ u: Double) -> Double {
        let x = max(0, min(1, u))
        return 0.35 * x + 0.65 * (0.5 - 0.5 * cos(.pi * x))
    }

    /// Kaynağı tuvale yerleştirir. `motion` nil: video (hareketsiz); `u`: parçadaki ilerleme (0…1)
    static func compose(_ img: CIImage, canvas: CGSize, motion: BrollMotion?, u: Double) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        let w = img.extent.width, h = img.extent.height
        guard w > 0, h > 0 else { return CIImage(color: .black).cropped(to: rect) }
        let e = ease(u)
        if isOffAspect(img.extent.size, canvas: canvas) {
            // Arka: doldurarak, küçük ölçekte bulanık, biraz karartılmış. Ön: sığdırarak, hafif yakınlaşma
            let fill = max(canvas.width / w, canvas.height / h)
            let k = 1.0 / 8
            let bgT = CGAffineTransform(translationX: -w / 2, y: -h / 2)
                .concatenating(CGAffineTransform(scaleX: fill * k, y: fill * k))
                .concatenating(CGAffineTransform(translationX: canvas.width * k / 2, y: canvas.height * k / 2))
            let bg = img.transformed(by: bgT).clampedToExtent()
                .applyingGaussianBlur(sigma: 7)
                .cropped(to: CGRect(x: 0, y: 0, width: canvas.width * k, height: canvas.height * k))
                .samplingLinear()
                .transformed(by: CGAffineTransform(scaleX: 1 / k, y: 1 / k))
                .applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: -0.06, kCIInputSaturationKey: 1.15])
                .applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: -0.7])
                .clampedToExtent().cropped(to: rect)
            var z = 1.0
            if let m = motion {
                switch m {
                case .zoomOut: z = 1.06 - 0.06 * e
                case .still: z = 1
                default: z = 1 + 0.06 * e
                }
            }
            let fit = min(canvas.width / w, canvas.height / h) * z
            let fg = img.transformed(by: CGAffineTransform(translationX: -w / 2, y: -h / 2)
                .concatenating(CGAffineTransform(scaleX: fit, y: fit))
                .concatenating(CGAffineTransform(translationX: canvas.width / 2, y: canvas.height / 2)))
            return fg.composited(over: bg).cropped(to: rect)
        }
        let base = max(canvas.width / w, canvas.height / h)
        var m = 1.0, dx = 0.0, dy = 0.0
        if let motion {
            let pan = 1.12
            let exX = (w * base * pan - canvas.width) / 2 * 0.92
            let exY = (h * base * pan - canvas.height) / 2 * 0.92
            switch motion {
            case .zoomIn: m = 1 + 0.13 * e
            case .zoomOut: m = 1.13 - 0.13 * e
            case .panRight: m = pan; dx = exX * (1 - 2 * e)          // kamera sağa: görüntü sola akar
            case .panLeft: m = pan; dx = -exX * (1 - 2 * e)
            case .panUp: m = pan; dy = exY * (1 - 2 * e)              // kamera yukarı: görüntü aşağı akar (y yukarı)
            case .panDown: m = pan; dy = -exY * (1 - 2 * e)
            case .still: m = 1
            }
        }
        let s = base * m
        let t = CGAffineTransform(translationX: -w / 2, y: -h / 2)
            .concatenating(CGAffineTransform(scaleX: s, y: s))
            .concatenating(CGAffineTransform(translationX: canvas.width / 2 + dx, y: canvas.height / 2 + dy))
        return img.transformed(by: t).clampedToExtent().cropped(to: rect)
    }
}

// MARK: - Geçişler

enum BrollTransitions {
    private static func smooth(_ x: Double) -> Double { let c = max(0, min(1, x)); return c * c * (3 - 2 * c) }
    private static func easeInOutCubic(_ x: Double) -> Double {
        let c = max(0, min(1, x))
        return c < 0.5 ? 4 * c * c * c : 1 - pow(-2 * c + 2, 3) / 2
    }
    private static func easeInOutQuint(_ x: Double) -> Double {
        let c = max(0, min(1, x))
        return c < 0.5 ? 16 * pow(c, 5) : 1 - pow(-2 * c + 2, 5) / 2
    }

    /// İki tuval boyutlu, opak kareden geçiş karesi. `p`: 0…1 ilerleme; `variant`: geçişin sırası (yön / desen);
    /// `frame`: kare sırası (glitch'in titremesi için)
    /// `frames`: geçişin kare sayısı (biliniyorsa; 0 = bilinmiyor). Film yanığı ışığı uçlarda buna göre 2–3 karede getirir
    static func render(_ kind: BrollTransitionKind, a: CIImage, b: CIImage, p: Double, canvas: CGSize,
                       variant: Int, frame: Int, frames: Int = 0) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        let p = max(0, min(1, p))
        let out: CIImage
        switch kind {
        case .cut: out = p < 0.5 ? a : b
        case .dissolve: out = dissolve(a, b, smooth(p))
        case .burn: out = burn(a, b, p, canvas, variant, frame, frames: frames)
        case .seamless: out = seamless(a, b, p, canvas, variant)
        case .whip: out = push(a, b, p, canvas, variant: variant, whip: true)
        case .zoom: out = zoomThrough(a, b, p, canvas)
        case .lightLeak: out = lightLeak(a, b, p, canvas, variant)
        case .flash: out = flash(a, b, p, canvas)
        case .glitch: out = glitch(a, b, p, canvas, variant, frame)
        case .spin: out = spin(a, b, p, canvas, variant)
        case .filmDissolve: out = filmDissolve(a, b, p, canvas)
        case .dipBlack: out = dipBlack(a, b, p, canvas)
        case .focusPull: out = focusPull(a, b, p, canvas)
        case .lumaFade: out = lumaFade(a, b, p, canvas)
        case .softWipe: out = softWipe(a, b, p, canvas, variant)
        case .glide: out = glide(a, b, p, canvas, variant)
        case .veil: out = veil(a, b, p, canvas)
        case .curtain: out = curtain(a, b, p, canvas, variant)
        }
        return out.cropped(to: rect)
    }

    static func dissolve(_ a: CIImage, _ b: CIImage, _ t: Double) -> CIImage {
        b.applyingFilter("CIDissolveTransition", parameters: [kCIInputImageKey: a, kCIInputTargetImageKey: b, kCIInputTimeKey: t])
    }

    private static func tint(_ mask: CIImage, _ r: Double, _ g: Double, _ b: Double) -> CIImage {
        mask.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: r, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: g, y: 0, z: 0, w: 0),
            "inputBVector": CIVector(x: b, y: 0, z: 0, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 1),
        ])
    }

    /// Toplama (ışık ekleme). CIAdditionCompositing alfayı da topluyor (2'ye çıkıp soluk görüntü veriyordu);
    /// renkler toplanır, alfa 1'e sabitlenir (tüm katmanlar opak). Blend modları 1'de kırptığı için kullanılmıyor
    private static func add(_ a: CIImage, _ b: CIImage) -> CIImage {
        opaque(a.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: b]))
    }

    /// İki opak katmanın toplamını düzelt: toplamın alfası 2, renk matrisi önce alfaya böldüğü için
    /// renk 2 ile çarpılır, alfa 1'e sabitlenir
    static func opaque(_ i: CIImage) -> CIImage {
        i.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 2, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 2, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 2, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0), "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 1)])
    }

    private static func matrix(_ i: CIImage, _ r: Double, _ g: Double, _ b: Double, bias: Double = 0) -> CIImage {
        i.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: r, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: g, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: b, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: bias, y: bias, z: bias, w: 0)])
    }

    // MARK: Film yanığı (4.9.0: sıcak anamorfik ışık süpürmesi)

    private static let linSpace = CGColorSpace(name: CGColorSpace.linearSRGB)!
    private static func lc(_ c: (Double, Double, Double), _ k: Double = 1) -> CIColor {
        CIColor(red: c.0 * k, green: c.1 * k, blue: c.2 * k, colorSpace: linSpace)!
    }

    /// Kenar kapısı: süpürme temiz resimle karıştırılır, ilk ve son geçiş karesi A / B'ye çok yakın kalır (kısa
    /// geçişte tek karelik sıçrama olmasın). Kare sayısı biliniyorsa ışık her uçta 2–3 karede gelir / gider
    /// (k = 1: %2, k = 2: %46, k = 3: tam); bilinmiyorsa p'ye bağlı dar bir kapı
    static func burnGate(_ p: Double, _ frames: Int) -> Double {
        if frames > 0 {
            let n = Double(frames)
            func edge(_ k: Double) -> Double { pow(smooth((k - 0.4) / 2.6), 2) }
            return min(edge(p * n), edge((1 - p) * n))
        }
        return min(pow(smooth((p - 0.15) / 0.15), 1.5), pow(smooth((0.85 - p) / 0.15), 1.5))
    }

    /// Gauss düşüşlü yumuşak ışık; sx / sy ile basık (anamorfik çizgi)
    private static func glow(_ c: CGPoint, _ r: Double, _ col: (Double, Double, Double), _ k: Double, _ qr: CGRect,
                             sx: Double = 1, sy: Double = 1) -> CIImage {
        // Basık ışık küçük yarıçapla üretilip uzatılır: büyük yarıçap basılsaydı Core Image kaynağı onlarca kat
        // yüksek bir alanda hesaplıyordu (13 ms / kare)
        let m = min(sx, sy)
        return CIFilter(name: "CIGaussianGradient", parameters: [
            "inputCenter": CIVector(x: 0, y: 0), "inputRadius": r * m,
            "inputColor0": lc(col, k), "inputColor1": lc((0, 0, 0)),
        ])!.outputImage!
            .transformed(by: CGAffineTransform(scaleX: sx / m, y: sy / m).concatenating(CGAffineTransform(translationX: c.x, y: c.y)))
            .cropped(to: qr)
    }

    /// Odak dışı ışık noktası (bokeh): kenarı yumuşak, içi düz daire
    private static func disc(_ c: CGPoint, _ r: Double, _ col: (Double, Double, Double), _ k: Double, _ qr: CGRect) -> CIImage {
        CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": CIVector(x: c.x, y: c.y), "inputRadius0": r * 0.74, "inputRadius1": r,
            "inputColor0": lc(col, k), "inputColor1": lc((0, 0, 0)),
        ])!.outputImage!.cropped(to: qr)
    }

    /// Kromatik saçak: ışığın kırmızısı merkezden biraz dışarı, mavisi biraz içeri (objektif gibi)
    private static func fringe(_ light: CIImage, _ qr: CGRect, _ k: Double) -> CIImage {
        let l = light.clampedToExtent()
        func around(_ s: Double) -> CGAffineTransform {
            CGAffineTransform(translationX: -qr.midX, y: -qr.midY).concatenating(CGAffineTransform(scaleX: s, y: s))
                .concatenating(CGAffineTransform(translationX: qr.midX, y: qr.midY))
        }
        let r = matrix(l, 1, 0, 0).transformed(by: around(1 + k)).cropped(to: qr)
        let g = matrix(l, 0, 1, 0).cropped(to: qr)
        let b = matrix(l, 0, 0, 1).transformed(by: around(1 - k)).cropped(to: qr)
        return add(add(r, g), b).cropped(to: qr)
    }

    /// Resmi merkez çevresinde büyüt / kaydır (ışığa itilme)
    private static func nudge(_ img: CIImage, _ canvas: CGSize, scale s: Double, dx: Double = 0) -> CIImage {
        if abs(s - 1) < 1e-5 && abs(dx) < 1e-3 { return img }
        return img.clampedToExtent().transformed(by: CGAffineTransform(translationX: -canvas.width / 2, y: -canvas.height / 2)
            .concatenating(CGAffineTransform(scaleX: s, y: s))
            .concatenating(CGAffineTransform(translationX: canvas.width / 2 + dx, y: canvas.height / 2)))
            .cropped(to: CGRect(origin: .zero, size: canvas))
    }

    /// Resmin ışığa tepkisi: pozlama artışı ve odak kayması (çeyrek çözünürlükte bulanık kopya). İkinci değer
    /// çeyrek çözünürlükte parlak yerlerin yayılması (eşiğin üstü bulanık, sıcak renkli): çağıran ışıkla toplayıp
    /// tek seferde saçaklandırır ve büyütür
    private static func react(_ pic: CIImage, _ canvas: CGSize, _ qr: CGRect, ev: Double, soften: Double,
                              bloom: Double, tint: (Double, Double, Double), threshold: Double) -> (CIImage, CIImage?) {
        let rect = CGRect(origin: .zero, size: canvas)
        let toQ = CGAffineTransform(scaleX: qr.width / canvas.width, y: qr.height / canvas.height)
        let q = pic.transformed(by: toQ).cropped(to: qr).clampedToExtent().applyingGaussianBlur(sigma: 2.2).cropped(to: qr)
        var out = pic
        if soften > 0.01 { out = dissolve(pic, upscaled(q, qr, canvas), min(1, soften)) }
        if abs(ev) > 0.001 { out = out.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: ev]) }
        guard bloom > 0.01 else { return (out.cropped(to: rect), nil) }
        let hi = matrix(q, 1, 1, 1, bias: -threshold).applyingFilter("CIColorClamp")
            .clampedToExtent().applyingGaussianBlur(sigma: 6).cropped(to: qr)
        return (out.cropped(to: rect), matrix(hi, bloom * tint.0, bloom * tint.1, bloom * tint.2).cropped(to: qr))
    }

    /// Resim + (ışık ve yayılma, çeyrek çözünürlükte toplanır, saçaklanır, bir kez büyütülür)
    private static func finish(_ r: (CIImage, CIImage?), _ light: CIImage, _ qr: CGRect, _ canvas: CGSize, fringe k: Double) -> CIImage {
        let all = r.1.map { add(light.cropped(to: qr), $0).cropped(to: qr) } ?? light.cropped(to: qr)
        return add(r.0, upscaled(fringe(all, qr, k), qr, canvas))
    }

    private static func upscaled(_ q: CIImage, _ qr: CGRect, _ canvas: CGSize) -> CIImage {
        q.cropped(to: qr).clampedToExtent().samplingLinear()
            .transformed(by: CGAffineTransform(scaleX: canvas.width / qr.width, y: canvas.height / qr.height))
            .cropped(to: CGRect(origin: .zero, size: canvas))
    }

    /// Film yanığı: sıcak anamorfik ışık süpürmesi (4.8.0'ın kırmızı titreyen yanığının yerine). Kimliği, adı ve
    /// simgesi aynı kaldı: eski projeler ve "Karışık" bunu kullanır. Işık çeyrek çözünürlükte kurulur; her şey
    /// (variant, p, frames)'ten belirlenir, paylaşılan önbellek ya da değişken durum yok (iş parçacığı güvenli).
    /// `frame` artık kullanılmıyor (titreme yok), imza çağıranlar için aynı
    static func burn(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize, _ variant: Int, _ frame: Int,
                     frames: Int = 0) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        let gate = burnGate(p, frames)
        if gate <= 0.001 || p <= 0 || p >= 1 { return p < 0.5 ? a : b }
        let qs = CGSize(width: (canvas.width / 4).rounded(), height: (canvas.height / 4).rounded())
        let qr = CGRect(origin: .zero, size: qs)
        let out = burnSweep(a, b, p, canvas, qr, abs(variant))
        if gate < 0.999 { return dissolve(p < 0.5 ? a : b, out.cropped(to: rect), gate).cropped(to: rect) }
        return out.cropped(to: rect)
    }

    /// Süpürmenin kendisi: yatay, ince, beyaz sıcak bir çizgi ve çevresindeki kehribar hâle
    /// kareyi bir yandan öbür yana geçer; tam ortada çizginin çekirdeği resmi beyaza yakar, görüntü orada değişir.
    /// Çizginin üstünde macenta, altında camgöbeği saçak, merkezin öbür yanında objektif yansımaları (hayaletler).
    /// Resim ışığa doğru itilir, pozlaması açılır, parlak yerleri yayılır
    private static func burnSweep(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize, _ qr: CGRect, _ v: Int) -> CIImage {
        let W = qr.width, H = qr.height
        let env = pow(sin(.pi * p), 1.5)
        let hot = exp(-pow((p - 0.5) / 0.085, 2))
        let dir: Double = v % 2 == 0 ? 1 : -1
        let ys = [0.56, 0.42, 0.62, 0.38]
        // Ilık sabit hız + biraz yumuşatma: ışık ortada da akar, durmaz
        let u = 0.55 * p + 0.45 * (0.5 - 0.5 * cos(.pi * p))
        let x = dir > 0 ? -0.3 + 1.6 * u : 1.3 - 1.6 * u
        let c = CGPoint(x: x * W, y: (ys[v % ys.count] + 0.05 * (p - 0.5)) * H)
        let fl = 1 + 0.05 * sin(2 * .pi * (3.3 * p + 0.17 * Double(v)))   // yavaş nefes, titreme değil
        let m = CGPoint(x: W / 2, y: H / 2)
        var layers: [CIImage] = [
            glow(c, W * 0.75, (1.0, 0.50, 0.20), (0.22 * env + 0.7 * hot) * fl, qr),                        // geniş hâle
            glow(c, H * 0.30, (1.0, 0.62, 0.28), (0.8 * env + 1.1 * hot) * fl, qr),                         // sıcak nokta
            glow(c, W * 0.80, (1.0, 0.38, 0.08), 0.32 * env + 0.45 * hot, qr, sy: 0.16),                    // kehribar bant
            glow(c, W * 1.10, (1.0, 0.82, 0.55), (0.55 * env + 1.2 * hot) * fl, qr, sy: 0.022),            // çizgi
            glow(c, W * 0.45, (1.0, 0.95, 0.86), 0.6 * env + 1.2 * hot, qr, sy: 0.012),                     // çekirdek
            glow(CGPoint(x: c.x, y: c.y + 0.035 * H), W * 0.7, (0.55, 0.04, 0.32), 0.45 * env, qr, sy: 0.014),
            glow(CGPoint(x: c.x, y: c.y - 0.035 * H), W * 0.7, (0.04, 0.30, 0.40), 0.30 * env, qr, sy: 0.014),
        ]
        // Objektif hayaletleri: kaynaktan merkezden geçen çizgi üstünde, yumuşak renkli diskler
        let ghosts: [(Double, Double, (Double, Double, Double))] = [
            (0.35, 0.10, (0.06, 0.32, 0.36)), (0.85, 0.06, (0.50, 0.08, 0.40)), (1.30, 0.13, (0.55, 0.32, 0.06)),
        ]
        for (t, r, col) in ghosts {
            let g = CGPoint(x: m.x + (m.x - c.x) * t, y: m.y + (m.y - c.y) * t)
            layers.append(disc(g, r * H, col, 0.35 * env, qr))
        }
        var light = layers[0]
        for l in layers.dropFirst() { light = add(light, l) }
        // Resim: A ışığa itilir ve süpürmeyle biraz kayar, B aynı hareketin devamıyla yerine oturur
        let inA = smooth(p / 0.55), inB = 1 - smooth((p - 0.45) / 0.55)
        let pa = nudge(a, canvas, scale: 1 + 0.07 * inA, dx: dir * 0.025 * canvas.width * inA)
        let pb = nudge(b, canvas, scale: 1 + 0.06 * inB, dx: -dir * 0.025 * canvas.width * inB)
        let mix = smooth((p - 0.44) / 0.12)
        let pic = mix <= 0 ? pa : (mix >= 1 ? pb : dissolve(pa, pb, mix))
        let r = react(pic, canvas, qr, ev: 0.8 * env + 1.2 * hot, soften: 0.3 * env + 0.45 * hot,
                      bloom: 1.0 * env + 1.4 * hot, tint: (1, 0.7, 0.45), threshold: 0.5 - 0.25 * env)
        return finish(r, light, qr, canvas, fringe: 0.01)
    }

    /// Kesintisiz: tek bir kamera hareketi. A hızlanarak uzaklaşır ve biraz büyür, B hareketin içinde gelir,
    /// küçük bir taşmayla yerine oturur. Yön geçişten geçişe değişir (yatay, dikey, çapraz); bulanıklık hız kadar
    static func seamless(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize, _ variant: Int) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        let dirs: [(Double, Double)] = [(1, 0), (0, 1), (1, 1), (-1, 0), (0, -1), (-1, 1)]
        let d = dirs[abs(variant) % dirs.count]
        let diagonal = d.0 != 0 && d.1 != 0
        // İlerleme: ilk yarı hızlanır, ikinci yarı küçük taşmayla yavaşlar
        func travel(_ x: Double) -> Double {
            let x = max(0, min(1, x))
            if x < 0.5 { return 4 * x * x * x }
            let y = (x - 0.5) * 2 - 1, c1 = 0.9, c3 = c1 + 1
            return 0.5 + 0.5 * (1 + c3 * y * y * y + c1 * y * y)
        }
        let t = travel(p)
        let dp = 0.01
        let v = abs(travel(min(1, p + dp)) - travel(max(0, p - dp))) / (2 * dp)
        // Çaprazda kenarlar boş kalmasın: yol yarıda kalır, ortada yumuşak geçişle B'ye bağlanır
        let reach = diagonal ? 0.55 : 1.0
        let dx = d.0 * canvas.width * reach, dy = d.1 * canvas.height * reach
        let c = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
        func place(_ img: CIImage, scale k: Double, shift: Double) -> CIImage {
            img.transformed(by: CGAffineTransform(translationX: -c.x, y: -c.y)
                .concatenating(CGAffineTransform(scaleX: k, y: k))
                .concatenating(CGAffineTransform(translationX: c.x - dx * shift, y: c.y - dy * shift)))
        }
        let ka = 1 + 0.10 * min(1, t)                 // A uzaklaşırken büyür
        let kb = 1 + 0.07 * max(0, 1 - t)             // B biraz büyük gelir, oturur
        // Kenar pikseli yarı saydam olabilir (yeniden örnekleme): uzatmadan önce 2 piksel içeri kırp
        func edge(_ i: CIImage) -> CIImage { i.cropped(to: i.extent.insetBy(dx: 2, dy: 2)).clampedToExtent() }
        let la = place(a, scale: ka, shift: t)
        let lb = place(b, scale: kb, shift: t - 1)
        var both: CIImage
        if diagonal {
            let mix = smooth((p - 0.38) / 0.24)
            both = dissolve(edge(la).cropped(to: rect), edge(lb).cropped(to: rect), mix)
        } else {
            // Taşmada açılan ince şerit B'nin kenarıyla dolar
            both = lb.composited(over: la).composited(over: edge(t > 1 ? lb : la))
        }
        // Kamera: hareketin ortasında hafif yakınlaşma
        let z = 1 + 0.06 * sin(.pi * min(1, p))
        both = both.transformed(by: CGAffineTransform(translationX: -c.x, y: -c.y)
            .concatenating(CGAffineTransform(scaleX: z, y: z))
            .concatenating(CGAffineTransform(translationX: c.x, y: c.y)))
        let span = hypot(dx, dy)
        let radius = min(64, 0.016 * span * v)
        if radius > 0.5 { both = directionalBlur(both.clampedToExtent(), radius: radius, angle: atan2(dy, dx), canvas: canvas) }
        return both.cropped(to: rect)
    }

    /// Yönlü hareket bulanıklığı. CIMotionBlur yatay dışında açılarda yazının çevresinde çizgiler bırakıyor:
    /// resim döndürülür, yatay bulanıklaştırılır, geri döndürülür
    static func directionalBlur(_ img: CIImage, radius: Double, angle: Double, canvas: CGSize) -> CIImage {
        if abs(sin(angle)) < 0.001 {
            return img.applyingFilter("CIMotionBlur", parameters: [kCIInputRadiusKey: radius, kCIInputAngleKey: 0])
        }
        let c = CGAffineTransform(translationX: -canvas.width / 2, y: -canvas.height / 2)
        let to = c.concatenating(CGAffineTransform(rotationAngle: -angle))
        let back = CGAffineTransform(rotationAngle: angle).concatenating(CGAffineTransform(translationX: canvas.width / 2, y: canvas.height / 2))
        return img.transformed(by: to)
            .applyingFilter("CIMotionBlur", parameters: [kCIInputRadiusKey: radius, kCIInputAngleKey: 0])
            .transformed(by: back)
    }

    /// Kesintisiz (bir kamera hareketi gibi itme) ve hızlı kaydırma (çok hızlı, yoğun hareket bulanıklığı)
    static func push(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize, variant: Int, whip: Bool) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        let vertical = false   // hızlı kaydırma hep yatay
        let back = whip && variant % 2 == 1
        let e = whip ? easeInOutQuint(p) : easeInOutCubic(p)
        let span = vertical ? canvas.height : canvas.width
        let off = e * span * (back ? -1 : 1)
        let step = back ? -span : span
        let ta: CGAffineTransform = vertical ? CGAffineTransform(translationX: 0, y: off) : CGAffineTransform(translationX: -off, y: 0)
        let tb: CGAffineTransform = vertical ? CGAffineTransform(translationX: 0, y: off - step) : CGAffineTransform(translationX: step - off, y: 0)
        var both = b.transformed(by: tb).composited(over: a.transformed(by: ta))
        // Hız: yumuşatma eğrisinin türevi; bulanıklık hızla orantılı
        let dp = 0.01
        let v = abs((whip ? easeInOutQuint(min(1, p + dp)) - easeInOutQuint(max(0, p - dp))
                          : easeInOutCubic(min(1, p + dp)) - easeInOutCubic(max(0, p - dp))) / (2 * dp))
        let radius = (whip ? 0.085 : 0.03) * span * v
        // Kamera hareketi hissi: ortada hafif yakınlaşma
        let z = 1 + (whip ? 0.04 : 0.07) * sin(.pi * p)
        both = both.transformed(by: CGAffineTransform(translationX: -canvas.width / 2, y: -canvas.height / 2)
            .concatenating(CGAffineTransform(scaleX: z, y: z))
            .concatenating(CGAffineTransform(translationX: canvas.width / 2, y: canvas.height / 2)))
        if radius > 0.5 {
            both = both.clampedToExtent().applyingFilter("CIMotionBlur", parameters: [
                kCIInputRadiusKey: min(radius, 260), kCIInputAngleKey: vertical ? Double.pi / 2 : (whip ? 0.06 : 0)])
        }
        if whip {
            both = both.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 0.18 * pow(sin(.pi * p), 2)])
        }
        return both.cropped(to: rect)
    }

    private static func scaled(_ img: CIImage, _ s: Double, _ canvas: CGSize, rotate: Double = 0) -> CIImage {
        img.transformed(by: CGAffineTransform(translationX: -canvas.width / 2, y: -canvas.height / 2)
            .concatenating(CGAffineTransform(rotationAngle: rotate))
            .concatenating(CGAffineTransform(scaleX: s, y: s))
            .concatenating(CGAffineTransform(translationX: canvas.width / 2, y: canvas.height / 2)))
    }

    /// Yakınlaşma: giden kareye hızla dalınır, gelen kare yakından geri çekilerek oturur (yakınlaşma bulanıklığı)
    static func zoomThrough(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        let center = CIVector(x: canvas.width / 2, y: canvas.height / 2)
        let maxBlur = canvas.height * 0.024
        func stage(_ img: CIImage, _ q: Double) -> CIImage {
            let s = 1 + 0.45 * pow(q, 2.4)
            var x = scaled(img, s, canvas).clampedToExtent()
            let amt = maxBlur * pow(q, 2)
            if amt > 0.3 { x = x.applyingFilter("CIZoomBlur", parameters: [kCIInputCenterKey: center, kCIInputAmountKey: amt]) }
            return x.cropped(to: rect)
        }
        let outA = stage(a, min(1, p / 0.5))
        let inB = stage(b, min(1, max(0, (1 - p) / 0.5)))
        let mix = smooth((p - 0.40) / 0.20)
        // Hafif ışık (en çok +0,3 EV): bulanıklık etkiyi taşır, resim ortada da okunur
        let ev = 0.3 * pow(sin(.pi * p), 2)
        let img = mix <= 0 ? outA : (mix >= 1 ? inB : dissolve(outA, inB, mix))
        return img.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: ev])
    }

    /// Dönme: giden kare dönerek ve büyüyerek uzaklaşır, gelen kare ters yönden dönerek oturur
    static func spin(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize, _ variant: Int) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        let dir = variant % 2 == 0 ? 1.0 : -1.0
        let maxA = 0.62
        func cover(_ ang: Double) -> Double {
            let c = abs(cos(ang)), s = abs(sin(ang)), W = canvas.width, H = canvas.height
            return max((W * c + H * s) / W, (W * s + H * c) / H)
        }
        let center = CIVector(x: canvas.width / 2, y: canvas.height / 2)
        func stage(_ img: CIImage, _ q: Double, sign: Double) -> CIImage {
            let ang = dir * sign * maxA * pow(q, 2.2)
            let s = cover(ang) * (1 + 0.12 * pow(q, 2))
            var x = scaled(img, s, canvas, rotate: ang).clampedToExtent()
            let amt = canvas.height * 0.016 * pow(q, 2)
            if amt > 0.3 { x = x.applyingFilter("CIZoomBlur", parameters: [kCIInputCenterKey: center, kCIInputAmountKey: amt]) }
            return x.cropped(to: rect)
        }
        let outA = stage(a, min(1, p / 0.5), sign: 1)
        let inB = stage(b, min(1, max(0, (1 - p) / 0.5)), sign: -1)
        let mix = smooth((p - 0.40) / 0.20)
        if mix <= 0 { return outA }
        if mix >= 1 { return inB }
        return dissolve(outA, inB, mix)
    }

    /// Işık sızması: sıcak ışık lekeleri kareyi geçerken altta çözülme
    static func lightLeak(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize, _ variant: Int) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        let W = canvas.width, H = canvas.height
        let base = dissolve(a, b, smooth((p - 0.28) / 0.44))
        let i = pow(sin(.pi * p), 1.4)
        let flip = variant % 2 == 1
        func blob(_ x: Double, _ y: Double, _ r: Double, _ c: (Double, Double, Double), _ k: Double) -> CIImage {
            CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": CIVector(x: flip ? W - x : x, y: y), "inputRadius0": 0, "inputRadius1": r,
                "inputColor0": CIColor(red: c.0 * k, green: c.1 * k, blue: c.2 * k),
                "inputColor1": CIColor(red: 0, green: 0, blue: 0),
            ])!.outputImage!.cropped(to: rect)
        }
        let l1 = blob(W * (-0.15 + 1.05 * p), H * 0.72, W * 0.62, (1.0, 0.42, 0.10), 1.05 * i)
        let l2 = blob(W * (1.12 - 0.95 * p), H * 0.28, W * 0.48, (1.0, 0.16, 0.22), 0.75 * i)
        let l3 = blob(W * 0.52, H * (0.12 + 0.75 * p), W * 0.36, (1.0, 0.86, 0.48), 0.85 * i)
        let streak = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: H * 0.5), "inputPoint1": CIVector(x: W, y: H * 0.5),
            "inputColor0": CIColor(red: 0.9 * i, green: 0.35 * i, blue: 0.05 * i),
            "inputColor1": CIColor(red: 0, green: 0, blue: 0),
        ])!.outputImage!.cropped(to: rect)
        let leak = add(add(add(l1, l2), l3), tint(streak, flip ? 0.2 : 0.45, flip ? 0.2 : 0.45, flip ? 0.2 : 0.45))
        let lifted = base.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 0.55 * i])
        return leak.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: lifted]).cropped(to: rect)
    }

    /// Flaş: aşırı pozlanarak beyaza, beyazdan gelen kareye
    static func flash(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1)).cropped(to: rect)
        let first = p < 0.5
        let q = first ? p / 0.5 : (1 - p) / 0.5
        let img = first ? a : b
        let ev = 3.2 * pow(q, 2)
        let lit = img.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: ev])
        let w = smooth((q - 0.5) / 0.5) * (first ? 1 : 0.92)
        return dissolve(lit, white, w)
    }

    /// Glitch: kaynaklar arasında titreme, RGB ayrışması ve kayan yatay bantlar; ortada kesme
    static func glitch(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize, _ variant: Int, _ frame: Int) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        var rng = BrollRandom(seed: UInt64(bitPattern: Int64(variant &* 7919 &+ frame &* 104_729)))
        let i = pow(sin(.pi * p), 0.8)
        let flickerA = p < 0.5 ? pow(p / 0.5, 2) * 0.4 : 1 - pow((1 - p) / 0.5, 2) * 0.4
        let useB = rng.unit() < flickerA
        let x = useB ? b : a
        let shift = canvas.width * 0.022 * i * (rng.unit() < 0.5 ? -1 : 1)
        let dy = canvas.height * 0.004 * i * (rng.unit() - 0.5)
        func channel(_ r: Double, _ g: Double, _ bl: Double) -> CIImage {
            x.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: r, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: g, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: bl, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)])
        }
        let red = channel(1, 0, 0).transformed(by: CGAffineTransform(translationX: shift, y: dy)).clampedToExtent()
        let green = channel(0, 1, 0).clampedToExtent()
        let blue = channel(0, 0, 1).transformed(by: CGAffineTransform(translationX: -shift, y: -dy)).clampedToExtent()
        var img = add(add(red, green), blue).cropped(to: rect)
        // Kayan bantlar
        let bands = 4 + rng.int(6)
        for _ in 0..<bands where rng.unit() < 0.35 + 0.65 * i {
            let h = canvas.height * (0.015 + 0.09 * rng.unit())
            let y = canvas.height * rng.unit()
            let off = canvas.width * 0.09 * i * (rng.unit() * 2 - 1)
            let src = rng.unit() < 0.3 ? (useB ? a : b) : img
            let band = src.clampedToExtent().cropped(to: CGRect(x: 0, y: y, width: canvas.width, height: h))
                .transformed(by: CGAffineTransform(translationX: off, y: 0))
                .clampedToExtent().cropped(to: CGRect(x: 0, y: y, width: canvas.width, height: h))
            img = band.composited(over: img)
        }
        // Tarama satırı ve hafif karartma
        let dark = 1 - 0.18 * i * rng.unit()
        return img.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: dark, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: dark, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: dark, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)]).cropped(to: rect)
    }
}
