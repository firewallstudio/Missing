import AVFoundation
import Foundation

// MARK: - B-roll: geçiş sesleri
//
// Sesler geliştirme sırasında earshot ile (https://github.com/Leonxlnx/earshot, MIT; tasarımları saf DSP ya da CC0
// kayıtlardan çıkarılmış modeller) üretilip AAC (.m4a, 48 kHz stereo, 96 kbit/sn) olarak `Resources/sfx/` içinde
// gelir; build.sh onları uygulamanın Resources klasörüne `sfx/…` olarak kopyalar, `AppResources.bundle` üzerinden
// okunur. Ses düzeyi: en yüksek anlık (400 ms) yükseklik -16 LUFS, örnek tepesi en çok -1,5 dBFS.
// Süre ve `peak` (sesin enerjisinin en yüksek olduğu an: 30 ms'lik kayan ortalamanın en büyüğü, geçişin ortasına
// oturur) gönderilen dosyanın AVFoundation ile çözülmüş hâlinden ölçülmüştür (AAC'nin başlangıç gecikmesi dosyadaki
// bilgiyle düşülür; ölçüm bunu doğruladı). Paketteki dosya yoksa ilk dokuz tür için eski çalışma anı sentezleyicisi
// devreye girer (`BrollPlaceholder.folder/sfx` içine WAV yazar); dosyası olmayan yeni türler sunulmaz.

enum BrollSFXGroup: String, CaseIterable, Identifiable {
    case whooshes, hits, risers, textures
    var id: String { rawValue }
    var title: String {
        switch self {
        case .whooshes: return L("Vuşlar")
        case .hits: return L("Vuruşlar")
        case .risers: return L("Yükselişler")
        case .textures: return L("Dokular")
        }
    }
}

enum BrollSFXKind: String, CaseIterable, Identifiable, Equatable {
    // 4.8.0'ın türleri (çalışma anı sentezleyicisi bunlar için yedek)
    case whoosh, whip, burn, flash, glitch, riser, swirl, shimmer, breath
    // 4.9.0
    case whoosh2, softWhoosh, deepWhoosh, whip2, fastSwish, reverse, whooshHit
    case impact, impact2, subDrop, shutter, pop, click
    case swooshIn, tapeStop
    case glitch2, flutter, shimmer2, sparkle

    var id: String { rawValue }

    var title: String {
        switch self {
        case .whoosh: return L("Vuş")
        case .whip: return L("Kırbaç")
        case .burn: return L("Film yanığı")
        case .flash: return L("Flaş")
        case .glitch: return L("Glitch")
        case .riser: return L("Yükselen")
        case .swirl: return L("Girdap")
        case .shimmer: return L("Parıltı")
        case .breath: return L("Nefes")
        case .whoosh2: return L("Vuş 2")
        case .softWhoosh: return L("Yumuşak vuş")
        case .deepWhoosh: return L("Derin vuş")
        case .whip2: return L("Kırbaç 2")
        case .fastSwish: return L("Hızlı savuruş")
        case .reverse: return L("Ters vuş")
        case .whooshHit: return L("Vuşlu darbe")
        case .impact: return L("Darbe")
        case .impact2: return L("Darbe 2")
        case .subDrop: return L("Bas düşüşü")
        case .shutter: return L("Deklanşör")
        case .pop: return L("Pop")
        case .click: return L("Tık")
        case .swooshIn: return L("Gelen vuş")
        case .tapeStop: return L("Bant durması")
        case .glitch2: return L("Glitch 2")
        case .flutter: return L("Film çırpıntısı")
        case .shimmer2: return L("Parıltı 2")
        case .sparkle: return L("Işıltı")
        }
    }

    var group: BrollSFXGroup {
        switch self {
        case .whoosh, .whoosh2, .softWhoosh, .deepWhoosh, .whip, .whip2, .fastSwish, .swirl, .reverse, .whooshHit, .breath:
            return .whooshes
        case .impact, .impact2, .subDrop, .flash, .shutter, .pop, .click: return .hits
        case .riser, .swooshIn, .tapeStop: return .risers
        case .burn, .flutter, .glitch, .glitch2, .shimmer, .shimmer2, .sparkle: return .textures
        }
    }

