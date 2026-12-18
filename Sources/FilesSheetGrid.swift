import AppKit

// MARK: - Tablo ızgarası
//
// Kendi çizdiğimiz ızgara: yalnız görünen hücreler çizilir (milyonlarca hücrede de akıcı). Üstte sütun harfleri,
// solda satır numaraları ayrı görünümler; kaydırmayla eşlenir. İki parmakla yakınlaştırma yazıyı yeniden çizer
// (bulanık büyütme yok). Excel gibi: oklar, Tab, Return gezinir; yazmaya başlamak hücreyi değiştirir, F2 / çift tık
// içindekini düzenler; ⌘C / ⌘X / ⌘V sekmeli metinle çalışır (Excel, Numbers ile alışveriş), Sil seçimi boşaltır.

@MainActor protocol FilesSheetGridDelegate: AnyObject {
    func gridSelectionChanged()
    func gridEdited()
    func gridNotice(_ text: String)
}

@MainActor final class FilesSheetGridView: NSView, NSTextFieldDelegate {
    let doc: FilesSheetDoc
    private(set) var page: FilesSheetPage
    weak var delegate: FilesSheetGridDelegate?
    var undo: UndoManager?
    weak var columnHeader: FilesSheetHeaderView?
    weak var rowHeader: FilesSheetHeaderView?

    private(set) var zoom: CGFloat = 1
    /// İmleç (düzenlenen hücre) ve seçim köşeleri
    private(set) var cursor = FilesCellRef(r: 0, c: 0)
    private(set) var anchor = FilesCellRef(r: 0, c: 0)
    private(set) var extent = FilesCellRef(r: 0, c: 0)
    private var shownRows = 200
    private var shownCols = 30
    private var colX: [CGFloat] = [0]
    private var editor: FilesSheetCellField?
    private var dragging = false

    static let baseRow: CGFloat = 22
    static let baseFont: CGFloat = 12
    static let maxRows = 1_048_576
    static let maxCols = 16_384

    init(doc: FilesSheetDoc, page: FilesSheetPage) {
        self.doc = doc
        self.page = page
        super.init(frame: .zero)
        recalc()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var isOpaque: Bool { true }

    // MARK: Ölçüler

    var rowHeight: CGFloat { (Self.baseRow * zoom).rounded() }
    var fontSize: CGFloat { Self.baseFont * zoom }
    var rowCountShown: Int { shownRows }
    var colCountShown: Int { shownCols }

    func x(_ c: Int) -> CGFloat {
        if c < colX.count { return colX[c] }
        return colX.last! + CGFloat(c - colX.count + 1) * (page.defaultWidth * zoom).rounded()
    }
    func width(_ c: Int) -> CGFloat { x(c + 1) - x(c) }
    func y(_ r: Int) -> CGFloat { CGFloat(r) * rowHeight }

    func column(at px: CGFloat) -> Int {
        var lo = 0, hi = colX.count - 1
        if px >= colX[hi] { return hi }
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if colX[mid] <= px { lo = mid } else { hi = mid - 1 }
        }
        return max(0, min(lo, shownCols - 1))
    }
    func row(at py: CGFloat) -> Int { max(0, min(Int(py / rowHeight), shownRows - 1)) }

    func rect(_ r: Int, _ c: Int) -> NSRect { NSRect(x: x(c), y: y(r), width: width(c), height: rowHeight) }

    /// Görünen satır / sütun sayısını veriye ve görünür alana göre ayarla, boyu güncelle
    func recalc() {
        let visible = enclosingScrollView?.contentView.bounds ?? .zero
        let needRows = max(page.rowCount + 60, Int((visible.maxY / max(rowHeight, 1)).rounded(.up)) + 40, 200)
        let needCols = max(page.columnCount + 8, 30)
        shownRows = min(Self.maxRows, max(shownRows, needRows))
        shownCols = min(Self.maxCols, max(shownCols, needCols))
        var xs: [CGFloat] = [0]
        xs.reserveCapacity(shownCols + 1)
        var acc: CGFloat = 0
        for c in 0..<shownCols {
            acc += max(12, (page.width(c) * zoom).rounded())
            xs.append(acc)
        }
        // Sağda görünür alanı dolduracak kadar sütun
        while acc < visible.maxX + 200, xs.count - 1 < Self.maxCols {
            acc += (page.defaultWidth * zoom).rounded()
            xs.append(acc)
            shownCols += 1
        }
        colX = xs
        setFrameSize(NSSize(width: colX.last!, height: CGFloat(shownRows) * rowHeight))
        needsDisplay = true
        columnHeader?.needsDisplay = true
        rowHeader?.needsDisplay = true
    }

