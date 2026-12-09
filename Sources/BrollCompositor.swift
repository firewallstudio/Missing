import AVFoundation
import CoreImage

// MARK: - B-roll: kompozisyon ve kare birleştirici
//
// Zaman çizelgesi AVMutableComposition'a şöyle çevrilir:
//  • ana izin video parçaları iki görüntü izine sırayla (A, B, A…) konur, böylece geçişte iki parça üst üste
//    biner; hız, `BrollTimeMap` parçalarıyla scaleTimeRange ile uygulanır (eğri = birçok sabit hızlı küçük parça);
//  • durağan görsellerin izi yoktur, kareyi birleştirici görselden çizer. Her karenin bir kaynağı olsun diye
//    zaman çizelgesi boyunca küçük siyah bir "saat" videosu (geçici klasörde bir kez yazılır) bir izde durur;
//  • her görüntü katmanı (BrollTracks.swift) kendi izine konur (katmanda öğeler üst üste binmez); görsel ve yazı
//    öğelerinin izi yoktur;
//  • ses: ana kliplerin sesi ("Klip sesleri" açıksa) iki ize, geçiş sesleri iki şeride, her ses katmanı ve sesi
//    açık her görüntü katmanı kendi izine. Düzeyler AVAudioMix ile; her girdinin rampaları üst üste binmez
//    (AVFoundation üst üste binen rampada çöker), `BrollMixPlan` bunu güvenceye alır.
// Görüntü, özel AVVideoCompositing (BrollCompositor) ile çizilir: talimatlar (BrollInstruction) ana izin ve görünen
// her katman öğesinin her sınırında kesilir; hangi parçanın, hangi geçişin (ilerlemesi geçişin kendi aralığından),
// hangi katman öğelerinin (alttan üste) çizileceğini taşır. Önizleme, dışa aktarma ve kare alma aynı yoldan geçer.
// Projenin süresi ana izin sonudur: ondan taşan katman öğeleri orada kesilir (ses son 0,3 sn'de kısılır).

/// Bir öğenin görünüşü (4.9.0): dönüşüm ve efektler. Kimlik dönüşüm + açık efekt yok: 4.8.0 çizimi, ek iş yok
struct BrollLook: @unchecked Sendable {
    var transform = BrollTransform.identity
    var effects: [BrollEffect] = []
    /// Efektlerin rastgeleliği için (öğeye özgü, kararlı; bölünen parçanın yarılarında aynı)
    var seed: UInt64 = 0
    /// Efekt saati: parçanın başındaki değeri ve toplam süre (nil: parçanın kendi uzunluğu). Bkz. `BrollFXTime`
    var fxOffset = 0.0
    var fxSpan: Double?

    init(transform: BrollTransform = .identity, effects: [BrollEffect] = [], seed: UInt64 = 0) {
        self.transform = transform
        self.effects = effects
        self.seed = seed
    }

    /// Kayıtlı parça / öğeden: tohum `fxTime.seed` ya da kimlikten
    init(transform: BrollTransform, effects: [BrollEffect], fx: BrollFXTime, id: UUID) {
        self.init(transform: transform, effects: effects, seed: fx.seed ?? Self.seed(id))
        fxOffset = fx.offset
        fxSpan = fx.span
    }

    var activeEffects: [BrollEffect] { effects.prefix(BrollEffects.maxPerTarget).filter { $0.on } }
    var isPlain: Bool { transform.isIdentity && !effects.contains { $0.on } }

    static func seed(_ id: UUID) -> UInt64 {
        let u = id.uuid
        return [u.0, u.1, u.2, u.3, u.4, u.5, u.6, u.7].reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
    }
}

/// Bir parçanın çizim bilgisi
struct BrollLayer: @unchecked Sendable {
    enum Source { case still(URL), video(CMPersistentTrackID) }
    let source: Source
    let orientation: CGImagePropertyOrientation
    let motion: BrollMotion?
    let contentStart: CMTime
    let content: CMTime
    var look = BrollLook()

    func progress(at t: CMTime) -> Double {
        let d = content.seconds
        guard d > 0 else { return 0 }
        return max(0, min(1, (t - contentStart).seconds / d))
    }
}

/// Katman öğesinin çizim bilgisi (ana görüntünün üstüne)
struct BrollOverlay: @unchecked Sendable {
    enum Source { case still(URL), video(CMPersistentTrackID), title(BrollTitle) }
    let source: Source
    let orientation: CGImagePropertyOrientation
    /// Yumuşak giriş / çıkış
    let fades: BrollPlacement
    /// Öğenin zaman çizelgesindeki başı ve (kesilmemiş) süresi
    let start: CMTime
    let duration: CMTime
    var look = BrollLook()

    /// Saydamlık × yumuşak giriş / çıkış (her biri öğenin yarısıyla sınırlı)
    func alpha(at t: CMTime) -> Double {
        let d = duration.seconds
        guard d > 0 else { return 0 }
        let local = (t - start).seconds
        var f = 1.0
        let fi = min(max(0, fades.fadeIn), d / 2), fo = min(max(0, fades.fadeOut), d / 2)
        if fi > 0 { f = min(f, local / fi) }
        if fo > 0 { f = min(f, (d - local) / fo) }
        return max(0, min(1, f)) * max(0, min(1, look.transform.opacity))
    }
}

// MARK: - Yerleştirme: kırp → sığdır → Ken Burns → dönüşüm (köşe, yakınlaştırma, döndürme, çevirme, konum)

enum BrollPlace {
    /// Yerleşmiş resim ve geometrisi (tuval uzayında, y yukarı)
    struct Placed {
        var image: CIImage
        /// Kesin opak bölge (dışbükey dörtgen): kırpma yumuşaklığı ve köşe yuvarlaması kadar içeride
        var opaque: [CGPoint]
        /// Görünen içeriğin (sığdırılmış, kırpılmış resim; yazıda yazının kutusu) dönüşmüş hâlinin çevreleyen dikdörtgeni
        var content: CGRect
        /// Dönüşümün dayanak noktası: tuvalin ortası; yazıda yazının kutusunun ortası
        var pivot: CGPoint
    }