    /// Çalışma anı sentezleyicisinde karşılığı var mı (paketteki dosya yoksa yedek)
    var hasFallback: Bool {
        switch self {
        case .whoosh, .whip, .burn, .flash, .glitch, .riser, .swirl, .shimmer, .breath: return true
        default: return false
        }
    }

    /// Aynı sesin ikinci çekimi (otomatik seçimde geçişten geçişe sırayla kullanılır)
    var secondTake: BrollSFXKind? {
        switch self {
        case .whoosh: return .whoosh2
        case .whip: return .whip2
        case .glitch: return .glitch2
        default: return nil   // parıltının ikinci çekimi film yanığının sesi oldu: ışık sızması hep ilkini alır
        }
    }
}

enum BrollSFX {
    static let sampleRate = 48_000

    static func kind(for t: BrollTransitionKind) -> BrollSFXKind? {
        switch t {
        case .cut: return nil
        case .dissolve: return .breath
        // Film yanığı 4.9'da sıcak bir ışık süpürmesi: çıtırtılı "Film yanığı" sesi yerine parlak, havadar bir
        // süpürme (shine/sweep; ortasında tepe). Film yanığı sesi menüde seçilebilir kalır
        case .burn: return .shimmer2
        case .seamless: return .whoosh
        case .whip: return .whip
        case .zoom: return .riser
        case .lightLeak: return .shimmer
        case .flash: return .flash
        case .glitch: return .glitch
        case .spin: return .swirl
        // Sade geçişler: yumuşak, kısa sesler; siyahtan geçiş sessiz
        case .filmDissolve, .focusPull: return .breath
        case .lumaFade, .veil: return .shimmer
        case .softWipe, .glide, .curtain: return .whoosh
        case .dipBlack: return nil
        }
    }

    /// Otomatik ses, geçişin sırasıyla: tek sıradakiler ikinci çekimi alır (varsa), art arda aynı ses duyulmasın.
    /// Film yanığı → Parıltı 2 olduğundan parıltının ikinci çekimi yok (ışık sızmasıyla karışmasın)
    static func kind(for t: BrollTransitionKind, index: Int) -> BrollSFXKind? {
        guard let k = kind(for: t) else { return nil }
        if index % 2 == 1, let second = k.secondTake, bundledURL(second) != nil { return second }
        return k
    }

    /// Menüde sunulan sesler (dosyası paketteki ya da yedeği olanlar), sırayla
    static var offered: [BrollSFXKind] { BrollSFXKind.allCases.filter { $0.hasFallback || bundledURL($0) != nil } }
    static func offered(in g: BrollSFXGroup) -> [BrollSFXKind] { offered.filter { $0.group == g } }

    /// Paketteki dosyaların ölçülmüş süresi ve tepe anı (48 kHz örnek; AVURLAsset izinin timeRange süresi ve
    /// AVAssetReader ile çözülmüş sesin enerji tepesi). Dosyalar yenilenince yeniden ölçülmeli (agent-burnsfx/sfx3)
    static let bundled: [BrollSFXKind: (frames: Int64, peak: Int64)] = [
        .whoosh: (42526, 21986),
        .whip: (24993, 10794),
        .burn: (70243, 12756),
        .flash: (40161, 16208),
        .glitch: (34489, 32459),
        .riser: (32004, 19239),
        .swirl: (76324, 22549),
        .shimmer: (63058, 18200),
        .breath: (59674, 35586),
        .whoosh2: (52254, 19376),
        .softWhoosh: (47207, 25505),
        .deepWhoosh: (66659, 28678),
        .whip2: (25178, 3407),
        .fastSwish: (16302, 7406),
        .reverse: (57845, 45510),
        .whooshHit: (48501, 7296),
        .impact: (31206, 9114),
        .impact2: (39898, 8537),
        .subDrop: (47882, 11592),
        .shutter: (19298, 5533),
        .pop: (14400, 2622),
        .click: (14400, 988),
        .swooshIn: (53457, 40914),
        .tapeStop: (51266, 2051),
        .glitch2: (31308, 18784),
        .flutter: (40842, 15576),
        .shimmer2: (75072, 32606),
        .sparkle: (38094, 2315),
    ]