    /// Kaydırınca uca yaklaşıldıysa ızgarayı büyüt
    func visibleChanged() {
        guard let v = enclosingScrollView?.contentView.bounds else { return }
        if v.maxY > frame.height - rowHeight * 20 || v.maxX > frame.width - 200 { recalc() }
        columnHeader?.needsDisplay = true
        rowHeader?.needsDisplay = true
    }

    func show(page p: FilesSheetPage) {
        commitEdit()
        page = p
        shownRows = 200
        shownCols = 30
        cursor = FilesCellRef(r: 0, c: 0)
        anchor = cursor
        extent = cursor
        recalc()
        enclosingScrollView?.contentView.scroll(to: .zero)
        enclosingScrollView?.reflectScrolledClipView(enclosingScrollView!.contentView)
        delegate?.gridSelectionChanged()
    }

    // MARK: Yakınlaştırma

    func setZoom(_ z: CGFloat, keeping point: NSPoint? = nil) {
        let nz = min(4, max(0.4, z))
        guard abs(nz - zoom) > 0.001, let clip = enclosingScrollView?.contentView else { return }
        commitEdit()
        let old = zoom
        let anchorPt = point ?? NSPoint(x: clip.bounds.midX, y: clip.bounds.midY)
        let offset = NSPoint(x: anchorPt.x - clip.bounds.minX, y: anchorPt.y - clip.bounds.minY)
        zoom = nz
        recalc()
        let k = nz / old
        var o = NSPoint(x: anchorPt.x * k - offset.x, y: anchorPt.y * k - offset.y)
        o.x = max(0, min(o.x, frame.width - clip.bounds.width))
        o.y = max(0, min(o.y, frame.height - clip.bounds.height))
        clip.scroll(to: o)
        enclosingScrollView?.reflectScrolledClipView(clip)
        columnHeader?.relayout()
        rowHeader?.relayout()
    }

    override func magnify(with event: NSEvent) {
        setZoom(zoom * (1 + event.magnification), keeping: convert(event.locationInWindow, from: nil))
    }

    override func smartMagnify(with event: NSEvent) {
        setZoom(abs(zoom - 1) < 0.01 ? 1.6 : 1, keeping: convert(event.locationInWindow, from: nil))
    }

    // MARK: Çizim

    private func attributes(right: Bool, color: NSColor = .labelColor) -> [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle()
        p.alignment = right ? .right : .left
        p.lineBreakMode = .byClipping
        let font = right ? NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .regular) : NSFont.systemFont(ofSize: fontSize)
        return [.font: font, .foregroundColor: color, .paragraphStyle: p]
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.textBackgroundColor.setFill()
        dirtyRect.fill()
        let rh = rowHeight
        let r0 = row(at: dirtyRect.minY), r1 = row(at: dirtyRect.maxY)
        let c0 = column(at: dirtyRect.minX), c1 = column(at: dirtyRect.maxX)

        // Seçim zemini
        let sel = selectionRect
        let selFrame = NSRect(x: x(sel.c0), y: y(sel.r0), width: x(sel.c1 + 1) - x(sel.c0), height: y(sel.r1 + 1) - y(sel.r0))
        if sel.r0 != sel.r1 || sel.c0 != sel.c1 {
            NSColor.controlAccentColor.withAlphaComponent(0.12).setFill()
            selFrame.intersection(dirtyRect).fill()
        }

        // Çizgiler
        NSColor.separatorColor.withAlphaComponent(0.55).setFill()
        let line = 1 / (window?.backingScaleFactor ?? 2)
        for r in r0...min(r1 + 1, shownRows) {
            NSRect(x: dirtyRect.minX, y: y(r) - line, width: dirtyRect.width, height: line).fill()
        }
        for c in c0...min(c1 + 1, shownCols) {
            NSRect(x: x(c) - line, y: dirtyRect.minY, width: line, height: dirtyRect.height).fill()
        }

