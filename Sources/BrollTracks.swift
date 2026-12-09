import AVFoundation
import CoreGraphics

// MARK: - B-roll: katmanlar (model)
//
// Ana iz `MediaEditProject.segments`tır (mıknatıslı, boşluksuz, geçişli). Onun üstünde görüntü katmanları
// (video, görsel, yazı), altında ses katmanları durur. Katmanların öğeleri serbest konumludur: başlangıç ve süre
// zaman çizelgesinde (1/6000 sn, tam kare), bir katmanın içinde üst üste binmezler. Boş katman kendiliğinden
// silinir. Projenin süresi ana izin sonudur; ondan taşan öğeler oynatmada ve dışa aktarmada orada kesilir.

enum BrollTrackKind: String, Equatable { case video, audio }

struct BrollTrack: Identifiable, Equatable {
    let id: UUID
    var kind: BrollTrackKind
    /// Başlangıca göre sıralı, katman içinde üst üste binmez
    var items: [BrollTrackItem]
    /// 0…1
    var volume: Double
    /// Görüntü katmanında kliplerin kendi sesi (varsayılan kapalı); ses katmanında katmanın sesi
    var muted: Bool
    /// Yalnız görüntü katmanı: çizilmez
    var hidden: Bool
    /// Kullanıcının eklediği satır (`addTrack`): boşalınca silinmez, yalnız `removeTrack` siler
    var pinned: Bool

    init(id: UUID = UUID(), kind: BrollTrackKind, items: [BrollTrackItem] = [], volume: Double = 1,
         muted: Bool? = nil, hidden: Bool = false, pinned: Bool = false) {
        self.id = id
        self.kind = kind
        self.items = items
        self.volume = volume
        self.muted = muted ?? (kind == .video)
        self.hidden = hidden
        self.pinned = pinned
    }
}

struct BrollTrackItem: Identifiable, Equatable {
    let id: UUID
    /// Zaman çizelgesinde, 1/6000, tam kare
    var start: CMTime
    /// Zaman çizelgesinde, en az 3 kare
    var duration: CMTime
    var content: Content
    /// Dönüşüm (medya ve yazı); kimlik: 4.8.0 çizimi
    var transform: BrollTransform
    /// Efektler, sırayla
    var effects: [BrollEffect]
    /// Efekt saati (bölmede yarılara yazılır; bkz. `BrollFXTime`)
    var fxTime = BrollFXTime()

    enum Content: Equatable { case media(BrollMediaRef), title(BrollTitle) }

    init(id: UUID = UUID(), start: CMTime, duration: CMTime, content: Content,
         transform: BrollTransform = .identity, effects: [BrollEffect] = []) {
        self.id = id
        self.start = start
        self.duration = duration
        self.content = content
        self.transform = transform
        self.effects = effects
    }

    var end: CMTime { start + duration }
    var range: CMTimeRange { CMTimeRange(start: start, duration: duration) }
    var media: BrollMediaRef? { if case .media(let m) = content { return m }; return nil }
    var title: BrollTitle? { if case .title(let t) = content { return t }; return nil }
}

struct BrollMediaRef: Equatable {
    var source: URL
    /// Öğenin kaynakta başladığı yer (görselde .zero)
    var offset: CMTime
    var isStill: Bool
    var hasVideo: Bool
    var hasAudio: Bool
    /// Görüntü katmanında
    var placement: BrollPlacement = BrollPlacement()
}

/// Öğenin yumuşak giriş / çıkışı (görüntü ve ses). Ölçek, konum, saydamlık 4.9.0'dan beri `BrollTrackItem.transform`ta
struct BrollPlacement: Equatable {
    /// Saniye; öğenin yarısıyla sınırlı
    var fadeIn = 0.2, fadeOut = 0.2
}

/// 4.8.0 denetçisinin yerleşimi (köprü): ölçek, merkez (normalleştirilmiş, y yukarı), saydamlık, yumuşak geçişler
struct BrollItemLayout: Equatable {
    var scale = 1.0
    var center = CGPoint(x: 0.5, y: 0.5)
    var opacity = 1.0
    var fadeIn = 0.2, fadeOut = 0.2
}

struct BrollMixer: Equatable {
    /// Ana kliplerin kendi sesi (yalnız BrollSettings.clipAudio açıkken duyulur)
    var clipVolume = 1.0
    /// Otomatik geçiş sesleri
    var sfxOn = true
    var sfxVolume = 0.8
}