    static func bundledURL(_ k: BrollSFXKind) -> URL? {
        guard bundled[k] != nil else { return nil }
        // Bundle yolu önbelleğe alır: dosya sonradan silinmişse de yol dönerdi
        guard let url = AppResources.bundle.url(forResource: k.rawValue, withExtension: "m4a", subdirectory: "sfx"),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var info: [BrollSFXKind: (frames: Int, peak: Int)] = [:]

    static var folder: URL { BrollPlaceholder.folder.appendingPathComponent("sfx", isDirectory: true) }

    /// The sound of a kind as a file: the bundled .m4a, else (first nine kinds) a synthesized 48 kHz stereo WAV
    /// written once into `BrollPlaceholder.folder` + "/sfx" (rewritten if gone). `peak`: the moment inside the
    /// file that belongs on the middle of the transition. Thread safe.
    static func file(_ k: BrollSFXKind) -> (url: URL, duration: CMTime, peak: CMTime)? {
        if let url = bundledURL(k), let m = bundled[k] {
            return (url, CMTime(value: m.frames, timescale: CMTimeScale(sampleRate)),
                    CMTime(value: m.peak, timescale: CMTimeScale(sampleRate)))
        }
        return synthesizedFile(k)
    }

    /// Yedek: çalışma anında üretilen ses (yalnız 4.8.0'ın dokuz türü)
    static func synthesizedFile(_ k: BrollSFXKind) -> (url: URL, duration: CMTime, peak: CMTime)? {
        guard k.hasFallback else { return nil }
        lock.lock(); defer { lock.unlock() }
        let url = folder.appendingPathComponent("\(k.rawValue)-1.wav")
        let fm = FileManager.default
        if let i = info[k], fm.fileExists(atPath: url.path) {
            return (url, CMTime(value: CMTimeValue(i.frames), timescale: CMTimeScale(sampleRate)),
                    CMTime(value: CMTimeValue(i.peak), timescale: CMTimeScale(sampleRate)))
        }
        guard let s = synthesize(k) else { return nil }
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let tmp = folder.appendingPathComponent("\(k.rawValue)-\(UUID().uuidString).tmp.wav")
        guard write(s.left, s.right, to: tmp) else { try? fm.removeItem(at: tmp); return nil }
        try? fm.removeItem(at: url)
        do { try fm.moveItem(at: tmp, to: url) } catch { try? fm.removeItem(at: tmp); return nil }
        let peak = peakFrame(s.left, s.right)
        info[k] = (s.left.count, peak)
        return (url, CMTime(value: CMTimeValue(s.left.count), timescale: CMTimeScale(sampleRate)),
                CMTime(value: CMTimeValue(peak), timescale: CMTimeScale(sampleRate)))
    }

    // MARK: Dosya

    private static func write(_ l: [Float], _ r: [Float], to url: URL) -> Bool {
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: Double(sampleRate), AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 24, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        do {
            let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            guard let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(l.count)),
                  let ch = buf.floatChannelData else { return false }
            buf.frameLength = AVAudioFrameCount(l.count)
            l.withUnsafeBufferPointer { ch[0].update(from: $0.baseAddress!, count: l.count) }
            r.withUnsafeBufferPointer { ch[1].update(from: $0.baseAddress!, count: r.count) }
            try file.write(from: buf)
        } catch { return false }   // AVAudioFile kapsamdan çıkınca kapanır
        return true
    }

    /// Enerjinin en yüksek olduğu örnek: (L² + R²) / 2'nin 30 ms'lik kayan ortalamasının en büyüğü
    static func peakFrame(_ l: [Float], _ r: [Float]) -> Int {
        let n = l.count, w = sampleRate * 30 / 1000
        guard n > 0 else { return 0 }
        var sum = 0.0, best = -1.0, at = 0
        var e = [Double](repeating: 0, count: n)
        for i in 0..<n { e[i] = (Double(l[i]) * Double(l[i]) + Double(r[i]) * Double(r[i])) / 2 }
        for i in 0..<n {
            sum += e[i]
            if i >= w { sum -= e[i - w] }
            if sum > best { best = sum; at = i - min(i, w) / 2 }
        }
        return max(0, at)
    }

    // MARK: Sentez