        // Hücreler: sola yaslı yazı boş komşularına taşar (Excel gibi); taşabilecek kaynaklar için soldan birkaç sütun önce başla
        let left = attributes(right: false), right = attributes(right: true)
        let pad = (4 * zoom).rounded()
        let textH = (fontSize * 1.25).rounded(.up)
        let scan0 = max(0, c0 - 12)
        for r in r0...r1 where r < page.rows.count {
            let row = page.rows[r]
            guard scan0 < row.count else { continue }
            let top = y(r) + ((rh - textH) / 2).rounded()
            var c = scan0
            while c <= min(c1, row.count - 1) {
                let cell = row[c]
                if cell.isEmpty { c += 1; continue }
                let s = cell.display
                if cell.number || cell.date {
                    let box = NSRect(x: x(c) + pad, y: top, width: width(c) - pad * 2, height: textH)
                    if box.maxX >= dirtyRect.minX {
                        (s as NSString).draw(with: box, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: right)
                    }
                    c += 1
                    continue
                }
                // Taşma: sağdaki boş hücreler kadar (en çok 20)
                var end = c + 1
                let needed = (s as NSString).size(withAttributes: left).width + pad * 2
                while end < c + 20, end < shownCols, x(end) - x(c) < needed, end >= row.count || row[end].isEmpty { end += 1 }
                let box = NSRect(x: x(c) + pad, y: top, width: x(end) - x(c) - pad * 2, height: textH)
                if box.maxX >= dirtyRect.minX {
                    let oneLine = s.contains("\n") ? s.replacingOccurrences(of: "\n", with: " ") : s
                    (oneLine as NSString).draw(with: box, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: left)
                }
                c = max(c + 1, end)
            }
        }

