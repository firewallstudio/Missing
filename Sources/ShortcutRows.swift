import SwiftUI

// MARK: - Kısayollar sayfasının satırları
//
// Satırlar durağandır; fare üstüne gelince kendi TimelineView'u başlar: tuşlar sırayla basılır,
// yanındaki küçük simge hareket eder. Görünmeyen ya da üstünde fare olmayan satır hiç çizim yapmaz.
// Çizim t'nin (0…1) saf fonksiyonudur: kare kare ekran dışında çizilebilir.

/// Tek bir tuş ya da fare hareketi ("sf:ad" bir SF Symbol)
struct ShortcutCap: View {
    let key: String
    var size: CGFloat = 10.5
    var down = false

    var body: some View {
        Group {
            if key.hasPrefix("sf:") {
                Image(systemName: String(key.dropFirst(3))).font(.system(size: size * 1.05, weight: .semibold))
            } else {
                Text(key).font(.system(size: size, weight: .semibold, design: .rounded))
                    .lineLimit(1).fixedSize()   // tuş adı hiçbir zaman kesilmez ("Space", "Esc")
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, size * 0.55)
        .frame(minWidth: size * 2, minHeight: size * 1.9)
        .background(
            RoundedRectangle(cornerRadius: size * 0.45, style: .continuous)
                .fill(down ? AnyShapeStyle(Brand.red)
                           : AnyShapeStyle(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.10)], startPoint: .top, endPoint: .bottom)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.45, style: .continuous)
                .strokeBorder(.white.opacity(down ? 0.35 : 0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.35), radius: 0, x: 0, y: down ? 0.5 : 1.5)
        .offset(y: down ? 1 : 0)
    }
}

/// Satırın canlandırma zamanlaması: "/" ile ayrılan her seçenek kendi diliminde basılır
enum ShortcutTiming {
    /// Tek seçeneğin süresi (sn)
    static let slot = 1.5

    static func alternatives(_ keys: [String]) -> [[String]] {
        keys.split(separator: "/", omittingEmptySubsequences: true).map(Array.init)
    }

    /// t (0…1) anında hangi seçenek oynuyor ve kendi içinde nerede (0…1)
    static func local(_ t: Double, count: Int) -> (slot: Int, u: Double) {
        let n = max(1, count)
        let x = min(max(t, 0), 0.99999) * Double(n)
        return (Int(x), x - Double(Int(x)))
    }

    /// Seçenekteki j. tuş (m tuştan) u anında basılı mı
    static func down(_ j: Int, _ m: Int, _ u: Double) -> Bool {
        u >= 0.06 + 0.09 * Double(j) && u < 0.62
    }

    static func smooth(_ u: Double, _ a: Double, _ b: Double) -> Double {
        let x = min(max((u - a) / (b - a), 0), 1)
        return x * x * (3 - 2 * x)
    }
}

/// Tuş dizisi: t nil ise durağan
struct ShortcutKeysView: View {
    let keys: [String]
    var size: CGFloat = 10.5
    var t: Double? = nil

    var body: some View {
        let alts = ShortcutTiming.alternatives(keys)
        let now = t.map { ShortcutTiming.local($0, count: alts.count) }
        HStack(spacing: size * 0.3) {
            ForEach(Array(alts.enumerated()), id: \.offset) { ai, alt in
                if ai > 0 {
                    Text("/").font(.system(size: size, weight: .medium)).foregroundStyle(.white.opacity(0.35))
                }
                ForEach(Array(alt.enumerated()), id: \.offset) { j, k in
                    ShortcutCap(key: k, size: size,
                                down: now.map { $0.slot == ai && ShortcutTiming.down(j, alt.count, $0.u) } ?? false)
                }
            }
        }
        .fixedSize()
    }
}

/// Satırın yanındaki küçük simge ve hareketi (u: o anki seçeneğin içindeki ilerleme; nil durağan)
struct ShortcutMotionView: View {
    let motion: ShortcutMotion
    var u: Double? = nil
    var icon = "keyboard"

    private func p(_ a: Double, _ b: Double) -> Double { u.map { ShortcutTiming.smooth($0, a, b) } ?? 0 }

