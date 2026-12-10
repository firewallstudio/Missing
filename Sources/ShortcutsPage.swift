import SwiftUI

// MARK: - Kısayollar sayfası (Ayarlar › Kısayollar)
//
// Bütün kısayollar, özelliğe göre gruplu (liste: ShortcutsCatalog.swift, satırlar: ShortcutRows.swift).
// Öne çıkan kısayollara tıklayınca altında tam sahne açılır ve döngüyle oynar; açık olan tek sahnedir.
// Diğer satırlar fare üstüne gelince canlanır.

enum ShortcutDemo: String, CaseIterable, Identifiable {
    case switcher, preview, audio, shot, area, record, scroll, tile, search, awake
    case panelClose, snap, filesTabs, filesPreview, markup, videoCut
    var id: String { rawValue }

    var keys: [String] {
        if let b = binding { return ShortcutBindings.caps(b) }   // kullanıcının seçtiği tuşlar
        switch self {
        case .panelClose: return ["W"]
        case .snap: return ["sf:hand.draw"]
        case .filesPreview: return ["Space"]
        case .markup: return ["sf:pencil.tip.crop.circle"]
        case .videoCut: return ["S", "/", "⌘", "B"]
        default: return []
        }
    }

    /// Sağ tıkla değiştirilebilen ya da kapatılabilen genel kısayolu
    var binding: ShortcutID? {
        switch self {
        case .switcher: return .cmdTab
        case .preview: return .optTab
        case .audio: return .audio
        case .shot: return .screen
        case .area: return .area
        case .record: return .video
        case .scroll: return .scroll
        case .tile: return .tile
        case .search: return .fileSearch
        case .awake: return .keepAwake
        case .filesTabs: return .filesTabs
        case .panelClose, .snap, .filesPreview, .markup, .videoCut: return nil
        }
    }

    var title: String {
        switch self {
        case .switcher: return L("Pencere değiştir")
        case .preview: return L("Önizlemeli değiştir")
        case .audio: return L("Ses cihazını değiştir")
        case .shot: return L("Bu monitörün görüntüsü")
        case .area: return L("Ekran alıntısı")
        case .record: return L("Ekran kaydı")
        case .scroll: return L("Kaydırmalı görüntü")
        case .tile: return L("Ekranı böl")
        case .search: return L("Dosya ara (Finder'da)")
        case .awake: return L("Uyanık tut")
        case .panelClose: return L("Pencereyi kapat")
        case .snap: return L("Sürükleyip yerleştir")
        case .filesTabs: return L("Sekme değiştir")
        case .filesPreview: return L("Önizle")
        case .markup: return L("İşaretle")
        case .videoCut: return L("Videoyu böl")
        }
    }

    var detail: String {
        switch self {
        case .switcher: return L("⌘ basılıyken Tab ile kartlar arasında gez, ⌘'yi bırakınca o pencereye geç.")
        case .preview: return L("Aynısı, pencerelerin canlı önizlemeleriyle.")
        case .audio:
            return DeviceStore.shared.hotkeyChoice == .cmdCaps
                ? L("⌘ basılıyken ⇪'e bas: sıradaki ses cihazına geçer.")
                : L("⌘ basılıyken ⇧'ye dokun: sıradaki ses cihazına geçer.")
        case .shot: return L("Farenin olduğu monitörün görüntüsünü alır.")
        case .area: return L("Bir alan seç; Space ile pencere seçimine geç.")
        case .record: return L("Çekim paleti açılır; kayıt sırasında tekrar basınca durur.")
        case .scroll: return L("Alanı seç, sayfa kendiliğinden kayar, uzun tek bir görüntü olur.")
        case .tile: return L("Kaça bölüneceğini seç, pencereler bölmelere yerleşir.")
        case .search: return L("Finder öndeyken: o klasörün içinde dosya adına göre anında arar.")
        case .awake: return L("Ekran kapanmaz, Mac uyumaz; tekrar basınca kapanır.")
        case .panelClose: return L("⌘Tab paneli açıkken W seçili pencereyi kapatır; M küçültür, H gizler, Q uygulamadan çıkar.")
        case .snap: return L("Pencereyi başlığından tutup ekranın üstüne sürükle, bir düzenin bölmesine bırak.")
        case .filesTabs: return L("Dosyalar'da ⌘ basılıyken her basışta sonraki sekme seçilir, ⌘'yi bırakınca ona geçilir.")
        case .filesPreview: return L("Dosyalar'da Space seçili dosyayı önizler; oklarla sonraki dosyaya geçilir.")
        case .markup: return L("Önizlemede kalem düğmesiyle resmin üstüne çiz, ok ve şekil ekle; ↩ kaydeder.")
        case .videoCut: return L("Video düzenleyicide S oynatma çizgisinden böler; I ve O giriş çıkış noktası koyar.")
        }
    }

