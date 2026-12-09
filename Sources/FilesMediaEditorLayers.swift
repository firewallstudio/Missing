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

    enum KeyRoute: Equatable { case field, endEditing, cancelField, shortcut }

    /// Tuş kime: metin alanı gerçekten düzenleniyorsa yazıya; o sırada Esc ve (tek satırlık alanda) Return yazımı
    /// bitirir; alan yoksa kısayol. `lookFieldOpen`: görünüş denetçisinin değer kutusu açık; Esc onu kaydetmeden
    /// kapatır (`FilesBrollLookInspector.cancelEditing`) ve başka bir şey yapmaz
    nonisolated static func keyRoute(responder: NSResponder?, keyCode: UInt16, mods: NSEvent.ModifierFlags,
                                     lookFieldOpen: Bool = false) -> KeyRoute {
        MainActor.assumeIsolated {
            let plain = mods.intersection([.command, .option, .control, .shift]).isEmpty
            if let tv = responder as? NSTextView, tv.hasMarkedText() { return .field }
            if plain, keyCode == 53, lookFieldOpen { return .cancelField }
            // Odaktaki alan (denetçi, efekt arama, yazı alanları): düzenleyici kısayolları çalışmaz
            if responder is NSTextField { return plain && keyCode == 53 ? .endEditing : .field }
            guard let text = responder as? NSText else { return .shortcut }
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
        // Ana izde seçili parça (video ya da görsel), oynatma başı onun üstündeyse: taşı / büyüt
        if isBroll, !state.isPlaying, let p = state.project, let id = state.selectedID,
           let i = p.segments.firstIndex(where: { $0.id == id }), let clip = p.segments[i].clip {
            var t: FilesMediaStageOverlay.Target?
            if p.spans.indices.contains(i) {
                let s = p.spans[i]
                if currentTime >= s.start, currentTime < s.start + s.duration { t = Self.stageTarget(id, clip.transform) }
            }
            if o.target != t { o.target = t }
            return
        }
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
            t = Self.titleTarget(it.id, title, it.transform, canvas: p.renderSize)
        case .media(let m):
            guard m.hasVideo || m.isStill else { if o.target != nil { o.target = nil }; return }
            t = Self.stageTarget(it.id, it.transform)
        }
        if o.target != t { o.target = t }
    }

    /// Yazının kutusu (tuvalde, y yukarı, tuvalle kesişen); boşsa nil
    static func titleBox(_ title: BrollTitle, canvas: CGSize) -> CGRect? {
        guard canvas.width >= 1, canvas.height >= 1 else { return nil }
        let b = BrollTitleRenderer.designBounds(title, canvas: canvas).intersection(CGRect(origin: .zero, size: canvas))
        return b.isNull || b.isEmpty ? nil : b
    }

    /// Yazının sahnedeki çerçevesi: kutunun ortası + dönüşümün konumu; boyu kutu × büyütme × en / boy; kutunun
    /// ortası çevresinde döner (çizimle aynı). Gövdeyi sürüklemek `title.center`ı taşır, köşe büyütür
    static func titleTarget(_ id: UUID, _ title: BrollTitle, _ tr: BrollTransform, canvas: CGSize) -> FilesMediaStageOverlay.Target {
        guard let b = titleBox(title, canvas: canvas) else {
            return .init(id: id, center: BrollTitleRenderer.effectiveCenter(title, canvas: canvas), scale: nil)
        }
        let c = CGPoint(x: b.midX / canvas.width + tr.position.x, y: b.midY / canvas.height - tr.position.y)
        return .init(id: id, center: c, scale: tr.zoom, sx: tr.zoomX * Double(b.width / canvas.width),
                     sy: tr.zoomY * Double(b.height / canvas.height), rotation: tr.rotation, live: false)
    }

    /// Görsel / video / ana parça: çerçeve dönüşümden (merkez y yukarı, büyütme, en / boy, dönüş); sürüklerken canlı
    static func stageTarget(_ id: UUID, _ tr: BrollTransform) -> FilesMediaStageOverlay.Target {
        .init(id: id, center: CGPoint(x: 0.5 + tr.position.x, y: 0.5 - tr.position.y), scale: tr.zoom,
              sx: tr.zoomX, sy: tr.zoomY, rotation: tr.rotation, live: true)
    }

    /// Sahnede sürüklenip bırakıldı: yeni merkez (normalleştirilmiş, y yukarı), tek geri alma adımı
    func moveOnStage(_ id: UUID, to center: CGPoint) {
        guard let p = state.project, let (_, it) = p.item(id) else { return }
        switch it.content {
        case .title(let old):
            // `center`: çerçevenin yeni ortası. Yazının dayanağı aynı kadar kayar (konum ofseti üstünde kalır).
            // Model çizilenle aynı olsun: sürüklenen değerin gerçekten kullanılan merkezi kaydedilir; görünen bir
            // şey değişmediyse geri alma adımı yazılmaz
            let frame = Self.titleTarget(id, old, it.transform, canvas: p.renderSize).center
            let anchor = BrollTitleRenderer.effectiveCenter(old, canvas: p.renderSize)
            var t = old
            t.center = CGPoint(x: max(0, min(1, anchor.x + center.x - frame.x)), y: max(0, min(1, anchor.y + center.y - frame.y)))
            let eff = BrollTitleRenderer.effectiveCenter(t, canvas: p.renderSize)
            let was = BrollTitleRenderer.effectiveCenter(old, canvas: p.renderSize)
            guard abs(eff.x - was.x) > 1e-6 || abs(eff.y - was.y) > 1e-6 else { updateStageTarget(); return }
            t.center = eff
            p.updateTitle(id, t)
        case .media:
            guard var pl = p.itemLayout(id) else { return }
            pl.center = center
            p.setItemLayout(id, pl)
        }
    }

    /// Denetçiden: aynı ayarın art arda değişiklikleri (yazı yazmak, kaydırıcı) tek adım; başka ayara geçmek yeni adım
    func editTitle(_ id: UUID, _ t: BrollTitle) {
        guard let p = state.project, let old = p.item(id)?.item.title, old != t else { return }
        let field: String
        // Denetçi alanın adını önceden bildirdiyse o (ton rengi, logo, büyük harf ayrı adımlar); yoksa farktan
        if let f = titleEditField, f.id == id { field = f.name }
        else if old.preset != t.preset { field = "preset" }
        else if old.texts != t.texts { field = "text" }
        else if old.font != t.font { field = "font" }
        else if old.size != t.size { field = "size" }
        else if old.tracking != t.tracking { field = "tracking" }
        else if old.color != t.color { field = "color" }
        else if old.accent != t.accent { field = "accent" }
        else if old.center != t.center { field = "center" }
        else if old.tone != t.tone { field = "color.tone" }
        else if old.logo != t.logo { field = "logo" }
        else if old.uppercase != t.uppercase { field = "uppercase" }
        else { field = "other" }
        let key = "title:\(id):\(field)"
        titleRunKey = key
        p.coalescing(key) { p.updateTitle(id, t) }
    }

    /// Yazı denetçisinin düzenleme olayları: başlarken alanın adı (sonraki `editTitle` onu kullanır), bitince dizi
    /// kapanır (bir sonraki değişiklik yeni geri alma adımı)
    func titleEdit(_ id: UUID, _ ev: BrollTitleEdit) {
        if !ev.ended {
            titleEditField = (id, ev.key.name)
            return
        }
        let key = "title:\(id):\(ev.key.name)"
        if titleRunKey == key {
            state.project?.endCoalescing()
            titleRunKey = nil
        }
        if let f = titleEditField, f.id == id, f.name == ev.key.name { titleEditField = nil }
    }

    func editPlacement(_ id: UUID, _ pl: BrollItemLayout) {
        guard let p = state.project, let old = p.itemLayout(id), old != pl else { return }
        let field: String
        if old.scale != pl.scale && old.center == pl.center { field = "scale" }
        else if old.center != pl.center && old.scale == pl.scale { field = "center" }
        else if old.opacity != pl.opacity { field = "opacity" }
        else if old.fadeIn != pl.fadeIn { field = "fadeIn" }
        else if old.fadeOut != pl.fadeOut { field = "fadeOut" }
        else { field = "reset" }
        p.coalescing("place:\(id):\(field)") { p.setItemLayout(id, pl) }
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

/// Oynatıcının üstünde: kaydırma sırasında kaynağın yeni ilk karesi; seçili yazı, görsel, video ya da ana parça için
/// taşıma çerçevesi (döndürülmüş kutu ve köşe tutamaçları: köşeden sürüklemek büyütür). Gösterecek bir şey yokken
/// tıkları geçirir (ses sahnesinde dalga biçimine tıklanabilsin). Efekt kitaplığından sürüklenen efekt sahneye
/// bırakılınca seçime eklenir.
@MainActor final class FilesMediaStageOverlay: NSView {
    struct Target: Equatable {
        let id: UUID
        /// Normalleştirilmiş, y yukarı
        var center: CGPoint
        /// Görsel / videoda büyütme (çerçeve tuvalin bu kadarı); yazıda nil (artı işareti)
        var scale: Double?
        /// Görsel / video: en ve boy çarpanı, dönüş (derece, saat yönü)
        var sx = 1.0, sy = 1.0, rotation = 0.0
        /// Sürüklerken model canlı değişir (görsel, video, ana parça); yazıda bırakınca bir kez
        var live = false
    }

    enum DragMode: String { case move, zoom }

    weak var stage: FilesMediaStageView?
    var preview: (image: CGImage, fill: Bool)? { didSet { needsDisplay = true } }
    var target: Target? { didSet { if dragStart == nil || target?.live == true { needsDisplay = true }; window?.invalidateCursorRects(for: self) } }
    var onMove: (UUID, CGPoint) -> Void = { _, _ in }
    /// Canlı sürükleme: (kimlik, merkez, büyütme, kip); bırakınca `onLiveEnd`
    var onLive: (UUID, CGPoint, Double, DragMode) -> Void = { _, _, _, _ in }
    var onLiveEnd: (UUID) -> Void = { _ in }
    /// Efekt bırakma: alacak öğe (nil: kabul edilmez), bırak, vurgulanan değişti (zaman çizelgesi de gösterir).
    /// Sürükleme sahne görünümüne kayıtlıdır (bu katman çerçevesiz hitTest'te yoktur) ve buraya iletilir
    var effectTarget: () -> UUID? = { nil }
    var onDropEffect: (BrollEffectKind, UUID) -> Bool = { _, _ in false }
    var onEffectHover: (UUID?) -> Void = { _ in }
    func canDropEffect() -> Bool { effectTarget() != nil }
    /// Sürüklenirken gösterilen merkez / büyütme
    private(set) var dragCenter: CGPoint?
    private(set) var dragZoom: Double?
    private var dragStart: (pt: NSPoint, center: CGPoint, zoom: Double, mode: DragMode, moved: Bool)?
    /// Efekt sahnenin üstünde sürükleniyor
    private(set) var effectHoverID: UUID?
    var effectHover: Bool { effectHoverID != nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    private var canvas: NSRect { stage?.videoRect ?? bounds }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let t = target, let sv = superview else { return nil }
        let p = convert(point, from: sv)
        if canvas.contains(p) { return self }
        return t.scale != nil && handleIndex(at: p) != nil ? self : nil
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

    /// Çerçevenin dört köşesi (görünüm noktası; sol üst, sağ üst, sağ alt, sol alt), dönüş saat yönünde
    func corners(_ t: Target, center c: CGPoint? = nil, zoom z: Double? = nil) -> [NSPoint] {
        let r = canvas
        let s = CGFloat(z ?? t.scale ?? 1)
        let w = r.width * s * CGFloat(t.sx), h = r.height * s * CGFloat(t.sy)
        let o = point(for: c ?? t.center)
        let a = CGFloat(t.rotation) * .pi / 180
        let ca = cos(a), sa = sin(a)
        return [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)].map { x, y in
            NSPoint(x: o.x + x * ca - y * sa, y: o.y + x * sa + y * ca)
        }
    }

    static let handleSize: CGFloat = 9

    /// Tıklanan köşe tutamacı
    func handleIndex(at p: NSPoint) -> Int? {
        guard let t = target, t.scale != nil else { return nil }
        let cs = corners(t, center: dragCenter, zoom: dragZoom)
        return cs.indices.first { hypot(cs[$0].x - p.x, cs[$0].y - p.y) <= Self.handleSize }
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
        let accent = stage?.palette.nsAccent ?? .systemRed
        if let hid = effectHoverID {
            // Alacak olan: çerçevelenmiş öğeyse çerçevesi, değilse (ana parça) bütün resim
            let path: NSBezierPath
            if let t = target, t.id == hid, t.scale != nil {
                let cs = corners(t)
                path = NSBezierPath()
                path.move(to: cs[0])
                for k in 1..<4 { path.line(to: cs[k]) }
                path.close()
            } else {
                path = NSBezierPath(rect: r.insetBy(dx: 2, dy: 2))
            }
            accent.withAlphaComponent(0.12).setFill()
            path.fill()
            accent.setStroke()
            path.lineWidth = 3
            path.stroke()
        }
        guard let t = target, preview == nil else { return }
        let c = point(for: dragCenter ?? t.center)
        if t.scale != nil {
            let cs = corners(t, center: dragCenter, zoom: dragZoom)
            let path = NSBezierPath()
            path.move(to: cs[0])
            for k in 1..<4 { path.line(to: cs[k]) }
            path.close()
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: bounds).addClip()
            NSColor.black.withAlphaComponent(0.5).setStroke()
            path.lineWidth = 3
            path.stroke()
            accent.setStroke()
            path.lineWidth = 1.5
            path.setLineDash([6, 4], count: 2, phase: 0)
            path.stroke()
            for k in cs {
                let h = NSBezierPath(rect: NSRect(x: k.x - 4, y: k.y - 4, width: 8, height: 8))
                NSColor.white.setFill()
                h.fill()
                accent.setStroke()
                h.lineWidth = 1.5
                h.stroke()
            }
            NSGraphicsContext.restoreGraphicsState()
        }
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: r).addClip()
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
        guard let t = target else { return }
        addCursorRect(canvas, cursor: .openHand)
        if t.scale != nil {
            for k in corners(t) {
                addCursorRect(NSRect(x: k.x - Self.handleSize, y: k.y - Self.handleSize, width: Self.handleSize * 2,
                                     height: Self.handleSize * 2), cursor: .crosshair)
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard let t = target else { return }
        let pt = convert(event.locationInWindow, from: nil)
        let mode: DragMode = handleIndex(at: pt) != nil ? .zoom : .move
        dragStart = (pt, t.center, t.scale ?? 1, mode, false)
    }

    override func mouseDragged(with event: NSEvent) {
        drag(to: convert(event.locationInWindow, from: nil))
    }

    /// Sürükle (deneme düzeneği de çağırır)
    func drag(to pt: NSPoint) {
        guard var s = dragStart, let t = target else { return }
        let r = canvas
        s.moved = true
        dragStart = s
        switch s.mode {
        case .move:
            var c = CGPoint(x: s.center.x + (pt.x - s.pt.x) / max(1, r.width), y: s.center.y - (pt.y - s.pt.y) / max(1, r.height))
            // Ortaya yapış (yatay / dikey)
            if abs(c.x - 0.5) * r.width < 6 { c.x = 0.5 }
            if abs(c.y - 0.5) * r.height < 6 { c.y = 0.5 }
            dragCenter = c
            NSCursor.closedHand.set()
            if t.live { onLive(t.id, c, s.zoom, .move) }
        case .zoom:
            // Merkeze uzaklığın oranı; %100'e yapış
            let o = point(for: s.center)
            let d0 = max(4, hypot(s.pt.x - o.x, s.pt.y - o.y))
            var z = max(0.1, min(5, s.zoom * Double(hypot(pt.x - o.x, pt.y - o.y) / d0)))
            if abs(z - 1) < 0.03 { z = 1 }
            dragZoom = z
            onLive(t.id, s.center, z, .zoom)
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        endDrag()
    }

    /// Bırak (deneme düzeneği de çağırır)
    func endDrag() {
        defer { dragStart = nil; dragCenter = nil; dragZoom = nil; needsDisplay = true }
        guard let t = target, let s = dragStart, s.moved else { return }
        if t.live || s.mode == .zoom { onLiveEnd(t.id); return }
        guard let c = dragCenter, c != t.center else { return }
        onMove(t.id, c)
    }

    /// Deneme düzeneği: sürüklemeyi başlat
    func beginDrag(at pt: NSPoint) {
        guard let t = target else { return }
        dragStart = (pt, t.center, t.scale ?? 1, handleIndex(at: pt) != nil ? .zoom : .move, false)
    }

    /// Deneme düzeneği: sürüklemeyi göster
    func showDrag(_ c: CGPoint?) { dragCenter = c; needsDisplay = true }

    // MARK: Efekt bırakma

    static func effectKind(_ pb: NSPasteboard) -> BrollEffectKind? {
        pb.string(forType: FilesBrollEffectsLibrary.dragType).flatMap { BrollEffectKind(rawValue: $0) }
    }

    /// Sahne görünümünden iletilen sürükleme
    func effectDragUpdated(_ pb: NSPasteboard) -> NSDragOperation {
        effectHovered(Self.effectKind(pb) != nil) ? .copy : []
    }

    func effectDragExited() { effectHovered(false) }

    func performEffectDrop(_ pb: NSPasteboard) -> Bool {
        guard let k = Self.effectKind(pb) else { effectHovered(false); return false }
        return dropEffect(k)
    }

    /// Bırak: vurgulanan (yoksa şimdi seçilen) öğeye. Deneme düzeneği de çağırır
    @discardableResult
    func dropEffect(_ k: BrollEffectKind) -> Bool {
        let id = effectHoverID ?? effectTarget()
        effectHovered(false)
        guard let id else { return false }
        return onDropEffect(k, id)
    }

    /// Bırakma vurgusu (deneme düzeneği de çağırır): true ise alacak öğe seçilip vurgulanır. Döner: kabul edilir mi
    @discardableResult
    func effectHovered(_ on: Bool) -> Bool {
        let id = on ? effectTarget() : nil
        if effectHoverID != id { effectHoverID = id; needsDisplay = true; onEffectHover(id) }
        return id != nil
    }
}

// MARK: - Görünüş (dönüşüm, efektler), efekt kitaplığı

extension FilesMediaEditorController {
    /// Görünüşü değişebilen öğe: ana izdeki parça (video ya da görsel) ya da görüntü katmanındaki öğe (yazı dahil)
    func isLookTarget(_ id: UUID) -> Bool {
        guard isBroll, let p = state.project else { return false }
        if p.segments.contains(where: { $0.id == id && $0.clip != nil }) { return true }
        return p.item(id)?.track.kind == .video
    }

    /// Seçili ve görünüşü değişebilen
    var lookTarget: UUID? { state.selectedID.flatMap { isLookTarget($0) ? $0 : nil } }

    func lookTransform(_ id: UUID) -> BrollTransform? {
        guard let p = state.project else { return nil }
        return p.clipTransform(id) ?? p.item(id)?.item.transform
    }

    func lookEffects(_ id: UUID) -> [BrollEffect]? {
        guard let p = state.project else { return nil }
        return p.clipEffects(id) ?? p.item(id)?.item.effects
    }

    private func isClip(_ id: UUID) -> Bool { state.project?.segments.contains { $0.id == id } ?? false }

    private func setLook(_ id: UUID, _ t: BrollTransform) {
        guard let p = state.project else { return }
        if isClip(id) { p.setTransform(clip: id, t) } else { p.setTransform(item: id, t) }
    }

    private func setLook(_ id: UUID, _ e: [BrollEffect]) {
        guard let p = state.project else { return }
        if isClip(id) { p.setEffects(clip: id, e) } else { p.setEffects(item: id, e) }
    }

    /// Denetçiden: aynı ayarın art arda değişiklikleri tek geri alma adımı (anahtar: denetimin `field`'ı)
    func editLook(_ id: UUID, transform t: BrollTransform, field: String) {
        guard let p = state.project, isLookTarget(id), let old = lookTransform(id), old != t else { return }
        // Kırpma sürüklenirken ana izin küçük resimleri her adımda değil, bırakınca yenilenir
        if field.hasPrefix("crop") { timeline.document.deferLookThumbsWhileEditing() }
        p.coalescing("look:\(id):\(field)") { setLook(id, t) }
    }

    func editEffects(_ id: UUID, _ e: [BrollEffect], field: String) {
        guard let p = state.project, isLookTarget(id), let old = lookEffects(id), old != e else { return }
        p.coalescing("fx:\(id):\(field)") { setLook(id, e) }
    }

    /// Kaydırıcı bırakıldı
    func lookEditEnded() {
        state.project?.endCoalescing()
        timeline.document.endLookThumbsDeferral()
    }

    /// Efekti ekle (kitaplıktan tıklama ya da sürükle-bırak); `id` yoksa seçime. Tek geri alma adımı
    @discardableResult
    func addEffect(_ k: BrollEffectKind, to id: UUID? = nil) -> Bool {
        guard let p = state.project, let target = id ?? lookTarget, isLookTarget(target), let e = lookEffects(target),
              p.canAddEffect(to: target) else {
            FilesMediaEditor.beep()
            return false
        }
        p.endCoalescing()
        setLook(target, e + [BrollEffect(k)])
        if id != nil, state.selectedID != target { select(target) }
        return true
    }

    /// Bütün efektleri kaldır (tek geri alma adımı)
    func removeAllEffects(_ id: UUID) {
        guard let p = state.project, let e = lookEffects(id), !e.isEmpty else { return }
        p.endCoalescing()
        setLook(id, [])
    }

    /// Kitaplığın önizleme resmi: seçili parçanın / öğenin kaynağından bir kare (yazıda ve seçim yokken nil)
    /// Sahneye bırakılan efekti alacak öğe: çerçevelenmiş öğe; yoksa seçili parça / öğe; yoksa oynatma başının
    /// altındaki ana parça. Efekt sınırına varmışsa nil (kabul edilmez, vurgulanmaz)
    func stageEffectTarget() -> UUID? {
        guard let p = state.project, p.isBroll, state.overlay == nil else { return nil }
        var id: UUID?
        if let t = stage.overlay.target?.id, isLookTarget(t) { id = t }
        else if let s = lookTarget { id = s }
        else if let (i, _) = p.locate(playhead), p.segments[i].clip != nil, isLookTarget(p.segments[i].id) { id = p.segments[i].id }
        guard let id, p.canAddEffect(to: id) else { return nil }
        return id
    }

    /// Kitaplıktaki "Ekle": seçili hedef var ve sınıra varmamış
    var canAddEffectToSelection: Bool {
        guard let id = lookTarget, let p = state.project else { return false }
        return p.canAddEffect(to: id)
    }

    /// Ekle düğmesinin ipucu: hedef sınıra vardıysa "En fazla 6 efekt"
    var effectAddHint: String? {
        guard let id = lookTarget, let p = state.project, !p.canAddEffect(to: id) else { return nil }
        return Self.effectCapHint
    }

    static var effectCapHint: String { L("En fazla %d efekt", BrollEffects.maxPerTarget) }

    func effectSample() async -> CGImage? {
        guard let p = state.project, let id = lookTarget else { return nil }
        if let seg = p.segments.first(where: { $0.id == id }) {
            let still = seg.clip?.isStill ?? false
            let t = still ? .zero : seg.range.start + CMTime(seconds: min(0.5, seg.range.duration.seconds / 2), preferredTimescale: 6000)
            return await p.sourceThumbnail(seg.source, at: t, maxHeight: 180)
        }
        guard let m = p.item(id)?.item.media, m.hasVideo || m.isStill else { return nil }
        return await p.sourceThumbnail(m.source, at: m.isStill ? .zero : m.offset, maxHeight: 180)
    }

    // MARK: Sahnede canlı taşıma / büyütme

    func wireStageLook() {
        let o = stage.overlay
        o.onLive = { [weak self] id, c, z, mode in self?.stageLive(id, center: c, zoom: z, mode: mode) }
        o.onLiveEnd = { [weak self] id in self?.stageLiveEnded(id) }
        o.effectTarget = { [weak self] in self?.stageEffectTarget() }
        o.onDropEffect = { [weak self] k, id in self?.addEffect(k, to: id) ?? false }
        o.onEffectHover = { [weak self] id in
            guard let d = self?.timeline.document, d.effectDropID != id else { return }
            d.effectDropID = id
            d.setNeedsDisplay(d.visibleRect)
        }
    }

    /// Sürüklerken: model değişir (yalnız görünüş: oynatıcı yeniden kurulmaz), bütün sürükleme tek geri alma adımı
    func stageLive(_ id: UUID, center: CGPoint, zoom: Double, mode: FilesMediaStageOverlay.DragMode) {
        guard let p = state.project, isLookTarget(id), let old = lookTransform(id) else { return }
        var t = old
        if mode == .move { t.position = CGPoint(x: center.x - 0.5, y: 0.5 - center.y) }
        t.zoom = zoom
        guard t != old else { return }
        p.coalescing("stage:\(id):\(mode.rawValue)") { setLook(id, t) }
    }

    func stageLiveEnded(_ id: UUID) {
        state.project?.endCoalescing()
        updateStageTarget()
    }

    /// Paketteki efekt sesini oynatma başına, bir ses satırına koy
    func addSoundEffect(_ k: BrollSFXKind) {
        guard state.project?.isBroll == true, state.overlay == nil, let url = BrollSFX.bundledURL(k) else {
            FilesMediaEditor.beep()
            return
        }
        addToLayer([url], kind: .audio, track: nil, newTrack: false, at: currentTime)
    }

    // MARK: Satırlar

    /// Boş satır ekle (görüntü en üste, ses en alta), tek geri alma adımı
    @discardableResult
    func addRow(_ kind: BrollTrackKind) -> UUID? {
        guard let p = state.project, p.isBroll else { return nil }
        p.endCoalescing()
        return p.addTrack(kind: kind)
    }

    /// Satırı ekranda bir yukarı (-1) ya da aşağı (+1) taşı (kendi türünün içinde)
    func moveRow(_ id: UUID, by delta: Int) {
        guard let p = state.project, let t = p.track(id) else { return }
        let same = t.kind == .video ? p.videoTracks : p.audioTracks
        guard let i = same.firstIndex(where: { $0.id == id }) else { return }
        // Görüntü satırları ekranda ters sırada (0 = ana izin hemen üstü)
        let to = t.kind == .video ? i - delta : i + delta
        guard same.indices.contains(to) else { return }
        p.endCoalescing()
        p.moveTrack(id, to: to)
    }

    func canMoveRow(_ id: UUID, by delta: Int) -> Bool {
        guard let p = state.project, let t = p.track(id) else { return false }
        let same = t.kind == .video ? p.videoTracks : p.audioTracks
        guard let i = same.firstIndex(where: { $0.id == id }) else { return false }
        return same.indices.contains(t.kind == .video ? i - delta : i + delta)
    }

    func deleteRow(_ id: UUID) {
        guard let p = state.project else { return }
        p.endCoalescing()
        if let sel = state.selectedID, p.track(id)?.items.contains(where: { $0.id == sel }) == true { select(nil) }
        p.removeTrack(id)
    }
}

// MARK: - Düzen tercihleri (efekt kitaplığı, zaman çizelgesinin yüksekliği)

/// Bütün düzenleyici pencereleri için: efekt kitaplığı açık mı (oturum boyunca), zaman çizelgesinin sürüklenerek
/// verilen yüksekliği (kalıcı; B-roll ve sıradan düzenleyici ayrı; yoksa otomatik)
@MainActor final class FilesMediaEditorPrefs: ObservableObject {
    static let shared = FilesMediaEditorPrefs()
    /// Tek anahtar: ["broll": yükseklik, "plain": yükseklik]
    static let timelineHeightKey = "MediaEditorTimelineHeight"

    @Published var effectsOpen = false
    @Published private(set) var timelineHeights: [String: Double] = [:]
    private(set) var defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        timelineHeights = Self.read(defaults)
    }

    /// Deneme düzeneği: başka bir depo kullan (okur)
    func use(_ d: UserDefaults) {
        defaults = d
        timelineHeights = Self.read(d)
    }

    private static func read(_ d: UserDefaults) -> [String: Double] {
        // 0 (ya da geçersiz, saçma büyük, yanlış türde değer): otomatik
        (d.dictionary(forKey: timelineHeightKey) ?? [:]).compactMapValues { ($0 as? NSNumber)?.doubleValue }
            .filter { $0.value.isFinite && $0.value > 0 && $0.value <= 10_000 }
    }

    private static func key(_ broll: Bool) -> String { broll ? "broll" : "plain" }

    func timelineHeight(broll: Bool) -> CGFloat? { timelineHeights[Self.key(broll)].map { CGFloat($0) } }

    /// nil: otomatik. `persist` false iken yalnız bu oturumda (sürüklerken)
    func setTimelineHeight(_ h: CGFloat?, broll: Bool, persist: Bool = true) {
        var d = timelineHeights
        d[Self.key(broll)] = h.map { Double($0.rounded()) }
        if d != timelineHeights { timelineHeights = d }
        guard persist else { return }
        // Otomatik, anahtar silinerek değil 0 yazılarak saklanır: Missing Video'da silinen anahtar Missing'in eski değerine düşerdi
        var stored = d
        for k in [Self.key(false), Self.key(true)] where stored[k] == nil { stored[k] = 0 }
        defaults.set(stored, forKey: Self.timelineHeightKey)
    }
}

extension FilesMediaEditorLayout {
    /// Sahne en az bu kadar kalır (ayraç sürüklenirken)
    static let stageMinHeight: CGFloat = 150

    /// Zaman çizelgesinin en azı: cetvel ve ana iz (B-roll), sıradan düzenleyicide cetvel ve parça şeridi
    static func timelineMin(broll: Bool) -> CGFloat {
        typealias M = FilesMediaTimelineView.RowMetrics
        return broll ? FilesMediaTimelineView.rulerH + M.top + M.main + M.bottom : 100
    }

    /// `avail`: sahne ile zaman çizelgesinin paylaştığı yükseklik
    static func clampTimeline(_ h: CGFloat, avail: CGFloat, broll: Bool) -> CGFloat {
        let lo = timelineMin(broll: broll)
        let hi = max(lo, avail - stageMinHeight)
        return max(lo, min(hi, h.isFinite ? h : lo)).rounded()
    }
}

/// Sahne ile alt bölüm arasındaki ayraç: 1 pt çizgi, üstünde 9 pt'lik tutma alanı (yerleşimi değiştirmez).
/// Yukarı sürüklemek zaman çizelgesini uzatır; çift tık otomatik yüksekliğe döndürür
struct FilesMediaSplitter: View {
    let current: CGFloat
    let avail: CGFloat
    let broll: Bool
    @ObservedObject var prefs: FilesMediaEditorPrefs
    @Environment(\.filesPalette) private var p

    var body: some View {
        Rectangle().fill(p.divider).frame(height: 1)
            .overlay {
                FilesMediaSplitHandleRepresentable(accent: p.nsAccent, onBegin: { current }, onDrag: { base, dy in
                    prefs.setTimelineHeight(FilesMediaEditorLayout.clampTimeline(base + dy, avail: avail, broll: broll),
                                            broll: broll, persist: false)
                }, onEnd: {
                    prefs.setTimelineHeight(prefs.timelineHeight(broll: broll), broll: broll)
                }, onReset: {
                    prefs.setTimelineHeight(nil, broll: broll)
                })
                .frame(height: FilesMediaSplitHandle.grabHeight)
                .help(L("Sürükle: zaman çizelgesinin yüksekliği. Çift tık: otomatik"))
            }
            .zIndex(1)
    }
}

struct FilesMediaSplitHandleRepresentable: NSViewRepresentable {
    let accent: NSColor
    let onBegin: () -> CGFloat
    let onDrag: (CGFloat, CGFloat) -> Void
    let onEnd: () -> Void
    let onReset: () -> Void

    func makeNSView(context: Context) -> FilesMediaSplitHandle { update(FilesMediaSplitHandle()) }
    func updateNSView(_ v: FilesMediaSplitHandle, context: Context) { _ = update(v) }

    private func update(_ v: FilesMediaSplitHandle) -> FilesMediaSplitHandle {
        v.accent = accent
        v.onBegin = onBegin
        v.onDrag = onDrag
        v.onEnd = onEnd
        v.onReset = onReset
        return v
    }
}

@MainActor final class FilesMediaSplitHandle: NSView {
    static let grabHeight: CGFloat = 9
    var accent: NSColor = .controlAccentColor
    /// Sürüklemenin başındaki yükseklik
    var onBegin: () -> CGFloat = { 0 }
    /// (baştaki yükseklik, yukarı doğru yol)
    var onDrag: (CGFloat, CGFloat) -> Void = { _, _ in }
    var onEnd: () -> Void = {}
    var onReset: () -> Void = {}
    private var start: (y: CGFloat, base: CGFloat)?
    private(set) var hover = false
    private var tracking: NSTrackingArea?

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .resizeUpDown) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(t)
        tracking = t
    }

    override func mouseEntered(with event: NSEvent) { hover = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hover = false; needsDisplay = true }

    /// Deneme düzeneği: üzerine gelinmiş gibi göster
    func showHover(_ on: Bool) { hover = on; needsDisplay = true }

    /// Üzerine gelince ya da sürüklerken ortada küçük tutamaç
    override func draw(_ dirtyRect: NSRect) {
        guard hover || start != nil else { return }
        accent.withAlphaComponent(start != nil ? 0.9 : 0.6).setFill()
        NSBezierPath(roundedRect: NSRect(x: bounds.midX - 18, y: bounds.midY - 1.5, width: 36, height: 3),
                     xRadius: 1.5, yRadius: 1.5).fill()
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { start = nil; onReset(); needsDisplay = true; return }
        begin(windowY: event.locationInWindow.y)
    }

    override func mouseDragged(with event: NSEvent) { drag(windowY: event.locationInWindow.y) }

    override func mouseUp(with event: NSEvent) { end() }

    /// Deneme düzeneği de çağırır (pencere koordinatı, y yukarı)
    func begin(windowY: CGFloat) {
        start = (windowY, onBegin())
        needsDisplay = true
    }

    func drag(windowY: CGFloat) {
        guard let s = start else { return }
        onDrag(s.base, windowY - s.y)
    }

    func end() {
        guard start != nil else { return }
        start = nil
        needsDisplay = true
        onEnd()
    }
}
