import SwiftUI

// MARK: - Temizlik › Sistem durumu
//
// `status --watch` akışından küçük bir pano (2 sn aralık). Akışı CleanupController açıp
// kapatır (yalnız bölüm görünürken). Ana bilgisayar adı ve Bluetooth aygıt adları gösterilmez.

@MainActor
final class CleanupStatusModel: CleanupSectionModel {
    @Published private(set) var snapshot: MoleStatusSnapshot?
    @Published private(set) var errorText: String?
    @Published private(set) var isStreaming = false
    /// Test ve tanı: kaç kez başlatıldı / durduruldu
    private(set) var startCount = 0
    private(set) var stopCount = 0

    private var task: Task<Void, Never>?
    private var generation = 0

    func start() {
        guard task == nil, errorText == nil else { return }
        generation += 1
        let gen = generation
        startCount += 1
        isStreaming = true
        let stream = backend.statusStream(interval: 2)
        task = Task { [weak self] in
            var failure: Error?
            do {
                for try await snap in stream {
                    guard let self, self.generation == gen else { return }
                    self.snapshot = snap
                }
            } catch { failure = error }
            guard let self, self.generation == gen else { return }
            if let failure, !(failure is CancellationError), (failure as? MoleError) != .cancelled {
                self.errorText = CleanupText.error(failure)
            }
            self.task = nil
            self.isStreaming = false
        }
    }

    func stop() {
        guard task != nil || isStreaming else { return }
        generation += 1
        stopCount += 1
        task?.cancel()
        task = nil
        backend.stopStatusStream()
        isStreaming = false
    }

    func retry() {
        errorText = nil
        controller?.updateStream()
    }
}

// MARK: Görünüm

struct CleanupStatusView: View {
    @ObservedObject var model: CleanupStatusModel

