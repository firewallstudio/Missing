import SwiftUI

// MARK: - Kısayollar sayfasının yeni sahneleri
//
// DemoScene'in parçaları: hepsi t'nin (0…1) saf fonksiyonu, zamanlayıcı yok.

extension DemoScene {

    // MARK: Ortak parçalar

    func cursor(_ at: CGPoint, symbol: String = "cursorarrow", pressed: Bool = false) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .regular))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.8), radius: 1.5)
            .scaleEffect(pressed ? 0.88 : 1)
            .position(x: at.x + 5, y: at.y + 7)
    }

    func mix(_ a: CGPoint, _ b: CGPoint, _ k: Double) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * CGFloat(k), y: a.y + (b.y - a.y) * CGFloat(k))
    }

    static let filesFrame = CGRect(x: 50, y: 26, width: 420, height: 206)

    /// Dosyalar penceresi: sekmeler, kenar çubuğu ve simge ızgarası
    func filesWindow(tabs: [String], current: Int, icons: [(String, Color)], selected: Int? = nil) -> some View {
        let f = Self.filesFrame
        return VStack(spacing: 0) {
            HStack(spacing: 3) {
                Circle().fill(Color(red: 1, green: 0.37, blue: 0.34)).frame(width: 5, height: 5)
                Circle().fill(Color(red: 1, green: 0.74, blue: 0.18)).frame(width: 5, height: 5)
                Circle().fill(Color(red: 0.16, green: 0.79, blue: 0.25)).frame(width: 5, height: 5)
                Spacer().frame(width: 8)
                ForEach(Array(tabs.enumerated()), id: \.offset) { i, name in
                    HStack(spacing: 3) {
                        Image(systemName: "folder.fill").font(.system(size: 6.5)).foregroundStyle(.cyan)
                        Text(name).font(.system(size: 7.5, weight: i == current ? .semibold : .regular)).lineLimit(1)
                    }
                    .foregroundStyle(.white.opacity(i == current ? 1 : 0.55))
                    .padding(.horizontal, 6)
                    .frame(height: 15)
                    .background(RoundedRectangle(cornerRadius: 4).fill(.white.opacity(i == current ? 0.16 : 0.04)))
                    .overlay(alignment: .bottom) { if i == current { Capsule().fill(Brand.red).frame(height: 1.5).padding(.horizontal, 4) } }
                }
                Spacer()
            }
            .padding(.horizontal, 6)
            .frame(height: 22)
            .background(.white.opacity(0.08))
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(0..<6, id: \.self) { i in
                        HStack(spacing: 4) {
                            Circle().fill(i == current ? Brand.red.opacity(0.9) : .white.opacity(0.3)).frame(width: 5, height: 5)
                            Capsule().fill(.white.opacity(0.22)).frame(width: CGFloat(26 + (i * 13) % 20), height: 3.5)
                        }
                    }
                    Spacer()
                }
                .padding(.top, 10).padding(.leading, 9)
                .frame(width: 74, alignment: .leading)
                .background(.black.opacity(0.18))
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(58), spacing: 8), count: 5), spacing: 10) {
                    ForEach(Array(icons.enumerated()), id: \.offset) { i, ic in
                        VStack(spacing: 4) {
                            Image(systemName: ic.0).font(.system(size: 22)).foregroundStyle(ic.1)
                                .frame(width: 40, height: 32)
                                .background(RoundedRectangle(cornerRadius: 6).fill(.white.opacity(i == selected ? 0.16 : 0)))
                            Capsule().fill(i == selected ? Brand.red : .white.opacity(0.3)).frame(width: 30, height: 4)
                        }
                    }
                }
                .padding(.top, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(width: f.width, height: f.height)
        .background(Color(red: 0.13, green: 0.13, blue: 0.15).opacity(0.97))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white.opacity(0.1), lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 8, y: 4)
        .position(x: f.midX, y: f.midY)
    }

    /// Simge ızgarasındaki i. öğenin ortası (sahne koordinatı)
    func filesIconCenter(_ i: Int) -> CGPoint {
        let f = Self.filesFrame
        let gridW: CGFloat = 5 * 58 + 4 * 8
        let x0 = f.minX + 74 + (f.width - 74 - gridW) / 2 + 29
        return CGPoint(x: x0 + CGFloat(i % 5) * 66, y: f.minY + 22 + 12 + 16 + CGFloat(i / 5) * 56)
    }

    /// Önizlemedeki resim: gökyüzü, güneş, dağlar
    func pictureArt(_ size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.98, green: 0.62, blue: 0.42), Color(red: 0.55, green: 0.32, blue: 0.62)], startPoint: .top, endPoint: .bottom)
            Circle().fill(Color(red: 1, green: 0.86, blue: 0.55)).frame(width: size.width * 0.16, height: size.width * 0.16)
                .position(x: size.width * 0.7, y: size.height * 0.34)
            Path { p in
                p.move(to: CGPoint(x: 0, y: size.height))
                p.addLine(to: CGPoint(x: size.width * 0.28, y: size.height * 0.45))
                p.addLine(to: CGPoint(x: size.width * 0.5, y: size.height * 0.75))
                p.addLine(to: CGPoint(x: size.width * 0.72, y: size.height * 0.5))
                p.addLine(to: CGPoint(x: size.width, y: size.height * 0.85))
                p.addLine(to: CGPoint(x: size.width, y: size.height))
                p.closeSubpath()
            }
            .fill(Color(red: 0.22, green: 0.14, blue: 0.3))
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    /// Önizlemedeki belge: beyaz sayfa ve satırlar
    func documentArt(_ size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            Color(white: 0.95)
            VStack(alignment: .leading, spacing: 7) {
                Capsule().fill(Brand.red.opacity(0.7)).frame(width: size.width * 0.45, height: 7)
                ForEach(0..<9, id: \.self) { i in
                    Capsule().fill(Color(white: 0.72)).frame(width: size.width * (i % 3 == 2 ? 0.5 : 0.78), height: 3.5)
                }
            }
            .padding(14)
        }
        .frame(width: size.width, height: size.height)
    }

    private var tabNames: [String] { [L("Belgeler"), L("İndirilenler"), L("Projeler"), L("Fotoğraflar")] }

    private func tabIcons(_ tab: Int) -> [(String, Color)] {
        let sets: [[(String, Color)]] = [
            [("folder.fill", .cyan), ("doc.text.fill", .white), ("doc.richtext.fill", .red), ("folder.fill", .cyan), ("tablecells.fill", .green),
             ("doc.fill", .white), ("folder.fill", .cyan)],
            [("arrow.down.doc.fill", .white), ("doc.zipper", .gray), ("photo.fill", .orange), ("film.fill", .purple), ("doc.richtext.fill", .red),
             ("music.note", .pink)],
            [("folder.fill", .cyan), ("folder.fill", .cyan), ("swift", .orange), ("doc.text.fill", .white), ("curlybraces", .yellow),
             ("folder.fill", .cyan), ("terminal.fill", .gray), ("doc.fill", .white)],
            [("photo.fill", .orange), ("photo.fill", .pink), ("photo.fill", .yellow), ("photo.fill", .mint), ("photo.fill", .orange),
             ("film.fill", .purple), ("photo.fill", .teal), ("photo.fill", .pink), ("photo.fill", .indigo)],
        ]
        return sets[tab % sets.count]
    }

    // MARK: ⌘Tab paneli: W ile kapat

    var panelClose: some View {
        let icons = ["safari.fill", "folder.fill", "music.note", "paintbrush.fill"]
        let colors: [Color] = [.blue, .cyan, .pink, .orange]
        let k = p(0.4, 0.56)
        let gone = t >= 0.56
        let sel = 2
        let show = t > 0.04 && t < 0.88
        return ZStack(alignment: .topLeading) {
            window(Color(red: 0.20, green: 0.32, blue: 0.55), CGRect(x: 40, y: 34, width: 230, height: 150))
            window(Color.pink.opacity(0.45), CGRect(x: 220, y: 60, width: 250, height: 160))
                .opacity(1 - p(0.42, 0.56))
                .scaleEffect(1 - 0.08 * p(0.42, 0.56))
            HStack(spacing: 10 * (1 - (gone ? 1 : 0))) {
                ForEach(0..<4, id: \.self) { i in
                    let closing = i == sel
                    let on = gone ? i == 3 : closing
                    Image(systemName: icons[i]).font(.system(size: 22)).foregroundStyle(colors[i])
                        .frame(width: closing ? 54 * (1 - k) : 54, height: 58)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(on ? 0.22 : 0)))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(on ? Brand.red : .clear, lineWidth: 1.5))
                        .scaleEffect(closing ? 1 - 0.6 * k : 1)
                        .opacity(closing ? 1 - k : 1)
                        .padding(.leading, i > 0 && gone && i == sel + 1 ? 0 : 0)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.ultraThinMaterial))
            .environment(\.colorScheme, .dark)
            .position(x: W / 2, y: H / 2)
            .opacity(show ? 1 : 0)
            // Kapatılan kartın üstünde küçük ✕
            Image(systemName: "xmark.circle.fill").font(.system(size: 14)).foregroundStyle(.white, Brand.red)
                .position(x: W / 2 + 32, y: H / 2 - 30)
                .opacity(t > 0.36 && t < 0.5 ? 1 - p(0.44, 0.5) : 0)
        }
    }

    // MARK: Pencereyi ekranın üstüne sürükle (çıkıntı)

    var snap: some View {
        let start = CGRect(x: 230, y: 80, width: 220, height: 140)
        let grabOffset = CGPoint(x: 60, y: 6)
        let dragK = p(0.12, 0.4)
        let hoverK = p(0.42, 0.54)
        let place = p(0.64, 0.78)
        let tabPoint = CGPoint(x: W / 2, y: 22)
        let zoneTarget = CGPoint(x: W / 2 - 66, y: 38)
        var cur = mix(CGPoint(x: start.minX + grabOffset.x, y: start.minY + grabOffset.y), CGPoint(x: tabPoint.x + 6, y: tabPoint.y + 10), dragK)
        cur = mix(cur, zoneTarget, hoverK)
        let dragged = CGRect(x: cur.x - grabOffset.x, y: cur.y - grabOffset.y, width: start.width, height: start.height)
        let target = CGRect(x: 6, y: 20, width: W / 2 - 9, height: H - 26)
        let winFrame = t < 0.64 ? dragged : lerp(dragged, target, place)
        let tabOn = t > 0.16 && t < 0.66
        let expanded = p(0.38, 0.46)
        let zoneOn = t > 0.52 && t < 0.66
        let layouts: [[CGRect]] = [
            [CGRect(x: 0, y: 0, width: 0.5, height: 1), CGRect(x: 0.5, y: 0, width: 0.5, height: 1)],
            [CGRect(x: 0, y: 0, width: 0.66, height: 1), CGRect(x: 0.66, y: 0, width: 0.34, height: 1)],
            [CGRect(x: 0, y: 0, width: 0.33, height: 1), CGRect(x: 0.33, y: 0, width: 0.34, height: 1), CGRect(x: 0.67, y: 0, width: 0.33, height: 1)],
            [CGRect(x: 0, y: 0, width: 0.5, height: 0.5), CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5),
             CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5), CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)],
        ]
        return ZStack(alignment: .topLeading) {
            window(Color(red: 0.24, green: 0.24, blue: 0.28), CGRect(x: 40, y: 40, width: 200, height: 150))
            // Bırakılacak yerin önizlemesi
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Brand.red.opacity(0.22))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Brand.red.opacity(0.8), lineWidth: 1.5))
                .frame(width: target.width, height: target.height)
                .position(x: target.midX, y: target.midY)
                .opacity(zoneOn ? 1 : 0)
            window(Color(red: 0.20, green: 0.32, blue: 0.55), winFrame)
            // Çıkıntı: küçükken çentik gibi, imleç gelince düzenler açılır
            HStack(spacing: 8) {
                ForEach(Array(layouts.enumerated()), id: \.offset) { li, zones in
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(zones.enumerated()), id: \.offset) { zi, z in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(li == 0 && zi == 0 && zoneOn ? Brand.red : .white.opacity(0.35))
                                .frame(width: max(1, z.width * 40 - 2), height: max(1, z.height * 26 - 2))
                                .offset(x: z.minX * 40 + 1, y: z.minY * 26 + 1)
                        }
                    }
                    .frame(width: 40, height: 26, alignment: .topLeading)
                }
            }
            .padding(7)
            .opacity(expanded)
            .frame(width: 60 + (198 - 60) * expanded, height: 8 + (40 - 8) * expanded)
            .clipped()
            .background(RoundedRectangle(cornerRadius: 6 + 4 * expanded, style: .continuous).fill(.black.opacity(0.82)))
            .overlay(RoundedRectangle(cornerRadius: 6 + 4 * expanded, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 1))
            .position(x: W / 2, y: 18 + (8 + 32 * expanded) / 2)
            .opacity(tabOn ? 1 : 0)
            if t > 0.08 && t < 0.7 {
                cursor(cur, symbol: t > 0.1 && t < 0.64 ? "hand.raised.fill" : "cursorarrow", pressed: t > 0.1 && t < 0.64)
            }
        }
    }

    // MARK: Dosyalar: ⌘" sekme değiştirici

    var filesTabs: some View {
        let presses = [0.12, 0.3, 0.48]
        let sel = presses.filter { t > $0 }.count
        let show = t > 0.12 && t < 0.72
        let current = t >= 0.72 ? 3 : 0
        let names = tabNames
        return ZStack(alignment: .topLeading) {
            filesWindow(tabs: names, current: current, icons: tabIcons(current))
            HStack(spacing: 8) {
                ForEach(0..<4, id: \.self) { i in
                    VStack(spacing: 5) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.08))
                            LazyVGrid(columns: Array(repeating: GridItem(.fixed(10), spacing: 3), count: 3), spacing: 3) {
                                ForEach(Array(tabIcons(i).prefix(6).enumerated()), id: \.offset) { _, ic in
                                    Image(systemName: ic.0).font(.system(size: 8)).foregroundStyle(ic.1)
                                }
                            }
                        }
                        .frame(width: 62, height: 40)
                        Text(names[i]).font(.system(size: 8.5, weight: .medium)).lineLimit(1)
                    }
                    .padding(6)
                    .frame(width: 80)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(i == sel ? 0.2 : 0)))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(i == sel ? Brand.red : .clear, lineWidth: 1.5))
                    .shadow(color: i == sel ? Brand.red.opacity(0.5) : .clear, radius: 6)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.ultraThinMaterial))
            .environment(\.colorScheme, .dark)
            .position(x: W / 2, y: H / 2 + 8)
            .opacity(show ? 1 : 0)
            .scaleEffect(show ? 1 : 0.96)
        }
    }

    // MARK: Dosyalar: Space ile önizleme

    var filesPreview: some View {
        let sel = t < 0.5 ? 1 : 2
        let icons: [(String, Color)] = [("folder.fill", .cyan), ("photo.fill", .orange), ("doc.text.fill", .white), ("doc.richtext.fill", .red),
                                        ("folder.fill", .cyan), ("film.fill", .purple), ("music.note", .pink), ("doc.fill", .white)]
        let open = p(0.12, 0.26) * (1 - p(0.82, 0.94))
        let from = filesIconCenter(sel)
        let small = CGRect(x: from.x - 20, y: from.y - 16, width: 40, height: 32)
        let big = CGRect(x: 120, y: 28, width: 280, height: 196)
        let r = lerp(small, big, open)
        let swap = p(0.48, 0.56)
        let art = CGSize(width: big.width - 16, height: big.height - 34)
        return ZStack(alignment: .topLeading) {
            filesWindow(tabs: [tabNames[0]], current: 0, icons: icons, selected: sel)
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
                    Spacer()
                    Capsule().fill(.white.opacity(0.4)).frame(width: 70, height: 4)
                    Spacer()
                    Image(systemName: "pencil.tip.crop.circle").font(.system(size: 10))
                    Image(systemName: "square.and.arrow.up").font(.system(size: 9))
                }
                .foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, 10)
                .frame(height: 20)
                ZStack {
                    pictureArt(art).opacity(1 - swap)
                    documentArt(CGSize(width: art.height * 0.78, height: art.height)).opacity(swap)
                }
                .frame(width: art.width, height: art.height)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .padding(.bottom, 8)
            }
            .frame(width: big.width, height: big.height)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.ultraThinMaterial))
            .environment(\.colorScheme, .dark)
            .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
            .scaleEffect(x: r.width / big.width, y: r.height / big.height)
            .position(x: r.midX, y: r.midY)
            .opacity(open > 0.01 ? min(1, open * 3) : 0)
            // Önizleme açıkken ↓: sıradaki dosya
            HStack(spacing: 4) {
                ShortcutCap(key: "→", size: 9, down: t > 0.46 && t < 0.52)
            }
            .position(x: big.maxX + 26, y: big.midY)
            .opacity(t > 0.3 && t < 0.7 ? 1 : 0)
        }
    }

    // MARK: Önizlemede işaretleme

    var markup: some View {
        let panel = CGRect(x: 70, y: 22, width: 380, height: 212)
        let art = CGRect(x: panel.minX + 10, y: panel.minY + 30, width: panel.width - 20, height: panel.height - 40)
        let tools = ["pencil.tip", "arrow.up.right", "rectangle", "circle", "textformat"]
        let toolbar = p(0.1, 0.18)
        let tool = t < 0.46 ? 1 : 2
        let a0 = CGPoint(x: 150, y: 190), a1 = CGPoint(x: 245, y: 112)
        let ak = p(0.22, 0.42)
        let aEnd = mix(a0, a1, ak)
        let r0 = CGPoint(x: 280, y: 80)
        let rk = p(0.5, 0.68)
        let rEnd = mix(r0, CGPoint(x: 360, y: 160), rk)
        let saved = p(0.8, 0.86) * (1 - p(0.95, 0.99))
        let cur: CGPoint = t < 0.46 ? (t < 0.22 ? mix(CGPoint(x: 300, y: 200), a0, p(0.15, 0.22)) : aEnd)
                                     : (t < 0.5 ? mix(a1, r0, p(0.46, 0.5)) : rEnd)
        return ZStack(alignment: .topLeading) {
            desktopWindows.opacity(0.6)
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
                .frame(width: panel.width, height: panel.height)
                .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
                .position(x: panel.midX, y: panel.midY)
            pictureArt(art.size)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .position(x: art.midX, y: art.midY)
            // Üst çubuk: araçlar
            HStack(spacing: 10) {
                ForEach(Array(tools.enumerated()), id: \.offset) { i, s in
                    Image(systemName: s).font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(i == tool && t > 0.18 ? Brand.red : .white.opacity(0.8))
                        .frame(width: 18, height: 16)
                        .background(RoundedRectangle(cornerRadius: 4).fill(.white.opacity(i == tool && t > 0.18 ? 0.15 : 0)))
                }
                Circle().fill(Brand.red).frame(width: 9, height: 9)
            }
            .position(x: panel.midX, y: panel.minY + 15)
            .opacity(toolbar)
            Image(systemName: "pencil.tip.crop.circle").font(.system(size: 12))
                .foregroundStyle(t > 0.06 && t < 0.2 ? Brand.red : .white.opacity(0.8))
                .position(x: panel.maxX - 18, y: panel.minY + 15)
            // Ok
            if t > 0.22 {
                Path { p in p.move(to: a0); p.addLine(to: aEnd) }
                    .stroke(Brand.red, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                Path { p in
                    let ang = atan2(a1.y - a0.y, a1.x - a0.x)
                    let l: CGFloat = 12
                    p.move(to: CGPoint(x: aEnd.x - l * cos(ang - 0.5), y: aEnd.y - l * sin(ang - 0.5)))
                    p.addLine(to: aEnd)
                    p.addLine(to: CGPoint(x: aEnd.x - l * cos(ang + 0.5), y: aEnd.y - l * sin(ang + 0.5)))
                }
                .stroke(Brand.red, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                .opacity(ak > 0.15 ? 1 : 0)
            }
            // Kare (⇧ ile)
            if t > 0.5 {
                Rectangle()
                    .strokeBorder(Color.yellow, lineWidth: 3)
                    .frame(width: max(2, rEnd.x - r0.x), height: max(2, rEnd.y - r0.y))
                    .position(x: (r0.x + rEnd.x) / 2, y: (r0.y + rEnd.y) / 2)
                ShortcutCap(key: "⇧", size: 9, down: t > 0.5 && t < 0.7)
                    .position(x: rEnd.x + 22, y: rEnd.y + 6)
                    .opacity(t < 0.74 ? 1 : 0)
            }
            if t > 0.14 && t < 0.76 {
                cursor(cur, symbol: "plus", pressed: (t > 0.22 && t < 0.42) || (t > 0.5 && t < 0.68))
            }
            // Kaydedildi
            HStack(spacing: 6) {
                ShortcutCap(key: "↩", size: 10, down: t > 0.78 && t < 0.84)
                Image(systemName: "checkmark.circle.fill").font(.system(size: 13)).foregroundStyle(.green)
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(.black.opacity(0.75)))
            .position(x: panel.midX, y: panel.maxY - 22)
            .opacity(saved)
        }
    }

    // MARK: Video düzenleyici: S ile böl

    var videoCut: some View {
        let ed = CGRect(x: 40, y: 22, width: 440, height: 212)
        let tl = CGRect(x: ed.minX + 16, y: ed.maxY - 58, width: ed.width - 32, height: 34)
        let head = 0.08 + 0.84 * t          // oynatma çizgisi 0…1
        let cuts = [0.3, 0.6].filter { t > $0 }.map { 0.08 + 0.84 * $0 }
        let edges = [0.0] + cuts + [1.0]
        let gap: CGFloat = 4
        let colors: [Color] = [Color(red: 0.3, green: 0.45, blue: 0.75), Color(red: 0.62, green: 0.32, blue: 0.55), Color(red: 0.3, green: 0.6, blue: 0.5)]
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(red: 0.12, green: 0.12, blue: 0.14))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white.opacity(0.1), lineWidth: 1))
                .frame(width: ed.width, height: ed.height)
                .shadow(color: .black.opacity(0.5), radius: 10, y: 5)
                .position(x: ed.midX, y: ed.midY)
            // Görüntü
            pictureArt(CGSize(width: 200, height: 112))
                .overlay(
                    Rectangle().fill(.white.opacity(0.12)).frame(width: 6).offset(x: CGFloat(head) * 160 - 80)
                )
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .position(x: ed.midX, y: ed.minY + 72)
            HStack(spacing: 12) {
                Image(systemName: "backward.frame.fill")
                Image(systemName: "pause.fill").foregroundStyle(.white)
                Image(systemName: "forward.frame.fill")
            }
            .font(.system(size: 10))
            .foregroundStyle(.white.opacity(0.6))
            .position(x: ed.midX, y: ed.minY + 140)
            // Parçalar
            ForEach(0..<(edges.count - 1), id: \.self) { i in
                let a = tl.minX + tl.width * CGFloat(edges[i]) + (i > 0 ? gap / 2 : 0)
                let b = tl.minX + tl.width * CGFloat(edges[i + 1]) - (i < edges.count - 2 ? gap / 2 : 0)
                HStack(spacing: 2) {
                    ForEach(0..<max(1, Int((b - a) / 22)), id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 1.5).fill(.white.opacity(0.18)).frame(width: 18, height: 20)
                    }
                }
                .frame(width: max(2, b - a), height: tl.height, alignment: .leading)
                .padding(.leading, 0)
                .background(RoundedRectangle(cornerRadius: 4).fill(colors[i % colors.count]))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .position(x: (a + b) / 2, y: tl.midY)
            }
            // Oynatma çizgisi
            Rectangle().fill(Brand.red).frame(width: 2, height: tl.height + 14)
                .position(x: tl.minX + tl.width * CGFloat(head), y: tl.midY)
            Image(systemName: "arrowtriangle.down.fill").font(.system(size: 8)).foregroundStyle(Brand.red)
                .position(x: tl.minX + tl.width * CGFloat(head), y: tl.minY - 9)
            // Makas
            ForEach([0.3, 0.6], id: \.self) { c in
                Image(systemName: "scissors").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    .position(x: tl.minX + tl.width * CGFloat(0.08 + 0.84 * c), y: tl.minY - 22)
                    .opacity(t > c && t < c + 0.12 ? 1 - p(c + 0.06, c + 0.12) : 0)
            }
        }
    }
}