    /// Satır listede mi: özelliği açık (kısayolu kapalı olsa da; o zaman soluk görünür)
    var visible: Bool {
        switch self {
        case .switcher, .preview, .panelClose: return Profile.allCases.contains(where: \.enabled)
        case .audio: return true   // grup ses kısayolu ya da monitör ses tuşları açıkken görünür
        case .shot, .area, .record, .scroll: return CaptureSettings.enabled
        case .tile: return TileSettings.enabled
        case .search: return FileSearchSettings.enabled
        case .awake: return KeepAwakeSettings.enabled
        case .snap: return SnapBarSettings.enabled
        case .filesTabs, .filesPreview, .markup, .videoCut: return FilesSettings.enabled
        }
    }

    /// Bu kısayol şu an çalışıyor mu (özelliği açık ve kısayolu kapalı değil)
    var enabled: Bool { visible && !(binding.map { ShortcutBindings.isOff($0) || ShortcutBindings.blockedBy($0) != nil } ?? false) }
}

struct ShortcutsPage: View {
    /// Ayarlar'ın modeli: kısayol açılıp kapanınca çalışan parçalar ona göre (nil olabilir; o zaman bildirimle)
    var model: SettingsModel? = nil
    /// Kullanıcının açtığı sahne; hiç seçmediyse ilk öne çıkan kısayolunki açık
    @State private var chosen: ShortcutDemo?
    @State private var touched = false
    /// Sayfanın genişliği (Ayarlar'ın içerik alanı ~537 pt)
    @State private var width: CGFloat = 537
    @StateObject private var recorder = ShortcutRecorder()
    @ObservedObject private var bindings = ShortcutBindings.observer
    static let gap: CGFloat = 6

    var body: some View {
        let groups = ShortcutCatalog.groups()
        let first = groups.lazy.flatMap(\.entries).filter { !$0.off }.compactMap(\.demo).first
        let open = touched ? chosen : first
        VStack(alignment: .leading, spacing: 20) {
            ForEach(groups) { g in group(g, open: open) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            let m = model
            recorder.onDone = { id, k in ShortcutBindings.assign(k, to: id, model: m) }
        }
        .onDisappear { recorder.stop() }
        .background(GeometryReader { g in Color.clear.preference(key: ShortcutsWidthKey.self, value: g.size.width) })
        .onPreferenceChange(ShortcutsWidthKey.self) { w in if w > 0, abs(w - width) > 0.5 { width = w } }
    }

    /// Satırları dizer: iki sütuna sığmayan satır bütün genişliği alır (başlık hiç kesilmez).
    /// Sığanlar ikişer ikişer; araya geniş satır girerse yalnız kalan dar satır sonrakini bekler.
    /// Kaydedilen satır (wide) her zaman bütün genişliği alır: itiraz metni sığsın.
    static func lines(_ entries: [ShortcutEntry], width: CGFloat, wide: ShortcutID? = nil) -> [[ShortcutEntry]] {
        let col = (width - gap) / 2
        var out: [[ShortcutEntry]] = []
        var pending: ShortcutEntry?
        for e in entries {
            if ShortcutRowMetrics.idealWidth(e) > col || (wide != nil && e.binding == wide) {
                out.append([e])
            } else if let p = pending {
                out.append([p, e])
                pending = nil
            } else {
                pending = e
            }
        }
        if let p = pending { out.append([p]) }
        return out
    }

    private func group(_ g: ShortcutGroup, open: ShortcutDemo?) -> some View {
        let col = (width - Self.gap) / 2
        let pairs = Self.lines(g.entries, width: width, wide: recorder.target)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Image(systemName: g.icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(Brand.red)
                Text(g.title).font(.system(size: 13, weight: .semibold))
                Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
            }
            .padding(.bottom, 2)
            ForEach(Array(pairs.enumerated()), id: \.offset) { _, pair in
                HStack(spacing: 6) {
                    ForEach(pair) { e in
                        ShortcutRow(entry: e, open: e.demo != nil && e.demo == open,
                                    onTap: e.demo.map { d in { toggle(d, open: open) } },
                                    recording: e.binding != nil && recorder.target == e.binding ? recorder.machine : nil,
                                    onMenu: { perform($0, e.binding) })
                            .frame(maxWidth: .infinity)
                    }
                    if pair.count == 1, ShortcutRowMetrics.idealWidth(pair[0]) <= col, pair[0].binding == nil || pair[0].binding != recorder.target {
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                    }
                }
                if let d = open, pair.contains(where: { $0.demo == d }) {
                    stage(d)
                }
            }
        }
    }