    static func synthesize(_ k: BrollSFXKind) -> (left: [Float], right: [Float])? {
        var s: Synth
        switch k {
        case .whoosh: s = whoosh()
        case .whip: s = whip()
        case .burn: s = burn()
        case .flash: s = flash()
        case .glitch: s = glitch()
        case .riser: s = riser()
        case .swirl: s = swirl()
        case .shimmer: s = shimmer()
        case .breath: s = breath()
        default: return nil
        }
        // Yumuşak türler biraz daha kısık (hepsi -6 dBFS'te nefes de flaş kadar yüksek olurdu)
        let target: Double
        switch k {
        case .breath: target = -10
        case .shimmer: target = -8
        default: target = -6
        }
        s.finish(peakDB: target)
        return (s.l.map { Float($0) }, s.r.map { Float($0) })
    }

    /// Örnek tamponu ve yardımcılar
    struct Synth {
        let sr = Double(BrollSFX.sampleRate)
        var l: [Double], r: [Double]
        var rng: BrollRandom
        init(seconds: Double, seed: UInt64) {
            let n = Int((seconds * Double(BrollSFX.sampleRate)).rounded())
            l = [Double](repeating: 0, count: n); r = l
            rng = BrollRandom(seed: seed)
        }
        var count: Int { l.count }
        var seconds: Double { Double(l.count) / sr }
        mutating func white() -> Double { rng.unit() * 2 - 1 }
        mutating func add(_ i: Int, _ x: Double, pan: Double) {
            let a = (max(-1, min(1, pan)) + 1) * .pi / 4
            l[i] += x * cos(a); r[i] += x * sin(a)
        }
        mutating func add(_ i: Int, _ xl: Double, _ xr: Double) { l[i] += xl; r[i] += xr }

        /// Uçlarda 4 ms'lik yükseltilmiş kosinüs (ilk ve son örnek tam 0), sonra tepe `peakDB`'ye
        mutating func finish(peakDB: Double) {
            let n = count, f = min(n / 2, Int(sr * 0.004))
            for i in 0..<f {
                let g = 0.5 - 0.5 * cos(.pi * Double(i) / Double(f))
                l[i] *= g; r[i] *= g; l[n - 1 - i] *= g; r[n - 1 - i] *= g
            }
            var m = 0.0
            for i in 0..<n { m = max(m, abs(l[i]), abs(r[i])) }
            guard m > 0 else { return }
            let k = pow(10, peakDB / 20) / m
            for i in 0..<n { l[i] *= k; r[i] *= k }
        }
    }

    /// Durum değişkenli süzgeç (Simper / TPT): kesim frekansı her örnekte değişebilir, kararlı kalır
    struct SVF {
        var ic1 = 0.0, ic2 = 0.0
        mutating func run(_ x: Double, _ cutoff: Double, q: Double, sr: Double) -> (lp: Double, bp: Double, hp: Double) {
            let g = tan(.pi * max(10, min(cutoff, sr * 0.45)) / sr), k = 1 / q
            let a1 = 1 / (1 + g * (g + k)), a2 = g * a1, a3 = g * a2
            let v3 = x - ic2
            let v1 = a1 * ic1 + a2 * v3
            let v2 = ic2 + a2 * ic1 + a3 * v3
            ic1 = 2 * v1 - ic1; ic2 = 2 * v2 - ic2
            return (v2, v1 * k, x - k * v1 - v2)   // bant geçiren tepe kazancı 1
        }
    }

    /// Yumuşak tepe: 0'dan `peak`'e sinüsle yükselir (`rise` üssü), sonra `fall` üssüyle iner
    static func bell(_ t: Double, peak: Double, end: Double, rise: Double = 2, fall: Double = 2) -> Double {
        if t <= 0 || t >= end { return 0 }
        if t < peak { return pow(sin(.pi / 2 * t / peak), rise) }
        return pow(cos(.pi / 2 * (t - peak) / max(1e-6, end - peak)), fall)
    }
    static func lerp(_ a: Double, _ b: Double, _ u: Double) -> Double { a + (b - a) * max(0, min(1, u)) }
    /// Logaritmik kayma (frekanslar için)
    static func glide(_ a: Double, _ b: Double, _ u: Double) -> Double { a * pow(b / a, max(0, min(1, u))) }

