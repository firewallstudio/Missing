import AppKit
import AVFoundation
import CoreMedia

// MARK: - B-roll zaman çizelgesi: katmanlar
//
// Ana izin üstünde görüntü katmanları (video, görsel, yazı), altında geçiş sesleri satırı ve ses katmanları.
// Öğe: tık → seç (ana izle tek seçim) ve oraya git; gövdeden sürükle → taşı (başka katmana da; en dıştaki satırın
// ötesine sürükle → yeni katman); kenar → kırp; kaydırma aracında ya da ⌥ ile → kaydır (slip). Sürüklerken oynatma
// başına, ana iz parçalarının ve öteki öğelerin kenarlarına yapışır (yapışma çizgisi görünür). Önizleme yalnız
// burada çizilir; proje fare bırakılınca bir kez değişir (tek geri alma adımı).
// Ana izin sonundan taşan kısım soluk çizilir (oynatmada ve dışa aktarmada orada kesilir).

extension FilesMediaTimelineView {
    // MARK: Ölçüler

    struct LayerItem {
        let track: BrollTrack
        let item: BrollTrackItem
        let row: Row
        let rect: NSRect
    }

    func itemRect(start: Double, end: Double, row: Row) -> NSRect {
        let rr = rowRect(row)
        let x0 = xExt(for: start), x1 = xExt(for: end)
        return NSRect(x: x0, y: rr.minY + 2, width: max(3, x1 - x0), height: rr.height - 4)
    }

    /// Bütün katman öğeleri ve yerleri
    func layerItems() -> [LayerItem] {
        guard let p = project else { return [] }
        var out: [LayerItem] = []
        for t in p.tracks {
            let kind: RowKind = t.kind == .video ? .video(t.id) : .audio(t.id)
            guard let r = row(kind) else { continue }
            for it in t.items {
                out.append(LayerItem(track: t, item: it, row: r, rect: itemRect(start: it.start.seconds, end: it.end.seconds, row: r)))
            }
        }
        return out
    }

    /// Öğe isabeti: kenarın 6 noktası içi kırpma (dar öğede 3), değilse gövde
    func itemHit(_ pt: NSPoint) -> (LayerItem, ItemMode)? {
        guard let r = row(at: pt.y), r.kind.trackID != nil else { return nil }
        let rr = rowRect(r)
        guard pt.y >= rr.minY, pt.y <= rr.maxY else { return nil }
        let items = layerItems().filter { $0.row.kind == r.kind }
        for li in items where pt.x >= li.rect.minX - 4 && pt.x <= li.rect.maxX + 4 {
            let edge: CGFloat = li.rect.width < 18 ? 3 : 6
            if abs(pt.x - li.rect.minX) <= edge { return (li, .trimLeft) }
            if abs(pt.x - li.rect.maxX) <= edge { return (li, .trimRight) }
        }
        for li in items where li.rect.contains(pt) { return (li, .move) }
        return nil
    }

    // MARK: Çizim

    func drawRowBands(_ dirty: NSRect) {
        for r in rows {
            let rr = rowRect(r)
            guard rr.maxY > Self.rulerH, rr.intersects(dirty) else { continue }
            let band = NSRect(x: dirty.minX, y: rr.minY, width: dirty.width, height: rr.height)
            switch r.kind {
            case .video:
                p.nsFG.withAlphaComponent(p.dark ? 0.03 : 0.025).setFill()
                band.fill()
            case .audio:
                addedTint.withAlphaComponent(p.dark ? 0.04 : 0.035).setFill()
                band.fill()
            case .sfx:
                p.nsFG.withAlphaComponent(p.dark ? 0.02 : 0.018).setFill()
                band.fill()
            default:
                break
            }
        }
    }

