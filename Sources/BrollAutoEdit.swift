import AVFoundation
import CoreGraphics

// MARK: - B-roll: kendiliğinden kurgu
//
// Seçilen dosyalardan (Dosyalar penceresindeki sırayla) zaman çizelgesi kurar. Saf işlev: aynı girdi (dosyalar,
// geçiş biçimi, tuval, tempo, tohum) hep aynı kurguyu verir; analiz (videonun en iyi kısmı) ayrı ve önceden yapılır.
//  • Görsel: tempoya göre ~2–3,5 sn, komşular aynı hareketi yapmaz (yakınlaş, kaydır, uzaklaş…);
//  • Video: baştan / sondan 0,3 sn uzak, uzunsa en hareketli ve net kısmından birkaç saniye; komşu geçiş
//    enerjikse hız eğrisiyle hızlanarak girer / çıkar. Kaynağın yetmediği hiçbir şey istenmez;
//  • Geçiş: seçilen tür her yerde ya da karışık (art arda aynısı yok, sert geçişler aralıklı).

/// Kurguya giren bir dosyanın bilgisi
struct BrollItem {
    let url: URL
    let isStill: Bool
    /// Görünen boyut (yönlendirme / döndürme uygulanmış)
    let size: CGSize
    /// Video süresi (sn); görselde 0
    let duration: Double
    let hasAudio: Bool
    /// Analizin önerdiği en iyi kısmın ortası (sn)
    var best: Double?

    init(url: URL, isStill: Bool, size: CGSize, duration: Double, hasAudio: Bool, best: Double? = nil) {
        self.url = url; self.isStill = isStill; self.size = size; self.duration = duration; self.hasAudio = hasAudio; self.best = best
    }

    init(_ src: MediaSource, best: Double? = nil) {
        self.init(url: src.url, isStill: src.isStill, size: src.displaySize, duration: src.isStill ? 0 : src.duration.seconds,
                  hasAudio: src.hasAudio, best: best)
    }
}

enum BrollAutoEdit {
    static let soft: [BrollTransitionKind] = [.filmDissolve, .focusPull, .lumaFade, .veil, .softWipe]
    static let strong: [BrollTransitionKind] = [.glide, .curtain]
    /// İmza geçişler: her tur bunların hepsi birer kez çıkar (sıra karışık). 4.10.4: sade takım; flaş, glitch,
    /// dönme, hızlı kaydırma gibi sert geçişler artık yalnız elle seçilir
    static let signature: [BrollTransitionKind] = [.filmDissolve, .focusPull, .lumaFade, .softWipe, .glide, .veil, .curtain]
    /// Bütün ekranı bozan sert geçişler: ikisi yan yana gelmez
    static let harsh: Set<BrollTransitionKind> = [.flash, .glitch]