    /// Kaynağı (yönlendirilmiş, başlangıcı 0,0) tuval uzayına yerleştirir. `title`: kaynak tuval boyutunda bir yazı,
    /// değer yazının tuvaldeki kutusu (sığdırma yok; kırpma kutunun kesri, dönüşüm kutunun ortası çevresinde).
    /// Dönüşümün geometrisi kimlikse resim `BrollFrame.compose` ile birebir aynıdır.
    static func place(_ source: CIImage, canvas: CGSize, motion: BrollMotion?, u: Double, transform tr: BrollTransform,
                      title: CGRect? = nil) -> Placed {
        let rect = CGRect(origin: .zero, size: canvas)
        let box = title.map { $0.intersection(rect) }.flatMap { $0.isNull || $0.isEmpty ? nil : $0 }
        let pivot = box.map { CGPoint(x: $0.midX, y: $0.midY) } ?? CGPoint(x: rect.midX, y: rect.midY)
        func quad(_ r: CGRect) -> [CGPoint] {
            [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)]
        }
        guard tr.hasGeometry else {
            let img = title != nil ? source : BrollFrame.compose(source, canvas: canvas, motion: motion, u: u)
            return Placed(image: img, opaque: title != nil ? [] : quad(rect), content: box ?? rect, pivot: pivot)
        }
        let src = source
        // Sığdır (ve görsellerde Ken Burns)
        var img: CIImage
        var bounds = rect
        if title != nil {
            img = src
            bounds = box ?? rect
        } else {
            switch tr.fit {
            case .fill:
                img = BrollFrame.compose(src, canvas: canvas, motion: motion, u: u)
            case .cover, .fit, .stretch:
                let w = src.extent.width, h = src.extent.height
                guard w > 0, h > 0 else { return Placed(image: .empty(), opaque: [], content: .null, pivot: pivot) }
                var sx = canvas.width / w, sy = canvas.height / h
                if tr.fit == .fit { let k = min(sx, sy); sx = k; sy = k }
                if tr.fit == .cover { let k = max(sx, sy); sx = k; sy = k }
                var m = 1.0, dx = 0.0, dy = 0.0
                if let motion {
                    let e = BrollFrame.ease(u)
                    switch motion {
                    case .zoomIn: m = 1 + 0.13 * e
                    case .zoomOut: m = 1.13 - 0.13 * e
                    case .panRight: m = 1.06; dx = canvas.width * 0.03 * (1 - 2 * e)
                    case .panLeft: m = 1.06; dx = -canvas.width * 0.03 * (1 - 2 * e)
                    case .panUp: m = 1.06; dy = canvas.height * 0.03 * (1 - 2 * e)
                    case .panDown: m = 1.06; dy = -canvas.height * 0.03 * (1 - 2 * e)
                    case .still: m = 1
                    }
                }
                img = src.transformed(by: CGAffineTransform(translationX: -w / 2, y: -h / 2)
                    .concatenating(CGAffineTransform(scaleX: sx * m, y: sy * m))
                    .concatenating(CGAffineTransform(translationX: canvas.width / 2 + dx, y: canvas.height / 2 + dy)))
                if tr.fit == .cover { img = img.cropped(to: rect) }
                bounds = img.extent.intersection(rect)
            }
        }
        // Kırp: sığdırılmış resmin görünen dikdörtgeninin kesri (y yukarı: üst = maxY). Kesilen kenar boş kalır,
        // resim yeniden ölçeklenmez (sığdır / esnet modunda kaynağın kesriyle aynı şey)
        var inset = 0.0
        if tr.cropL + tr.cropR + tr.cropT + tr.cropB > 0 || tr.cropSoftness > 0 {
            let e = bounds
            let c = CGRect(x: e.minX + e.width * tr.cropL, y: e.minY + e.height * tr.cropB,
                           width: e.width * (1 - tr.cropL - tr.cropR), height: e.height * (1 - tr.cropT - tr.cropB))
            img = img.cropped(to: c)
            if tr.cropSoftness > 0 {
                let f = tr.cropSoftness * 0.25 * min(c.width, c.height)
                let mask = CIImage(color: .white).cropped(to: c.insetBy(dx: f / 2, dy: f / 2))
                    .applyingGaussianBlur(sigma: f / 4).cropped(to: c)
                img = img.applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: mask])
                inset += f * 1.25 + 1
            }
            bounds = c
        }
        // Köşe yuvarlama (kırpılmış, yerleştirilmiş resmin kendi kenarlarında)
        if tr.cornerRadius > 0 {
            let b = bounds
            let r = tr.cornerRadius * min(b.width, b.height)
            if let mask = CIFilter(name: "CIRoundedRectangleGenerator", parameters: [
                "inputExtent": CIVector(cgRect: b), "inputRadius": r, "inputColor": CIColor.white])?.outputImage {
                img = img.applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: mask])
            }
            inset += 0.3 * r + 1   // köşe yayı, kenardan r(1 − 1/√2) ≈ 0,29 r içeride
        }
        // Yakınlaştırma (eksen başına), çevirme, döndürme, konum: dayanak noktası çevresinde
        var m = CGAffineTransform.identity
        let sx = tr.zoom * tr.zoomX * (tr.flipH ? -1 : 1), sy = tr.zoom * tr.zoomY * (tr.flipV ? -1 : 1)
        if sx != 1 || sy != 1 || tr.rotation != 0 || tr.position != .zero {
            m = CGAffineTransform(translationX: -pivot.x, y: -pivot.y)
                .concatenating(CGAffineTransform(scaleX: sx, y: sy))
            if tr.rotation != 0 { m = m.concatenating(CGAffineTransform(rotationAngle: -tr.rotation * .pi / 180)) }
            // Tuvalin kesri olarak toplanır: ortadaki dayanakta 4.8.0 ile aynı kayan nokta sonucu
            m = m.concatenating(CGAffineTransform(translationX: canvas.width * (pivot.x / canvas.width + tr.position.x),
                                                  y: canvas.height * (pivot.y / canvas.height - tr.position.y)))
            img = img.transformed(by: m)
        }
        let ob = bounds.insetBy(dx: inset, dy: inset)
        let opaque = (title != nil || ob.isNull || ob.isEmpty) ? [] : quad(ob).map { $0.applying(m) }
        return Placed(image: img, opaque: opaque, content: bounds.applying(m), pivot: pivot)
    }

    /// Dışbükey dörtgen `r`yi (kenarda yarım piksel payla) tamamen örtüyor mu
    static func covers(_ q: [CGPoint], _ r: CGRect) -> Bool {
        guard q.count == 4 else { return false }
        let t = r.insetBy(dx: -0.5, dy: -0.5)
        let pts = [CGPoint(x: t.minX, y: t.minY), CGPoint(x: t.maxX, y: t.minY), CGPoint(x: t.maxX, y: t.maxY), CGPoint(x: t.minX, y: t.maxY)]
        return pts.allSatisfy { pt in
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

    /// Ana parça: efektler ve saydamlık, tuvale kırpılmış, siyahın üstünde. Efekt varken parça tuvali opak
    /// örtüyorsa önce tuvale kırpılır ve efektler "örten" kipte çalışır (hareket boş köşe göstermez); örtmüyorsa
    /// (küçültülmüş, yuvarlak köşe ya da yumuşak kırpma tuvalin içinde) katman öğesi gibi işlenir.
    /// Birleştirme ana parçada yok sayılır (altında yalnız siyah var).
    static func main(_ p: Placed, look: BrollLook, canvas: CGSize, t: Double, duration: Double) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        var img = p.image
        let fx = look.activeEffects
        if !fx.isEmpty {
            let cover = covers(p.opaque, rect)
            if cover { img = img.cropped(to: rect) }
            img = BrollEffects.apply(fx, to: img, canvas: canvas, t: t + look.fxOffset, duration: look.fxSpan ?? duration,
                                     cover: cover, seed: look.seed, content: cover ? nil : p.content)
        }
        img = img.cropped(to: rect)
        let a = look.transform.opacity
        if a < 0.999 {
            img = img.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: a)])
        }
        return img.composited(over: CIImage(color: .black).cropped(to: rect)).cropped(to: rect)
    }

    /// Katman öğesi: efektler (içeriğin ortası çevresinde), sonra saydamlık (`alpha`)
    static func finish(_ p: Placed, look: BrollLook, canvas: CGSize, t: Double, duration: Double, alpha: Double) -> CIImage {
        var img = p.image
        let fx = look.activeEffects
        if !fx.isEmpty {
            img = BrollEffects.apply(fx, to: img, canvas: canvas, t: t + look.fxOffset, duration: look.fxSpan ?? duration,
                                     cover: false, seed: look.seed, content: p.content)
        }
        if alpha < 0.999 {
            img = img.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: alpha)])
        }
        return img
    }

    /// `top`'u `base`in üstüne birleştirir
    static func blend(_ top: CIImage, over base: CIImage, _ mode: BrollBlend) -> CIImage {
        let name: String
        switch mode {
        case .normal: return top.composited(over: base)
        case .screen: name = "CIScreenBlendMode"
        case .add: name = "CIAdditionCompositing"
        case .multiply: name = "CIMultiplyBlendMode"
        case .overlay: name = "CIOverlayBlendMode"
        case .softLight: name = "CISoftLightBlendMode"
        case .darken: name = "CIDarkenBlendMode"
        case .lighten: name = "CILightenBlendMode"
        case .difference: name = "CIDifferenceBlendMode"
        }
        return top.applyingFilter(name, parameters: [kCIInputBackgroundImageKey: base])
    }
}

