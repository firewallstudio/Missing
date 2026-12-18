import AppKit
import UniformTypeIdentifiers

// MARK: - Belge düzenleyicisi (Word / RTF / ODT / düz metin ve CSV / Excel)
//
// Önizlemedeki kalem düğmesi açar. Yazı belgeleri sistemin metin motoruyla (NSTextView) açılır: kalın / italik /
// altı çizili, yazı boyu, hizalama, yazı tipi ve renk; iki parmakla yakınlaştırma. Word / ODT dosyası sistemin
// dönüştürücüsünden geçer: resimler, üst / alt bilgiler, yorumlar gibi öğeler korunamaz. Bu yüzden ilk kayıtta
// sorulur ve böyle öğe varsa varsayılan "Kopya olarak kaydet"tir. Tablolar kendi ızgaramızda (FilesSheetGrid);
// Excel dosyasında yalnız değişen hücreler yazılır.

enum FilesDocKind: Equatable {
    case sheet
    case rich(NSAttributedString.DocumentType)
    case plain(code: Bool)

    static let maxTextBytes = 20 * 1024 * 1024

    /// Düzenleyicide açılabilir mi
    static func of(_ url: URL) -> FilesDocKind? {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "csv", "tsv", "tab", "xlsx", "xlsm": return .sheet
        case "docx": return .rich(.officeOpenXML)
        case "doc": return .rich(.docFormat)
        case "odt": return .rich(.openDocument)
        case "rtf": return .rich(.rtf)
        case "rtfd": return .rich(.rtfd)
        default: break
        }
        guard let v = try? url.resourceValues(forKeys: [.contentTypeKey, .isDirectoryKey, .fileSizeKey]),
              v.isDirectory != true, let t = v.contentType, (v.fileSize ?? 0) <= maxTextBytes else { return nil }
        if t.conforms(to: .sourceCode) || t.conforms(to: .json) || t.conforms(to: .xml) || t.conforms(to: .yaml)
            || t.conforms(to: .propertyList) || t.conforms(to: .shellScript) {
            return t.conforms(to: .plainText) || t.conforms(to: .json) || t.conforms(to: .xml) ? .plain(code: true) : nil
        }
        if t.conforms(to: .html) { return nil }   // Quick Look / tarayıcı daha iyi
        if t.conforms(to: .plainText) { return .plain(code: false) }
        return nil
    }
}

/// Yazı belgesi: yükleme ve kaydetme
final class FilesTextDoc {
    let kind: FilesDocKind
    var url: URL
    var encoding: String.Encoding = .utf8
    var documentAttributes: [NSAttributedString.DocumentAttributeKey: Any] = [:]
    /// Kaydedince kaybolacak öğeler (Word: resim, üst / alt bilgi, yorum…); boşsa bilinmiyor / yok
    var losses: [String] = []
    /// Biçim dönüştürücüden geçiyor: ilk kayıtta sorulur
    var lossy: Bool {
        if case let .rich(t) = kind { return t == .officeOpenXML || t == .docFormat || t == .openDocument }
        return false
    }

    init(url: URL, kind: FilesDocKind) {
        self.url = url
        self.kind = kind
    }

