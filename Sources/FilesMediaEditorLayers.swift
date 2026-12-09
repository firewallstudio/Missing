import AppKit
import AVFoundation
import CoreMedia
import SwiftUI

// MARK: - Düzenleyici: katmanlar, kaydırma aracı, sahnede taşıma
//
// Denetleyicinin B-roll katmanları için işleri: tek seçim (ana iz parçası ya da katman öğesi aynı `selectedID`de),
// katmana dosya / yazı ekleme, kaydırma (slip) önizlemesinin sahnedeki karesi, seçili yazı ya da görselin sahnede
// sürüklenerek taşınması (fare bırakılınca tek adım).

extension FilesMediaEditor {
    /// Kaydırma aracının simgesi
    static let slipSymbol = "arrow.left.and.right.square"
}

extension FilesMediaEditorController {
    // MARK: Seçim ve araç

    /// Seç (nil: seçimi kaldır). Denetçideki art arda değişiklik dizisi biter
    func select(_ id: UUID?) {
        if state.selectedID != id {
            state.project?.endCoalescing()
            state.selectedID = id
        }
        // Katman öğesi seçmek aralık seçimini kaldırır (en son seçim geçerli)
        if let id, state.project?.item(id) != nil, state.selection != nil { state.selection = nil }
        updateStageTarget()
    }

    /// Aralık seçimi başladı: seçili katman öğesi bırakılır
    func rangeSelectionStarted() {
        if let id = state.selectedID, state.project?.item(id) != nil { select(nil) }
    }

    // MARK: Yazım (metin alanı) ve kısayollar

    enum KeyRoute: Equatable { case field, endEditing, shortcut }

    /// Tuş kime: metin alanı gerçekten düzenleniyorsa yazıya; o sırada Esc ve (tek satırlık alanda) Return yazımı
    /// bitirir; alan yoksa kısayol
    nonisolated static func keyRoute(responder: NSResponder?, keyCode: UInt16, mods: NSEvent.ModifierFlags) -> KeyRoute {
        MainActor.assumeIsolated {
            guard let text = responder as? NSText else { return .shortcut }
            if let tv = text as? NSTextView, tv.hasMarkedText() { return .field }
            let plain = mods.intersection([.command, .option, .control, .shift]).isEmpty
            if plain, keyCode == 53 { return .endEditing }                                        // Esc
            if plain, keyCode == 36 || keyCode == 76, (text as? NSTextView)?.isFieldEditor == true { return .endEditing }   // Return
            return .field
        }
    }

    /// Fareye basınca yazım biter mi: metin alanı odaktayken başka bir yere (zaman çizelgesi, başlık, sahne, araç
    /// şeridi, denetçinin kaydırıcıları) basıldıysa evet; başka bir metin alanına basıldıysa hayır
    nonisolated static func mouseDownEndsEditing(responder: NSResponder?, hit: NSView?) -> Bool {
        MainActor.assumeIsolated {
            guard responder is NSText else { return false }
            var v = hit
            while let cur = v {
                if cur is NSText || cur is NSTextField { return false }
                v = cur.superview
            }
            return true
        }
    }

    func mouseDownEndsEditing(_ e: NSEvent) {
        guard let content = window.contentView else { return }
        let hit = content.superview.map { content.hitTest($0.convert(e.locationInWindow, from: nil)) } ?? nil
        if Self.mouseDownEndsEditing(responder: window.firstResponder, hit: hit) { endTextEditing() }
    }

    /// Yazımı bitir: odak zaman çizelgesine (olmazsa pencereye); denetçideki değişiklik dizisi de biter
    func endTextEditing() {
        if !window.makeFirstResponder(timeline.document) { window.makeFirstResponder(nil) }
        state.project?.endCoalescing()
    }

    func setTool(_ t: FilesMediaTool) {
        guard state.tool != t else { return }
        state.tool = t
        timeline.document.window?.invalidateCursorRects(for: timeline.document)
    }

    /// Seçili katman öğesi
    var selectedItem: (track: BrollTrack, item: BrollTrackItem)? {
        guard let id = state.selectedID else { return nil }
        return state.project?.item(id)
    }

    func slip(_ id: UUID, by seconds: Double) { state.project?.slip(id, by: seconds) }

    // MARK: Katmana ekleme

    /// Görüntü katmanına görsel ya da video, ses katmanına sesi olan dosya
    func canAddToLayer(_ url: URL, kind: BrollTrackKind) -> Bool {
        guard isBroll else { return false }
        switch kind {
        case .video: return BrollMedia.isUsable(url)
        case .audio: return FilesMediaEditor.canEdit(url)
        }
    }

