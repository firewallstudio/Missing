import Foundation
import CoreGraphics

// MARK: - B-roll başlık paketi (Lüks, 4.10.4)
//
// Moda / mücevher / mimari filmi dili: yüksek kontrastlı serifler (Didot, Bodoni, Baskerville), geniş aralıklı ince
// sans etiketler, kıl inceliğinde çizgiler, şampanya altını vurgu. Hareket yavaş ve tek yönlü: maskeli yükselme,
// harf aralığının toplanması, bulanıktan netleşme; sıçrama, eğim ve parlama yok. Tasarımlar veri (bkz. BrollTitleKit.swift).
// Katalogda her kategorinin başında gösterilir.

enum BrollTitlePackLuxe {
    static let designs: [BrollTitleDesign] = typography + lowerThirds + logos

    /// Şampanya altını ve mürekkep siyahı
    static let gold = BrollRGBA(r: 0.85, g: 0.73, b: 0.52)
    static let ink = BrollRGBA(r: 0.06, g: 0.06, b: 0.07)
    static func palette(_ slots: [BrollTitleColorSlot] = [.text, .accent]) -> BrollTitleColors {
        BrollTitleColors(accent: gold, tone: ink, slots: slots)
    }
    /// Kıl çizgi (1080p'de yaklaşık 1,5 piksel)
    static let hair: CGFloat = 0.14
    /// Küçük, geniş aralıklı etiket
    static func label(_ size: CGFloat = 2.4, fill: TKInk = .accent, tracking: CGFloat = 0.4, align: TKAlign = .center,
                      width: CGFloat = 0.8) -> TKStyle {
        TKStyle(font: .sans(.medium), size: size, tracking: tracking, align: align, casing: .upper, fill: fill,
                shadow: .strong, width: width, lines: 1, floor: true)
    }
}

extension BrollTitlePackLuxe {
    // MARK: Tipografi