    func load() throws -> NSAttributedString {
        switch kind {
        case let .rich(type):
            var attrs: NSDictionary?
            let s = try NSAttributedString(url: url, options: [.documentType: type], documentAttributes: &attrs)
            documentAttributes = (attrs as? [NSAttributedString.DocumentAttributeKey: Any]) ?? [:]
            losses = Self.losses(url, type: type)
            return s
        case let .plain(code):
            var enc = String.Encoding.utf8
            let text: String
            if let s = try? String(contentsOf: url, usedEncoding: &enc) {
                text = s
            } else if let s = try? String(contentsOf: url, encoding: .utf8) {
                text = s; enc = .utf8
            } else if let s = try? String(contentsOf: url, encoding: .windowsCP1254) {
                text = s; enc = .windowsCP1254
            } else {
                throw FilesSheetError.unreadable
            }
            encoding = enc
            let font = code ? NSFont.monospacedSystemFont(ofSize: 12, weight: .regular) : NSFont.systemFont(ofSize: 13)
            return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.textColor])
        case .sheet:
            throw FilesSheetError.unreadable
        }
    }

    /// Word / ODT paketinde dönüştürücünün taşıyamayacağı parçalar
    static func losses(_ url: URL, type: NSAttributedString.DocumentType) -> [String] {
        guard type == .officeOpenXML || type == .openDocument, let zip = try? FilesZipReader(url: url) else { return [] }
        let names = zip.entries.map(\.name)
        var out: [String] = []
        func has(_ prefix: String) -> Bool { names.contains { $0.hasPrefix(prefix) } }
        if type == .officeOpenXML {
            if has("word/media/") { out.append(L("resimler")) }
            if has("word/header") || has("word/footer") { out.append(L("üst / alt bilgiler")) }
            if has("word/comments") { out.append(L("yorumlar")) }
            if has("word/footnotes") || has("word/endnotes") { out.append(L("dipnotlar")) }
            if has("word/charts/") || has("word/embeddings/") { out.append(L("grafikler ve gömülü nesneler")) }
        } else {
            if has("Pictures/") { out.append(L("resimler")) }
            if has("Object") { out.append(L("grafikler ve gömülü nesneler")) }
        }
        return out
    }

    func save(_ s: NSAttributedString, to dest: URL) throws {
        switch kind {
        case let .rich(type):
            var attrs = documentAttributes
            attrs[.documentType] = type
            let range = NSRange(location: 0, length: s.length)
            if type == .rtfd {
                let w = try s.fileWrapper(from: range, documentAttributes: attrs)
                try w.write(to: dest, options: .atomic, originalContentsURL: nil)
            } else {
                try FilesDocFiles.replace(dest, with: try s.data(from: range, documentAttributes: attrs))
            }
        case .plain:
            let data = s.string.data(using: encoding, allowLossyConversion: false) ?? Data(s.string.utf8)
            if s.string.data(using: encoding, allowLossyConversion: false) == nil { encoding = .utf8 }
            try FilesDocFiles.replace(dest, with: data)
        case .sheet:
            break
        }
    }
}

// MARK: - Yazı görünümü: ortada sayfa sütunu, yakınlaştırılabilir

@MainActor final class FilesTextPageView: NSScrollView {
    let text: NSTextView
    let page: Bool
    static let column: CGFloat = 520

    init(page: Bool) {
        self.page = page
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: page ? Self.column : 600, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = !page
        layout.addTextContainer(container)
        text = NSTextView(frame: NSRect(x: 0, y: 0, width: 800, height: 600), textContainer: container)
        super.init(frame: .zero)
        text.minSize = NSSize(width: 0, height: 0)
        text.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        text.isVerticallyResizable = true
        text.isHorizontallyResizable = false
        text.autoresizingMask = [.width]
        text.allowsUndo = true
        text.isRichText = page
        text.importsGraphics = page
        text.usesFontPanel = page
        text.usesRuler = page
        text.usesFindBar = true
        text.isIncrementalSearchingEnabled = true
        text.isAutomaticQuoteSubstitutionEnabled = false
        text.isAutomaticDashSubstitutionEnabled = false
        text.isAutomaticTextReplacementEnabled = false
        text.drawsBackground = true
        text.backgroundColor = page ? .white : .textBackgroundColor
        if page { text.appearance = NSAppearance(named: .aqua) }   // sayfa beyaz: yazı renkleri belgeninki
        hasVerticalScroller = true
        hasHorizontalScroller = false
        autohidesScrollers = true
        allowsMagnification = true
        minMagnification = 0.5
        maxMagnification = 4
        documentView = text
        backgroundColor = page ? NSColor(white: 0.5, alpha: 1) : .textBackgroundColor
        contentView.postsFrameChangedNotifications = true
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(clipChanged), name: NSView.frameDidChangeNotification, object: contentView)
        NotificationCenter.default.addObserver(self, selector: #selector(clipChanged), name: NSView.boundsDidChangeNotification, object: contentView)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Sayfa sütunu ortada kalsın (yakınlaştırınca da)
    @objc private func clipChanged() {
        let w = contentView.bounds.width
        let inset = page ? max(40, ((w - Self.column) / 2).rounded()) : 14
        let new = NSSize(width: inset, height: page ? 40 : 12)
        if text.textContainerInset != new { text.textContainerInset = new }
        if abs(text.frame.width - w) > 0.5 { text.setFrameSize(NSSize(width: w, height: text.frame.height)) }
    }

    override func layout() {
        super.layout()
        clipChanged()
    }
}

// MARK: - Pencere

/// Menü çubuğu olmasa da (Dosyalar penceresi kapalıyken) ⌘S, ⌘W, ⌘Z ve yakınlaştırma çalışsın
final class FilesDocWindow: NSWindow {
    var keyHandler: ((NSEvent) -> Bool)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let keyHandler, keyHandler(event) { return true }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor final class FilesDocEditor: NSWindowController, NSWindowDelegate, NSToolbarDelegate, FilesSheetGridDelegate,
                                       NSTextFieldDelegate, NSTextViewDelegate {
    static private(set) var editors: [String: FilesDocEditor] = [:]
    static var openCount: Int { editors.count }

    static func canEdit(_ url: URL) -> Bool { FilesDocKind.of(url) != nil }

    /// Aç (açıksa öne getir)
    static func open(_ url: URL) {
        if let e = editors[url.fileKey] {
            NSApp.activate(ignoringOtherApps: true)
            e.window?.makeKeyAndOrderFront(nil)
            return
        }
        guard let kind = FilesDocKind.of(url) else { NSSound.beep(); return }
        let e = FilesDocEditor(url: url, kind: kind)
        editors[url.fileKey] = e
        FilesManager.shared.editorsChanged()
        e.start()
    }

    private(set) var url: URL
    let kind: FilesDocKind
    private let undo = UndoManager()
    private var dirty = false { didSet { window?.isDocumentEdited = dirty } }
    // Yazı
    private var textDoc: FilesTextDoc?
    private var textView: FilesTextPageView?
    private var askedLossy = false
    // Tablo
    private var sheetDoc: FilesSheetDoc?
    private var sheetView: FilesSheetView?
    private let refLabel = NSTextField(labelWithString: "A1")
    private let formulaField = NSTextField()
    private let notice = NSTextField(labelWithString: "")
    private var tabs: NSSegmentedControl?
    private var tabsPopup: NSPopUpButton?
    private var noticeTimer: Timer?

    private let spinner = NSProgressIndicator()

    init(url: URL, kind: FilesDocKind) {
        self.url = url
        self.kind = kind
        let w = FilesDocWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 720),
                               styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                               backing: .buffered, defer: false)
        w.minSize = NSSize(width: 520, height: 360)
        w.isReleasedWhenClosed = false
        w.titlebarSeparatorStyle = .line
        w.toolbarStyle = .unified
        w.tabbingMode = .disallowed
        super.init(window: w)
        w.delegate = self
        w.keyHandler = { [weak self] e in self?.handleKey(e) ?? false }
        refreshTitle()
        let tb = NSToolbar(identifier: kind == .sheet ? "files.doc.sheet" : "files.doc.text")
        tb.delegate = self
        tb.displayMode = .iconOnly
        tb.allowsUserCustomization = false
        w.toolbar = tb
        w.setFrameAutosaveName("FilesDocEditor")
        if w.frame.width < 600 { w.setContentSize(NSSize(width: 980, height: 720)) }
        if editorsCascade > 0 { w.setFrameOrigin(NSPoint(x: w.frame.minX + 24 * CGFloat(editorsCascade), y: w.frame.minY - 24 * CGFloat(editorsCascade))) }
    }