    /// Sağ tık menüsünden seçilen
    private func perform(_ a: ShortcutMenuItem.Action, _ id: ShortcutID?) {
        guard let id else { return }
        switch a {
        case .change:
            recorder.start(id)
        case .turnOff:
            if recorder.target == id { recorder.stop() }
            ShortcutBindings.setOff(id, true, model: model)
        case .turnOn:
            // Tuşları bu arada başka bir kısayola verildiyse açmadan önce yenisi istenir
            if let other = ShortcutBindings.wouldConflict(for: id) { recorder.start(id, problem: .taken(other)) }
            else { ShortcutBindings.setOff(id, false, model: model) }
        case .reset:
            if let other = ShortcutBindings.wouldConflict(for: id, combo: id.defaultCombo) { recorder.start(id, problem: .taken(other)) }
            else { ShortcutBindings.setCustom(id, nil) }
        case .audio(let c):
            ShortcutBindings.setAudioChoice(c, model: model)
        case .none, .separator:
            break
        }
    }

    private func toggle(_ d: ShortcutDemo, open: ShortcutDemo?) {
        withAnimation(.easeOut(duration: 0.2)) {
            touched = true
            chosen = open == d ? nil : d
        }
    }

    private func stage(_ d: ShortcutDemo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            DemoStage(demo: d)
                .frame(maxWidth: .infinity)
                .id(d)
            Text(d.detail)
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .padding(.vertical, 6)
        .transition(.opacity)
    }
}

private struct ShortcutsWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

// MARK: - Sahne

/// Döngüyle oynayan küçük ekran. t: 0…1 (3,2 sn)
struct DemoStage: View {
    let demo: ShortcutDemo
    private let period = 3.2
    static let size = CGSize(width: 520, height: 250)

    var body: some View {
        TimelineView(.animation) { ctx in
            DemoStageFrame(demo: demo, t: ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period)
        }
    }
}

/// Sahnenin tek karesi, tuşlarıyla (ekran dışında kare kare çizmek için)
struct DemoStageFrame: View {
    let demo: ShortcutDemo
    let t: Double

    var body: some View {
        ZStack(alignment: .bottom) {
            DemoScene(demo: demo, t: t)
                .frame(width: DemoStage.size.width, height: DemoStage.size.height)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1))
            pressedKeys
                .offset(y: 18)
        }
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity)
    }

    /// Kısayolun tuşları: basılı olduğu sürede kırmızı yanar ("/" sonrası seçenekler sahnede gösterilmez)
    private var pressedKeys: some View {
        let keys = ShortcutTiming.alternatives(demo.keys).first ?? []
        return HStack(spacing: 5) {
            ForEach(Array(keys.enumerated()), id: \.offset) { i, k in
                let down = DemoScene.keyDown(demo, i, t)
                ShortcutCap(key: k, size: 13, down: down)
                    .scaleEffect(down ? 0.94 : 1)
            }
        }
        .padding(6)
        .fixedSize()   // sahne dar önerse de tuşlar tam boyda
        .background(Capsule().fill(.black.opacity(0.55)))
    }
}

