import AVFoundation

// MARK: - B-roll: düzenleme işlemleri
//
// Sıradan düzenleyicinin işlemleri (böl, kırp, sil, taşı, ekle, aralık çıkar / yalnız aralık kalsın) B-roll
// projesinde de çalışır; burada hız (zaman eşlemesi) ve geçiş bindirmeleri hesaba katılır. Her işlem tek geri
// alma adımıdır; proje ayarları (biçim, klip sesleri, karıştırma) da geri alınır.
// Durağan görselin kaynak aralığı hep (0, süre): kırpmak süreyi değiştirir, bölmek iki görsel parçası yapar.

extension MediaEditProject {
    // MARK: Eşleme

    func brollLocate(_ time: CMTime) -> (index: Int, offset: CMTime)? {
        guard !spans.isEmpty else { return nil }
        for (i, s) in spans.enumerated() where time < s.start + s.duration {
            return (i, max(.zero, time - s.start))
        }
        if time <= duration, let last = spans.last { return (spans.count - 1, last.duration) }
        return nil
    }

    /// Zaman çizelgesindeki an → (parça, kaynak zamanı). Görselde kaynak zamanı parçadaki konumdur.
    func brollSourceTime(at time: CMTime) -> (index: Int, source: CMTime)? {
        guard let (i, off) = brollLocate(time) else { return nil }
        let s = spans[i], seg = segments[i]
        let local = s.contentOffset(off)
        if let m = s.map { return (i, m.source(at: local)) }
        return (i, seg.range.start + local)
    }

    // MARK: Böl / çıkar

    /// Listeyi `time` anında böler (geri alma adımı olmadan). Yeni sınırda geçiş yok (kesme).
    private func brollSplitList(_ list: [MediaSegment], at time: CMTime) -> [MediaSegment] {
        let sp = BrollLayout.spans(list)
        guard let i = sp.firstIndex(where: { time > $0.start && time < $0.start + $0.duration }) else { return list }
        let s = sp[i], seg = list[i]
        guard let src = sources[seg.source], var clip = seg.clip else { return list }
        let local = s.contentOffset(time - s.start)
        var a = seg
        var bClip = clip
        clip.transition = .cut
        a.clip = clip
        let b: MediaSegment
        if clip.isStill {
            let cut = BrollTime.frames(local.seconds)
            guard cut > .zero, cut < s.content else { return list }
            a.range = CMTimeRange(start: .zero, duration: cut)
            bClip.motion = clip.motion
            b = MediaSegment(source: seg.source, range: CMTimeRange(start: .zero, duration: BrollTime.convert(seg.range.duration) - cut),
                             hasVideo: seg.hasVideo, hasAudio: seg.hasAudio, clip: bClip)
        } else {
            guard let m = s.map else { return list }
            let p = snap(m.source(at: local), src)
            guard p > seg.range.start, p < seg.range.end else { return list }
            a.range = CMTimeRange(start: seg.range.start, end: p)
            b = MediaSegment(source: seg.source, range: CMTimeRange(start: p, end: seg.range.end),
                             hasVideo: seg.hasVideo, hasAudio: seg.hasAudio, clip: bClip)
        }
        var out = list
        out.replaceSubrange(i...i, with: [a, b])
        // Efektler kesimde sürsün: aynı tohum ve toplam süre; ikinci yarı ilkinin bittiği efekt anından başlar
        let nsp = BrollLayout.spans(out)
        if i + 1 < nsp.count, var ca = out[i].clip, var cb = out[i + 1].clip {
            let fx = clip.fxTime
            ca.fxTime = BrollFXTime(offset: fx.offset, span: fx.span ?? s.content.seconds, seed: fx.seed ?? BrollLook.seed(seg.id))
            cb.fxTime = BrollFXTime(offset: fx.offset + (nsp[i + 1].contentStart - nsp[i].contentStart).seconds,
                                    span: ca.fxTime.span, seed: ca.fxTime.seed)
            out[i].clip = ca
            out[i + 1].clip = cb
        }
        return out
    }

    func brollSplit(at time: CMTime) {
        let new = brollSplitList(segments, at: time)
        if new.count != segments.count { commit(new, broll: broll) }
    }

    /// Aralığı çıkar (`keep` true: yalnız aralık kalsın)
    func brollRemove(_ r: CMTimeRange, keep: Bool) {
        var list = brollSplitList(segments, at: r.start)
        list = brollSplitList(list, at: r.end)
        let sp = BrollLayout.spans(list)
        let out = zip(list, sp).filter { seg, s in
            let mid = s.start + BrollTime.half(s.duration)
            return r.containsTime(mid) == keep
        }.map { $0.0 }
        guard !out.isEmpty, out.count != list.count || keep else { return }
        commit(out, broll: broll)
    }

    // MARK: Kırp

    func brollTrim(_ id: UUID, to sourceRange: CMTimeRange) {
        guard let i = segments.firstIndex(where: { $0.id == id }), let src = sources[segments[i].source],
              var clip = segments[i].clip, sourceRange.start.isNumeric, sourceRange.duration.isNumeric else { return }
        var new = segments
        if clip.isStill {
            let d = min(60, max(0.3, sourceRange.duration.seconds))
            new[i].range = CMTimeRange(start: .zero, duration: BrollTime.frames(d))
        } else {
            let minLen = max(BrollTime.frame, snapUnit(for: src))
            var s = snap(sourceRange.start, src)
            var e = snap(min(sourceRange.end, src.duration), src)
            if e - s < minLen {
                e = min(src.duration, s + minLen)
                if e - s < minLen { s = max(.zero, e - minLen) }
            }
            guard e > s else { return }
            new[i].range = CMTimeRange(start: s, end: e)
            if clip.speed.curve != .constant { clip.rampBase = new[i].range }
            new[i].clip = clip
        }
        commit(new, broll: broll)
    }

