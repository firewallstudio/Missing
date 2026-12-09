import AppKit
import SwiftUI
import CoreMedia

// B-roll düzenleyicisinin denetimleri: araç şeridinin altındaki şerit (biçim, klip sesleri, geçişler,
// seçili parçanın hızı / süresi / hareketi) ve zaman çizelgesindeki geçiş işaretinin açtığı panel.

extension FilesPalette {
    /// Vurgu rengiyle yazılan B-roll yazı ve çizgileri: glass açıkta lavanta açık zeminde okunmuyor, koyusu
    var brollInk: NSColor {
        theme == .glass && !dark ? NSColor(srgbRed: 0.40, green: 0.27, blue: 0.86, alpha: 1) : nsAccent
    }
}

/// Araç şeridinin altındaki B-roll şeridi
struct FilesBrollBar: View {
    @ObservedObject var state: FilesMediaEditorState
    @ObservedObject var project: MediaEditProject
    let editor: FilesMediaEditorController
    @ObservedObject private var prefs = FilesMediaEditorPrefs.shared
    @Environment(\.filesPalette) private var p

    static let height: CGFloat = 40

    /// "Ses" çipinin menüsü: dosyadan, ya da paketteki efekt seslerinden biri (gruplar alt menü) oynatma başına
    static func soundChipItems(_ editor: FilesMediaEditorController) -> [FilesBrollMenu.Item] {
        var items: [FilesBrollMenu.Item] = [.init(L("Dosyadan…"), "folder", false) { editor.addLayerFiles(.audio) }]
        let groups: [FilesBrollMenu.Item] = BrollSFXGroup.allCases.compactMap { g in
            let kinds = BrollSFX.offered(in: g).filter { BrollSFX.bundledURL($0) != nil }
            guard !kinds.isEmpty else { return nil }
            return .init(g.title, sub: kinds.map { k in .init(k.title, nil, false) { editor.addSoundEffect(k) } })
        }
        if !groups.isEmpty { items.append(.init(L("Efekt sesleri"), sub: groups)) }
        return items
    }

    private var settings: BrollSettings { project.broll ?? BrollSettings() }

    private var selected: MediaSegment? {
        guard let id = state.selectedID else { return nil }
        return project.segments.first { $0.id == id }
    }

    var body: some View {
        // Dar pencerede ekle düğmeleri yalnız simge, dosya adı gizli
        ViewThatFits(in: .horizontal) {
            row(compact: false)
            row(compact: true)
        }
        .padding(.horizontal, 16)
        .frame(height: Self.height)
    }

    private func row(compact: Bool) -> some View {
        HStack(spacing: 6) {
            canvasMenu
            transitionsMenu
            if settings.style == nil && project.segments.count > 1 {
                chip("shuffle", compact ? nil : L("Yeniden karıştır"), help: L("Geçişleri yeniden dağıt")) { project.reshuffle() }
            }
            divider
            chip("photo.badge.plus", compact ? nil : L("Medya"),
                 help: L("Oynatma başına görsel ya da video katmanı ekle. Dosyayı ana izin üstüne sürükleyerek de eklersin")) {
                editor.addLayerFiles(.video)
            }
            menuChip("waveform.badge.plus", compact ? nil : L("Ses"),
                     help: L("Oynatma başına ses katmanı ekle. Dosyayı ana izin altına sürükleyerek de eklersin")) {
                Self.soundChipItems(editor)
            }
            chip("textformat", compact ? nil : L("Yazı"), help: L("Hazır yazı tasarımlarından birini oynatma başına ekle")) {
                editor.showTitleGallery()
            }
            chip("wand.and.stars", compact ? nil : L("Efektler"), on: prefs.effectsOpen,
                 help: prefs.effectsOpen ? L("Efekt kitaplığını kapat") : L("Efekt kitaplığını aç")) {
                prefs.effectsOpen.toggle()
            }
            Spacer(minLength: 8)
            clipControls(compact: compact)
        }
    }