/// Sahnenin kendisi: masaüstü + kısayola göre hareket eden parçalar
struct DemoScene: View {
    let demo: ShortcutDemo
    let t: Double
    var W: CGFloat { DemoStage.size.width }
    var H: CGFloat { DemoStage.size.height }

    static func keysDown(_ d: ShortcutDemo, _ t: Double) -> Bool {
        switch d {
        case .switcher, .preview: return t > 0.08 && t < 0.78
        case .audio: return (t > 0.08 && t < 0.16) || (t > 0.42 && t < 0.5)
        case .panelClose: return t > 0.36 && t < 0.44
        case .snap: return t > 0.1 && t < 0.62
        case .filesTabs: return t > 0.08 && t < 0.72
        case .filesPreview: return (t > 0.1 && t < 0.17) || (t > 0.8 && t < 0.87)
        case .markup: return t > 0.06 && t < 0.13
        case .videoCut: return (t > 0.3 && t < 0.37) || (t > 0.6 && t < 0.67)
        default: return t > 0.06 && t < 0.18
        }
    }

    /// Sahnedeki i. tuş t anında basılı mı (⌘ gibi tutulan tuşla dokunulan tuş ayrı yanar)
    static func keyDown(_ d: ShortcutDemo, _ i: Int, _ t: Double) -> Bool {
        switch d {
        case .switcher, .preview:
            return i == 0 ? keysDown(d, t) : (t > 0.08 && t < 0.13) || (0..<3).contains { k in
                let a = 0.12 + 0.16 * Double(k + 1)
                return t > a - 0.02 && t < a + 0.03
            }
        case .filesTabs:
            return i == 0 ? keysDown(d, t) : [0.12, 0.3, 0.48].contains { t > $0 && t < $0 + 0.06 }
        default: return keysDown(d, t)
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            wallpaper
            menuBar
            content
        }
    }