    // MARK: Ekle

    func brollInsert(_ url: URL, at index: Int) async throws -> UUID {
        guard let settings = broll else { throw MediaEditError.unsupportedFormat }
        let src: MediaSource
        if let s = sources[url] { src = s } else {
            if BrollMedia.isImage(url) {
                src = try MediaSource.loadStill(url)
            } else {
                src = try await MediaSource.load(url)
            }
            guard src.hasVideo else { throw MediaEditError.noTracks(url) }
            addSource(src)
        }
        let at = max(0, min(index, segments.count))
        let prevMotion = segments[..<at].last(where: { $0.clip?.isStill == true })?.clip?.motion
        let nextMotion = segments[at...].first(where: { $0.clip?.isStill == true })?.clip?.motion
        let item = BrollItem(src)
        var rng = BrollRandom(seed: settings.seed &+ UInt64(segments.count) &* 31)
        let defaultTransition: BrollTransition = .standard(settings.style ?? .dissolve, pace: settings.pace)
        let seg = BrollAutoEdit.clip(for: item, canvas: settings.canvas, pace: settings.pace,
                                     avoid: [prevMotion, nextMotion].compactMap { $0 },
                                     transitionIn: at > 0 ? segments[at - 1].clip?.transition.kind : nil,
                                     transitionOut: defaultTransition.kind, transition: defaultTransition, rng: &rng)
        var new = segments
        new.insert(seg, at: at)
        commit(new, broll: broll)
        return seg.id
    }

    // MARK: Parça ayarları

    private func updateClip(_ id: UUID, _ f: (inout BrollClip, inout MediaSegment) -> Void) {
        guard let i = segments.firstIndex(where: { $0.id == id }), var clip = segments[i].clip else { return }
        var new = segments
        var seg = new[i]
        f(&clip, &seg)
        seg.clip = clip
        new[i] = seg
        commit(new, broll: broll)
    }

    func setSpeed(_ id: UUID, _ speed: BrollSpeed) {
        updateClip(id) { c, seg in
            guard !c.isStill else { return }
            c.speed = speed
            c.rampBase = seg.range
        }
    }

    func setMotion(_ id: UUID, _ m: BrollMotion) {
        updateClip(id) { c, _ in c.motion = m }
    }

    /// Görselin süresi (sn)
    func setStillDuration(_ id: UUID, _ seconds: Double) {
        updateClip(id) { c, seg in
            guard c.isStill else { return }
            seg.range = CMTimeRange(start: .zero, duration: BrollTime.frames(min(60, max(0.3, seconds))))
        }
    }

    /// `id` parçasından sonrakine geçiş. Geçişin ses seçimi korunur (o yalnız `setTransitionSound` ile değişir)
    func setTransition(after id: UUID, _ t: BrollTransition) {
        updateClip(id) { c, _ in
            let sound = c.transition.sound
            c.transition = t
            c.transition.sound = sound
        }
    }

    /// Bütün geçişler aynı tür (ve süre); biçim bu türe döner
    func setAllTransitions(_ t: BrollTransition) {
        guard var b = broll else { return }
        var new = segments
        for i in new.indices where i < new.count - 1 { new[i].clip?.transition = t }
        b.style = t.kind
        commit(new, broll: b)
    }

    func setCanvas(_ c: BrollCanvas) {
        guard var b = broll, b.canvas != c else { return }
        b.canvas = c
        commit(segments, broll: b)
    }

    func setClipAudio(_ on: Bool) {
        guard var b = broll, b.clipAudio != on else { return }
        b.clipAudio = on
        commit(segments, broll: b)
    }

    /// Karışık geçişleri yeniden dağıt (yeni tohum; sırası ve parçalar aynı kalır)
    func reshuffle() {
        guard var b = broll, b.style == nil, segments.count > 1 else { return }
        b.seed = b.seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        let kinds = BrollAutoEdit.mixedKinds(count: segments.count - 1, seed: b.seed)
        var new = segments
        for i in 0..<(new.count - 1) { new[i].clip?.transition = .standard(kinds[i], pace: b.pace) }
        commit(new, broll: b)
    }

    /// Karışık biçime dön (geçişler yeniden dağıtılır)
    func setMixed() {
        guard var b = broll, segments.count > 1 else { return }
        b.style = nil
        let kinds = BrollAutoEdit.mixedKinds(count: segments.count - 1, seed: b.seed)
        var new = segments
        for i in 0..<(new.count - 1) { new[i].clip?.transition = .standard(kinds[i], pace: b.pace) }
        commit(new, broll: b)
    }

    // MARK: Kaydetme

    /// B-roll'un yeni dosyası: ilk kaynağın klasöründe "B-roll.mp4", varsa "B-roll 2.mp4"…
    func brollNewFileURL(_ format: MediaExportFormat) -> URL {
        let dir = original.deletingLastPathComponent()
        let fm = FileManager.default
        var url = dir.appendingPathComponent("B-roll").appendingPathExtension(format.fileExtension)
        var n = 2
        while fm.fileExists(atPath: url.path) {
            url = dir.appendingPathComponent("B-roll \(n)").appendingPathExtension(format.fileExtension)
            n += 1
        }
        return url
    }
}