    // Kesintisiz: yumuşak, havadar vuş. İki ayrı gürültü akışı (genişlik), bant geçiren süzgeç
    // 300 Hz → 2,4 kHz → 500 Hz, soldan sağa geçer
    static func whoosh() -> Synth {
        var s = Synth(seconds: 0.95, seed: 0x5EA1)
        var fl = SVF(), fr = SVF(), fl2 = SVF(), fr2 = SVF(), body = SVF()
        let peak = 0.52
        for i in 0..<s.count {
            let t = Double(i) / s.sr, u = t / s.seconds
            let e = bell(t, peak: peak, end: s.seconds, rise: 2.2, fall: 1.6)
            let c = t < peak ? glide(300, 2400, t / peak) : glide(2400, 500, (t - peak) / (s.seconds - peak))
            let nc = s.white() * 0.6
            // İki kat bant geçiren: eteklerdeki tıslama kısılır, ses odaklı ve yumuşak kalır
            let xl = fl2.run(fl.run(nc + s.white() * 0.4, c, q: 0.9, sr: s.sr).bp, c, q: 0.9, sr: s.sr).bp
            let xr = fr2.run(fr.run(nc + s.white() * 0.4, c * 1.06, q: 0.9, sr: s.sr).bp, c * 1.06, q: 0.9, sr: s.sr).bp
            let lowAir = body.run(s.white(), c * 0.5, q: 0.7, sr: s.sr).lp * 0.5
            let pan = lerp(-0.7, 0.7, u)
            let a = (pan + 1) * .pi / 4
            s.add(i, e * (xl + lowAir) * cos(a) * 1.2, e * (xr + lowAir) * sin(a) * 1.2)
        }
        return s
    }

    // Hızlı kaydırma: kısa ve parlak kırbaç. Bant 700 Hz → 7 kHz'e hızla kayar, tepede kısa bir şaklama,
    // ardından hızlı düşüş; soldan sağa çok hızlı
    static func whip() -> Synth {
        var s = Synth(seconds: 0.42, seed: 0xB1B)
        var f1 = SVF(), f2 = SVF(), crack = SVF()
        let peak = 0.25
        for i in 0..<s.count {
            let t = Double(i) / s.sr
            let e = bell(t, peak: peak, end: s.seconds, rise: 4.0, fall: 5.0)
            let c = t < peak ? glide(700, 7000, pow(t / peak, 1.6)) : glide(7000, 2500, (t - peak) / (s.seconds - peak))
            let n = s.white()
            let x = f1.run(n, c, q: 1.6, sr: s.sr).bp + 0.5 * f2.run(n, c * 0.5, q: 1.2, sr: s.sr).bp
            // Şaklama: tepenin hemen önünde 12 ms'lik tiz gürültü patlaması
            let dc = t - (peak - 0.004)
            let ce = dc >= 0 && dc < 0.012 ? exp(-dc / 0.003) : 0
            let ck = crack.run(s.white(), 5000, q: 0.7, sr: s.sr).hp * ce * 0.9
            let pan = lerp(-0.85, 0.85, (t - 0.12) / 0.22)
            s.add(i, e * x * 1.3 + ck, pan: pan)
        }
        return s
    }