final class BrollInstruction: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    let timeRange: CMTimeRange
    let enablePostProcessing = false
    let containsTweening = true
    let requiredSourceTrackIDs: [NSValue]?
    let passthroughTrackID = kCMPersistentTrackID_Invalid

    let canvas: CGSize
    let a: BrollLayer
    let b: BrollLayer?
    let transition: BrollTransitionKind
    let variant: Int
    /// Geçişin tamamının aralığı (talimat geçişin bir dilimi olabilir); nil: talimatın kendisi
    let transitionRange: CMTimeRange
    /// Ana görüntünün üstündekiler, alttan üste
    let overlays: [BrollOverlay]

    init(timeRange: CMTimeRange, canvas: CGSize, a: BrollLayer, b: BrollLayer?, transition: BrollTransitionKind, variant: Int,
         transitionRange: CMTimeRange? = nil, overlays: [BrollOverlay] = []) {
        self.timeRange = timeRange
        self.canvas = canvas
        self.a = a
        self.b = b
        self.transition = transition
        self.variant = variant
        self.transitionRange = transitionRange ?? timeRange
        self.overlays = overlays
        var ids: [NSValue] = []
        for l in [a, b].compactMap({ $0 }) {
            if case .video(let id) = l.source { ids.append(NSNumber(value: id)) }
        }
        for o in overlays {
            if case .video(let id) = o.source { ids.append(NSNumber(value: id)) }
        }
        requiredSourceTrackIDs = ids.isEmpty ? nil : ids
        super.init()
    }

    /// Bu andaki kare (birleştiricide ve testlerde aynı işlev)
    func image(at t: CMTime, frame: (CMPersistentTrackID) -> CVPixelBuffer?) -> CIImage {
        let rect = CGRect(origin: .zero, size: canvas)
        func layer(_ l: BrollLayer) -> CIImage {
            var src: CIImage?
            switch l.source {
            case .still(let url): src = BrollRenderer.shared.still(url, canvas: canvas)
            case .video(let id): src = frame(id).map { BrollRenderer.videoImage($0, orientation: l.orientation) }
            }
            guard let src else { return CIImage(color: .black).cropped(to: rect) }
            if l.look.isPlain { return BrollFrame.compose(src, canvas: canvas, motion: l.motion, u: l.progress(at: t)) }
            // Dönüşümlü ana parça: tuvale kırpılmış, siyahın üstünde (küçülen parçanın çevresi siyah)
            let placed = BrollPlace.place(src, canvas: canvas, motion: l.motion, u: l.progress(at: t), transform: l.look.transform)
            return BrollPlace.main(placed, look: l.look, canvas: canvas, t: max(0, (t - l.contentStart).seconds), duration: l.content.seconds)
        }
        let ia = layer(a)
        var base: CIImage
        if let b {
            let p = (t - transitionRange.start).seconds / max(transitionRange.duration.seconds, 1e-6)
            let f = Int((t.seconds * Double(BrollTime.fps)).rounded())
            let n = Int((transitionRange.duration.seconds * Double(BrollTime.fps)).rounded())
            base = BrollTransitions.render(transition, a: ia, b: layer(b), p: p, canvas: canvas, variant: variant, frame: f, frames: n)
        } else {
            base = ia
        }
        guard !overlays.isEmpty else { return base }
        for o in overlays {
            if let img = overlay(o, at: t, frame: frame) { base = BrollPlace.blend(img, over: base, o.look.transform.blend) }
        }
        return base.cropped(to: rect)
    }

    private func overlay(_ o: BrollOverlay, at t: CMTime, frame: (CMPersistentTrackID) -> CVPixelBuffer?) -> CIImage? {
        let alpha = o.alpha(at: t)
        guard alpha > 0.001 else { return nil }
        let rect = CGRect(origin: .zero, size: canvas)
        let local = max(0, (t - o.start).seconds)
        var img: CIImage
        var title: CGRect?
        switch o.source {
        case .title(let tt):
            img = BrollTitleRenderer.image(tt, canvas: canvas, t: local, duration: o.duration.seconds)
            title = BrollTitleRenderer.designBounds(tt, canvas: canvas)
        case .still(let url):
            guard let s = BrollRenderer.shared.still(url, canvas: canvas) else { return nil }
            img = s
        case .video(let id):
            guard let pb = frame(id) else { return nil }
            img = BrollRenderer.videoImage(pb, orientation: o.orientation)
        }
        let placed = BrollPlace.place(img, canvas: canvas, motion: nil, u: 0, transform: o.look.transform, title: title)
        img = BrollPlace.finish(placed, look: o.look, canvas: canvas, t: local, duration: o.duration.seconds, alpha: alpha)
        return img.cropped(to: rect)
    }
}