    private var wallpaper: some View {
        LinearGradient(colors: [Color(red: 0.16, green: 0.10, blue: 0.14), Color(red: 0.06, green: 0.06, blue: 0.09)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay(
                RadialGradient(colors: [Brand.red.opacity(0.22), .clear], center: UnitPoint(x: 0.8, y: 0.2), startRadius: 0, endRadius: 220)
            )
    }

    private var menuBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "applelogo").font(.system(size: 8))
            Capsule().fill(.white.opacity(0.25)).frame(width: 30, height: 4)
            Capsule().fill(.white.opacity(0.18)).frame(width: 22, height: 4)
            Spacer()
            Image(nsImage: NSImage(named: "MenuIconTemplate") ?? NSImage()).resizable().frame(width: 9, height: 9).opacity(0.8)
            Capsule().fill(.white.opacity(0.25)).frame(width: 24, height: 4)
        }
        .padding(.horizontal, 10)
        .frame(width: W, height: 14)
        .background(.black.opacity(0.35))
    }

    @ViewBuilder private var content: some View {
        switch demo {
        case .switcher: switcher(previews: false)
        case .preview: switcher(previews: true)
        case .audio: audio
        case .shot: shot
        case .area: area
        case .record: record
        case .scroll: scroll
        case .tile: tile
        case .search: search
        case .awake: awake
        case .panelClose: panelClose
        case .snap: snap
        case .filesTabs: filesTabs
        case .filesPreview: filesPreview
        case .markup: markup
        case .videoCut: videoCut
        }
    }

    // MARK: Ortak parçalar

    /// İlerleme: a…b arasında 0→1 (yumuşak)
    func p(_ a: Double, _ b: Double) -> Double {
        let x = min(max((t - a) / (b - a), 0), 1)
        return x * x * (3 - 2 * x)
    }

    func window(_ color: Color, _ frame: CGRect, title: Bool = true) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 3) {
                Circle().fill(Color(red: 1, green: 0.37, blue: 0.34)).frame(width: 5, height: 5)
                Circle().fill(Color(red: 1, green: 0.74, blue: 0.18)).frame(width: 5, height: 5)
                Circle().fill(Color(red: 0.16, green: 0.79, blue: 0.25)).frame(width: 5, height: 5)
                Spacer()
            }
            .padding(.horizontal, 6)
            .frame(height: 12)
            .background(.white.opacity(0.10))
            ZStack(alignment: .topLeading) {
                color.opacity(0.85)
                VStack(alignment: .leading, spacing: 5) {
                    Capsule().fill(.white.opacity(0.35)).frame(width: frame.width * 0.5, height: 4)
                    Capsule().fill(.white.opacity(0.2)).frame(width: frame.width * 0.7, height: 4)
                    Capsule().fill(.white.opacity(0.2)).frame(width: frame.width * 0.4, height: 4)
                }
                .padding(8)
            }
        }
        .frame(width: frame.width, height: frame.height)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
        .position(x: frame.midX, y: frame.midY)
    }

    var desktopWindows: some View {
        ZStack(alignment: .topLeading) {
            window(Color(red: 0.20, green: 0.32, blue: 0.55), CGRect(x: 40, y: 34, width: 230, height: 150))
            window(Color(red: 0.24, green: 0.24, blue: 0.28), CGRect(x: 220, y: 60, width: 250, height: 160))
        }
    }

    func flash(at a: Double) -> some View {
        let f = max(0, 1 - abs(t - a) / 0.05)
        return Color.white.opacity(f * 0.7).frame(width: W, height: H).allowsHitTesting(false)
    }

    func thumbnail(from: Double) -> some View {
        let k = p(from, from + 0.18)
        let w = W - (W - 90) * k
        let h = H - (H - 44) * k
        let x = (W / 2) + ((W - 56) - W / 2) * k
        let y = (H / 2) + ((H - 34) - H / 2) * k
        return RoundedRectangle(cornerRadius: 4 + 4 * k, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.35), Color(white: 0.18)], startPoint: .top, endPoint: .bottom))
            .overlay(RoundedRectangle(cornerRadius: 4 + 4 * k).strokeBorder(.white.opacity(0.6), lineWidth: 1.5))
            .frame(width: w, height: h)
            .position(x: x, y: y)
            .opacity(t > from && t < 0.92 ? 1 : 0)
    }

    // MARK: Sahneler

    /// Uyanık tut: ekran kararmaya yüz tutar, kısayolla fincan belirir ve ekran açık kalır
    private var awake: some View {
        let dim = p(0.05, 0.3) * (1 - p(0.36, 0.44))
        let on = p(0.36, 0.46) * (1 - p(0.88, 0.96))
        return ZStack(alignment: .topLeading) {
            desktopWindows
            Color.black.opacity(0.75 * dim).frame(width: W, height: H)
            HStack(spacing: 5) {
                Image(systemName: KeepAwake.symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(Brand.red)
                Text(L("Süresiz")).font(.system(size: 10, weight: .semibold, design: .rounded)).foregroundStyle(.white)
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(.black.opacity(0.85)))
            .opacity(on)
            .scaleEffect(0.8 + 0.2 * on)
            .position(x: W / 2, y: 30)
        }
    }

    func switcher(previews: Bool) -> some View {
        let icons = ["safari.fill", "folder.fill", "music.note", "paintbrush.fill"]
        let colors: [Color] = [.blue, .cyan, .pink, .orange]
        let show = t > 0.1 && t < 0.8
        let idx = min(3, max(0, Int((t - 0.12) / 0.16)))
        let cardW: CGFloat = previews ? 86 : 54
        return ZStack(alignment: .topLeading) {
            desktopWindows
            if t >= 0.8 {
                window(colors[3].opacity(0.7), CGRect(x: 120, y: 40, width: 280, height: 175))
                    .transition(.opacity)
            }
            HStack(spacing: 10) {
                ForEach(0..<4, id: \.self) { i in
                    VStack(spacing: 4) {
                        if previews {
                            RoundedRectangle(cornerRadius: 4).fill(colors[i].opacity(0.55)).frame(width: cardW - 12, height: 44)
                        }
                        Image(systemName: icons[i]).font(.system(size: previews ? 16 : 22)).foregroundStyle(colors[i])
                    }
                    .frame(width: cardW, height: previews ? 82 : 58)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(i == idx ? 0.22 : 0)))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(i == idx ? Brand.red : .clear, lineWidth: 1.5))
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.ultraThinMaterial))
            .environment(\.colorScheme, .dark)
            .position(x: W / 2, y: H / 2)
            .opacity(show ? 1 : 0)
            .scaleEffect(show ? 1 : 0.96)
        }
    }

    private var audio: some View {
        let devices = [("speaker.wave.2.fill", L("Hoparlör")), ("headphones", L("Kulaklık")), ("airpodspro", "AirPods")]
        let cur = t < 0.12 ? 0 : (t < 0.46 ? 1 : 2)
        let visible = (t > 0.12 && t < 0.38) || (t > 0.46 && t < 0.75)
        return ZStack(alignment: .topLeading) {
            desktopWindows
            VStack(spacing: 6) {
                Image(systemName: devices[cur].0).font(.system(size: 22, weight: .semibold))
                Text(devices[cur].1).font(.system(size: 11, weight: .semibold))
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: devices[i].0).font(.system(size: 9))
                            .foregroundStyle(i == cur ? Brand.red : .white.opacity(0.5))
                    }
                }
            }
            .frame(width: 130, height: 84)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.ultraThinMaterial))
            .environment(\.colorScheme, .dark)
            .position(x: W / 2, y: H - 64)
            .opacity(visible ? 1 : 0)
        }
    }

    private var shot: some View {
        ZStack(alignment: .topLeading) {
            desktopWindows
            flash(at: 0.2)
            thumbnail(from: 0.22)
        }
    }

    private var area: some View {
        let k = p(0.12, 0.55)
        let start = CGPoint(x: 150, y: 60)
        let end = CGPoint(x: 150 + 200 * k, y: 60 + 120 * k)
        let rect = CGRect(x: start.x, y: start.y, width: end.x - start.x, height: end.y - start.y)
        return ZStack(alignment: .topLeading) {
            desktopWindows
            if t < 0.62 {
                Color.black.opacity(0.25).frame(width: W, height: H)
                Rectangle()
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                    .foregroundStyle(.white)
                    .background(Color.white.opacity(0.08))
                    .frame(width: max(rect.width, 1), height: max(rect.height, 1))
                    .position(x: rect.midX, y: rect.midY)
                Image(systemName: "plus").font(.system(size: 14, weight: .light)).position(end)
            }
            flash(at: 0.62)
            thumbnail(from: 0.64)
        }
    }

    private var record: some View {
        let recording = t > 0.25 && t < 0.9
        let secs = Int(max(0, t - 0.25) * 12)
        return ZStack(alignment: .topLeading) {
            desktopWindows
            if t > 0.12 && t < 0.25 {
                HStack(spacing: 10) {
                    ForEach(["rectangle.dashed", "macwindow", "record.circle"], id: \.self) { s in
                        Image(systemName: s).font(.system(size: 13))
                            .foregroundStyle(s == "record.circle" ? Brand.red : .white)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Capsule().fill(.black.opacity(0.75)))
                .position(x: W / 2, y: H - 40)
            }
            if recording {
                RoundedRectangle(cornerRadius: 2)
                    .strokeBorder(Brand.red.opacity(0.9), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .frame(width: W - 20, height: H - 30)
                    .position(x: W / 2, y: H / 2 + 7)
                HStack(spacing: 5) {
                    Circle().fill(Brand.red).frame(width: 7, height: 7)
                        .opacity(0.5 + 0.5 * sin(t * 40))
                    Text(String(format: "00:%02d", secs)).font(.system(size: 9, weight: .semibold, design: .monospaced))
                }
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(Capsule().fill(.black.opacity(0.6)))
                .position(x: W - 50, y: 26)
            }
        }
    }

    private var scroll: some View {
        let k = p(0.2, 0.85)
        let rows = 14
        return ZStack(alignment: .topLeading) {
            ZStack(alignment: .top) {
                Color(white: 0.92)
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(0..<rows, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(i % 4 == 0 ? Brand.red.opacity(0.6) : Color(white: 0.7))
                            .frame(width: i % 4 == 0 ? 120 : CGFloat(150 + (i * 23) % 90), height: i % 4 == 0 ? 8 : 5)
                    }
                }
                .padding(14)
                .offset(y: -160 * k)
            }
            .frame(width: 260, height: 190)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.white, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
            .position(x: 170, y: 125)
            RoundedRectangle(cornerRadius: 5)
                .fill(Color(white: 0.85))
                .overlay(alignment: .top) {
                    VStack(spacing: 3) {
                        ForEach(0..<Int(4 + 10 * k), id: \.self) { i in
                            Capsule().fill(i % 4 == 0 ? Brand.red.opacity(0.6) : Color(white: 0.6)).frame(width: 46, height: 2)
                        }
                    }
                    .padding(.top, 6)
                }
                .frame(width: 70, height: 60 + 140 * k)
                .position(x: 410, y: 30 + (60 + 140 * k) / 2)
                .opacity(t > 0.18 ? 1 : 0)
        }
    }

    private var tile: some View {
        let k = p(0.3, 0.6)
        let starts = [CGRect(x: 40, y: 40, width: 220, height: 150), CGRect(x: 180, y: 70, width: 240, height: 150), CGRect(x: 110, y: 90, width: 200, height: 140)]
        let colW = (W - 24) / 3
        let ends = (0..<3).map { i in CGRect(x: 6 + CGFloat(i) * (colW + 6), y: 20, width: colW, height: H - 26) }
        let colors: [Color] = [Color(red: 0.2, green: 0.32, blue: 0.55), Color(red: 0.24, green: 0.24, blue: 0.28), Color(red: 0.45, green: 0.2, blue: 0.3)]
        return ZStack(alignment: .topLeading) {
            ForEach(0..<3, id: \.self) { i in
                window(colors[i], lerp(starts[i], ends[i], k))
            }
            if t > 0.12 && t < 0.32 {
                HStack(spacing: 6) {
                    ForEach([2, 3, 4], id: \.self) { n in
                        HStack(spacing: 1.5) {
                            ForEach(0..<n, id: \.self) { _ in RoundedRectangle(cornerRadius: 1.5).fill(n == 3 ? Brand.red : .white.opacity(0.6)) }
                        }
                        .frame(width: 34, height: 22)
                        .padding(4)
                        .background(RoundedRectangle(cornerRadius: 6).fill(.white.opacity(n == 3 ? 0.18 : 0.06)))
                    }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.black.opacity(0.75)))
                .position(x: W / 2, y: H / 2)
            }
        }
    }

    func lerp(_ a: CGRect, _ b: CGRect, _ k: Double) -> CGRect {
        let c = CGFloat(k)
        return CGRect(x: a.minX + (b.minX - a.minX) * c, y: a.minY + (b.minY - a.minY) * c,
                      width: a.width + (b.width - a.width) * c, height: a.height + (b.height - a.height) * c)
    }

    private var search: some View {
        let tr = AppLanguage.active == .tr
        let query = tr ? "rapor" : "report"
        let typed = Int(min(Double(query.count), max(0, (t - 0.25) / 0.06)))
        let text = String(query.prefix(typed))
        let showResults = typed >= 3
        let names = tr ? ["Rapor 2026.pdf", "rapor-taslak.docx", "Raporlar"] : ["Report 2026.pdf", "report-draft.docx", "Reports"]
        let icons = ["doc.richtext.fill", "doc.text.fill", "folder.fill"]
        return ZStack(alignment: .topLeading) {
            finderWindow
            if t > 0.16 && t < 0.92 {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").font(.system(size: 14))
                        Text(text.isEmpty ? L("Ara") : text)
                            .font(.system(size: 15))
                            .foregroundStyle(text.isEmpty ? .white.opacity(0.4) : .white)
                        Spacer()
                        Text(L("Belgeler")).font(.system(size: 9, weight: .semibold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(.white.opacity(0.15)))
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    if showResults {
                        Divider().opacity(0.3)
                        ForEach(0..<3, id: \.self) { i in
                            HStack(spacing: 8) {
                                Image(systemName: icons[i]).font(.system(size: 12)).foregroundStyle(i == 2 ? .cyan : .white)
                                Text(names[i]).font(.system(size: 11))
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 24)
                            .background(RoundedRectangle(cornerRadius: 6).fill(i == 0 ? Brand.red.opacity(0.8) : .clear).padding(.horizontal, 5))
                        }
                        .padding(.bottom, 4)
                    }
                }
                .frame(width: 300)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.ultraThinMaterial))
                .environment(\.colorScheme, .dark)
                .shadow(color: .black.opacity(0.4), radius: 12, y: 6)
                .position(x: W / 2, y: showResults ? 100 : 66)
            }
        }
    }

    private var finderWindow: some View {
        ZStack(alignment: .topLeading) {
            window(Color(red: 0.17, green: 0.17, blue: 0.19), CGRect(x: 60, y: 30, width: 400, height: 200))
            HStack(spacing: 18) {
                ForEach(0..<5, id: \.self) { i in
                    VStack(spacing: 3) {
                        Image(systemName: i % 2 == 0 ? "folder.fill" : "doc.fill").font(.system(size: 20))
                            .foregroundStyle(i % 2 == 0 ? .cyan : .white.opacity(0.8))
                        Capsule().fill(.white.opacity(0.3)).frame(width: 26, height: 3)
                    }
                }
            }
            .position(x: 260, y: 150)
        }
    }
}

