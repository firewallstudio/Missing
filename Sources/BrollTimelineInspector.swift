import AppKit
import SwiftUI
import CoreMedia

// MARK: - B-roll: seçili parçanın / öğenin ayarları (sahnenin yanında)
//
// Ana izdeki parça (video ya da görsel) ve görüntü katmanındaki görsel / video: görünüş denetçisi
// (FilesBrollLookInspector: dönüşüm, kırpma, birleştirme, efektler), öğede altında yumuşak giriş / çıkış. Yazı: yazı
// denetçisi, altında aynı kaydırmada görünüş (`isTitle`). Ses: yumuşak giriş ve çıkış. Her değişiklik hemen
// görüntüye yansır (yalnız görünüş değiştiyse oynatıcı yeniden kurulmaz); aynı ayarın art arda değişiklikleri (yazı
// yazmak, kaydırıcı sürüklemek) tek geri alma adımıdır (MediaEditProject.coalescing).

struct FilesBrollInspectorSlot: View {
    @ObservedObject var state: FilesMediaEditorState
    @ObservedObject var project: MediaEditProject
    let editor: FilesMediaEditorController
    @Environment(\.filesPalette) private var p

    static let width: CGFloat = FilesBrollTitleInspector.width

    /// Gösterilir mi: katman öğesi ya da ana izde video / görsel parça seçili
    static func shows(_ state: FilesMediaEditorState, _ project: MediaEditProject) -> Bool {
        guard let id = state.selectedID else { return false }
        return project.item(id) != nil || project.segments.contains { $0.id == id && $0.clip != nil }
    }

    var body: some View {
        if let id = state.selectedID, let (track, it) = project.item(id) {
            let (symbol, kind) = kindTitle(track, it)
            panel(symbol, kind, it.title?.preset.title ?? it.media?.source.lastPathComponent ?? "", id: it.id) {
                content(track, it)
            }
        } else if let id = state.selectedID, let seg = project.segments.first(where: { $0.id == id }), let clip = seg.clip {
            panel(clip.isStill ? "photo" : "film", (clip.isStill ? L("Görsel") : L("Video")) + " · V1",
                  seg.source.lastPathComponent, id: seg.id) {
                look(seg.id, transform: clip.transform, effects: clip.effects, isTitle: false)
            }
        }
    }

