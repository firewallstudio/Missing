import AVFoundation
import CoreImage

// MARK: - B-roll: kompozisyon ve kare birleştirici
//
// Zaman çizelgesi AVMutableComposition'a şöyle çevrilir:
//  • video parçaları iki görüntü izine sırayla (A, B, A…) konur, böylece geçişte iki parça üst üste biner;
//    hız, `BrollTimeMap` parçalarıyla scaleTimeRange ile uygulanır (eğri = birçok sabit hızlı küçük parça);
//  • durağan görsellerin izi yoktur, kareyi birleştirici görselden çizer. Her karenin bir kaynağı olsun diye
//    zaman çizelgesi boyunca küçük siyah bir "saat" videosu (geçici klasörde bir kez yazılır) üçüncü izde durur;
//  • "Klip sesleri" açıksa ses de iki ize konur; AVAudioMix geçişlerde sesleri birbirine geçirir.
// Görüntü, özel AVVideoCompositing (BrollCompositor) ile çizilir: talimatlar (BrollInstruction) hangi parçanın,
// hangi geçişin, ne zaman çizileceğini taşır. Önizleme, dışa aktarma ve kare alma aynı yoldan geçer.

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

    init(timeRange: CMTimeRange, canvas: CGSize, a: BrollLayer, b: BrollLayer?, transition: BrollTransitionKind, variant: Int) {
        self.timeRange = timeRange
        self.canvas = canvas
        self.a = a
        self.b = b
        self.transition = transition
        self.variant = variant
        var ids: [NSValue] = []
        for l in [a, b].compactMap({ $0 }) {
            if case .video(let id) = l.source { ids.append(NSNumber(value: id)) }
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
        guard let b else { return ia }
        let p = (t - timeRange.start).seconds / max(timeRange.duration.seconds, 1e-6)
        let f = Int((t.seconds * Double(BrollTime.fps)).rounded())
        return BrollTransitions.render(transition, a: ia, b: layer(b), p: p, canvas: canvas, variant: variant, frame: f)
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

// MARK: - Kompozisyon

extension MediaEditProject {
    func buildBrollComposition(includeVideo: Bool, includeAudio: Bool) -> Built {
        let comp = AVMutableComposition()
        guard let settings = broll else { return Built(composition: comp, videoComposition: nil, hasVideo: false, hasAudio: false) }
        let canvas = settings.canvas.size
        let sp = spans
        let total = duration
        let wantAudio = includeAudio && settings.clipAudio
            && segments.contains { $0.clip?.isStill == false && (sources[$0.source]?.hasAudio ?? false) }

        var vTracks: [AVMutableCompositionTrack] = []
        var aTracks: [AVMutableCompositionTrack] = []
        var vEnd: [CMTime] = [.zero, .zero]
        var aEnd: [CMTime] = [.zero, .zero]
        var layers: [BrollLayer] = []
        var mixParams: [AVMutableAudioMixInputParameters] = []

        if includeVideo {
            vTracks = (0..<2).compactMap { _ in comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) }
        }
        if wantAudio {
            aTracks = (0..<2).compactMap { _ in comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) }
            mixParams = aTracks.map { AVMutableAudioMixInputParameters(track: $0) }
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
                let minFade = CMTime(value: 240, timescale: BrollTime.scale)
                var fin = max(s.inT, minFade), fout = max(s.outT, minFade)
                // Çok kısa parçada iki yumuşak geçiş üst üste binmesin (AVAudioMix çakışan rampada çöker):
                // içerik ikisine oranla bölünür
                if s.content < fin + fout {
                    let k = s.content.seconds / max((fin + fout).seconds, 1e-9)
                    fin = min(s.content, CMTime(value: CMTimeValue((Double(BrollTime.convert(fin).value) * k).rounded(.down)), timescale: BrollTime.scale))
                    fout = s.content - fin
                }
                let mp = mixParams[lane]
                mp.setVolumeRamp(fromStartVolume: 0, toEndVolume: 1, timeRange: CMTimeRange(start: s.contentStart, duration: fin))
                if s.content > fin + fout {
                    mp.setVolume(1, at: s.contentStart + fin)
                }
                mp.setVolumeRamp(fromStartVolume: 1, toEndVolume: 0, timeRange: CMTimeRange(start: s.contentEnd - fout, end: s.contentEnd))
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
        let usedAudio = aTracks.enumerated().filter { aEnd[$0.offset] > .zero }

        var vc: AVMutableVideoComposition?
        if includeVideo, !layers.isEmpty {
            var list: [BrollInstruction] = []
            for (i, s) in sp.enumerated() where i < layers.count {
                let soloStart = s.contentStart + s.inT
                let soloEnd = s.contentEnd - s.outT
                if soloEnd > soloStart {
                    list.append(BrollInstruction(timeRange: CMTimeRange(start: soloStart, end: soloEnd), canvas: canvas,
                                                 a: layers[i], b: nil, transition: .cut, variant: i))
                }
                if s.outT > .zero, i + 1 < layers.count {
                    list.append(BrollInstruction(timeRange: CMTimeRange(start: soloEnd, end: s.contentEnd), canvas: canvas,
                                                 a: layers[i], b: layers[i + 1], transition: s.outKind, variant: i))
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
        var mix: AVMutableAudioMix?
        if !usedAudio.isEmpty {
            let m = AVMutableAudioMix()
            m.inputParameters = usedAudio.map { mixParams[$0.offset] }
            mix = m
        }
        return Built(composition: comp, videoComposition: vc, hasVideo: vc != nil, hasAudio: !usedAudio.isEmpty, audioMix: mix)
    }

    /// Bu zamandaki kare (testler ve küçük resimler için; oynatıcıdan bağımsız)
    func brollInstruction(at t: CMTime, in vc: AVVideoComposition) -> BrollInstruction? {
        vc.instructions.compactMap { $0 as? BrollInstruction }.first { $0.timeRange.containsTime(t) }
    }
}