    var body: some View {
        if let s = model.snapshot {
            ScrollView {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        healthTile(s)
                        cpuTile(s)
                        memoryTile(s)
                    }
                    HStack(alignment: .top, spacing: 10) {
                        disksTile(s)
                        sideTile(s)
                    }
                    processesTile(s)
                    if let e = model.errorText { errorLine(e) }
                }
            }
        } else if let e = model.errorText {
            CleanupEmptyState(icon: "exclamationmark.triangle", title: e) {
                Button(L("Yeniden dene")) { model.retry() }
            }
        } else {
            CleanupEmptyState(icon: nil, title: L("Ölçülüyor…")) { EmptyView() }
        }
    }

    private func errorLine(_ e: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(e).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.7))
            Spacer()
            Button(L("Yeniden dene")) { model.retry() }.controlSize(.small)
        }
    }

    // MARK: Kutular

    private func healthTile(_ s: MoleStatusSnapshot) -> some View {
        StatusTile(title: L("Sağlık"), icon: "heart.fill") {
            HStack(spacing: 12) {
                StatusRing(fraction: s.healthScore.map { $0 / 100 }, color: Self.healthColor(s.healthScore),
                           label: s.healthScore.map { String(Int($0.rounded())) } ?? "—")
                VStack(alignment: .leading, spacing: 2) {
                    Text(Self.healthWord(s.healthMessage)).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    if let up = s.uptime, !up.isEmpty {
                        Text(L("Açık: %@", up)).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func cpuTile(_ s: MoleStatusSnapshot) -> some View {
        let usage = s.cpu?.usage
        return StatusTile(title: L("İşlemci"), icon: "cpu") {
            HStack(spacing: 12) {
                StatusRing(fraction: usage.map { $0 / 100 }, color: Self.loadColor(usage), label: Self.percent(usage))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Yük %@", s.cpu?.load1.map { String(format: "%.1f", locale: .current, $0) } ?? "—"))
                        .font(.system(size: 12, weight: .medium)).lineLimit(1)
                    Text(L("%@ çekirdek", s.cpu?.logicalCPU.map(String.init) ?? "—"))
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func memoryTile(_ s: MoleStatusSnapshot) -> some View {
        let m = s.memory
        return StatusTile(title: L("Bellek"), icon: "memorychip") {
            HStack(spacing: 12) {
                StatusRing(fraction: m?.usedPercent.map { $0 / 100 }, color: Self.loadColor(m?.usedPercent), label: Self.percent(m?.usedPercent))
                VStack(alignment: .leading, spacing: 1) {
                    Text(CleanupText.size(m?.used)).font(.system(size: 12, weight: .medium).monospacedDigit()).lineLimit(1)
                    Text("/ " + CleanupText.size(m?.total)).font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                    Text(Self.pressureWord(m?.pressure)).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func disksTile(_ s: MoleStatusSnapshot) -> some View {
        StatusTile(title: L("Diskler"), icon: "internaldrive") {
            VStack(alignment: .leading, spacing: 8) {
                if s.disks.isEmpty {
                    Text("—").foregroundStyle(.white.opacity(0.5))
                }
                ForEach(Array(s.disks.prefix(3).enumerated()), id: \.offset) { _, d in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Image(systemName: d.isExternal == true ? "externaldrive" : "internaldrive")
                                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                            Text(Self.diskName(d.mount)).font(.system(size: 12, weight: .medium)).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text("\(CleanupText.size(d.used)) / \(CleanupText.size(d.total))")
                                .font(.system(size: 11).monospacedDigit()).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                        }
                        CleanupBar(fraction: d.usedPercent.map { $0 / 100 } ?? 0, color: Self.loadColor(d.usedPercent))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func sideTile(_ s: MoleStatusSnapshot) -> some View {
        let rx = s.network.compactMap(\.receiveRate)
        let tx = s.network.compactMap(\.sendRate)
        let battery = s.batteries.first
        let temp = s.thermal?.cpuTemperature.flatMap { $0 > 0 ? $0 : nil }
        return StatusTile(title: L("Ağ ve güç"), icon: "bolt.horizontal") {
            VStack(alignment: .leading, spacing: 7) {
                miniRow("arrow.down", L("İndirme"), rx.isEmpty ? "—" : Self.rate(rx.reduce(0, +)))
                miniRow("arrow.up", L("Yükleme"), tx.isEmpty ? "—" : Self.rate(tx.reduce(0, +)))
                miniRow(Self.batteryIcon(battery?.percent), L("Pil"), battery.map(Self.batteryText) ?? "—")
                miniRow("thermometer.medium", L("Sıcaklık"), temp.map { String(format: "%.0f °C", $0) } ?? "—")
            }
        }
        .frame(width: 196)
    }

    private func miniRow(_ icon: String, _ title: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)).frame(width: 14)
            Text(title).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
            Spacer(minLength: 4)
            Text(value).font(.system(size: 11.5, weight: .medium).monospacedDigit()).lineLimit(1)
        }
    }

    private func processesTile(_ s: MoleStatusSnapshot) -> some View {
        StatusTile(title: L("En çok çalışanlar"), icon: "list.bullet") {
            VStack(spacing: 5) {
                if s.topProcesses.isEmpty {
                    Text("—").foregroundStyle(.white.opacity(0.5)).frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(Array(s.topProcesses.prefix(5).enumerated()), id: \.offset) { _, p in
                    HStack(spacing: 10) {
                        Text(p.name ?? "—").font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                            .frame(width: 170, alignment: .leading)
                        CleanupBar(fraction: min(1, (p.cpu ?? 0) / 100), color: Brand.red.opacity(0.85))
                        Text(Self.percent(p.cpu)).font(.system(size: 11).monospacedDigit()).foregroundStyle(.white.opacity(0.7))
                            .frame(width: 44, alignment: .trailing)
                        Text(p.memoryBytes.map { CleanupText.size($0) } ?? Self.percent(p.memoryPercent))
                            .font(.system(size: 11).monospacedDigit()).foregroundStyle(.white.opacity(0.55))
                            .frame(width: 66, alignment: .trailing)
                    }
                    .help(p.name ?? "")
                }
            }
        }
    }

    // MARK: Biçim

    static func percent(_ v: Double?) -> String {
        guard let v, v.isFinite, v >= 0 else { return "—" }
        return String(format: "%.0f%%", v)
    }

    static func rate(_ mbs: Double) -> String {
        guard mbs.isFinite, mbs >= 0 else { return "—" }
        return ByteCountFormatter.string(fromByteCount: Int64(mbs * 1_000_000), countStyle: .file) + "/s"
    }

    static func diskName(_ mount: String?) -> String {
        guard let mount else { return "—" }
        if mount == "/" { return L("Başlangıç diski") }
        return (mount as NSString).lastPathComponent
    }

    static func loadColor(_ percent: Double?) -> Color {
        guard let p = percent else { return .white.opacity(0.3) }
        if p >= 90 { return .red }
        if p >= 75 { return .orange }
        return .green
    }

    static func healthColor(_ score: Double?) -> Color {
        guard let s = score else { return .white.opacity(0.3) }
        if s >= 80 { return .green }
        if s >= 60 { return .yellow }
        return .orange
    }

    static func healthWord(_ m: String?) -> String {
        switch m?.lowercased() {
        case nil: return "—"
        case "excellent": return L("Mükemmel")
        case "good": return L("İyi")
        case "fair": return L("Fena değil")
        case "poor": return L("Zayıf")
        case "critical": return L("Kritik")
        default: return "—"
        }
    }

    static func pressureWord(_ p: String?) -> String {
        switch p?.lowercased() {
        case nil: return L("Baskı —")
        case "normal": return L("Baskı normal")
        case "warn", "warning": return L("Baskı yüksek")
        case "critical": return L("Baskı kritik")
        default: return L("Baskı —")
        }
    }

    static func batteryIcon(_ percent: Double?) -> String {
        guard let p = percent else { return "battery.0percent" }
        if p >= 88 { return "battery.100percent" }
        if p >= 63 { return "battery.75percent" }
        if p >= 38 { return "battery.50percent" }
        if p >= 13 { return "battery.25percent" }
        return "battery.0percent"
    }

    static func batteryText(_ b: MoleStatusSnapshot.Battery) -> String {
        let pct = b.percent.map { String(format: "%.0f%%", $0) } ?? "—"
        switch b.status?.lowercased() {
        case "charging": return L("%@ · şarjda", pct)
        case "charged", "full", "ac attached", "ac": return L("%@ · prizde", pct)
        default: return pct
        }
    }
}

/// Panodaki küçük kutu
struct StatusTile<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
                Text(title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
            }
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 1))
    }
}

/// Yüzde halkası (değer yoksa boş halka ve "—")
struct StatusRing: View {
    let fraction: Double?
    let color: Color
    let label: String

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.10), lineWidth: 5)
            Circle()
                .trim(from: 0, to: CGFloat(min(1, max(0, fraction ?? 0))))
                .stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(label).font(.system(size: 13, weight: .bold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(width: 50, height: 50)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}

/// İnce yatay doluluk çubuğu
struct CleanupBar: View {
    let fraction: Double
    var color: Color = Brand.red.opacity(0.85)

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.10))
                Capsule().fill(color).frame(width: max(fraction > 0 ? 3 : 0, g.size.width * CGFloat(min(1, max(0, fraction)))))
            }
        }
        .frame(height: 5)
    }
}