final class BrollCompositor: NSObject, AVVideoCompositing, @unchecked Sendable {
    private let queue = DispatchQueue(label: "missing.broll.compositor", qos: .userInitiated)
    private let lock = NSLock()
    private var generation = 0

    private static let attrs: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: [kCVPixelFormatType_32BGRA],
        kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
        kCVPixelBufferMetalCompatibilityKey as String: true,
    ]

    var sourcePixelBufferAttributes: [String: any Sendable]? { Self.attrs as [String: any Sendable] }
    var requiredPixelBufferAttributesForRenderContext: [String: any Sendable] { Self.attrs as [String: any Sendable] }

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

    func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        lock.lock(); let gen = generation; lock.unlock()
        queue.async { [weak self] in
            autoreleasepool {
                guard let self else { request.finishCancelledRequest(); return }
                self.lock.lock(); let stale = gen != self.generation; self.lock.unlock()
                if stale { request.finishCancelledRequest(); return }
                guard let ins = request.videoCompositionInstruction as? BrollInstruction,
                      let pb = request.renderContext.newPixelBuffer() else {
                    request.finish(with: NSError(domain: "missing.broll", code: 1))
                    return
                }
                let img = ins.image(at: request.compositionTime) { request.sourceFrame(byTrackID: $0) }
                BrollRenderer.shared.render(img, to: pb, size: ins.canvas)
                request.finish(withComposedVideoFrame: pb)
            }
        }
    }

    func cancelAllPendingVideoCompositionRequests() {
        lock.lock(); generation += 1; lock.unlock()
    }
}

// MARK: - Saat videosu (her karenin bir kaynağı olsun)

enum BrollPlaceholder {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var cached: (AVURLAsset, AVAssetTrack, CMTimeRange)?

    static var folder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("Missing-Broll-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
    }

    /// Geçici klasörü ve önbellekleri sil (son B-roll düzenleyicisi kapanınca)
    static func cleanUp() {
        lock.lock(); cached = nil; lock.unlock()
        try? FileManager.default.removeItem(at: folder)
        BrollRenderer.shared.clear()
    }

    /// İz hazır değilse yazar ve yükler (ana iş parçacığında da çağrılabilir: 1 sn'lik 64×64 siyah video)
    static func track() -> (AVAssetTrack, CMTimeRange)? {
        lock.lock(); defer { lock.unlock() }
        if let c = cached, FileManager.default.fileExists(atPath: c.0.url.path) { return (c.1, c.2) }
        let url = folder.appendingPathComponent("clock.mov")
        if !FileManager.default.fileExists(atPath: url.path) {
            guard write(url) else { return nil }
        }
        let asset = AVURLAsset(url: url)
        let sem = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var result: (AVAssetTrack, CMTimeRange)?
        Task.detached {
            if let t = try? await asset.loadTracks(withMediaType: .video).first,
               let r = try? await t.load(.timeRange) { result = (t, r) }
            sem.signal()
        }
        sem.wait()
        guard let r = result else { return nil }
        cached = (asset, r.0, r.1)
        return r
    }