    private var divider: some View {
        Rectangle().fill(p.fg.opacity(p.dark ? 0.14 : 0.12)).frame(width: 1, height: 18).padding(.horizontal, 4)
    }

    // MARK: Proje

    private var canvasMenu: some View {
        menuChip(settings.canvas.symbol, L("Biçim") + ": " + settings.canvas.title, help: L("Videonun en boy oranı")) {
            BrollCanvas.allCases.map { c in .init(c.title, c.symbol, c == settings.canvas) { project.setCanvas(c) } }
        }
    }

    private var transitionsMenu: some View {
        menuChip(settings.style?.symbol ?? "sparkles", L("Geçişler") + ": " + (settings.style?.title ?? L("Karışık")),
                 help: L("Bütün geçişler. Tek bir geçişi değiştirmek için çizelgedeki işarete tıkla")) {
            [.init(L("Karışık"), "sparkles", settings.style == nil) { project.setMixed() }, .separator]
            + BrollTransitionKind.gallery.map { k in
                .init(k.title, k.symbol, settings.style == k) { project.setAllTransitions(.standard(k, pace: settings.pace)) }
            }
        }
    }

    // MARK: Seçili parça

    @ViewBuilder private func clipControls(compact: Bool) -> some View {
        if let seg = selected, let clip = seg.clip {
            if !compact {
                Text(seg.source.lastPathComponent)
                    .font(.system(size: 11.5))
                    .foregroundStyle(p.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 160, alignment: .trailing)
            }
            if clip.isStill {
                durationMenu(seg)
                motionMenu(seg, clip)
            } else {
                speedMenu(seg, clip)
                fullLengthChip(seg, compact: compact)
            }
        } else if let (_, it) = editor.selectedItem {
            // Katman öğesi: ayarları sahnenin yanındaki panelde
            Text(it.title?.preset.title ?? it.media?.source.lastPathComponent ?? "")
                .font(.system(size: 11.5))
                .foregroundStyle(p.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: compact ? 120 : 220, alignment: .trailing)
        } else if !compact {
            Text(L("Hızı ya da hareketi değiştirmek için bir parça seç"))
                .font(.system(size: 11.5))
                .foregroundStyle(p.secondary.opacity(0.8))
                .lineLimit(1)
        }
    }

    /// Kaynağın tamamı: kısaltılmış videoyu tek adımda tam uzunluğuna getir
    @ViewBuilder private func fullLengthChip(_ seg: MediaSegment, compact: Bool) -> some View {
        let full = project.source(for: seg).map { src -> Bool in
            let whole = src.videoTimeRange.duration > .zero ? src.videoTimeRange : CMTimeRange(start: .zero, duration: src.duration)
            return abs(seg.range.start.seconds - whole.start.seconds) < 0.02 && abs(seg.range.end.seconds - whole.end.seconds) < 0.02
        } ?? true
        chip("arrow.left.and.right", compact ? nil : L("Tam uzunluk"),
             help: L("Videonun tamamını kullan. Kısaltılmış parçayı tek adımda tam uzunluğuna getirir")) {
            project.useFullSource(seg.id)
        }
        .disabled(full)
        .opacity(full ? 0.45 : 1)
    }

    static let stillDurations: [Double] = [1, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10]

    private func durationMenu(_ seg: MediaSegment) -> some View {
        let cur = seg.range.duration.seconds
        return menuChip("timer", L("Süre") + ": " + Self.seconds(cur),
                        help: L("Görselin ekranda kalma süresi. Kenarını sürükleyerek de değişir")) {
            Self.stillDurations.map { d in .init(Self.seconds(d), nil, abs(cur - d) < 0.02) { project.setStillDuration(seg.id, d) } }
        }
    }

    private func motionMenu(_ seg: MediaSegment, _ clip: BrollClip) -> some View {
        menuChip(clip.motion.symbol, L("Hareket") + ": " + clip.motion.title, help: L("Görselin yavaşça yakınlaşması ya da kayması")) {
            BrollMotion.allCases.map { m in .init(m.title, m.symbol, m == clip.motion) { project.setMotion(seg.id, m) } }
        }
    }