/// Türetilmiş geçiş sesi: `index` numaralı parçadan sonraki geçişin sesi. Ses, `peak` anı geçişin ortasına
/// gelecek biçimde yerleşir; başı zaman çizelgesinin başından taşarsa dosyanın içinden başlar (`fileOffset`),
/// sonu projenin sonunda kesilir. İki şerit: yakın geçişlerin sesleri üst üste binebilir; ikisi de doluysa
/// erken biten şeritteki ses yenisinin başında kesilir.
struct BrollSFXSpan: Equatable {
    let index: Int
    let kind: BrollSFXKind
    let url: URL
    /// Zaman çizelgesinde
    var start: CMTime
    var duration: CMTime
    /// Dosyanın içinde çalmaya başlanan yer
    var fileOffset: CMTime
    /// 0 ya da 1
    var lane: Int
    /// Sonraki sesle kesildi (kısa yumuşak bitiş)
    var truncated = false
    /// Projenin sonunda kesildi (0,3 sn'de kısılır)
    var clippedAtEnd = false

    var end: CMTime { start + duration }
}

/// Geçiş seslerinin dosyası. Denemelerde yerine başka dosya konabilsin diye değişken (uygulamada hep BrollSFX.file)
enum BrollSFXSource {
    nonisolated(unsafe) static var file: (BrollSFXKind) -> (url: URL, duration: CMTime, peak: CMTime)? = { BrollSFX.file($0) }
}

// MARK: - Katman işlemleri (her biri tek geri alma adımı)

extension MediaEditProject {
    static let brollMinItem = CMTime(value: 600, timescale: BrollTime.scale)   // 3 kare

    /// Alttan üste (0: ana izin hemen üstü)
    var videoTracks: [BrollTrack] { tracks.filter { $0.kind == .video } }
    /// Üstten alta
    var audioTracks: [BrollTrack] { tracks.filter { $0.kind == .audio } }

    func track(_ id: UUID) -> BrollTrack? { tracks.first { $0.id == id } }

    func item(_ id: UUID) -> (track: BrollTrack, item: BrollTrackItem)? {
        for t in tracks { if let it = t.items.first(where: { $0.id == id }) { return (t, it) } }
        return nil
    }

    // MARK: Zaman yardımcıları

    /// İşaretli saniye → tam kare (BrollTime.frames sıfırın altını kırpar)
    static func brollSignedFrames(_ s: Double) -> CMTime {
        CMTime(value: CMTimeValue((s * Double(BrollTime.fps)).rounded()) * 200, timescale: BrollTime.scale)
    }

    /// Zaman çizelgesindeki anı kareye hizalar (sıfırdan küçük olmaz)
    static func brollAlign(_ t: CMTime) -> CMTime {
        guard t.isNumeric else { return .zero }
        return BrollTime.frames(t.seconds)
    }

    /// Medya öğesinin kaynakta kullanılabilecek en uzun süresi (görsel ve yazıda sınırsız: nil)
    func brollSourceLength(_ m: BrollMediaRef) -> CMTime? {
        if m.isStill { return nil }
        guard let src = sources[m.source] else { return nil }
        let d = BrollTime.convert(src.duration)
        return CMTime(value: d.value / 200 * 200, timescale: BrollTime.scale)
    }

    private func sourceLength(_ it: BrollTrackItem) -> CMTime? { it.media.flatMap { brollSourceLength($0) } }

    // MARK: Boşluklar

    /// `track` katmanında `range` boş mu (`excluding` öğesi sayılmaz)
    func isFree(track id: UUID, _ range: CMTimeRange, excluding: UUID? = nil) -> Bool {
        guard let t = track(id) else { return false }
        return Self.isFree(t.items, range, excluding: excluding)
    }

    static func isFree(_ items: [BrollTrackItem], _ range: CMTimeRange, excluding: UUID?) -> Bool {
        items.allSatisfy { $0.id == excluding || $0.end <= range.start || $0.start >= range.end }
    }

    /// `near` anına en yakın, `duration` uzunluğunda boş başlangıç (kare hizalı, ≥ 0). Son öğeden sonrası hep boş
    func freeStart(track id: UUID, near: CMTime, duration: CMTime, excluding: UUID? = nil) -> CMTime {
        Self.freeStart(track(id)?.items ?? [], near: near, duration: duration, excluding: excluding)
    }

    /// `notBefore`: aranan başlangıç bundan önce olamaz (çoklu bırakmada sıra korunsun)
    static func freeStart(_ items: [BrollTrackItem], near: CMTime, duration: CMTime, excluding: UUID?,
                          notBefore: CMTime? = nil) -> CMTime {
        let want = brollAlign(near)
        let floor = notBefore.map { brollAlign($0) } ?? .zero
        let others = items.filter { $0.id != excluding }.sorted { $0.start < $1.start }
        var gaps: [(CMTime, CMTime?)] = []
        var cur = CMTime.zero
        for it in others {
            if it.start > cur { gaps.append((cur, it.start)) }
            cur = max(cur, it.end)
        }
        gaps.append((cur, nil))
        var best: CMTime?
        for (a, b) in gaps {
            let lo = max(a, floor)
            if let b, b - lo < duration { continue }
            var s = max(lo, want)
            if let b { s = min(s, b - duration) }
            if best == nil || abs((s - want).seconds) < abs((best! - want).seconds) { best = s }
        }
        return best ?? cur
    }