    /// Çöken ya da zorla kapatılan önceki oturumların klasörleri (süreci artık yok) silinir
    static func removeStale() {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory
        let prefix = "Missing-Broll-"
        for name in (try? fm.contentsOfDirectory(atPath: tmp.path)) ?? [] where name.hasPrefix(prefix) {
            guard let pid = Int32(name.dropFirst(prefix.count)), pid != ProcessInfo.processInfo.processIdentifier else { continue }
            if kill(pid, 0) == -1 && errno == ESRCH { try? fm.removeItem(at: tmp.appendingPathComponent(name)) }
        }
    }

    private static func write(_ url: URL) -> Bool {
        removeStale()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let w = try? AVAssetWriter(outputURL: url, fileType: .mov) else { return false }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64])
        guard w.canAdd(input) else { return false }
        w.add(input)
        guard w.startWriting() else { return false }
        w.startSession(atSourceTime: .zero)
        for i in 0..<30 {
            while !input.isReadyForMoreMediaData { usleep(1000) }
            guard let pool = adaptor.pixelBufferPool else { return false }
            var pb: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
            guard let pb else { return false }
            CVPixelBufferLockBaseAddress(pb, [])
            if let base = CVPixelBufferGetBaseAddress(pb) { memset(base, 0, CVPixelBufferGetDataSize(pb)) }
            CVPixelBufferUnlockBaseAddress(pb, [])
            adaptor.append(pb, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 30))
        }
        input.markAsFinished()
        let sem = DispatchSemaphore(value: 0)
        w.finishWriting { sem.signal() }
        sem.wait()
        return w.status == .completed
    }
}

// MARK: - Ses düzeyleri

/// Bir ses girdisinin düzey değişimi: süresi sıfırsa o andan sonra sabit düzey (setVolume), değilse rampa
struct BrollVolumeRamp: Equatable {
    var range: CMTimeRange
    var from: Float
    var to: Float

    static func set(_ v: Double, at t: CMTime) -> BrollVolumeRamp {
        BrollVolumeRamp(range: CMTimeRange(start: t, duration: .zero), from: Float(v), to: Float(v))
    }
    static func ramp(_ a: Double, _ b: Double, _ r: CMTimeRange) -> BrollVolumeRamp {
        BrollVolumeRamp(range: r, from: Float(a), to: Float(b))
    }
}

enum BrollMixPlan {
    static let antiClick = CMTime(value: 240, timescale: BrollTime.scale)   // 40 ms
    static let endFade = CMTime(value: 1800, timescale: BrollTime.scale)    // 0,3 sn

    /// Hiçbir rampa bir öncekinin bitişinden önce başlamıyor mu; aynı anda iki sabit düzey yok mu
    static func isValid(_ list: [BrollVolumeRamp]) -> Bool {
        var end = CMTime.negativeInfinity
        var lastSetAt: CMTime?
        for r in list {
            guard r.range.start.isNumeric, r.range.duration.isNumeric, r.range.duration >= .zero else { return false }
            if r.range.start < end { return false }
            if r.range.duration == .zero {
                if lastSetAt == r.range.start { return false }
                lastSetAt = r.range.start
            } else {
                lastSetAt = nil
            }
            end = max(end, r.range.end)
        }
        return true
    }

    /// Geçersizleri atar (olmaması gerekir; çökmeye karşı son güvence)
    static func sanitize(_ list: [BrollVolumeRamp]) -> [BrollVolumeRamp] {
        var out: [BrollVolumeRamp] = []
        var end = CMTime.negativeInfinity
        for r in list.enumerated().sorted(by: { ($0.element.range.start, $0.offset) < ($1.element.range.start, $1.offset) }).map({ $0.element }) {
            guard r.range.start.isNumeric, r.range.duration.isNumeric, r.range.duration >= .zero, r.range.start >= end else { continue }
            if r.range.duration == .zero, let last = out.last, last.range.duration == .zero, last.range.start == r.range.start {
                out[out.count - 1] = r
                continue
            }
            out.append(r)
            end = max(end, r.range.end)
        }
        return out
    }

    static func apply(_ list: [BrollVolumeRamp], to p: AVMutableAudioMixInputParameters) {
        for r in list {
            if r.range.duration == .zero {
                p.setVolume(r.from, at: r.range.start)
            } else {
                p.setVolumeRamp(fromStartVolume: r.from, toEndVolume: r.to, timeRange: r.range)
            }
        }
    }

    /// Bir öğenin düzeyi: `level`, girişte `fadeIn`, çıkışta `fadeOut` (ikisi öğeye sığacak biçimde orantılı kısalır)
    static func item(start s: CMTime, end e: CMTime, level: Double, fadeIn: CMTime, fadeOut: CMTime) -> [BrollVolumeRamp] {
        let len = e - s
        guard len > .zero else { return [] }
        var fi = BrollTime.convert(fadeIn), fo = BrollTime.convert(fadeOut)
        if fi + fo > len {
            let k = len.seconds / max((fi + fo).seconds, 1e-9)
            fi = min(len, CMTime(value: CMTimeValue((Double(fi.value) * k).rounded(.down)), timescale: BrollTime.scale))
            fo = len - fi
        }
        var out: [BrollVolumeRamp] = []
        if fi > .zero {
            out.append(.ramp(0, level, CMTimeRange(start: s, duration: fi)))
            if len > fi + fo { out.append(.set(level, at: s + fi)) }
        } else {
            out.append(.set(level, at: s))
        }
        if fo > .zero { out.append(.ramp(level, 0, CMTimeRange(start: e - fo, end: e))) }
        return out
    }
}

