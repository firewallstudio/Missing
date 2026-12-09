import Cocoa
import SwiftUI

// MARK: - Ses düzeyi: panel satırı ve ses tuşu bildirimi

enum VolumeSymbol {
    /// Düzeye ve sessize göre hoparlör simgesi
    static func name(level: Double, muted: Bool) -> String {
        if muted { return "speaker.slash.fill" }
        if level < 0.5 { return "speaker.fill" }
        if level < 34 { return "speaker.wave.1.fill" }
        if level < 67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }
}

/// Menü çubuğu panelinde "Ses düzeyi": hoparlör düğmesi (sessiz), kaydırıcı, yüzde. Başlıksız tek satır.
struct VolumePanelRow: View {
    @ObservedObject var volume: VolumeControl

    var body: some View {
        let muted = volume.muted
        let level = volume.level
        let binding = Binding<Double>(get: { muted ? 0 : volume.level }, set: { volume.setLevel($0) })
        HStack(spacing: 8) {
            Button { volume.toggleMute() } label: {
                Image(systemName: VolumeSymbol.name(level: level, muted: muted))
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.white.opacity(0.10)))
                    .foregroundStyle(muted ? .white.opacity(0.5) : .white)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(muted ? L("Sessizden çıkar") : L("Sessize al"))
            Slider(value: binding, in: 0...100).tint(Brand.red)
            Text(LPercent(muted ? 0 : Int(level.rounded())))
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(muted ? 0.45 : 0.8))
                .frame(width: 54, alignment: .trailing)
        }
        .padding(.trailing, 2)
        .help(volume.monitorName.map { L("Monitörün sesi: %@", $0) } ?? "")
    }
}

/// Ses tuşu bildirimi: cihaz bildirimiyle aynı koyu cam; hoparlör, monitörün adı, 16 parçalı düzey çubuğu
struct VolumeHUDView: View {
    let level: Double
    let muted: Bool
    let name: String

    static let segments = 16

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: VolumeSymbol.name(level: level, muted: muted))
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 34, height: 34)
                .background(Circle().fill(.white.opacity(0.14)))
                .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 0.75))
            VStack(alignment: .leading, spacing: 6) {
                if !name.isEmpty {
                    Text(name)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1).truncationMode(.middle)
                        .frame(maxWidth: 260, alignment: .leading)
                }
                bar
            }
        }
        .foregroundStyle(Color.white)
        .padding(.leading, 10)
        .padding(.trailing, 20)
        .padding(.vertical, 10)
        .darkGlass(radius: 24)
        .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
        .padding(HUDView.margin)
        .environment(\.colorScheme, .dark)
    }

    /// 16 parça; son parça kısmen dolabilir (dörtte bir adımlar)
    private var bar: some View {
        let filled = muted ? 0 : level / 100 * Double(Self.segments)
        return HStack(spacing: 2) {
            ForEach(0..<Self.segments, id: \.self) { i in
                let f = min(max(filled - Double(i), 0), 1)
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous).fill(.white.opacity(0.18))
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous).fill(.white)
                        .frame(width: 9 * f)
                }
                .frame(width: 9, height: 6)
                .clipShape(RoundedRectangle(cornerRadius: 1.5, style: .continuous))
            }
        }
        .fixedSize()
    }
}

/// Bildirim penceresi: etkinleştirmez, fareyi yok sayar, kendiliğinden kaybolur
@MainActor final class VolumeHUDController {
    private let window: NSPanel
    private let host: NSHostingView<VolumeHUDView>
    private var hideWork: DispatchWorkItem?

    init() {
        window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 220, height: 60),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .statusBar
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.appearance = NSAppearance(named: .darkAqua)
        window.sharingType = .none
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        host = GlassHostingView(rootView: VolumeHUDView(level: 0, muted: false, name: ""))
        window.contentView = host
    }

    func show(level: Double, muted: Bool, name: String) {
        host.rootView = VolumeHUDView(level: level, muted: muted, name: name)
        let size = host.fittingSize
        guard let screen = screenUnderMouse() else { return }
        let f = screen.visibleFrame
        let target = NSRect(x: (f.midX - size.width / 2).rounded(), y: f.minY + 110 - HUDView.margin,
                            width: size.width, height: size.height)
        hideWork?.cancel()
        // Süren bir kayboluşu da ezer (HUDController gibi)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0
            window.animator().alphaValue = 1
            window.animator().setFrame(target, display: true)
        }
        window.orderFrontRegardless()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.3
                self.window.animator().alphaValue = 0
            }, completionHandler: {
                MainActor.assumeIsolated { if self.window.alphaValue == 0 { self.window.orderOut(nil) } }
            })
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3, execute: work)
    }
}