    private func panel<C: View>(_ symbol: String, _ kind: String, _ name: String, id: UUID,
                                @ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 0) {
            Rectangle().fill(p.divider).frame(width: 1)
            VStack(spacing: 0) {
                header(symbol, kind, name)
                Rectangle().fill(p.divider).frame(height: 1)
                ScrollView(.vertical) {
                    content()
                        .id(id)
                }
            }
            .frame(width: Self.width)
            .background(background)
        }
        .transition(.move(edge: .trailing).combined(with: .opacity))
    }

    @ViewBuilder private var background: some View {
        switch p.theme {
        case .missing: Color.black.opacity(0.16)
        case .glass: p.dark ? Color.black.opacity(0.08) : Color.white.opacity(0.22)
        case .windows: p.winSurface
        case .finder: Color(nsColor: .controlBackgroundColor)
        }
    }

    private func kindTitle(_ track: BrollTrack, _ it: BrollTrackItem) -> (String, String) {
        if it.title != nil { return ("textformat", L("Yazı")) }
        guard let m = it.media else { return ("questionmark", "") }
        if track.kind == .audio { return ("waveform", L("Ses")) }
        return m.isStill ? ("photo", L("Görsel")) : ("film", L("Video"))
    }

    private func header(_ symbol: String, _ kind: String, _ name: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(Color(nsColor: p.brollInk))
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(kind).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Text(name).font(.system(size: 10.5)).foregroundStyle(p.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 4)
            Button { editor.select(nil) } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(p.fg.opacity(0.65))
            .help(L("Kapat") + "  Esc")
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
    }

    private func look(_ id: UUID, transform: BrollTransform, effects: [BrollEffect], isTitle: Bool) -> some View {
        FilesBrollLookInspector(transform: transform, effects: effects, isTitle: isTitle,
                                showsBlend: project.blendApplies(to: id),
                                onTransform: { t, field in editor.editLook(id, transform: t, field: field) },
                                onEffects: { e, field in editor.editEffects(id, e, field: field) },
                                onEnd: { editor.lookEditEnded() })
    }

    private var sectionDivider: some View {
        Rectangle().fill(p.fg.opacity(p.dark ? 0.10 : 0.09)).frame(height: 1)
    }

    @ViewBuilder private func content(_ track: BrollTrack, _ it: BrollTrackItem) -> some View {
        switch it.content {
        case .title(let t):
            VStack(spacing: 0) {
                FilesBrollTitleInspector(title: t, onChange: { new in editor.editTitle(it.id, new) },
                                         onEdit: { ev in editor.titleEdit(it.id, ev) })
                sectionDivider
                look(it.id, transform: it.transform, effects: it.effects, isTitle: true)
            }
        case .media(let m):
            let picture = track.kind == .video && (m.hasVideo || m.isStill)
            let fades = FilesBrollPlacementInspector(placement: project.itemLayout(it.id) ?? BrollItemLayout(), picture: picture,
                                                     itemSeconds: it.duration.seconds, showLayout: false) { pl in
                editor.editPlacement(it.id, pl)
            } done: {
                project.endCoalescing()
            }
            if picture {
                VStack(spacing: 0) {
                    look(it.id, transform: it.transform, effects: it.effects, isTitle: false)
                    sectionDivider
                    fades
                }
            } else {
                fades
            }
        }
    }
}

/// Sahnenin solundaki efekt kitaplığı (B-roll şeridindeki "Efektler" ile açılır, oturum boyunca açık kalır)
struct FilesBrollEffectsPanel: View {
    @ObservedObject var state: FilesMediaEditorState
    @ObservedObject var project: MediaEditProject
    let editor: FilesMediaEditorController
    @State private var sample: CGImage?
    @Environment(\.filesPalette) private var p

    /// Sahneye en az bu kadar genişlik kalmalı; kalmıyorsa kitaplık yer vermez (seçime bağlı denetçi kalır)
    static let stageMinWidth: CGFloat = 240

    static func fits(width: CGFloat, inspector: Bool) -> Bool {
        let used = FilesBrollEffectsLibrary.width + 1 + (inspector ? FilesBrollInspectorSlot.width + 1 : 0)
        return width - used >= stageMinWidth
    }

    /// Denetçi gösterilebilir mi: kitaplık kapalıysa hep; açıksa ikisi ve sahne sığıyorsa (kitaplık önce gelir)
    static func showsInspector(width: CGFloat, libraryOpen: Bool) -> Bool {
        !libraryOpen || fits(width: width, inspector: true)
    }

    var body: some View {
        HStack(spacing: 0) {
            FilesBrollEffectsLibrary(sample: sample, canAdd: editor.canAddEffectToSelection,
                                     addHint: editor.effectAddHint) { k in editor.addEffect(k) }
                .frame(width: FilesBrollEffectsLibrary.width)
                .background(background)
            Rectangle().fill(p.divider).frame(width: 1)
        }
        .task(id: state.selectedID) { sample = await editor.effectSample() }
    }

    @ViewBuilder private var background: some View {
        switch p.theme {
        case .missing: Color.black.opacity(0.16)
        case .glass: p.dark ? Color.black.opacity(0.08) : Color.white.opacity(0.22)
        case .windows: p.winSurface
        case .finder: Color(nsColor: .controlBackgroundColor)
        }
    }
}