    /// Karışık dizi. İmza geçişler bir deste gibi dağıtılır: biri tekrar etmeden önce hepsi birer kez gelir.
    /// Art arda aynı tür yok, en fazla iki sert geçiş üst üste, flaş ve glitch yan yana gelmez.
    /// Her destenin arasında bazen bir nefes (çözülme, daha seyrek kesme). Aynı tohum hep aynı diziyi verir.
    static func mixedKinds(count: Int, seed: UInt64) -> [BrollTransitionKind] {
        var rng = BrollRandom(seed: seed)
        var out: [BrollTransitionKind] = []
        var deck: [BrollTransitionKind] = []
        var strongRun = 0
        var breatherDue = false
        func shuffled() -> [BrollTransitionKind] {
            var d = signature
            for i in stride(from: d.count - 1, to: 0, by: -1) { d.swapAt(i, rng.int(i + 1)) }
            return d
        }
        func fits(_ k: BrollTransitionKind) -> Bool {
            if k == out.last { return false }
            if k.isStrong && strongRun >= 2 { return false }
            if harsh.contains(k), let l = out.last, harsh.contains(l) { return false }
            return true
        }
        /// Kurallara baştan sona uyan bir deste sırası (karıştırıp dener; bulamazsa düz karışık)
        func playable(after last: BrollTransitionKind?, run: Int) -> [BrollTransitionKind] {
            for _ in 0..<400 {
                let d = shuffled()
                var prev = last, r = run, ok = true
                for k in d {
                    if k == prev || (k.isStrong && r >= 2) || (harsh.contains(k) && prev.map(harsh.contains) == true) { ok = false; break }
                    r = k.isStrong ? r + 1 : 0
                    prev = k
                }
                if ok { return d }
            }
            return shuffled()
        }
        /// Destenin sonunda sert geçişler yığılmasın: sert kartlar yumuşaklara göre çoksa önce yumuşak
        func choose() -> Int? {
            let strongLeft = deck.filter(\.isStrong).count, softLeft = deck.count - strongLeft
            if strongLeft > 2 * softLeft + (2 - strongRun), let i = deck.firstIndex(where: { !$0.isStrong && fits($0) }) { return i }
            return deck.firstIndex(where: fits)
        }
        for _ in 0..<max(0, count) {
            if deck.isEmpty {
                breatherDue = !out.isEmpty && rng.unit() < 0.5
                deck = playable(after: breatherDue ? .dipBlack : out.last, run: breatherDue ? 0 : strongRun)
            }
            var pick: BrollTransitionKind
            if breatherDue {
                pick = rng.unit() < 0.3 ? .cut : .dipBlack
                if pick == out.last { pick = pick == .cut ? .dipBlack : .cut }
                breatherDue = false
            } else if let i = choose() {
                pick = deck.remove(at: i)
            } else if let k = [BrollTransitionKind.filmDissolve, .focusPull].first(where: fits) {
                pick = k                               // destede uyan yoksa yumuşak bir imza
            } else if out.last != .dissolve {
                pick = .dissolve
            } else {
                pick = deck.remove(at: deck.firstIndex { $0 != out.last } ?? 0)
            }
            out.append(pick)
            strongRun = pick.isStrong ? strongRun + 1 : 0
        }
        return out
    }

    static func transitions(count: Int, style: BrollTransitionKind?, pace: BrollPace, seed: UInt64) -> [BrollTransition] {
        let kinds = style.map { Array(repeating: $0, count: max(0, count)) } ?? mixedKinds(count: count, seed: seed)
        return kinds.map { .standard($0, pace: pace) }
    }

    /// Görselin hareket seçenekleri (oranına göre)
    static func motions(for size: CGSize, canvas: BrollCanvas) -> [BrollMotion] {
        let c = canvas.size
        if BrollFrame.isOffAspect(size, canvas: c) { return [.zoomIn, .zoomOut] }
        let a = size.width / max(1, size.height), ca = c.width / c.height
        if a > ca * 1.15 { return [.panRight, .zoomIn, .panLeft, .zoomOut] }
        if a < ca / 1.15 { return [.panUp, .zoomIn, .panDown, .zoomOut] }
        return [.zoomIn, .panRight, .zoomOut, .panLeft]
    }

