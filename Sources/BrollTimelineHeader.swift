import AppKit
import CoreMedia
import SwiftUI

// MARK: - B-roll zaman çizelgesi: satır başlıkları
//
// Zaman çizelgesinin solunda, yatay kaydırmada yerinde kalan sütun. Satırlar çizelgeyle aynı hizada (dikey kaydırma
// paylaşılır). Görüntü katmanı: ad, göster / gizle, sesi olan öğe varsa ses aç / kapat ve düzeyi. Ana iz: klip
// sesleri aç / kapat ve düzeyi. Geçiş sesleri: aç / kapat ve düzeyi. Ses katmanı: ses aç / kapat ve düzeyi.
// Düzey sürüklenirken yalnız burada çizilir; fare bırakılınca bir kez kaydedilir (tek geri alma adımı).
// Görüntü satırlarının üstünde ve ses satırlarının altında küçük "+" (boş satır ekler). Satırın üzerine gelince
// küçük silme düğmesi. Sağ tık: yukarı / aşağı taşı, satırı sil (onay yok, geri alınır).

@MainActor final class FilesBrollTimelineHeader: NSView, NSViewToolTipOwner {
    static let width: CGFloat = 116

    weak var editor: FilesMediaEditorController?
    weak var document: FilesMediaTimelineView? { didSet { document?.header = self } }

    enum Control: Equatable {
        case eye(UUID), mute(UUID), volume(UUID), clipAudio, clipVolume, sfxOn, sfxVolume
        case addRow(BrollTrackKind), deleteRow(UUID)
    }

    struct Line {
        let row: FilesMediaTimelineView.Row
        let name: String
        let help: String
        var subtitle: String?
        var eye: (on: Bool, control: Control)?
        var mute: (on: Bool, control: Control)?
        var volume: (value: Double, control: Control, active: Bool)?
    }

    /// Sürüklenen düzey (kaydedilmeden önce)
    private(set) var volumeDrag: (control: Control, value: Double)?
    private var tips: [Int: String] = [:]
    /// İpuçları yalnız yerleri ya da yazıları değişince yeniden kurulur (her çizimde değil)
    private struct Tip: Equatable { let rect: NSRect; let text: String }
    private var pendingTips: [Tip] = []
    private var installedTips: [Tip] = []
    private(set) var tipInstalls = 0
    /// Üzerinde durulan satır (silme düğmesi görünür)
    private(set) var hoverTrack: UUID?
    private var tracking: NSTrackingArea?

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    private var project: MediaEditProject? { document?.project }
    private var p: FilesPalette { document?.palette ?? FilesPalette(theme: .missing, dark: true) }

    // MARK: Satırlar

    func lines() -> [Line] {
        guard let doc = document, let pr = project, pr.isBroll else { return [] }
        let video = pr.videoTracks, audio = pr.audioTracks
        var out: [Line] = []
        for r in doc.rows {
            switch r.kind {
            case .video(let id):
                guard let i = video.firstIndex(where: { $0.id == id }) else { continue }
                let t = video[i]
                var l = Line(row: r, name: L("V%d", i + 2), help: L("Görüntü katmanı"))
                l.eye = (!t.hidden, .eye(id))
                if t.items.contains(where: { $0.media?.hasAudio == true }) {
                    l.mute = (!t.muted, .mute(id))
                    l.volume = (t.volume, .volume(id), !t.muted)
                }
                out.append(l)
            case .main:
                let on = pr.broll?.clipAudio ?? false
                var l = Line(row: r, name: L("V1"), help: L("Ana iz"))
                l.subtitle = L("Klip sesleri")
                l.mute = (on, .clipAudio)
                l.volume = (pr.mixer.clipVolume, .clipVolume, on)
                out.append(l)
            case .sfx:
                var l = Line(row: r, name: L("Efekt"), help: L("Geçiş sesleri"))
                l.mute = (pr.mixer.sfxOn, .sfxOn)
                l.volume = (pr.mixer.sfxVolume, .sfxVolume, pr.mixer.sfxOn)
                out.append(l)
            case .audio(let id):
                guard let i = audio.firstIndex(where: { $0.id == id }) else { continue }
                let t = audio[i]
                var l = Line(row: r, name: L("A%d", i + 1), help: L("Ses katmanı"))
                l.mute = (!t.muted, .mute(id))
                l.volume = (t.volume, .volume(id), !t.muted)
                out.append(l)
            default:
                break
            }
        }
        return out
    }