    static let typography: [BrollTitleDesign] = [
        // Maison: aralıklı altın etiket, ortadan açılan kıl çizgi, çizginin arkasından yükselen Didot başlık
        BrollTitleDesign(
            id: "type.luxe-maison", name: BrollWords("Maison", "Maison"), category: .typography,
            fields: [.kicker("Sonbahar koleksiyonu", "Autumn collection", limit: 30), .title("Işığın izinde", "Chasing the light", limit: 32)],
            seconds: 4.5, enter: 1.3, exit: 0.6,
            colors: palette(), uppercase: false, tags: ["luxe", "lüks", "serif", "didot", "moda", "fashion", "elegant", "zarif"],
            symbol: "textformat.size.larger",
            root: .vstack([
                .text(0, label(2.9), TKMotion(TKAnim(.fade, .spread(0.3), by: .char, ease: .outQuart, end: 0.75, share: 0.7))),
                .rect(w: 14, h: .u(hair), fill: .accent,
                      TKMotion(TKAnim(.scaleX(0, .center), ease: .inOutCubic, start: 0.1, end: 0.8),
                               exit: TKAnim(.scaleX(0, .center), ease: .inCubic))),
                .text(1, TKStyle(font: .didot(), size: 13, tracking: -0.01, leading: 1.04, width: 0.86, lines: 2),
                      TKMotion(TKAnim(.rise(.bottom), by: .line, ease: .outExpo, start: 0.22, end: 1, share: 0.75))),
            ], spacing: 2.2)),

        // Atölye: çok ince, geniş aralıklı tek satır ortadan netleşerek toplanır; altında italik serif satır
        BrollTitleDesign(
            id: "type.luxe-atelier", name: BrollWords("Atölye", "Atelier"), category: .typography,
            fields: [.title("Sessiz lüks", "Quiet luxury", limit: 24), .subtitle("ilkbahar · yaz", "spring · summer", limit: 36)],
            seconds: 4.5, enter: 1.4, exit: 0.6,
            colors: palette(), uppercase: nil, tags: ["luxe", "lüks", "thin", "ince", "tracking", "aralık", "minimal"],
            symbol: "textformat.abc",
            root: .vstack([
                .text(0, TKStyle(font: .sans(.light), size: 9.5, tracking: 0.34, casing: .upper, shadow: .strong, width: 0.92, lines: 1),
                      TKMotion(TKAnim(.fade, .blur(1.4), .spread(0.5), by: .char, ease: .outQuart, end: 0.95, share: 0.55, order: .center))),
                .text(1, TKStyle(font: .didot(.regular, italic: true), size: 4.8, tracking: 0.02, casing: .asTyped, fill: .accent,
                                 shadow: .strong, width: 0.8, lines: 1),
                      TKMotion(TKAnim(.fade, .move(0, -1), ease: .outCubic, start: 0.55, end: 1))),
            ], spacing: 1.8)),

        // Editoryal italik: büyük Bodoni italik harf harf bulanıktan gelir; altında iki kıl çizgi arasında etiket
        BrollTitleDesign(
            id: "type.luxe-editorial", name: BrollWords("Editoryal italik", "Editorial italic"), category: .typography,
            fields: [.title("Zamansız", "Timeless", limit: 18), .tagline("El yapımı, sınırlı üretim", "Handmade, limited edition", limit: 40)],
            seconds: 4.5, enter: 1.3, exit: 0.6,
            colors: palette(), uppercase: nil, tags: ["luxe", "lüks", "italic", "italik", "bodoni", "editorial", "dergi", "magazine"],
            symbol: "italic",
            root: .vstack([
                .text(0, TKStyle(font: .bodoni(.regular, italic: true), size: 19, tracking: -0.015, leading: 1.0, casing: .asTyped,
                                 width: 0.9, lines: 1),
                      TKMotion(TKAnim(.fade, .blur(1.6), .move(0, -1.5), by: .char, ease: .outQuart, end: 0.85, share: 0.5))),
                .hstack([
                    .rect(w: 6, h: .u(hair), fill: .accent, TKMotion(TKAnim(.scaleX(0, .trailing), ease: .outExpo, start: 0.45, end: 0.95))),
                    .text(1, label(2.7, fill: .text, tracking: 0.36, width: 0.66), TKMotion(TKAnim(.fade, ease: .outCubic, start: 0.5, end: 1))),
                    .rect(w: 6, h: .u(hair), fill: .accent, TKMotion(TKAnim(.scaleX(0, .leading), ease: .outExpo, start: 0.45, end: 0.95))),
                ], spacing: 1.8),
            ], spacing: 1.6)),

        // Couture: iki kıl çizgi ortadan açılır, aralarında geniş aralıklı Didot büyük harfler toplanır
        BrollTitleDesign(
            id: "type.luxe-couture", name: BrollWords("Couture", "Couture"), category: .typography,
            fields: [.title("Gece mavisi", "Midnight blue", limit: 22), .date("Kış defilesi · 2026", "Winter show · 2026", limit: 28)],
            seconds: 4.5, enter: 1.4, exit: 0.6,
            colors: palette(), uppercase: nil, tags: ["luxe", "lüks", "didot", "caps", "büyük harf", "defile", "runway"],
            symbol: "line.3.horizontal",
            root: .vstack([
                .rect(w: .fill, h: .u(hair), fill: .alpha(.text, 0.85),
                      TKMotion(TKAnim(.scaleX(0, .center), ease: .inOutExpo, end: 0.8), exit: TKAnim(.scaleX(0, .center), ease: .inCubic))),
                .text(0, TKStyle(font: .didot(), size: 10.5, tracking: 0.16, leading: 1.08, casing: .upper, width: 0.88, lines: 2),
                      TKMotion(TKAnim(.fade, .spread(0.35), by: .char, ease: .outQuart, start: 0.15, end: 1, share: 0.6, order: .center))),
                .rect(w: .fill, h: .u(hair), fill: .alpha(.text, 0.85),
                      TKMotion(TKAnim(.scaleX(0, .center), ease: .inOutExpo, start: 0.08, end: 0.88), exit: TKAnim(.scaleX(0, .center), ease: .inCubic))),
                .text(1, label(2.7), TKMotion(TKAnim(.fade, .move(0, -0.8), ease: .outCubic, start: 0.6, end: 1))),
            ], spacing: 1.8)),

        // Bölüm no: italik altın numara, dikey kıl çizgi, yanında aralıklı ince başlık çizginin arkasından çıkar
        BrollTitleDesign(
            id: "type.luxe-chapter", name: BrollWords("Bölüm no", "Chapter no."), category: .typography,
            fields: [.number("N° 01", "N° 01", limit: 8), .title("Başlangıç", "The beginning", limit: 28)],
            seconds: 4, enter: 1.2, exit: 0.6,
            colors: palette(), uppercase: nil, tags: ["luxe", "lüks", "chapter", "bölüm", "numara", "number"],
            symbol: "number",
            root: .hstack([
                .text(0, TKStyle(font: .didot(.regular, italic: true), size: 10.5, casing: .asTyped, fill: .accent, shadow: .strong,
                                 width: 0.3, lines: 1),
                      TKMotion(TKAnim(.fade, .move(-2, 0), ease: .outExpo, end: 0.6))),
                .rect(w: .u(hair), h: .fill, fill: .alpha(.text, 0.8),
                      TKMotion(TKAnim(.scaleY(0, .center), ease: .inOutCubic, start: 0.1, end: 0.7), exit: TKAnim(.scaleY(0, .center), ease: .inCubic))),
                .text(1, TKStyle(font: .sans(.light), size: 6.6, tracking: 0.26, leading: 1.2, align: .leading, casing: .upper,
                                 shadow: .strong, width: 0.56, lines: 2),
                      TKMotion(TKAnim(.rise(.leading), ease: .outExpo, start: 0.3, end: 1))),
            ], spacing: 2.4)),

        // İnce çerçeve: kıl çizgi çerçeve soldan çizilir, içinde etiket ve Didot başlık belirir
        BrollTitleDesign(
            id: "type.luxe-frame", name: BrollWords("İnce çerçeve", "Fine frame"), category: .typography,
            fields: [.kicker("Özel seri", "Private edition", limit: 24), .title("Altın saat", "Golden hour", limit: 22)],
            seconds: 4.5, enter: 1.3, exit: 0.6,
            colors: palette(), uppercase: nil, tags: ["luxe", "lüks", "frame", "çerçeve", "border", "kutu"],
            symbol: "rectangle",
            root: .box(.vstack([
                .text(0, label(2.6), TKMotion(TKAnim(.fade, ease: .outCubic, start: 0.45, end: 0.9))),
                .text(1, TKStyle(font: .didot(), size: 11, tracking: 0.1, leading: 1.08, casing: .upper, width: 0.74, lines: 2),
                      TKMotion(TKAnim(.fade, .blur(1.2), .move(0, -1), by: .line, ease: .outQuart, start: 0.35, end: 1, share: 0.7))),
            ], spacing: 1.3),
                       fill: nil, stroke: TKStroke(hair, .accent), corner: 0, pad: 4.6, padY: 3.2,
                       boxMotion: TKMotion(TKAnim(.wipe(.leading), ease: .inOutExpo, end: 0.8)))),

        // Jenerik: aralıklı görev etiketi ve altında Baskerville ad, ikisi de yavaşça yükselir
        BrollTitleDesign(
            id: "type.luxe-credits", name: BrollWords("Jenerik", "Credits"), category: .typography,
            fields: [.role("Görüntü yönetmeni", "Director of photography", limit: 36), .name("Deniz Aksoy", "Dana Ashford", limit: 32)],
            seconds: 3.5, enter: 1.1, exit: 0.6,
            colors: palette(), uppercase: nil, tags: ["luxe", "lüks", "credits", "jenerik", "film", "sinema", "cinema"],
            symbol: "film",
            root: .vstack([
                .text(0, label(2.7), TKMotion(TKAnim(.fade, .move(0, -1), ease: .outCubic, end: 0.7))),
                .text(1, TKStyle(font: .baskerville(), size: 9.6, tracking: 0.01, casing: .asTyped, width: 0.86, lines: 1),
                      TKMotion(TKAnim(.fade, .move(0, -1.4), ease: .outQuart, start: 0.2, end: 1))),
            ], spacing: 1.3)),

        // Alıntı: Baskerville italik satırlar tek tek yükselir, kısa kıl çizgi, altında aralıklı kaynak
        BrollTitleDesign(
            id: "type.luxe-quote", name: BrollWords("Zarif alıntı", "Fine quote"), category: .typography,
            fields: [.text("Az ama özenli: geriye kalan her şey kendiliğinden gelir.", "Less, made with care: everything else follows.", limit: 90),
                     .name("Atölye defteri", "Studio notes", limit: 30)],
            seconds: 5, enter: 1.4, exit: 0.7,
            colors: palette(), uppercase: nil, tags: ["luxe", "lüks", "quote", "alıntı", "söz", "italic", "italik"],
            symbol: "quote.opening",
            root: .vstack([
                .text(0, TKStyle(font: .baskerville(.regular, italic: true), size: 7.2, leading: 1.28, casing: .asTyped, width: 0.72, lines: 4),
                      TKMotion(TKAnim(.rise(.bottom), .fade, by: .line, ease: .outExpo, end: 0.9, share: 0.6))),
                .rect(w: 5, h: .u(hair), fill: .accent, TKMotion(TKAnim(.scaleX(0, .center), ease: .inOutCubic, start: 0.5, end: 0.95))),
                .text(1, label(2.6), TKMotion(TKAnim(.fade, ease: .outCubic, start: 0.6, end: 1))),
            ], spacing: 2.0)),
    ]

