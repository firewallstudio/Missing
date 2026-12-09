import AppKit
import AVFoundation
import CoreMedia

// MARK: - Düzenleyicinin zaman çizelgesi (AppKit, elle çizilir)
//
// Parçalar sırayla, aralarında küçük boşlukla yuvarlak bloklar. Video parçası: üstte küçük resim şeridi, altında
// dalga biçimi; ses parçası: dalga biçimi. Eklenen dosyadan gelen parça biraz farklı renkte ve üstünde adı yazar.
// Seçili parçanın kenarı vurgu renginde.
//
// Fare: cetvelde bas / sürükle → oynatma başı; parçaya tık → seç ve oraya git; parçada sürükle → aralık seçimi
// (giriş / çıkış tutamaçları sürüklenir, uzunluğu cetvelde yazar); parçanın sol / sağ kenarını sürükle → kırp;
// parçanın üst şeridinden sürükle → sırasını değiştir; kaydırma aracında ya da ⌥ ile gövdesinden sürükle → kaydır
// (slip: yeri ve uzunluğu aynı, kaynağın kullanılan kısmı kayar). En baştaki ve en sondaki "+" dosya ekler.
// Dosyalar'dan / Finder'dan bırakılan ses ve video en yakın sınıra eklenir (ekleme çizgisi görünür).
// Yakınlaştırma: kaydırıcı ve iki parmakla sıkıştırma; uzun dosyada yatay kaydırma (dikey tekerlek de yatay kaydırır).
//
// B-roll: ana izin üstünde görüntü katmanları, altında geçiş sesleri satırı ve ses katmanları (BrollTimelineLayers.swift).
// Solda kaymayan satır başlıkları (BrollTimelineHeader.swift). Satırlar sığmazsa dikey kaydırılır (iki parmak ya da
// başlıkların üstünde tekerlek); cetvel hep üstte kalır.
//
// Yük: yalnız görünen kısım çizilir; küçük resimler görünen döşemeler için istenir (en çok 2 iş aynı anda, kaynak
// dosya + kaynak zamanına göre önbellekte, düzenlemeden sonra da geçerli); dalga biçimi düzenleme başına bir kez.

@MainActor final class FilesMediaTimelineContainer: NSView {
    weak var editor: FilesMediaEditorController? { didSet { document.editor = editor; header.editor = editor } }
    let scroll = FilesMediaTimelineScrollView()
    let document = FilesMediaTimelineView()
    let header = FilesBrollTimelineHeader()
    private var lastWidth: CGFloat = -1
    private var lastHeaderWidth: CGFloat = -1

    override init(frame: NSRect) {
        super.init(frame: frame)
        scroll.hasHorizontalScroller = true
        scroll.hasVerticalScroller = false
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.horizontalScrollElasticity = .allowed
        scroll.verticalScrollElasticity = .none
        scroll.contentView.drawsBackground = false
        scroll.documentView = document
        addSubview(scroll)
        header.document = document
        header.isHidden = true
        addSubview(header)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    /// Satır başlıklarının genişliği (yalnız B-roll)
    var headerWidth: CGFloat { document.isBroll ? FilesBrollTimelineHeader.width : 0 }

    override func layout() {
        super.layout()
        let hw = headerWidth
        header.isHidden = hw == 0
        header.frame = NSRect(x: 0, y: 0, width: hw, height: bounds.height)
        scroll.frame = NSRect(x: hw, y: 0, width: max(0, bounds.width - hw), height: bounds.height)
        if bounds.width != lastWidth || hw != lastHeaderWidth || document.frame.height != scroll.contentSize.height {
            lastWidth = bounds.width
            lastHeaderWidth = hw
            document.relayout(keep: true)
        }
        header.needsDisplay = true
    }

    func projectChanged() {
        document.projectChanged()
        if headerWidth != lastHeaderWidth { needsLayout = true }
        header.needsDisplay = true
    }
    func zoomChanged(to z: Double) { document.setZoom(z) }
    func follow(_ t: CMTime) { document.follow(t) }
    func teardown() { document.teardown(); header.editor = nil }
}

/// Dikey tekerlek yatay kaydırsın (fareyle uzun dosyada gezinmek için). B-roll'da satırlar sığmıyorsa trackpad'in
/// dikey kaydırması satırları kaydırır.
final class FilesMediaTimelineScrollView: NSScrollView {
    override func scrollWheel(with event: NSEvent) {
        if let doc = documentView as? FilesMediaTimelineView, doc.canScrollRows,
           event.hasPreciseScrollingDeltas, abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX) {
            MainActor.assumeIsolated { doc.scrollRows(by: -event.scrollingDeltaY) }
            return
        }
        if abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX), !event.hasPreciseScrollingDeltas,
           let cg = event.cgEvent?.copy() {
            cg.setDoubleValueField(.scrollWheelEventDeltaAxis2, value: cg.getDoubleValueField(.scrollWheelEventDeltaAxis1))
            cg.setDoubleValueField(.scrollWheelEventDeltaAxis1, value: 0)
            cg.setDoubleValueField(.scrollWheelEventPointDeltaAxis2, value: cg.getDoubleValueField(.scrollWheelEventPointDeltaAxis1))
            cg.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: 0)
            if let e = NSEvent(cgEvent: cg) { super.scrollWheel(with: e); return }
        }
        super.scrollWheel(with: event)
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Önbellekteki küçük resim
final class FilesMediaThumb: NSObject {
    let image: CGImage
    init(_ i: CGImage) { image = i }
}

/// Düzenleyicinin aracı: seçim (sürükle = aralık seç / taşı) ya da kaydırma (sürükle = slip)
enum FilesMediaTool: Equatable { case select, slip }

@MainActor final class FilesMediaTimelineView: NSView {
    weak var editor: FilesMediaEditorController?
    var project: MediaEditProject? { didSet { refreshSFXSpans(); relayout(keep: false) } }

    /// Geçiş sesleri satırı: düzenleme başına bir kez hesaplanır (hesap ses dosyalarına bakar, ilk seferde yazar);
    /// çizim ve tıklama yalnız bunu okur
    private(set) var sfxSpansCache: [BrollSFXSpan] = []
    private(set) var sfxSpanComputations = 0
    private var sfxSpansRevision = -1

    func refreshSFXSpans() {
        guard let p = project, p.isBroll else { sfxSpansCache = []; sfxSpansRevision = -1; return }
        guard p.revision != sfxSpansRevision else { return }
        sfxSpansRevision = p.revision
        sfxSpanComputations += 1
        sfxSpansCache = p.sfxSpans
    }
    var palette = FilesPalette(theme: .missing, dark: true) { didSet { needsDisplay = true; header?.needsDisplay = true } }
    var playhead: CMTime = .zero {
        didSet {
            guard playhead != oldValue else { return }
            let a = x(for: oldValue.seconds), b = x(for: playhead.seconds)
            setNeedsDisplay(NSRect(x: a - 9, y: 0, width: 18, height: bounds.height))
            setNeedsDisplay(NSRect(x: b - 9, y: 0, width: 18, height: bounds.height))
        }
    }

    struct Seg {
        let id: UUID
        let index: Int
        let start: Double
        let dur: Double
        let x0: CGFloat
        let x1: CGFloat
        let segment: MediaSegment
        let added: Bool
    }

    private(set) var segs: [Seg] = []
    private(set) var pps: CGFloat = 50
    private(set) var zoom: Double = 0
    private(set) var total: Double = 0

    static let padL: CGFloat = 40
    static let padR: CGFloat = 40
    static let gap: CGFloat = 4
    static let rulerH: CGFloat = 22
    static let stripH: CGFloat = 15

    // MARK: B-roll satırları

    enum RowKind: Equatable {
        case newVideo, video(UUID), main, sfx, audio(UUID), newAudio
        var trackID: UUID? {
            switch self { case .video(let id), .audio(let id): return id; default: return nil }
        }
    }

    struct Row {
        let kind: RowKind
        /// İçerik koordinatı (dikey kaydırma uygulanmadan)
        let y: CGFloat
        let h: CGFloat
    }

    enum RowMetrics {
        static let top: CGFloat = 4
        static let slot: CGFloat = 16
        static let video: CGFloat = 38
        static let main: CGFloat = 80
        static let sfx: CGFloat = 22
        static let audio: CGFloat = 32
        static let gap: CGFloat = 2
        static let bottom: CGFloat = 6
    }

    /// B-roll: satırlar yukarıdan aşağı (sıradan projede boş)
    private(set) var rows: [Row] = []
    /// B-roll: bütün satırların yüksekliği (cetvel dahil)
    private(set) var contentHeight: CGFloat = 0
    /// B-roll: satırların dikey kayması
    private(set) var vScroll: CGFloat = 0
    private var lastRowsHeight: CGFloat = 0
    weak var header: FilesBrollTimelineHeader?

