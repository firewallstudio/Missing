import AppKit
import Quartz

// MARK: - PDF önizlemesi
//
// Çok sayfalı PDF: solda sayfaların küçük resimleri, sağda belge (PDFView). Küçük resme tıklayınca o sayfaya gidilir,
// belge kaydırılınca şeritte bulunulan sayfa işaretlenir. Şerit kendi çizimimiz: önizleme penceresi anahtar olmadığı
// için tıkların ilk tıkta ulaşması ve temaya uyması gerekiyor. Küçük resimler arkada, yalnız görünen sayfalar için çizilir.

/// Arka plan işleri (ana iş parçacığına bağlı değil)
enum FilesPDFThumbs {
    /// Sayfaların şeritteki küçük resim boyları (dönüş uygulanmış); çok uzun sayfa kısaltılır
    static func sizes(of doc: PDFDocument, width: CGFloat) -> [NSSize] {
        (0..<doc.pageCount).map { i in
            guard let page = doc.page(at: i) else { return NSSize(width: width, height: width * 1.3) }
            let b = page.bounds(for: .cropBox)
            let turned = page.rotation % 180 != 0
            let pw = turned ? b.height : b.width, ph = turned ? b.width : b.height
            guard pw > 1, ph > 1 else { return NSSize(width: width, height: width * 1.3) }
            let h = width * ph / pw, cap = width * 1.5
            return h > cap ? NSSize(width: (cap * pw / ph).rounded(), height: cap) : NSSize(width: width, height: h.rounded())
        }
    }
}

/// Küçük resimleri sırayla çizen iş kuyruğu: sıra gelene dek görünmez olmuş sayfalar atlanır
final class FilesPDFThumbWorker: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.firewallstudio.audiotab.files.pdfthumbs", qos: .userInitiated)
    private let lock = NSLock()
    private var generation = 0
    private var wanted = 0...0

    /// Yeni belge: sıradaki eski işler boşa düşer
    func reset() -> Int {
        lock.lock(); defer { lock.unlock() }
        generation += 1
        return generation
    }

    func want(_ range: ClosedRange<Int>) {
        lock.lock(); wanted = range; lock.unlock()
    }

    /// `done` ana iş parçacığında çağrılır; atlandıysa nil
    func request(_ page: PDFPage, index: Int, pixels: NSSize, generation g: Int, done: @escaping (NSImage?) -> Void) {
        queue.async { [self] in
            lock.lock()
            let ok = g == generation && wanted.contains(index)
            lock.unlock()
            let image = ok ? page.thumbnail(of: pixels, for: .cropBox) : nil
            DispatchQueue.main.async { done(image) }
        }
    }
}

/// Sayfa şeridi: küçük resimler alt alta, altlarında sayfa numarası
final class FilesPreviewPageStrip: NSView {
    static let thumbWidth: CGFloat = 76
    private static let labelHeight: CGFloat = 14

    var onPick: ((Int) -> Void)?
    var dark = true { didSet { if dark != oldValue { needsDisplay = true } } }
    var accent = NSColor.controlAccentColor { didSet { needsDisplay = true } }

    private var document: PDFDocument?
    private var frames: [NSRect] = []
    private(set) var current = 0
    private var images: [Int: NSImage] = [:]
    private var pending = Set<Int>()
    private var generation = 0
    private let worker = FilesPDFThumbWorker()

    var pageCount: Int { frames.count }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func set(document: PDFDocument?, sizes: [NSSize], width: CGFloat) {
        self.document = document
        generation = worker.reset()
        images.removeAll()
        pending.removeAll()
        current = 0
        var y: CGFloat = 12
        frames = sizes.map { s in
            let f = NSRect(x: ((width - s.width) / 2).rounded(), y: y, width: s.width, height: s.height)
            y += s.height + 5 + Self.labelHeight + 11
            return f
        }
        setFrameSize(NSSize(width: width, height: frames.isEmpty ? 0 : y))
        scroll(.zero)
        needsDisplay = true
        refreshVisible()
    }

