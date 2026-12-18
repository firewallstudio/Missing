import AppKit
import AVFoundation
import AVKit
import Quartz
import WebKit

// MARK: - Mini pencere (önizlemeden "hep üstte" ayrı pencere)
//
// Önizlemedeki düğme gösterilen öğeyi küçük, boyutlandırılabilir, her zaman üstte kalan bir pencereye taşır
// (resim, video, PDF, belge… hepsi). Missing arkadayken ve tam ekran uygulamaların üstünde de görünür; başka
// uygulamaya geçince arkaya düşmez. Video kaldığı yerden oynamayı sürdürür. İlk açılışta ekranın sağ altına,
// birden çoksa üst üste binmeden yerleşir. Üzerine gelince kapat ve "… ile Aç" düğmeleri belirir; Esc kapatır.

@MainActor enum FilesMiniWindows {
    private(set) static var open: [FilesMiniWindow] = []

    private static var gestureMonitor: Any?

    static func open(_ info: FilesPreviewInfo, player: AVPlayer?, from frame: NSRect?, screen: NSScreen?) {
        let w = FilesMiniWindow(info: info, player: player, screen: screen ?? NSScreen.main, index: open.count)
        open.append(w)
        w.show(from: frame)
        if gestureMonitor == nil {
            // Kıstırma işaretçinin altındaki pencereye değil anahtar pencereye gidebiliyor: altındaki mini pencereye yönlendir
            gestureMonitor = NSEvent.addLocalMonitorForEvents(matching: [.magnify, .smartMagnify]) { e in
                MainActor.assumeIsolated {
                    let mouse = NSEvent.mouseLocation
                    guard let w = open.last(where: { $0.panel.isVisible && $0.panel.frame.contains(mouse) }),
                          e.window !== w.panel else { return e }
                    return w.route(e) ? nil : e
                }
            }
        }
    }

    static func closed(_ w: FilesMiniWindow) {
        open.removeAll { $0 === w }
        if open.isEmpty, let m = gestureMonitor {
            NSEvent.removeMonitor(m)
            gestureMonitor = nil
        }
    }
}

/// Mini pencerenin paneli: tıkla anahtar olabilir (Esc, Space), ama Missing'i öne getirmez
final class FilesMiniPanel: NSPanel {
    var magnifyContent: (NSEvent) -> Bool = { _ in false }
    var onKey: (NSEvent) -> Bool = { _ in false }
    /// Bu tıklama pencereyi taşısın mı (üst şerit, resim, videonun denetim dışı alanı)
    var dragZone: (NSEvent) -> Bool = { _ in false }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .magnify || event.type == .smartMagnify, magnifyContent(event) { return }
        if event.type == .keyDown, onKey(event) { return }
        if event.type == .leftMouseDown, event.clickCount == 1, dragZone(event) {
            makeKey()   // Esc / Space bu pencereye gelsin
            performDrag(with: event)
            return
        }
        super.sendEvent(event)
    }

    override func cancelOperation(_ sender: Any?) { performClose(sender) }
}

/// Üst şerit: pencereyi sürüklemeye yarar; kaydırma altındaki içeriğe geçer (belge şeridin altında da kayar)
final class FilesMiniStrip: NSView {
    override func scrollWheel(with event: NSEvent) {
        guard let root = superview else { return }
        let p = root.convert(event.locationInWindow, from: nil)
        for v in root.subviews.reversed() where v !== self && !v.isHidden {
            if let hit = v.hitTest(p) { hit.scrollWheel(with: event); return }
        }
    }
}

/// Üzerine gelince kapat düğmesi ve üst şerit görünür
final class FilesMiniRootView: NSView {
    var onHover: (Bool) -> Void = { _ in }
    private var area: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let a = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(a)
        area = a
    }

    override func mouseEntered(with event: NSEvent) { onHover(true) }
    override func mouseExited(with event: NSEvent) { onHover(false) }
}

@MainActor final class FilesMiniWindow: NSObject, NSWindowDelegate {
    let info: FilesPreviewInfo
    let panel: FilesMiniPanel
    private let root = FilesMiniRootView()
    private let strip = FilesMiniStrip()
    private let titleLabel = NSTextField(labelWithString: "")
    private var openButton: NSButton?
    private var player: AVPlayer?
    private var playerView: FilesPreviewPlayerView?
    private var zoomView: FilesPreviewZoomView?
    private var imageView: FilesPreviewImageView?
    private var ql: FilesPreviewQLView?
    private var pdf: FilesPreviewPDFView?
    private var aspect: CGFloat?
    private var sharpPending = false
    private let screen: NSScreen?
    private let index: Int

