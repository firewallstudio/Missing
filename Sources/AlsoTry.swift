import AppKit
import SwiftUI

// MARK: - Bunu da denedin mi? (Hakkında sayfasının altında)
//
// Aynı yapımcının öbür uygulamaları. Yeni bir uygulama eklemek: `AlsoTry.apps`'e bir kayıt.

struct AlsoTryApp: Identifiable {
    let id: String
    let name: String
    /// Türkçe kaynak metin; gösterilirken L() ile çevrilir
    let tip: String
    let url: URL
    /// Bu Mac'te çalışır mı (işlemci, macOS sürümü)
    let isSupported: () -> Bool
    /// Resources'taki simge (ör. MissingSound.png / @2x), NSImage(named:) ile yüklenir
    let iconName: String
}

enum AlsoTry {
    /// Test için: true verilirse gereksinimlere bakılmadan tüm uygulamalar gösterilir
    static var ignoreRequirements = false

    static let apps: [AlsoTryApp] = [
        AlsoTryApp(
            id: "missing-sound",
            name: "Missing Sound",
            tip: "Bir sesi klonlar, uzun metinleri Mac'inde seslendirir.",
            url: URL(string: "https://github.com/firewallstudio/missing-sound")!,
            isSupported: { isAppleSilicon && ProcessInfo.processInfo.isOperatingSystemAtLeast(OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)) },
            iconName: "MissingSound"
        ),
    ]

    static var visibleApps: [AlsoTryApp] {
        ignoreRequirements ? apps : apps.filter { $0.isSupported() }
    }

    static var isAppleSilicon: Bool {
        #if arch(arm64)
        return true
        #else
        return false
        #endif
    }
}

struct AlsoTrySection: View {
    let apps: [AlsoTryApp]

    var body: some View {
        if !apps.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(L("Bunu da denedin mi?"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
                ForEach(apps) { app in row(app) }
            }
            .padding(.top, 14)
        }
    }

    /// Uygulamanın simgesi; dosya yoksa boşluk kalmasın diye sade bir dalga simgesi
    @ViewBuilder private func icon(_ app: AlsoTryApp) -> some View {
        if let image = NSImage(named: app.iconName) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: 36, height: 36)
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.12))
                .frame(width: 36, height: 36)
                .overlay(Image(systemName: "waveform").font(.system(size: 16, weight: .semibold)).foregroundStyle(.white.opacity(0.8)))
        }
    }

    private func row(_ app: AlsoTryApp) -> some View {
        HStack(spacing: 12) {
            icon(app)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name).font(.system(size: 13, weight: .semibold))
                Text(L(app.tip))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(L("İndir")) { NSWorkspace.shared.open(app.url) }
                .help(L("GitHub'da açılır"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}
