import SwiftUI
import UniformTypeIdentifiers

// MARK: - Ayarlar › Menü Çubuğu
//
// Menü çubuğu panelinde hangi bölümlerin ve hızlı kutucukların hangi sırayla görüneceği.
// Sıralama: satırı sürükle ya da yukarı / aşağı oklarına bas. Özelliği kapalı olan öğeler listelenmez.
// Sağda panelin küçük, tıklanmayan önizlemesi.

struct MenuBarSettingsPage: View {
    @ObservedObject var layout: MenuBarLayoutStore
    @ObservedObject var store: DeviceStore
    @ObservedObject var updater: Updater
    @ObservedObject var monitors: Monitors
    /// Önizlemenin eylemleri: hiçbiri bir şey yapmaz
    @StateObject private var previewActions = MenuBarActions()
    @State private var dragging: String?

    static let previewScale: CGFloat = 0.5

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                sectionsCard
                if MenuBarSectionID.audio.isAvailable { audioCard }
                tilesCard
                Button(L("Varsayılana dön")) { withAnimation(.easeOut(duration: 0.15)) { layout.reset() } }
                    .buttonStyle(GlassButtonStyle())
                    .disabled(layout.layout == .default)
                    .opacity(layout.layout == .default ? 0.5 : 1)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            preview
        }
    }

    // MARK: Bölümler

    private var visibleSections: [MenuBarSectionID] {
        layout.layout.sectionOrder.filter(\.isAvailable)
    }

    private var sectionsCard: some View {
        let list = visibleSections
        return Card(title: L("Bölümler"), icon: "menubar.rectangle", startOpen: true) {
            VStack(spacing: 2) {
                ForEach(Array(list.enumerated()), id: \.element) { i, s in
                    ReorderRow(id: "s." + s.rawValue, icon: s.icon, title: s.title,
                               isOn: Binding(get: { layout.layout.isOn(section: s) }, set: { layout.setOn(section: s, $0) }),
                               canUp: i > 0, canDown: i < list.count - 1,
                               up: { withAnimation(.easeOut(duration: 0.15)) { layout.move(section: s, by: -1, among: list) } },
                               down: { withAnimation(.easeOut(duration: 0.15)) { layout.move(section: s, by: 1, among: list) } },
                               dragging: $dragging,
                               dropMove: { from in
                                   guard from.hasPrefix("s."), let f = MenuBarSectionID(rawValue: String(from.dropFirst(2))) else { return }
                                   layout.move(section: f, to: s)
                               })
                }
            }
        }
    }

    // MARK: Ses çıkışı

    private var audioCard: some View {
        let showAll = layout.layout.audioShowAll
        return Card(title: L("Ses çıkışı"), icon: "speaker.wave.2.fill", startOpen: true) {
            Row(L("Gösterilen cihazlar"), nil) {
                Picker("", selection: Binding(get: { layout.layout.audioShowAll }, set: { layout.setAudioShowAll($0) })) {
                    Text(L("Tümü")).tag(true)
                    Text(L("Seçtiklerim")).tag(false)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 150)
            }
            if !showAll {
                if store.rows.isEmpty {
                    Text(L("Henüz cihaz yok")).font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
                }
                VStack(spacing: 2) {
                    ForEach(store.rows) { row in deviceRow(row) }
                }
            }
        }
    }

    private func deviceRow(_ row: DeviceRow) -> some View {
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(get: { layout.isAudioSelected(row.id) },
                                     set: { layout.setAudio(row.id, selected: $0) }))
                .toggleStyle(.checkbox).labelsHidden()
            Image(systemName: row.symbol)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 22)
                .foregroundStyle(row.isCurrent ? Brand.red : .white.opacity(0.85))
            Text(row.name).font(.system(size: 13, weight: row.isCurrent ? .semibold : .medium)).lineLimit(1)
            Spacer()
            if row.isCurrent {
                Image(systemName: "speaker.wave.2.fill").font(.system(size: 10)).foregroundStyle(Brand.red)
            }
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
        .opacity(row.isConnected ? 1 : 0.5)
        .help(row.isCurrent ? L("Şu an çalıyor") : (row.isConnected ? "" : L("Bağlı değil · hatırlanıyor")))
    }

    // MARK: Hızlı kutucuklar

    private var visibleTiles: [MenuBarTileID] {
        layout.layout.tileOrder.filter(\.isAvailable)
    }

    private var tilesCard: some View {
        let list = visibleTiles
        return Card(title: L("Hızlı kutucuklar"), icon: "square.grid.2x2.fill", startOpen: true) {
            VStack(spacing: 2) {
                ForEach(Array(list.enumerated()), id: \.element) { i, t in
                    ReorderRow(id: "t." + t.rawValue, icon: t.icon, title: t.title,
                               isOn: Binding(get: { layout.layout.isOn(tile: t) }, set: { layout.setOn(tile: t, $0) }),
                               canUp: i > 0, canDown: i < list.count - 1,
                               up: { withAnimation(.easeOut(duration: 0.15)) { layout.move(tile: t, by: -1, among: list) } },
                               down: { withAnimation(.easeOut(duration: 0.15)) { layout.move(tile: t, by: 1, among: list) } },
                               dragging: $dragging,
                               dropMove: { from in
                                   guard from.hasPrefix("t."), let f = MenuBarTileID(rawValue: String(from.dropFirst(2))) else { return }
                                   layout.move(tile: f, to: t)
                               })
                }
            }
        }
    }

    // MARK: Önizleme

    private var preview: some View {
        ScaledLayout(scale: Self.previewScale) {
            MenuBarView(actions: previewActions, store: store, updater: updater, monitors: monitors,
                        layout: layout, controller: nil, preview: true)
                .scaleEffect(Self.previewScale, anchor: .topLeading)
        }
        .tint(nil)   // Ayarlar'ın kırmızı vurgusu panelin açılır listesine geçmesin
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Sıralanabilir satır: tutamak, simge, ad, yukarı / aşağı, aç / kapa
private struct ReorderRow: View {
    let id: String
    let icon: String
    let title: String
    @Binding var isOn: Bool
    let canUp: Bool
    let canDown: Bool
    let up: () -> Void
    let down: () -> Void
    @Binding var dragging: String?
    /// Sürüklenen öğe (kimliği) bu satırın yerine geçsin
    let dropMove: (String) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.35))
                .frame(width: 14)
                .help(L("Sürükleyerek sırala"))
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 22)
                .foregroundStyle(isOn ? Color.white : Color.white.opacity(0.4))
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isOn ? Color.white : Color.white.opacity(0.55))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                arrow("chevron.up", L("Yukarı taşı"), enabled: canUp, up)
                arrow("chevron.down", L("Aşağı taşı"), enabled: canDown, down)
            }
            BrandToggle(isOn: $isOn)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 8)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(.white.opacity(dragging == id ? 0.12 : 0)))
        .contentShape(Rectangle())
        .onDrag {
            dragging = id
            return NSItemProvider(object: id as NSString)
        }
        .onDrop(of: [UTType.text], delegate: ReorderDrop(target: id, dragging: $dragging, move: dropMove))
    }

    private func arrow(_ symbol: String, _ help: String, enabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .frame(width: 20, height: 20)
                .background(Circle().fill(.white.opacity(enabled ? 0.10 : 0.04)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white.opacity(enabled ? 0.8 : 0.25))
        .disabled(!enabled)
        .help(help)
    }
}

/// Sürükleme bir satırın üstüne gelince öğe hemen o yere taşınır; bırakınca biter
private struct ReorderDrop: DropDelegate {
    let target: String
    @Binding var dragging: String?
    let move: (String) -> Void

    func dropEntered(info: DropInfo) {
        guard let d = dragging, d != target else { return }
        withAnimation(.easeOut(duration: 0.15)) { move(d) }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }

    func dropExited(info: DropInfo) {}
}

/// Ölçeklenmiş içerik için yer: alt görünüm doğal boyutunda yerleşir, kaplanan alan ölçek kadar küçülür.
/// (scaleEffect tek başına yerleşimi değiştirmez.)
struct ScaledLayout: Layout {
    var scale: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let s = subviews.first else { return .zero }
        let size = s.sizeThatFits(.unspecified)
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let s = subviews.first else { return }
        let size = s.sizeThatFits(.unspecified)
        s.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(size))
    }
}
