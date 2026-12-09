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
    private var noise: [String: CIImage] = [:]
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
        noise.removeAll()
        infos.removeAll()
        lock.unlock()
        context.clearCaches()
    }

    // MARK: Film yanığı: yumuşak gürültü dokusu ve ısı rampası (bir kez üretilir)

    /// 512×512, çok düşük frekanslı gri gürültü (yarım hassasiyet kayan nokta: rampadan geçince basamak yapmasın).
    /// Her kare grubu bu dokunun başka bir yerini, başka açıyla okur
    func burnTexture() -> CIImage {
        let key = "burn.texture"
        lock.lock()
        if let n = noise[key] { lock.unlock(); return n }
        lock.unlock()
        let side = 512
        let rect = CGRect(x: 0, y: 0, width: side, height: side)
        // Rastgele üretecin alfası da rastgele; renk ona bölünüp 1'i aşmasın diye alfa 1 yapılır
        let random = CIFilter.randomGenerator().outputImage!.cropped(to: CGRect(x: 0, y: 0, width: 2048, height: 2048))
            .settingAlphaOne(in: CGRect(x: 0, y: 0, width: 2048, height: 2048))
        // Dört kat: iri bulutlar ağır basar, ince katlar yalnız kenarları canlandırır. Katlar işlemcide toplanır
        // (bir kez, 512²): Core Image'da toplama alfayı da topluyor
        let count = side * side
        var acc = [Float](repeating: 0, count: count)
        var layer = [Float](repeating: 0, count: count * 4)
        let octaves: [(Double, Float)] = [(3, 0.42), (6, 0.30), (12, 0.18), (24, 0.10)]
        for (k, (cells, weight)) in octaves.enumerated() {
            let ox = Double(97 + k * 389), oy = Double(211 + k * 613)
            let patch = random.cropped(to: CGRect(x: ox, y: oy, width: cells + 4, height: cells + 4))
                .transformed(by: CGAffineTransform(translationX: -ox - 2, y: -oy - 2))
            let cell = Double(side) / cells
            let up = patch.samplingLinear()
                .transformed(by: CGAffineTransform(scaleX: cell, y: cell))
                .clampedToExtent()
                .applyingGaussianBlur(sigma: cell * 0.7)
                .cropped(to: rect)
            layer.withUnsafeMutableBytes { p in
                context.render(up, toBitmap: p.baseAddress!, rowBytes: side * 16, bounds: rect, format: .RGBAf, colorSpace: nil)
            }
            for i in 0..<count { acc[i] += weight * layer[i * 4] }
        }
        // Karşıtlığı aç: en düşük / en yüksek değerler 0…1'e yayılır
        let lo = acc.min() ?? 0, hi = acc.max() ?? 1
        let scale = 1 / max(1e-4, hi - lo)
        var px = [Float](repeating: 1, count: count * 4)
        for i in 0..<count {
            let v = (acc[i] - lo) * scale
            px[i * 4] = v; px[i * 4 + 1] = v; px[i * 4 + 2] = v
        }
        let data = px.withUnsafeBufferPointer { Data(buffer: $0) }
        let out = CIImage(bitmapData: data, bytesPerRow: side * 16, size: rect.size, format: .RGBAf, colorSpace: nil)
        lock.lock(); noise[key] = out; lock.unlock()
        return out
    }

    /// Isı rampası (256×1, doğrusal değerler): siyah, koyu kırmızı, kırmızı turuncu, kehribar, krem.
    /// `amber`: daha sarıya yatkın palet
    func burnRamp(amber: Bool) -> CIImage {
        let key = amber ? "burn.ramp.amber" : "burn.ramp.red"
        lock.lock()
        if let n = noise[key] { lock.unlock(); return n }
        lock.unlock()
        // (konum, sRGB benzeri renk); doğrusala 2,2 üssüyle çevrilir
        let stops: [(Double, (Double, Double, Double))] = amber ? [
            (0.00, (0, 0, 0)), (0.16, (0.26, 0.02, 0.00)), (0.34, (0.62, 0.07, 0.01)),
            (0.52, (0.93, 0.26, 0.02)), (0.68, (1.00, 0.50, 0.07)), (0.84, (1.00, 0.76, 0.30)),
            (0.94, (1.00, 0.90, 0.62)), (1.00, (1.00, 0.96, 0.86)),
        ] : [
            (0.00, (0, 0, 0)), (0.18, (0.30, 0.00, 0.00)), (0.40, (0.70, 0.03, 0.01)),
            (0.58, (0.96, 0.16, 0.02)), (0.74, (1.00, 0.38, 0.05)), (0.87, (1.00, 0.64, 0.20)),
            (0.95, (1.00, 0.86, 0.55)), (1.00, (1.00, 0.95, 0.82)),
        ]
        let n = 256
        var px = [Float](repeating: 1, count: n * 4)
        for i in 0..<n {
            let t = Double(i) / Double(n - 1)
            var j = 0
            while j < stops.count - 2 && t > stops[j + 1].0 { j += 1 }
            let (t0, c0) = stops[j], (t1, c1) = stops[j + 1]
            let u = max(0, min(1, (t - t0) / max(1e-6, t1 - t0)))
            let s = u * u * (3 - 2 * u)   // duraklar arasında yumuşak geçiş (rampada kırık olmasın)
            let rgb = [c0.0 + (c1.0 - c0.0) * s, c0.1 + (c1.1 - c0.1) * s, c0.2 + (c1.2 - c0.2) * s]
            for c in 0..<3 { px[i * 4 + c] = Float(pow(rgb[c], 2.2)) }
        }
        let data = px.withUnsafeBufferPointer { Data(buffer: $0) }
        let out = CIImage(bitmapData: data, bytesPerRow: n * 16, size: CGSize(width: n, height: 1), format: .RGBAf, colorSpace: nil)
        lock.lock(); noise[key] = out; lock.unlock()
        return out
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

    /// Film yanığı: makaranın sonu ışıkta, odak çok dışında. Doygun kırmızı / turuncu ışık 1–3 karelik sıçramalarla
    /// ve parlaklık titremesiyle yükselir, ortada kareyi neredeyse tamamen örter (çekirdek sarıdan kreme), görüntü
    /// onun altında gelen kareye geçer, ışık yine sıçramalarla çekilir. Sert kenar yok: ışık resmi yemez, üstüne biner.
    /// Işık alanı çeyrek çözünürlükte kurulur (düşük frekanslı gürültü + ışığın geldiği yön + kenarda dikey kırmızı
    /// bantlar), ısı rampasından geçirilir, büyütülür. Her şey (variant, frame)'den belirlenir
    static func burn(_ a: CIImage, _ b: CIImage, _ p: Double, _ canvas: CGSize, _ variant: Int, _ frame: Int,
                     frames: Int = 0) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        // Zarf: ilk karede ve ~%96,5'ten sonra sıfır, ortada kısa bir düzlük
        let env = min(smooth(p / 0.46), smooth((0.965 - p) / 0.42))
        // Kenar kapısı: yanmış kare temiz resimle karıştırılır, ilk ve son geçiş karesi A / B'ye çok yakın kalır
        // (kısa geçişte zarf uçta henüz sıfır değil; titreme, kapı titremesi ve gren tek karede sıçrardı).
        // Kare sayısı biliniyorsa ışık her uçta 2–3 karede gelir / gider (k = 1: %2, k = 2: %46, k = 3: tam);
        // bilinmiyorsa p'ye bağlı, uzun geçişin görünüşünü pek değiştirmeyen dar bir kapı
        let gate: Double
        if frames > 0 {
            let n = Double(frames)
            func edge(_ k: Double) -> Double { pow(smooth((k - 0.4) / 2.6), 2) }
            gate = min(edge(p * n), edge((1 - p) * n))
        } else {
            gate = min(pow(smooth((p - 0.15) / 0.15), 1.5), pow(smooth((0.85 - p) / 0.15), 1.5))
        }
        if env <= 0.002 || gate <= 0.001 { return p < 0.5 ? a : b }
        let v = abs(variant)
        func rnd(_ salt: Int, _ k: Int) -> Double {
            var r = BrollRandom(seed: UInt64(bitPattern: Int64(v &* 92_821 &+ k &* 68_917 &+ salt &* 1_000_003)))
            return r.unit()
        }
        let f = max(0, frame)
        // Kare grubu: çoğu iki kare sürer, bazıları tek kare (durum o grup boyunca aynı kalır)
        let pair = f / 2
        let single = rnd(1, pair) < 0.35
        let gKey = single ? f : pair, gSalt = single ? 10 : 20
        let inGroup = single ? 0 : f - pair * 2
        func gr(_ n: Int) -> Double { rnd(gSalt + n * 100, gKey) }

        // Örtü: zarfın üstünde sıçramalar ve kare kare titreme
        let burst = 0.5 + 0.6 * gr(1)
        let flick = 0.88 + 0.24 * rnd(3, f)
        let cover = min(1.2, pow(env, 0.8) * burst * flick + 0.25 * pow(env, 3))
        // Doruğa yakın özel kareler: tam boyama, karanlık (siyah + bantlar), aşırı pozlanmış krem
        let peak = env * env
        let r2 = gr(2)
        let wash = env > 0.55 && r2 < 0.30 * peak
        let dark = env > 0.7 && !wash && r2 > 1 - 0.13 * peak
        let blown = env > 0.8 && !wash && !dark && gr(3) < 0.12 * peak * peak

        // Çeyrek çözünürlükte ısı alanı
        let qs = CGSize(width: (canvas.width / 4).rounded(), height: (canvas.height / 4).rounded())
        let qr = CGRect(origin: .zero, size: qs)
        let renderer = BrollRenderer.shared
        let texture = renderer.burnTexture()
        // Dokunun bir parçası: grup başına başka yer ve açı, grup içinde hafif kayma
        let ang = 2 * Double.pi * gr(4)
        let k = max(qs.width, qs.height) / 230
        let drift = Double(inGroup) * 6
        let cx = 150 + 212 * gr(5) + drift * cos(2 * Double.pi * gr(7))
        let cy = 150 + 212 * gr(6) + drift * sin(2 * Double.pi * gr(7))
        let n = texture.clampedToExtent()
            .transformed(by: CGAffineTransform(translationX: -cx, y: -cy)
                .concatenating(CGAffineTransform(rotationAngle: ang))
                .concatenating(CGAffineTransform(scaleX: k, y: k))
                .concatenating(CGAffineTransform(translationX: qs.width / 2, y: qs.height / 2)))
            .cropped(to: qr)
        // Işığın geldiği yer: geçişten geçişe değişir, grup grup biraz oynar
        let sources: [(Double, Double)] = [(-0.12, 0.45), (1.12, 0.6), (0.85, -0.15), (0.2, 1.15)]
        let src = sources[v % sources.count]
        let sx = (src.0 + 0.22 * (gr(8) - 0.5)) * qs.width, sy = (src.1 + 0.22 * (gr(9) - 0.5)) * qs.height
        let diag = hypot(qs.width, qs.height)
        let lin = CGColorSpace(name: CGColorSpace.linearSRGB)!
        let dir = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": CIVector(x: sx, y: sy), "inputRadius0": 0, "inputRadius1": diag * (0.5 + 0.75 * min(1, cover)),
            "inputColor0": CIColor(red: 1, green: 1, blue: 1, colorSpace: lin)!,
            "inputColor1": CIColor(red: 0, green: 0, blue: 0, colorSpace: lin)!,
        ])!.outputImage!.cropped(to: qr)
        let cv = min(1.05, cover)
        // Yönden gelen ışık gürültüyle biçimlenir (yumuşak lekeler), üstüne alanın kendi gürültüsü
        let reach = 0.15 + 0.5 * cv.squareRoot()
        let shaped = matrix(n, 0.9 * reach, 0.9 * reach, 0.9 * reach, bias: 0.55 * reach)
            .applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: dir])
        var heat = add(shaped, matrix(n, 0.28 * cv, 0.28 * cv, 0.28 * cv))
        // Durumlar: tam boyamada alan koyu kırmızıdan kehribara düz bir renge yaklaşır, aşırı pozlamada çekirdek
        // kreme çıkar, karanlıkta yalnız bantlar kalır. Ortada taban: kare hiç tamamen açılmasın
        let keep = wash ? 0.35 : (blown ? 0.5 : (dark ? 0.12 : 1.0))
        let lift = wash ? 0.22 + 0.32 * gr(20) : (blown ? 0.5 : (dark ? 0 : 0.12 * pow(env, 4) - 0.03))
        heat = matrix(heat, keep, keep, keep, bias: lift).cropped(to: qr).clampedToExtent().applyingGaussianBlur(sigma: 4).cropped(to: qr)
        let amber = (v / 2) % 2 == 1
        var light = heat.applyingFilter("CIColorMap", parameters: ["inputGradientImage": renderer.burnRamp(amber: amber)])
        // Örtü maskesi: ısı yükseldikçe resim kaybolur, yalnız ışık kalır
        let ob = -0.2 + 0.5 * pow(env, 4)
        let occ = matrix(heat, 2.0, 2.0, 2.0, bias: ob).applyingFilter("CIColorClamp")
        // Kenarlara yakın yumuşak dikey kırmızı bantlar (ışığın üstüne eklenir, hep kırmızı kalır)
        let bars = dark ? 2 : (env > 0.5 && gr(10) < 0.6 * env ? 1 + (gr(11) < 0.3 ? 1 : 0) : 0)
        for i in 0..<bars {
            let left = (gr(12 + i) < 0.5) != (i == 1)
            let x = (left ? 0.03 + 0.17 * gr(14 + i) : 0.80 + 0.17 * gr(14 + i)) * qs.width
            let w = qs.width * (0.02 + 0.03 * gr(16 + i))
            let amt = ((dark ? 0.7 : 0.35) + 0.3 * gr(18 + i)) * min(1, cover)
            let bar = CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": CIVector(x: 0, y: 0), "inputRadius0": 0, "inputRadius1": w,
                "inputColor0": CIColor(red: 0.85 * amt, green: 0.035 * amt, blue: 0.004 * amt, colorSpace: lin)!,
                "inputColor1": CIColor(red: 0, green: 0, blue: 0, colorSpace: lin)!,
            ])!.outputImage!
                .transformed(by: CGAffineTransform(scaleX: 1, y: qs.height * 0.8 / w)
                    .concatenating(CGAffineTransform(translationX: x, y: qs.height / 2)))
                .cropped(to: qr)
            light = add(light, bar).cropped(to: qr)
        }
        let up = CGAffineTransform(scaleX: canvas.width / qs.width, y: canvas.height / qs.height)
        let lightF = light.samplingLinear().clampedToExtent().transformed(by: up).cropped(to: rect)
        let occF = occ.samplingLinear().clampedToExtent().transformed(by: up).cropped(to: rect)

        // Resim: ortada görüntü değişir (ışığın altında), kapı titremesi, pozlama artışı ve sıcak renk
        let mix = smooth((p - 0.43) / 0.14)
        let pic = mix <= 0 ? a : (mix >= 1 ? b : dissolve(a, b, mix))
        let wx = (rnd(5, f) - 0.5) * 0.006 * canvas.width * env, wy = (rnd(6, f) - 0.5) * 0.008 * canvas.height * env
        let woven = pic.clampedToExtent().transformed(by: CGAffineTransform(translationX: wx, y: wy)).cropped(to: rect)
        let c = min(1, cover)
        let ev = dark ? 0 : 1.2 * c * (0.75 + 0.5 * rnd(7, f))
        let dim = dark ? 0.025 : 1
        let lifted = matrix(woven.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: ev]),
                            dim, dim * (1 - 0.4 * c), dim * (1 - 0.6 * c))
        var out = lightF.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: add(lifted, lightF), kCIInputMaskImageKey: occF])
        // İnce gren (kareden kareye değişir): çarpımsal, karanlıkta parlak benek bırakmasın
        let gx = 1500 * rnd(8, f), gy = 1500 * rnd(9, f)
        let ga = 0.10 * env
        let grain = CIFilter.randomGenerator().outputImage!
            .transformed(by: CGAffineTransform(translationX: -gx, y: -gy))
            .cropped(to: rect).settingAlphaOne(in: rect)   // üretecin alfası da rastgele: bölünüp parlak benek olmasın
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: ga, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: ga, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: ga, y: 0, z: 0, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBiasVector": CIVector(x: 1 - ga / 2, y: 1 - ga / 2, z: 1 - ga / 2, w: 1)])
            .cropped(to: rect)
        out = grain.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: out])
        if gate < 0.999 { out = dissolve(pic, out.cropped(to: rect), gate) }
        return out.cropped(to: rect)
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