    init(info: FilesPreviewInfo, player: AVPlayer?, screen: NSScreen?, index: Int) {
        self.info = info
        self.player = player
        self.screen = screen
        self.index = index
        panel = FilesMiniPanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 300),
                               styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel],
                               backing: .buffered, defer: false)
        super.init()
        let p = panel
        p.titlebarAppearsTransparent = true
        p.titleVisibility = .hidden
        p.title = info.name
        [.miniaturizeButton, .zoomButton].forEach { p.standardWindowButton($0)?.isHidden = true }
        p.standardWindowButton(.closeButton)?.alphaValue = 0
        p.isFloatingPanel = true
        p.level = .floating
        p.hidesOnDeactivate = false
        p.becomesKeyOnlyIfNeeded = false   // tıklayınca Esc / Space çalışsın (Missing öne gelmeden)
        p.isReleasedWhenClosed = false
        p.isMovableByWindowBackground = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.minSize = NSSize(width: 180, height: 110)
        p.delegate = self
        p.setAccessibilitySubrole(.floatingWindow)
        p.magnifyContent = { [weak self] e in self?.magnify(e) ?? false }
        p.onKey = { [weak self] e in self?.key(e) ?? false }
        p.dragZone = { [weak self] e in self?.canDrag(e) ?? false }
        p.contentView = root
        root.wantsLayer = true
        buildContent()
        buildStrip()
        root.onHover = { [weak self] on in self?.hover(on) }
    }

    // MARK: İçerik

    private var isPDF: Bool { info.url.pathExtension.lowercased() == "pdf" }

    private func buildContent() {
        let media = info.media
        root.layer?.backgroundColor = media != .none ? NSColor.black.cgColor : NSColor.windowBackgroundColor.cgColor
        switch media {
        case .image, .animated:
            let iv = FilesPreviewImageView()
            iv.imageScaling = .scaleAxesIndependently
            iv.imageFrameStyle = .none
            iv.animates = true
            iv.isEditable = false
            iv.wantsLayer = true
            let z = FilesPreviewZoomView(imageView: iv)
            z.sourcePixels = media == .image ? info.mediaPixels : nil
            z.wantsPixels = { [weak self] px in self?.sharpen(to: px) }
            z.frame = root.bounds
            z.autoresizingMask = [.width, .height]
            root.addSubview(z)
            imageView = iv
            zoomView = z
            aspect = info.mediaAspect
            loadImage()
        case .video:
            let v = FilesPreviewPlayerView()
            v.controlsStyle = .floating
            v.showsFullScreenToggleButton = false
            v.videoGravity = .resizeAspect
            v.frame = root.bounds
            v.autoresizingMask = [.width, .height]
            if player == nil {
                let p = AVPlayer(url: info.url)
                player = p
                p.play()
            }
            v.player = player
            root.addSubview(v)
            playerView = v
            aspect = info.mediaAspect ?? 16.0 / 9.0
        case .none:
            if isPDF, let doc = PDFDocument(url: info.url) {
                let v = FilesPreviewPDFView()
                v.autoScales = true
                v.displayMode = .singlePageContinuous
                v.displaysPageBreaks = true
                v.backgroundColor = NSColor(white: 0.2, alpha: 1)
                v.document = doc
                v.frame = root.bounds
                v.autoresizingMask = [.width, .height]
                root.addSubview(v)
                pdf = v
            } else {
                let q = FilesPreviewQLView(frame: root.bounds, style: .normal) ?? FilesPreviewQLView()
                q.shouldCloseWithWindow = false
                q.autostarts = true
                q.autoresizingMask = [.width, .height]
                q.previewItem = info.url as NSURL
                root.addSubview(q)
                ql = q
            }
        }
    }

    private func loadImage() {
        guard let iv = imageView else { return }
        let url = info.url
        if info.media == .animated {
            iv.image = NSImage(contentsOf: url)
            return
        }
        let s = screen ?? NSScreen.main
        let longest = max(s?.frame.width ?? 1920, s?.frame.height ?? 1080) * (s?.backingScaleFactor ?? 2) * 0.6
        let px = info.mediaPixels ?? .zero
        let maxPixel = min(max(px.width, px.height), longest)
        Task.detached(priority: .userInitiated) {
            let img = FilesPreviewPanel.decode(url, maxPixel: maxPixel)
            await MainActor.run { [weak self] in
                guard let self, let img else { return }
                self.imageView?.image = NSImage(cgImage: img, size: .zero)
            }
        }
    }

    /// Yakınlaştırılan resim daha çok piksel istiyor: kaynaktan yeniden çöz
    private func sharpen(to needed: CGFloat) {
        guard !sharpPending, let z = zoomView, info.media == .image, let px = info.mediaPixels,
              let target = FilesPreviewPanel.sharpTarget(needed: needed, shown: z.shownPixels, source: max(px.width, px.height))
        else { return }
        sharpPending = true
        let url = info.url
        Task.detached(priority: .userInitiated) {
            let img = FilesPreviewPanel.decode(url, maxPixel: target)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.sharpPending = false
                guard let img, let z = self.zoomView, CGFloat(max(img.width, img.height)) > z.shownPixels else { return }
                self.imageView?.image = NSImage(cgImage: img, size: .zero)
            }
        }
    }

    // MARK: Üst şerit (üzerine gelince)

    private func buildStrip() {
        strip.wantsLayer = true
        let g = CAGradientLayer()
        g.colors = [NSColor.black.withAlphaComponent(0.55).cgColor, NSColor.black.withAlphaComponent(0).cgColor]
        g.startPoint = CGPoint(x: 0.5, y: 1)
        g.endPoint = CGPoint(x: 0.5, y: 0)
        strip.layer = g
        strip.alphaValue = 0
        titleLabel.stringValue = info.name
        titleLabel.font = .systemFont(ofSize: 11.5, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        let open = NSButton(image: NSImage(systemSymbolName: "arrow.up.forward.app", accessibilityDescription: info.openTitle)!,
                            target: self, action: #selector(openInApp))
        open.isBordered = false
        open.contentTintColor = .white
        open.toolTip = info.openTitle
        open.translatesAutoresizingMaskIntoConstraints = false
        openButton = open
        strip.addSubview(titleLabel)
        strip.addSubview(open)
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: strip.leadingAnchor, constant: 34),
            titleLabel.topAnchor.constraint(equalTo: strip.topAnchor, constant: 7),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: open.leadingAnchor, constant: -8),
            open.trailingAnchor.constraint(equalTo: strip.trailingAnchor, constant: -10),
            open.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
        ])
        strip.frame = NSRect(x: 0, y: root.bounds.height - 34, width: root.bounds.width, height: 34)
        strip.autoresizingMask = [.width, .minYMargin]
        root.addSubview(strip)
    }

    private func hover(_ on: Bool) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            strip.animator().alphaValue = on ? 1 : 0
            panel.standardWindowButton(.closeButton)?.animator().alphaValue = on ? 1 : 0
        }
    }

    @objc private func openInApp() {
        NSWorkspace.shared.open(info.url)
    }

    // MARK: Yerleşim

    func show(from source: NSRect?) {
        let vf = (screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        var size: NSSize
        if let a = aspect {
            var w = min(520, vf.width * 0.32)
            var h = w / a
            if h > vf.height * 0.45 { h = vf.height * 0.45; w = h * a }
            size = NSSize(width: w.rounded(), height: h.rounded())
            panel.contentAspectRatio = NSSize(width: a * 1000, height: 1000)
        } else if isPDF {
            size = NSSize(width: 420, height: 560)
        } else {
            let n = info.natural ?? NSSize(width: 820, height: 1000)
            let w = min(560, max(380, n.width * 0.5))
            size = NSSize(width: w, height: min(vf.height * 0.6, w * n.height / max(n.width, 1)))
        }
        size.width = max(size.width, panel.minSize.width)
        size.height = max(size.height, panel.minSize.height)
        // Sağ alt köşe; her yeni pencere bir öncekinin üstüne
        let margin: CGFloat = 20
        var frame = NSRect(x: vf.maxX - size.width - margin, y: vf.minY + margin, width: size.width, height: size.height)
        let step = CGFloat(index % 4)
        frame.origin.y += step * (size.height * 0.5 + 12)
        if frame.maxY > vf.maxY - margin { frame.origin.y = vf.maxY - margin - frame.height }
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if let source, !reduce {
            panel.setFrame(source, display: false)
            panel.alphaValue = 1
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.26
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: false)
            panel.orderFrontRegardless()
        }
    }

    // MARK: Klavye, yakınlaştırma

    private func key(_ e: NSEvent) -> Bool {
        let mods = e.modifierFlags.intersection([.command, .option, .control, .shift])
        if e.keyCode == 53, mods.isEmpty { panel.performClose(nil); return true }
        if e.keyCode == 13, mods == [.command] { panel.performClose(nil); return true }   // ⌘W
        if e.keyCode == 49, mods.isEmpty, let p = player {
            if p.rate == 0 { p.play() } else { p.pause() }
            return true
        }
        return false
    }

    private func magnify(_ e: NSEvent) -> Bool {
        if let q = ql { return FilesContentZoom.magnify(q, e) }
        return false   // resim / video / PDF kendileri yakınlaştırır
    }

    /// Kıstırma başka pencereye (ya da hiçbirine) gitti ama işaretçi bu pencerenin üstünde: içeriğe biz uygularız
    func route(_ e: NSEvent) -> Bool {
        let p = panel.convertPoint(fromScreen: NSEvent.mouseLocation)
        let smart = e.type == .smartMagnify
        if let z = zoomView {
            let at = z.convert(p, from: nil)
            if smart { if z.zoom.isZoomed { z.reset() } else { z.zoom(by: 2, at: at) } }
            else { z.zoom(by: 1 + e.magnification, at: at) }
            return true
        }
        if let v = playerView {
            if smart { if v.isZoomed { v.resetZoom() } else { v.zoom(to: 2, atWindowPoint: p) } }
            else { v.zoom(to: v.magnification * (1 + e.magnification), atWindowPoint: p) }
            return true
        }
        return FilesContentZoom.magnify(root, e, at: p)
    }

    /// Küçük pencere her yerinden kolay tutulsun: üst şerit her zaman; resim (büyütülmemişken) ve video (alttaki
    /// oynatma denetimleri dışında) her yerinden. Belgede yazı seçilebilsin diye yalnız üst şerit.
    private func canDrag(_ e: NSEvent) -> Bool {
        let p = e.locationInWindow
        func on(_ v: NSView?) -> Bool {
            guard let v, !v.isHiddenOrHasHiddenAncestor else { return false }
            return v.convert(v.bounds, to: nil).insetBy(dx: -4, dy: -4).contains(p)
        }
        if on(panel.standardWindowButton(.closeButton)) || on(openButton) { return false }
        if p.y >= root.bounds.height - 34 { return true }
        switch info.media {
        case .image, .animated: return !(zoomView?.zoom.isZoomed ?? false)
        case .video: return p.y > 64 && !(playerView?.isZoomed ?? false)
        case .none: return false
        }
    }

    // MARK: NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        player?.pause()
        playerView?.player = nil
        player = nil
        ql?.previewItem = nil
        pdf?.document = nil
        FilesMiniWindows.closed(self)
    }
}