    // MARK: Alt bant

    static let lowerThirds: [BrollTitleDesign] = [
        // Kıl çizgi: dikey altın çizgi aşağıdan uzar, yanında Didot ad ve aralıklı görev soldan çıkar
        BrollTitleDesign(
            id: "lower.luxe-hairline", name: BrollWords("Kıl çizgi", "Hairline"), category: .lowerThird,
            fields: [.name("Selin Yıldız", "Selene Hart"), .role("Kreatif direktör", "Creative director")],
            enter: 1.1, exit: 0.6, anchor: .leading, position: CGPoint(x: 0.07, y: 0.19),
            colors: palette(), uppercase: nil, tags: ["luxe", "lüks", "serif", "didot", "minimal", "çizgi", "line"],
            symbol: "person.text.rectangle",
            root: .hstack([
                .rect(w: .u(hair * 1.4), h: .fill, fill: .accent,
                      TKMotion(TKAnim(.scaleY(0, .bottom), ease: .inOutCubic, end: 0.6), exit: TKAnim(.scaleY(0, .top), ease: .inCubic))),
                .vstack([
                    .text(0, TKStyle(font: .didot(), size: 6.8, tracking: 0.005, align: .leading, casing: .asTyped, shadow: .strong,
                                     width: 0.6, lines: 1),
                          TKMotion(TKAnim(.rise(.leading), ease: .outExpo, start: 0.2, end: 0.9))),
                    .text(1, label(2.6, fill: .text, tracking: 0.3, align: .leading, width: 0.6),
                          TKMotion(TKAnim(.fade, .move(-1.2, 0), ease: .outCubic, start: 0.45, end: 1))),
                ], spacing: 0.9, align: .leading),
            ], spacing: 1.9)),

        // İmza: Bodoni italik ad, altında soldan çizilen kıl çizgi ve aralıklı görev
        BrollTitleDesign(
            id: "lower.luxe-signature", name: BrollWords("İmza", "Signature"), category: .lowerThird,
            fields: [.name("Mert Karaca", "Miles Carver"), .role("Kurucu ortak", "Co-founder")],
            enter: 1.1, exit: 0.6, anchor: .leading, position: CGPoint(x: 0.07, y: 0.19),
            colors: palette(), uppercase: nil, tags: ["luxe", "lüks", "italic", "italik", "bodoni", "imza", "signature"],
            symbol: "signature",
            root: .vstack([
                .text(0, TKStyle(font: .bodoni(.regular, italic: true), size: 7.6, align: .leading, casing: .asTyped, shadow: .strong,
                                 width: 0.6, lines: 1),
                      TKMotion(TKAnim(.fade, .blur(1.2), .move(0, -1), by: .char, ease: .outQuart, end: 0.8, share: 0.5))),
                .rect(w: .fill, h: .u(hair), fill: .accent,
                      TKMotion(TKAnim(.scaleX(0, .leading), ease: .inOutExpo, start: 0.2, end: 0.9), exit: TKAnim(.scaleX(0, .trailing), ease: .inCubic))),
                .text(1, label(2.6, fill: .text, tracking: 0.3, align: .leading, width: 0.6),
                      TKMotion(TKAnim(.fade, ease: .outCubic, start: 0.55, end: 1))),
            ], spacing: 1.0, align: .leading)),

        // Plaka: yarı saydam koyu plaka ve altın kıl çerçeve soldan açılır; aralıklı ad, italik görev
        BrollTitleDesign(
            id: "lower.luxe-plaque", name: BrollWords("Zarif plaka", "Fine plaque"), category: .lowerThird,
            fields: [.name("Ece Demir", "Elise Dale"), .role("Mimar", "Architect")],
            enter: 1.1, exit: 0.6, anchor: .leading, position: CGPoint(x: 0.07, y: 0.19),
            colors: palette([.text, .accent, .tone]), uppercase: nil, tags: ["luxe", "lüks", "plate", "plaka", "kutu", "box"],
            symbol: "rectangle.and.text.magnifyingglass",
            root: .box(.vstack([
                .text(0, TKStyle(font: .sans(.medium), size: 6, tracking: 0.12, align: .leading, casing: .upper, shadow: nil,
                                 width: 0.56, lines: 1),
                      TKMotion(TKAnim(.fade, .move(-1.2, 0), ease: .outQuart, start: 0.35, end: 0.95))),
                .text(1, TKStyle(font: .didot(.regular, italic: true), size: 3.8, tracking: 0.02, align: .leading, casing: .asTyped,
                                 fill: .accent, shadow: nil, width: 0.56, lines: 1, floor: true),
                      TKMotion(TKAnim(.fade, ease: .outCubic, start: 0.55, end: 1))),
            ], spacing: 0.8, align: .leading),
                       fill: .alpha(.tone, 0.72), stroke: TKStroke(hair, .alpha(.accent, 0.9)), corner: 0, pad: 2.6, padY: 1.8,
                       shadow: .lift, boxMotion: TKMotion(TKAnim(.wipe(.leading), ease: .inOutExpo, end: 0.75)))),
    ]