        // İmleç çerçevesi ve seçim kenarı
        let accent = NSColor.controlAccentColor
        accent.setStroke()
        let sp = NSBezierPath(rect: selFrame.insetBy(dx: 0.5, dy: 0.5))
        sp.lineWidth = 1
        if sel.r0 != sel.r1 || sel.c0 != sel.c1 { sp.stroke() }
        let cp = NSBezierPath(rect: rect(cursor.r, cursor.c).insetBy(dx: 1, dy: 1))
        cp.lineWidth = 2
        cp.stroke()
    }

    // MARK: Seçim

    struct Span { var r0, r1, c0, c1: Int }

    var selectionRect: Span {
        Span(r0: min(anchor.r, extent.r), r1: max(anchor.r, extent.r), c0: min(anchor.c, extent.c), c1: max(anchor.c, extent.c))
    }

    func select(_ ref: FilesCellRef, extend: Bool = false) {
        let r = FilesCellRef(r: max(0, min(ref.r, Self.maxRows - 1)), c: max(0, min(ref.c, Self.maxCols - 1)))
        if extend {
            extent = r
        } else {
            cursor = r
            anchor = r
            extent = r
        }
        if r.r >= shownRows - 20 || r.c >= shownCols - 4 {
            shownRows = max(shownRows, r.r + 60)
            shownCols = max(shownCols, r.c + 8)
            recalc()
        }
        scrollToVisible(rect(extend ? extent.r : cursor.r, extend ? extent.c : cursor.c).insetBy(dx: -2, dy: -2))
        needsDisplay = true
        columnHeader?.needsDisplay = true
        rowHeader?.needsDisplay = true
        delegate?.gridSelectionChanged()
    }

    func selectColumn(_ c: Int, extend: Bool) {
        if !extend { cursor = FilesCellRef(r: 0, c: c); anchor = FilesCellRef(r: 0, c: c) }
        extent = FilesCellRef(r: max(page.rowCount, 1) - 1, c: c)
        anchor.r = 0
        needsDisplay = true
        columnHeader?.needsDisplay = true
        rowHeader?.needsDisplay = true
        delegate?.gridSelectionChanged()
    }

    func selectRow(_ r: Int, extend: Bool) {
        if !extend { cursor = FilesCellRef(r: r, c: 0); anchor = FilesCellRef(r: r, c: 0) }
        extent = FilesCellRef(r: r, c: max(page.columnCount, 1) - 1)
        anchor.c = 0
        needsDisplay = true
        columnHeader?.needsDisplay = true
        rowHeader?.needsDisplay = true
        delegate?.gridSelectionChanged()
    }

    override func selectAll(_ sender: Any?) {
        commitEdit()
        anchor = FilesCellRef(r: 0, c: 0)
        extent = FilesCellRef(r: max(page.rowCount, 1) - 1, c: max(page.columnCount, 1) - 1)
        needsDisplay = true
        columnHeader?.needsDisplay = true
        rowHeader?.needsDisplay = true
        delegate?.gridSelectionChanged()
    }

    // MARK: Fare

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with e: NSEvent) {
        window?.makeFirstResponder(self)
        let p = convert(e.locationInWindow, from: nil)
        let ref = FilesCellRef(r: row(at: p.y), c: column(at: p.x))
        if e.clickCount == 2 {
            select(ref)
            beginEdit(initial: nil)
            return
        }
        commitEdit()
        select(ref, extend: e.modifierFlags.contains(.shift))
        dragging = true
    }

    override func mouseDragged(with e: NSEvent) {
        guard dragging else { return }
        autoscroll(with: e)
        let p = convert(e.locationInWindow, from: nil)
        let ref = FilesCellRef(r: row(at: p.y), c: column(at: p.x))
        if ref != extent { select(ref, extend: true) }
    }

    override func mouseUp(with e: NSEvent) { dragging = false }

    // MARK: Klavye

    override func keyDown(with e: NSEvent) {
        let mods = e.modifierFlags.intersection([.command, .option, .control, .shift])
        let shift = mods.contains(.shift)
        let cmd = mods.contains(.command)
        func move(_ dr: Int, _ dc: Int) {
            let from = shift ? extent : cursor
            var to = FilesCellRef(r: from.r + dr, c: from.c + dc)
            if cmd { to = jump(from: from, dr: dr, dc: dc) }
            select(to, extend: shift)
        }
        switch e.keyCode {
        case 123: move(0, -1)
        case 124: move(0, 1)
        case 125: move(1, 0)
        case 126: move(-1, 0)
        case 48: select(FilesCellRef(r: cursor.r, c: cursor.c + (shift ? -1 : 1)))      // Tab
        case 36, 76: select(FilesCellRef(r: cursor.r + (shift ? -1 : 1), c: cursor.c)) // Return
        case 51, 117: clearSelection()                                                 // Sil
        case 120: beginEdit(initial: nil)                                              // F2
        case 116: pageMove(-1, extend: shift)
        case 121: pageMove(1, extend: shift)
        case 115: select(FilesCellRef(r: cmd ? 0 : cursor.r, c: 0), extend: shift)     // Home
        case 119: select(FilesCellRef(r: cmd ? max(page.rowCount - 1, 0) : cursor.r, c: max(page.columnCount - 1, 0)), extend: shift)
        default:
            if !cmd, !mods.contains(.control), let s = e.characters, let u = s.unicodeScalars.first,
               u.value >= 32, u.value != 127, !(0xF700...0xF8FF).contains(u.value) {
                beginEdit(initial: s)
            } else {
                super.keyDown(with: e)
            }
        }
    }

    /// ⌘ + ok: verinin kenarına
    private func jump(from: FilesCellRef, dr: Int, dc: Int) -> FilesCellRef {
        if dr < 0 { return FilesCellRef(r: 0, c: from.c) }
        if dc < 0 { return FilesCellRef(r: from.r, c: 0) }
        if dr > 0 { return FilesCellRef(r: max(page.rowCount - 1, 0), c: from.c) }
        let rowLen = from.r < page.rows.count ? page.rows[from.r].count : 0
        return FilesCellRef(r: from.r, c: max(rowLen - 1, 0))
    }

    private func pageMove(_ d: Int, extend: Bool) {
        let n = max(1, Int((enclosingScrollView?.contentView.bounds.height ?? 300) / rowHeight) - 1)
        let from = extend ? extent : cursor
        select(FilesCellRef(r: from.r + d * n, c: from.c), extend: extend)
    }

    // MARK: Düzenleme

    private var editable: Bool { page.path != nil || doc.isCSV }

    func canEdit(_ ref: FilesCellRef) -> Bool {
        guard editable else { delegate?.gridNotice(L("Bu sayfa düzenlenemez.")); return false }
        if page.cell(ref.r, ref.c)?.locked == true {
            delegate?.gridNotice(L("Bu hücre paylaşılan bir formülün başı; Excel'de düzenleyin."))
            return false
        }
        return true
    }

    var isEditing: Bool { editor != nil }

    /// `initial`: yazılan ilk harf (hücrenin içeriği değişir); nil: mevcut içerik düzenlenir
    func beginEdit(initial: String?) {
        guard editor == nil, canEdit(cursor) else { NSSound.beep(); return }
        let f = FilesSheetCellField()
        f.font = NSFont.systemFont(ofSize: fontSize)
        f.stringValue = initial ?? doc.editText(page.cell(cursor.r, cursor.c))
        f.delegate = self
        let r = rect(cursor.r, cursor.c)
        let needed = (f.stringValue as NSString).size(withAttributes: [.font: f.font!]).width + 16
        f.frame = NSRect(x: r.minX, y: r.minY, width: max(r.width, min(needed, r.width * 4)), height: r.height).insetBy(dx: 1, dy: 1)
        addSubview(f)
        editor = f
        window?.makeFirstResponder(f)
        if initial != nil, let t = f.currentEditor() {
            t.selectedRange = NSRange(location: (f.stringValue as NSString).length, length: 0)
        }
    }

    /// Düzenleme alanını yaz ve kapat
    @discardableResult func commitEdit() -> Bool {
        guard let f = editor else { return false }
        editor = nil
        let text = f.stringValue
        f.delegate = nil
        f.removeFromSuperview()
        apply(text, at: cursor)
        window?.makeFirstResponder(self)
        return true
    }

    func cancelEdit() {
        guard let f = editor else { return }
        editor = nil
        f.delegate = nil
        f.removeFromSuperview()
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    /// Bir hücreye metin yaz (formül çubuğu da bunu kullanır)
    func apply(_ text: String, at ref: FilesCellRef) {
        guard let new = doc.cell(from: text, old: page.cell(ref.r, ref.c)) else { needsDisplay = true; return }
        set([(ref, new.isEmpty ? nil : new)], name: L("Yazma"))
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        // Başka yere tıklandı: yaz
        if editor != nil, (obj.object as? NSTextField) === editor { commitEdit() }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        switch sel {
        case #selector(NSResponder.insertNewline(_:)):
            commitEdit(); select(FilesCellRef(r: cursor.r + 1, c: cursor.c)); return true
        case #selector(NSResponder.insertTab(_:)):
            commitEdit(); select(FilesCellRef(r: cursor.r, c: cursor.c + 1)); return true
        case #selector(NSResponder.insertBacktab(_:)):
            commitEdit(); select(FilesCellRef(r: cursor.r, c: cursor.c - 1)); return true
        case #selector(NSResponder.cancelOperation(_:)):
            cancelEdit(); return true
        case #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
            textView.insertText("\n", replacementRange: textView.selectedRange()); return true
        default:
            return false
        }
    }

    /// Hücreleri değiştir; geri alınabilir
    func set(_ changes: [(FilesCellRef, FilesSheetCell?)], name: String) {
        guard !changes.isEmpty else { return }
        let p = page
        let before = changes.map { ($0.0, p.cell($0.0.r, $0.0.c)) }
        for (ref, cell) in changes { p.set(ref.r, ref.c, cell) }
        undo?.registerUndo(withTarget: self) { g in
            MainActor.assumeIsolated {
                if g.page !== p { g.show(page: p) }
                g.set(before, name: name)
            }
        }
        undo?.setActionName(name)
        let maxR = changes.map(\.0.r).max() ?? 0, maxC = changes.map(\.0.c).max() ?? 0
        if maxR >= shownRows - 60 || maxC >= shownCols - 8 { recalc() }
        needsDisplay = true
        delegate?.gridEdited()
        delegate?.gridSelectionChanged()
    }

    private func clearSelection() {
        let s = selectionRect
        var changes: [(FilesCellRef, FilesSheetCell?)] = []
        for r in s.r0...min(s.r1, max(page.rowCount - 1, 0)) where r < page.rows.count {
            for c in s.c0...max(s.c0, min(s.c1, page.rows[r].count - 1)) where page.cell(r, c) != nil {
                let ref = FilesCellRef(r: r, c: c)
                if page.cell(r, c)?.locked == true { continue }
                changes.append((ref, nil))
            }
        }
        guard editable else { NSSound.beep(); return }
        set(changes, name: L("Silme"))
    }

    // MARK: Pano

    @objc func copy(_ sender: Any?) {
        let s = selectionRect
        let r1 = min(s.r1, max(page.rowCount - 1, s.r0)), c1 = min(s.c1, max(page.columnCount - 1, s.c0))
        guard (r1 - s.r0 + 1) * (c1 - s.c0 + 1) <= 2_000_000 else { NSSound.beep(); return }
        var lines: [String] = []
        for r in s.r0...r1 {
            var fields: [String] = []
            for c in s.c0...c1 {
                let v = page.cell(r, c)?.display ?? ""
                fields.append(v.contains("\t") || v.contains("\n") || v.contains("\"") ? FilesCSV.quote(v, delimiter: "\t") : v)
            }
            lines.append(fields.joined(separator: "\t"))
        }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(lines.joined(separator: "\n"), forType: .string)
    }

    @objc func cut(_ sender: Any?) {
        copy(sender)
        clearSelection()
    }

    @objc func paste(_ sender: Any?) {
        guard editable, let s = NSPasteboard.general.string(forType: .string) else { NSSound.beep(); return }
        let rows = (try? FilesCSV.parse(s, delimiter: "\t")) ?? []
        var changes: [(FilesCellRef, FilesSheetCell?)] = []
        for (i, row) in rows.enumerated() {
            for (j, v) in row.enumerated() {
                let ref = FilesCellRef(r: cursor.r + i, c: cursor.c + j)
                guard ref.r < Self.maxRows, ref.c < Self.maxCols, page.cell(ref.r, ref.c)?.locked != true else { continue }
                if let cell = doc.cell(from: v.value, old: page.cell(ref.r, ref.c)) { changes.append((ref, cell.isEmpty ? nil : cell)) }
            }
        }
        set(changes, name: L("Yapıştırma"))
        if let last = rows.indices.last {
            anchor = cursor
            extent = FilesCellRef(r: cursor.r + last, c: cursor.c + max(0, (rows.map(\.count).max() ?? 1) - 1))
            needsDisplay = true
        }
    }

    @objc func delete(_ sender: Any?) { clearSelection() }

    @objc func undo(_ sender: Any?) { commitEdit(); undo?.undo() }
    @objc func redo(_ sender: Any?) { undo?.redo() }

    func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(undo(_:)): return undo?.canUndo == true
        case #selector(redo(_:)): return undo?.canRedo == true
        case #selector(paste(_:)), #selector(cut(_:)), #selector(delete(_:)): return editable
        default: return true
        }
    }

    // MARK: Satır / sütun (yalnız CSV)

    func insertRow() {
        guard doc.canChangeStructure else { NSSound.beep(); return }
        commitEdit()
        let r = cursor.r
        page.insertRow(at: min(r, page.rows.count))
        undo?.registerUndo(withTarget: self) { g in MainActor.assumeIsolated { g.restoreRowDelete(r, row: nil) } }
        undo?.setActionName(L("Satır ekleme"))
        structureChanged()
    }

    func deleteRow() {
        guard doc.canChangeStructure else { NSSound.beep(); return }
        commitEdit()
        let r = cursor.r
        guard r < page.rows.count else { return }
        let saved = page.rows[r]
        page.deleteRow(at: r)
        undo?.registerUndo(withTarget: self) { g in MainActor.assumeIsolated { g.restoreRowInsert(r, row: saved) } }
        undo?.setActionName(L("Satır silme"))
        structureChanged()
    }

    private func restoreRowDelete(_ r: Int, row: [FilesSheetCell]?) {
        let saved = r < page.rows.count ? page.rows[r] : []
        page.deleteRow(at: r)
        undo?.registerUndo(withTarget: self) { g in MainActor.assumeIsolated { g.restoreRowInsert(r, row: saved) } }
        structureChanged()
    }

    private func restoreRowInsert(_ r: Int, row: [FilesSheetCell]) {
        page.insertRow(at: min(r, page.rows.count))
        if r < page.rows.count { page.rows[r] = row }
        page.recount()
        undo?.registerUndo(withTarget: self) { g in MainActor.assumeIsolated { g.restoreRowDelete(r, row: nil) } }
        structureChanged()
    }

    func insertColumn() {
        guard doc.canChangeStructure else { NSSound.beep(); return }
        commitEdit()
        let c = cursor.c
        page.insertColumn(at: c)
        undo?.registerUndo(withTarget: self) { g in MainActor.assumeIsolated { g.restoreColumnDelete(c) } }
        undo?.setActionName(L("Sütun ekleme"))
        structureChanged()
    }

    func deleteColumn() {
        guard doc.canChangeStructure else { NSSound.beep(); return }
        commitEdit()
        let c = cursor.c
        let saved = page.rows.map { c < $0.count ? $0[c] : .empty }
        let width = page.widths[c]
        page.deleteColumn(at: c)
        undo?.registerUndo(withTarget: self) { g in MainActor.assumeIsolated { g.restoreColumnInsert(c, cells: saved, width: width) } }
        undo?.setActionName(L("Sütun silme"))
        structureChanged()
    }

    private func restoreColumnDelete(_ c: Int) {
        let saved = page.rows.map { c < $0.count ? $0[c] : .empty }
        let width = page.widths[c]
        page.deleteColumn(at: c)
        undo?.registerUndo(withTarget: self) { g in MainActor.assumeIsolated { g.restoreColumnInsert(c, cells: saved, width: width) } }
        structureChanged()
    }

    private func restoreColumnInsert(_ c: Int, cells: [FilesSheetCell], width: CGFloat?) {
        page.insertColumn(at: c)
        for (r, cell) in cells.enumerated() where !cell.isEmpty && r < page.rows.count {
            while page.rows[r].count <= c { page.rows[r].append(.empty) }
            page.rows[r][c] = cell
        }
        page.widths[c] = width
        page.recount()
        undo?.registerUndo(withTarget: self) { g in MainActor.assumeIsolated { g.restoreColumnDelete(c) } }
        structureChanged()
    }

    private func structureChanged() {
        recalc()
        delegate?.gridEdited()
        delegate?.gridSelectionChanged()
    }

    /// Sütun başlığından genişlik değişti
    func setWidth(_ w: CGFloat, column c: Int) {
        page.widths[c] = max(16, w / zoom)
        recalc()
    }
}