// MARK: - Hakkında

struct AboutPage: View {
    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 16) {
                Image(nsImage: Brand.appIcon).resizable().frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Missing").font(.system(size: 26, weight: .bold))
                    Text(L("Sürüm %@", version)).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                }
            }
            Text(L("Mac'te eksik kalanlar."))
                .font(.system(size: 17, weight: .semibold))
            VStack(alignment: .leading, spacing: 10) {
                para(L("Mac harika bir bilgisayar, ama her gün kullandığımız bazı şeyler ya hiç yok ya da yarım bırakılmış. ⌘Tab pencereleri değil uygulamaları gösterir. Ses çıkışını değiştirmek menülerde birkaç tıklama ister. Ekranı bölmek, uzun bir sayfanın görüntüsünü almak, Finder'da bir dosyayı adından anında bulmak… hepsi için ayrı bir uygulama aramak gerekir."))
                para(L("Missing, Mac'te unutulmuş ya da atlanmış bu küçük özellikleri tek, hafif bir uygulamada toplar. Her biri macOS'un kendi parçasıymış gibi davranır: aynı kısayollar, aynı cam görünüm, aynı sadelik."))
                para(L("İstemediğin özelliği kapatırsın; kapattığın şey için ne izin istenir ne de arka planda çalışır. Hiçbir şey internete gönderilmez."))
            }
            HStack(spacing: 10) {
                Button(L("GitHub'da aç")) { NSWorkspace.shared.open(URL(string: "https://github.com/\(UpdateConfig.repo)")!) }
                Button(L("Kayıtları göster")) { Diag.reveal() }
                    .help(L("Donma ve çökme kayıtları yalnız bu Mac'te durur, hiçbir yere gönderilmez"))
                Text("Firewall Studio").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.45))
            }
            AlsoTrySection(apps: AlsoTry.visibleApps)
        }
    }

    private func para(_ s: String) -> some View {
        Text(s)
            .font(.system(size: 12.5))
            .foregroundStyle(.white.opacity(0.75))
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
    }
}