    /// Küçük resmin, seçim zemininin ve numaranın kapladığı yer
    private func cell(_ i: Int) -> NSRect {
        let f = frames[i]
        return NSRect(x: f.minX - 6, y: f.minY - 6, width: f.width + 12, height: f.height + 5 + Self.labelHeight + 9)
    }

    private func indices(in rect: NSRect) -> Range<Int> {
        guard let lo = frames.firstIndex(where: { $0.maxY + 30 >= rect.minY }) else { return 0..<0 }
        var hi = lo
        while hi < frames.count, frames[hi].minY - 8 <= rect.maxY { hi += 1 }
        return lo..<hi
    }

    func setCurrent(_ i: Int, reveal: Bool) {
        guard i >= 0, i < frames.count else { return }
        if i != current {
            let old = current
            current = i
            if old < frames.count { setNeedsDisplay(cell(old)) }
            setNeedsDisplay(cell(i))
        }
        if reveal {   // yalnız dikey
            let c = cell(i)
            scrollToVisible(NSRect(x: visibleRect.minX, y: c.minY - 8, width: 1, height: c.height + 16))
        }
    }

    /// Görünen (ve biraz ötesindeki) sayfaların küçük resimlerini iste; uzakta kalanları bırak
    func refreshVisible() {
        guard let document, !frames.isEmpty, window != nil else { return }
        let r = indices(in: visibleRect.insetBy(dx: 0, dy: -500))
        guard !r.isEmpty else { return }
        worker.want(r.lowerBound...(r.upperBound - 1))
        let scale = window?.backingScaleFactor ?? 2
        let g = generation
        for i in r where images[i] == nil && !pending.contains(i) {
            guard let page = document.page(at: i) else { continue }
            pending.insert(i)
            let f = frames[i]
            worker.request(page, index: i, pixels: NSSize(width: f.width * scale, height: f.height * scale), generation: g) { [weak self] image in
                guard let self, self.generation == g else { return }
                self.pending.remove(i)
                guard let image else { self.refreshVisible(); return }   // atlandı: yeniden görünüyorsa bir daha iste
                self.images[i] = image
                self.trim(around: i)
                if i < self.frames.count { self.setNeedsDisplay(self.cell(i)) }
            }
        }
    }

    /// Bellek: görünenden çok uzaktaki küçük resimler bırakılır (geri gelince yeniden çizilir)
    private func trim(around i: Int) {
        guard images.count > 360 else { return }
        for k in images.keys where abs(k - i) > 150 { images[k] = nil }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refreshVisible()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !frames.isEmpty else { return }
        let fg: NSColor = dark ? .white : .black
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        for i in indices(in: dirtyRect) {
            let f = frames[i]
            let selected = i == current
            if selected {
                accent.setFill()
                NSBezierPath(roundedRect: cell(i), xRadius: 7, yRadius: 7).fill()
            }
            if let image = images[i] {
                NSColor.white.setFill()
                f.fill()
                image.draw(in: f, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                           hints: [.interpolation: NSImageInterpolation.high.rawValue])
            } else {
                fg.withAlphaComponent(dark ? 0.10 : 0.07).setFill()
                f.fill()
            }
            if !selected {
                fg.withAlphaComponent(0.16).setStroke()
                let border = NSBezierPath(rect: f.insetBy(dx: -0.25, dy: -0.25))
                border.lineWidth = 0.5
                border.stroke()
            }
            let label = NSAttributedString(string: "\(i + 1)", attributes: [
                .font: NSFont.systemFont(ofSize: 10, weight: selected ? .semibold : .regular),
                .foregroundColor: selected ? NSColor.white : fg.withAlphaComponent(0.55),
                .paragraphStyle: para,
            ])
            label.draw(in: NSRect(x: 0, y: f.maxY + 5, width: bounds.width, height: Self.labelHeight))
        }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        guard let i = frames.indices.first(where: { cell($0).contains(p) }) else { return }
        setCurrent(i, reveal: true)
        onPick?(i)
    }
}