    func rowRect(_ r: FilesMediaTimelineView.Row) -> NSRect {
        NSRect(x: 0, y: r.y - (document?.vScroll ?? 0), width: bounds.width, height: r.h)
    }

    /// Denetimlerin yerleri
    func iconRect(_ l: Line, slot: Int) -> NSRect {
        let rr = rowRect(l.row)
        let x = bounds.width - 22 - CGFloat(slot) * 20
        let y = l.row.kind == .sfx ? rr.midY - 9 : rr.minY + 3
        return NSRect(x: x, y: y, width: 18, height: 18)
    }

    func iconHitRect(_ l: Line, slot: Int) -> NSRect { iconRect(l, slot: slot).insetBy(dx: -1, dy: -1) }

    var iconCount: (Line) -> Int { { ($0.mute == nil ? 0 : 1) + ($0.eye == nil ? 0 : 1) } }

    /// Kaydırıcının tıklama alanı: simgelerinkiyle hiç çakışmaz (aynı satırdaysa simgeden önce biter, simgelerin
    /// altındaysa simgelerin altından başlar)
    func sliderHitRect(_ l: Line) -> NSRect {
        var r = sliderRect(l).insetBy(dx: -5, dy: -4)
        for slot in 0..<iconCount(l) {
            let ic = iconHitRect(l, slot: slot)
            guard r.intersects(ic) else { continue }
            if l.row.kind == .sfx {
                r.size.width = max(0, ic.minX - r.minX)
            } else {
                let top = ic.maxY
                r.size.height = max(0, r.maxY - top)
                r.origin.y = top
            }
        }
        return r
    }

    func sliderRect(_ l: Line) -> NSRect {
        let rr = rowRect(l.row)
        switch l.row.kind {
        case .sfx:
            return NSRect(x: 44, y: rr.midY - 5, width: bounds.width - 44 - 28, height: 10)
        case .main:
            return NSRect(x: 10, y: rr.minY + 42, width: bounds.width - 22, height: 10)
        default:
            return NSRect(x: 10, y: rr.maxY - 12, width: bounds.width - 22, height: 10)
        }
    }

    // MARK: Çizim