    /// Dosyaları katmana ekle (sırayla, biri bittiği yerden sonraki); ilk eklenen seçili olur
    func addToLayer(_ urls: [URL], kind: BrollTrackKind, track: UUID?, newTrack: Bool, at time: CMTime) {
        guard let p = state.project else { return }
        let urls = urls.filter { canAddToLayer($0, kind: kind) }
        guard !urls.isEmpty else { FilesMediaEditor.beep(); return }
        Task { [weak self] in
            var at = time
            var first: UUID?
            var target = track
            for (i, u) in urls.enumerated() {
                do {
                    let id: UUID
                    if newTrack && i == 0 {
                        id = try await p.addItemOnNewTrack(u, kind: kind, at: at)
                    } else {
                        id = try await p.addItem(u, kind: kind, track: target, at: at)
                    }
                    if first == nil { first = id }
                    if let (t, it) = p.item(id) { at = it.end; target = t.id }
                } catch {
                    guard let self, !self.isClosed else { return }
                    FilesMediaEditor.showError(error, self.window)
                    break
                }
            }
            guard let self, !self.isClosed, let first else { return }
            self.select(first)
        }
    }

    /// Düğmeyle: dosya seç, oynatma başına ekle
    func addLayerFiles(_ kind: BrollTrackKind) {
        guard state.project != nil, state.overlay == nil else { return }
        let choose = kind == .video ? FilesMediaEditor.chooseBrollFiles : FilesMediaEditor.chooseFiles
        choose(window) { [weak self] urls in
            guard let self, !urls.isEmpty else { return }
            self.addToLayer(urls, kind: kind, track: nil, newTrack: false, at: self.currentTime)
        }
    }

    /// Yazı galerisi: oynatma başının üstünde açılır; seçilen tasarım oynatma başına eklenir
    func showTitleGallery() {
        guard let p = state.project, p.isBroll, state.overlay == nil else { return }
        if state.isPlaying { pause() }
        titlePopover?.close()
        let pal = FilesPalette.current(for: window.effectiveAppearance)
        let gallery = FilesBrollTitleGallery(canvas: p.broll?.canvas ?? .landscape) { [weak self] preset in
            self?.addTitle(preset)
        }
        .padding(14)
        .environment(\.filesPalette, pal)
        let host = NSHostingController(rootView: gallery)
        let pop = NSPopover()
        pop.behavior = .transient
        pop.contentViewController = host
        titlePopover = pop
        let doc = timeline.document
        let px = doc.x(for: currentTime.seconds)
        let y = doc.row(.newVideo).map { doc.rowRect($0).minY } ?? FilesMediaTimelineView.rulerH
        FilesMediaEditor.presentPopover(pop, NSRect(x: px - 4, y: max(0, y - 2), width: 8, height: 8), doc)
    }

    func addTitle(_ preset: BrollTitlePreset) {
        titlePopover?.close()
        titlePopover = nil
        guard let p = state.project, p.isBroll else { return }
        let id = p.addTitle(preset.make(), at: currentTime)
        select(id)
    }

    // MARK: Kaydırma önizlemesi (sahnede kare)

    /// Kaydırılan parçanın yeni ilk karesi sahnede (B-roll ana izi tuvali doldurur, öteki sığar)
    func slipPreviewChanged(source url: URL, at seconds: Double, fill: Bool) {
        slipFrameWanted = (url, seconds, fill)
        guard slipFrameTask == nil else { return }
        pumpSlipFrame()
    }

    private func pumpSlipFrame() {
        guard let want = slipFrameWanted, let p = state.project else { slipFrameTask = nil; return }
        slipFrameWanted = nil
        let h = max(240, stage.videoRect.height * (window.backingScaleFactor > 0 ? window.backingScaleFactor : 2))
        slipFrameTask = Task { [weak self, weak p] in
            let img = await p?.slipFrame(want.url, at: want.seconds, maxHeight: h)
            guard let self, !self.isClosed else { return }
            self.slipFrameTask = nil
            if self.isSlipping, let img { self.stage.overlay.preview = (img, want.fill) }
            if self.slipFrameWanted != nil { self.pumpSlipFrame() }
        }
    }

    var isSlipping: Bool {
        switch timeline.document.drag {
        case .slip: return true
        case .item(_, let mode, _): return mode == .slip
        default: return false
        }
    }

    func slipPreviewEnded() {
        slipFrameWanted = nil
        stage.overlay.preview = nil
    }

    // MARK: Sahnede taşıma