    /// Öğenin kırpılabileceği sınırlar: en erken başlangıç, en geç bitiş (komşular ve kaynak)
    func trimBounds(_ id: UUID) -> (minStart: CMTime, maxEnd: CMTime?)? {
        guard let (t, it) = item(id) else { return nil }
        let others = t.items.filter { $0.id != id }
        var lo = others.filter { $0.end <= it.start }.map { $0.end }.max() ?? .zero
        var hi: CMTime? = others.filter { $0.start >= it.end }.map { $0.start }.min()
        if let m = it.media, let len = sourceLength(it) {
            lo = max(lo, it.start - m.offset)
            let srcEnd = it.start - m.offset + len
            hi = hi.map { min($0, srcEnd) } ?? srcEnd
        }
        return (lo, hi)
    }

    /// Öğenin kaydırılabileceği kaynak aralığı (sn, şimdiki konumuna göre); görsel ve yazıda nil
    func itemSlipLimits(_ id: UUID) -> ClosedRange<Double>? {
        guard let (_, it) = item(id), let m = it.media, let len = sourceLength(it) else { return nil }
        let lo = -m.offset.seconds
        let hi = max(0, (len - m.offset - it.duration).seconds)
        return min(lo, 0)...hi
    }

    // MARK: Ortak kaydetme

    private func commitTracks(_ new: [BrollTrack]) {
        guard broll != nil else { return }
        commit(segments, broll: broll, tracks: new.map { var t = $0; t.items.sort { $0.start < $1.start }; return t }, mixer: mixer)
    }

    private func updateItem(_ id: UUID, _ f: (inout BrollTrackItem, BrollTrack) -> Bool) {
        var new = tracks
        guard let ti = new.firstIndex(where: { $0.items.contains { $0.id == id } }),
              let ii = new[ti].items.firstIndex(where: { $0.id == id }) else { return }
        var it = new[ti].items[ii]
        guard f(&it, new[ti]) else { return }
        new[ti].items[ii] = it
        commitTracks(new)
    }

    private func updateTrack(_ id: UUID, _ f: (inout BrollTrack) -> Void) {
        var new = tracks
        guard let ti = new.firstIndex(where: { $0.id == id }) else { return }
        f(&new[ti])
        commitTracks(new)
    }

    /// Yeni katmanın yeri: görüntü en üste (görüntü katmanlarının sonuna), ses en alta
    private static func insertTrack(_ t: BrollTrack, into list: inout [BrollTrack]) {
        if t.kind == .video {
            let i = (list.lastIndex { $0.kind == .video }).map { $0 + 1 } ?? 0
            list.insert(t, at: i)
        } else {
            list.append(t)
        }
    }

    /// İstek katmanı verilmediğinde ya da orada yer yokken katman seçimi.
    /// Görüntü: aralığın boş olduğu ve üstündeki hiçbir görüntü katmanında bu aralığa değen öğe olmayan en alt
    /// katman (yeni öğe hiçbir şeyin altında kalmasın); yoksa en üste yeni katman.
    /// Ses: aralığın boş olduğu ilk ses katmanı (sıra sesi değiştirmez); yoksa en alta yeni katman.
    private static func placeByTime(_ item: BrollTrackItem, kind: BrollTrackKind, into new: inout [BrollTrack]) {
        let r = item.range
        if kind == .video {
            let vids = new.indices.filter { new[$0].kind == .video }
            var pick: Int?
            for k in vids.indices.reversed() {
                guard isFree(new[vids[k]].items, r, excluding: nil) else { break }
                pick = vids[k]
            }
            if let i = pick { new[i].items.append(item); return }
        } else if let i = new.firstIndex(where: { $0.kind == kind && isFree($0.items, r, excluding: nil) }) {
            new[i].items.append(item)
            return
        }
        insertTrack(BrollTrack(kind: kind, items: [item]), into: &new)
    }