    private func speedMenu(_ seg: MediaSegment, _ clip: BrollClip) -> some View {
        menuChip("speedometer", L("Hız") + ": " + clip.speed.title, on: !clip.speed.isNormal,
                 help: L("Sabit hız ya da geçişlere doğru hızlanan eğri")) {
            BrollCurve.allCases.map { c in
                let s = BrollSpeed(curve: c, rate: 1)
                return FilesBrollMenu.Item(s.title, nil, clip.speed == s) { project.setSpeed(seg.id, s) }
            } + [.separator] + BrollSpeed.rates.filter { abs($0 - 1) > 0.001 }.map { r in
                let s = BrollSpeed(curve: .constant, rate: r)
                return FilesBrollMenu.Item(s.title, nil, clip.speed == s) { project.setSpeed(seg.id, s) }
            }
        }
    }

    /// Menü açan çip: menü tıklanınca kurulur (o anki duruma göre)
    private func menuChip(_ symbol: String, _ title: String?, on: Bool = false, help: String,
                          _ items: @escaping () -> [FilesBrollMenu.Item]) -> some View {
        Button { FilesBrollMenu.pop(items()) } label: {
            HStack(spacing: 0) {
                chipLabel(symbol, title, on: on, chevron: true)
            }
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help(help)
    }

    // MARK: Parçalar

    static func seconds(_ s: Double) -> String {
        let f = NumberFormatter()
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 1
        f.locale = AppLanguage.active.locale
        return (f.string(from: NSNumber(value: s)) ?? "\(s)") + " " + L("sn")
    }

    private func chipLabel(_ symbol: String, _ title: String?, on: Bool = false, chevron: Bool = false) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 11, weight: .medium)).frame(width: 14)
            if let title { Text(title).font(.system(size: 11.5)).lineLimit(1).fixedSize() }
            if chevron { Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).opacity(0.6) }
        }
        .foregroundStyle(on ? Color(nsColor: p.brollInk) : p.fg.opacity(0.85))
        .padding(.horizontal, 9)
        .frame(height: p.theme == .windows ? 28 : 24)
        .background(RoundedRectangle(cornerRadius: p.theme == .glass ? 12 : (p.theme == .windows ? 4 : 6), style: .continuous)
            .fill(on ? p.accent.opacity(p.dark ? 0.16 : 0.10) : p.controlFill))
        .contentShape(Rectangle())
    }

    private func chip(_ symbol: String, _ title: String?, on: Bool = false, help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { chipLabel(symbol, title, on: on) }
            .buttonStyle(.plain)
            .help(help)
            .accessibilityLabel(title ?? help)
    }
}

/// Çiplerin açtığı menü (sistem menüsü, imlecin altında)
@MainActor enum FilesBrollMenu {
    struct Item {
        var title = ""
        var symbol: String?
        var checked = false
        var action: (() -> Void)?
        var isSeparator = false
        /// Alt menü
        var sub: [Item]?
        init(_ title: String, _ symbol: String?, _ checked: Bool, _ action: @escaping () -> Void) {
            self.title = title; self.symbol = symbol; self.checked = checked; self.action = action
        }
        init(_ title: String, symbol: String? = nil, sub: [Item]) { self.title = title; self.symbol = symbol; self.sub = sub }
        private init() { isSeparator = true }
        static var separator: Item { Item() }
    }

    final class Target: NSObject {
        let action: () -> Void
        init(_ a: @escaping () -> Void) { action = a }
        @objc func run(_ sender: Any?) { action() }
    }