    // Film yanığı: havadar kabarma, üstünde çıtırtı; tepeden sonra makaranın ucu kapıda çarpar gibi
    // yavaşlayan pırpır (24 → 7 Hz). Uzunluk 1,4 sn, tepe ~0,62 sn
    static func burn() -> Synth {
        var s = Synth(seconds: 1.4, seed: 0xF11A)
        var airL = SVF(), airR = SVF(), airL2 = SVF(), airR2 = SVF(), lowL = SVF(), tickL = SVF(), tickR = SVF()
        let peak = 0.62
        var phase = 0.0
        // Çıtırtı uyarımı: seyrek, rastgele genlikli dürtüler (yoğunluk tepeye doğru artar)
        var impL = [Double](repeating: 0, count: s.count), impR = impL
        for i in 0..<s.count {
            let t = Double(i) / s.sr
            let rate = 25 + 140 * bell(t, peak: peak, end: s.seconds, rise: 1.5, fall: 1.2)
            if s.rng.unit() < rate / s.sr {
                // Kısa (0,1–0,6 ms) gürültü kıvılcımı, rastgele genlik ve konum
                let a = pow(s.rng.unit(), 2.0) * 2.2
                let p = s.rng.unit()
                let len = 5 + s.rng.int(24)
                for j in 0..<len where i + j < s.count {
                    let v = s.white() * a * (1 - Double(j) / Double(len))
                    impL[i + j] += v * (1 - p); impR[i + j] += v * p
                }
            }
        }
        for i in 0..<s.count {
            let t = Double(i) / s.sr
            let e = bell(t, peak: peak, end: s.seconds, rise: 1.8, fall: 1.4)
            // Pırpır: tepeden sonra yavaşlar ve derinleşir
            let after = max(0, (t - peak) / (s.seconds - peak))
            let rate = lerp(24, 7, pow(after, 0.7))
            phase += rate / s.sr
            let depth = 0.35 + 0.55 * after
            let flap = 1 - depth * pow(0.5 + 0.5 * cos(2 * .pi * phase), 4)
            let c = t < peak ? glide(500, 3200, t / peak) : glide(3200, 900, after)
            let nc = s.white()
            let al = airL2.run(airL.run(nc * 0.7 + s.white() * 0.3, c, q: 0.8, sr: s.sr).bp, c, q: 0.8, sr: s.sr).bp * 1.3
            let ar = airR2.run(airR.run(nc * 0.7 + s.white() * 0.3, c * 1.08, q: 0.8, sr: s.sr).bp, c * 1.08, q: 0.8, sr: s.sr).bp * 1.3
            let low = lowL.run(nc, 180, q: 0.7, sr: s.sr).lp * 0.45   // gövde
            let drift = lerp(-0.35, 0.35, t / s.seconds)              // hava yavaşça soldan sağa
            let gl = cos((drift + 1) * .pi / 4) * 1.414, gr = sin((drift + 1) * .pi / 4) * 1.414
            let tl = tickL.run(impL[i], 1500, q: 0.7, sr: s.sr).hp
            let tr = tickR.run(impR[i], 1700, q: 0.7, sr: s.sr).hp
            let crackle = 0.35 + 0.65 * e
            // Çıtırtının tepeleri yumuşakça sınırlanır: tek bir kıvılcım bütün sesin seviyesini belirlemesin
            let cl = 0.22 * tanh(tl * crackle / 0.22), cr = 0.22 * tanh(tr * crackle / 0.22)
            s.add(i, e * flap * (al * gl + low) + cl, e * flap * (ar * gr + low) + cr)
        }
        return s
    }

    // Flaş: kondansatör vızıltısı yükselir (2,5 → 6 kHz), patlama (çıt + tiz gürültü + alçak gümleme),
    // kısa parlak kuyruk. Tepe patlamada (0,30 sn)
    static func flash() -> Synth {
        var s = Synth(seconds: 0.8, seed: 0xF1A5)
        var body = SVF(), tail = SVF(), click = SVF()
        let hit = 0.30
        var ph = 0.0, thumpPh = 0.0
        for i in 0..<s.count {
            let t = Double(i) / s.sr
            // Vızıltı (patlamadan önce, sonra hızla söner)
            let wf = t < hit ? glide(2500, 6000, t / hit) : 6000
            ph += wf / s.sr
            let we = t < hit ? 0.06 * pow(t / hit, 2.5) : 0.06 * exp(-(t - hit) / 0.02)
            let whine = sin(2 * .pi * ph) * we + sin(4 * .pi * ph) * we * 0.25
            var x = whine
            if t >= hit {
                let d = t - hit
                let ck = click.run(s.white(), 6000, q: 0.6, sr: s.sr).hp * exp(-d / 0.0015) * 1.4
                let b = body.run(s.white(), lerp(5000, 2200, d / 0.15), q: 0.9, sr: s.sr).bp * exp(-d / 0.05) * 1.1
                let tl = tail.run(s.white(), lerp(6000, 3000, d / 0.4), q: 1.2, sr: s.sr).bp * exp(-d / 0.10) * 0.45
                thumpPh += glide(110, 45, d / 0.12) / s.sr
                let th = sin(2 * .pi * thumpPh) * exp(-d / 0.06) * 0.7 * min(1, d / 0.002)
                x += ck + b + tl + th
            } else {
                _ = click.run(0, 6000, q: 0.6, sr: s.sr)
            }
            s.add(i, x, pan: 0.15 * sin(2 * .pi * t * 2))
        }
        return s
    }