    // MARK: Logo

    static let logos: [BrollTitleDesign] = [
        // Amblem: logo bulanıktan netleşir, üstünden ara sıra ışık geçer; altında kıl çizgi ve aralıklı slogan
        BrollTitleDesign(
            id: "logo.luxe-emblem", name: BrollWords("Amblem", "Emblem"), category: .logo,
            fields: [.tagline("1998'den beri el işçiliği", "Crafted by hand since 1998", limit: 40)],
            seconds: 4.5, enter: 1.3, exit: 0.6,
            colors: palette(), uppercase: nil, tags: ["luxe", "lüks", "logo", "amblem", "emblem", "marka", "brand"],
            symbol: "seal",
            root: .vstack([
                .image(height: 14, TKMotion(TKAnim(.fade, .blur(2), .scale(1.06), ease: .outQuart, end: 0.8), loop: [.shine(4.5, 6)])),
                .rect(w: 10, h: .u(hair), fill: .accent, TKMotion(TKAnim(.scaleX(0, .center), ease: .inOutCubic, start: 0.4, end: 0.9))),
                .text(0, label(2.8, fill: .text), TKMotion(TKAnim(.fade, .spread(0.25), by: .char, ease: .outQuart, start: 0.5, end: 1, share: 0.7))),
            ], spacing: 2.2)),
    ]
}
