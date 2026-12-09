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

/// Bir parçanın çizim bilgisi
struct BrollLayer: @unchecked Sendable {
    enum Source { case still(URL), video(CMPersistentTrackID) }
    let source: Source
    let orientation: CGImagePropertyOrientation
    let motion: BrollMotion?
    let contentStart: CMTime
    let content: CMTime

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
    let placement: BrollPlacement
    /// Öğenin zaman çizelgesindeki başı ve (kesilmemiş) süresi
    let start: CMTime
    let duration: CMTime

    /// Saydamlık × yumuşak giriş / çıkış (her biri öğenin yarısıyla sınırlı)
    func alpha(at t: CMTime) -> Double {
        let d = duration.seconds
        guard d > 0 else { return 0 }
        let local = (t - start).seconds
        var f = 1.0
        let fi = min(max(0, placement.fadeIn), d / 2), fo = min(max(0, placement.fadeOut), d / 2)
        if fi > 0 { f = min(f, local / fi) }
        if fo > 0 { f = min(f, (d - local) / fo) }
        return max(0, min(1, f)) * max(0, min(1, placement.opacity))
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
            return BrollFrame.compose(src, canvas: canvas, motion: l.motion, u: l.progress(at: t))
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
            if let img = overlay(o, at: t, frame: frame) { base = img.composited(over: base) }
        }
        return base.cropped(to: rect)
    }

    private func overlay(_ o: BrollOverlay, at t: CMTime, frame: (CMPersistentTrackID) -> CVPixelBuffer?) -> CIImage? {
        let alpha = o.alpha(at: t)
        guard alpha > 0.001 else { return nil }
        let rect = CGRect(origin: .zero, size: canvas)
        var img: CIImage
        switch o.source {
        case .title(let title):
            img = BrollTitleRenderer.image(title, canvas: canvas, t: max(0, (t - o.start).seconds), duration: o.duration.seconds)
        case .still(let url):
            guard let s = BrollRenderer.shared.still(url, canvas: canvas) else { return nil }
            img = BrollFrame.compose(s, canvas: canvas, motion: nil, u: 0)
        case .video(let id):
            guard let pb = frame(id) else { return nil }
            img = BrollFrame.compose(BrollRenderer.videoImage(pb, orientation: o.orientation), canvas: canvas, motion: nil, u: 0)
        }
        let p = o.placement
        if abs(p.scale - 1) > 1e-6 || abs(p.center.x - 0.5) > 1e-6 || abs(p.center.y - 0.5) > 1e-6 {
            let s = max(0.01, p.scale)
            img = img.transformed(by: CGAffineTransform(translationX: -canvas.width / 2, y: -canvas.height / 2)
                .concatenating(CGAffineTransform(scaleX: s, y: s))
                .concatenating(CGAffineTransform(translationX: canvas.width * p.center.x, y: canvas.height * p.center.y)))
        }
        if alpha < 0.999 {
            img = img.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: alpha)])
        }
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

    static func track(_ url: URL) -> (AVAssetTrack, CMTimeRange)? {
        lock.lock(); defer { lock.unlock() }
        if let c = cache[url.path], FileManager.default.fileExists(atPath: url.path) { return (c.1, c.2) }
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let sem = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var result: (AVAssetTrack, CMTimeRange)?
        Task.detached {
            if let t = try? await asset.loadTracks(withMediaType: .audio).first,
               let r = try? await t.load(.timeRange) { result = (t, r) }
            sem.signal()
        }
        sem.wait()
        guard let r = result else { return nil }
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
                                     contentStart: s.contentStart, content: s.content))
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
                    let o: BrollOverlay
                    switch it.content {
                    case .title(let title):
                        o = BrollOverlay(source: .title(title), orientation: .up, placement: BrollPlacement(fadeIn: 0, fadeOut: 0),
                                         start: it.start, duration: it.duration)
                    case .media(let m):
                        if m.isStill {
                            o = BrollOverlay(source: .still(m.source), orientation: .up, placement: m.placement,
                                             start: it.start, duration: it.duration)
                        } else {
                            guard let src = sources[m.source], let st = src.videoTrack else { continue }
                            if ct == nil { ct = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) }
                            guard let ct else { continue }
                            if s > end { ct.insertEmptyTimeRange(CMTimeRange(start: end, end: s)) }
                            placeRange(CMTimeRange(start: m.offset, duration: e - s), of: st, trackRange: src.videoTimeRange, into: ct, at: s)
                            end = e
                            o = BrollOverlay(source: .video(ct.trackID), orientation: BrollRenderer.orientation(src.transform),
                                             placement: m.placement, start: it.start, duration: it.duration)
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