    static func pop(_ items: [Item]) {
        let menu = make(items)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    /// Sağ tık menüsü (gösterilmeden kurulur; hedefler öğelerde tutulur). Eylemi olmayan öğe soluk
    static func make(_ items: [Item]) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for it in items {
            if it.isSeparator { menu.addItem(.separator()); continue }
            if let sub = it.sub {
                let mi = NSMenuItem(title: it.title, action: nil, keyEquivalent: "")
                if let s = it.symbol { mi.image = NSImage(systemSymbolName: s, accessibilityDescription: nil) }
                mi.submenu = make(sub)
                mi.submenu?.title = it.title
                menu.addItem(mi)
                continue
            }
            let t = Target(it.action ?? {})
            let mi = NSMenuItem(title: it.title, action: #selector(Target.run(_:)), keyEquivalent: "")
            mi.target = t
            mi.representedObject = t
            mi.isEnabled = it.action != nil
            mi.state = it.checked ? .on : .off
            if let s = it.symbol { mi.image = NSImage(systemSymbolName: s, accessibilityDescription: nil) }
            menu.addItem(mi)
        }
        return menu
    }
}

// MARK: Geçiş paneli

/// Zaman çizelgesindeki geçiş işaretine tıklanınca açılan panel: tür, süre, hepsine uygula
struct FilesBrollTransitionPanel: View {
    @ObservedObject var project: MediaEditProject
    let segmentID: UUID
    let palette: FilesPalette
    @State private var seconds: Double = 0.8

    private var p: FilesPalette { palette }

    private var transition: BrollTransition {
        project.segments.first { $0.id == segmentID }?.clip?.transition ?? .cut
    }

    static let width: CGFloat = 300