    /// Öğeyi yerleştirir.
    ///  • `newTrack`: yeni katmana.
    ///  • İstenen katman verilmiş: aralık orada boşsa oraya. Doluysa aynı katmanda en yakın boş başlangıca, ancak
    ///    (a) bu başlangıç projenin sonundan en az en kısa öğe boyu önceyse ve (b) kayma öğenin kendi süresinin
    ///    yarısını aşmıyorsa. İstenen an o katmandaki bir öğenin tam bitişiyse (çoklu bırakmada bir önceki dosya) yalnız
    ///    ileriye bakılır, böylece sonraki dosya öncekinin önüne düşmez. Olmazsa bırakılan anda başka katmana
    ///    (`placeByTime`).
    ///  • İstek yok: `placeByTime`.
    private func place(_ item: BrollTrackItem, kind: BrollTrackKind, preferred: UUID?, newTrack: Bool = false) {
        var new = tracks
        let r = item.range
        if newTrack {
            Self.insertTrack(BrollTrack(kind: kind, items: [item]), into: &new)
        } else if let p = preferred, let i = new.firstIndex(where: { $0.id == p && $0.kind == kind }) {
            if Self.isFree(new[i].items, r, excluding: nil) {
                new[i].items.append(item)
            } else {
                let after = new[i].items.contains { $0.end == item.start }
                let s = Self.freeStart(new[i].items, near: item.start, duration: item.duration, excluding: nil,
                                       notBefore: after ? item.start : nil)
                let beforeEnd = s + Self.brollMinItem <= duration
                let shift = s > item.start ? s - item.start : item.start - s
                if beforeEnd && shift + shift <= item.duration {
                    var it = item
                    it.start = s
                    new[i].items.append(it)
                } else {
                    Self.placeByTime(item, kind: kind, into: &new)
                }
            }
        } else {
            Self.placeByTime(item, kind: kind, into: &new)
        }
        commitTracks(new)
    }

    // MARK: Ekle

    /// Dosyayı katmana ekler. Görüntü katmanına görüntüsü olan (video ya da görsel), ses katmanına sesi olan
    /// dosya eklenir (videonun yalnız sesi alınır). Süre: kaynağın tamamı, görselde 3 sn.
    @discardableResult
    func addItem(_ url: URL, kind: BrollTrackKind, track: UUID?, at: CMTime) async throws -> UUID {
        try await addItem(url, kind: kind, track: track, at: at, newTrack: false)
    }

    /// Zaman çizelgesinin "yeni katman" yerine bırakılan dosya: her zaman yeni katmana (tek adım)
    @discardableResult
    func addItemOnNewTrack(_ url: URL, kind: BrollTrackKind, at: CMTime) async throws -> UUID {
        try await addItem(url, kind: kind, track: nil, at: at, newTrack: true)
    }

    private func addItem(_ url: URL, kind: BrollTrackKind, track: UUID?, at: CMTime, newTrack: Bool) async throws -> UUID {
        guard broll != nil else { throw MediaEditError.unsupportedFormat }
        let src: MediaSource
        if let s = sources[url] { src = s } else {
            src = BrollMedia.isImage(url) ? try MediaSource.loadStill(url) : try await MediaSource.load(url)
            addSource(src)
        }
        if kind == .video, !src.hasVideo { throw MediaEditError.noTracks(url) }
        if kind == .audio, !src.hasAudio { throw MediaEditError.noTracks(url) }
        let still = src.isStill
        let ref = BrollMediaRef(source: url, offset: .zero, isStill: still,
                                hasVideo: kind == .video && src.hasVideo, hasAudio: !still && src.hasAudio)
        var len = still ? BrollTime.frames(3) : (brollSourceLength(ref) ?? BrollTime.frames(3))
        len = max(len, Self.brollMinItem)
        let item = BrollTrackItem(start: Self.brollAlign(at), duration: len, content: .media(ref))
        place(item, kind: kind, preferred: track, newTrack: newTrack)
        return item.id
    }

    /// Yazı ekler (görüntü katmanına; süre: biçimin önerdiği)
    @discardableResult
    func addTitle(_ title: BrollTitle, at: CMTime) -> UUID {
        let len = max(Self.brollMinItem, BrollTime.frames(title.preset.defaultSeconds))
        let item = BrollTrackItem(start: Self.brollAlign(at), duration: len, content: .title(title))
        place(item, kind: .video, preferred: nil)
        return item.id
    }

    // MARK: Taşı / kırp / kaydır / böl / sil

    /// Öğeyi başka katmana ya da aynı katmanda başka yere taşır. `toTrack` nil: öğenin türünde yeni katman.
    /// Başka türdeki katmana taşınmaz. Üst üste binmez: başlangıç en yakın boş yere kayar.
    func moveItem(_ id: UUID, toTrack: UUID?, start: CMTime) {
        guard let (from, it) = item(id) else { return }
        var new = tracks
        if let to = toTrack, track(to)?.kind != from.kind { return }
        guard let fi = new.firstIndex(where: { $0.id == from.id }) else { return }
        new[fi].items.removeAll { $0.id == id }
        var moved = it
        if let to = toTrack, let ti = new.firstIndex(where: { $0.id == to }) {
            moved.start = Self.freeStart(new[ti].items, near: start, duration: it.duration, excluding: id)
            new[ti].items.append(moved)
        } else {
            moved.start = Self.brollAlign(start)
            Self.insertTrack(BrollTrack(kind: from.kind, items: [moved]), into: &new)
        }
        commitTracks(new)
    }