    // Sürükleme
    enum Drag {
        case none
        case scrub
        case pending(seg: Seg?, start: NSPoint, reorder: Bool)
        case select(anchor: Double)
        case handle(isIn: Bool)
        case trim(seg: Seg, left: Bool, startX: CGFloat)
        case reorder(seg: Seg)
        /// Ana izde kaydırma (slip): basıldı, henüz sürüklenmedi / sürükleniyor
        case pendingSlip(seg: Seg, start: NSPoint)
        case slip(seg: Seg, startX: CGFloat)
        /// Katman öğesi: basıldı / taşı / kenar / kaydır
        case pendingItem(id: UUID, mode: ItemMode, start: NSPoint)
        case item(id: UUID, mode: ItemMode, start: NSPoint)
        /// Boş satırda tık
        case pendingEmpty(start: NSPoint)
    }
    enum ItemMode: Equatable { case move, trimLeft, trimRight, slip }
    var drag: Drag = .none
    /// Kırpma sürerken önerilen yeni kaynak aralığı
    private(set) var trimPreview: (id: UUID, range: CMTimeRange)?
    /// Ana izde kaydırma sürerken: kaynak saniyesi olarak kayma (sınırlanmış)
    var slipPreview: (id: UUID, delta: Double)?
    /// Katman öğesi sürüklenirken önerilen hâl
    struct ItemPreview {
        let id: UUID
        var start: CMTime
        var duration: CMTime
        /// Hedef katman (nil: yeni katman)
        var track: UUID?
        var newTrack = false
        /// Kaydırmada kaynak saniyesi
        var slip: Double = 0
        /// Yapışma çizgisi (çizelge zamanı)
        var snap: Double?
    }
    var itemPreview: ItemPreview?
    /// Bırakma hedefi (katmanlar)
    struct DropTarget: Equatable {
        let kind: BrollTrackKind
        let track: UUID?
        let newTrack: Bool
        let time: Double
    }
    var dropTarget: DropTarget?
    /// Efekt kitaplığından sürüklenen efektin bırakılacağı ana parça ya da öğe (vurgulanır)
    var effectDropID: UUID?
    var reorderX: CGFloat = 0
    /// Sırası değişecek / bırakılacak dosyanın ekleneceği sınır (0…parça sayısı)
    private(set) var insertionIndex: Int?
    /// Sıkıştırma (pinch) çapası
    private var zoomAnchor: CGFloat?
    /// Sürükleme sırasında belgenin geçici genişliği (sona doğru uzatma)
    private var dragWidth: CGFloat = 0

    // Önbellek
    let thumbs = NSCache<NSString, FilesMediaThumb>()
    /// İstek: `source` verilmişse kaynak dosyadan (kaynak zamanı), yoksa projeden (çizelge zamanı)
    private struct ThumbRequest {
        let key: String
        let time: Double
        let x: CGFloat
        let rev: Int
        let source: URL?
        let height: CGFloat
        /// B-roll ana parçası: o parçanın kendi karesi ve görünüşü (`clipThumbnail`); `group` önbellek kümesi
        var clip: UUID? = nil
        var group: String? = nil
    }
    private var queue: [ThumbRequest] = []
    /// B-roll ana parçalarının döşemeleri: küme (parça, görünüş, biçim) → anahtarlar. Ulaşılamayan kümeler atılır
    private var clipThumbGroups: [String: Set<String>] = [:]
    /// Döşemenin (parça, konum) en son çizilebilen anahtarı: görünüş değişirken yenisi gelene dek eskisi çizilir
    private var clipThumbFallback: [String: String] = [:]
    /// Kırpma kaydırıcısı sürüklenirken döşemeler yeniden istenmez (bırakınca istenir)
    var deferLookThumbs = false { didSet { if !deferLookThumbs && oldValue { purgeClipThumbs(); setNeedsDisplay(visibleRect) } } }
    private var deferLookThumbsEnd: DispatchWorkItem?