    var body: some View {
        let live = u != nil
        let color: Color = live ? Brand.red : .white.opacity(0.4)
        ZStack {
            switch motion {
            case .none:
                Image(systemName: icon).font(.system(size: 10, weight: .semibold)).foregroundStyle(color)
                    .scaleEffect(1 + 0.25 * sin(Double.pi * p(0.3, 0.8)))
            case .cycle:
                HStack(spacing: 2.5) {
                    ForEach(0..<3, id: \.self) { i in
                        let on = live ? min(2, Int(p(0.15, 0.9) * 3)) == i : i == 0
                        Circle().fill(on ? color : .white.opacity(0.22)).frame(width: 4, height: 4)
                    }
                }
            case .slide(let s, let dx, let dy):
                let k = p(0.3, 0.85)
                Image(systemName: s).font(.system(size: 10, weight: .semibold)).foregroundStyle(color)
                    .offset(x: dx * CGFloat(k) * 5, y: dy * CGFloat(k) * 5)
                    .opacity(1 - 0.6 * p(0.7, 0.95))
            case .pulse(let s):
                Image(systemName: s).font(.system(size: 10, weight: .semibold)).foregroundStyle(color)
                    .scaleEffect(1 + 0.3 * sin(Double.pi * p(0.3, 0.8)))
            case .pop(let s):
                let k = live ? p(0.3, 0.5) : 1
                Image(systemName: s).font(.system(size: 10, weight: .semibold)).foregroundStyle(color)
                    .scaleEffect(0.4 + 0.6 * k + 0.15 * sin(Double.pi * p(0.4, 0.7)))
                    .opacity(0.35 + 0.65 * k)
            case .shrink(let s):
                Image(systemName: s).font(.system(size: 10, weight: .semibold)).foregroundStyle(color)
                    .scaleEffect(1 - 0.65 * p(0.35, 0.7))
                    .opacity(1 - 0.85 * p(0.5, 0.75))
            case .click(let s):
                Circle().strokeBorder(color, lineWidth: 1)
                    .frame(width: 16, height: 16)
                    .scaleEffect(0.4 + 0.8 * p(0.35, 0.7))
                    .opacity(live ? 1 - p(0.45, 0.75) : 0)
                Image(systemName: s).font(.system(size: 10, weight: .semibold)).foregroundStyle(color)
                    .scaleEffect(1 - 0.15 * sin(Double.pi * p(0.3, 0.45)))
            case .spin(let s):
                Image(systemName: s).font(.system(size: 10, weight: .semibold)).foregroundStyle(color)
                    .rotationEffect(.degrees(-360 * p(0.3, 0.85)))
            }
        }
        .frame(width: 18, height: 18)
    }
}

/// Satırın kendisi, t'nin saf fonksiyonu (t nil: durağan)
struct ShortcutRowContent: View {
    let entry: ShortcutEntry
    var t: Double? = nil
    var open = false
    /// Yeni kısayol kaydediliyor: tuşların yerinde basılı değiştiriciler ya da "Yeni kısayola bas"
    var recording: ShortcutRecorderMachine? = nil

    var body: some View {
        let alts = ShortcutTiming.alternatives(entry.keys)
        let u = t.map { ShortcutTiming.local($0, count: alts.count).u }
        let problem = recording.flatMap { $0.held.isEmpty ? $0.problem : nil }
        Group {
            if let problem {
                // İtiraz metni başlığın yanına sığmazsa başlığın altına iner; hiçbir şey kesilmez
                ViewThatFits(in: .horizontal) {
                    line(u: u, inlineProblem: problem)
                    VStack(alignment: .leading, spacing: 2) {
                        line(u: u, inlineProblem: nil)
                        problemText(problem).padding(.leading, 25).padding(.bottom, 5)
                    }
                }
            } else {
                line(u: u, inlineProblem: nil)
            }
        }
        .opacity((entry.off || entry.blockedBy != nil) && recording == nil ? 0.5 : 1)
        .padding(.horizontal, 8)
        .frame(minHeight: 30)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(open ? Brand.red.opacity(0.22) : Color.white.opacity(entry.demo != nil ? 0.07 : 0.035)))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
            .strokeBorder(open || recording != nil ? Brand.red.opacity(0.8) : Color.white.opacity(entry.demo != nil ? 0.12 : 0.06), lineWidth: 1))
    }


    /// Satırın tek çizgisi: simge, başlık, tuşlar (ya da kaydedici)
    private func line(u: Double?, inlineProblem: ShortcutProblem?) -> some View {
        HStack(spacing: 7) {
            ShortcutMotionView(motion: entry.motion, u: u)
            Text(entry.title)
                .font(.system(size: 11.5, weight: entry.demo != nil ? .semibold : .regular))
                .foregroundStyle(.white.opacity(entry.demo != nil ? 0.95 : 0.8))
                .lineLimit(1)
                .truncationMode(.tail)
                .fixedSize(horizontal: recording != nil, vertical: false)   // kaydederken başlık hiç kesilmez
                .layoutPriority(recording != nil ? 2 : 0)
            Spacer(minLength: 4)
            if let r = recording {
                recorder(r, inlineProblem: inlineProblem).layoutPriority(1)
            } else {
                if entry.off { ShortcutOffTag() }
                else if let b = entry.blockedBy { ShortcutOffTag(text: L("Kullanımda: %@", b.title)) }
                ShortcutKeysView(keys: entry.keys, size: 10, t: t)
                    .layoutPriority(1)
            }
            if entry.demo != nil && recording == nil {
                Image(systemName: open ? "chevron.up" : "play.fill")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(open ? Color.white.opacity(0.7) : Brand.red)
                    .frame(width: 10)
            }
        }
        .frame(minHeight: 30)
    }

    private func problemText(_ p: ShortcutProblem) -> some View {
        Text(p.text)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(Brand.red)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Kaydedici: basılı değiştiriciler hemen görünür; itiraz (yanına sığıyorsa) kısa metniyle
    @ViewBuilder private func recorder(_ r: ShortcutRecorderMachine, inlineProblem: ShortcutProblem?) -> some View {
        HStack(spacing: 5) {
            if let p = inlineProblem {
                problemText(p).lineLimit(1).fixedSize()
            } else if r.held.isEmpty && r.problem != nil {
                EmptyView()
            } else if r.held.isEmpty {
                Text(L("Yeni kısayola bas"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)   // dar sütunda küçülür; satırın kendisi taşmaz
            } else {
                ShortcutKeysView(keys: r.held.caps, size: 10)
            }
            ShortcutCap(key: "Esc", size: 8.5)
                .opacity(0.6)
                .help(L("Vazgeç"))
                .fixedSize()
        }
    }
}

/// Kapalı kısayolun küçük etiketi
struct ShortcutOffTag: View {
    var text = L("Kapalı")
    var body: some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 5).padding(.vertical, 1.5)
            .background(Capsule().fill(.white.opacity(0.14)))
            .fixedSize()
    }
}