    /// Öğenin yeni başlangıcı ve süresi. Sol kenar kaynağın içindeki yeri de kaydırır. Kaynağa ve komşulara
    /// göre kırpılır; en az 3 kare.
    func trimItem(_ id: UUID, start: CMTime, duration: CMTime) {
        guard start.isNumeric, duration.isNumeric, let (lo, hi) = trimBounds(id) else { return }
        updateItem(id) { it, _ in
            var s = Self.brollAlign(start)
            var e = Self.brollAlign(start + duration)
            let leftMoved = s != it.start
            s = max(s, lo)
            if let hi { e = min(e, hi) }
            if e - s < Self.brollMinItem {
                if leftMoved { s = e - Self.brollMinItem } else { e = s + Self.brollMinItem }
                if s < lo || (hi.map { e > $0 } ?? false) { return false }
            }
            guard s >= .zero, e > s else { return false }
            if case .media(var m) = it.content, !m.isStill {
                m.offset = m.offset + (s - it.start)
                it.content = .media(m)
            }
            it.start = s
            it.duration = e - s
            return true
        }
    }

    /// Öğenin yeri ve süresi aynı kalır; kaynaktan kullanılan kısım kayar (yalnız video / ses)
    func slipItem(_ id: UUID, by seconds: Double) {
        guard let lim = itemSlipLimits(id) else { return }
        let d = max(lim.lowerBound, min(lim.upperBound, seconds))
        updateItem(id) { it, _ in
            guard case .media(var m) = it.content, let len = self.brollSourceLength(m) else { return false }
            var off = m.offset + Self.brollSignedFrames(d)
            off = max(.zero, min(off, len - it.duration))
            guard off != m.offset else { return false }
            m.offset = off
            it.content = .media(m)
            return true
        }
    }

    /// Öğeyi `at` anında ikiye böler (iki parça da en az 3 kare). Kesim görünmesin diye ilk parçanın çıkışı
    /// ve ikincinin girişi yumuşatılmaz.
    func splitItem(_ id: UUID, at: CMTime) {
        guard let (t, it) = item(id) else { return }
        let p = Self.brollAlign(at)
        guard p - it.start >= Self.brollMinItem, it.end - p >= Self.brollMinItem else { return }
        var a = it
        a.duration = p - it.start
        var b = BrollTrackItem(start: p, duration: it.end - p, content: it.content, transform: it.transform, effects: it.effects)
        // Efektler kesimde sürsün: aynı tohum, aynı toplam süre, ikinci yarı ilkinin bittiği efekt anından başlar
        a.fxTime = BrollFXTime(offset: it.fxTime.offset, span: it.fxTime.span ?? it.duration.seconds,
                               seed: it.fxTime.seed ?? BrollLook.seed(it.id))
        b.fxTime = BrollFXTime(offset: it.fxTime.offset + (p - it.start).seconds, span: a.fxTime.span, seed: a.fxTime.seed)
        if case .media(var m) = it.content {
            var ma = m
            ma.placement.fadeOut = 0
            a.content = .media(ma)
            if !m.isStill { m.offset = m.offset + (p - it.start) }
            m.placement.fadeIn = 0
            b.content = .media(m)
        }
        var new = tracks
        guard let ti = new.firstIndex(where: { $0.id == t.id }), let ii = new[ti].items.firstIndex(where: { $0.id == id }) else { return }
        new[ti].items.replaceSubrange(ii...ii, with: [a, b])
        commitTracks(new)
    }

    func deleteItems(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        let new = tracks.map { t -> BrollTrack in var t = t; t.items.removeAll { ids.contains($0.id) }; return t }
        commitTracks(new)
    }

    func updateTitle(_ id: UUID, _ title: BrollTitle) {
        updateItem(id) { it, _ in
            guard case .title = it.content else { return false }
            it.content = .title(title)
            return true
        }
    }

    /// Yumuşak giriş / çıkış (0…10 sn; çizimde öğenin yarısıyla sınırlanır)
    func setPlacement(_ id: UUID, _ p: BrollPlacement) {
        var c = p
        c.fadeIn = max(0, min(10, p.fadeIn.isFinite ? p.fadeIn : 0))
        c.fadeOut = max(0, min(10, p.fadeOut.isFinite ? p.fadeOut : 0))
        updateItem(id) { it, _ in
            guard case .media(var m) = it.content else { return false }
            m.placement = c
            it.content = .media(m)
            return true
        }
    }