/// Hücre düzenleme alanı: çerçevesiz, vurgu renginde ince kenar
final class FilesSheetCellField: NSTextField {
    init() {
        super.init(frame: .zero)
        isBordered = false
        isBezeled = false
        focusRingType = .none
        drawsBackground = true
        backgroundColor = .textBackgroundColor
        usesSingleLineMode = false
        cell?.wraps = false
        cell?.isScrollable = true
        wantsLayer = true
        layer?.borderWidth = 2
        layer?.borderColor = NSColor.controlAccentColor.cgColor
    }

    required init?(coder: NSCoder) { fatalError() }
}

// MARK: - Başlıklar

@MainActor final class FilesSheetHeaderView: NSView {
    enum Axis { case columns, rows }
    let axis: Axis
    weak var grid: FilesSheetGridView?
    private var resizing: (column: Int, start: CGFloat, width: CGFloat)?

    init(axis: Axis) {
        self.axis = axis
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func relayout() {
        superview?.needsLayout = true
        needsDisplay = true
    }

    private var offset: CGFloat {
        guard let clip = grid?.enclosingScrollView?.contentView else { return 0 }
        return axis == .columns ? clip.bounds.minX : clip.bounds.minY
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let g = grid else { return }
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        let off = offset
        let sel = g.selectionRect
        let font = NSFont.systemFont(ofSize: max(9, 11 * g.zoom), weight: .medium)
        let p = NSMutableParagraphStyle()
        p.alignment = axis == .columns ? .center : .right
        let line = 1 / (window?.backingScaleFactor ?? 2)
        switch axis {
        case .columns:
            let c0 = g.column(at: off), c1 = g.column(at: off + bounds.width)
            for c in c0...c1 {
                let r = NSRect(x: g.x(c) - off, y: 0, width: g.width(c), height: bounds.height)
                let on = c >= sel.c0 && c <= sel.c1
                if on { NSColor.controlAccentColor.withAlphaComponent(0.18).setFill(); r.fill() }
                NSColor.separatorColor.setFill()
                NSRect(x: r.maxX - line, y: 0, width: line, height: bounds.height).fill()
                let attrs: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: p,
                                                           .foregroundColor: on ? NSColor.labelColor : NSColor.secondaryLabelColor]
                let h = font.pointSize * 1.3
                (FilesA1.column(c) as NSString).draw(in: NSRect(x: r.minX, y: (bounds.height - h) / 2, width: r.width, height: h),
                                                      withAttributes: attrs)
            }
            NSColor.separatorColor.setFill()
            NSRect(x: 0, y: bounds.height - line, width: bounds.width, height: line).fill()
        case .rows:
            let rh = g.rowHeight
            let r0 = g.row(at: off), r1 = g.row(at: off + bounds.height)
            for rr in r0...r1 {
                let r = NSRect(x: 0, y: g.y(rr) - off, width: bounds.width, height: rh)
                let on = rr >= sel.r0 && rr <= sel.r1
                if on { NSColor.controlAccentColor.withAlphaComponent(0.18).setFill(); r.fill() }
                NSColor.separatorColor.setFill()
                NSRect(x: 0, y: r.maxY - line, width: bounds.width, height: line).fill()
                let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: font.pointSize, weight: .medium),
                                                           .paragraphStyle: p,
                                                           .foregroundColor: on ? NSColor.labelColor : NSColor.secondaryLabelColor]
                let h = font.pointSize * 1.3
                (String(rr + 1) as NSString).draw(in: NSRect(x: 2, y: r.minY + (rh - h) / 2, width: bounds.width - 8, height: h),
                                                   withAttributes: attrs)
            }
            NSColor.separatorColor.setFill()
            NSRect(x: bounds.width - line, y: 0, width: line, height: bounds.height).fill()
        }
    }

    /// Sütun sınırına (±3 nokta) yakınsa o sütun
    private func border(at p: NSPoint) -> Int? {
        guard axis == .columns, let g = grid else { return nil }
        let x = p.x + offset
        let c = g.column(at: x)
        if abs(g.x(c + 1) - x) <= 3 { return c }
        if c > 0, abs(g.x(c) - x) <= 3 { return c - 1 }
        return nil
    }

    override func resetCursorRects() {
        guard axis == .columns, let g = grid else { return }
        let off = offset
        let c0 = g.column(at: off), c1 = g.column(at: off + bounds.width)
        for c in c0...c1 {
            addCursorRect(NSRect(x: g.x(c + 1) - off - 3, y: 0, width: 6, height: bounds.height), cursor: .resizeLeftRight)
        }
    }

    override func mouseDown(with e: NSEvent) {
        guard let g = grid else { return }
        g.commitEdit()
        window?.makeFirstResponder(g)
        let p = convert(e.locationInWindow, from: nil)
        if let c = border(at: p) {
            resizing = (c, p.x, g.width(c))
            return
        }
        let shift = e.modifierFlags.contains(.shift)
        if axis == .columns { g.selectColumn(g.column(at: p.x + offset), extend: shift) } else { g.selectRow(g.row(at: p.y + offset), extend: shift) }
    }

    override func mouseDragged(with e: NSEvent) {
        guard let g = grid, let r = resizing else { return }
        let p = convert(e.locationInWindow, from: nil)
        g.setWidth(max(16, r.width + p.x - r.start), column: r.column)
        window?.invalidateCursorRects(for: self)
    }

    override func mouseUp(with e: NSEvent) {
        if resizing != nil { window?.invalidateCursorRects(for: self) }
        resizing = nil
    }
}