/// Satırın kesilmeden sığması için gereken genişlik (ShortcutRowContent'in ölçüleriyle)
enum ShortcutRowMetrics {
    static func idealWidth(_ e: ShortcutEntry) -> CGFloat {
        let titleFont = NSFont.systemFont(ofSize: 11.5, weight: e.demo != nil ? .semibold : .regular)
        let title = (e.title as NSString).size(withAttributes: [.font: titleFont]).width
        let size: CGFloat = 10
        let capFont = NSFont.systemFont(ofSize: size, weight: .semibold)
        var keys: CGFloat = 0
        for k in e.keys {
            if k == "/" {
                keys += ("/" as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: .medium)]).width
            } else if k.hasPrefix("sf:") {
                keys += max(size * 2, 18 + size * 1.1)
            } else {
                keys += max(size * 2, (k as NSString).size(withAttributes: [.font: capFont]).width + size * 1.1 + 1)
            }
        }
        keys += CGFloat(max(0, e.keys.count - 1)) * size * 0.3
        if e.off || e.blockedBy != nil {
            keys += ((e.blockedBy.map { L("Kullanımda: %@", $0.title) } ?? L("Kapalı")) as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 9, weight: .semibold)]).width + 10 + 7
        }
        // kenar boşlukları 8+8, simge 18, aralıklar 7+7(+7), en az 4 boşluk, oynat işareti 10, pay 8
        return 16 + 18 + 7 + ceil(title) + 4 + 7 + keys + (e.demo != nil ? 17 : 0) + 8
    }
}

/// Fare üstündeyken canlanan satır; sağ tık (ya da ⌃ tık) kısayolun menüsünü açar
struct ShortcutRow: View {
    let entry: ShortcutEntry
    var open = false
    var onTap: (() -> Void)? = nil
    var recording: ShortcutRecorderMachine? = nil
    /// Sağ tık menüsünden seçilen
    var onMenu: ((ShortcutMenuItem.Action) -> Void)? = nil
    @State private var hoverSince: Date?

    var body: some View {
        let period = ShortcutTiming.slot * Double(max(1, ShortcutTiming.alternatives(entry.keys).count))
        let help = entry.detail.isEmpty ? entry.title : entry.title + "\n" + entry.detail
        Group {
            if let recording {
                ShortcutRowContent(entry: entry, open: open, recording: recording)
            } else if let start = hoverSince, !open, !entry.off {
                TimelineView(.animation) { ctx in
                    let e = max(0, ctx.date.timeIntervalSince(start))
                    ShortcutRowContent(entry: entry, t: e.truncatingRemainder(dividingBy: period) / period, open: open)
                }
            } else {
                ShortcutRowContent(entry: entry, open: open)
            }
        }
        .contentShape(Rectangle())
        .onHover { hoverSince = $0 ? Date() : nil }
        .onTapGesture { onTap?() }
        .contextMenu {
            if let onMenu {
                ShortcutMenuContent(items: ShortcutMenu.items(for: entry.binding), perform: onMenu)
            }
        }
        .help(help)
    }
}