    /// Geçiş sesleri: geçişlerin altında küçük bloklar (kapalıyken soluk)
    func drawSFXRow(_ dirty: NSRect) {
        guard let pr = project, let r = row(.sfx) else { return }
        let rr = rowRect(r)
        guard rr.intersects(dirty), rr.maxY > Self.rulerH else { return }
        let on = pr.mixer.sfxOn
        let spans = sfxSpansCache
        let split = spans.contains { $0.lane == 1 }
        let attr: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 9, weight: .semibold),
                                                   .foregroundColor: on ? p.nsFG.withAlphaComponent(0.85) : p.nsFG.withAlphaComponent(0.4)]
        for s in spans {
            let rect = sfxRect(s, row: rr, split: split)
            guard rect.insetBy(dx: -2, dy: 0).intersects(dirty) else { continue }
            let path = NSBezierPath(roundedRect: rect, xRadius: 3, yRadius: 3)
            (on ? p.brollInk.withAlphaComponent(p.dark ? 0.34 : 0.22) : p.nsFG.withAlphaComponent(p.dark ? 0.08 : 0.06)).setFill()
            path.fill()
            (on ? p.brollInk.withAlphaComponent(0.8) : p.nsFG.withAlphaComponent(0.2)).setStroke()
            path.lineWidth = 1
            path.stroke()
            if rect.width > 34, rect.height >= 12 {
                (s.kind.title as NSString).draw(with: NSRect(x: rect.minX + 4, y: rect.midY - 6, width: rect.width - 7, height: 12),
                                                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attr)
            }
        }
    }

    func sfxRect(_ s: BrollSFXSpan, row rr: NSRect, split: Bool) -> NSRect {
        let x0 = x(for: s.start.seconds), x1 = x(for: s.end.seconds)
        let inner = rr.insetBy(dx: 0, dy: 2)
        if split {
            let h = (inner.height - 1) / 2
            return NSRect(x: x0, y: inner.minY + (s.lane == 1 ? h + 1 : 0), width: max(3, x1 - x0), height: h)
        }
        return NSRect(x: x0, y: inner.minY, width: max(3, x1 - x0), height: inner.height)
    }

    func sfxHit(_ pt: NSPoint) -> (BrollSFXSpan, NSRect)? {
        guard project != nil, let r = row(.sfx) else { return nil }
        let rr = rowRect(r)
        guard rr.contains(pt) else { return nil }
        let spans = sfxSpansCache
        let split = spans.contains { $0.lane == 1 }
        for s in spans {
            let rect = sfxRect(s, row: rr, split: split)
            if rect.insetBy(dx: -2, dy: -1).contains(pt) { return (s, rect) }
        }
        return nil
    }

    func drawLayerItems(_ dirty: NSRect) {
        let moving: UUID? = {
            if case .item(let id, _, _) = drag { return id }
            return nil
        }()
        for li in layerItems() {
            guard li.rect.insetBy(dx: -4, dy: 0).intersects(dirty), li.rect.maxY > Self.rulerH else { continue }
            if li.item.id == moving, let pv = itemPreview {
                if case .item(_, let mode, _) = drag, mode == .move {
                    // Yerinde soluk iz; önizleme drawItemDrag'da
                    drawItem(li.item, track: li.track, rect: li.rect, dirty: dirty, slip: 0, alpha: 0.28, selected: false)
                } else {
                    let r = itemRect(start: pv.start.seconds, end: (pv.start + pv.duration).seconds, row: li.row)
                    drawItem(li.item, track: li.track, rect: r, dirty: dirty, slip: pv.slip, alpha: 1, selected: true,
                             localShift: (pv.start - li.item.start).seconds)
                }
                continue
            }
            drawItem(li.item, track: li.track, rect: li.rect, dirty: dirty, slip: 0, alpha: li.track.hidden ? 0.4 : 1,
                     selected: state?.selectedID == li.item.id)
        }
    }

    /// Öğe bloğu. `slip`: kaydırma önizlemesi (kaynak saniyesi), `localShift`: sol kenar kırpılırken kaynağın kayması
    func drawItem(_ it: BrollTrackItem, track: BrollTrack, rect r: NSRect, dirty: NSRect, slip: Double, alpha: CGFloat,
                  selected: Bool, localShift: Double = 0) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.setAlpha(alpha)
        let path = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        switch it.content {
        case .title(let t):
            drawTitleBody(t, r)
        case .media(let m):
            if track.kind == .audio || (!m.hasVideo && !m.isStill) {
                drawSoundBody(m, r, dirty: dirty, offset: m.offset.seconds + slip + localShift, muted: track.muted)
            } else {
                drawPictureBody(m, r, dirty: dirty, offset: m.offset.seconds + slip + localShift)
            }
            drawItemLabel(m.source.lastPathComponent, r)
        }
        // Ana izin sonundan taşan kısım soluk
        if let last = segs.last, r.maxX > last.x1 {
            NSColor.black.withAlphaComponent(p.dark ? 0.5 : 0.35).setFill()
            NSRect(x: max(r.minX, last.x1), y: r.minY, width: r.maxX - max(r.minX, last.x1), height: r.height).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        if selected {
            p.nsAccent.setStroke()
            let sp = NSBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), xRadius: radius - 1, yRadius: radius - 1)
            sp.lineWidth = 2
            sp.stroke()
        } else {
            itemStroke(it, track).setStroke()
            let sp = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
            sp.lineWidth = 1
            sp.stroke()
        }
        if track.kind == .video { drawLookMarks(it.effects, id: it.id, rect: r, top: r.height) }
        ctx.restoreGState()
    }

    /// Efektli parça / öğe: sağ üstte küçük "fx"; efekt bırakılacaksa vurgu. `top`: rozetin oturduğu üst şerit
    func drawLookMarks(_ effects: [BrollEffect], id: UUID, rect r: NSRect, top: CGFloat) {
        if !effects.isEmpty, r.width > 26 {
            let on = effects.contains { $0.on }
            let attr: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 8.5, weight: .heavy),
                                                       .foregroundColor: NSColor.white.withAlphaComponent(on ? 0.95 : 0.6)]
            let text = "fx" as NSString
            let sz = text.size(withAttributes: attr)
            let h: CGFloat = 12
            let bg = NSRect(x: r.maxX - sz.width - 10, y: r.minY + max(1.5, min(2, (top - h) / 2)), width: sz.width + 7, height: h)
            (on ? p.brollInk.withAlphaComponent(0.9) : NSColor.black.withAlphaComponent(0.5)).setFill()
            NSBezierPath(roundedRect: bg, xRadius: 3, yRadius: 3).fill()
            text.draw(at: NSPoint(x: bg.minX + 3.5, y: bg.midY - sz.height / 2), withAttributes: attr)
        }
        if effectDropID == id {
            p.nsAccent.withAlphaComponent(0.18).setFill()
            NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
            p.nsAccent.setStroke()
            let hp = NSBezierPath(roundedRect: r.insetBy(dx: 1.5, dy: 1.5), xRadius: max(0, radius - 1), yRadius: max(0, radius - 1))
            hp.lineWidth = 3
            hp.stroke()
        }
    }

    // MARK: Efekt bırakma

    /// Efektin bırakılacağı yer: görüntü katmanındaki öğe ya da ana izdeki parça
    func effectDropTarget(at pt: NSPoint) -> UUID? {
        guard isBroll, pt.y > Self.rulerH else { return nil }
        // Efekt sınırına (BrollEffects.maxPerTarget) varmış hedef almaz ve vurgulanmaz
        let ok: (UUID) -> UUID? = { [weak self] id in self?.project?.canAddEffect(to: id) == true ? id : nil }
        if let (li, _) = itemHit(pt) { return li.track.kind == .video ? ok(li.item.id) : nil }
        guard let r = row(at: pt.y), r.kind == .main, let s = segment(at: pt.x), s.segment.clip != nil else { return nil }
        let rr = rowRect(r)
        return pt.y >= rr.minY && pt.y <= rr.maxY ? ok(s.id) : nil
    }

    /// Sürüklenirken (deneme düzeneği de çağırır). true: bırakılabilir
    @discardableResult
    func effectDragUpdated(_ k: BrollEffectKind, at pt: NSPoint) -> Bool {
        guard editor?.state.overlay == nil else { clearEffectDrop(); return false }
        let id = effectDropTarget(at: pt)
        if id != effectDropID { effectDropID = id; setNeedsDisplay(visibleRect) }
        return id != nil
    }

    @discardableResult
    func performEffectDrop(_ k: BrollEffectKind, at pt: NSPoint) -> Bool {
        let id = effectDropID ?? effectDropTarget(at: pt)
        clearEffectDrop()
        guard let id, let ed = editor else { return false }
        return ed.addEffect(k, to: id)
    }

    func clearEffectDrop() {
        guard effectDropID != nil else { return }
        effectDropID = nil
        setNeedsDisplay(visibleRect)
    }

    private func itemStroke(_ it: BrollTrackItem, _ t: BrollTrack) -> NSColor {
        if it.title != nil { return p.brollInk.withAlphaComponent(0.6) }
        if t.kind == .audio { return addedTint.withAlphaComponent(0.55) }
        return p.nsFG.withAlphaComponent(p.dark ? 0.16 : 0.18)
    }

    private func drawTitleBody(_ t: BrollTitle, _ r: NSRect) {
        p.brollInk.withAlphaComponent(p.dark ? 0.30 : 0.18).setFill()
        r.fill()
        guard r.width > 14 else { return }
        var x = r.minX + 5
        if let img = symbol("textformat", p.dark ? .white : p.brollInk, size: 9), r.width > 24 {
            img.draw(in: NSRect(x: x, y: r.midY - img.size.height / 2, width: img.size.width, height: img.size.height),
                     from: .zero, operation: .sourceOver, fraction: 0.9, respectFlipped: true, hints: nil)
            x += img.size.width + 4
        }
        guard r.maxX - x > 16 else { return }
        let text = t.texts.first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? ""
        let s = NSMutableAttributedString(string: t.preset.title, attributes: [
            .font: NSFont.systemFont(ofSize: 9.5, weight: .bold), .foregroundColor: p.nsFG.withAlphaComponent(0.92)])
        if !text.isEmpty {
            s.append(NSAttributedString(string: "  " + text.replacingOccurrences(of: "\n", with: " "), attributes: [
                .font: NSFont.systemFont(ofSize: 9.5), .foregroundColor: p.nsFG.withAlphaComponent(0.7)]))
        }
        s.draw(with: NSRect(x: x, y: r.midY - 6.5, width: r.maxX - x - 4, height: 13),
               options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    /// Video / görsel: küçük resim döşemeleri (kaynağın o anı; kaydırırken kayar)
    private func drawPictureBody(_ m: BrollMediaRef, _ r: NSRect, dirty: NSRect, offset: Double) {
        p.nsFG.withAlphaComponent(p.dark ? 0.09 : 0.06).setFill()
        r.fill()
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let th = r.height
        let tw = max(20, (th * canvasAspect).rounded())
        let lo = max(r.minX, dirty.minX), hi = min(r.maxX, dirty.maxX)
        guard hi > lo else { return }
        var i = Int(((lo - r.minX) / tw).rounded(.down))
        let placeholder = p.nsFG.withAlphaComponent(0.05)
        while true {
            let tx = r.minX + CGFloat(i) * tw
            if tx >= hi { break }
            let tile = NSRect(x: tx, y: r.minY, width: tw, height: th)
            let local = Double((CGFloat(i) * tw + tw / 2) / pps)
            let sec = m.isStill ? 0 : max(0, offset + local)
            let key = sourceThumbKey(m.source, seconds: sec, height: th)
            if let img = thumbs.object(forKey: key as NSString) {
                drawImage(img.image, in: tile, ctx: ctx)
            } else {
                placeholder.setFill()
                tile.insetBy(dx: 0.5, dy: 0).fill()
                requestSourceThumb(key: key, url: m.source, seconds: sec, x: tx, height: th)
            }
            i += 1
        }
        NSColor.black.withAlphaComponent(0.25).setFill()
        var k = Int(((lo - r.minX) / tw).rounded(.down)) + 1
        while r.minX + CGFloat(k) * tw < hi {
            NSRect(x: r.minX + CGFloat(k) * tw, y: r.minY, width: 0.5, height: th).fill()
            k += 1
        }
    }

    private func drawSoundBody(_ m: BrollMediaRef, _ r: NSRect, dirty: NSRect, offset: Double, muted: Bool) {
        addedTint.withAlphaComponent(p.dark ? 0.20 : 0.16).setFill()
        r.fill()
        let wr = NSRect(x: r.minX, y: r.minY + 9, width: r.width, height: r.height - 9)
        let color = muted ? p.nsFG.withAlphaComponent(0.3) : addedTint.withAlphaComponent(0.95)
        if let pk = peaksFor(m.source) {
            drawPeaks(pk, sourceStart: offset, sourcePerPoint: Double(1 / pps), originX: r.minX, rect: wr, dirty: dirty, color: color)
        }
    }

    /// Adı sol üstte, okunur zeminde
    private func drawItemLabel(_ name: String, _ r: NSRect) {
        guard r.width > 30 else { return }
        let attr: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 9, weight: .semibold),
                                                   .foregroundColor: NSColor.white.withAlphaComponent(0.92)]
        let size = (name as NSString).size(withAttributes: attr)
        let w = min(size.width + 8, r.width - 4)
        let bg = NSRect(x: r.minX + 2, y: r.minY + 2, width: w, height: 12)
        NSColor.black.withAlphaComponent(0.45).setFill()
        NSBezierPath(roundedRect: bg, xRadius: 3, yRadius: 3).fill()
        (name as NSString).draw(with: NSRect(x: bg.minX + 4, y: bg.minY, width: w - 6, height: 12),
                                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attr)
    }

    /// Taşınan öğenin hedefteki önizlemesi; kaydırılanın kaynak çerçevesi
    func drawItemDrag(_ dirty: NSRect) {
        guard case .item(let id, let mode, _) = drag, let pv = itemPreview, let pr = project, let (track, it) = pr.item(id) else { return }
        switch mode {
        case .move:
            let r: NSRect
            if pv.newTrack {
                guard let slot = row(track.kind == .video ? .newVideo : .newAudio) else { return }
                drawNewRowSlot(slot, active: true)
                let rr = rowRect(slot)
                r = NSRect(x: xExt(for: pv.start.seconds), y: rr.minY + 1, width: max(3, xExt(for: (pv.start + pv.duration).seconds) - xExt(for: pv.start.seconds)), height: rr.height - 2)
            } else {
                let kind: RowKind = track.kind == .video ? .video(pv.track ?? track.id) : .audio(pv.track ?? track.id)
                guard let row = row(kind) else { return }
                r = itemRect(start: pv.start.seconds, end: (pv.start + pv.duration).seconds, row: row)
            }
            drawItem(it, track: track, rect: r, dirty: dirty, slip: 0, alpha: 0.92, selected: true)
        case .slip:
            guard let lim = pr.itemSlipLimits(id), let row = row(track.kind == .video ? .video(track.id) : .audio(track.id)) else { return }
            let r = itemRect(start: it.start.seconds, end: it.end.seconds, row: row)
            let before = CGFloat(pv.slip - lim.lowerBound) * pps
            let after = CGFloat(lim.upperBound - pv.slip) * pps
            drawGhost(NSRect(x: r.minX - before, y: r.minY - 2, width: r.width + before + after, height: r.height + 4), window: r)
        default:
            break
        }
    }

    /// "Yeni katman" yeri: kesik çizgili; etkinken vurgulu
    func drawNewRowSlot(_ row: Row, active: Bool) {
        let rr = rowRect(row).insetBy(dx: 0, dy: 0)
        let band = NSRect(x: visibleRect.minX + 4, y: rr.minY, width: visibleRect.width - 8, height: rr.height)
        let path = NSBezierPath(roundedRect: band, xRadius: 4, yRadius: 4)
        p.nsAccent.withAlphaComponent(active ? 0.14 : 0.05).setFill()
        path.fill()
        p.nsAccent.withAlphaComponent(active ? 0.9 : 0.4).setStroke()
        path.lineWidth = 1
        path.setLineDash([4, 3], count: 2, phase: 0)
        path.stroke()
        let attr: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 9, weight: .semibold),
                                                   .foregroundColor: p.brollInk.withAlphaComponent(active ? 1 : 0.6)]
        let text = L("Yeni katman") as NSString
        let size = text.size(withAttributes: attr)
        text.draw(at: NSPoint(x: band.minX + 8, y: band.midY - size.height / 2), withAttributes: attr)
    }

    /// Dosya bırakma hedefi: satır vurgusu ve zaman çizgisi
    func drawDropTarget() {
        guard let d = dropTarget else { return }
        let row: Row?
        if d.newTrack { row = self.row(d.kind == .video ? .newVideo : .newAudio) }
        else if let t = d.track { row = self.row(d.kind == .video ? .video(t) : .audio(t)) }
        else { row = d.kind == .audio ? (project?.audioTracks.first.flatMap { self.row(.audio($0.id)) } ?? self.row(.sfx)) : nil }
        guard let row else { return }
        if d.newTrack {
            drawNewRowSlot(row, active: true)
        } else {
            p.nsAccent.withAlphaComponent(0.12).setFill()
            NSRect(x: visibleRect.minX, y: rowRect(row).minY, width: visibleRect.width, height: row.h).fill()
        }
        let rr = rowRect(row)
        let bx = xExt(for: d.time)
        p.nsAccent.setFill()
        NSBezierPath(roundedRect: NSRect(x: bx - 1.5, y: rr.minY - 3, width: 3, height: rr.height + 6), xRadius: 1.5, yRadius: 1.5).fill()
        NSBezierPath(ovalIn: NSRect(x: bx - 4.5, y: rr.minY - 8, width: 9, height: 9)).fill()
    }

    /// Yapışma çizgisi: bütün satırlar boyunca
    func drawSnapLine() {
        guard case .item = drag, let s = itemPreview?.snap else { return }
        let sx = xExt(for: s).rounded() + 0.5
        p.nsAccent.setFill()
        NSRect(x: sx - 0.5, y: Self.rulerH - 4, width: 1, height: bounds.height - Self.rulerH + 4).fill()
        NSBezierPath(ovalIn: NSRect(x: sx - 3, y: Self.rulerH - 6, width: 6, height: 6)).fill()
    }

    /// Sürüklerken cetvelde: taşıma → yeni başlangıç, kırpma → uzunluk, kaydırma → kayma ve yeni giriş
    func drawItemReadout() {
        guard case .item(let id, let mode, _) = drag, let pv = itemPreview, let pr = project, let (_, it) = pr.item(id) else { return }
        let a = xExt(for: pv.start.seconds), b = xExt(for: (pv.start + pv.duration).seconds)
        switch mode {
        case .move:
            drawPill(FilesMediaEditor.clock(pv.start.seconds), centerX: a, clampToVisible: true)
        case .trimLeft:
            drawPill(FilesMediaEditor.clock(pv.duration.seconds), centerX: a, clampToVisible: true)
        case .trimRight:
            drawPill(FilesMediaEditor.clock(pv.duration.seconds), centerX: b, clampToVisible: true)
        case .slip:
            let off = (it.media?.offset.seconds ?? 0) + pv.slip
            drawPill(Self.signed(pv.slip) + "  ·  " + FilesMediaEditor.clock(off), centerX: (a + b) / 2, clampToVisible: true)
        }
    }

    /// Satırlar sığmıyorsa sağda ince dikey çubuk
    func drawRowScroller() {
        guard canScrollRows else { return }
        let vr = visibleRect
        let track = NSRect(x: vr.maxX - 6, y: Self.rulerH + 2, width: 3, height: vr.height - Self.rulerH - 4)
        let frac = visibleHeight / max(contentHeight, 1)
        let h = max(14, track.height * frac)
        let y = track.minY + (track.height - h) * (vScroll / max(maxVScroll, 1))
        p.nsFG.withAlphaComponent(0.08).setFill()
        NSBezierPath(roundedRect: track, xRadius: 1.5, yRadius: 1.5).fill()
        p.nsFG.withAlphaComponent(0.35).setFill()
        NSBezierPath(roundedRect: NSRect(x: track.minX, y: y, width: 3, height: h), xRadius: 1.5, yRadius: 1.5).fill()
    }

    // MARK: İmleç

    func addLayerCursorRects(_ vr: NSRect) {
        let rowsArea = NSRect(x: vr.minX, y: Self.rulerH, width: vr.width, height: max(0, bounds.height - Self.rulerH))
        for li in layerItems() where li.rect.intersects(vr) {
            let body = li.rect.insetBy(dx: 6, dy: 0).intersection(rowsArea)
            if !body.isEmpty { addCursorRect(body, cursor: tool == .slip ? .resizeLeftRight : .openHand) }
            for ex in [li.rect.minX, li.rect.maxX] {
                let e = NSRect(x: ex - 5, y: li.rect.minY, width: 10, height: li.rect.height).intersection(rowsArea)
                if !e.isEmpty { addCursorRect(e, cursor: .resizeLeftRight) }
            }
        }
    }

    // MARK: Fare

    func layerMouseDown(_ pt: NSPoint, _ event: NSEvent) {
        guard let ed = editor, let pr = project else { return }
        if let r = row(at: pt.y) {
            switch r.kind {
            case .sfx:
                if let (s, rect) = sfxHit(pt) {
                    ed.showTransitionPopover(afterIndex: s.index, rect: rect, in: self)
                    return
                }
            case .video, .audio:
                if let (li, mode) = itemHit(pt) {
                    ed.select(li.item.id)
                    var m = mode
                    if m == .move, tool == .slip || event.modifierFlags.contains(.option), pr.itemSlipLimits(li.item.id) != nil {
                        m = .slip
                    }
                    drag = .pendingItem(id: li.item.id, mode: m, start: pt)
                    return
                }
            default:
                break
            }
        }
        drag = .pendingEmpty(start: pt)
    }

    func layerMouseDragged(_ pt: NSPoint, _ event: NSEvent?) {
        guard let ed = editor else { return }
        switch drag {
        case .pendingItem(let id, let mode, let start):
            guard hypot(pt.x - start.x, pt.y - start.y) > 3 else { return }
            guard let pr = project, let (track, it) = pr.item(id) else { drag = .none; return }
            drag = .item(id: id, mode: mode, start: start)
            itemPreview = ItemPreview(id: id, start: it.start, duration: it.duration, track: track.id)
            if mode == .move { NSCursor.closedHand.set() }
            layerMouseDragged(pt, event)
        case .item(let id, let mode, let start):
            updateItemPreview(id, mode: mode, start: start, pt: pt)
            setNeedsDisplay(visibleRect)
            if mode != .slip, let event { autoscroll(with: event) }
        case .pendingEmpty:
            // Boş satırda sürükle: oynatma başı
            ed.seek(CMTime(seconds: time(at: pt.x), preferredTimescale: 600))
        default:
            break
        }
    }

    /// Yapışma adayları (çizelge zamanı): oynatma başı, baş, ana iz parçalarının kenarları, öteki öğelerin kenarları
    func snapCandidates(excluding id: UUID) -> [Double] {
        var c: [Double] = [0, total, playhead.seconds]
        for s in segs { c.append(s.start); c.append(s.start + s.dur) }
        if let pr = project {
            for t in pr.tracks { for it in t.items where it.id != id { c.append(it.start.seconds); c.append(it.end.seconds) } }
        }
        return c
    }

    /// En yakın aday eşik (8 nokta) içindeyse ona yapışır
    func snap(_ t: Double, _ cands: [Double]) -> (Double, Double?) {
        let limit = Double(8 / pps)
        var best: Double?
        for c in cands where abs(c - t) <= limit && (best == nil || abs(c - t) < abs(best! - t)) { best = c }
        return (best ?? t, best)
    }

    func updateItemPreview(_ id: UUID, mode: ItemMode, start: NSPoint, pt: NSPoint) {
        guard let pr = project, let (track, it) = pr.item(id), var pv = itemPreview else { return }
        let dt = Double((pt.x - start.x) / pps)
        let minLen = MediaEditProject.brollMinItem.seconds
        let cands = snapCandidates(excluding: id)
        switch mode {
        case .move:
            let want = max(0, it.start.seconds + dt)
            let dur = it.duration.seconds
            let (s1, l1) = snap(want, cands)
            let (e1, l2) = snap(want + dur, cands)
            var s = want
            var line: Double?
            if let l1, (l2 == nil || abs(s1 - want) <= abs(e1 - (want + dur))) { s = s1; line = l1 }
            else if let l2 { s = max(0, e1 - dur); line = l2 }
            // Hedef satır: aynı türden satır; en dıştaki satırın ötesi / "yeni katman" yeri → yeni katman
            var target = pv.track ?? track.id
            var newTrack = pv.newTrack
            if let r = row(at: pt.y) {
                switch r.kind {
                case .video(let t) where track.kind == .video: target = t; newTrack = false
                case .audio(let t) where track.kind == .audio: target = t; newTrack = false
                case .newVideo where track.kind == .video: newTrack = true
                case .newAudio where track.kind == .audio: newTrack = true
                default: break
                }
            } else if let first = rows.first, pt.y < first.y - vScroll, track.kind == .video {
                newTrack = true
            } else if let last = rows.last, pt.y > last.y - vScroll + last.h, track.kind == .audio {
                newTrack = true
            }
            var startT = MediaEditProject.brollAlign(CMTime(seconds: s, preferredTimescale: 6000))
            if !newTrack, let t = pr.track(target) {
                let free = MediaEditProject.freeStart(t.items, near: startT, duration: it.duration, excluding: id)
                if free != startT { line = nil }
                startT = free
            }
            pv.start = startT
            pv.track = newTrack ? nil : target
            pv.newTrack = newTrack
            pv.snap = line
        case .trimLeft:
            guard let (lo, _) = pr.trimBounds(id) else { return }
            var (s, line) = snap(it.start.seconds + dt, cands)
            let clamped = max(lo.seconds, min(it.end.seconds - minLen, s))
            if clamped != s { line = nil }
            s = clamped
            let st = MediaEditProject.brollAlign(CMTime(seconds: s, preferredTimescale: 6000))
            pv.start = st
            pv.duration = it.end - st
            pv.snap = line
        case .trimRight:
            guard let (_, hi) = pr.trimBounds(id) else { return }
            var (e, line) = snap(it.end.seconds + dt, cands)
            var clamped = max(it.start.seconds + minLen, e)
            if let hi { clamped = min(clamped, hi.seconds) }
            if clamped != e { line = nil }
            e = clamped
            let et = MediaEditProject.brollAlign(CMTime(seconds: e, preferredTimescale: 6000))
            pv.duration = et - it.start
            pv.snap = line
            ensureDragWidth(xExt(for: e) + Self.padR)
        case .slip:
            guard let lim = pr.itemSlipLimits(id), let m = it.media else { return }
            // Sağa sürükle = kaynağın daha erken kısmı (ana izdeki gibi)
            let d = max(lim.lowerBound, min(lim.upperBound, -dt))
            if d != pv.slip {
                pv.slip = d
                editor?.slipPreviewChanged(source: m.source, at: m.offset.seconds + d, fill: false)
            }
        }
        itemPreview = pv
    }

    func layerMouseUp(_ pt: NSPoint, _ d: Drag) {
        guard let ed = editor, let pr = project else { return }
        switch d {
        case .pendingItem:
            ed.seek(CMTime(seconds: time(at: pt.x), preferredTimescale: 600))
        case .item(let id, let mode, _):
            let pv = itemPreview
            itemPreview = nil
            NSCursor.arrow.set()
            setNeedsDisplay(visibleRect)
            guard let pv, let (track, it) = pr.item(id) else { if mode == .slip { ed.slipPreviewEnded() }; return }
            switch mode {
            case .move:
                if pv.newTrack {
                    pr.moveItem(id, toTrack: nil, start: pv.start)
                } else if pv.track != track.id || pv.start != it.start {
                    pr.moveItem(id, toTrack: pv.track ?? track.id, start: pv.start)
                }
            case .trimLeft, .trimRight:
                if pv.start != it.start || pv.duration != it.duration { pr.trimItem(id, start: pv.start, duration: pv.duration) }
            case .slip:
                ed.slipPreviewEnded()
                if abs(pv.slip) > 1e-6 { pr.slipItem(id, by: pv.slip) }
            }
            ed.select(id)
        case .pendingEmpty:
            ed.select(nil)
            ed.seek(CMTime(seconds: time(at: pt.x), preferredTimescale: 600))
        default:
            break
        }
    }

    // MARK: Bırakma hedefi

    /// Ana izin üstü: görüntü katmanı (satırın üstü o katman, "yeni katman" yeri ve ötesi yeni katman);
    /// altı: ses katmanı. Ana izin kendisi: nil (sınıra ekleme)
    func layerDropTarget(at pt: NSPoint) -> DropTarget? {
        guard let main = row(.main) else { return nil }
        let mr = rowRect(main)
        if pt.y >= mr.minY - RowMetrics.gap / 2 && pt.y <= mr.maxY + RowMetrics.gap / 2 { return nil }
        let t = max(0, timeExt(at: pt.x))
        let r = row(at: pt.y)
        if pt.y < mr.minY {
            if let r, case .video(let id) = r.kind { return DropTarget(kind: .video, track: id, newTrack: false, time: t) }
            return DropTarget(kind: .video, track: nil, newTrack: true, time: t)
        }
        if let r {
            switch r.kind {
            case .audio(let id): return DropTarget(kind: .audio, track: id, newTrack: false, time: t)
            case .sfx: return DropTarget(kind: .audio, track: nil, newTrack: false, time: t)
            default: break
            }
        }
        return DropTarget(kind: .audio, track: nil, newTrack: true, time: t)
    }

    // MARK: Sağ tık menüsü

    func contextMenu(at pt: NSPoint) -> NSMenu? {
        guard let ed = editor, let pr = project else { return nil }
        var items: [FilesBrollMenu.Item] = []
        if isBroll, let (li, _) = itemHit(pt) {
            let id = li.item.id
            ed.select(id)
            let inside = playhead > li.item.start && playhead < li.item.end
            items.append(.init(L("Oynatma başından böl"), "scissors", false) { ed.select(id); ed.split() })
            if !inside { items[items.count - 1].action = nil }
            if pr.itemSlipLimits(id) != nil {
                items.append(.init(L("Kaydırma aracı"), FilesMediaEditor.slipSymbol, ed.state.tool == .slip) { ed.setTool(ed.state.tool == .slip ? .select : .slip) })
            }
            if !li.item.effects.isEmpty {
                items.append(.init(L("Efektleri kaldır"), "wand.and.stars", false) { ed.removeAllEffects(id) })
            }
            items.append(.separator)
            items.append(.init(L("Sil"), "trash", false) { ed.deleteItem(id) })   // tıklanan öğe (seçili aralık değil)
        } else if !isBroll || (row(at: pt.y)?.kind == .main), let s = segment(at: pt.x),
                  pt.y >= trackRect.minY, pt.y <= trackRect.maxY {
            ed.select(s.id)
            items.append(.init(L("Oynatma başından böl"), "scissors", false) { ed.select(s.id); ed.split() })
            if pr.slipLimits(s.id) != nil {
                items.append(.init(L("Kaydırma aracı"), FilesMediaEditor.slipSymbol, ed.state.tool == .slip) { ed.setTool(ed.state.tool == .slip ? .select : .slip) })
            }
            if pr.isBroll, s.segment.clip?.isStill == false {
                items.append(.init(L("Tam uzunluk"), "arrow.left.and.right", false) { pr.useFullSource(s.id) })
            }
            if pr.isBroll, s.segment.clip?.effects.isEmpty == false {
                items.append(.init(L("Efektleri kaldır"), "wand.and.stars", false) { ed.removeAllEffects(s.id) })
            }
            items.append(.separator)
            // Tıklanan parça silinir (seçili aralık değil)
            let del = FilesBrollMenu.Item(L("Parçayı sil"), "trash", false) { ed.deleteClip(s.id) }
            items.append(del)
            if pr.segments.count <= 1 { items[items.count - 1].action = nil }
        } else {
            return nil
        }
        return FilesBrollMenu.make(items)
    }
}

