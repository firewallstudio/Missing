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
    /// Simge (SwiftUI ile çizilir, görsel dosyası yok)
    let icon: () -> AnyView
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
            icon: { AnyView(MissingSoundIcon()) }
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

    private func row(_ app: AlsoTryApp) -> some View {
        HStack(spacing: 12) {
            app.icon().frame(width: 36, height: 36)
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

/// Missing Sound simgesi: 1024'lük ızgarada mavi yuvarlak kare, içinde beyaz dikdörtgen ve üstünde yarı saydam hap
struct MissingSoundIcon: View {
    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let k = side / 1024
            let base = Color(.sRGB, red: 0.20, green: 0.42, blue: 0.96, opacity: 1)
            let top = Color(.sRGB, red: 0.32, green: 0.54, blue: 1.0, opacity: 1)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: side * 0.225, style: .continuous)
                    .fill(LinearGradient(colors: [top, base], startPoint: .top, endPoint: .bottom))
                    .frame(width: side, height: side)
                RoundedRectangle(cornerRadius: 36 * k, style: .continuous)
                    .fill(Color.white.opacity(0.6))
                    .frame(width: 380 * k, height: 72 * k)
                    .offset(x: 322 * k, y: 272 * k)
                RoundedRectangle(cornerRadius: 72 * k, style: .continuous)
                    .fill(Color.white)
                    .frame(width: 500 * k, height: 380 * k)
                    .offset(x: 262 * k, y: 372 * k)
            }
            .frame(width: side, height: side, alignment: .topLeading)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