    /// Tek dosyanın parçası. `avoid`: komşu görsellerin hareketleri
    static func clip(for item: BrollItem, canvas: BrollCanvas, pace: BrollPace, avoid: [BrollMotion],
                     transitionIn: BrollTransitionKind?, transitionOut: BrollTransitionKind?,
                     transition: BrollTransition, rng: inout BrollRandom) -> MediaSegment {
        if item.isStill {
            let options = motions(for: item.size, canvas: canvas)
            let pool = options.filter { !avoid.contains($0) }
            let m = (pool.isEmpty ? options : pool)[rng.int((pool.isEmpty ? options : pool).count)]
            let secs = pace.stillSeconds * (0.92 + 0.16 * rng.unit())
            let range = CMTimeRange(start: .zero, duration: BrollTime.frames(secs))
            return MediaSegment(source: item.url, range: range, hasVideo: true, hasAudio: false,
                                clip: BrollClip(isStill: true, rampBase: range, motion: m, transition: transition))
        }
        let dur = item.duration
        let lo = dur > 1.6 ? 0.3 : 0, hi = dur > 1.6 ? dur - 0.3 : dur
        let usable = max(0, hi - lo)
        let ein = transitionIn?.isEnergetic ?? false, eout = transitionOut?.isEnergetic ?? false
        var curve: BrollCurve = ein && eout ? .fastSlowFast : (eout ? .fastOut : (ein ? .fastIn : .constant))
        if pace == .calm && !(ein && eout) { curve = .constant }
        let target = pace.videoSeconds * (0.94 + 0.12 * rng.unit())
        var need = target * curve.averageSpeed
        if need > usable {
            curve = .constant
            need = min(target, usable)
        }
        need = max(min(usable, 0.2), need)
        let center = item.best ?? (lo + usable / 2)
        let start = max(lo, min(hi - need, center - need / 2))
        let range = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 6000),
                                end: CMTime(seconds: min(dur, start + need), preferredTimescale: 6000))
        return MediaSegment(source: item.url, range: range, hasVideo: true, hasAudio: item.hasAudio,
                            clip: BrollClip(isStill: false, speed: BrollSpeed(curve: curve, rate: 1), rampBase: range,
                                            motion: .zoomIn, transition: transition))
    }

    /// Bütün kurgu
    static func build(_ items: [BrollItem], style: BrollTransitionKind?, canvas: BrollCanvas, pace: BrollPace,
                      seed: UInt64) -> [MediaSegment] {
        guard !items.isEmpty else { return [] }
        let trans = transitions(count: items.count - 1, style: style, pace: pace, seed: seed)
        var rng = BrollRandom(seed: seed ^ 0xA5A5_5A5A_DEAD_BEEF)
        var out: [MediaSegment] = []
        var lastMotion: BrollMotion?
        for (i, item) in items.enumerated() {
            let tin = i > 0 ? trans[i - 1].kind : nil
            let tout = i < trans.count ? trans[i].kind : nil
            let seg = clip(for: item, canvas: canvas, pace: pace, avoid: lastMotion.map { [$0] } ?? [],
                           transitionIn: tin, transitionOut: tout, transition: i < trans.count ? trans[i] : .cut, rng: &rng)
            if seg.clip?.isStill == true { lastMotion = seg.clip?.motion }
            out.append(seg)
        }
        return out
    }

    // MARK: Analiz (en iyi kısım)

    /// Videonun en hareketli ve net kısmının ortası. Kısa videoda nil (ortası alınır). İptal edilebilir.
    static func analyse(_ src: MediaSource, target: Double) async -> Double? {
        let dur = src.duration.seconds
        guard src.hasVideo, !src.isStill, dur > target * 1.6 + 0.6 else { return nil }
        let lo = 0.3, hi = dur - 0.3
        let n = max(5, min(12, Int((hi - lo) / 0.6)))
        let gen = AVAssetImageGenerator(asset: src.asset)
        gen.appliesPreferredTrackTransform = false
        gen.maximumSize = CGSize(width: 72, height: 72)
        let tol = CMTime(value: 1, timescale: 4)
        gen.requestedTimeToleranceBefore = tol
        gen.requestedTimeToleranceAfter = tol
        var times: [Double] = []
        var frames: [[Float]] = []
        for k in 0..<n {
            if Task.isCancelled { return nil }
            let t = lo + (hi - lo) * (Double(k) + 0.5) / Double(n)
            guard let img = try? await gen.image(at: CMTime(seconds: t, preferredTimescale: 600)).image,
                  let g = gray(img, side: 32) else { continue }
            times.append(t)
            frames.append(g)
        }
        guard frames.count >= 3 else { return nil }
        var scores: [Double] = []
        for (k, f) in frames.enumerated() {
            let mean = Double(f.reduce(0, +)) / Double(f.count)
            var sharp = 0.0, varSum = 0.0
            for y in 1..<31 {
                for x in 1..<31 {
                    let i = y * 32 + x
                    let lap = 4 * f[i] - f[i - 1] - f[i + 1] - f[i - 32] - f[i + 32]
                    sharp += Double(abs(lap))
                    varSum += Double((f[i] - Float(mean)) * (f[i] - Float(mean)))
                }
            }
            sharp /= 900
            let contrast = (varSum / 900).squareRoot()
            var motion = 0.0
            let other = k > 0 ? frames[k - 1] : (frames.count > 1 ? frames[1] : f)
            for i in 0..<f.count { motion += Double(abs(f[i] - other[i])) }
            motion /= Double(f.count)
            let dark = mean < 0.1 ? 0.6 : (mean > 0.93 ? 0.4 : 0)
            scores.append(sharp * 4 + min(motion, 0.25) * 3 + contrast * 1.5 - dark)
        }
        var bestT: Double?
        var bestS = -Double.infinity
        let half = target / 2
        for c in times {
            let cc = max(lo + half, min(hi - half, c))
            let inWin = zip(times, scores).filter { abs($0.0 - cc) <= half + 0.3 }.map { $0.1 }
            guard !inWin.isEmpty else { continue }
            let s = inWin.reduce(0, +) / Double(inWin.count)
            if s > bestS { bestS = s; bestT = cc }
        }
        return bestT
    }

    private static func gray(_ img: CGImage, side: Int) -> [Float]? {
        var px = [UInt8](repeating: 0, count: side * side)
        guard let ctx = CGContext(data: &px, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        ctx.interpolationQuality = .low
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: side, height: side))
        return px.map { Float($0) / 255 }
    }
}