    /// Kırpma sürüklenirken: döşemeler bırakılınca (ya da 0,5 sn değişiklik gelmezse) yenilenir
    func deferLookThumbsWhileEditing() {
        deferLookThumbs = true
        deferLookThumbsEnd?.cancel()
        let w = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.deferLookThumbs = false } }
        deferLookThumbsEnd = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: w)
    }

    func endLookThumbsDeferral() {
        deferLookThumbsEnd?.cancel()
        deferLookThumbsEnd = nil
        deferLookThumbs = false
    }
    private var inFlight = Set<String>()
    private var workers = 0
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private(set) var wave: [Float] = []
    private var waveRev = -1
    private var waveBuckets = 0
    private var waveTask: Task<Void, Never>?
    /// Kaynakların tepe değerleri (ses öğelerinin ve kaydırılan parçanın dalga biçimi)
    var peaks: [URL: MediaPeaks] = [:]
    private var peakRequests = Set<URL>()
    private(set) var closed = false
    /// Deneme düzeneği: kaç küçük resim / dalga biçimi istendi
    private(set) var thumbRequests = 0
    private(set) var waveRequests = 0
    /// Deneme düzeneği: son çizimlerin süresi (ms)
    private(set) var drawTimes: [Double] = []
    func resetDrawTimes() { drawTimes.removeAll() }

    override init(frame: NSRect) {
        super.init(frame: frame)
        thumbs.countLimit = 600
        registerForDraggedTypes([.fileURL, FilesBrollEffectsLibrary.dragType])
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override var acceptsFirstResponder: Bool { false }

    var state: FilesMediaEditorState? { editor?.state }
    var tool: FilesMediaTool { state?.tool ?? .select }

    // MARK: Yerleşim

    var visibleWidth: CGFloat { enclosingScrollView?.contentView.bounds.width ?? bounds.width }
    var visibleHeight: CGFloat { enclosingScrollView?.contentSize.height ?? bounds.height }

    var fitPPS: CGFloat {
        let n = CGFloat(max(0, (project?.segments.count ?? 1) - 1))
        let avail = max(60, visibleWidth - Self.padL - Self.padR - n * Self.gap)
        return avail / CGFloat(max(total, 0.05))
    }

    var maxPPS: CGFloat { max(fitPPS * 1.5, 320) }

    /// Parçaların yerini yeniden hesapla. `keep`: soldaki görünen zaman yerinde kalsın
    func relayout(keep: Bool) {
        let anchorTime = keep ? time(at: visibleRect.minX + 1) : 0
        let anchorOffset = keep ? x(for: anchorTime) - visibleRect.minX : 0
        guard let p = project else {
            segs = []
            rows = []
            total = 0
            setFrameSize(NSSize(width: visibleWidth, height: visibleHeight))
            needsDisplay = true
            return
        }
        total = max(0, p.duration.seconds)
        layoutRows()
        let fit = fitPPS
        pps = fit * CGFloat(pow(Double(maxPPS / fit), zoom))
        var out: [Seg] = []
        var t = 0.0
        var x = Self.padL
        let origKey = p.original.fileKey
        for (i, s) in p.segments.enumerated() {
            // B-roll: hız ve geçiş yarıları uygulanmış görünen süre
            let d = max(0, p.timelineDuration(at: i).seconds)
            let w = CGFloat(d) * pps
            out.append(Seg(id: s.id, index: i, start: t, dur: d, x0: x, x1: x + w, segment: s,
                           added: !p.isBroll && s.source.fileKey != origKey))
            t += d
            x += w + Self.gap
        }
        segs = out
        var width = max(visibleWidth, (out.last?.x1 ?? Self.padL) + Self.padR)
        if p.isBroll {
            // Ana izin sonundan taşan öğeler de görünsün
            let end = p.tracks.flatMap { $0.items }.map { $0.end.seconds }.max() ?? 0
            if end > total { width = max(width, xExt(for: end) + Self.padR) }
        }
        let height = visibleHeight
        setFrameSize(NSSize(width: width.rounded(.up), height: height))
        if keep, let clip = enclosingScrollView?.contentView {
            let nx = max(0, min(width - visibleWidth, self.x(for: anchorTime) - anchorOffset))
            clip.scroll(to: NSPoint(x: nx, y: 0))
            enclosingScrollView?.reflectScrolledClipView(clip)
        }
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
        header?.needsDisplay = true
    }

    /// B-roll satırları: yeni görüntü katmanı yeri, görüntü katmanları (üstteki en üstte), ana iz, geçiş sesleri,
    /// ses katmanları, yeni ses katmanı yeri
    private func layoutRows() {
        guard let p = project, p.isBroll else {
            rows = []
            contentHeight = 0
            vScroll = 0
            return
        }
        typealias M = RowMetrics
        var out: [Row] = []
        var y = Self.rulerH + M.top
        func add(_ k: RowKind, _ h: CGFloat) { out.append(Row(kind: k, y: y, h: h)); y += h + M.gap }
        add(.newVideo, M.slot)
        for t in p.videoTracks.reversed() { add(.video(t.id), M.video) }
        add(.main, M.main)
        add(.sfx, M.sfx)
        for t in p.audioTracks { add(.audio(t.id), M.audio) }
        add(.newAudio, M.slot)
        rows = out
        contentHeight = y - M.gap + M.bottom
        vScroll = max(0, min(vScroll, maxVScroll))
        // Yükseklik küçüldüyse (ayraç) ana iz görünür kalsın
        let vh = visibleHeight
        if vh < lastRowsHeight, let main = out.first(where: { $0.kind == .main }), main.y + main.h - vScroll > vh {
            vScroll = max(0, min(maxVScroll, main.y + main.h + M.bottom - vh))
        }
        lastRowsHeight = vh
    }

    /// İçerik yüksekliği: satırların hepsi görünsün diye gereken (sıradan projede 0)
    static func brollContentHeight(videoTracks v: Int, audioTracks a: Int) -> CGFloat {
        typealias M = RowMetrics
        let rows = M.slot * 2 + M.main + M.sfx + CGFloat(v) * M.video + CGFloat(a) * M.audio
        let gaps = CGFloat(v + a + 3) * M.gap
        return rulerH + M.top + rows + gaps + M.bottom
    }

    var maxVScroll: CGFloat { max(0, contentHeight - visibleHeight) }
    var canScrollRows: Bool { isBroll && maxVScroll > 0.5 }

    func scrollRows(by dy: CGFloat) {
        let n = max(0, min(maxVScroll, vScroll + dy))
        guard n != vScroll else { return }
        vScroll = n
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
        header?.needsDisplay = true
    }

    /// Satırın görünen dikdörtgeni (belge koordinatı)
    func rowRect(_ r: Row) -> NSRect { NSRect(x: 0, y: r.y - vScroll, width: bounds.width, height: r.h) }

    func row(_ k: RowKind) -> Row? { rows.first { $0.kind == k } }

    func row(at y: CGFloat) -> Row? {
        rows.first { y >= $0.y - vScroll - RowMetrics.gap / 2 && y < $0.y - vScroll + $0.h + RowMetrics.gap / 2 }
    }

    func projectChanged() {
        refreshSFXSpans()
        // Sürüklerken düzenleme dışarıdan değiştiyse (ör. geri al) sürükleme tümüyle biter: sürüklemenin kendi
        // değişikliği bırakınca yazılır, o sırada drag zaten .none
        cancelDragForExternalChange()
        trimPreview = nil
        slipPreview = nil
        itemPreview = nil
        insertionIndex = nil
        dropTarget = nil
        dragWidth = 0
        relayout(keep: true)
        purgeClipThumbs()
    }

    func cancelDragForExternalChange() {
        switch drag {
        case .none, .scrub: return
        case .slip, .item(_, .slip, _): editor?.slipPreviewEnded()
        default: break
        }
        drag = .none
        NSCursor.arrow.set()
        needsDisplay = true
    }

    func setZoom(_ z: Double) {
        guard z != zoom else { return }
        // Çapa: sıkıştırmada farenin altı, değilse görünüyorsa oynatma başı, yoksa görünen ortası
        let vr = visibleRect
        let ph = x(for: playhead.seconds)
        let ax = zoomAnchor ?? (vr.minX...vr.maxX ~= ph ? ph : vr.midX)
        zoomAnchor = nil
        let at = time(at: ax)
        let offset = ax - vr.minX
        zoom = z
        relayout(keep: false)
        if let clip = enclosingScrollView?.contentView {
            let nx = max(0, min(frame.width - visibleWidth, x(for: at) - offset))
            clip.scroll(to: NSPoint(x: nx, y: 0))
            enclosingScrollView?.reflectScrolledClipView(clip)
        }
    }

    /// Oynarken oynatma başı görünen alandan çıkarsa sayfa kaydır
    func follow(_ t: CMTime) {
        guard state?.isPlaying == true, case .none = drag else { return }
        let px = x(for: t.seconds)
        let vr = visibleRect
        guard px > vr.maxX - 16 || px < vr.minX else { return }
        if let clip = enclosingScrollView?.contentView {
            let nx = max(0, min(frame.width - visibleWidth, px - 40))
            clip.scroll(to: NSPoint(x: nx, y: 0))
            enclosingScrollView?.reflectScrolledClipView(clip)
        }
    }

    /// Çizelge zamanının x konumu
    func x(for t: Double) -> CGFloat {
        guard let first = segs.first else { return Self.padL }
        if t <= 0 { return first.x0 }
        for s in segs where t <= s.start + s.dur { return s.x0 + CGFloat(t - s.start) * pps }
        return segs.last!.x1
    }

    /// x konumundaki çizelge zamanı
    func time(at x: CGFloat) -> Double {
        guard !segs.isEmpty else { return 0 }
        for s in segs where x < s.x1 + Self.gap / 2 {
            return s.start + min(s.dur, max(0, Double((x - s.x0) / pps)))
        }
        return total
    }

    /// Ana izin sonundan öteye de uzanan x (katman öğeleri)
    func xExt(for t: Double) -> CGFloat {
        guard let last = segs.last, t > total else { return x(for: t) }
        return last.x1 + CGFloat(t - total) * pps
    }

    /// Ana izin sonundan öteye de uzanan zaman
    func timeExt(at x: CGFloat) -> Double {
        guard let last = segs.last, x > last.x1 else { return time(at: x) }
        return total + Double((x - last.x1) / pps)
    }

    var trackRect: NSRect {
        if let r = row(.main) { return rowRect(r) }
        return NSRect(x: 0, y: Self.rulerH + 6, width: bounds.width, height: max(20, bounds.height - Self.rulerH - 6 - 14))
    }

    func blockRect(_ s: Seg) -> NSRect {
        let t = trackRect
        return NSRect(x: s.x0, y: t.minY, width: max(2, s.x1 - s.x0), height: t.height)
    }

    var startPlusRect: NSRect {
        let t = trackRect
        return NSRect(x: Self.padL / 2 - 12, y: t.midY - 12, width: 24, height: 24)
    }

    var endPlusRect: NSRect {
        let t = trackRect
        let x = (segs.last?.x1 ?? Self.padL) + Self.padR / 2
        return NSRect(x: x - 12, y: t.midY - 12, width: 24, height: 24)
    }

    /// x'e en yakın sınır (0: en baş, parça sayısı: en son)
    func nearestBoundary(_ x: CGFloat) -> Int {
        guard !segs.isEmpty else { return 0 }
        var best = 0
        var bestD = CGFloat.greatestFiniteMagnitude
        for i in 0...segs.count {
            let bx = boundaryX(i)
            let d = abs(bx - x)
            if d < bestD { bestD = d; best = i }
        }
        return best
    }

    func boundaryX(_ i: Int) -> CGFloat {
        guard !segs.isEmpty else { return Self.padL }
        if i <= 0 { return segs[0].x0 - Self.gap / 2 }
        if i >= segs.count { return segs.last!.x1 + Self.gap / 2 }
        return segs[i - 1].x1 + Self.gap / 2
    }

    // MARK: Önbellek ve istekler

    func teardown() {
        closed = true
        tasks.values.forEach { $0.cancel() }
        tasks.removeAll()
        waveTask?.cancel()
        waveTask = nil
        queue.removeAll()
        inFlight.removeAll()
        thumbs.removeAllObjects()
        clipThumbGroups.removeAll()
        clipThumbFallback.removeAll()
        wave = []
        peaks = [:]
        project = nil
        unregisterDraggedTypes()
    }

    var pendingWork: Int { tasks.count + (waveTask == nil ? 0 : 1) }

    private func thumbKey(_ s: MediaSegment, sourceSeconds: Double) -> String {
        "\(s.source.path)|\(Int((sourceSeconds * 20).rounded()))"
    }

    /// B-roll ana parçasının döşeme kümesi: kimlik, kırpma / çevirme anahtarı ve zamanlamayı belirleyenler
    func clipThumbGroup(_ s: Seg) -> String {
        guard let p = project else { return "" }
        let r = s.segment.range
        let inT = p.spans.indices.contains(s.index) ? p.spans[s.index].inT.seconds : 0
        let speed = s.segment.clip.map { "\($0.speed)" } ?? ""
        return "c|\(s.id)|\(p.thumbnailLookKey(s.id))|\(Int((r.start.seconds * 600).rounded()))|\(Int((r.duration.seconds * 600).rounded()))|\(Int((inT * 600).rounded()))|\(speed)"
    }

    /// Ulaşılamayan kümelerin döşemelerini at (parça silindi, görünüşü ya da zamanlaması değişti). Görünüş
    /// değişirken (sürükleme) atılmaz; yedek olarak çizilenler kalır
    func purgeClipThumbs() {
        guard !deferLookThumbs, let p = project, p.isBroll else { return }
        let valid = Set(segs.map { clipThumbGroup($0) })
        let ids = Set(p.segments.map { $0.id.uuidString })
        clipThumbFallback = clipThumbFallback.filter { ids.contains(String($0.key.split(separator: "|").first ?? "")) }
        let keep = Set(clipThumbFallback.values)
        for (g, keys) in clipThumbGroups where !valid.contains(g) {
            let left = keys.filter { keep.contains($0) }
            for k in keys where !keep.contains(k) { thumbs.removeObject(forKey: k as NSString) }
            clipThumbGroups[g] = left.isEmpty ? nil : left
        }
    }

    /// Deneme düzeneği: önbellekteki ana parça döşemesi sayısı
    var clipThumbCount: Int { clipThumbGroups.values.reduce(0) { $0 + $1.count } }

    /// Kaynak dosyadan alınan küçük resmin anahtarı (kaydırma önizlemesi ve katman öğeleri)
    func sourceThumbKey(_ url: URL, seconds: Double, height: CGFloat) -> String {
        "src|\(Int(height))|\(url.path)|\(Int((seconds * 20).rounded()))"
    }

    private func requestClipThumb(key: String, group: String, clip: UUID, time: Double, x: CGFloat) {
        guard !closed, !inFlight.contains(key), let p = project else { return }
        inFlight.insert(key)
        queue.append(ThumbRequest(key: key, time: time, x: x, rev: p.revision, source: nil, height: thumbHeight, clip: clip, group: group))
        pump()
    }

    private func requestThumb(key: String, time: Double, x: CGFloat) {
        guard !closed, !inFlight.contains(key), let p = project else { return }
        inFlight.insert(key)
        queue.append(ThumbRequest(key: key, time: time, x: x, rev: p.revision, source: nil, height: thumbHeight))
        pump()
    }

    /// Kaynak dosyanın `seconds` anındaki küçük resmi (görünür yükseklik `height`)
    func requestSourceThumb(key: String, url: URL, seconds: Double, x: CGFloat, height: CGFloat) {
        guard !closed, !inFlight.contains(key), let p = project else { return }
        inFlight.insert(key)
        queue.append(ThumbRequest(key: key, time: seconds, x: x, rev: p.revision, source: url, height: height))
        pump()
    }

    /// En yeni istek önce (son kaydırılan yer); görünmeyen ya da eski düzenlemeye ait istek atlanır
    private func pump() {
        guard let p = project else { return }
        let scale = window?.backingScaleFactor ?? 2
        while workers < 2, let r = queue.popLast() {
            let vr = visibleRect.insetBy(dx: -max(tileWidth, 80), dy: 0)
            // Kaynaktan alınanlar düzenlemeden bağımsızdır
            let current = r.source != nil || r.rev == p.revision || (r.clip.map { c in p.segments.contains { $0.id == c } } ?? false)
            guard current, r.x >= vr.minX, r.x <= vr.maxX else { inFlight.remove(r.key); continue }
            workers += 1
            thumbRequests += 1
            let id = UUID()
            let h = max(24, r.height * scale)
            tasks[id] = Task { [weak self, weak p] in
                let img: CGImage?
                if let c = r.clip {
                    img = await p?.clipThumbnail(c, at: CMTime(seconds: r.time, preferredTimescale: 6000), maxHeight: h)
                } else if let u = r.source {
                    img = await p?.sourceThumbnail(u, at: CMTime(seconds: r.time, preferredTimescale: 6000), maxHeight: h)
                } else {
                    img = await p?.thumbnail(at: CMTime(seconds: r.time, preferredTimescale: 600), maxHeight: h)
                }
                guard let self else { return }
                self.tasks[id] = nil
                self.workers -= 1
                guard !self.closed else { return }
                self.inFlight.remove(r.key)
                if let img {
                    self.thumbs.setObject(FilesMediaThumb(img), forKey: r.key as NSString)
                    if let g = r.group { self.clipThumbGroups[g, default: []].insert(r.key) }
                }
                self.setNeedsDisplay(self.visibleRect)
                self.pump()
                // Yeni görünüşün döşemeleri geldi: yedek olarak tutulan eskiler (çizildikten sonra) atılır
                if r.group != nil, self.workers == 0, self.queue.isEmpty {
                    DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { self?.purgeClipThumbs() } }
                }
            }
        }
        if queue.count > 96 {
            let drop = queue.count - 96
            queue.prefix(drop).forEach { inFlight.remove($0.key) }
            queue.removeFirst(drop)
        }
    }

    /// Kaynağın tepe değerleri (bir kez istenir; gelince yeniden çizilir)
    func peaksFor(_ url: URL) -> MediaPeaks? {
        if let pk = peaks[url] { return pk }
        guard !closed, let p = project, !peakRequests.contains(url) else { return nil }
        peakRequests.insert(url)
        Task { [weak self, weak p] in
            let pk = await p?.peaks(for: url)
            guard let self, !self.closed else { return }
            if let pk { self.peaks[url] = pk }
            self.needsDisplay = true
        }
        return nil
    }

    /// Dalga biçimi: düzenleme başına, yaklaşık 2 nokta başına bir değer
    private func ensureWave() {
        guard let p = project, waveTask == nil, !closed else { return }
        let content = (segs.last?.x1 ?? 0) - Self.padL
        let want = min(8000, max(64, Int(content / 2)))
        if waveRev == p.revision, waveBuckets > 0, abs(Double(want - waveBuckets)) / Double(want) < 0.3 { return }
        let rev = p.revision
        waveRequests += 1
        waveTask = Task { [weak self, weak p] in
            let w = await p?.waveform(buckets: want) ?? []
            guard let self else { return }
            self.waveTask = nil
            guard !self.closed, let p, p.revision == rev else {
                if !(self.closed) { self.needsDisplay = true }
                return
            }
            self.wave = w
            self.waveRev = rev
            self.waveBuckets = want
            self.setNeedsDisplay(self.trackRect.intersection(self.visibleRect))
        }
    }

    private var aspect: CGFloat {
        let s = project?.renderSize ?? .zero
        return s.width > 0 && s.height > 0 ? s.width / s.height : 16.0 / 9.0
    }

    private var isVideo: Bool { project?.kind == .video }

    private var filmRect: (CGFloat, CGFloat) {
        let t = trackRect
        let top = t.minY + Self.stripH
        let h = isVideo ? ((t.height - Self.stripH) * 0.6).rounded() : 0
        return (top, h)
    }

    private var thumbHeight: CGFloat { filmRect.1 }
    private var tileWidth: CGFloat { max(24, (thumbHeight * aspect).rounded()) }
    var canvasAspect: CGFloat { aspect }

    // MARK: Renkler

    var p: FilesPalette { palette }
    var addedTint: NSColor {
        p.theme == .glass ? NSColor(srgbRed: 0.30, green: 0.78, blue: 0.95, alpha: 1)
                          : NSColor(srgbRed: 0.22, green: 0.72, blue: 0.68, alpha: 1)
    }
    private var playheadColor: NSColor { p.dark ? .white : NSColor(white: 0.08, alpha: 1) }
    var radius: CGFloat {
        switch p.theme {
        case .windows: return 4
        case .glass: return 8
        case .finder: return 5
        case .missing: return 6
        }
    }

    // MARK: Çizim

    override func draw(_ dirtyRect: NSRect) {
        guard project != nil else { return }
        let t0 = CACurrentMediaTime()
        defer {
            drawTimes.append((CACurrentMediaTime() - t0) * 1000)
            if drawTimes.count > 200 { drawTimes.removeFirst(drawTimes.count - 200) }
        }
        if isBroll { drawBroll(dirtyRect); return }
        drawRuler(dirtyRect)
        let track = trackRect
        for s in segs {
            let r = blockRect(s)
            guard r.insetBy(dx: -4, dy: 0).intersects(dirtyRect) else { continue }
            drawSegment(s, rect: r, dirty: dirtyRect)
        }
        drawPlus(startPlusRect)
        drawPlus(endPlusRect)
        drawSelection(track)
        drawTrimPreview(track)
        drawSlipPreview(track)
        drawReorder(track)
        if let i = insertionIndex { drawInsertion(boundaryX(i), track) }
        drawPlayhead()
        ensureWave()
    }

    /// B-roll: satırlar (cetvelin altında kırpılır), sonra cetvel, yazılar ve oynatma başı
    private func drawBroll(_ dirty: NSRect) {
        let track = trackRect
        let rowsArea = NSRect(x: dirty.minX, y: Self.rulerH, width: dirty.width, height: max(0, bounds.height - Self.rulerH))
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: rowsArea).addClip()
        drawRowBands(dirty)
        for s in segs {
            let r = blockRect(s)
            guard r.insetBy(dx: -4, dy: 0).intersects(dirty) else { continue }
            drawSegment(s, rect: r, dirty: dirty)
        }
        drawTransitions(dirty)
        drawPlus(startPlusRect)
        drawPlus(endPlusRect)
        drawSFXRow(dirty)
        drawLayerItems(dirty)
        drawItemDrag(dirty)
        drawDropTarget()
        drawSelectionBand(track)
        drawReorder(track)
        if let i = insertionIndex { drawInsertion(boundaryX(i), track) }
        NSGraphicsContext.restoreGraphicsState()
        drawRuler(dirty)
        drawSelectionPill()
        drawTrimPreview(track)
        drawSlipPreview(track)
        drawItemReadout()
        drawSnapLine()
        drawRowScroller()
        drawPlayhead()
        ensureWave()
    }

    private func drawRuler(_ dirty: NSRect) {
        let h = Self.rulerH
        if isBroll {
            // Satırlar altından kayar: cetvel zemini opak
            (p.dark ? NSColor(white: 0.10, alpha: 0.97) : NSColor(white: 0.97, alpha: 0.98)).setFill()
            NSRect(x: dirty.minX, y: 0, width: dirty.width, height: h).fill()
        }
        p.nsFG.withAlphaComponent(p.dark ? 0.035 : 0.03).setFill()
        NSRect(x: dirty.minX, y: 0, width: dirty.width, height: h).fill()
        p.nsFG.withAlphaComponent(p.dark ? 0.10 : 0.10).setFill()
        NSRect(x: dirty.minX, y: h - 1, width: dirty.width, height: 1).fill()
        guard total > 0 else { return }
        let steps: [Double] = [0.1, 0.2, 0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 900, 1800, 3600]
        let major = steps.first { $0 * Double(pps) >= 64 } ?? 3600
        let minor = major / (major == 15 || major == 0.2 || major == 2 || major == 120 ? 4 : 5)
        let showMinor = minor * Double(pps) >= 7
        let t0 = max(0, time(at: dirty.minX - 60))
        let t1 = min(total, time(at: dirty.maxX + 60))
        let attr: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .medium),
            .foregroundColor: p.nsFG.withAlphaComponent(p.dark ? 0.55 : 0.55)]
        let tick = p.nsFG.withAlphaComponent(p.dark ? 0.30 : 0.28)
        let unit = showMinor ? minor : major
        var k = (t0 / unit).rounded(.down)
        while k * unit <= t1 + 0.0001 {
            let t = k * unit
            let isMajor = abs((t / major).rounded() - t / major) < 0.0001
            let px = x(for: t).rounded() + 0.5
            tick.setFill()
            NSRect(x: px - 0.5, y: isMajor ? h - 9 : h - 5, width: 1, height: isMajor ? 8 : 4).fill()
            if isMajor {
                let label = major < 1 ? Self.shortLabel(t, tenths: true) : Self.shortLabel(t, tenths: false)
                (label as NSString).draw(at: NSPoint(x: px + 3, y: 3), withAttributes: attr)
            }
            k += 1
        }
    }

    /// Cetvel yazısı: "0:05", "1:30", kısa adımda "0:01.5"
    static func shortLabel(_ t: Double, tenths: Bool) -> String {
        let total = Int((t * 10).rounded())
        let tn = total % 10, s = (total / 10) % 60, m = (total / 600) % 60, h = total / 36000
        var out = h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
        if tenths { out += ".\(tn)" }
        return out
    }

    private func drawSegment(_ s: Seg, rect r: NSRect, dirty: NSRect) {
        let path = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
        let selected = state?.selectedID == s.id
        let base: NSColor = s.added ? addedTint.withAlphaComponent(p.dark ? 0.22 : 0.20)
                                    : p.nsFG.withAlphaComponent(p.dark ? 0.09 : 0.06)
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        base.setFill()
        r.fill()
        // Üst şerit: tutamaç + ad (eklenen dosya) ya da süre
        let strip = NSRect(x: r.minX, y: r.minY, width: r.width, height: Self.stripH)
        (s.added ? addedTint.withAlphaComponent(p.dark ? 0.38 : 0.32) : p.nsFG.withAlphaComponent(p.dark ? 0.07 : 0.05)).setFill()
        strip.fill()
        drawStripLabel(s, strip)
        let (filmTop, filmH) = filmRect
        if isVideo, filmH > 0 {
            drawFilmstrip(s, top: filmTop, height: filmH, rect: r, dirty: dirty)
        }
        let waveTop = filmTop + filmH + (filmH > 0 ? 1 : 0)
        let lower = NSRect(x: r.minX, y: waveTop, width: r.width, height: r.maxY - waveTop)
        if isBroll { drawBrollInfo(s, lower) }
        else if let sp = slipPreview, sp.id == s.id { drawSlipWave(s, lower, delta: sp.delta, dirty: dirty) }
        else { drawWave(s, lower, dirty: dirty) }
        NSGraphicsContext.restoreGraphicsState()
        // Kenar
        if selected {
            p.nsAccent.setStroke()
            let sp = NSBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), xRadius: radius - 1, yRadius: radius - 1)
            sp.lineWidth = 2
            sp.stroke()
        } else {
            (s.added ? addedTint.withAlphaComponent(0.55) : p.nsFG.withAlphaComponent(p.dark ? 0.12 : 0.14)).setStroke()
            let sp = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
            sp.lineWidth = 1
            sp.stroke()
        }
        if isBroll, let clip = s.segment.clip { drawLookMarks(clip.effects, id: s.id, rect: r, top: Self.stripH) }
    }

    private func drawStripLabel(_ s: Seg, _ strip: NSRect) {
        guard strip.width > 14 else { return }
        // Tutamaç: 2 × 3 nokta
        p.nsFG.withAlphaComponent(0.45).setFill()
        for c in 0..<2 {
            for rr in 0..<3 {
                NSBezierPath(ovalIn: NSRect(x: strip.minX + 6 + CGFloat(c) * 3.5, y: strip.minY + 3.5 + CGFloat(rr) * 3, width: 2, height: 2)).fill()
            }
        }
        guard strip.width > 40 else { return }
        let text: String
        if isBroll {
            // B-roll: parçanın kendi süresi (hızdan sonra, geçiş payı düşülmeden), Süre çipiyle aynı biçimde
            let own = project.flatMap { $0.spans.indices.contains(s.index) ? $0.spans[s.index].content.seconds : nil } ?? s.dur
            text = s.segment.source.lastPathComponent + " · " + FilesBrollBar.seconds(own)
        } else {
            text = s.added ? s.segment.source.lastPathComponent + " · " + FilesMediaEditor.clock(s.dur, centis: false)
                           : FilesMediaEditor.clock(s.dur)
        }
        let attr: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 9.5, weight: .semibold),
            .foregroundColor: p.nsFG.withAlphaComponent(s.added ? 0.9 : 0.62)]
        let tr = NSRect(x: strip.minX + 17, y: strip.minY + 1.5, width: strip.width - 22, height: Self.stripH - 2)
        (text as NSString).draw(with: tr, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attr)
    }

    private func drawFilmstrip(_ s: Seg, top: CGFloat, height: CGFloat, rect r: NSRect, dirty: NSRect) {
        let tw = tileWidth
        let lo = max(r.minX, dirty.minX), hi = min(r.maxX, dirty.maxX)
        guard hi > lo else { return }
        var i = Int(((lo - r.minX) / tw).rounded(.down))
        let placeholder = p.nsFG.withAlphaComponent(p.dark ? 0.05 : 0.05)
        let ctx = NSGraphicsContext.current?.cgContext
        // Kaydırılan parça: döşemeler kaynaktan, kaymış zamanla
        let slip = slipPreview.flatMap { $0.id == s.id ? $0.delta : nil }
        let k = sourcePerTimeline(s)
        // B-roll: parçanın kendi karesi ve kırpma / çevirmesi (geçiş örtüşmesinde de); sıradan projede kaynaktan
        let group: String? = isBroll && s.segment.clip != nil ? clipThumbGroup(s) : nil
        while true {
            let tx = r.minX + CGFloat(i) * tw
            if tx >= hi { break }
            let tile = NSRect(x: tx, y: top, width: tw, height: height)
            let off = min(max(0, s.dur - 0.01), Double((CGFloat(i) * tw + tw / 2) / pps))
            let key: String
            if let slip {
                let srcT = s.segment.range.start.seconds + slip + off * k
                key = sourceThumbKey(s.segment.source, seconds: srcT, height: height)
                if thumbs.object(forKey: key as NSString) == nil {
                    requestSourceThumb(key: key, url: s.segment.source, seconds: srcT, x: tx, height: height)
                }
            } else if let g = group {
                key = g + "|\(Int((off * 20).rounded()))"
            } else {
                let src = s.segment.range.start.seconds + off
                key = thumbKey(s.segment, sourceSeconds: src)
            }
            let base = "\(s.id.uuidString)|\(Int((off * 20).rounded()))"
            if let th = thumbs.object(forKey: key as NSString), let ctx {
                drawImage(th.image, in: tile, ctx: ctx)
                if group != nil, slip == nil { clipThumbFallback[base] = key }
            } else if group != nil, slip == nil, let fk = clipThumbFallback[base], let th = thumbs.object(forKey: fk as NSString), let ctx {
                // Görünüş değişti: yenisi gelene dek (sürüklerken bırakılana dek) eskisi
                drawImage(th.image, in: tile, ctx: ctx)
                if !deferLookThumbs, let g = group { requestClipThumb(key: key, group: g, clip: s.id, time: s.start + off, x: tx) }
            } else {
                placeholder.setFill()
                tile.insetBy(dx: 0.5, dy: 0).fill()
                if slip == nil {
                    if let g = group { if !deferLookThumbs { requestClipThumb(key: key, group: g, clip: s.id, time: s.start + off, x: tx) } }
                    else { requestThumb(key: key, time: s.start + off, x: tx) }
                }
            }
            i += 1
        }
        // Döşemeler arası ince çizgi
        NSColor.black.withAlphaComponent(0.25).setFill()
        var kk = Int(((lo - r.minX) / tw).rounded(.down)) + 1
        while r.minX + CGFloat(kk) * tw < hi {
            NSRect(x: r.minX + CGFloat(kk) * tw, y: top, width: 0.5, height: height).fill()
            kk += 1
        }
    }

    /// Çevrilmiş görünüm: resmi dik çiz, döşemeyi doldurarak (taşan kırpılır)
    func drawImage(_ image: CGImage, in tile: NSRect, ctx: CGContext) {
        let iw = CGFloat(image.width), ih = CGFloat(image.height)
        let sc = max(tile.width / iw, tile.height / ih)
        let dw = iw * sc, dh = ih * sc
        ctx.saveGState()
        ctx.clip(to: tile)
        ctx.translateBy(x: tile.midX, y: tile.midY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: -dw / 2, y: -dh / 2, width: dw, height: dh))
        ctx.restoreGState()
    }

    private func drawWave(_ s: Seg, _ wr: NSRect, dirty: NSRect) {
        guard wr.height > 4 else { return }
        let lo = max(wr.minX + 2, dirty.minX), hi = min(wr.maxX - 2, dirty.maxX)
        guard hi > lo else { return }
        let mid = wr.midY
        let usable = wr.height - 6
        let color = s.added ? addedTint.withAlphaComponent(0.95) : p.nsFG.withAlphaComponent(p.dark ? 0.55 : 0.45)
        color.setFill()
        let path = NSBezierPath()
        let n = wave.count
        let fresh = waveRev == project?.revision && n > 0
        var px = (lo / 2).rounded(.down) * 2
        while px < hi {
            var v: CGFloat = 0.02
            if fresh, total > 0 {
                let t0 = s.start + Double((px - s.x0) / pps)
                let t1 = s.start + Double((px + 2 - s.x0) / pps)
                let a = max(0, min(n - 1, Int(t0 / total * Double(n))))
                let b = max(a, min(n - 1, Int(t1 / total * Double(n))))
                var m: Float = 0
                for k in a...b { m = max(m, wave[k]) }
                v = max(0.02, CGFloat(m))
            }
            let h = max(1, v * usable)
            path.appendRect(NSRect(x: px, y: mid - h / 2, width: 1.2, height: h))
            px += 2
        }
        path.fill()
    }

    /// Kaydırılan parçanın dalga biçimi: kaynağın tepe değerlerinden, kaymış aralıkla
    private func drawSlipWave(_ s: Seg, _ wr: NSRect, delta: Double, dirty: NSRect) {
        guard let pk = peaksFor(s.segment.source) else { drawWave(s, wr, dirty: dirty); return }
        let start = s.segment.range.start.seconds + delta
        drawPeaks(pk, sourceStart: start, sourcePerPoint: Double(1 / pps), originX: s.x0, rect: wr, dirty: dirty,
                  color: s.added ? addedTint.withAlphaComponent(0.95) : p.nsFG.withAlphaComponent(p.dark ? 0.55 : 0.45))
    }

    /// Tepe değerlerinden dalga biçimi: `originX` noktası kaynağın `sourceStart` anı
    func drawPeaks(_ pk: MediaPeaks, sourceStart: Double, sourcePerPoint: Double, originX: CGFloat, rect wr: NSRect,
                   dirty: NSRect, color: NSColor) {
        guard wr.height > 4 else { return }
        let lo = max(wr.minX + 2, dirty.minX), hi = min(wr.maxX - 2, dirty.maxX)
        guard hi > lo, !pk.peaks.isEmpty else { return }
        let mid = wr.midY
        let usable = wr.height - 6
        color.setFill()
        let path = NSBezierPath()
        let n = pk.peaks.count
        var px = (lo / 2).rounded(.down) * 2
        while px < hi {
            let s0 = sourceStart + Double(px - originX) * sourcePerPoint
            let s1 = s0 + 2 * sourcePerPoint
            let a = max(0, min(n - 1, Int(s0 * pk.binsPerSecond)))
            let b = max(a, min(n - 1, Int(s1 * pk.binsPerSecond)))
            var m: Float = 0
            if s1 > 0 { for k in a...b { m = max(m, pk.peaks[k]) } }
            let h = max(1, max(0.02, CGFloat(m)) * usable)
            path.appendRect(NSRect(x: px, y: mid - h / 2, width: 1.2, height: h))
            px += 2
        }
        path.fill()
    }

    private func drawPlus(_ r: NSRect) {
        guard r.intersects(visibleRect) else { return }
        let circle = NSBezierPath(ovalIn: r)
        p.nsFG.withAlphaComponent(p.dark ? 0.09 : 0.06).setFill()
        circle.fill()
        p.nsFG.withAlphaComponent(p.dark ? 0.18 : 0.16).setStroke()
        circle.lineWidth = 1
        circle.stroke()
        p.nsFG.withAlphaComponent(0.75).setFill()
        NSRect(x: r.midX - 5, y: r.midY - 0.75, width: 10, height: 1.5).fill()
        NSRect(x: r.midX - 0.75, y: r.midY - 5, width: 1.5, height: 10).fill()
    }

    var selectionRect: NSRect? {
        guard let sel = state?.selection, sel.duration.seconds > 0 else { return nil }
        let a = x(for: sel.start.seconds), b = x(for: sel.end.seconds)
        let t = trackRect
        return NSRect(x: a, y: t.minY, width: max(1, b - a), height: t.height)
    }

    private func drawSelection(_ track: NSRect) {
        drawSelectionBand(track)
        drawSelectionPill()
    }

    private func drawSelectionBand(_ track: NSRect) {
        guard let r = selectionRect else { return }
        p.nsAccent.withAlphaComponent(p.dark ? 0.22 : 0.18).setFill()
        r.fill(using: .sourceOver)
        p.nsAccent.setFill()
        // Kenar çizgileri ve tutamaçlar
        NSRect(x: r.minX - 1, y: r.minY - 3, width: 2, height: r.height + 6).fill()
        NSRect(x: r.maxX - 1, y: r.minY - 3, width: 2, height: r.height + 6).fill()
        for hx in [r.minX, r.maxX] {
            NSBezierPath(roundedRect: NSRect(x: hx - 4, y: r.minY - 4, width: 8, height: 16), xRadius: 2.5, yRadius: 2.5).fill()
        }
        NSRect(x: r.minX, y: r.minY - 1, width: r.width, height: 1.5).fill()
        NSRect(x: r.minX, y: r.maxY - 0.5, width: r.width, height: 1.5).fill()
    }

    private func drawSelectionPill() {
        guard let r = selectionRect, let sel = state?.selection else { return }
        // Uzunluk: cetvelde hap
        drawPill(FilesMediaEditor.length(sel.duration.seconds), centerX: r.midX, clampToVisible: true)
    }

    /// Cetveldeki vurgu renkli hap
    func drawPill(_ text: String, centerX: CGFloat, clampToVisible: Bool = false) {
        let attr: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: (p.theme == .windows && p.dark) ? NSColor.black : NSColor.white]
        let sz = (text as NSString).size(withAttributes: attr)
        let pw = sz.width + 12
        var px = centerX - pw / 2
        if clampToVisible { px = min(max(px, visibleRect.minX + 2), visibleRect.maxX - pw - 2) }
        let pill = NSRect(x: px, y: 3, width: pw, height: 16)
        p.nsAccent.setFill()
        NSBezierPath(roundedRect: pill, xRadius: 8, yRadius: 8).fill()
        (text as NSString).draw(at: NSPoint(x: pill.minX + 6, y: pill.minY + (16 - sz.height) / 2), withAttributes: attr)
    }

    private func drawTrimPreview(_ track: NSRect) {
        guard case .trim(let s, let left, _) = drag, let tp = trimPreview, tp.id == s.id else { return }
        let orig = s.segment.range
        let r = blockRect(s)
        let edgeX: CGFloat
        // B-roll: kaynak süresi hızla bölünerek ekrana çevrilir (görselde hız 1)
        let k = CGFloat(1 / sourcePerTimeline(s))
        if left {
            let d = CGFloat((tp.range.start - orig.start).seconds) * pps * k
            edgeX = r.minX + d
            if d > 0 {
                NSColor.black.withAlphaComponent(0.45).setFill()
                NSRect(x: r.minX, y: r.minY, width: d, height: r.height).fill()
            } else if d < 0 {
                p.nsAccent.withAlphaComponent(0.25).setFill()
                NSRect(x: edgeX, y: r.minY, width: -d, height: r.height).fill()
            }
        } else {
            let d = CGFloat((tp.range.end - orig.end).seconds) * pps * k
            edgeX = r.maxX + d
            if d < 0 {
                NSColor.black.withAlphaComponent(0.45).setFill()
                NSRect(x: edgeX, y: r.minY, width: -d, height: r.height).fill()
            } else if d > 0 {
                p.nsAccent.withAlphaComponent(0.25).setFill()
                NSRect(x: r.maxX, y: r.minY, width: d, height: r.height).fill()
            }
        }
        p.nsAccent.setFill()
        NSBezierPath(roundedRect: NSRect(x: edgeX - 2, y: r.minY - 2, width: 4, height: r.height + 4), xRadius: 2, yRadius: 2).fill()
        let text = FilesMediaEditor.clock(tp.range.duration.seconds * Double(k))
        let attr: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold),
                                                   .foregroundColor: (p.theme == .windows && p.dark) ? NSColor.black : NSColor.white]
        let sz = (text as NSString).size(withAttributes: attr)
        let pill = NSRect(x: edgeX - sz.width / 2 - 6, y: 3, width: sz.width + 12, height: 16)
        NSBezierPath(roundedRect: pill, xRadius: 8, yRadius: 8).fill()
        (text as NSString).draw(at: NSPoint(x: pill.minX + 6, y: pill.minY + (16 - sz.height) / 2), withAttributes: attr)
    }

    /// Ana izde kaydırma: kaynağın iki uçta kalan kısmı ince çerçeve, kayma ve yeni giriş cetvelde
    private func drawSlipPreview(_ track: NSRect) {
        guard case .slip(let s, _) = drag, let sp = slipPreview, sp.id == s.id,
              let lim = project?.slipLimits(s.id) else { return }
        let r = blockRect(s)
        let k = sourcePerTimeline(s)
        let before = CGFloat((sp.delta - lim.lowerBound) / k) * pps
        let after = CGFloat((lim.upperBound - sp.delta) / k) * pps
        drawGhost(NSRect(x: r.minX - before, y: r.minY - 3, width: r.width + before + after, height: r.height + 6), window: r)
        let inPoint = s.segment.range.start.seconds + sp.delta
        drawPill(Self.signed(sp.delta) + "  ·  " + FilesMediaEditor.clock(inPoint), centerX: r.midX, clampToVisible: true)
    }

    /// Kaynağın tamamı: kesik çizgili çerçeve; kullanılan pencere vurgulu
    func drawGhost(_ g: NSRect, window r: NSRect) {
        let path = NSBezierPath(roundedRect: g, xRadius: radius + 1, yRadius: radius + 1)
        p.nsAccent.withAlphaComponent(0.10).setFill()
        path.fill()
        p.nsAccent.withAlphaComponent(0.85).setStroke()
        path.lineWidth = 1
        path.setLineDash([4, 3], count: 2, phase: 0)
        path.stroke()
        let w = NSBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), xRadius: radius - 1, yRadius: radius - 1)
        p.nsAccent.setStroke()
        w.lineWidth = 2
        w.stroke()
    }

    /// "+1,20 sn" / "−0,40 sn"
    static func signed(_ s: Double) -> String {
        let f = NumberFormatter()
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        f.minimumIntegerDigits = 1
        f.locale = AppLanguage.active.locale
        let v = abs(s) < 0.005 ? 0 : s
        let n = f.string(from: NSNumber(value: abs(v))) ?? String(format: "%.2f", abs(v))
        return (v > 0 ? "+" : (v < 0 ? "−" : "±")) + n + " " + L("sn")
    }

    private func drawReorder(_ track: NSRect) {
        guard case .reorder(let s) = drag else { return }
        let r = blockRect(s)
        NSColor.black.withAlphaComponent(0.35).setFill()
        NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
        let w = min(r.width, 180)
        let g = NSRect(x: reorderX - w / 2, y: r.minY + 6, width: w, height: r.height - 12)
        p.nsAccent.withAlphaComponent(0.28).setFill()
        let gp = NSBezierPath(roundedRect: g, xRadius: radius, yRadius: radius)
        gp.fill()
        p.nsAccent.setStroke()
        gp.lineWidth = 1.5
        gp.stroke()
    }

    private func drawInsertion(_ bx: CGFloat, _ track: NSRect) {
        p.nsAccent.setFill()
        NSBezierPath(roundedRect: NSRect(x: bx - 1.5, y: track.minY - 4, width: 3, height: track.height + 8), xRadius: 1.5, yRadius: 1.5).fill()
        NSBezierPath(ovalIn: NSRect(x: bx - 5, y: track.minY - 10, width: 10, height: 10)).fill()
    }

    private func drawPlayhead() {
        let px = x(for: playhead.seconds).rounded() + 0.5
        guard px >= visibleRect.minX - 10, px <= visibleRect.maxX + 10 else { return }
        playheadColor.setFill()
        NSRect(x: px - 0.75, y: 2, width: 1.5, height: bounds.height - 6).fill()
        let knob = NSBezierPath()
        knob.move(to: NSPoint(x: px - 6, y: 1))
        knob.line(to: NSPoint(x: px + 6, y: 1))
        knob.line(to: NSPoint(x: px + 6, y: 10))
        knob.line(to: NSPoint(x: px, y: 16))
        knob.line(to: NSPoint(x: px - 6, y: 10))
        knob.close()
        knob.fill()
    }

    // MARK: İmleç

    override func resetCursorRects() {
        let vr = visibleRect
        let t = trackRect
        let rowsTop = isBroll ? Self.rulerH : 0
        for s in segs {
            for ex in [s.x0, s.x1] where ex > vr.minX - 6 && ex < vr.maxX + 6 {
                let r = NSRect(x: ex - 5, y: t.minY + Self.stripH, width: 10, height: t.height - Self.stripH)
                let c = NSRect(x: r.minX, y: max(r.minY, rowsTop), width: r.width, height: r.maxY - max(r.minY, rowsTop))
                if c.height > 0 { addCursorRect(c, cursor: .resizeLeftRight) }
            }
            let strip = NSRect(x: s.x0 + 6, y: max(t.minY, rowsTop), width: max(0, s.x1 - s.x0 - 12),
                               height: max(0, t.minY + Self.stripH - max(t.minY, rowsTop)))
            let visibleStrip = strip.intersection(vr)     // görünmüyorsa boş (null): addCursorRect'e verilmez
            if !visibleStrip.isEmpty, segs.count > 1 { addCursorRect(visibleStrip, cursor: .openHand) }
        }
        addCursorRect(startPlusRect, cursor: .pointingHand)
        addCursorRect(endPlusRect, cursor: .pointingHand)
        if isBroll { addLayerCursorRects(vr) }
    }

    // MARK: Fare

    /// Kenar isabeti: (parça, sol mu)
    func edgeHit(_ pt: NSPoint) -> (Seg, Bool)? {
        let t = trackRect
        guard pt.y >= t.minY + Self.stripH, pt.y <= t.maxY else { return nil }
        var best: (Seg, Bool, CGFloat)?
        for s in segs {
            for (left, ex) in [(true, s.x0), (false, s.x1)] {
                let d = abs(pt.x - ex)
                if d <= 6, best == nil || d < best!.2 { best = (s, left, d) }
            }
        }
        return best.map { ($0.0, $0.1) }
    }

    func segment(at x: CGFloat) -> Seg? { segs.first { x >= $0.x0 && x <= $0.x1 } }

    /// Kaydırma (slip) başlatılabilir mi: kaydırma aracı ya da ⌥, görüntülü / sesli kaynak (görsel değil)
    private func wantsSlip(_ event: NSEvent) -> Bool {
        tool == .slip || event.modifierFlags.contains(.option)
    }

    override func mouseDown(with event: NSEvent) {
        guard let ed = editor, project != nil, ed.state.overlay == nil else { return }
        let pt = convert(event.locationInWindow, from: nil)
        let t = trackRect
        let inMain = !isBroll || (pt.y >= max(t.minY, Self.rulerH) && pt.y <= t.maxY)
        if inMain, let i = transitionHit(pt) {
            ed.showTransitionPopover(afterIndex: i, rect: transitionRect(i), in: self)
            return
        }
        if inMain, startPlusRect.contains(pt) { ed.addClip(atStart: true); return }
        if inMain, endPlusRect.contains(pt) { ed.addClip(atStart: false); return }
        if ed.state.isPlaying, pt.y >= Self.rulerH { ed.pause() }
        // Cetvel (sıradan projede altındaki 4 nokta da); B-roll'da cetvelin altı satırlara ait (kaydırılmış bir
        // öğe orada olabilir)
        if pt.y < Self.rulerH + (isBroll ? 0 : 4) || (!isBroll && pt.y > t.maxY) {
            drag = .scrub
            ed.seek(CMTime(seconds: time(at: pt.x), preferredTimescale: 600))
            return
        }
        if isBroll, !inMain {
            layerMouseDown(pt, event)
            return
        }
        if let r = selectionRect {
            if abs(pt.x - r.minX) <= 6 { drag = .handle(isIn: true); return }
            if abs(pt.x - r.maxX) <= 6 { drag = .handle(isIn: false); return }
        }
        if let (s, left) = edgeHit(pt) {
            drag = .trim(seg: s, left: left, startX: pt.x)
            trimPreview = (s.id, s.segment.range)
            return
        }
        if let s = segment(at: pt.x) {
            let inStrip = pt.y < t.minY + Self.stripH
            if !inStrip, wantsSlip(event), project?.slipLimits(s.id) != nil {
                drag = .pendingSlip(seg: s, start: pt)
                return
            }
            drag = .pending(seg: s, start: pt, reorder: inStrip)
        } else {
            drag = .pending(seg: nil, start: pt, reorder: false)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let ed = editor, let p = project else { return }
        let pt = convert(event.locationInWindow, from: nil)
        switch drag {
        case .none:
            return
        case .scrub:
            ed.seek(CMTime(seconds: time(at: pt.x), preferredTimescale: 600))
        case .pending(let s, let start, let reorder):
            guard hypot(pt.x - start.x, pt.y - start.y) > 3 else { return }
            if reorder, let s, segs.count > 1 {
                drag = .reorder(seg: s)
                NSCursor.closedHand.set()
            } else {
                drag = .select(anchor: time(at: start.x))
            }
            mouseDragged(with: event)
            return
        case .select(let anchor):
            let tt = time(at: pt.x)
            let a = min(anchor, tt), b = max(anchor, tt)
            ed.state.selection = CMTimeRange(start: CMTime(seconds: a, preferredTimescale: 600), end: CMTime(seconds: b, preferredTimescale: 600))
        case .handle(let isIn):
            guard let sel = ed.state.selection else { return }
            let tt = CMTime(seconds: time(at: pt.x), preferredTimescale: 600)
            let minLen = CMTime(value: 1, timescale: 100)
            if isIn {
                ed.state.selection = CMTimeRange(start: min(tt, sel.end - minLen), end: sel.end)
            } else {
                ed.state.selection = CMTimeRange(start: sel.start, end: max(tt, sel.start + minLen))
            }
        case .trim(let s, let left, let startX):
            let r = trimmedRange(s, left: left, dx: pt.x - startX, frame: p.frameDuration)
            trimPreview = (s.id, r)
            // Sona doğru uzatırken belge genişlesin (kaynağın sonuna kadar görünsün)
            if !left {
                let k = CGFloat(1 / sourcePerTimeline(s))
                let edge = blockRect(s).maxX + CGFloat((r.end - s.segment.range.end).seconds) * pps * k
                ensureDragWidth(edge + Self.padR)
            }
            setNeedsDisplay(visibleRect)
        case .reorder:
            reorderX = pt.x
            insertionIndex = nearestBoundary(pt.x)
            setNeedsDisplay(visibleRect)
        case .pendingSlip(let s, let start):
            guard abs(pt.x - start.x) > 2 else { return }
            drag = .slip(seg: s, startX: start.x)
            slipPreview = (s.id, 0)
            ed.state.selectedID = s.id
            mouseDragged(with: event)
            return
        case .slip(let s, let startX):
            let d = slipDelta(s, dx: pt.x - startX)
            if slipPreview?.delta != d {
                slipPreview = (s.id, d)
                ed.slipPreviewChanged(source: s.segment.source, at: s.segment.range.start.seconds + d,
                                      fill: p.isBroll)
            }
            setNeedsDisplay(visibleRect)
            return     // kaydırırken sayfa kaymaz
        case .pendingItem, .item, .pendingEmpty:
            layerMouseDragged(pt, event)
            return
        }
        autoscroll(with: event)
    }

    /// Ana izde kaydırma: ekrandaki kayma `dx` → kaynak saniyesi (sağa sürükle = daha erken kısım; DaVinci gibi),
    /// hızla çarpılır (eğride ortalama hız), sınırlanır
    func slipDelta(_ s: Seg, dx: CGFloat) -> Double {
        guard let lim = project?.slipLimits(s.id) else { return 0 }
        let d = -Double(dx / pps) * sourcePerTimeline(s)
        return max(lim.lowerBound, min(lim.upperBound, d))
    }

    /// Sürüklerken belgeyi geçici olarak genişlet
    func ensureDragWidth(_ w: CGFloat) {
        guard w > frame.width else { return }
        dragWidth = w
        setFrameSize(NSSize(width: w.rounded(.up), height: frame.height))
    }

    /// Kırpılmış kaynak aralığı: en az bir kare; sol kenar 0'dan, sağ kenar kaynağın sonundan öteye gitmez
    func trimmedRange(_ s: Seg, left: Bool, dx: CGFloat, frame: CMTime) -> CMTimeRange {
        let orig = s.segment.range
        let minDur = max(frame.isValid && frame > .zero ? frame.seconds : 1.0 / 30, 0.05)
        // B-roll: ekrandaki kayma kaynak süresine hızla çevrilir; görselde kaynak = süre
        let d = Double(dx / pps) * sourcePerTimeline(s)
        if left {
            let ns = max(0, min(orig.end.seconds - minDur, orig.start.seconds + d))
            return CMTimeRange(start: CMTime(seconds: ns, preferredTimescale: 600), end: orig.end)
        }
        let limit = project?.source(for: s.segment)?.duration.seconds ?? orig.end.seconds
        let ne = min(max(orig.end.seconds, limit), max(orig.start.seconds + minDur, orig.end.seconds + d))
        return CMTimeRange(start: orig.start, end: CMTime(seconds: ne, preferredTimescale: 600))
    }

    override func mouseUp(with event: NSEvent) {
        guard let ed = editor else { drag = .none; return }
        let pt = convert(event.locationInWindow, from: nil)
        let d = drag
        drag = .none
        if dragWidth > 0 { dragWidth = 0; relayout(keep: true) }
        switch d {
        case .pending(let s, _, _):
            // Tık: parçayı seç (boşlukta seçimi bırak), aralık seçimini kaldır, oraya git
            ed.select(s?.id)
            ed.state.selection = nil
            ed.seek(CMTime(seconds: time(at: pt.x), preferredTimescale: 600))
        case .pendingSlip(let s, _):
            ed.select(s.id)
            ed.state.selection = nil
            ed.seek(CMTime(seconds: time(at: pt.x), preferredTimescale: 600))
        case .select:
            if let sel = ed.state.selection, sel.duration.seconds < 0.02 { ed.state.selection = nil }
        case .trim(let s, _, _):
            let tp = trimPreview
            trimPreview = nil
            if let tp, tp.id == s.id, tp.range != s.segment.range {
                ed.trim(s.id, to: tp.range)
            }
            setNeedsDisplay(visibleRect)
        case .reorder(let s):
            let target = insertionIndex
            insertionIndex = nil
            NSCursor.arrow.set()
            setNeedsDisplay(visibleRect)
            if let target, target != s.index, target != s.index + 1 {
                // Sınır sırası → taşındıktan sonraki sıra (motor parçayı önce çıkarır)
                ed.move(s.id, to: target > s.index ? target - 1 : target)
                ed.select(s.id)
            }
        case .slip(let s, _):
            let sp = slipPreview
            slipPreview = nil
            ed.slipPreviewEnded()
            setNeedsDisplay(visibleRect)
            if let sp, sp.id == s.id, abs(sp.delta) > 1e-6 { ed.slip(s.id, by: sp.delta) }
        case .pendingItem, .item, .pendingEmpty:
            layerMouseUp(pt, d)
        default:
            break
        }
    }

    override func magnify(with event: NSEvent) {
        guard let ed = editor else { return }
        zoomAnchor = convert(event.locationInWindow, from: nil).x
        ed.zoom(by: Double(event.magnification) * 0.9)
        // Değer değişmediyse (sınırda) çapa kalmasın
        DispatchQueue.main.async { MainActor.assumeIsolated { self.zoomAnchor = nil } }
    }

    /// Sağ tık menüsü: altındaki parça / öğe için
    override func menu(for event: NSEvent) -> NSMenu? {
        guard let ed = editor, project != nil, ed.state.overlay == nil else { return nil }
        return contextMenu(at: convert(event.locationInWindow, from: nil))
    }

    // MARK: Bırakma

    private func droppedURLs(_ info: NSDraggingInfo, filter: (URL) -> Bool) -> [URL] {
        let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return urls.filter(filter)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        let pt = convert(sender.draggingLocation, from: nil)
        if let k = FilesMediaStageOverlay.effectKind(sender.draggingPasteboard) { return effectDragUpdated(k, at: pt) ? .copy : [] }
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return dragUpdated(urls: urls, at: pt) ? .copy : []
    }

    /// Bırakma hedefini güncelle (deneme düzeneği de çağırır). true: bırakılabilir
    @discardableResult
    func dragUpdated(urls: [URL], at pt: NSPoint) -> Bool {
        guard project != nil, editor?.state.overlay == nil else { clearDrop(); return false }
        if isBroll, let target = layerDropTarget(at: pt) {
            let ok = urls.contains { editor?.canAddToLayer($0, kind: target.kind) ?? false }
            if !ok { clearDrop(); return false }
            if insertionIndex != nil { insertionIndex = nil }
            if target != dropTarget { dropTarget = target; setNeedsDisplay(visibleRect) }
            return true
        }
        if dropTarget != nil { dropTarget = nil; setNeedsDisplay(visibleRect) }
        guard urls.contains(where: { editor?.canInsert($0) ?? FilesMediaEditor.canEdit($0) }) else { clearDrop(); return false }
        let i = nearestBoundary(pt.x)
        if i != insertionIndex { insertionIndex = i; setNeedsDisplay(visibleRect) }
        return true
    }

    private func clearDrop() {
        if insertionIndex != nil || dropTarget != nil {
            insertionIndex = nil
            dropTarget = nil
            setNeedsDisplay(visibleRect)
        }
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        clearDrop()
        clearEffectDrop()
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pt = convert(sender.draggingLocation, from: nil)
        if let k = FilesMediaStageOverlay.effectKind(sender.draggingPasteboard) { return performEffectDrop(k, at: pt) }
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return performDrop(urls: urls, at: pt)
    }

    /// Bırak (deneme düzeneği de çağırır)
    @discardableResult
    func performDrop(urls all: [URL], at pt: NSPoint) -> Bool {
        guard let ed = editor else { clearDrop(); return false }
        if isBroll, let target = dropTarget ?? layerDropTarget(at: pt) {
            clearDrop()
            let urls = all.filter { ed.canAddToLayer($0, kind: target.kind) }
            guard !urls.isEmpty else { return false }
            ed.addToLayer(urls, kind: target.kind, track: target.track, newTrack: target.newTrack,
                          at: CMTime(seconds: target.time, preferredTimescale: 6000))
            return true
        }
        let urls = all.filter { ed.canInsert($0) }
        let i = insertionIndex ?? nearestBoundary(pt.x)
        clearDrop()
        guard !urls.isEmpty else { return false }
        ed.insert(urls, at: i)
        return true
    }

    // MARK: B-roll: geçiş işaretleri ve parça bilgisi

    var isBroll: Bool { project?.isBroll ?? false }

    /// Kaynak süresi / görünen süre (hızın ortalaması; görselde 1)
    func sourcePerTimeline(_ s: Seg) -> Double {
        guard let p = project, p.isBroll, s.segment.clip?.isStill == false, p.spans.indices.contains(s.index) else { return 1 }
        let c = p.spans[s.index].content.seconds
        return c > 0 ? s.segment.range.duration.seconds / c : 1
    }

    /// `i` ile `i + 1` arasındaki geçişin işareti
    func transitionRect(_ i: Int) -> NSRect {
        let (top, h) = filmRect
        let bx = boundaryX(i + 1)
        let cy = h > 0 ? top + h / 2 : trackRect.midY
        return NSRect(x: bx - 11, y: cy - 11, width: 22, height: 22)
    }

    func transitionHit(_ pt: NSPoint) -> Int? {
        guard isBroll, segs.count > 1 else { return nil }
        for i in 0..<(segs.count - 1) where transitionRect(i).insetBy(dx: -3, dy: -3).contains(pt) { return i }
        return nil
    }

    private static var symbolCache: [String: NSImage] = [:]

    func symbol(_ name: String, _ color: NSColor, size: CGFloat) -> NSImage? {
        let key = "\(name)#\(color.description)#\(size)"
        if let i = Self.symbolCache[key] { return i }
        guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: .semibold)) else { return nil }
        let img = NSImage(size: base.size, flipped: false) { r in
            base.draw(in: r)
            color.set()
            r.fill(using: .sourceAtop)
            return true
        }
        Self.symbolCache[key] = img
        return img
    }

    private func drawTransitions(_ dirty: NSRect) {
        guard let p = project, segs.count > 1 else { return }
        let t = trackRect
        for i in 0..<(segs.count - 1) {
            let r = transitionRect(i)
            guard r.insetBy(dx: -200, dy: 0).intersects(dirty), p.spans.indices.contains(i) else { continue }
            let span = p.spans[i]
            let kind = span.outT > .zero ? span.outKind : (p.segments[i].clip?.transition.kind ?? .cut)
            // Bindirme: geçişin iki yanı
            if span.outT > .zero {
                let half = CGFloat(span.outT.seconds / 2) * pps
                let band = NSRect(x: r.midX - half, y: t.minY + Self.stripH, width: half * 2, height: t.height - Self.stripH)
                palette.nsAccent.withAlphaComponent(palette.dark ? 0.18 : 0.13).setFill()
                NSBezierPath(roundedRect: band, xRadius: 3, yRadius: 3).fill()
            }
            let selected = editor?.popoverTransitionIndex == i
            let fill: NSColor = selected ? palette.nsAccent : (palette.dark ? NSColor(white: 0.16, alpha: 0.96) : NSColor(white: 0.98, alpha: 0.97))
            fill.setFill()
            let circle = NSBezierPath(ovalIn: r)
            circle.fill()
            (selected ? palette.nsAccent : palette.nsFG.withAlphaComponent(kind == .cut ? 0.25 : 0.45)).setStroke()
            circle.lineWidth = 1
            circle.stroke()
            let color: NSColor = selected ? .white : (kind == .cut ? palette.nsFG.withAlphaComponent(0.55) : palette.brollInk)
            if let img = symbol(kind.symbol, color, size: 9.5) {
                let s = img.size
                img.draw(in: NSRect(x: r.midX - s.width / 2, y: r.midY - s.height / 2, width: s.width, height: s.height),
                         from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
        }
    }

    /// Alt şerit: video → hız eğrisi ve hız adı; görsel → hareketi
    private func drawBrollInfo(_ s: Seg, _ r: NSRect) {
        guard r.height > 6, r.width > 8, let clip = s.segment.clip else { return }
        let attr: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 9.5, weight: .medium),
                                                   .foregroundColor: palette.nsFG.withAlphaComponent(0.62)]
        var label: String
        if clip.isStill {
            label = clip.motion.title
            if let img = symbol(clip.motion.symbol, palette.nsFG.withAlphaComponent(0.6), size: 8.5), r.width > 24 {
                img.draw(in: NSRect(x: r.minX + 6, y: r.midY - img.size.height / 2, width: img.size.width, height: img.size.height),
                         from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
        } else {
            label = clip.speed.title
            // Hız eğrisi: 0,25×…4× logaritmik (kaydırılırken eğri tabanıyla birlikte kayar: şekli aynı kalır)
            let path = NSBezierPath()
            let n = max(2, Int(r.width / 4))
            let base = clip.rampBase.duration.seconds > 0 ? clip.rampBase : s.segment.range
            for k in 0...n {
                let f = Double(k) / Double(n)
                let srcT = s.segment.range.start.seconds + s.segment.range.duration.seconds * f
                let x = (srcT - base.start.seconds) / max(base.duration.seconds, 1e-6)
                let v = clip.speed.curve == .constant ? clip.speed.rate : clip.speed.curve.speed(at: max(0, min(1, x)))
                let y = r.maxY - 3 - CGFloat((log2(v) + 2) / 4) * (r.height - 6)
                let px = r.minX + 2 + CGFloat(f) * (r.width - 4)
                if k == 0 { path.move(to: NSPoint(x: px, y: y)) } else { path.line(to: NSPoint(x: px, y: y)) }
            }
            palette.brollInk.withAlphaComponent(clip.speed.isNormal ? 0.35 : 0.85).setStroke()
            path.lineWidth = 1.5
            path.stroke()
        }
        guard r.width > 60 else { return }
        let tx = r.minX + (clip.isStill ? 20 : 6)
        (label as NSString).draw(with: NSRect(x: tx, y: r.midY - 6, width: r.maxX - tx - 4, height: 13),
                                 options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attr)
    }

    // MARK: Deneme düzeneği için

    /// Bırakma çizgisini göster (ekran görüntüsü)
    func showInsertion(_ i: Int?) { insertionIndex = i; needsDisplay = true }
}