    override func draw(_ dirtyRect: NSRect) {
        guard let doc = document else { return }
        let p = self.p
        pendingTips.removeAll()
        // Zemin ve sağ kenar
        (p.dark ? NSColor(white: 0.07, alpha: 0.55) : NSColor(white: 1, alpha: 0.45)).setFill()
        bounds.fill()
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: NSRect(x: 0, y: FilesMediaTimelineView.rulerH, width: bounds.width,
                                  height: max(0, bounds.height - FilesMediaTimelineView.rulerH))).addClip()
        for l in lines() { drawLine(l, p) }
        for k in [BrollTrackKind.video, .audio] { drawAddRow(k, p) }
        NSGraphicsContext.restoreGraphicsState()
        installTipsIfChanged()
        // Cetvelin karşısı
        p.nsFG.withAlphaComponent(p.dark ? 0.035 : 0.03).setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: FilesMediaTimelineView.rulerH).fill()
        p.nsFG.withAlphaComponent(0.10).setFill()
        NSRect(x: 0, y: FilesMediaTimelineView.rulerH - 1, width: bounds.width, height: 1).fill()
        p.nsFG.withAlphaComponent(p.dark ? 0.12 : 0.12).setFill()
        NSRect(x: bounds.width - 1, y: 0, width: 1, height: bounds.height).fill()
        _ = doc
    }

    private func drawLine(_ l: Line, _ p: FilesPalette) {
        let rr = rowRect(l.row)
        guard rr.maxY > FilesMediaTimelineView.rulerH else { return }
        // Satır zemini (çizelgedeki bantlarla aynı)
        switch l.row.kind {
        case .video: p.nsFG.withAlphaComponent(p.dark ? 0.035 : 0.03).setFill(); rr.fill()
        case .audio: (document?.addedTint ?? .systemTeal).withAlphaComponent(p.dark ? 0.05 : 0.045).setFill(); rr.fill()
        case .main: p.nsFG.withAlphaComponent(p.dark ? 0.06 : 0.045).setFill(); rr.fill()
        case .sfx: p.nsFG.withAlphaComponent(p.dark ? 0.025 : 0.02).setFill(); rr.fill()
        default: break
        }
        let nameAttr: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11, weight: .semibold),
                                                       .foregroundColor: p.nsFG.withAlphaComponent(0.85)]
        let nameY = l.row.kind == .sfx ? rr.midY - 7 : rr.minY + 5
        (l.name as NSString).draw(with: NSRect(x: 10, y: nameY, width: 40, height: 14),
                                  options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: nameAttr)
        addTip(NSRect(x: 0, y: rr.minY, width: 44, height: min(rr.height, 20)), l.help)
        if let sub = l.subtitle {
            let attr: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 10),
                                                       .foregroundColor: p.nsFG.withAlphaComponent(0.55)]
            (sub as NSString).draw(with: NSRect(x: 10, y: rr.minY + 22, width: bounds.width - 20, height: 13),
                                   options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attr)
        }
        var slot = 0
        if let m = l.mute {
            let r = iconRect(l, slot: slot)
            let name: String
            switch m.control {
            case .clipAudio, .sfxOn, .mute: name = m.on ? "speaker.wave.2.fill" : "speaker.slash.fill"
            default: name = "speaker.wave.2.fill"
            }
            drawIcon(name, r, on: m.on, p)
            addTip(r, muteHelp(m.control, on: m.on))
            slot += 1
        }
        if let e = l.eye {
            let r = iconRect(l, slot: slot)
            drawIcon(e.on ? "eye" : "eye.slash", r, on: e.on, p)
            addTip(r, e.on ? L("Katmanı gizle") : L("Katmanı göster"))
        }
        if let id = l.row.kind.trackID, id == hoverTrack, let r = deleteRect(l) {
            drawIcon("trash", r, on: true, p)
            addTip(r, L("Satırı sil"))
        }
        if let v = l.volume {
            let value = volumeDrag?.control == v.control ? volumeDrag!.value : v.value
            drawSlider(sliderRect(l), value: value, active: v.active, dragging: volumeDrag?.control == v.control, p)
            addTip(sliderHitRect(l), L("Ses düzeyi") + ": " + LPercent(Int((value * 100).rounded())))
        }
    }

    /// Satırın silme düğmesi (yalnız üzerine gelince): simgelerin solunda
    func deleteRect(_ l: Line) -> NSRect? {
        guard l.row.kind.trackID != nil else { return nil }
        return iconRect(l, slot: iconCount(l))
    }

    /// "+" düğmesi: görüntü satırlarının üstündeki, ses satırlarının altındaki ince satırda (sağda)
    func addRowRect(_ kind: BrollTrackKind) -> NSRect? {
        guard let doc = document, let r = doc.row(kind == .video ? .newVideo : .newAudio) else { return nil }
        let rr = rowRect(r)
        return NSRect(x: bounds.width - 24, y: rr.midY - 8, width: 18, height: 16)
    }

    private func drawAddRow(_ kind: BrollTrackKind, _ p: FilesPalette) {
        guard let r = addRowRect(kind), r.maxY > FilesMediaTimelineView.rulerH else { return }
        p.nsFG.withAlphaComponent(p.dark ? 0.08 : 0.07).setFill()
        NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4).fill()
        if let img = document?.symbol("plus", p.nsFG.withAlphaComponent(0.75), size: 9) {
            let s = img.size
            img.draw(in: NSRect(x: r.midX - s.width / 2, y: r.midY - s.height / 2, width: s.width, height: s.height),
                     from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        addTip(r, kind == .video ? L("Görüntü satırı ekle") : L("Ses satırı ekle"))
    }

    private func muteHelp(_ c: Control, on: Bool) -> String {
        switch c {
        case .clipAudio: return on ? L("Klip seslerini kapat") : L("Klip seslerini aç")
        case .sfxOn: return on ? L("Geçiş seslerini kapat") : L("Geçiş seslerini aç")
        default: return on ? L("Sesi kapat") : L("Sesi geri aç")
        }
    }

    private func drawIcon(_ name: String, _ r: NSRect, on: Bool, _ p: FilesPalette) {
        let color = on ? p.nsFG.withAlphaComponent(0.8) : p.brollInk
        if !on {
            p.accent.opacityNS(p.dark ? 0.16 : 0.12).setFill()
            NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4).fill()
        }
        guard let img = document?.symbol(name, color, size: 10) else { return }
        let s = img.size
        img.draw(in: NSRect(x: r.midX - s.width / 2, y: r.midY - s.height / 2, width: s.width, height: s.height),
                 from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    private func drawSlider(_ r: NSRect, value: Double, active: Bool, dragging: Bool, _ p: FilesPalette) {
        let track = NSRect(x: r.minX, y: r.midY - 1.5, width: r.width, height: 3)
        p.nsFG.withAlphaComponent(p.dark ? 0.16 : 0.14).setFill()
        NSBezierPath(roundedRect: track, xRadius: 1.5, yRadius: 1.5).fill()
        let v = CGFloat(max(0, min(1, value)))
        let fillColor = active ? p.nsAccent : p.nsFG.withAlphaComponent(0.35)
        fillColor.setFill()
        NSBezierPath(roundedRect: NSRect(x: track.minX, y: track.minY, width: track.width * v, height: 3), xRadius: 1.5, yRadius: 1.5).fill()
        let kx = track.minX + track.width * v
        let knob = NSRect(x: kx - 4.5, y: r.midY - 4.5, width: 9, height: 9)
        (p.dark ? NSColor(white: 0.92, alpha: 1) : NSColor.white).setFill()
        let kp = NSBezierPath(ovalIn: knob)
        kp.fill()
        p.nsFG.withAlphaComponent(0.25).setStroke()
        kp.lineWidth = 0.5
        kp.stroke()
        if dragging {
            let text = LPercent(Int((value * 100).rounded())) as NSString
            let attr: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .semibold),
                                                       .foregroundColor: p.nsFG.withAlphaComponent(0.9)]
            let s = text.size(withAttributes: attr)
            let x = min(max(r.minX, kx - s.width / 2), r.maxX - s.width)
            text.draw(at: NSPoint(x: x, y: r.minY - s.height - 1), withAttributes: attr)
        }
    }

    // MARK: İpuçları

    private func addTip(_ r: NSRect, _ s: String) {
        // Cetvelin altında kalan (kaydırılmış) satırların ipucu yok
        let c = r.intersection(NSRect(x: 0, y: FilesMediaTimelineView.rulerH, width: bounds.width,
                                      height: max(0, bounds.height - FilesMediaTimelineView.rulerH)))
        guard !c.isEmpty else { return }
        pendingTips.append(Tip(rect: c, text: s))
    }

    private func installTipsIfChanged() {
        guard pendingTips != installedTips else { return }
        removeAllToolTips()
        tips.removeAll()
        for t in pendingTips { tips[addToolTip(t.rect, owner: self, userData: nil)] = t.text }
        installedTips = pendingTips
        tipInstalls += 1
    }

    nonisolated func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        MainActor.assumeIsolated { tips[tag] ?? "" }
    }

    // MARK: Fare

    /// Tıklanan denetim
    func control(at pt: NSPoint) -> (Control, Line)? {
        for k in [BrollTrackKind.video, .audio] {
            if let r = addRowRect(k), r.insetBy(dx: -2, dy: -1).contains(pt), let doc = document,
               let row = doc.row(k == .video ? .newVideo : .newAudio) {
                return (.addRow(k), Line(row: row, name: "", help: ""))
            }
        }
        for l in lines() {
            if let id = l.row.kind.trackID, id == hoverTrack, let r = deleteRect(l), r.insetBy(dx: -1, dy: -1).contains(pt) {
                return (.deleteRow(id), l)
            }
            var slot = 0
            if let m = l.mute {
                if iconHitRect(l, slot: slot).contains(pt) { return (m.control, l) }
                slot += 1
            }
            if let e = l.eye, iconHitRect(l, slot: slot).contains(pt) { return (e.control, l) }
            if let v = l.volume, sliderHitRect(l).contains(pt) { return (v.control, l) }
        }
        return nil
    }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        guard pt.y > FilesMediaTimelineView.rulerH, let (c, l) = control(at: pt) else { return }
        switch c {
        case .volume, .clipVolume, .sfxVolume:
            volumeDrag = (c, sliderValue(l, pt))
            needsDisplay = true
        default:
            toggle(c)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let d = volumeDrag, let l = lines().first(where: { $0.volume?.control == d.control }) else { return }
        volumeDrag = (d.control, sliderValue(l, convert(event.locationInWindow, from: nil)))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let d = volumeDrag else { return }
        volumeDrag = nil
        setVolume(d.control, d.value)
        needsDisplay = true
    }

    private func sliderValue(_ l: Line, _ pt: NSPoint) -> Double {
        let r = sliderRect(l)
        let v = Double((pt.x - r.minX) / max(1, r.width))
        return (max(0, min(1, v)) * 100).rounded() / 100
    }

    /// Aç / kapat (tek geri alma adımı)
    func toggle(_ c: Control) {
        guard let pr = project else { return }
        switch c {
        case .eye(let id): if let t = pr.track(id) { pr.setTrackHidden(id, !t.hidden) }
        case .mute(let id): if let t = pr.track(id) { pr.setTrackMuted(id, !t.muted) }
        case .clipAudio: pr.setClipAudio(!(pr.broll?.clipAudio ?? false))
        case .sfxOn:
            var m = pr.mixer
            m.sfxOn.toggle()
            pr.setMixer(m)
        case .addRow(let k): editor?.addRow(k)
        case .deleteRow(let id): editor?.deleteRow(id); setHover(nil)
        default: break
        }
    }

    // MARK: Üzerine gelme (silme düğmesi)

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                               owner: self)
        addTrackingArea(t)
        tracking = t
    }

    override func mouseMoved(with event: NSEvent) { hover(at: convert(event.locationInWindow, from: nil)) }
    override func mouseExited(with event: NSEvent) { setHover(nil) }

    /// Deneme düzeneği de çağırır
    func hover(at pt: NSPoint) {
        guard pt.y > FilesMediaTimelineView.rulerH, let doc = document,
              let r = doc.rows.first(where: { rowRect($0).contains(pt) }) else { setHover(nil); return }
        setHover(r.kind.trackID)
    }

    func setHover(_ id: UUID?) {
        guard hoverTrack != id else { return }
        hoverTrack = id
        needsDisplay = true
    }

    /// Düzeyi kaydet (tek geri alma adımı)
    func setVolume(_ c: Control, _ v: Double) {
        guard let pr = project else { return }
        switch c {
        case .volume(let id): pr.setTrackVolume(id, v)
        case .clipVolume:
            var m = pr.mixer
            m.clipVolume = v
            pr.setMixer(m)
        case .sfxVolume:
            var m = pr.mixer
            m.sfxVolume = v
            pr.setMixer(m)
        default: break
        }
    }

    /// Deneme düzeneği: düzey sürüklemesini göster
    func showVolumeDrag(_ c: Control?, _ v: Double) { volumeDrag = c.map { ($0, v) }; needsDisplay = true }

    override func scrollWheel(with event: NSEvent) {
        guard let doc = document, doc.canScrollRows else { super.scrollWheel(with: event); return }
        let dy = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 8
        doc.scrollRows(by: -dy)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let pt = convert(event.locationInWindow, from: nil)
        guard let pr = project, let doc = document,
              let r = doc.rows.first(where: { rowRect($0).contains(pt) }), let id = r.kind.trackID else { return nil }
        return Self.rowMenu(id, editor: editor, project: pr)
    }

    /// Satırın sağ tık menüsü: yukarı / aşağı taşı (kendi türünün içinde), sil
    static func rowMenu(_ id: UUID, editor: FilesMediaEditorController?, project pr: MediaEditProject) -> NSMenu {
        var up = FilesBrollMenu.Item(L("Yukarı taşı"), "arrow.up", false) { editor?.moveRow(id, by: -1) }
        var down = FilesBrollMenu.Item(L("Aşağı taşı"), "arrow.down", false) { editor?.moveRow(id, by: 1) }
        if editor?.canMoveRow(id, by: -1) != true { up.action = nil }
        if editor?.canMoveRow(id, by: 1) != true { down.action = nil }
        return FilesBrollMenu.make([up, down, .separator,
                                    .init(L("Satırı sil"), "trash", false) { if let editor { editor.deleteRow(id) } else { pr.removeTrack(id) } }])
    }
}

extension Color {
    /// SwiftUI rengini AppKit'te saydamlıkla kullan
    func opacityNS(_ a: CGFloat) -> NSColor { NSColor(self).withAlphaComponent(a) }
}