    /// Seçili yazı ya da görsel (görüntü katmanında, gizli değil, oynatma başı içindeyse) sahnede sürüklenebilir
    func updateStageTarget() {
        let o = stage.overlay
        guard isBroll, !state.isPlaying, let (track, it) = selectedItem, track.kind == .video, !track.hidden,
              currentTime >= it.start, currentTime < it.end else {
            if o.target != nil { o.target = nil }
            return
        }
        let t: FilesMediaStageOverlay.Target
        switch it.content {
        case .title(let title):
            // Tutamaç yazının gerçekten çizildiği yerde (tam genişlik tasarımlar ve güvenli alan sınırı)
            guard let p = state.project else { return }
            t = .init(id: it.id, center: BrollTitleRenderer.effectiveCenter(title, canvas: p.renderSize), scale: nil)
        case .media(let m):
            guard m.hasVideo || m.isStill else { if o.target != nil { o.target = nil }; return }
            t = .init(id: it.id, center: m.placement.center, scale: m.placement.scale)
        }
        if o.target != t { o.target = t }
    }

    /// Sahnede sürüklenip bırakıldı: yeni merkez (normalleştirilmiş, y yukarı), tek geri alma adımı
    func moveOnStage(_ id: UUID, to center: CGPoint) {
        guard let p = state.project, let (_, it) = p.item(id) else { return }
        switch it.content {
        case .title(let old):
            // Model çizilenle aynı olsun: sürüklenen değerin gerçekten kullanılan merkezi kaydedilir; görünen bir
            // şey değişmediyse geri alma adımı yazılmaz
            var t = old
            t.center = CGPoint(x: max(0, min(1, center.x)), y: max(0, min(1, center.y)))
            let eff = BrollTitleRenderer.effectiveCenter(t, canvas: p.renderSize)
            let was = BrollTitleRenderer.effectiveCenter(old, canvas: p.renderSize)
            guard abs(eff.x - was.x) > 1e-6 || abs(eff.y - was.y) > 1e-6 else { updateStageTarget(); return }
            t.center = eff
            p.updateTitle(id, t)
        case .media(let m):
            var pl = m.placement
            pl.center = center
            p.setPlacement(id, pl)
        }
    }

    /// Denetçiden: aynı ayarın art arda değişiklikleri (yazı yazmak, kaydırıcı) tek adım; başka ayara geçmek yeni adım
    func editTitle(_ id: UUID, _ t: BrollTitle) {
        guard let p = state.project, let old = p.item(id)?.item.title, old != t else { return }
        let field: String
        if old.preset != t.preset { field = "preset" }
        else if old.texts != t.texts { field = "text" }
        else if old.font != t.font { field = "font" }
        else if old.size != t.size { field = "size" }
        else if old.tracking != t.tracking { field = "tracking" }
        else if old.color != t.color { field = "color" }
        else if old.accent != t.accent { field = "accent" }
        else if old.center != t.center { field = "center" }
        else { field = "other" }
        p.coalescing("title:\(id):\(field)") { p.updateTitle(id, t) }
    }

    func editPlacement(_ id: UUID, _ pl: BrollPlacement) {
        guard let p = state.project, let old = p.item(id)?.item.media?.placement, old != pl else { return }
        let field: String
        if old.scale != pl.scale && old.center == pl.center { field = "scale" }
        else if old.center != pl.center && old.scale == pl.scale { field = "center" }
        else if old.opacity != pl.opacity { field = "opacity" }
        else if old.fadeIn != pl.fadeIn { field = "fadeIn" }
        else if old.fadeOut != pl.fadeOut { field = "fadeOut" }
        else { field = "reset" }
        p.coalescing("place:\(id):\(field)") { p.setPlacement(id, pl) }
    }
}

extension MediaEditProject {
    /// Kaydırma önizlemesinin karesi: kaynağın `seconds` anı, tam kare (kaynak zamanında, önbelleğe girmez)
    func slipFrame(_ url: URL, at seconds: Double, maxHeight: CGFloat) async -> CGImage? {
        guard let src = sources[url], src.hasVideo else { return nil }
        if src.isStill { return await stillThumbnail(url, height: Int(maxHeight)) }
        let gen = AVAssetImageGenerator(asset: src.asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: maxHeight * 4, height: maxHeight)
        gen.requestedTimeToleranceBefore = src.frameDuration
        gen.requestedTimeToleranceAfter = src.frameDuration
        let t = CMTime(seconds: max(0, min(seconds, src.duration.seconds - src.frameDuration.seconds)), preferredTimescale: 6000)
        return try? await gen.image(at: t).image
    }
}

// MARK: - Sahnenin üst katmanı