    required init?(coder: NSCoder) { fatalError() }

    private var editorsCascade: Int { max(0, Self.editors.count - 1) % 8 }

    private func refreshTitle() {
        window?.title = url.lastPathComponent
        window?.representedURL = url
        window?.subtitle = (try? url.resourceValues(forKeys: [.localizedTypeDescriptionKey]))?.localizedTypeDescription ?? ""
    }

    private func start() {
        guard let w = window else { return }
        let root = NSView()
        w.contentView = root
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        switch kind {
        case .sheet:
            spinner.style = .spinning
            spinner.controlSize = .regular
            spinner.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(spinner)
            NSLayoutConstraint.activate([spinner.centerXAnchor.constraint(equalTo: root.centerXAnchor),
                                         spinner.centerYAnchor.constraint(equalTo: root.centerYAnchor)])
            spinner.startAnimation(nil)
            let u = url
            DispatchQueue.global(qos: .userInitiated).async {
                let result = Result { try FilesSheetDoc.load(u) }
                let box = FilesUncheckedBox(result)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self.sheetLoaded(box.value) }
                }
            }
        case .rich, .plain:
            let doc = FilesTextDoc(url: url, kind: kind)
            do {
                let s = try doc.load()
                textLoaded(doc, s)
            } catch {
                fail(error)
            }
        }
    }

    private func fail(_ error: Error) {
        let a = NSAlert()
        a.messageText = L("“%@” açılamadı", url.lastPathComponent)
        a.informativeText = error.localizedDescription
        a.addButton(withTitle: L("Tamam"))
        if let w = window {
            a.beginSheetModal(for: w) { [weak self] _ in self?.window?.close() }
        } else {
            a.runModal()
        }
    }

    // MARK: Yazı

    private func textLoaded(_ doc: FilesTextDoc, _ s: NSAttributedString) {
        guard let root = window?.contentView else { return }
        textDoc = doc
        var page = false
        if case .rich = kind { page = true }
        let v = FilesTextPageView(page: page)
        v.text.textStorage?.setAttributedString(s)
        v.text.delegate = self
        v.frame = root.bounds
        v.autoresizingMask = [.width, .height]
        root.addSubview(v)
        textView = v
        v.text.undoManager?.removeAllActions()
        window?.makeFirstResponder(v.text)
        v.text.setSelectedRange(NSRange(location: 0, length: 0))
        v.text.scrollRangeToVisible(NSRange(location: 0, length: 0))
    }

    func textDidChange(_ notification: Notification) { dirty = true }

    func undoManager(for view: NSTextView) -> UndoManager? { undo }

    // MARK: Tablo

    private func sheetLoaded(_ r: Result<FilesSheetDoc, Error>) {
        spinner.stopAnimation(nil)
        spinner.removeFromSuperview()
        switch r {
        case let .failure(e): fail(e)
        case let .success(doc): buildSheet(doc)
        }
    }

    private func buildSheet(_ doc: FilesSheetDoc) {
        guard let root = window?.contentView else { return }
        sheetDoc = doc
        let sv = FilesSheetView(doc: doc)
        sv.grid.delegate = self
        sv.grid.undo = undo
        sheetView = sv

        // Formül çubuğu
        let bar = NSView()
        refLabel.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
        refLabel.alignment = .center
        refLabel.textColor = .secondaryLabelColor
        formulaField.font = .systemFont(ofSize: 13)
        formulaField.placeholderString = L("Değer ya da =formül")
        formulaField.delegate = self
        formulaField.bezelStyle = .roundedBezel
        formulaField.cell?.isScrollable = true
        formulaField.cell?.wraps = false
        let fx = NSTextField(labelWithString: "ƒx")
        fx.font = .systemFont(ofSize: 12, weight: .semibold)
        fx.textColor = .tertiaryLabelColor
        for v in [refLabel, fx, formulaField] as [NSView] { v.translatesAutoresizingMaskIntoConstraints = false; bar.addSubview(v) }
        NSLayoutConstraint.activate([
            refLabel.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 10),
            refLabel.widthAnchor.constraint(equalToConstant: 64),
            refLabel.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            fx.leadingAnchor.constraint(equalTo: refLabel.trailingAnchor, constant: 6),
            fx.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            formulaField.leadingAnchor.constraint(equalTo: fx.trailingAnchor, constant: 8),
            formulaField.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -10),
            formulaField.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
        ])

        // Alt şerit: sayfalar + bildirim
        let foot = NSView()
        notice.font = .systemFont(ofSize: 11)
        notice.textColor = .secondaryLabelColor
        notice.lineBreakMode = .byTruncatingTail
        notice.translatesAutoresizingMaskIntoConstraints = false
        foot.addSubview(notice)
        var tabView: NSView?
        if doc.pages.count > 1 {
            if doc.pages.count <= 10 {
                let t = NSSegmentedControl(labels: doc.pages.map(\.name), trackingMode: .selectOne, target: self, action: #selector(pickPage(_:)))
                t.selectedSegment = 0
                t.controlSize = .small
                t.segmentStyle = .rounded
                tabs = t
                tabView = t
            } else {
                let p = NSPopUpButton(frame: .zero, pullsDown: false)
                p.addItems(withTitles: doc.pages.map(\.name))
                p.controlSize = .small
                p.target = self
                p.action = #selector(pickPage(_:))
                tabsPopup = p
                tabView = p
            }
        }
        if let tv = tabView {
            tv.translatesAutoresizingMaskIntoConstraints = false
            foot.addSubview(tv)
            NSLayoutConstraint.activate([
                tv.leadingAnchor.constraint(equalTo: foot.leadingAnchor, constant: 10),
                tv.centerYAnchor.constraint(equalTo: foot.centerYAnchor),
                tv.trailingAnchor.constraint(lessThanOrEqualTo: notice.leadingAnchor, constant: -12),
            ])
        }
        NSLayoutConstraint.activate([
            notice.trailingAnchor.constraint(equalTo: foot.trailingAnchor, constant: -12),
            notice.centerYAnchor.constraint(equalTo: foot.centerYAnchor),
            notice.leadingAnchor.constraint(greaterThanOrEqualTo: foot.leadingAnchor, constant: 12),
        ])
        notice.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let line1 = NSBox(), line2 = NSBox()
        line1.boxType = .separator; line2.boxType = .separator
        for v in [bar, line1, sv, line2, foot] as [NSView] { v.translatesAutoresizingMaskIntoConstraints = false; root.addSubview(v) }
        let top = root.safeAreaLayoutGuide.topAnchor
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: top),
            bar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            bar.heightAnchor.constraint(equalToConstant: 36),
            line1.topAnchor.constraint(equalTo: bar.bottomAnchor),
            line1.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            line1.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            sv.topAnchor.constraint(equalTo: line1.bottomAnchor),
            sv.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            sv.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            line2.topAnchor.constraint(equalTo: sv.bottomAnchor),
            line2.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            line2.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            foot.topAnchor.constraint(equalTo: line2.bottomAnchor),
            foot.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            foot.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            foot.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            foot.heightAnchor.constraint(equalToConstant: 30),
        ])
        window?.toolbar?.validateVisibleItems()
        window?.makeFirstResponder(sv.grid)
        gridSelectionChanged()
        if !doc.isCSV { flash(L("Formüller Excel'de açılınca yeniden hesaplanır."), seconds: 5) }
    }

    @objc private func pickPage(_ sender: Any?) {
        guard let doc = sheetDoc, let sv = sheetView else { return }
        let i = tabs?.selectedSegment ?? tabsPopup?.indexOfSelectedItem ?? 0
        guard i >= 0, i < doc.pages.count else { return }
        sv.grid.show(page: doc.pages[i])
        sv.needsLayout = true
        window?.makeFirstResponder(sv.grid)
    }

    func gridSelectionChanged() {
        guard let sv = sheetView, let doc = sheetDoc else { return }
        let g = sv.grid
        let s = g.selectionRect
        refLabel.stringValue = s.r0 == s.r1 && s.c0 == s.c1 ? FilesA1.ref(g.cursor.r, g.cursor.c)
            : FilesA1.ref(s.r0, s.c0) + ":" + FilesA1.ref(s.r1, s.c1)
        if formulaField.currentEditor() == nil {
            formulaField.stringValue = doc.editText(g.page.cell(g.cursor.r, g.cursor.c))
        }
        formulaField.isEditable = g.page.cell(g.cursor.r, g.cursor.c)?.locked != true && (g.page.path != nil || doc.isCSV)
        // Sayfa seçici yerini korusun (geri alma başka sayfaya geçirebilir)
        if let i = doc.pages.firstIndex(where: { $0 === g.page }) {
            if tabs?.selectedSegment != i { tabs?.selectedSegment = i }
            if let p = tabsPopup, p.indexOfSelectedItem != i { p.selectItem(at: i) }
        }
    }

    func gridEdited() { dirty = true }

    func gridNotice(_ text: String) { flash(text, seconds: 4) }

    private func flash(_ text: String, seconds: TimeInterval) {
        notice.stringValue = text
        noticeTimer?.invalidate()
        noticeTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.notice.stringValue = "" }
        }
    }

    // Formül çubuğu: Return yazar, Esc vazgeçer
    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        guard control === formulaField, let g = sheetView?.grid else { return false }
        switch sel {
        case #selector(NSResponder.insertNewline(_:)):
            g.apply(formulaField.stringValue, at: g.cursor)
            window?.makeFirstResponder(g)
            g.select(FilesCellRef(r: g.cursor.r + 1, c: g.cursor.c))
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            window?.makeFirstResponder(g)
            gridSelectionChanged()
            return true
        default:
            return false
        }
    }

    // MARK: Kaydet

    @objc func save(_ sender: Any?) { save(then: nil) }

    /// `then(true)`: kaydedildi
    private func save(then done: ((Bool) -> Void)?) {
        sheetView?.grid.commitEdit()
        if let doc = textDoc, doc.lossy, !askedLossy {
            askLossy(doc) { [weak self] choice in
                guard let self else { return }
                switch choice {
                case .cancel: done?(false)
                case .copy:
                    self.askedLossy = true
                    let copy = FilesDocFiles.copyURL(for: self.url)
                    self.write(to: copy, done: done)
                case .overwrite:
                    self.askedLossy = true
                    self.write(to: self.url, done: done)
                }
            }
            return
        }
        write(to: url, done: done)
    }

    private enum LossyChoice { case overwrite, copy, cancel }

    private func askLossy(_ doc: FilesTextDoc, _ done: @escaping (LossyChoice) -> Void) {
        guard let w = window else { done(.cancel); return }
        let a = NSAlert()
        if doc.losses.isEmpty {
            a.messageText = L("Belgenin bazı biçimleri korunmayabilir")
            a.informativeText = L("Bu dosya sistemin dönüştürücüsüyle kaydedilir; karmaşık düzenler değişebilir.")
            a.addButton(withTitle: L("Kaydet"))
            a.addButton(withTitle: L("Kopya olarak kaydet"))
        } else {
            a.messageText = L("Kaydedince bu belgedeki %@ silinir", ListFormatter.localizedString(byJoining: doc.losses))
            a.informativeText = L("Asıl dosyayı korumak için kopya olarak kaydedin.")
            a.addButton(withTitle: L("Kopya olarak kaydet"))
            a.addButton(withTitle: L("Yine de üzerine kaydet"))
        }
        a.addButton(withTitle: L("Vazgeç"))
        let copyFirst = !doc.losses.isEmpty
        a.beginSheetModal(for: w) { r in
            switch r {
            case .alertFirstButtonReturn: done(copyFirst ? .copy : .overwrite)
            case .alertSecondButtonReturn: done(copyFirst ? .overwrite : .copy)
            default: done(.cancel)
            }
        }
    }

    private func write(to dest: URL, done: ((Bool) -> Void)?) {
        do {
            if let doc = textDoc, let tv = textView {
                try doc.save(tv.text.attributedString(), to: dest)
            } else if let doc = sheetDoc {
                if dest != doc.url {
                    try FileManager.default.copyItem(at: doc.url, to: dest)
                }
                let target = dest == doc.url ? doc : FilesSheetDoc(url: dest, format: doc.format, pages: doc.pages)
                try target.save(to: dest)
            }
            if dest.fileKey != url.fileKey {
                Self.editors[url.fileKey] = nil
                url = dest
                textDoc?.url = dest
                Self.editors[url.fileKey] = self
                refreshTitle()
            }
            dirty = false
            done?(true)
        } catch {
            let a = NSAlert()
            a.messageText = L("“%@” kaydedilemedi", dest.lastPathComponent)
            a.informativeText = error.localizedDescription
            a.addButton(withTitle: L("Tamam"))
            if let w = window { a.beginSheetModal(for: w) { _ in done?(false) } } else { done?(false) }
        }
    }

    // MARK: Kapatma

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sheetView?.grid.commitEdit()
        guard dirty else { return true }
        let a = NSAlert()
        a.messageText = L("“%@” dosyasındaki değişiklikler kaydedilsin mi?", url.lastPathComponent)
        a.informativeText = L("Kaydetmezseniz değişiklikler kaybolur.")
        a.addButton(withTitle: L("Kaydet"))
        a.addButton(withTitle: L("Vazgeç"))
        a.addButton(withTitle: L("Kaydetme"))
        a.buttons[2].hasDestructiveAction = true
        a.beginSheetModal(for: sender) { [weak self] r in
            guard let self else { return }
            switch r {
            case .alertFirstButtonReturn:
                self.save { ok in if ok { self.window?.close() } }
            case .alertThirdButtonReturn:
                self.dirty = false
                self.window?.close()
            default:
                break
            }
        }
        return false
    }

    func windowWillClose(_ notification: Notification) {
        noticeTimer?.invalidate()
        Self.editors[url.fileKey] = nil
        DispatchQueue.main.async { MainActor.assumeIsolated { FilesManager.shared.editorsChanged() } }
    }

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? { undo }

    // MARK: Kısayollar

    private func handleKey(_ e: NSEvent) -> Bool {
        let mods = e.modifierFlags.intersection([.command, .option, .control, .shift])
        guard mods.contains(.command), let k = e.charactersIgnoringModifiers?.lowercased() else { return false }
        switch (k, mods) {
        case ("s", [.command]): save(nil); return true
        case ("w", [.command]): window?.performClose(nil); return true
        case ("z", [.command]):
            if textView != nil { return false }
            sheetView?.grid.undo(nil); return true
        case ("z", [.command, .shift]):
            if textView != nil { return false }
            sheetView?.grid.redo(nil); return true
        case ("=", [.command]), ("+", [.command]), ("+", [.command, .shift]): zoomIn(nil); return true
        case ("-", [.command]): zoomOut(nil); return true
        case ("0", [.command]): zoomReset(nil); return true
        default:
            // Menü çubuğu yokken düzen kısayolları
            guard NSApp.mainMenu?.performKeyEquivalent(with: e) != true else { return true }
            let map: [String: Selector] = ["c": #selector(NSText.copy(_:)), "v": #selector(NSText.paste(_:)),
                                           "x": #selector(NSText.cut(_:)), "a": #selector(NSText.selectAll(_:))]
            if mods == [.command], let sel = map[k] { return NSApp.sendAction(sel, to: nil, from: self) }
            return false
        }
    }

    // MARK: Yakınlaştırma

    @objc func zoomIn(_ sender: Any?) { zoom(by: 1.25) }
    @objc func zoomOut(_ sender: Any?) { zoom(by: 0.8) }
    @objc func zoomReset(_ sender: Any?) {
        if let tv = textView { tv.animator().magnification = 1 }
        if let g = sheetView?.grid { g.setZoom(1) }
    }

    private func zoom(by k: CGFloat) {
        if let tv = textView {
            let m = min(tv.maxMagnification, max(tv.minMagnification, tv.magnification * k))
            let c = tv.contentView.bounds
            tv.setMagnification(m, centeredAt: NSPoint(x: c.midX, y: c.midY))
        }
        if let g = sheetView?.grid { g.setZoom(g.zoom * k) }
    }

    // MARK: Yazı biçimi

    @objc private func toggleBold(_ sender: Any?) { toggleTrait(.boldFontMask) }
    @objc private func toggleItalic(_ sender: Any?) { toggleTrait(.italicFontMask) }

    private func toggleTrait(_ trait: NSFontTraitMask) {
        guard let t = textView?.text, let storage = t.textStorage else { return }
        let fm = NSFontManager.shared
        let ranges = t.selectedRanges.map(\.rangeValue).filter { $0.length > 0 }
        let probe: NSFont = ranges.first.flatMap { storage.attribute(.font, at: $0.location, effectiveRange: nil) as? NSFont }
            ?? (t.typingAttributes[.font] as? NSFont) ?? .systemFont(ofSize: 12)
        let remove = fm.traits(of: probe).contains(trait)
        func convert(_ f: NSFont) -> NSFont { remove ? fm.convert(f, toNotHaveTrait: trait) : fm.convert(f, toHaveTrait: trait) }
        guard !ranges.isEmpty else {
            t.typingAttributes[.font] = convert(probe)
            return
        }
        for r in ranges where t.shouldChangeText(in: r, replacementString: nil) {
            storage.beginEditing()
            storage.enumerateAttribute(.font, in: r) { v, sub, _ in
                storage.addAttribute(.font, value: convert((v as? NSFont) ?? probe), range: sub)
            }
            storage.endEditing()
            t.didChangeText()
        }
    }

    @objc private func toggleUnderline(_ sender: Any?) {
        guard let t = textView?.text, let storage = t.textStorage else { return }
        let ranges = t.selectedRanges.map(\.rangeValue).filter { $0.length > 0 }
        guard let first = ranges.first else {
            let on = (t.typingAttributes[.underlineStyle] as? Int ?? 0) != 0
            t.typingAttributes[.underlineStyle] = on ? 0 : NSUnderlineStyle.single.rawValue
            return
        }
        let on = (storage.attribute(.underlineStyle, at: first.location, effectiveRange: nil) as? Int ?? 0) != 0
        for r in ranges where t.shouldChangeText(in: r, replacementString: nil) {
            if on { storage.removeAttribute(.underlineStyle, range: r) } else {
                storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: r)
            }
            t.didChangeText()
        }
    }

    @objc private func fontSmaller(_ sender: Any?) { modifySize(4) }
    @objc private func fontLarger(_ sender: Any?) { modifySize(3) }

    private func modifySize(_ tag: Int) {
        guard let t = textView?.text else { return }
        window?.makeFirstResponder(t)
        let b = NSButton()
        b.tag = tag
        NSFontManager.shared.modifyFont(b)
    }

    @objc private func align(_ sender: NSSegmentedControl) {
        guard let t = textView?.text else { return }
        window?.makeFirstResponder(t)
        switch sender.selectedSegment {
        case 0: t.alignLeft(nil)
        case 1: t.alignCenter(nil)
        case 2: t.alignRight(nil)
        default: t.alignJustified(nil)
        }
    }

    @objc private func showFonts(_ sender: Any?) {
        guard let t = textView?.text else { return }
        window?.makeFirstResponder(t)
        NSFontManager.shared.orderFrontFontPanel(nil)
    }

    @objc private func showColors(_ sender: Any?) {
        guard let t = textView?.text else { return }
        window?.makeFirstResponder(t)
        NSApp.orderFrontColorPanel(nil)
    }

    // MARK: Tablo yapısı

    @objc private func insertRow(_ sender: Any?) { sheetView?.grid.insertRow() }
    @objc private func deleteRow(_ sender: Any?) { sheetView?.grid.deleteRow() }
    @objc private func insertColumn(_ sender: Any?) { sheetView?.grid.insertColumn() }
    @objc private func deleteColumn(_ sender: Any?) { sheetView?.grid.deleteColumn() }

    @objc private func openInApp(_ sender: Any?) {
        guard !dirty else {
            NSSound.beep()
            flashOrAlert(L("Önce değişiklikleri kaydedin."))
            return
        }
        NSWorkspace.shared.open(url)
    }

    private func flashOrAlert(_ text: String) {
        if sheetDoc != nil { flash(text, seconds: 4) } else {
            let a = NSAlert()
            a.messageText = text
            a.addButton(withTitle: L("Tamam"))
            if let w = window { a.beginSheetModal(for: w, completionHandler: nil) }
        }
    }

    // MARK: Araç çubuğu

    private enum Item: String, CaseIterable {
        case save, bold, italic, underline, smaller, larger, align, fonts, colors
        case rowAdd, rowDel, colAdd, colDel
        case zoomOut, zoomIn, openApp
        var id: NSToolbarItem.Identifier { NSToolbarItem.Identifier("files.doc." + rawValue) }
    }

    private var items: [Item] {
        switch kind {
        case .sheet: return [.save, .rowAdd, .rowDel, .colAdd, .colDel, .zoomOut, .zoomIn, .openApp]
        case .rich: return [.save, .bold, .italic, .underline, .smaller, .larger, .align, .fonts, .colors, .zoomOut, .zoomIn, .openApp]
        case .plain: return [.save, .zoomOut, .zoomIn, .openApp]
        }
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        var ids: [NSToolbarItem.Identifier] = []
        for i in items {
            ids.append(i.id)
            if i == .save || i == .underline || i == .larger || i == .colors || i == .colDel { ids.append(.space) }
            if i == .zoomIn { ids.append(.flexibleSpace) }
        }
        return ids
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar) + [.space, .flexibleSpace]
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard let item = Item.allCases.first(where: { $0.id == id }) else { return nil }
        let t = NSToolbarItem(itemIdentifier: id)
        func button(_ symbol: String, _ label: String, _ action: Selector) {
            t.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
            t.label = label
            t.toolTip = label
            t.target = self
            t.action = action
            t.isBordered = true
        }
        let structure = sheetDoc?.canChangeStructure ?? FilesSheetDoc.isCSVPath(url)
        switch item {
        case .save: button("square.and.arrow.down", L("Kaydet"), #selector(save(_:))); t.toolTip = L("Kaydet") + "  ⌘S"
        case .bold: button("bold", L("Kalın"), #selector(toggleBold(_:)))
        case .italic: button("italic", L("İtalik"), #selector(toggleItalic(_:)))
        case .underline: button("underline", L("Altı çizili"), #selector(toggleUnderline(_:)))
        case .smaller: button("textformat.size.smaller", L("Yazıyı küçült"), #selector(fontSmaller(_:)))
        case .larger: button("textformat.size.larger", L("Yazıyı büyüt"), #selector(fontLarger(_:)))
        case .fonts: button("textformat", L("Yazı tipleri"), #selector(showFonts(_:)))
        case .colors: button("paintpalette", L("Renkler"), #selector(showColors(_:)))
        case .zoomOut: button("minus.magnifyingglass", L("Uzaklaştır"), #selector(zoomOut(_:))); t.toolTip = L("Uzaklaştır") + "  ⌘−"
        case .zoomIn: button("plus.magnifyingglass", L("Yakınlaştır"), #selector(zoomIn(_:))); t.toolTip = L("Yakınlaştır") + "  ⌘+"
        case .openApp:
            let app = NSWorkspace.shared.urlForApplication(toOpen: url)
            let name = app.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") }
            button("arrow.up.forward.app", name.map { L("%@ ile Aç", $0) } ?? L("Aç"), #selector(openInApp(_:)))
        case .rowAdd: button("plus.rectangle", L("Satır ekle"), #selector(insertRow(_:)))
        case .rowDel: button("minus.rectangle", L("Satırı sil"), #selector(deleteRow(_:)))
        case .colAdd: button("plus.rectangle.portrait", L("Sütun ekle"), #selector(insertColumn(_:)))
        case .colDel: button("minus.rectangle.portrait", L("Sütunu sil"), #selector(deleteColumn(_:)))
        case .align:
            let images = ["text.alignleft", "text.aligncenter", "text.alignright", "text.justify"]
                .compactMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
            let seg = NSSegmentedControl(images: images, trackingMode: .momentary, target: self, action: #selector(align(_:)))
            for (i, tip) in [L("Sola yasla"), L("Ortala"), L("Sağa yasla"), L("İki yana yasla")].enumerated() { seg.setToolTip(tip, forSegment: i) }
            t.view = seg
            t.label = L("Hizalama")
        }
        if [.rowAdd, .rowDel, .colAdd, .colDel].contains(item), !structure {
            t.toolTip = L("Excel dosyalarında yalnız hücreler düzenlenir")
            t.autovalidates = false
            t.isEnabled = false
        }
        return t
    }
}

extension FilesSheetDoc {
    static func isCSVPath(_ url: URL) -> Bool { ["csv", "tsv", "tab"].contains(url.pathExtension.lowercased()) }
}

/// Arka plan sonucunu ana iş parçacığına taşımak için
final class FilesUncheckedBox<T>: @unchecked Sendable {
    let value: T
    init(_ v: T) { value = v }
}