// MARK: - Proje kurma (Dosyalar'dan "B-roll video oluştur")

enum BrollBuilder {
    /// Dosyaları yükler, videoları inceler, kurguyu kurar. `progress` 0…1 (ana iş parçacığına gelir).
    @MainActor static func makeProject(_ urls: [URL], style: BrollTransitionKind?, canvas: BrollCanvas, pace: BrollPace,
                                       progress: @escaping (Double) -> Void) async throws -> MediaEditProject {
        var sources: [URL: MediaSource] = [:]
        var items: [BrollItem] = []
        let usable = urls.filter(BrollMedia.isUsable)
        let videoCount = max(1, usable.filter { !BrollMedia.isImage($0) }.count)
        var done = 0
        for u in usable {
            try Task.checkCancellation()
            do {
                let src: MediaSource
                if BrollMedia.isImage(u) {
                    src = try await Task.detached(priority: .userInitiated) { try MediaSource.loadStill(u) }.value
                } else {
                    src = try await MediaSource.load(u)
                }
                guard src.hasVideo else { continue }
                var best: Double?
                if !src.isStill {
                    // Ayrık görev değil: "Vazgeç" (görevin iptali) incelemeye de ulaşsın. İşlev yalıtılmamış
                    // (nonisolated async), ana iş parçacığında çalışmaz
                    best = await BrollAutoEdit.analyse(src, target: pace.videoSeconds)
                    done += 1
                    progress(Double(done) / Double(videoCount) * 0.95)
                }
                sources[u] = src
                items.append(BrollItem(src, best: best))
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                continue   // okunamayan dosya atlanır
            }
        }
        try Task.checkCancellation()
        guard !items.isEmpty else { throw MediaEditError.noTracks(urls.first ?? URL(fileURLWithPath: "/")) }
        _ = await Task.detached(priority: .userInitiated) { BrollPlaceholder.track() }.value
        let seed = BrollRandom.seed(for: items.map(\.url))
        let segs = BrollAutoEdit.build(items, style: style, canvas: canvas, pace: pace, seed: seed)
        progress(1)
        let settings = BrollSettings(canvas: canvas, clipAudio: false, style: style, pace: pace, seed: seed)
        return MediaEditProject(broll: settings, sources: sources, segments: segs)
    }
}