/// Oynatıcının üstünde: kaydırma sırasında kaynağın yeni ilk karesi; seçili yazı / görsel için taşıma çerçevesi.
/// Gösterecek bir şey yokken tıkları geçirir (ses sahnesinde dalga biçimine tıklanabilsin).
@MainActor final class FilesMediaStageOverlay: NSView {
    struct Target: Equatable {
        let id: UUID
        /// Normalleştirilmiş, y yukarı
        var center: CGPoint
        /// Görsel / videoda ölçek (çerçeve tuvalin bu kadarı); yazıda nil (artı işareti)
        var scale: Double?
    }

    weak var stage: FilesMediaStageView?
    var preview: (image: CGImage, fill: Bool)? { didSet { needsDisplay = true } }
    var target: Target? { didSet { if dragCenter == nil { needsDisplay = true } } }
    var onMove: (UUID, CGPoint) -> Void = { _, _ in }
    /// Sürüklenirken gösterilen merkez
    private(set) var dragCenter: CGPoint?
    private var dragStart: (pt: NSPoint, center: CGPoint)?

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    private var canvas: NSRect { stage?.videoRect ?? bounds }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard target != nil, let sv = superview else { return nil }
        let p = convert(point, from: sv)
        return canvas.contains(p) ? self : nil
    }

    /// Normalleştirilmiş (y yukarı) → görünüm noktası
    func point(for c: CGPoint) -> NSPoint {
        let r = canvas
        return NSPoint(x: r.minX + c.x * r.width, y: r.maxY - c.y * r.height)
    }

    func center(for pt: NSPoint) -> CGPoint {
        let r = canvas
        return CGPoint(x: (pt.x - r.minX) / max(1, r.width), y: (r.maxY - pt.y) / max(1, r.height))
    }

    override func draw(_ dirtyRect: NSRect) {
        let r = canvas
        if let pv = preview {
            NSColor.black.setFill()
            r.fill()
            let iw = CGFloat(pv.image.width), ih = CGFloat(pv.image.height)
            let s = pv.fill ? max(r.width / iw, r.height / ih) : min(r.width / iw, r.height / ih)
            let dr = NSRect(x: r.midX - iw * s / 2, y: r.midY - ih * s / 2, width: iw * s, height: ih * s)
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: r).addClip()
            NSImage(cgImage: pv.image, size: dr.size).draw(in: dr, from: .zero, operation: .sourceOver, fraction: 1,
                                                          respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
        }
        guard let t = target, preview == nil else { return }
        let c = point(for: dragCenter ?? t.center)
        let accent = stage?.palette.nsAccent ?? .systemRed
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: r).addClip()
        if let s = t.scale {
            let w = r.width * CGFloat(s), h = r.height * CGFloat(s)
            let box = NSRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)
            let path = NSBezierPath(rect: box.insetBy(dx: 1, dy: 1))
            NSColor.black.withAlphaComponent(0.5).setStroke()
            path.lineWidth = 3
            path.stroke()
            accent.setStroke()
            path.lineWidth = 1.5
            path.setLineDash([6, 4], count: 2, phase: 0)
            path.stroke()
        }
        // Merkez: artı ve halka
        let ring = NSBezierPath(ovalIn: NSRect(x: c.x - 9, y: c.y - 9, width: 18, height: 18))
        NSColor.black.withAlphaComponent(0.45).setFill()
        ring.fill()
        accent.setStroke()
        ring.lineWidth = 2
        ring.stroke()
        NSColor.white.setFill()
        NSRect(x: c.x - 5, y: c.y - 0.75, width: 10, height: 1.5).fill()
        NSRect(x: c.x - 0.75, y: c.y - 5, width: 1.5, height: 10).fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    override func resetCursorRects() {
        if target != nil { addCursorRect(canvas, cursor: .openHand) }
    }

    override func mouseDown(with event: NSEvent) {
        guard let t = target else { return }
        dragStart = (convert(event.locationInWindow, from: nil), t.center)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let s = dragStart else { return }
        let pt = convert(event.locationInWindow, from: nil)
        let r = canvas
        var c = CGPoint(x: s.center.x + (pt.x - s.pt.x) / max(1, r.width), y: s.center.y - (pt.y - s.pt.y) / max(1, r.height))
        // Ortaya yapış (yatay / dikey)
        if abs(c.x - 0.5) * r.width < 6 { c.x = 0.5 }
        if abs(c.y - 0.5) * r.height < 6 { c.y = 0.5 }
        dragCenter = c
        NSCursor.closedHand.set()
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        defer { dragStart = nil; dragCenter = nil; needsDisplay = true }
        guard let t = target, let c = dragCenter, c != t.center else { return }
        onMove(t.id, c)
    }

    /// Deneme düzeneği: sürüklemeyi göster
    func showDrag(_ c: CGPoint?) { dragCenter = c; needsDisplay = true }
}