/// Görsel / video: ölçek, yer, opaklık, yumuşak giriş / çıkış. Ses: yalnız yumuşak giriş / çıkış
struct FilesBrollPlacementInspector: View {
    let placement: BrollItemLayout
    let picture: Bool
    let itemSeconds: Double
    /// false: yalnız yumuşak giriş / çıkış (ölçek, yer, opaklık görünüş denetçisinde)
    var showLayout = true
    let onChange: (BrollItemLayout) -> Void
    let done: () -> Void
    @Environment(\.filesPalette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if picture && showLayout {
                row(L("Ölçek")) {
                    slider(\.scale, 0.1...3, text: LPercent(Int((placement.scale * 100).rounded())))
                }
                .help(L("%100: görüntüyü doldurur"))
                HStack {
                    caption(L("Yerleşim"))
                    Spacer()
                    Button { edit { $0.center = CGPoint(x: 0.5, y: 0.5); $0.scale = 1 } } label: {
                        Image(systemName: "arrow.counterclockwise").font(.system(size: 11, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(p.fg.opacity(0.7))
                    .disabled(placement.center == CGPoint(x: 0.5, y: 0.5) && placement.scale == 1)
                    .help(L("Ortaya al, tam boyut"))
                }
                row(L("Yatay")) {
                    slider(Binding(get: { Double(placement.center.x) }, set: { v in edit { $0.center.x = CGFloat(v) } }),
                           0...1, text: LPercent(Int((placement.center.x * 100).rounded())))
                }
                row(L("Dikey")) {
                    slider(Binding(get: { Double(placement.center.y) }, set: { v in edit { $0.center.y = CGFloat(v) } }),
                           0...1, text: LPercent(Int((placement.center.y * 100).rounded())))
                }
                .help(L("Sahnede sürükleyerek de taşırsın"))
                divider
                row(L("Opaklık")) {
                    slider(\.opacity, 0...1, text: LPercent(Int((placement.opacity * 100).rounded())))
                }
            }
            row(L("Yumuşak giriş")) {
                slider(\.fadeIn, 0...maxFade, text: FilesBrollBar.seconds(placement.fadeIn))
            }
            row(L("Yumuşak çıkış")) {
                slider(\.fadeOut, 0...maxFade, text: FilesBrollBar.seconds(placement.fadeOut))
            }
            .help(picture ? L("Görüntü ve sesi yavaşça açılır, yavaşça kapanır") : L("Ses yavaşça açılır, yavaşça kapanır"))
        }
        .padding(14)
        .frame(width: FilesBrollInspectorSlot.width, alignment: .leading)
        .foregroundStyle(p.fg)
    }

    /// Yumuşak geçiş en çok öğenin yarısı (çizimde de öyle sınırlanır), en çok 5 sn
    private var maxFade: Double { max(0.1, min(5, itemSeconds / 2)) }

    private func edit(_ change: (inout BrollItemLayout) -> Void) {
        var n = placement
        change(&n)
        guard n != placement else { return }
        onChange(n)
    }

    private var divider: some View {
        Rectangle().fill(p.fg.opacity(p.dark ? 0.10 : 0.09)).frame(height: 1)
    }

    private func caption(_ s: String) -> some View {
        Text(s).font(.system(size: 11.5)).foregroundStyle(p.secondary).lineLimit(1)
    }

    private func row<C: View>(_ label: String, @ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 10) {
            caption(label).frame(width: 82, alignment: .leading)
            c().frame(maxWidth: .infinity)
        }
        .frame(minHeight: 22)
    }

    private func slider(_ key: WritableKeyPath<BrollItemLayout, Double>, _ range: ClosedRange<Double>, text: String) -> some View {
        slider(Binding(get: { placement[keyPath: key] }, set: { v in edit { $0[keyPath: key] = v } }), range, text: text)
    }

    private func slider(_ value: Binding<Double>, _ range: ClosedRange<Double>, text: String) -> some View {
        HStack(spacing: 8) {
            Slider(value: value, in: range) { editing in if !editing { done() } }
                .controlSize(.small)
                .tint(p.accent)
            Text(text)
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(p.fg.opacity(0.75))
                .lineLimit(1)
                .frame(width: 42, alignment: .trailing)
        }
    }
}