// MARK: - Kap: başlıklar + kaydırılan ızgara

@MainActor final class FilesSheetView: NSView {
    let grid: FilesSheetGridView
    let scroll = NSScrollView()
    let columns = FilesSheetHeaderView(axis: .columns)
    let rows = FilesSheetHeaderView(axis: .rows)
    private let corner = NSView()
    private var observer: NSObjectProtocol?

    init(doc: FilesSheetDoc) {
        grid = FilesSheetGridView(doc: doc, page: doc.pages[0])
        super.init(frame: .zero)
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = true
        scroll.backgroundColor = .textBackgroundColor
        scroll.documentView = grid
        scroll.contentView.postsBoundsChangedNotifications = true
        columns.grid = grid
        rows.grid = grid
        grid.columnHeader = columns
        grid.rowHeader = rows
        corner.wantsLayer = true
        corner.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        addSubview(scroll)
        addSubview(columns)
        addSubview(rows)
        addSubview(corner)
        observer = NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: scroll.contentView,
                                                          queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.grid.visibleChanged() }
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        let hh = (22 * grid.zoom).rounded()
        let digits = CGFloat(String(max(grid.rowCountShown, 100)).count)
        let rw = ((digits * 7.5 + 14) * max(0.8, grid.zoom)).rounded()
        corner.frame = NSRect(x: 0, y: 0, width: rw, height: hh)
        columns.frame = NSRect(x: rw, y: 0, width: max(0, bounds.width - rw), height: hh)
        rows.frame = NSRect(x: 0, y: hh, width: rw, height: max(0, bounds.height - hh))
        scroll.frame = NSRect(x: rw, y: hh, width: max(0, bounds.width - rw), height: max(0, bounds.height - hh))
        grid.recalc()
        window?.invalidateCursorRects(for: columns)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        corner.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
    }
}