/// PDFView: anahtar olmayan pencerede de ilk tık içeriğe gitsin
final class FilesPreviewPDFView: PDFView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Önizlemenin PDF kutusu: sayfa şeridi + belge
final class FilesPreviewPDFBox: NSView {
    static let stripWidth: CGFloat = 108

    let pdfView = FilesPreviewPDFView()
    let strip = FilesPreviewPageStrip()
    private let scroll = NSScrollView()
    private let divider = NSView()
    private(set) var url: URL?
    private var token = 0

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displaysPageBreaks = true
        pdfView.pageShadowsEnabled = true
        scroll.documentView = strip
        // Kaydırma çubuğu yok: fare takılıyken kalıcı çubuk şeridi daraltıp küçük resimleri kaydırıyordu
        scroll.hasVerticalScroller = false
        scroll.hasHorizontalScroller = false
        scroll.horizontalScrollElasticity = .none
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.contentView.postsBoundsChangedNotifications = true
        divider.wantsLayer = true
        addSubview(pdfView)
        addSubview(scroll)
        addSubview(divider)
        strip.onPick = { [weak self] i in
            guard let self, let page = self.pdfView.document?.page(at: i) else { return }
            self.pdfView.go(to: page)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(pageChanged), name: .PDFViewPageChanged, object: pdfView)
        NotificationCenter.default.addObserver(self, selector: #selector(stripScrolled),
                                               name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        restyle()
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Sayfa şeridi görünüyor mu (pencere çift tıkı burada öğeyi açmaz)
    var stripFrame: NSRect { scroll.isHidden ? .zero : scroll.frame }

    /// Belgeyi arkada aç; açılamazsa (bozuk, parolalı) `failed` çağrılır
    func load(_ url: URL, failed: @escaping () -> Void) {
        if self.url?.fileKey == url.fileKey { return }
        clear()
        self.url = url
        let t = token
        let width = FilesPreviewPageStrip.thumbWidth
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let doc = PDFDocument(url: url)
            let usable = doc.map { !$0.isLocked && $0.pageCount > 0 } ?? false
            let sizes = usable ? FilesPDFThumbs.sizes(of: doc!, width: width) : []
            DispatchQueue.main.async { [weak self] in
                guard let self, self.token == t else { return }
                guard usable, let doc else {
                    self.url = nil
                    failed()
                    return
                }
                self.pdfView.document = doc
                self.strip.set(document: doc, sizes: sizes, width: Self.stripWidth)
                self.needsLayout = true
            }
        }
    }

    func clear() {
        token += 1
        url = nil
        guard pdfView.document != nil || strip.pageCount > 0 else { return }
        pdfView.document = nil
        strip.set(document: nil, sizes: [], width: Self.stripWidth)
    }

    @objc private func pageChanged() {
        guard let doc = pdfView.document, let page = pdfView.currentPage else { return }
        strip.setCurrent(doc.index(for: page), reveal: true)
    }

    @objc private func stripScrolled() { strip.refreshVisible() }

    override func layout() {
        super.layout()
        let show = strip.pageCount > 1
        scroll.isHidden = !show
        divider.isHidden = !show
        let w: CGFloat = show ? Self.stripWidth : 0
        let line: CGFloat = show ? 1 : 0
        scroll.frame = NSRect(x: 0, y: 0, width: w, height: bounds.height)
        divider.frame = NSRect(x: w, y: 0, width: line, height: bounds.height)
        pdfView.frame = NSRect(x: w + line, y: 0, width: max(0, bounds.width - w - line), height: bounds.height)
        strip.refreshVisible()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        restyle()
    }

    func restyle() {
        let p = FilesPalette.current(for: effectiveAppearance)
        let fg: NSColor = p.dark ? .white : .black
        layer?.backgroundColor = (p.dark ? NSColor(white: 0.115, alpha: 1) : NSColor(white: 0.945, alpha: 1)).cgColor
        divider.layer?.backgroundColor = fg.withAlphaComponent(0.10).cgColor
        pdfView.backgroundColor = p.dark ? NSColor(white: 0.17, alpha: 1) : NSColor(white: 0.86, alpha: 1)
        strip.dark = p.dark
        strip.accent = p.nsAccent
    }
}