    // Glitch: kısa dijital kekeleme. 20–55 ms'lik parçalar (kare dalga, örnek tutmalı gürültü, kısa sessizlik),
    // bazıları 2–3 kez tekrarlanır; her parça başka yerde. 0,55 sn
    static func glitch() -> Synth {
        var s = Synth(seconds: 0.55, seed: 0x6117)
        var t0 = 0.02
        let peak = 0.27
        while t0 < s.seconds - 0.03 {
            let len = 0.02 + 0.035 * s.rng.unit()
            let kind = s.rng.int(3)
            let reps = s.rng.unit() < 0.45 ? 2 + s.rng.int(2) : 1
            let freq = glide(180, 2400, s.rng.unit())
            let hold = 2 + s.rng.int(24)            // örnek tutma (bit azaltma hissi)
            let levels = Double(3 + s.rng.int(6))   // nicemleme basamağı
            let pan = s.rng.unit() * 1.6 - 0.8
            let seg = Int(len * s.sr)
            // Parçayı bir kez üret, sonra tekrar et
            var buf = [Double](repeating: 0, count: seg)
            var held = 0.0
            for j in 0..<seg {
                let tt = Double(j) / s.sr
                var v: Double
                switch kind {
                case 0: v = sin(2 * .pi * freq * tt) >= 0 ? 0.7 : -0.7
                case 1:
                    if j % hold == 0 { held = s.white() }
                    v = held
                default: v = s.white() * 0.25 * (sin(2 * .pi * freq * 0.5 * tt) >= 0 ? 1 : 0.2)
                }
                v = (v * levels).rounded() / levels
                // 1 ms kenar: parça başı ve sonu sert ama tıksız
                let edge = min(1, Double(j) / (s.sr * 0.001), Double(seg - 1 - j) / (s.sr * 0.001))
                buf[j] = v * edge
            }
            for rep in 0..<reps {
                let start = Int((t0 + Double(rep) * len) * s.sr)
                for j in 0..<seg where start + j < s.count {
                    let t = Double(start + j) / s.sr
                    let e = 0.25 + 0.75 * bell(t, peak: peak, end: s.seconds, rise: 1.2, fall: 1.2)
                    s.add(start + j, buf[j] * e, pan: pan)
                }
            }
            t0 += len * Double(reps) + (s.rng.unit() < 0.3 ? 0.006 + 0.02 * s.rng.unit() : 0)
        }
        return s
    }

    // Yakınlaşma: yükselen (gürültü bandı 300 Hz → 6 kHz, testere ton 180 → 900 Hz), ardından yumuşak darbe
    // (alçak gümleme + kısa, alçak geçirenden geçmiş gürültü). Darbe 0,58 sn'de, toplam 0,95 sn
    static func riser() -> Synth {
        var s = Synth(seconds: 0.95, seed: 0x215E)
        var nf = SVF(), nf2 = SVF(), tf = SVF(), hitF = SVF()
        let hit = 0.58
        var ph = 0.0, hph = 0.0
        for i in 0..<s.count {
            let t = Double(i) / s.sr
            var x = 0.0
            if t < hit {
                let u = t / hit
                let e = pow(u, 2.2) * (1 - pow(u, 40))           // darbeden hemen önce kısa nefes
                let fc = glide(300, 6000, pow(u, 1.3))
                let nl = nf.run(s.white(), fc, q: 2.2, sr: s.sr).bp
                let nr = nf2.run(s.white(), fc, q: 2.2, sr: s.sr).bp
                let f = glide(180, 900, pow(u, 1.5))
                ph += f / s.sr
                let saw = 2 * (ph - ph.rounded(.down)) - 1
                let tone = tf.run(saw, f * 4, q: 0.7, sr: s.sr).lp * 0.35
                // Yükseldikçe genişler (iki ayrı gürültü akışı), darbe ortada
                s.add(i, e * (nl * 0.9 + tone), e * (lerp(nl, nr, u) * 0.9 + tone))
                continue
            } else {
                let d = t - hit
                hph += glide(95, 48, d / 0.18) / s.sr
                let thump = sin(2 * .pi * hph) * exp(-d / 0.09) * min(1, d / 0.003)
                let soft = hitF.run(s.white(), lerp(2400, 500, d / 0.3), q: 0.7, sr: s.sr).lp * exp(-d / 0.12) * 0.9 * min(1, d / 0.002)
                x = thump * 0.9 + soft
            }
            s.add(i, x, pan: 0)
        }
        return s
    }