// MARK: - Ses dosyası izi (geçiş sesleri; ana iş parçacığında eşzamanlı yüklenir, önbellekte)

enum BrollAudioFile {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var cache: [String: (AVURLAsset, AVAssetTrack, CMTimeRange)] = [:]
    /// Okunamayan dosyalar (yol → değiştirilme tarihi ve boyut): aynı dosya her kompozisyonda yeniden açılmaz
    /// (eşzamanlı bekleme ana iş parçacığında olabilir); dosya değişirse yeniden denenir
    nonisolated(unsafe) private static var failed: [String: String] = [:]
    nonisolated(unsafe) private(set) static var opens = 0

    private static func stamp(_ path: String) -> String {
        let a = try? FileManager.default.attributesOfItem(atPath: path)
        let d = (a?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        return "\(d)/\((a?[.size] as? NSNumber)?.int64Value ?? -1)"
    }

    static func track(_ url: URL) -> (AVAssetTrack, CMTimeRange)? {
        lock.lock(); defer { lock.unlock() }
        if let c = cache[url.path], FileManager.default.fileExists(atPath: url.path) { return (c.1, c.2) }
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let st = stamp(url.path)
        if failed[url.path] == st { return nil }
        opens += 1
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let sem = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var result: (AVAssetTrack, CMTimeRange)?
        Task.detached {
            if let t = try? await asset.loadTracks(withMediaType: .audio).first,
               let r = try? await t.load(.timeRange) { result = (t, r) }
            sem.signal()
        }
        sem.wait()
        guard let r = result else {
            if failed.count > 64 { failed.removeAll() }
            failed[url.path] = st
            return nil
        }
        failed[url.path] = nil
        if cache.count > 64 { cache.removeAll() }
        cache[url.path] = (asset, r.0, r.1)
        return r
    }
}

// MARK: - Kompozisyon

extension MediaEditProject {
    func buildBrollComposition(includeVideo: Bool, includeAudio: Bool) -> Built {
        let comp = AVMutableComposition()
        guard let settings = broll else { return Built(composition: comp, videoComposition: nil, hasVideo: false, hasAudio: false) }
        let canvas = settings.canvas.size
        let sp = spans
        let total = duration
        let mix = self.mixer
        let wantAudio = includeAudio && settings.clipAudio
            && segments.contains { $0.clip?.isStill == false && (sources[$0.source]?.hasAudio ?? false) }

        var vTracks: [AVMutableCompositionTrack] = []
        var aTracks: [AVMutableCompositionTrack] = []
        var vEnd: [CMTime] = [.zero, .zero]
        var aEnd: [CMTime] = [.zero, .zero]
        var layers: [BrollLayer] = []
        var mainRamps: [[BrollVolumeRamp]] = [[], []]

        if includeVideo {
            vTracks = (0..<2).compactMap { _ in comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) }
        }
        if wantAudio {
            aTracks = (0..<2).compactMap { _ in comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) }
        }

        /// Parçanın kaynak parçalarını ize hızlarıyla koyar
        func place(_ map: BrollTimeMap, of st: AVAssetTrack, trackRange: CMTimeRange, into ct: AVMutableCompositionTrack, at start: CMTime) {
            var cur = start
            for piece in map.pieces {
                let r = piece.src.intersection(trackRange)
                if r.duration > .zero {
                    do {
                        try ct.insertTimeRange(r, of: st, at: cur)
                        ct.scaleTimeRange(CMTimeRange(start: cur, duration: r.duration), toDuration: piece.dur)
                    } catch {
                        ct.insertEmptyTimeRange(CMTimeRange(start: cur, duration: piece.dur))
                    }
                } else {
                    ct.insertEmptyTimeRange(CMTimeRange(start: cur, duration: piece.dur))
                }
                cur = cur + piece.dur
            }
        }

        /// Kaynak aralığını hızsız koyar; kaynakta karşılığı olmayan kısım boş kalır
        func placeRange(_ range: CMTimeRange, of st: AVAssetTrack, trackRange: CMTimeRange, into ct: AVMutableCompositionTrack, at cursor: CMTime) {
            let r = range.intersection(trackRange)
            guard r.duration > .zero else { ct.insertEmptyTimeRange(CMTimeRange(start: cursor, duration: range.duration)); return }
            let pre = r.start - range.start
            if pre > .zero { ct.insertEmptyTimeRange(CMTimeRange(start: cursor, duration: pre)) }
            if (try? ct.insertTimeRange(r, of: st, at: cursor + pre)) == nil {
                ct.insertEmptyTimeRange(CMTimeRange(start: cursor + pre, duration: r.duration))
            }
            let post = range.end - r.end
            if post > .zero { ct.insertEmptyTimeRange(CMTimeRange(start: cursor + pre + r.duration, duration: post)) }
        }