// MARK: - Quick Look içeriğinde iki parmakla yakınlaştırma

/// Quick Look'un Word / Excel / sunum görünümü (web görünümü), metin (kaydırma görünümü) ve PDF görünümü kendiliğinden
/// büyümüyor (önizleme penceresi anahtar olmadığı için hareket onlara ulaşmıyor); hareketi pencerede yakalayıp içerideki
/// görünüme biz uygularız.
@MainActor enum FilesContentZoom {
    /// point: işaretçinin pencere içindeki yeri (olay başka pencereden geldiyse); yoksa olayın kendi yeri
    static func magnify(_ root: NSView, _ e: NSEvent, at point: NSPoint? = nil) -> Bool {
        let wp = point ?? e.locationInWindow
        if let pdf: PDFView = find(in: root, at: wp) {
            let k = e.type == .smartMagnify ? (pdf.scaleFactor > pdf.scaleFactorForSizeToFit * 1.05 ? 0 : 2) : 1 + e.magnification
            pdf.autoScales = false
            let target = k == 0 ? pdf.scaleFactorForSizeToFit : pdf.scaleFactor * k
            pdf.scaleFactor = min(pdf.maxScaleFactor, max(pdf.minScaleFactor, target))
            return true
        }
        if let web: WKWebView = find(in: root, at: wp) {
            web.allowsMagnification = true
            let k = e.type == .smartMagnify ? (web.magnification > 1.05 ? 1 / web.magnification : 2) : 1 + e.magnification
            let m = min(5, max(0.5, web.magnification * k))
            web.setMagnification(m, centeredAt: web.convert(wp, from: nil))
            return true
        }
        if let scroll: NSScrollView = find(in: root, at: wp), let doc = scroll.documentView {
            scroll.allowsMagnification = true
            scroll.minMagnification = 0.5
            scroll.maxMagnification = 5
            let k = e.type == .smartMagnify ? (scroll.magnification > 1.05 ? 1 / scroll.magnification : 2) : 1 + e.magnification
            let m = min(5, max(0.5, scroll.magnification * k))
            scroll.setMagnification(m, centeredAt: doc.convert(wp, from: nil))
            return true
        }
        return false
    }

    static func find<T: NSView>(in v: NSView) -> T? {
        if let t = v as? T { return t }
        for s in v.subviews { if let t: T = find(in: s) { return t } }
        return nil
    }

    /// Görünür ve işaretçinin altındaki ilk görünüm (Quick Look önceki öğenin gizli görünümünü içeride tutabiliyor)
    static func find<T: NSView>(in v: NSView, at wp: NSPoint) -> T? {
        guard !v.isHidden, v.alphaValue > 0.01, v.convert(v.bounds, to: nil).contains(wp) else { return nil }
        if let t = v as? T { return t }
        for s in v.subviews.reversed() { if let t: T = find(in: s, at: wp) { return t } }
        return nil
    }
}
