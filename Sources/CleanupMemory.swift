import AppKit
import SwiftUI

// MARK: - Temizlik › Bellek · görünüm
//
// Üstte sistem belleği (kullanılan / toplam, ince çubuk), altında en çok bellek kullanan
// uygulamalar. Çık isteği satırda "kapanıyor" gösterir; uygulama birkaç saniye içinde
// kapanmazsa düğme Zorla kapat…'a döner, satırdaki ikinci tıkla zorla kapatılır.

struct CleanupMemoryView: View {
    @ObservedObject var model: CleanupMemoryModel
    let env: CleanupEnvironment

    var body: some View {
        CleanupPanel {
            header
            Divider().opacity(0.4)
            if !model.loaded {
                CleanupEmptyState(icon: nil, title: L("Ölçülüyor…")) { EmptyView() }
            } else if model.rows.isEmpty {
                CleanupEmptyState(icon: "memorychip", title: nil) { EmptyView() }
            } else {
                list
            }
        }
    }

    private var header: some View {
        let s = model.system
        let percent = s.map { $0.fraction * 100 }
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 10) {
                Text(CleanupSection.memory.title).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 8)
                Text(s.map { L("%@ / %@", CleanupMemoryMath.size($0.used), CleanupMemoryMath.size($0.total)) } ?? "—")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
            }
            CleanupBar(fraction: s?.fraction ?? 0, color: CleanupStatusView.loadColor(percent))
                .help(CleanupStatusView.percent(percent))
        }
        .padding(.horizontal, 14)
        .padding(.top, 11)
        .padding(.bottom, 10)
    }

    private var list: some View {
        let top = max(1, model.rows.first?.bytes ?? 1)
        return ScrollView {
            VStack(spacing: 0) {
                ForEach(model.rows) { r in
                    CleanupMemoryRow(row: r, fraction: Double(r.bytes) / Double(top),
                                     state: model.quitStates[r.id], icon: env.appIcon(r.bundlePath),
                                     onQuit: { model.quit(r.id) }, onAskForce: { model.askForce(r.id) },
                                     onCancelForce: { model.cancelForce(r.id) }, onForce: { model.confirmForce(r.id) })
                }
            }
            .padding(.vertical, 4)
        }
    }
}

struct CleanupMemoryRow: View {
    let row: CleanupMemoryModel.Row
    let fraction: Double
    let state: CleanupMemoryModel.QuitState?
    let icon: NSImage
    let onQuit: () -> Void
    let onAskForce: () -> Void
    let onCancelForce: () -> Void
    let onForce: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: icon).resizable().interpolation(.high).frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 4) {
                Text(row.name).font(.system(size: 12.5, weight: .medium)).lineLimit(1).truncationMode(.middle)
                CleanupBar(fraction: fraction, color: Brand.red.opacity(0.85))
            }
            .help(row.processCount > 1 ? L("%@ · %d süreç", row.name, row.processCount) : row.name)
            Text(CleanupMemoryMath.size(row.bytes))
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)
                .frame(width: 66, alignment: .trailing)
            action.frame(width: 168, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 5)
        .opacity(isClosing ? 0.6 : 1)
    }

    private var isClosing: Bool {
        switch state {
        case .quitting, .forcing: return true
        default: return false
        }
    }

    @ViewBuilder private var action: some View {
        if !row.canQuit {
            Color.clear.frame(height: 1)
        } else {
            switch state {
            case nil:
                Button(L("Çık"), action: onQuit).buttonStyle(CleanupMemoryButtonStyle())
                    .help(L("%@ uygulamasından çık", row.name))
            case .quitting, .forcing:
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text(L("kapanıyor")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                }
            case .stuck:
                Button(L("Zorla kapat…"), action: onAskForce).buttonStyle(CleanupMemoryButtonStyle())
                    .help(L("Uygulama kapanmadı"))
            case .confirmForce:
                HStack(spacing: 6) {
                    Button(L("Vazgeç"), action: onCancelForce).buttonStyle(CleanupMemoryButtonStyle())
                    Button(L("Zorla kapat"), action: onForce).buttonStyle(CleanupMemoryButtonStyle(prominent: true))
                        .help(L("Kaydedilmemiş değişiklikler kaybolabilir"))
                }
            }
        }
    }
}

/// Satırdaki küçük kapsül düğme (cam; prominent: kırmızı)
struct CleanupMemoryButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11.5, weight: prominent ? .semibold : .medium))
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 11)
            .frame(height: 22)
            .background(Capsule().fill(prominent ? Brand.red.opacity(configuration.isPressed ? 0.75 : 1)
                                                 : .white.opacity(configuration.isPressed ? 0.20 : 0.12)))
            .contentShape(Capsule())
    }
}