        // MARK: Ana iz
        for (i, seg) in segments.enumerated() where i < sp.count {
            let s = sp[i]
            let src = sources[seg.source]
            let clip = seg.clip
            let lane = i % 2
            var layerSource: BrollLayer.Source = .still(seg.source)
            var orient = CGImagePropertyOrientation.up
            if clip?.isStill != true, let src, let st = src.videoTrack, let map = s.map, lane < vTracks.count {
                let ct = vTracks[lane]
                if s.contentStart > vEnd[lane] { ct.insertEmptyTimeRange(CMTimeRange(start: vEnd[lane], end: s.contentStart)) }
                place(map, of: st, trackRange: src.videoTimeRange, into: ct, at: s.contentStart)
                vEnd[lane] = s.contentEnd
                layerSource = .video(ct.trackID)
                orient = BrollRenderer.orientation(src.transform)
            }
            if clip?.isStill != true, wantAudio, let src, let at = src.audioTrack, let map = s.map, lane < aTracks.count {
                let ct = aTracks[lane]
                if s.contentStart > aEnd[lane] { ct.insertEmptyTimeRange(CMTimeRange(start: aEnd[lane], end: s.contentStart)) }
                place(map, of: at, trackRange: src.audioTimeRange, into: ct, at: s.contentStart)
                aEnd[lane] = s.contentEnd
                // Giriş ve çıkışta yumuşak geçiş (kesmede 40 ms: tık sesi olmasın)
                let minFade = BrollMixPlan.antiClick
                var fin = max(s.inT, minFade), fout = max(s.outT, minFade)
                // Çok kısa parçada iki yumuşak geçiş üst üste binmesin (AVAudioMix çakışan rampada çöker):
                // içerik ikisine oranla bölünür
                if s.content < fin + fout {
                    let k = s.content.seconds / max((fin + fout).seconds, 1e-9)
                    fin = min(s.content, CMTime(value: CMTimeValue((Double(BrollTime.convert(fin).value) * k).rounded(.down)), timescale: BrollTime.scale))
                    fout = s.content - fin
                }
                let v = mix.clipVolume
                mainRamps[lane].append(.ramp(0, v, CMTimeRange(start: s.contentStart, duration: fin)))
                if s.content > fin + fout {
                    mainRamps[lane].append(.set(v, at: s.contentStart + fin))
                }
                mainRamps[lane].append(.ramp(v, 0, CMTimeRange(start: s.contentEnd - fout, end: s.contentEnd)))
            }
            layers.append(BrollLayer(source: layerSource, orientation: orient,
                                     motion: clip?.isStill == true ? (clip?.motion ?? .zoomIn) : nil,
                                     contentStart: s.contentStart, content: s.content,
                                     look: BrollLook(transform: clip?.transform ?? .identity, effects: clip?.effects ?? [],
                                                     fx: clip?.fxTime ?? BrollFXTime(), id: seg.id)))
        }