    var body: some View {
        let t = transition
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Geçiş")).font(.system(size: 12, weight: .semibold)).foregroundStyle(p.fg.opacity(0.9))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach(BrollTransitionKind.gallery) { k in
                    kindButton(k, selected: t.kind == k)
                }
            }
            HStack(spacing: 8) {
                Text(L("Süre")).font(.system(size: 11.5)).foregroundStyle(p.secondary)
                Slider(value: $seconds, in: 0.2...2.0, step: 0.1) { editing in
                    if !editing { apply(BrollTransition(kind: transition.kind, seconds: seconds)) }
                }
                .controlSize(.small)
                .tint(p.accent)
                .disabled(t.kind == .cut)
                Text(FilesBrollBar.seconds(t.kind == .cut ? 0 : seconds))
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(p.fg.opacity(0.8))
                    .frame(width: 44, alignment: .trailing)
            }
            .help(L("Kısa parçalarda geçiş kendiliğinden kısalır"))
            soundRow(t)
            HStack {
                Spacer()
                Button(L("Hepsine uygula")) { project.setAllTransitions(transition) }
                    .filesButton(.normal, p, small: true)
                    .help(L("Bu geçişi bütün birleşim yerlerine uygula"))
            }
        }
        .padding(14)
        .frame(width: Self.width)
        .onAppear { seconds = t.kind == .cut ? t.kind.defaultSeconds : t.seconds }
    }

    private func apply(_ t: BrollTransition) {
        guard t != transition else { return }
        project.setTransition(after: segmentID, t)
    }

    // MARK: Geçiş sesi

    /// "Otomatik (Vuş)" / "Yok" / sesin adı. `auto`: otomatikte gerçekten çalacak ses (`autoSFXKind(after:)`)
    static func soundTitle(_ s: BrollSFXChoice, auto: BrollSFXKind?) -> String {
        switch s {
        case .auto:
            if let k = auto { return L("Otomatik") + " (" + k.title + ")" }
            return L("Otomatik")
        case .none: return L("Yok")
        case .kind(let k): return k.title
        }
    }

    private func soundRow(_ t: BrollTransition) -> some View {
        HStack(spacing: 8) {
            Text(L("Ses")).font(.system(size: 11.5)).foregroundStyle(p.secondary)
            Spacer(minLength: 4)
            Menu {
                soundButton(L("Otomatik"), .auto, t.sound)
                soundButton(L("Yok"), .none, t.sound)
                Divider()
                ForEach(BrollSFXGroup.allCases) { g in
                    let kinds = BrollSFX.offered(in: g)
                    if !kinds.isEmpty {
                        Menu {
                            ForEach(kinds) { k in soundButton(k.title, .kind(k), t.sound) }
                        } label: {
                            if case .kind(let cur) = t.sound, kinds.contains(cur) { Label(g.title, systemImage: "checkmark") } else { Text(g.title) }
                        }
                    }
                }
            } label: {
                Text(Self.soundTitle(t.sound, auto: project.autoSFXKind(after: segmentID))).font(.system(size: 11.5))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .help(L("Geçişte çalan ses. Otomatik: geçişin türüne uyan ses"))
    }

    /// Menünün ağacı (görünümle aynı sıra; deneme düzeneği yazdırır): Otomatik, Yok, sonra her grup alt menü
    struct SoundNode: Equatable {
        let title: String
        var choice: BrollSFXChoice?
        var checked = false
        var children: [SoundNode] = []
    }

    static func soundMenuTree(current: BrollSFXChoice) -> [SoundNode] {
        var out = [SoundNode(title: L("Otomatik"), choice: .auto, checked: current == .auto),
                   SoundNode(title: L("Yok"), choice: BrollSFXChoice.none, checked: current == .none)]
        for g in BrollSFXGroup.allCases {
            let kinds = BrollSFX.offered(in: g)
            guard !kinds.isEmpty else { continue }
            let children = kinds.map { SoundNode(title: $0.title, choice: .kind($0), checked: current == .kind($0)) }
            out.append(SoundNode(title: g.title, checked: children.contains { $0.checked }, children: children))
        }
        return out
    }

    private func soundButton(_ title: String, _ s: BrollSFXChoice, _ cur: BrollSFXChoice) -> some View {
        Button {
            if s != transition.sound { project.setTransitionSound(after: segmentID, s) }
        } label: {
            if s == cur { Label(title, systemImage: "checkmark") } else { Text(title) }
        }
    }

    private func kindButton(_ k: BrollTransitionKind, selected: Bool) -> some View {
        Button {
            if k == .cut { apply(.cut) } else {
                if transition.kind == .cut { seconds = k.defaultSeconds }
                apply(BrollTransition(kind: k, seconds: seconds))
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: k.symbol).font(.system(size: 13, weight: .medium))
                Text(k.title).font(.system(size: 10.5)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .foregroundStyle(selected ? (p.theme == .windows && p.dark ? Color.black : Color.white) : p.fg.opacity(0.85))
            .background(RoundedRectangle(cornerRadius: p.theme == .windows ? 4 : 7, style: .continuous)
                .fill(selected ? p.accent : p.controlFill))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension FilesMediaEditorController {
    /// Geçiş işaretinin panelini aç (`i` ile `i + 1` arası)
    func showTransitionPopover(afterIndex i: Int, rect: NSRect, in view: NSView) {
        guard let project = state.project, project.segments.indices.contains(i), i < project.segments.count - 1 else { return }
        transitionPopover?.close()
        let panel = FilesBrollTransitionPanel(project: project, segmentID: project.segments[i].id,
                                              palette: FilesPalette.current(for: window.effectiveAppearance))
            .environment(\.filesPalette, FilesPalette.current(for: window.effectiveAppearance))
        let host = NSHostingController(rootView: panel)
        let pop = NSPopover()
        pop.behavior = .transient
        pop.contentViewController = host
        pop.delegate = transitionPopoverDelegate
        popoverTransitionIndex = i
        transitionPopover = pop
        timeline.document.needsDisplay = true
        FilesMediaEditor.presentPopover(pop, rect, view)
    }

    func transitionPopoverClosed() {
        popoverTransitionIndex = nil
        transitionPopover = nil
        timeline.document.needsDisplay = true
    }
}

/// Panel kapanınca işaret vurgusu kalkar
final class FilesBrollPopoverDelegate: NSObject, NSPopoverDelegate {
    weak var editor: FilesMediaEditorController?
    func popoverDidClose(_ notification: Notification) {
        MainActor.assumeIsolated { editor?.transitionPopoverClosed() }
    }
}

extension FilesMediaEditor {
    /// Paneli göster (deneme düzeneği bunu değiştirip hiçbir şey göstermez)
    static var presentPopover: (NSPopover, NSRect, NSView) -> Void = { pop, rect, view in
        pop.show(relativeTo: rect, of: view, preferredEdge: .maxY)
    }
}