    // MARK: Dönüşüm ve efektler (4.9.0)

    private static func clampEffects(_ e: [BrollEffect]) -> [BrollEffect] {
        e.prefix(BrollEffects.maxPerTarget).map { var x = $0
            x.amount = x.amount.isFinite ? max(0, min(1, x.amount)) : x.kind.defaultAmount
            x.speed = x.speed.isFinite ? max(0.25, min(4, x.speed)) : 1
            return x }
    }

    /// Ana izdeki parçanın (video ya da görsel) dönüşümü
    func setTransform(clip id: UUID, _ t: BrollTransform) {
        guard let i = segments.firstIndex(where: { $0.id == id }), segments[i].clip != nil else { return }
        var new = segments
        new[i].clip?.transform = t.clamped
        commit(new, broll: broll)
    }

    /// Katman öğesinin (görüntü katmanındaki medya ya da yazı) dönüşümü; ses katmanındaki öğede yok sayılır
    func setTransform(item id: UUID, _ t: BrollTransform) {
        updateItem(id) { it, track in
            guard track.kind == .video else { return false }
            it.transform = t.clamped
            return true
        }
    }

    /// Efekt listesi değişti mi (ekleme, silme, sıra): o zaman bölmeden kalan efekt saati sıfırlanır (yeni giriş
    /// efekti bu parçanın başında oynasın); miktar / hız / açık-kapalı değişince saat korunur. Tohum hep kalır.
    private static func fxTime(_ old: BrollFXTime, from a: [BrollEffect], to b: [BrollEffect]) -> BrollFXTime {
        guard a.map(\.id) != b.map(\.id) else { return old }
        return BrollFXTime(offset: 0, span: nil, seed: old.seed)
    }

    /// En çok `BrollEffects.maxPerTarget` efekt: fazlası kabul edilmez (listenin ilk N'i kalır)
    func setEffects(clip id: UUID, _ e: [BrollEffect]) {
        guard let i = segments.firstIndex(where: { $0.id == id }), let clip = segments[i].clip else { return }
        var new = segments
        let ne = Self.clampEffects(e)
        new[i].clip?.fxTime = Self.fxTime(clip.fxTime, from: clip.effects, to: ne)
        new[i].clip?.effects = ne
        commit(new, broll: broll)
    }

    func setEffects(item id: UUID, _ e: [BrollEffect]) {
        updateItem(id) { it, track in
            guard track.kind == .video else { return false }
            let ne = Self.clampEffects(e)
            it.fxTime = Self.fxTime(it.fxTime, from: it.effects, to: ne)
            it.effects = ne
            return true
        }
    }

    /// Bu parçaya / öğeye bir efekt daha eklenebilir mi (sınır `BrollEffects.maxPerTarget`)
    func canAddEffect(to id: UUID) -> Bool {
        let n = segments.first { $0.id == id }?.clip?.effects.count ?? item(id)?.item.effects.count ?? 0
        return n < BrollEffects.maxPerTarget
    }

    /// Birleştirme (blend) bu hedefte çizime etki eder mi: görüntü katmanındaki öğede evet; ana parçada hayır
    /// (altında yalnız siyah var, ana parçada saklanan değer çizimde yok sayılır), ses katmanında hayır
    func blendApplies(to id: UUID) -> Bool {
        guard let (t, _) = item(id) else { return false }
        return t.kind == .video
    }

    /// Ana parça ya da katman öğesi: dönüşüm kimliğe döner (efektler kalır)
    func resetTransform(_ id: UUID) {
        if segments.contains(where: { $0.id == id }) { setTransform(clip: id, .identity) } else { setTransform(item: id, .identity) }
    }

    /// Ana parçanın dönüşümü / efektleri (UI için kısa yol)
    func clipTransform(_ id: UUID) -> BrollTransform? { segments.first { $0.id == id }?.clip?.transform }
    func clipEffects(_ id: UUID) -> [BrollEffect]? { segments.first { $0.id == id }?.clip?.effects }

    // MARK: 4.8.0 denetçisinin yerleşimi (yeni denetçi gelene dek arayüz için köprü)

    /// Ölçek = transform.zoom, merkez = normalleştirilmiş y yukarı (transform.position'dan), saydamlık, yumuşak geçişler
    func itemLayout(_ id: UUID) -> BrollItemLayout? {
        guard let (_, it) = item(id), let m = it.media else { return nil }
        let t = it.transform
        return BrollItemLayout(scale: t.zoom, center: CGPoint(x: 0.5 + t.position.x, y: 0.5 - t.position.y), opacity: t.opacity,
                               fadeIn: m.placement.fadeIn, fadeOut: m.placement.fadeOut)
    }