extension MediaEditProject {
    /// Kaynak dosyanın `t` anındaki küçük resmi (kaydırma önizlemesi ve katman öğeleri; düzenlemeden bağımsız).
    /// Görselde görselin kendisi, görüntüsüz kaynakta nil. `maxHeight` piksel.
    func sourceThumbnail(_ url: URL, at t: CMTime, maxHeight: CGFloat) async -> CGImage? {
        guard maxHeight >= 1, let src = sources[url], src.hasVideo else { return nil }
        let h = Int(maxHeight.rounded())
        if src.isStill { return await stillThumbnail(src.url, height: h) }
        var st = max(.zero, t)
        if st >= src.duration { st = max(.zero, src.duration - src.frameDuration) }
        let key = "\(src.url.path)#\(h)#\(Int((st.seconds * 5).rounded()))"
        if let img = thumbCache[key] { return img }
        guard !Task.isCancelled else { return nil }
        let gkey = "\(src.url.path)#\(h)"
        let gen: AVAssetImageGenerator
        if let g = thumbGenerators[gkey] { gen = g } else {
            gen = AVAssetImageGenerator(asset: src.asset)
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: CGFloat(h) * 4, height: CGFloat(h))
            let tol = CMTime(value: 1, timescale: 5)
            gen.requestedTimeToleranceBefore = tol
            gen.requestedTimeToleranceAfter = tol
            thumbGenerators[gkey] = gen
        }
        guard let img = try? await gen.image(at: st).image else { return nil }
        if thumbCache[key] == nil {
            thumbCache[key] = img
            thumbOrder.append(key)
            if thumbOrder.count > 400 { thumbCache[thumbOrder.removeFirst()] = nil }
        }
        return img
    }
}