    // Dönme: kaynağı dinleyicinin çevresinde dönüyormuş gibi; doppler perde kayması, dönmeyle stereo,
    // yakınken yükselen ses. Dönme ortaya doğru hızlanır. 0,9 sn
    static func swirl() -> Synth {
        var s = Synth(seconds: 0.9, seed: 0x5917)
        var nf = SVF()
        let peak = 0.45
        var rot = 0.0, ph = 0.0
        for i in 0..<s.count {
            let t = Double(i) / s.sr
            let e = bell(t, peak: peak, end: s.seconds, rise: 1.8, fall: 1.8)
            let speed = 0.8 + 3.2 * e                       // tur / sn
            rot += speed / s.sr
            let a = 2 * .pi * rot
            let toward = -sin(a)                          // yaklaşma hızı işareti
            let dop = 1 + 0.12 * toward * e
            let near = 0.6 + 0.4 * cos(a)                 // önden geçerken yüksek
            let n = nf.run(s.white(), 1200 * dop * (0.8 + 0.6 * e), q: 2.0, sr: s.sr).bp
            ph += 420 * dop / s.sr
            let tone = (sin(2 * .pi * ph) + 0.4 * sin(4 * .pi * ph) + 0.2 * sin(6 * .pi * ph)) * 0.22
            s.add(i, e * near * (n * 1.1 + tone), pan: 0.9 * sin(a))
        }
        return s
    }

    // Işık sızması: yumuşak parıltı. Hafif ayrık kısmiler (E6 çevresi), yavaş titreşim, üstünde havadar
    // tiz gürültü; kısmiler stereoya yayılır. 1,4 sn, tepe ~0,8 sn
    static func shimmer() -> Synth {
        var s = Synth(seconds: 1.4, seed: 0x5A1E)
        var air = SVF()
        let peak = 0.8
        let partials: [(Double, Double, Double)] = [   // (frekans, genlik, konum)
            (1318.5, 0.5, -0.6), (1760, 0.42, 0.5), (2093, 0.35, -0.2), (2637, 0.30, 0.7), (3136, 0.22, -0.75), (3520, 0.18, 0.25),
        ]
        var phases = partials.map { _ in s.rng.unit() }
        let trem = partials.map { _ in 4 + 4 * s.rng.unit() }
        let detune = partials.map { _ in 1 + (s.rng.unit() - 0.5) * 0.004 }
        for i in 0..<s.count {
            let t = Double(i) / s.sr
            let e = bell(t, peak: peak, end: s.seconds, rise: 2.0, fall: 1.6)
            var xl = 0.0, xr = 0.0
            for (k, p) in partials.enumerated() {
                phases[k] += p.0 * detune[k] * (1 + 0.003 * sin(2 * .pi * 0.7 * t)) / s.sr
                let v = sin(2 * .pi * phases[k]) * p.1 * (0.75 + 0.25 * sin(2 * .pi * trem[k] * t + Double(k)))
                let a = (p.2 + 1) * .pi / 4
                xl += v * cos(a); xr += v * sin(a)
            }
            let n = air.run(s.white(), 8000, q: 1.4, sr: s.sr).bp * 0.07
            s.add(i, e * (xl * 0.5 + n), e * (xr * 0.5 + n * 0.9))
        }
        return s
    }

    // Çözülme: çok yumuşak nefes. Alçak geçirenden geçmiş geniş gürültü, kesim 500 → 1400 → 500 Hz. 1,0 sn
    static func breath() -> Synth {
        var s = Synth(seconds: 1.0, seed: 0xB2EA)
        var fl = SVF(), fr = SVF()
        let peak = 0.5
        for i in 0..<s.count {
            let t = Double(i) / s.sr
            let e = bell(t, peak: peak, end: s.seconds, rise: 2.0, fall: 2.0)
            let c = lerp(500, 1400, e)
            let nc = s.white() * 0.5
            let xl = fl.run(nc + s.white() * 0.5, c, q: 0.6, sr: s.sr).lp
            let xr = fr.run(nc + s.white() * 0.5, c, q: 0.6, sr: s.sr).lp
            s.add(i, e * xl, e * xr)
        }
        return s
    }
}