    func setItemLayout(_ id: UUID, _ l: BrollItemLayout) {
        updateItem(id) { it, _ in
            guard case .media(var m) = it.content else { return false }
            m.placement.fadeIn = max(0, min(10, l.fadeIn.isFinite ? l.fadeIn : 0))
            m.placement.fadeOut = max(0, min(10, l.fadeOut.isFinite ? l.fadeOut : 0))
            it.content = .media(m)
            var t = it.transform
            t.zoom = l.scale
            t.position = CGPoint(x: l.center.x - 0.5, y: 0.5 - l.center.y)
            t.opacity = l.opacity
            it.transform = t.clamped
            return true
        }
    }

    // MARK: Satırlar

    /// Boş satır ekler (görüntü en üste, ses en alta); boşalınca silinmez
    @discardableResult
    func addTrack(kind: BrollTrackKind) -> UUID {
        guard broll != nil else { return UUID() }
        var new = tracks
        let t = BrollTrack(kind: kind, pinned: true)
        Self.insertTrack(t, into: &new)
        commitTracks(new)
        return t.id
    }

    /// Satırı kendi türünün içinde `index` sırasına taşır (görüntü: 0 = ana izin hemen üstü; ses: 0 = en üst)
    func moveTrack(_ id: UUID, to index: Int) {
        guard let t = track(id) else { return }
        var same = tracks.filter { $0.kind == t.kind }
        guard let from = same.firstIndex(where: { $0.id == id }) else { return }
        let to = max(0, min(index, same.count - 1))
        guard to != from else { return }
        same.insert(same.remove(at: from), at: to)
        let video = t.kind == .video ? same : tracks.filter { $0.kind == .video }
        let audio = t.kind == .audio ? same : tracks.filter { $0.kind == .audio }
        commitTracks(video + audio)
    }

    // MARK: Katman ayarları

    func setTrackVolume(_ id: UUID, _ v: Double) {
        updateTrack(id) { $0.volume = max(0, min(1, v.isFinite ? v : 1)) }
    }

    func setTrackMuted(_ id: UUID, _ on: Bool) { updateTrack(id) { $0.muted = on } }

    /// Yalnız görüntü katmanı
    func setTrackHidden(_ id: UUID, _ on: Bool) {
        updateTrack(id) { if $0.kind == .video { $0.hidden = on } }
    }

    func removeTrack(_ id: UUID) {
        guard tracks.contains(where: { $0.id == id }) else { return }
        commitTracks(tracks.filter { $0.id != id })
    }

    func setMixer(_ m: BrollMixer) {
        guard broll != nil else { return }
        var c = m
        c.clipVolume = max(0, min(1, m.clipVolume.isFinite ? m.clipVolume : 1))
        c.sfxVolume = max(0, min(1, m.sfxVolume.isFinite ? m.sfxVolume : 0.8))
        commit(segments, broll: broll, tracks: tracks, mixer: c)
    }

    /// `id` parçasından sonraki geçişin sesi
    func setTransitionSound(after id: UUID, _ s: BrollSFXChoice) {
        guard let i = segments.firstIndex(where: { $0.id == id }), segments[i].clip != nil else { return }
        var new = segments
        new[i].clip?.transition.sound = s
        commit(new, broll: broll)
    }

    // MARK: Ana iz: kaydırma (slip) ve kaynağın tamamı

    /// Parçanın kaynakta kullanılabilecek aralığı (B-roll videosunda görüntü izinin aralığı)
    private func slipBounds(_ seg: MediaSegment, _ src: MediaSource) -> CMTimeRange {
        let whole = CMTimeRange(start: .zero, duration: src.duration)
        if broll != nil, src.hasVideo, src.videoTimeRange.duration > .zero {
            let r = src.videoTimeRange.intersection(whole)
            if r.duration >= seg.range.duration { return r }
        }
        return whole
    }

    /// Ana izdeki parçanın kaydırılabileceği aralık (kaynak saniyesi, şimdiki konumuna göre). Görselde nil
    func slipLimits(_ id: UUID) -> ClosedRange<Double>? {
        guard let seg = segments.first(where: { $0.id == id }), seg.clip?.isStill != true,
              let src = sources[seg.source], !src.isStill else { return nil }
        let b = slipBounds(seg, src)
        let lo = min(0, (b.start - seg.range.start).seconds)
        let hi = max(0, (b.end - seg.range.end).seconds)
        return lo...hi
    }