        // Saat izi: her anın bir kaynak karesi olsun (görsellerde birleştirici yine çağrılır)
        if includeVideo, total > .zero, let (pt, pr) = BrollPlaceholder.track(),
           let clock = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
            if (try? clock.insertTimeRange(pr, of: pt, at: .zero)) != nil {
                clock.scaleTimeRange(CMTimeRange(start: .zero, duration: pr.duration), toDuration: total)
            }
        }
        // Kullanılmayan izleri çıkar
        for (k, t) in vTracks.enumerated() where vEnd[k] == .zero { comp.removeTrack(t) }
        for (k, t) in aTracks.enumerated() where aEnd[k] == .zero { comp.removeTrack(t) }

        var audioInputs: [(AVMutableCompositionTrack, [BrollVolumeRamp])] = []
        for (k, t) in aTracks.enumerated() where aEnd[k] > .zero { audioInputs.append((t, mainRamps[k])) }

        // MARK: Görüntü katmanları
        /// (katman sırası, çizim bilgisi, kesilmiş bitiş)
        var overlays: [(order: Int, overlay: BrollOverlay, end: CMTime)] = []
        if includeVideo, total > .zero {
            for (vi, t) in videoTracks.enumerated() where !t.hidden {
                var ct: AVMutableCompositionTrack?
                var end = CMTime.zero
                for it in t.items {
                    let s = it.start, e = min(it.end, total)
                    guard e > s else { continue }
                    let look = BrollLook(transform: it.transform, effects: it.effects, fx: it.fxTime, id: it.id)
                    let o: BrollOverlay
                    switch it.content {
                    case .title(let title):
                        o = BrollOverlay(source: .title(title), orientation: .up, fades: BrollPlacement(fadeIn: 0, fadeOut: 0),
                                         start: it.start, duration: it.duration, look: look)
                    case .media(let m):
                        if m.isStill {
                            o = BrollOverlay(source: .still(m.source), orientation: .up, fades: m.placement,
                                             start: it.start, duration: it.duration, look: look)
                        } else {
                            guard let src = sources[m.source], let st = src.videoTrack else { continue }
                            if ct == nil { ct = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) }
                            guard let ct else { continue }
                            if s > end { ct.insertEmptyTimeRange(CMTimeRange(start: end, end: s)) }
                            placeRange(CMTimeRange(start: m.offset, duration: e - s), of: st, trackRange: src.videoTimeRange, into: ct, at: s)
                            end = e
                            o = BrollOverlay(source: .video(ct.trackID), orientation: BrollRenderer.orientation(src.transform),
                                             fades: m.placement, start: it.start, duration: it.duration, look: look)
                        }
                    }
                    overlays.append((vi, o, e))
                }
            }
        }

        // MARK: Ses: geçiş sesleri
        if includeAudio, mix.sfxOn, mix.sfxVolume > 0, total > .zero {
            var lanes: [Int: (AVMutableCompositionTrack, CMTime, [BrollVolumeRamp])] = [:]
            for sfx in sfxSpans {
                guard let (st, tr) = BrollAudioFile.track(sfx.url) else { continue }
                var lane = lanes[sfx.lane]
                if lane == nil, let ct = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                    lane = (ct, .zero, [])
                }
                guard var l = lane, sfx.start >= l.1 else { continue }
                if sfx.start > l.1 { l.0.insertEmptyTimeRange(CMTimeRange(start: l.1, end: sfx.start)) }
                placeRange(CMTimeRange(start: sfx.fileOffset, duration: sfx.duration), of: st, trackRange: tr, into: l.0, at: sfx.start)
                l.1 = sfx.end
                let v = mix.sfxVolume
                l.2.append(.set(v, at: sfx.start))
                var fd = CMTime.zero
                if sfx.clippedAtEnd { fd = BrollMixPlan.endFade } else if sfx.truncated { fd = BrollMixPlan.antiClick }
                fd = min(fd, BrollTime.half(sfx.duration))
                if fd > .zero { l.2.append(.ramp(v, 0, CMTimeRange(start: sfx.end - fd, end: sfx.end))) }
                lanes[sfx.lane] = l
            }
            for k in lanes.keys.sorted() { if let l = lanes[k] { audioInputs.append((l.0, l.2)) } }
        }

        // MARK: Ses: ses katmanları ve sesi açık görüntü katmanları
        if includeAudio, total > .zero {
            for t in tracks where !t.muted && t.volume > 0 {
                var ct: AVMutableCompositionTrack?
                var end = CMTime.zero
                var ramps: [BrollVolumeRamp] = []
                let items = t.items
                for (k, it) in items.enumerated() {
                    guard let m = it.media, m.hasAudio, !m.isStill, let src = sources[m.source], let st = src.audioTrack else { continue }
                    let s = it.start, e = min(it.end, total)
                    guard e > s else { continue }
                    if ct == nil { ct = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) }
                    guard let ct else { continue }
                    if s > end { ct.insertEmptyTimeRange(CMTimeRange(start: end, end: s)) }
                    placeRange(CMTimeRange(start: m.offset, duration: e - s), of: st, trackRange: src.audioTimeRange, into: ct, at: s)
                    end = e
                    // Yumuşak giriş / çıkış öğenin ayarından; komşusuna değmeyen kenarda en az 40 ms (tık olmasın),
                    // projenin sonunda kesilen öğe son 0,3 sn'de kısılır
                    let touchesPrev = k > 0 && items[k - 1].end == it.start && items[k - 1].media?.hasAudio == true
                    let touchesNext = k + 1 < items.count && items[k + 1].start == it.end && items[k + 1].media?.hasAudio == true && it.end <= total
                    var fi = BrollTime.t(m.placement.fadeIn), fo = BrollTime.t(m.placement.fadeOut)
                    if !touchesPrev { fi = max(fi, BrollMixPlan.antiClick) }
                    if !touchesNext { fo = max(fo, BrollMixPlan.antiClick) }
                    if it.end > total { fo = max(fo, BrollMixPlan.endFade) }
                    ramps += BrollMixPlan.item(start: s, end: e, level: t.volume, fadeIn: fi, fadeOut: fo)
                }
                if let ct { audioInputs.append((ct, ramps)) }
            }
        }

        // MARK: Görüntü talimatları
        var vc: AVMutableVideoComposition?
        if includeVideo, !layers.isEmpty {
            // Ana izin talimatları (bindirmesiz), sonra her katman sınırında dilimlenir
            var main: [(range: CMTimeRange, a: BrollLayer, b: BrollLayer?, kind: BrollTransitionKind, variant: Int)] = []
            for (i, s) in sp.enumerated() where i < layers.count {
                let soloStart = s.contentStart + s.inT
                let soloEnd = s.contentEnd - s.outT
                if soloEnd > soloStart {
                    main.append((CMTimeRange(start: soloStart, end: soloEnd), layers[i], nil, .cut, i))
                }
                if s.outT > .zero, i + 1 < layers.count {
                    main.append((CMTimeRange(start: soloEnd, end: s.contentEnd), layers[i], layers[i + 1], s.outKind, i))
                }
            }
            var cuts = Set<CMTime>()
            for o in overlays {
                cuts.insert(BrollTime.convert(o.overlay.start))
                cuts.insert(BrollTime.convert(o.end))
            }
            let sortedCuts = cuts.sorted()
            var list: [BrollInstruction] = []
            for m in main {
                var points = [m.range.start]
                points += sortedCuts.filter { $0 > m.range.start && $0 < m.range.end }
                points.append(m.range.end)
                for j in 0..<(points.count - 1) {
                    let r = CMTimeRange(start: points[j], end: points[j + 1])
                    let ov = overlays.filter { $0.overlay.start < r.end && $0.end > r.start }
                        .sorted { $0.order < $1.order }.map { $0.overlay }
                    list.append(BrollInstruction(timeRange: r, canvas: canvas, a: m.a, b: m.b, transition: m.kind, variant: m.variant,
                                                 transitionRange: m.b != nil ? m.range : nil, overlays: ov))
                }
            }
            let c = AVMutableVideoComposition()
            c.customVideoCompositorClass = BrollCompositor.self
            c.renderSize = canvas
            c.frameDuration = BrollTime.frame
            c.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
            c.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
            c.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
            c.instructions = list
            vc = c
        }

        var audioMix: AVMutableAudioMix?
        var plans: [[BrollVolumeRamp]] = []
        if !audioInputs.isEmpty {
            let m = AVMutableAudioMix()
            var params: [AVMutableAudioMixInputParameters] = []
            for (t, ramps) in audioInputs {
                let p = AVMutableAudioMixInputParameters(track: t)
                // Liste geçerli olmalı (denemeler bunu denetler); değilse çökmemek için onarılmış hâli uygulanır
                BrollMixPlan.apply(BrollMixPlan.isValid(ramps) ? ramps : BrollMixPlan.sanitize(ramps), to: p)
                params.append(p)
                plans.append(ramps)
            }
            m.inputParameters = params
            audioMix = m
        }
        var built = Built(composition: comp, videoComposition: vc, hasVideo: vc != nil, hasAudio: !audioInputs.isEmpty, audioMix: audioMix)
        built.volumeRamps = plans
        return built
    }

    /// Bu zamandaki kare (testler ve küçük resimler için; oynatıcıdan bağımsız)
    func brollInstruction(at t: CMTime, in vc: AVVideoComposition) -> BrollInstruction? {
        vc.instructions.compactMap { $0 as? BrollInstruction }.first { $0.timeRange.containsTime(t) }
    }
}