    /// Parça yerinde ve aynı uzunlukta kalır; kaynaktan kullanılan kısım `seconds` (kaynak saniyesi) kayar.
    /// Hız eğrisinde eğrinin tabanı da birlikte kayar, böylece süre ve geçişler değişmez.
    func slip(_ id: UUID, by seconds: Double) {
        guard seconds.isFinite, let lim = slipLimits(id), let i = segments.firstIndex(where: { $0.id == id }),
              let src = sources[segments[i].source] else { return }
        let seg = segments[i]
        let b = slipBounds(seg, src)
        let d = max(lim.lowerBound, min(lim.upperBound, seconds))
        let dur = seg.range.duration
        var s = snap(seg.range.start + CMTime(seconds: d, preferredTimescale: max(seg.range.start.timescale, 6000)), src)
        if s + dur > b.end { s = b.end - dur }
        if s < b.start { s = b.start }
        guard s != seg.range.start else { return }
        let delta = s - seg.range.start
        var new = segments
        new[i].range = CMTimeRange(start: s, duration: dur)
        if var c = new[i].clip {
            c.rampBase = CMTimeRange(start: c.rampBase.start + delta, duration: c.rampBase.duration)
            new[i].clip = c
        }
        commit(new, broll: broll)
    }

    /// B-roll: parçanın aralığı kaynağın tamamı olur (yalnız video). Hız eğrisi bütün aralığa yayılır.
    func useFullSource(_ id: UUID) {
        guard broll != nil, let i = segments.firstIndex(where: { $0.id == id }), var c = segments[i].clip, !c.isStill,
              let src = sources[segments[i].source], !src.isStill else { return }
        let whole = CMTimeRange(start: .zero, duration: src.duration)
        var r = src.videoTimeRange.duration > .zero ? src.videoTimeRange.intersection(whole) : whole
        if r.duration <= .zero { r = whole }
        var new = segments
        new[i].range = r
        c.rampBase = r
        new[i].clip = c
        commit(new, broll: broll)
    }

    // MARK: Geçiş sesleri

    /// Geçiş seslerinin zaman çizelgesindeki yerleri (mixer.sfxOn kapalıyken de hesaplanır; çalınmaz)
    /// "Otomatik" ses bu geçişte hangi ses olur (geçişin parçasından sonra; geçiş sesi yoksa nil). Çekim (ilk / ikinci)
    /// parçanın kendi tohumundan: başka yerdeki düzenlemeler değiştirmez; bölünen parçada geçişi taşıyan yarı aynı
    /// tohumu taşır. Arayüz ve `sfxSpans` bu işlevi kullanır.
    func autoSFXKind(after clipID: UUID) -> BrollSFXKind? {
        guard let seg = segments.first(where: { $0.id == clipID }), let clip = seg.clip else { return nil }
        return Self.autoSFXKind(clip.transition.kind, clip: clip, id: seg.id)
    }

    static func autoSFXKind(_ kind: BrollTransitionKind, clip: BrollClip, id: UUID) -> BrollSFXKind? {
        let seed = clip.fxTime.seed ?? BrollLook.seed(id)
        return BrollSFX.kind(for: kind, index: Int(truncatingIfNeeded: (seed >> 17) & 1))
    }

    var sfxSpans: [BrollSFXSpan] {
        guard broll != nil, segments.count > 1 else { return [] }
        let sp = spans, total = duration
        var out: [BrollSFXSpan] = []
        var laneLast: [Int?] = [nil, nil]
        var laneEnd: [CMTime] = [.zero, .zero]
        for i in 0..<(segments.count - 1) where i < sp.count {
            guard let clip = segments[i].clip else { continue }
            let t = clip.transition
            var kind: BrollSFXKind?
            switch t.sound {
            case .none: kind = nil
            case .auto: kind = sp[i].outT > .zero ? Self.autoSFXKind(t.kind, clip: clip, id: segments[i].id) : nil
            case .kind(let k): kind = k
            }
            guard let k = kind, let f = BrollSFXSource.file(k) else { continue }
            let mid = sp[i].contentEnd - BrollTime.half(sp[i].outT)
            var start = mid - BrollTime.convert(f.peak)
            var off = CMTime.zero
            if start < .zero { off = .zero - start; start = .zero }
            var dur = BrollTime.convert(f.duration) - off
            var clipped = false
            if start + dur > total { dur = total - start; clipped = true }
            guard dur > BrollTime.frame else { continue }
            let lane: Int
            if laneEnd[0] <= start { lane = 0 } else if laneEnd[1] <= start { lane = 1 } else { lane = laneEnd[0] <= laneEnd[1] ? 0 : 1 }
            if laneEnd[lane] > start, let j = laneLast[lane] {
                out[j].duration = start - out[j].start
                out[j].truncated = true
            }
            out.append(BrollSFXSpan(index: i, kind: k, url: f.url, start: start, duration: dur, fileOffset: off, lane: lane,
                                    clippedAtEnd: clipped))
            laneLast[lane] = out.count - 1
            laneEnd[lane] = start + dur
        }
        return out.filter { $0.duration > BrollTime.frame }
    }
}
