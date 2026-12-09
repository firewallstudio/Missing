import Foundation
import CoreGraphics

// MARK: - B-roll başlık paketi (Type)
//
// Bu dosya paket ajanının: tasarımlar veri olarak, BrollTitleKit.swift türleriyle (bkz. TITLEKIT.md).
// Tasarımlar yönlere göre BrollTitlePackType*.swift dosyalarında.

enum BrollTitlePackType {
    static let designs: [BrollTitleDesign] = kinetic + editorial + swiss + outline + emphasis + duotone + stickers + tech + neon + cinema + chapters + quotes + endCards + vertical
}


// MARK: - Yazı paketi A: kinetik dar başlıklar ve editoryal serifler

/// Paket içi kısa renk yazımı
func tpC(_ r: Double, _ g: Double, _ b: Double) -> BrollRGBA { BrollRGBA(r: r, g: g, b: b) }
/// Renkli küçük yazı için koyu, sıkı gölge (parlak gökyüzünde de okunur)
let tpDense = TKShadow(blur: 1.5, y: 0.3, opacity: 0.9)

extension BrollTitlePackType {
    // MARK: Kinetik

    static let kinetic: [BrollTitleDesign] = [
        // Darbe satırlar: etiket hapı fırlar, ağır dar satırlar eğik ve aşmalı olarak çizginin arkasından çıkar
        BrollTitleDesign(
            id: "type.slam-lines", name: BrollWords("Darbe satırlar", "Slam lines"), category: .typography,
            fields: [.label("Yeni sezon", "New season", limit: 20), .title("Dağlarda bir hafta", "One week in the hills")],
            enter: 1.1, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(1, 0.84, 0.1), tone: tpC(0.06, 0.06, 0.07), slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["kinetic", "kinetik", "condensed", "dar", "overshoot"], symbol: "text.line.first.and.arrowtriangle.forward",
            exitAll: nil,
            root: .vstack([
                .box(.text(0, TKStyle(font: .sans(.heavy), size: 3.4, tracking: 0.14, casing: .upper, fill: .tone, shadow: nil, floor: true)),
                     fill: .accent, corner: 0, pad: 1.4, padY: 0.7,
                     boxMotion: TKMotion(TKAnim(.scaleX(0, .leading), ease: .outExpo, end: 0.35)),
                     TKMotion(TKAnim(.fade, end: 0.2), exit: TKAnim(.scaleX(0, .trailing), .fade, ease: .inExpo, end: 0.5))),
                .text(1, TKStyle(font: .narrow(.black), size: 17, tracking: -0.02, leading: 0.9, shadow: .strong, width: 0.92, lines: 3),
                      TKMotion(TKAnim(.rise(.bottom), .skew(-14), by: .line, ease: .outBack, start: 0.15, end: 0.95, share: 0.6),
                               exit: TKAnim(.rise(.top), by: .line, ease: .inExpo, share: 0.7, order: .reverse))),
            ], spacing: 1.6)),

        // Yakın vuruş: tek kelime büyükten bulanık çarpar, altında renkli şerit sağdan açılır
        BrollTitleDesign(
            id: "type.punch-zoom", name: BrollWords("Yakın vuruş", "Punch zoom"), category: .typography,
            fields: [.title("Şimdi", "Now", limit: 14), .tagline("Festival bu akşam başlıyor", "The festival starts tonight", limit: 40)],
            enter: 0.9, exit: 0.45,
            colors: BrollTitleColors(accent: tpC(1, 0.25, 0.35), tone: tpC(1, 1, 1), slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["zoom", "punch", "vuruş", "impact"], symbol: "arrow.up.left.and.arrow.down.right",
            exitAll: nil,
            root: .vstack([
                .text(0, TKStyle(font: .condensed(.heavy), size: 30, tracking: -0.03, leading: 0.9, shadow: .strong, width: 0.92, lines: 1),
                      TKMotion(TKAnim(.scale(2.6), .blur(3), .fade, ease: .outExpo, end: 0.55),
                               exit: TKAnim(.scale(1.6), .blur(3), .fade, ease: .inExpo))),
                .box(.text(1, TKStyle(font: .sans(.bold), size: 4.2, tracking: 0.02, fill: .tone, shadow: nil, width: 0.8, lines: 1, floor: true),
                           TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: 0.55, end: 1))),
                     fill: .accent, pad: 1.6, padY: 0.8, skew: -10,
                     boxMotion: TKMotion(TKAnim(.scaleX(0, .trailing), ease: .outExpo, start: 0.35, end: 0.8)),
                     TKMotion(exit: TKAnim(.scaleX(0, .leading), ease: .inExpo, end: 0.6))),
            ], spacing: 1.4)),

        // Karşı kayış: iki satır karşı yönlerden eğik kayar, ikincisi kontur
        BrollTitleDesign(
            id: "type.counter-slide", name: BrollWords("Karşı kayış", "Counter slide"), category: .typography,
            fields: [.title("Hızlı", "Fast", limit: 18), .subtitle("ve özgür", "and free", limit: 18)],
            enter: 0.9, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(0.3, 0.95, 0.75)),
            uppercase: true, tags: ["slide", "kayma", "outline", "kontur", "sport"], symbol: "arrow.left.arrow.right",
            exitAll: nil,
            root: .vstack([
                .text(0, TKStyle(font: .narrow(.black), size: 18, tracking: -0.01, leading: 0.9, shadow: .strong, width: 0.9, lines: 1),
                      TKMotion(TKAnim(.move(-90, 0), .skew(-24), .fade, ease: .outExpo, end: 0.75),
                               exit: TKAnim(.move(90, 0), .skew(24), .fade, ease: .inExpo))),
                .text(1, TKStyle(font: .narrow(.black), size: 18, tracking: -0.01, leading: 0.9, fill: .accent,
                                 shadow: tpDense, width: 0.9, lines: 1),
                      TKMotion(TKAnim(.move(90, 0), .skew(24), .fade, ease: .outExpo, start: 0.15, end: 0.9),
                               exit: TKAnim(.move(-90, 0), .skew(-24), .fade, ease: .inExpo))),
            ], spacing: -1.6)),

        // Harf yağmuru: harfler rastgele sırayla yukarıdan düşüp zıplar, çıkışta aşağı dökülür
        BrollTitleDesign(
            id: "type.letter-drop", name: BrollWords("Harf yağmuru", "Letter drop"), category: .typography,
            fields: [.title("Kış tatili", "Winter break", limit: 22), .subtitle("Ocak ayı boyunca", "All through January", limit: 34)],
            enter: 1.3, exit: 0.6,
            colors: BrollTitleColors(accent: tpC(0.55, 0.8, 1)),
            uppercase: true, tags: ["bounce", "zıplama", "drop", "playful"], symbol: "arrow.down.to.line",
            exitAll: nil,
            root: .vstack([
                .text(0, TKStyle(font: .impact, size: 19, tracking: 0.01, leading: 0.95, shadow: .soft, width: 0.9, lines: 2),
                      TKMotion(TKAnim(.move(0, 22), .rotate(10), .fade, by: .char, ease: .outBounce, end: 0.85, share: 0.45, order: .random),
                               exit: TKAnim(.move(0, -26), .rotate(-14), .fade, by: .char, ease: .inQuart, share: 0.5, order: .random))),
                .text(1, TKStyle(font: .sans(.semibold), size: 3.8, tracking: 0.3, casing: .upper, fill: .text, shadow: .strong, floor: true),
                      TKMotion(TKAnim(.fade, .move(0, 1.5), ease: .outCubic, start: 0.7, end: 1),
                               exit: TKAnim(.fade, ease: .inCubic, end: 0.4))),
            ], spacing: 1.4)),

        // Ekolayzır harfler: DIN harfler aşağıdan yaylanarak boy atar, altında çubuklar sırayla zıplar
        BrollTitleDesign(
            id: "type.equalizer", name: BrollWords("Ekolayzır harfler", "Equalizer letters"), category: .typography,
            fields: [.title("Gece sesleri", "Night sounds", limit: 20), .subtitle("Canlı set · 22:00", "Live set · 10 pm", limit: 30)],
            enter: 1.2, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(0.75, 0.45, 1)),
            uppercase: true, tags: ["music", "müzik", "equalizer", "bars", "çubuk"], symbol: "waveform",
            exitAll: nil,
            root: .vstack([
                .hstack([4.0, 7.5, 5.0, 9.0, 6.0, 8.0, 4.5].map { h in
                    TKNode.rect(w: 1.6, h: .u(h), fill: .accent, corner: 0.4)
                }, spacing: 0.7, align: .trailing,
                TKMotion(TKAnim(.scaleY(0, .bottom), by: .char, ease: .outBackStrong, end: 0.7, share: 0.4, order: .random),
                         exit: TKAnim(.scaleY(0, .bottom), ease: .inCubic))),
                .text(0, TKStyle(font: TKFont.din.fixed, size: 24, tracking: 0.01, leading: 0.92, shadow: .strong, width: 0.9, lines: 2),
                      TKMotion(TKAnim(.scaleY(0, .bottom), by: .word, ease: .outBackStrong, start: 0.15, end: 0.9, share: 0.7),
                               exit: TKAnim(.rise(.bottom), ease: .inExpo))),
                .text(1, TKStyle(font: TKFont.din.fixed, size: 4.6, tracking: 0.22, casing: .upper, fill: .text, shadow: tpDense, floor: true),
                      TKMotion(TKAnim(.wipe(.leading), ease: .outCubic, start: 0.6, end: 1),
                               exit: TKAnim(.wipe(.trailing), ease: .inCubic, end: 0.5))),
            ], spacing: 1.2)),

        // Sonsuz bant: iki tam genişlik şerit karşılıklı açılır, iri yazılar içinde akar
        BrollTitleDesign(
            id: "type.endless-band", name: BrollWords("Sonsuz bant", "Endless band"), category: .typography,
            fields: [.title("Yaz indirimi başladı", "Summer sale is on", limit: 30), .subtitle("Bütün hafta sonu", "All weekend long", limit: 30)],
            seconds: 5, enter: 0.8, exit: 0.5, fullWidth: true,
            colors: BrollTitleColors(text: tpC(0.06, 0.06, 0.07), accent: tpC(1, 0.85, 0.15), tone: tpC(0.06, 0.06, 0.07), slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["marquee", "kayan", "band", "şerit", "ticker", "full width"], symbol: "text.line.first.and.arrowtriangle.forward",
            exitAll: nil,
            root: .vstack([
                .box(.text(0, TKStyle(font: .condensed(.heavy), size: 10, tracking: 0, casing: .user, fill: .text, shadow: nil, width: 1, lines: 1),
                           TKMotion(loop: [.marquee(16)])),
                     fill: .accent, pad: 0, padY: 1.2, shadow: .lift,
                     TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, end: 0.75), exit: TKAnim(.wipe(.trailing), ease: .inExpo))),
                .box(.text(1, TKStyle(font: .condensed(.heavy), size: 7, tracking: 0.04, casing: .user, fill: .white, shadow: nil, width: 1, lines: 1),
                           TKMotion(loop: [.marquee(28)])),
                     fill: .tone, pad: 0, padY: 1.0,
                     TKMotion(TKAnim(.wipe(.trailing), ease: .outExpo, start: 0.2, end: 1), exit: TKAnim(.wipe(.leading), ease: .inExpo))),
            ], spacing: 0)),
    ]

    // MARK: Editoryal serif

    static let editorial: [BrollTitleDesign] = [
        // Serif ve grotesk: italik Didot satırı bulanıktan gelir, altında iri grotesk büyük harfler maskeyle yükselir
        BrollTitleDesign(
            id: "type.serif-sans", name: BrollWords("Serif ve grotesk", "Serif meets sans"), category: .typography,
            fields: [.kicker("sokakların", "the taste of", limit: 24), .title("Lezzeti", "Streets", limit: 20)],
            enter: 1.2, exit: 0.55,
            colors: BrollTitleColors(accent: tpC(1, 0.62, 0.38)),
            uppercase: true, tags: ["serif", "editorial", "pairing", "italic", "italik", "food", "yemek"], symbol: "textformat.abc",
            exitAll: TKAnim(.fade, .blur(1.5), ease: .inCubic),
            root: .vstack([
                .text(0, TKStyle(font: .bodoni(.bold, italic: true), size: 11, tracking: 0, leading: 1, casing: .asTyped, fill: .accent,
                                 shadow: tpDense, width: 0.8, lines: 1),
                      TKMotion(TKAnim(.fade, .blur(2), .move(-4, 0), by: .word, ease: .outQuart, end: 0.7, share: 0.7))),
                .text(1, TKStyle(font: .grotesk(.black), size: 22, tracking: -0.04, leading: 0.9, shadow: .strong, width: 0.92, lines: 1),
                      TKMotion(TKAnim(.rise(.bottom), by: .char, ease: .outExpo, start: 0.2, end: 1, share: 0.55))),
            ], spacing: -1.2)),

        // Dergi: sola dayalı üst etiket, iri Bodoni başlık satır satır, ince çizgi ve italik alt satır
        BrollTitleDesign(
            id: "type.magazine", name: BrollWords("Dergi", "Magazine"), category: .typography,
            fields: [.kicker("Sayı 12 · Ekim", "Issue 12 · October", limit: 26), .title("Ağır ateşte pişen şehir", "A city cooked on low heat", limit: 44),
                     .subtitle("Bir sokak lezzetleri rehberi", "A field guide to street food", limit: 44)],
            enter: 1.3, exit: 0.55, anchor: .leading, position: CGPoint(x: 0.07, y: 0.5),
            colors: BrollTitleColors(accent: tpC(0.95, 0.35, 0.25)),
            uppercase: false, tags: ["editorial", "magazine", "dergi", "serif", "bodoni"], symbol: "newspaper",
            exitAll: TKAnim(.fade, .move(-3, 0), ease: .inCubic),
            root: .vstack([
                .hstack([
                    .rect(w: 3, h: 0.5, fill: .accent, TKMotion(TKAnim(.scaleX(0, .leading), ease: .outExpo, end: 0.4))),
                    .text(0, TKStyle(font: .sans(.bold), size: 3.2, tracking: 0.28, align: .leading, casing: .upper, fill: .text,
                                     shadow: .strong, width: 0.5, lines: 1, floor: true),
                          TKMotion(TKAnim(.wipe(.leading), ease: .outCubic, start: 0.1, end: 0.55))),
                ], spacing: 1.2),
                .text(1, TKStyle(font: .bodoni(.bold), size: 15, tracking: -0.015, leading: 0.98, align: .leading, shadow: .strong,
                                 width: 0.62, lines: 3),
                      TKMotion(TKAnim(.rise(.bottom), .blur(0.8), by: .line, ease: .outQuart, start: 0.15, end: 0.9, share: 0.6))),
                .rect(w: 44, h: 0.25, fill: .text.opacity(0.85),
                      TKMotion(TKAnim(.scaleX(0, .leading), ease: .inOutCubic, start: 0.45, end: 1))),
                .text(2, TKStyle(font: .georgia(.regular, italic: true), size: 5, align: .leading, casing: .asTyped, shadow: .strong,
                                 width: 0.55, lines: 2),
                      TKMotion(TKAnim(.fade, .move(0, 1.2), ease: .outCubic, start: 0.6, end: 1))),
            ], spacing: 1.6, align: .leading)),

        // Ve işareti: dev italik & arkada döner, iki kelime iki yandan bulanık gelir
        BrollTitleDesign(
            id: "type.ampersand", name: BrollWords("Ve işareti", "Ampersand"), category: .typography,
            fields: [.title("Tuz", "Salt", limit: 16), .subtitle("Biber", "Pepper", limit: 16)],
            enter: 1.2, exit: 0.55,
            colors: BrollTitleColors(accent: tpC(0.95, 0.72, 0.35)),
            uppercase: false, tags: ["ampersand", "serif", "pair", "ikili", "editorial"], symbol: "character",
            exitAll: TKAnim(.fade, .scale(0.94), ease: .inCubic),
            root: .layer([
                .fixed(BrollWords("&"), TKStyle(font: .bodoni(.regular, italic: true).fixed, size: 56, casing: .asTyped, fill: .accent,
                                                 shadow: .soft, width: 0.8, lines: 1),
                       TKMotion(TKAnim(.scale(0.3), .rotate(-40), .fade, ease: .outBack, end: 0.7))),
                .vstack([
                    .text(0, TKStyle(font: .didot(.bold), size: 17, tracking: -0.01, leading: 1, casing: .user, shadow: .strong, width: 0.6, lines: 1),
                          TKMotion(TKAnim(.move(-14, 0), .blur(2), .fade, ease: .outQuart, start: 0.2, end: 0.9))).offset(-14, 0),
                    .text(1, TKStyle(font: .didot(.bold), size: 17, tracking: -0.01, leading: 1, casing: .user, shadow: .strong, width: 0.6, lines: 1),
                          TKMotion(TKAnim(.move(14, 0), .blur(2), .fade, ease: .outQuart, start: 0.3, end: 1))).offset(14, 0),
                ], spacing: 14),
            ])),

        // Yavaş serif: Big Caslon kelimeleri geniş aralıktan bulanık toplanır, sonra hafifçe süzülür
        BrollTitleDesign(
            id: "type.slow-serif", name: BrollWords("Yavaş serif", "Slow serif"), category: .typography,
            fields: [.title("Sonbahar ışığı", "Autumn light", limit: 30), .subtitle("Kuzey Ege · Ekim", "Northern coast · October", limit: 36)],
            seconds: 5, enter: 1.4, exit: 0.8,
            colors: BrollTitleColors(text: tpC(1, 0.96, 0.9), accent: tpC(0.95, 0.78, 0.5)),
            uppercase: false, tags: ["serif", "slow", "yavaş", "elegant", "zarif", "caslon"], symbol: "leaf",
            exitAll: TKAnim(.fade, .blur(2), .move(0, 2), ease: .inCubic),
            root: .vstack([
                .text(0, TKStyle(font: .caslon(), size: 16, tracking: -0.01, leading: 1, shadow: tpDense, width: 0.88),
                      TKMotion(TKAnim(.fade, .blur(3), .spread(0.9), .move(0, -2), by: .word, ease: .outQuart, end: 0.9, share: 0.85),
                               loop: [.float(0.5, 5)])),
                .text(1, TKStyle(font: .charter(.bold, italic: true), size: 5, tracking: 0.04, casing: .asTyped, fill: .text,
                                 shadow: tpDense, width: 0.7),
                      TKMotion(TKAnim(.fade, .blur(1.2), ease: .outCubic, start: 0.55, end: 1))),
            ], spacing: 1.4)),
    ]
}

// MARK: - İsviçre / minimal ve kontur

extension BrollTitlePackType {
    // MARK: İsviçre / minimal

    static let swiss: [BrollTitleDesign] = [
        // Dizin: büyük DIN numara, yanında çizgi açılır, grotesk başlık ve küçük harfli alt satır maskeyle yükselir
        BrollTitleDesign(
            id: "type.swiss-index", name: BrollWords("Dizin", "Index"), category: .typography,
            fields: [.number("01", "01", limit: 3), .title("Malzemeler", "Ingredients", limit: 28),
                     .subtitle("Dört kişilik, kırk dakika", "Serves four, forty minutes", limit: 40)],
            enter: 1.1, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.5),
            colors: BrollTitleColors(accent: tpC(1, 0.3, 0.2)),
            uppercase: false, tags: ["swiss", "isviçre", "minimal", "grid", "number", "numara", "chapter"], symbol: "list.number",
            exitAll: nil,
            root: .hstack([
                .text(0, TKStyle(font: TKFont.din.fixed, size: 32, tracking: -0.02, leading: 0.9, align: .leading, fill: .accent,
                                 shadow: tpDense, width: 0.3, lines: 1),
                      TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, end: 0.6), exit: TKAnim(.rise(.top), ease: .inExpo, start: 0.3))),
                .vstack([
                    .rect(w: 66, h: 0.3, fill: .text, shadow: .soft,
                          TKMotion(TKAnim(.scaleX(0, .leading), ease: .inOutExpo, start: 0.05, end: 0.6),
                                   exit: TKAnim(.scaleX(0, .trailing), ease: .inExpo, end: 0.7))),
                    .text(1, TKStyle(font: .grotesk(.medium), size: 14, tracking: -0.035, leading: 1, align: .leading, shadow: .strong,
                                     width: 0.55, lines: 2),
                          TKMotion(TKAnim(.rise(.bottom), by: .line, ease: .outExpo, start: 0.3, end: 0.9, share: 0.7),
                                   exit: TKAnim(.rise(.bottom), ease: .inExpo, end: 0.8))),
                    .text(2, TKStyle(font: .grotesk(.regular), size: 3.6, tracking: 0.12, align: .leading, casing: .upper, shadow: .strong,
                                     width: 0.55, lines: 2, floor: true),
                          TKMotion(TKAnim(.rise(.top), ease: .outExpo, start: 0.5, end: 1), exit: TKAnim(.fade, ease: .inCubic, end: 0.5))),
                ], spacing: 1.6, align: .leading),
            ], spacing: 3, align: .leading)),

        // Nokta: küçük harfli sıkı grotesk, harfler aşağıdan yükselir, sonda renkli nokta vurur
        BrollTitleDesign(
            id: "type.full-stop", name: BrollWords("Nokta", "Full stop"), category: .typography,
            fields: [.title("yavaşla", "slow down", limit: 20)],
            enter: 1.0, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(1, 0.35, 0.3)),
            uppercase: nil, tags: ["swiss", "minimal", "lowercase", "küçük harf", "period", "nokta"], symbol: "smallcircle.filled.circle",
            exitAll: nil,
            root: .hstack([
                .text(0, TKStyle(font: .grotesk(.bold), size: 28, tracking: -0.055, leading: 0.95, casing: .lower, shadow: .strong,
                                 width: 0.85, lines: 2),
                      TKMotion(TKAnim(.rise(.bottom), by: .char, ease: .outExpo, end: 0.75, share: 0.5),
                               exit: TKAnim(.rise(.top), by: .char, ease: .inExpo, share: 0.6))),
                .ellipse(w: 4.8, h: 4.8, fill: .accent, shadow: .soft,
                         TKMotion(TKAnim(.scale(0), ease: .outBackStrong, start: 0.65, end: 1),
                                  exit: TKAnim(.scale(0), ease: .inExpo, start: 0.4))),
            ], spacing: 0.6, align: .trailing)),

        // Orta çizgi: çizgi ortadan iki yana açılır, başlık çizginin üstünden yükselir, alt satır altından iner
        BrollTitleDesign(
            id: "type.center-rule", name: BrollWords("Orta çizgi", "Center rule"), category: .typography,
            fields: [.title("Kuzey ışıkları", "Northern lights", limit: 30), .subtitle("Dört gece, bir rota", "Four nights, one route", limit: 36)],
            enter: 1.1, exit: 0.6,
            colors: BrollTitleColors(accent: tpC(0.55, 0.9, 1)),
            uppercase: true, tags: ["swiss", "minimal", "line", "çizgi", "clean", "sade"], symbol: "minus",
            exitAll: nil,
            root: .vstack([
                .text(0, TKStyle(font: .grotesk(.medium), size: 13, tracking: 0.08, leading: 1, shadow: .strong, width: 0.9, lines: 2),
                      TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: 0.35, end: 1), exit: TKAnim(.rise(.bottom), ease: .inExpo, end: 0.75))),
                .rect(w: .fill, h: 0.3, fill: .accent, shadow: .soft,
                      TKMotion(TKAnim(.scaleX(0, .center), ease: .inOutExpo, end: 0.5), exit: TKAnim(.scaleX(0, .center), ease: .inExpo, start: 0.3))),
                .text(1, TKStyle(font: .grotesk(.medium), size: 4, tracking: 0.36, casing: .upper, shadow: .strong, width: 0.8, lines: 1, floor: true),
                      TKMotion(TKAnim(.rise(.top), ease: .outExpo, start: 0.45, end: 1), exit: TKAnim(.rise(.top), ease: .inExpo, end: 0.75))),
            ], spacing: 1.8)),

        // Çerçeve etiket: ince çerçeve iki köşeden çizilir, üst kenara oturan etiket ve iri başlık bulanıktan netleşir
        BrollTitleDesign(
            id: "type.frame-label", name: BrollWords("Çerçeve etiket", "Frame label"), category: .typography,
            fields: [.label("Belgesel", "Documentary", limit: 18), .title("Tuzun yolu", "The salt road", limit: 30)],
            enter: 1.2, exit: 0.55,
            colors: BrollTitleColors(accent: tpC(1, 0.82, 0.3), tone: tpC(0.06, 0.06, 0.07), slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["frame", "çerçeve", "minimal", "border", "documentary"], symbol: "rectangle",
            exitAll: TKAnim(.fade, .scale(0.97), ease: .inCubic),
            root: .vstack([
                .box(.text(0, TKStyle(font: .grotesk(.bold), size: 3.2, tracking: 0.3, casing: .upper, fill: .tone, shadow: nil, floor: true)),
                     fill: .accent, pad: 1.4, padY: 0.6,
                     TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: 0.35, end: 0.8))),
                .layer([
                    .rect(w: .fill, h: .fill, fill: nil, stroke: TKStroke(0.3, .text), shadow: .soft,
                          TKMotion(TKAnim(.wipe(.leading), ease: .inOutExpo, end: 0.6))),
                    .text(1, TKStyle(font: .grotesk(.bold), size: 12, tracking: 0.02, leading: 1, shadow: .strong, width: 0.8, lines: 2),
                          TKMotion(TKAnim(.fade, .blur(2.5), .scale(1.08), ease: .outQuart, start: 0.4, end: 1))),
                ], pad: 5, padY: 3.4),
            ], spacing: -1.2)),

        // Bilgi sütunları: üç sütun, ince ayraçlar, küçük başlıklar ve değerler sırayla aşağıdan gelir
        BrollTitleDesign(
            id: "type.info-columns", name: BrollWords("Bilgi sütunları", "Info columns"), category: .typography,
            fields: [.place("Kapadokya", "High desert", limit: 16), .date("12 Mayıs", "May 12", limit: 14), .kicker("05:40", "5:40 am", limit: 10)],
            enter: 1.1, exit: 0.5, position: CGPoint(x: 0.5, y: 0.2),
            colors: BrollTitleColors(accent: tpC(1, 0.75, 0.3)),
            uppercase: false, tags: ["info", "bilgi", "columns", "sütun", "swiss", "location", "date"], symbol: "rectangle.split.3x1",
            exitAll: TKAnim(.fade, .move(0, -2), ease: .inCubic),
            root: .hstack([
                tpColumn(BrollWords("YER", "PLACE"), 0, delay: 0.1),
                .rect(w: 0.3, h: .fill, fill: .accent, shadow: .soft, TKMotion(TKAnim(.scaleY(0, .center), ease: .outExpo, start: 0.2, end: 0.7))),
                tpColumn(BrollWords("TARİH", "DATE"), 1, delay: 0.25),
                .rect(w: 0.3, h: .fill, fill: .accent, shadow: .soft, TKMotion(TKAnim(.scaleY(0, .center), ease: .outExpo, start: 0.35, end: 0.85))),
                tpColumn(BrollWords("SAAT", "TIME"), 2, delay: 0.4),
            ], spacing: 4, align: .center)),
    ]

    /// Bilgi sütunu: küçük sabit başlık ve kullanıcının değeri
    static func tpColumn(_ head: BrollWords, _ field: Int, delay: Double) -> TKNode {
        .vstack([
            .fixed(head, TKStyle(font: .grotesk(.bold), size: 2.8, tracking: 0.32, align: .leading, casing: .upper, fill: .text.opacity(0.85),
                                 shadow: tpDense, width: 0.3, lines: 1, floor: true),
                   TKMotion(TKAnim(.fade, ease: .outCubic, start: delay, end: delay + 0.4))),
            .text(field, TKStyle(font: .grotesk(.medium), size: 8, tracking: -0.02, leading: 1, align: .leading, shadow: .strong,
                                 width: 0.3, lines: 1),
                  TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: delay + 0.1, end: delay + 0.6))),
        ], spacing: 1, align: .leading)
    }

    // MARK: Kontur

    static let outline: [BrollTitleDesign] = [
        // Kontur kulesi: beş kopya üst üste, ortada dolu; kopyalar ortadan dışa doğru çizginin arkasından çıkar
        BrollTitleDesign(
            id: "type.outline-tower", name: BrollWords("Kontur kulesi", "Outline tower"), category: .typography,
            fields: [.title("Deniz", "Ocean", limit: 14)],
            enter: 1.2, exit: 0.6,
            colors: BrollTitleColors(accent: tpC(0.2, 0.6, 1)),
            uppercase: true, tags: ["outline", "kontur", "stack", "yığın", "repeat", "tekrar"], symbol: "square.stack.3d.up",
            exitAll: nil,
            root: .vstack([
                tpTowerCopy(0.55), tpTowerCopy(0.85),
                .text(0, TKStyle(font: .narrow(.black), size: 13, tracking: 0.02, leading: 0.88, fill: .text, shadow: .strong, width: 0.8, lines: 1)),
                tpTowerCopy(0.85), tpTowerCopy(0.55),
            ], spacing: -0.4,
            TKMotion(TKAnim(.rise(.bottom), by: .word, ease: .outExpo, end: 1, share: 0.55, order: .center),
                     exit: TKAnim(.rise(.top), by: .word, ease: .inExpo, share: 0.6, order: .center))),
        ),

        // Dolan harfler: önce içi boş harfler aralıktan toplanır, sonra dolgu soldan sağa akar
        BrollTitleDesign(
            id: "type.fill-reveal", name: BrollWords("Dolan harfler", "Fill reveal"), category: .typography,
            fields: [.title("Gün doğumu", "Sunrise", limit: 20), .subtitle("06:12 · Doğu yamacı", "6:12 am · East ridge", limit: 30)],
            enter: 1.4, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(1, 0.7, 0.25)),
            uppercase: true, tags: ["outline", "kontur", "fill", "dolgu", "wipe"], symbol: "character.textbox",
            exitAll: TKAnim(.fade, .blur(1.5), ease: .inCubic),
            root: .vstack([
                .layer([
                    .text(0, TKStyle(font: .sans(.black), size: 18, tracking: 0.01, leading: 0.95, fill: nil, stroke: TKStroke(0.022, .text),
                                     shadow: .strong, width: 0.9, lines: 2),
                          TKMotion(TKAnim(.fade, .spread(0.35), by: .char, ease: .outQuart, end: 0.5, share: 0.8, order: .center))),
                    .text(0, TKStyle(font: .sans(.black), size: 18, tracking: 0.01, leading: 0.95, fill: .gradient(.accent, .text, 0),
                                     shadow: .strong, width: 0.9, lines: 2),
                          TKMotion(TKAnim(.wipe(.leading), ease: .inOutCubic, start: 0.45, end: 1))),
                ]),
                .text(1, TKStyle(font: .sans(.semibold), size: 3.8, tracking: 0.26, casing: .upper, shadow: .strong, width: 0.8, lines: 1, floor: true),
                      TKMotion(TKAnim(.fade, .move(0, 1.2), ease: .outCubic, start: 0.7, end: 1))),
            ], spacing: 1.2)),

        // Retro ofset: dolu yazının arkasından renkli kontur kopyası kayar ve kaymış hâlde kalır
        BrollTitleDesign(
            id: "type.offset-retro", name: BrollWords("Ofset retro", "Offset retro"), category: .typography,
            fields: [.title("Plaj günleri", "Beach days", limit: 22)],
            enter: 1.0, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(1, 0.4, 0.55)),
            uppercase: true, tags: ["retro", "offset", "ofset", "outline", "shadow", "gölge"], symbol: "square.on.square",
            exitAll: nil,
            root: .layer([
                .text(0, TKStyle(font: .futura(.heavy), size: 17, tracking: 0.01, leading: 0.95, fill: nil, stroke: TKStroke(0.05, .accent),
                                 shadow: tpDense, width: 0.88, lines: 2),
                      TKMotion(TKAnim(.move(-2.8, 2.8), .fade, ease: .outBack, start: 0.4, end: 1),
                               exit: TKAnim(.move(-2.8, 2.8), .fade, ease: .inCubic, end: 0.5))).offset(2.8, -2.8),
                .text(0, TKStyle(font: .futura(.heavy), size: 17, tracking: 0.01, leading: 0.95, shadow: .strong, width: 0.88, lines: 2),
                      TKMotion(TKAnim(.scale(0.5), .fade, by: .line, ease: .outBackStrong, end: 0.55, share: 0.7),
                               exit: TKAnim(.scale(0.85), .fade, ease: .inCubic, start: 0.3))),
            ])),

        // Hız izi: dolu kelime soldan fırlar, arkasında üç kontur kopyası iz gibi kalır ve sırayla yerine oturur
        BrollTitleDesign(
            id: "type.speed-trail", name: BrollWords("Hız izi", "Speed trail"), category: .typography,
            fields: [.title("Son tur", "Final lap", limit: 14)],
            enter: 1.0, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(1, 0.78, 0.15)),
            uppercase: true, tags: ["outline", "kontur", "speed", "hız", "trail", "iz", "sport", "spor"], symbol: "hare",
            exitAll: nil,
            root: .hstack([
                .vstack([
                    .rect(w: 9, h: 0.9, fill: .accent, corner: 0.45, shadow: .soft),
                    .rect(w: 14, h: 0.9, fill: .accent, corner: 0.45, shadow: .soft),
                    .rect(w: 6, h: 0.9, fill: .accent, corner: 0.45, shadow: .soft),
                ], spacing: 1.6, align: .trailing,
                TKMotion(TKAnim(.scaleX(0, .trailing), by: .char, ease: .outExpo, start: 0.45, end: 1, share: 0.6),
                         exit: TKAnim(.scaleX(0, .leading), ease: .inExpo, end: 0.5))),
                .layer([
                    tpTrailCopy(-27, 0.35, 0.3), tpTrailCopy(-18, 0.6, 0.2), tpTrailCopy(-9, 0.9, 0.1),
                    .text(0, TKStyle(font: .narrow(.black), size: 20, tracking: 0.0, leading: 0.9, shadow: .strong, width: 0.7, lines: 2),
                          TKMotion(TKAnim(.move(-60, 0), .skew(-20), .fade, ease: .outExpo, end: 0.6),
                                   exit: TKAnim(.move(70, 0), .skew(-20), .fade, ease: .inExpo, start: 0.2))),
                ]),
            ], spacing: 2.4, align: .center)),

        // Boş ve dolu: kelimeler sırayla bir dolu bir içi boş, her biri eğikten yerine oturur
        BrollTitleDesign(
            id: "type.hollow-words", name: BrollWords("Boş ve dolu", "Hollow words"), category: .typography,
            fields: [.title("Koş, dinlen, tekrar koş", "Run, rest, run again", limit: 36)],
            enter: 1.1, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(1, 1, 1)),
            uppercase: true, tags: ["outline", "kontur", "alternate", "sport", "spor"], symbol: "textformat",
            exitAll: nil,
            root: .text(0, TKStyle(font: .narrow(.black), size: 15, tracking: 0.0, leading: 0.95, stroke: TKStroke(0.022, .text),
                                   shadow: .strong, width: 0.9, lines: 3, accentWords: .odd, accentFill: .text.opacity(0)),
                        TKMotion(TKAnim(.rise(.bottom), .skew(-12), by: .word, ease: .outBack, end: 0.9, share: 0.5),
                                 exit: TKAnim(.rise(.top), by: .word, ease: .inExpo, share: 0.6)))),
    ]

    /// Hız izi kopyası: girişte kelimenin peşinden gelen kontur hayalet, giriş bitmeden kelimenin içine toplanıp kaybolur
    static func tpTrailCopy(_ x: CGFloat, _ a: Double, _ delay: Double) -> TKNode {
        TKNode.text(0, TKStyle(font: .narrow(.black), size: 20, tracking: 0.0, leading: 0.9, fill: nil, stroke: TKStroke(0.03, .accent.opacity(a)),
                               shadow: tpDense, width: 0.7, lines: 2),
                    TKMotion(TKAnim(.move(-x, 0), .skew(-20), .fade, ease: .outExpo, start: delay * 0.5, end: 0.45 + delay),
                             then: TKAnim(.move(-x, 0), .fade, ease: .inOutCubic, start: 0.45 + delay, end: 0.8 + delay))).offset(x, 0)
    }

    static func tpTowerCopy(_ a: Double) -> TKNode {
        .text(0, TKStyle(font: .narrow(.black), size: 13, tracking: 0.02, leading: 0.88, fill: nil, stroke: TKStroke(0.04, .accent.opacity(a)),
                         shadow: tpDense, width: 0.8, lines: 1))
    }
}

// MARK: - Vurgulu kelime ve iki renk

extension BrollTitlePackType {
    // MARK: Vurgu

    static let emphasis: [BrollTitleDesign] = [
        // Fosforlu kalem: üst satır gelir, anahtar kelimenin altına eğik renkli şerit kalem gibi çekilir
        BrollTitleDesign(
            id: "type.marker-word", name: BrollWords("Fosforlu kalem", "Marker word"), category: .typography,
            fields: [.text("Bu tarifin sırrı", "The secret to this recipe is", limit: 40), .title("sabır", "patience", limit: 18)],
            enter: 1.2, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(1, 0.88, 0.2), tone: tpC(0.07, 0.07, 0.08), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["highlight", "vurgu", "marker", "kalem", "keyword", "social"], symbol: "highlighter",
            exitAll: nil,
            root: .vstack([
                .text(0, TKStyle(font: .sans(.bold), size: 9, tracking: -0.01, leading: 1.05, shadow: .strong, width: 0.85, lines: 2),
                      TKMotion(TKAnim(.fade, .move(0, -2), by: .word, ease: .outCubic, end: 0.45, share: 0.6),
                               exit: TKAnim(.fade, .move(0, 2), ease: .inCubic, start: 0.3))),
                .box(.text(1, TKStyle(font: .sans(.black), size: 17, tracking: -0.03, leading: 0.95, fill: .tone, shadow: nil, width: 0.8, lines: 1),
                           TKMotion(TKAnim(.fade, .scale(0.9), ease: .outBack, start: 0.6, end: 0.95))),
                     fill: .accent, corner: 0.3, pad: 2.2, padY: 0.4, skew: -8, shadow: .lift,
                     boxMotion: TKMotion(TKAnim(.wipe(.leading), ease: .inOutCubic, start: 0.35, end: 0.75)),
                     TKMotion(exit: TKAnim(.wipe(.trailing), ease: .inExpo))),
            ], spacing: 1.2)),

        // Kelime kelime: altyazı gibi kelimeler tek tek büyükten çarparak gelir, son kelime renkli
        BrollTitleDesign(
            id: "type.word-pop", name: BrollWords("Kelime fırlatma", "Word pop"), category: .typography,
            fields: [.text("Bunu ilk kez deniyoruz ve sonuç şaşırtıcı", "We tried this for the first time and wow", limit: 70)],
            enter: 1.4, exit: 0.5, position: CGPoint(x: 0.5, y: 0.32),
            colors: BrollTitleColors(accent: tpC(0.35, 1, 0.55)),
            uppercase: true, tags: ["caption", "altyazı", "word", "kelime", "social", "shorts", "pop"], symbol: "captions.bubble",
            exitAll: nil,
            root: .text(0, TKStyle(font: .sans(.black), size: 11, tracking: -0.015, leading: 1.02, stroke: TKStroke(0.06, .black.opacity(0.85)),
                                   shadow: .strong, width: 0.78, lines: 4, accentWords: .last),
                        TKMotion(TKAnim(.scale(1.7), .fade, by: .word, ease: .outBackStrong, end: 1, share: 0.22),
                                 exit: TKAnim(.move(0, -3), .fade, by: .word, ease: .inCubic, share: 0.6, order: .reverse)))),

        // Üstü çizili: ilk söz yazılır, renkli çizgiyle üstü çizilir, doğrusu altından iri gelir
        BrollTitleDesign(
            id: "type.strike-fix", name: BrollWords("Üstü çizili", "Strike & fix"), category: .typography,
            fields: [.subtitle("Kolay bir yürüyüş", "An easy walk", limit: 30), .title("Tam bir macera", "A real adventure", limit: 30)],
            enter: 1.4, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(1, 0.3, 0.3)),
            uppercase: false, tags: ["strike", "üstü çizili", "correction", "düzeltme", "funny", "social"], symbol: "strikethrough",
            exitAll: TKAnim(.fade, .scale(0.96), ease: .inCubic),
            root: .vstack([
                .layer([
                    .text(0, TKStyle(font: .sans(.semibold), size: 9, tracking: -0.01, leading: 1, fill: .text.opacity(0.9), shadow: .strong,
                                     width: 0.8, lines: 1),
                          TKMotion(TKAnim(.fade, .blur(1.2), ease: .outCubic, end: 0.3))),
                    .rect(w: .fill, h: 0.7, fill: .accent, corner: 0.2, shadow: .soft,
                          TKMotion(TKAnim(.scaleX(0, .leading), ease: .inOutCubic, start: 0.3, end: 0.55))),
                ], pad: 1, padY: 0),
                .text(1, TKStyle(font: .sans(.black), size: 17, tracking: -0.03, leading: 0.98, shadow: .strong, width: 0.9, lines: 2),
                      TKMotion(TKAnim(.rise(.top), .skew(8), by: .word, ease: .outBack, start: 0.55, end: 1, share: 0.7))),
            ], spacing: 1.4)),

        // Halkalı kelime: halka dönerek kelimenin çevresine oturur, üstte küçük satır
        BrollTitleDesign(
            id: "type.circled-word", name: BrollWords("Halkalı kelime", "Circled word"), category: .typography,
            fields: [.kicker("Bu haftanın tadı", "This week's flavour", limit: 30), .title("Fıstık", "Pistachio", limit: 14)],
            enter: 1.2, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(0.45, 0.95, 0.55)),
            uppercase: false, tags: ["circle", "halka", "highlight", "vurgu", "keyword"], symbol: "circle",
            exitAll: nil,
            root: .vstack([
                .text(0, TKStyle(font: .sans(.bold), size: 5.5, tracking: 0.01, shadow: tpDense, width: 0.8, lines: 1),
                      TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, end: 0.5), exit: TKAnim(.fade, .move(0, 2), ease: .inCubic, end: 0.6))),
                .layer([
                    .ellipse(w: .fill, h: .fill, fill: nil, stroke: TKStroke(0.9, .accent), shadow: tpDense,
                             TKMotion(TKAnim(.scale(0.4), .rotate(-30), .fade, ease: .outBack, start: 0.35, end: 0.9),
                                      exit: TKAnim(.scale(1.25), .fade, ease: .inCubic))),
                    .text(1, TKStyle(font: .sans(.heavy), size: 16, tracking: -0.03, leading: 0.95, shadow: .strong, width: 0.7, lines: 1),
                          TKMotion(TKAnim(.fade, .scale(0.7), .blur(1.5), ease: .outBackStrong, start: 0.15, end: 0.65),
                                   exit: TKAnim(.fade, .scale(0.8), ease: .inCubic, start: 0.2))),
                ], pad: 7, padY: 5),
            ], spacing: 1.6)),

        // Karaoke: soluk satırlar sırayla soldan sağa renkle dolar
        BrollTitleDesign(
            id: "type.karaoke", name: BrollWords("Karaoke", "Karaoke fill"), category: .typography,
            fields: [.text("Yolun sonunda deniz var", "There is a sea at the end of the road", limit: 60)],
            seconds: 5, enter: 1.4, exit: 0.5, position: CGPoint(x: 0.5, y: 0.3),
            colors: BrollTitleColors(accent: tpC(1, 0.82, 0.2)),
            uppercase: false, tags: ["karaoke", "lyrics", "şarkı sözü", "music", "müzik", "fill", "dolgu"], symbol: "music.mic",
            exitAll: TKAnim(.fade, .move(0, -2), ease: .inCubic),
            root: .layer([
                .text(0, TKStyle(font: .sans(.heavy), size: 10, tracking: -0.015, leading: 1.08, fill: .text, shadow: .strong, width: 0.8, lines: 3),
                      TKMotion(TKAnim(.fade, .move(0, -2), by: .line, ease: .outCubic, end: 0.3, share: 0.8))),
                .text(0, TKStyle(font: .sans(.heavy), size: 10, tracking: -0.015, leading: 1.08, fill: .accent, shadow: nil, width: 0.8, lines: 3),
                      TKMotion(TKAnim(.wipe(.leading), by: .line, ease: .inOutCubic, start: 0.25, end: 1, share: 0.6))),
            ])),
    ]

    // MARK: İki renk ve degrade

    static let duotone: [BrollTitleDesign] = [
        // Ortada buluşma: üst kelime aşağıdan, alt kelime yukarıdan maskeyle gelir, iki renk ortadaki görünmez çizgide buluşur
        BrollTitleDesign(
            id: "type.meet-middle", name: BrollWords("Ortada buluşma", "Meet in the middle"), category: .typography,
            fields: [.title("Şehir", "City", limit: 16), .subtitle("Kıyı", "Coast", limit: 16)],
            enter: 1.0, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(1, 0.5, 0.25)),
            uppercase: true, tags: ["split", "iki renk", "two tone", "duotone", "mask", "maske"], symbol: "rectangle.split.1x2",
            exitAll: nil,
            root: .vstack([
                .text(0, TKStyle(font: .condensed(.heavy), size: 22, tracking: -0.01, leading: 0.86, shadow: .strong, width: 0.9, lines: 1),
                      TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: 0.15, end: 0.85), exit: TKAnim(.rise(.bottom), ease: .inExpo))),
                .text(1, TKStyle(font: .condensed(.heavy), size: 22, tracking: -0.01, leading: 0.86, fill: .accent, shadow: tpDense, width: 0.9, lines: 1),
                      TKMotion(TKAnim(.rise(.top), ease: .outExpo, start: 0.15, end: 0.85), exit: TKAnim(.rise(.top), ease: .inExpo))),
            ], spacing: -0.6)),

        // Degrade süpürme: yatay degrade dolgulu iri harfler aşağıdan yükselir, üzerinden ışık geçer
        BrollTitleDesign(
            id: "type.gradient-sweep", name: BrollWords("Degrade süpürme", "Gradient sweep"), category: .typography,
            fields: [.title("Altın saat", "Golden hour", limit: 20), .subtitle("Akşam yürüyüşü", "Evening walk", limit: 30)],
            enter: 1.2, exit: 0.5,
            colors: BrollTitleColors(text: tpC(1, 0.85, 0.4), accent: tpC(1, 0.35, 0.45)),
            uppercase: true, tags: ["gradient", "degrade", "shine", "parıltı", "sunset"], symbol: "sun.horizon",
            exitAll: TKAnim(.fade, .move(0, 3), ease: .inCubic),
            root: .vstack([
                .text(0, TKStyle(font: .sans(.black), size: 18, tracking: -0.035, leading: 0.95, fill: .gradient(.text, .accent, 0),
                                 shadow: .strong, width: 0.9, lines: 2),
                      TKMotion(TKAnim(.rise(.bottom), by: .word, ease: .outExpo, end: 0.65, share: 0.5))),
                .rect(w: .fill, h: 0.8, fill: .gradient(.text, .accent, 0), corner: 0.4, shadow: .soft,
                      TKMotion(TKAnim(.scaleX(0, .leading), ease: .inOutExpo, start: 0.3, end: 0.9))),
                .text(1, TKStyle(font: .sans(.bold), size: 4, tracking: 0.4, casing: .upper, fill: .white, shadow: tpDense, width: 0.8, lines: 1, floor: true),
                      TKMotion(TKAnim(.fade, .spread(0.4), by: .char, ease: .outCubic, start: 0.5, end: 1, share: 0.7, order: .center))),
            ], spacing: 1.2)),

        // Gün batımı diski: degrade daire aşağıdan doğar, üzerinde geniş aralıklı başlık
        BrollTitleDesign(
            id: "type.sunset-disc", name: BrollWords("Gün batımı diski", "Sunset disc"), category: .typography,
            fields: [.title("Yaz akşamı", "Summer night", limit: 20), .subtitle("Plaj partisi", "Beach party", limit: 26)],
            enter: 1.3, exit: 0.6,
            colors: BrollTitleColors(accent: tpC(1, 0.78, 0.25), tone: tpC(1, 0.25, 0.5), slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["retro", "sun", "güneş", "gradient", "degrade", "summer", "yaz"], symbol: "sun.max",
            exitAll: nil,
            root: .layer([
                .ellipse(w: 46, h: 46, fill: .gradient(.accent, .tone, -90), shadow: .lift,
                         TKMotion(TKAnim(.move(0, -14), .scale(0.6), .fade, ease: .outQuart, end: 0.7),
                                  exit: TKAnim(.move(0, -10), .fade, ease: .inCubic))),
                .vstack([
                    .text(0, TKStyle(font: .futura(.heavy), size: 13, tracking: 0.04, leading: 0.95, shadow: .strong, width: 0.9, lines: 2),
                          TKMotion(TKAnim(.fade, .spread(0.5), by: .char, ease: .outQuart, start: 0.3, end: 1, share: 0.8, order: .center),
                                   exit: TKAnim(.fade, .spread(0.3), by: .word, ease: .inCubic, share: 0.8, order: .center))),
                    .text(1, TKStyle(font: .futura(.medium), size: 4.4, tracking: 0.5, casing: .upper, shadow: tpDense, width: 0.8, lines: 1, floor: true),
                          TKMotion(TKAnim(.fade, ease: .outCubic, start: 0.65, end: 1), exit: TKAnim(.fade, ease: .inCubic, end: 0.5))),
                ], spacing: 1.2),
            ])),

        // Blok ikili: iki satır iki renk kutuda, kutular karşı yanlardan eğik açılır
        BrollTitleDesign(
            id: "type.block-duo", name: BrollWords("Blok ikili", "Block duo"), category: .typography,
            fields: [.title("Hafta sonu", "Weekend", limit: 20), .subtitle("pazarı", "market", limit: 20)],
            enter: 1.0, exit: 0.5,
            colors: BrollTitleColors(text: .white, accent: tpC(0.25, 0.45, 1), tone: tpC(0.07, 0.07, 0.09), slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["block", "blok", "box", "kutu", "two tone", "social"], symbol: "rectangle.split.2x1.fill",
            exitAll: nil,
            root: .vstack([
                .box(.text(0, TKStyle(font: .sans(.black), size: 12, tracking: -0.02, leading: 0.95, fill: .text, shadow: nil, width: 0.8, lines: 1),
                           TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: 0.3, end: 0.8))),
                     fill: .accent, pad: 2.2, padY: 0.9, skew: -10, shadow: .lift,
                     boxMotion: TKMotion(TKAnim(.scaleX(0, .leading), ease: .outExpo, end: 0.55)),
                     TKMotion(exit: TKAnim(.move(-30, 0), .fade, ease: .inExpo))).offset(-3, 0),
                .box(.text(1, TKStyle(font: .sans(.black), size: 12, tracking: -0.02, leading: 0.95, fill: .accent, shadow: nil, width: 0.8, lines: 1),
                           TKMotion(TKAnim(.rise(.top), ease: .outExpo, start: 0.45, end: 0.95))),
                     fill: .text, pad: 2.2, padY: 0.9, skew: -10, shadow: .lift,
                     boxMotion: TKMotion(TKAnim(.scaleX(0, .trailing), ease: .outExpo, start: 0.15, end: 0.7)),
                     TKMotion(exit: TKAnim(.move(30, 0), .fade, ease: .inExpo))).offset(3, 0),
            ], spacing: 0.2)),

        // Katmanlı derinlik: renkli kopyalar yazının arkasından çapraz açılır, merdiven gibi derinlik bırakır
        BrollTitleDesign(
            id: "type.stacked-depth", name: BrollWords("Katmanlı derinlik", "Stacked depth"), category: .typography,
            fields: [.title("Oyun zamanı", "Game time", limit: 20)],
            enter: 1.1, exit: 0.5,
            colors: BrollTitleColors(text: .white, accent: tpC(1, 0.3, 0.45), tone: tpC(0.2, 0.3, 1), slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["3d", "depth", "derinlik", "extrude", "retro", "game", "oyun"], symbol: "square.3.layers.3d",
            exitAll: nil,
            root: .layer([
                tpDepthCopy(3, .tone, 0.45), tpDepthCopy(2, .mix(.tone, .accent, 0.5), 0.35), tpDepthCopy(1, .accent, 0.25),
                .text(0, TKStyle(font: .sans(.black), size: 16, tracking: -0.02, leading: 0.95, shadow: nil, width: 0.85, lines: 2),
                      TKMotion(TKAnim(.scale(0.6), .fade, ease: .outBackStrong, end: 0.45),
                               exit: TKAnim(.scale(0.7), .fade, ease: .inExpo, start: 0.35))),
            ])),
    ]

    /// Katmanlı derinlik kopyası: `k` adım sağ alta kaymış, giriş sonunda yerine açılır
    static func tpDepthCopy(_ k: CGFloat, _ ink: TKInk, _ delay: Double) -> TKNode {
        TKNode.text(0, TKStyle(font: .sans(.black), size: 16, tracking: -0.02, leading: 0.95, fill: ink, shadow: k == 3 ? .soft : nil,
                               width: 0.85, lines: 2),
                    TKMotion(TKAnim(.move(-0.9 * k, 0.9 * k), .fade, ease: .outBack, start: delay, end: delay + 0.55),
                             exit: TKAnim(.move(-0.9 * k, 0.9 * k), .fade, ease: .inExpo, end: 0.5))).offset(0.9 * k, -0.9 * k)
    }
}

// MARK: - Etiketler ve teknoloji

extension BrollTitlePackType {
    // MARK: Etiket, rozet, çıkartma

    static let stickers: [BrollTitleDesign] = [
        // İndirim çıkartması: renkli eğik blok dönerek vurur, içinde iri sayı; hafif nabız
        BrollTitleDesign(
            id: "type.sale-sticker", name: BrollWords("İndirim çıkartması", "Sale sticker"), category: .typography,
            fields: [.label("İndirim", "Sale", limit: 14), .number("%40", "40%", limit: 6), .tagline("Sadece bu hafta", "This week only", limit: 24)],
            enter: 0.9, exit: 0.45,
            colors: BrollTitleColors(text: tpC(0.07, 0.07, 0.08), accent: tpC(1, 0.88, 0.15), tone: .white, slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["sale", "indirim", "sticker", "çıkartma", "badge", "rozet", "shop"], symbol: "tag",
            exitAll: nil,
            root: .vstack([
                .box(.vstack([
                    .text(0, TKStyle(font: .sans(.heavy), size: 5.5, tracking: 0.12, casing: .upper, fill: .text, shadow: nil, width: 0.5, lines: 1)),
                    .text(1, TKStyle(font: .sans(.black), size: 26, tracking: -0.05, leading: 0.9, fill: .text, shadow: nil, width: 0.6, lines: 1)),
                ], spacing: -1.4),
                     fill: .accent, corner: 1.2, pad: 3.6, padY: 2, skew: -6, shadow: .lift,
                     TKMotion(TKAnim(.scale(0.2), .rotate(-25), .fade, ease: .outBackStrong, end: 0.6),
                              exit: TKAnim(.scale(0.2), .rotate(25), .fade, ease: .inExpo, start: 0.25), loop: [.pulse(0.025, 1.2)])),
                .box(.text(2, TKStyle(font: .sans(.bold), size: 3.8, tracking: 0.08, casing: .upper, fill: .text, shadow: nil, width: 0.5, lines: 1, floor: true)),
                     fill: .tone, corner: 99, pad: 1.8, padY: 0.7, shadow: .soft,
                     TKMotion(TKAnim(.move(0, 3), .fade, ease: .outBack, start: 0.5, end: 1), exit: TKAnim(.fade, ease: .inCubic, end: 0.4))),
            ], spacing: -1.4)),

        // Yeni rozeti: hap rozet zıplayarak gelir, başlık rozetin arkasından sağa doğru kayarak çıkar
        BrollTitleDesign(
            id: "type.new-badge", name: BrollWords("Yeni rozeti", "New badge"), category: .typography,
            fields: [.label("Yeni", "New", limit: 10), .title("Kış koleksiyonu", "Winter collection", limit: 30)],
            enter: 1.0, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(0.2, 0.9, 0.55), tone: tpC(0.06, 0.06, 0.07), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["new", "yeni", "badge", "rozet", "launch", "drop"], symbol: "sparkles",
            exitAll: nil,
            root: .hstack([
                .box(.text(0, TKStyle(font: .sans(.black), size: 5.5, tracking: 0.08, casing: .upper, fill: .tone, shadow: nil, width: 0.3, lines: 1)),
                     fill: .accent, corner: 99, pad: 2.4, padY: 1.1, shadow: .lift,
                     TKMotion(TKAnim(.scale(0), ease: .outBackStrong, end: 0.45), exit: TKAnim(.scale(0), ease: .inExpo, start: 0.4))),
                .text(1, TKStyle(font: .sans(.heavy), size: 12, tracking: -0.03, leading: 0.98, align: .leading, shadow: .strong, width: 0.7, lines: 2),
                      TKMotion(TKAnim(.rise(.leading), .blur(1), ease: .outExpo, start: 0.3, end: 1),
                               exit: TKAnim(.rise(.leading), ease: .inExpo, end: 0.7))),
            ], spacing: 2.2, align: .center)),

        // Bölüm kartı: koyu kutu yukarıdan iner, içindeki iri numara aşağıdan büyür, yanında başlık satırları
        BrollTitleDesign(
            id: "type.episode-card", name: BrollWords("Bölüm kartı", "Episode card"), category: .typography,
            fields: [.number("07", "07", limit: 3), .title("Dağ köyünde ekmek", "Bread in a mountain village", limit: 40),
                     .subtitle("Yeni bölüm her cuma", "New episode every Friday", limit: 34)],
            enter: 1.1, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(1, 0.45, 0.2), tone: tpC(0.06, 0.06, 0.07), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["episode", "bölüm", "series", "dizi", "number", "numara", "card"], symbol: "film.stack",
            exitAll: nil,
            root: .hstack([
                .box(.vstack([
                    .fixed(BrollWords("BÖLÜM", "EPISODE"), TKStyle(font: .sans(.bold), size: 3.2, tracking: 0.3, casing: .upper, fill: .white.opacity(0.75),
                                                                   shadow: nil, width: 0.3, lines: 1, floor: true)),
                    .text(0, TKStyle(font: TKFont.din.fixed, size: 27, tracking: -0.02, leading: 0.9, fill: .accent, shadow: nil, width: 0.3, lines: 1),
                          TKMotion(TKAnim(.scaleY(0, .bottom), ease: .outBackStrong, start: 0.3, end: 0.75))),
                ], spacing: 0),
                     fill: .tone.opacity(0.92), corner: 0.6, pad: 2.6, padY: 1.8, shadow: .lift,
                     TKMotion(TKAnim(.rise(.top), ease: .outExpo, end: 0.5), exit: TKAnim(.rise(.top), ease: .inExpo, start: 0.3))),
                .vstack([
                    .text(1, TKStyle(font: .sans(.heavy), size: 10.5, tracking: -0.025, leading: 1.0, align: .leading, shadow: .strong, width: 0.55, lines: 2),
                          TKMotion(TKAnim(.rise(.bottom), by: .line, ease: .outExpo, start: 0.35, end: 0.9, share: 0.7),
                                   exit: TKAnim(.rise(.bottom), ease: .inExpo, end: 0.7))),
                    .text(2, TKStyle(font: .sans(.semibold), size: 4.6, tracking: 0.02, align: .leading, shadow: tpDense, width: 0.55, lines: 1, floor: true),
                          TKMotion(TKAnim(.fade, .move(-2, 0), ease: .outCubic, start: 0.6, end: 1), exit: TKAnim(.fade, ease: .inCubic, end: 0.5))),
                ], spacing: 1.2, align: .leading),
            ], spacing: 3, align: .center)),

        // Sonuna kadar izle: hap baloncuk ortadan açılır, altında aşağı bakan ok zıplar
        BrollTitleDesign(
            id: "type.watch-end", name: BrollWords("Sonuna kadar izle", "Watch till the end"), category: .typography,
            fields: [.label("Sonuna kadar izle", "Watch till the end", limit: 30)],
            enter: 0.9, exit: 0.45, position: CGPoint(x: 0.5, y: 0.3),
            colors: BrollTitleColors(text: .white, accent: tpC(1, 0.3, 0.4), tone: tpC(0.06, 0.06, 0.07), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["social", "sosyal", "watch", "izle", "arrow", "ok", "shorts", "reels"], symbol: "arrow.down.circle",
            exitAll: TKAnim(.fade, .scale(0.9), ease: .inCubic),
            root: .vstack([
                .box(.text(0, TKStyle(font: .sans(.heavy), size: 10, tracking: -0.015, fill: .text, shadow: nil, width: 0.8, lines: 2),
                           TKMotion(TKAnim(.fade, .move(0, -1.5), ease: .outCubic, start: 0.35, end: 0.8))),
                     fill: .accent, corner: 99, pad: 4.4, padY: 2, shadow: .lift,
                     boxMotion: TKMotion(TKAnim(.scaleX(0.15, .center), .fade, ease: .outBackStrong, end: 0.55))),
                .triangle(w: 8, h: 5.5, point: .bottom, fill: .accent,
                          TKMotion(TKAnim(.move(0, 6), .fade, ease: .outBounce, start: 0.5, end: 1), loop: [.float(0.8, 0.9)])),
            ], spacing: 2.4)),

        // Damga: çift halka ve yazı büyükten çarparak damga gibi iner, hafif döner
        BrollTitleDesign(
            id: "type.stamp", name: BrollWords("Damga", "Stamp"), category: .typography,
            fields: [.label("Tarif no. 12", "Recipe no. 12", limit: 18), .title("Ev yapımı", "Homemade", limit: 14)],
            enter: 0.8, exit: 0.45,
            colors: BrollTitleColors(text: .white, accent: tpC(1, 0.35, 0.3)),
            uppercase: true, tags: ["stamp", "damga", "seal", "mühür", "badge", "rozet"], symbol: "seal",
            exitAll: TKAnim(.fade, .scale(1.1), ease: .inCubic),
            root: .layer([
                .ellipse(w: .fill, h: .fill, fill: .black.opacity(0.35), stroke: TKStroke(1, .accent), shadow: .soft),
                .ellipse(w: 40, h: 40, fill: nil, stroke: TKStroke(0.3, .accent)),
                .vstack([
                    .text(0, TKStyle(font: .sans(.bold), size: 3.4, tracking: 0.3, casing: .upper, fill: .text, shadow: tpDense, width: 0.3, lines: 1, floor: true)),
                    .rect(w: 16, h: 0.3, fill: .accent),
                    .text(1, TKStyle(font: .narrow(.black), size: 11, tracking: 0.02, leading: 0.95, fill: .text, shadow: tpDense, width: 0.32, lines: 2)),
                ], spacing: 1.1),
            ], pad: 3, padY: 3,
            TKMotion(TKAnim(.scale(2.4), .rotate(-18), .fade, ease: .outQuart, end: 0.55)))),

        // Konuşma balonu: balon kuyruğundan büyüyerek fırlar, yazı içinde kelime kelime belirir
        BrollTitleDesign(
            id: "type.speech-bubble", name: BrollWords("Konuşma balonu", "Speech bubble"), category: .typography,
            fields: [.text("Sen olsan hangisini seçerdin?", "Which one would you pick?", limit: 50)],
            enter: 1.0, exit: 0.45, position: CGPoint(x: 0.5, y: 0.62),
            colors: BrollTitleColors(text: tpC(0.07, 0.07, 0.08), accent: tpC(1, 0.4, 0.3), tone: .white, slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["bubble", "balon", "speech", "konuşma", "question", "soru", "social", "comment"], symbol: "bubble.left.fill",
            exitAll: nil,
            root: .vstack([
                .box(.text(0, TKStyle(font: .sans(.heavy), size: 10, tracking: -0.02, leading: 1.05, fill: .text, shadow: nil, width: 0.62, lines: 3,
                                      accentWords: .last),
                           TKMotion(TKAnim(.fade, .move(0, -1.2), by: .word, ease: .outCubic, start: 0.35, end: 1, share: 0.5))),
                     fill: .tone, corner: 3.6, pad: 4.4, padY: 2.8, shadow: .lift),
                .triangle(w: 6.5, h: 4.6, point: .bottom, fill: .tone).offset(-8, 0),
            ], spacing: -0.3,
            TKMotion(TKAnim(.scale(0.1), .move(-6, -6), .fade, ease: .outBackStrong, end: 0.5),
                     exit: TKAnim(.scale(0.1), .move(-6, -6), .fade, ease: .inExpo)))),
    ]
}

extension BrollTitlePackType {
    // MARK: Teknoloji, parazit, HUD

    static let tech: [BrollTitleDesign] = [
        // Terminal: yarı saydam koyu pencere açılır, komut harf harf yazılır, imleç yanıp söner, çıktı satırı belirir
        BrollTitleDesign(
            id: "type.terminal", name: BrollWords("Terminal", "Terminal"), category: .typography,
            fields: [.title("rota --başlat kuzey", "route --start north", limit: 32), .subtitle("Yükleniyor: 3 gün, 412 km", "Loading: 3 days, 256 miles", limit: 40)],
            enter: 1.4, exit: 0.45,
            colors: BrollTitleColors(text: .white, accent: tpC(0.35, 1, 0.55), tone: tpC(0.04, 0.05, 0.05), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["terminal", "code", "kod", "typewriter", "daktilo", "mono", "tech"], symbol: "terminal",
            exitAll: nil,
            root: .box(.vstack([
                .hstack([
                    .fixed(BrollWords(">"), TKStyle(font: TKFont.monoBold.fixed, size: 8.5, casing: .asTyped, fill: .accent, shadow: nil, lines: 1)),
                    .text(0, TKStyle(font: TKFont.monoBold.fixed, size: 8.5, tracking: -0.02, align: .leading, casing: .asTyped, fill: .text, shadow: nil,
                                     width: 0.62, lines: 1),
                          TKMotion(TKAnim(.appear, by: .char, ease: .linear, start: 0.2, end: 0.75, share: 0.05))),
                    .rect(w: 4, h: 7, fill: .accent, TKMotion(TKAnim(.appear, start: 0.2, end: 0.21))),
                ], spacing: 1.6, align: .center),
                .text(1, TKStyle(font: TKFont.mono.fixed, size: 4.8, align: .leading, casing: .asTyped, fill: .accent, shadow: nil, width: 0.62, lines: 1, floor: true),
                      TKMotion(TKAnim(.appear, by: .line, start: 0.85, end: 0.86))),
            ], spacing: 1.6, align: .leading),
                fill: .tone.opacity(0.85), stroke: TKStroke(0.15, .accent.opacity(0.5)), corner: 1.2, pad: 4, padY: 3, shadow: .lift,
                boxMotion: TKMotion(TKAnim(.scaleY(0.04, .center), .fade, ease: .outExpo, end: 0.25)),
                TKMotion(exit: TKAnim(.scaleY(0.02, .center), .fade, ease: .inExpo)))),

        // Parazit blok: iri DIN yazı RGB kaymasıyla oturur, ara sıra yeniden bozulur; ince çubuklar kayar
        BrollTitleDesign(
            id: "type.glitch-slab", name: BrollWords("Parazit blok", "Glitch slab"), category: .typography,
            fields: [.title("Sinyal kayıp", "Signal lost", limit: 22), .subtitle("Kanal 04 · Gece yayını", "Channel 04 · Late night", limit: 34)],
            enter: 1.0, exit: 0.45,
            colors: BrollTitleColors(accent: tpC(0.2, 0.95, 1)),
            uppercase: true, tags: ["glitch", "parazit", "rgb", "tech", "error", "hata", "digital"], symbol: "waveform.path.ecg",
            exitAll: nil,
            root: .vstack([
                .rect(w: 22, h: 0.8, fill: .accent, TKMotion(TKAnim(.scaleX(0, .leading), ease: .outExpo, end: 0.4), exit: TKAnim(.scaleX(0, .trailing), ease: .inExpo))).offset(-12, 0),
                .text(0, TKStyle(font: TKFont.din.fixed, size: 24, tracking: 0.02, leading: 0.9, shadow: .strong, width: 0.9, lines: 2),
                      TKMotion(TKAnim(.glitch(3), .fade, .scaleX(1.3, .center), by: .word, ease: .outExpo, end: 0.75, share: 0.7),
                               exit: TKAnim(.glitch(3), .fade, .scaleX(1.4, .center), ease: .inExpo))),
                .text(1, TKStyle(font: TKFont.mono.fixed, size: 3.6, tracking: 0.08, casing: .upper, fill: .text, shadow: tpDense, width: 0.8, lines: 1, floor: true),
                      TKMotion(TKAnim(.wipe(.leading), ease: .linear, start: 0.45, end: 0.9), exit: TKAnim(.fade, ease: .linear, end: 0.3),
                               loop: [.glitch(0.8, 1.9)])),
                .rect(w: 14, h: 0.8, fill: .accent, TKMotion(TKAnim(.scaleX(0, .trailing), ease: .outExpo, start: 0.2, end: 0.6), exit: TKAnim(.scaleX(0, .leading), ease: .inExpo))).offset(16, 0),
            ], spacing: 1.2)),

        // Nişangâh: köşe parantezleri içeri kapanır, ortada iri yazı, köşelerde küçük mono veriler daktiloyla yazılır
        BrollTitleDesign(
            id: "type.hud-target", name: BrollWords("Nişangâh", "HUD target"), category: .typography,
            fields: [.title("Zirve", "Summit", limit: 16), .place("41.0082 K · 28.9784 D", "47.6062 N · 122.3321 W", limit: 26), .date("İRTİFA 3.916 m", "ALT 12,848 ft", limit: 18)],
            enter: 1.3, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(0.4, 1, 0.7)),
            uppercase: true, tags: ["hud", "target", "nişan", "brackets", "parantez", "tech", "data", "veri"], symbol: "viewfinder",
            exitAll: TKAnim(.fade, .scale(1.05), ease: .inCubic),
            root: .layer([
                .brackets(arm: 5, weight: 0.5, ink: .accent,
                          TKMotion(TKAnim(.scale(1.35), .fade, ease: .outExpo, end: 0.5))),
                .vstack([
                    .text(1, TKStyle(font: TKFont.monoBold.fixed, size: 3.4, align: .leading, casing: .upper, fill: .text, shadow: tpDense, width: 0.5, lines: 1, floor: true),
                          TKMotion(TKAnim(.appear, by: .char, ease: .linear, start: 0.45, end: 0.85, share: 0.05))),
                    .text(0, TKStyle(font: .dinWide, size: 22, tracking: 0.1, leading: 0.95, shadow: .strong, width: 0.8, lines: 1),
                          TKMotion(TKAnim(.fade, .spread(0.4), by: .char, ease: .outQuart, start: 0.15, end: 0.8, share: 0.8, order: .center))),
                    .text(2, TKStyle(font: TKFont.monoBold.fixed, size: 3.4, align: .trailing, casing: .upper, fill: .text, shadow: tpDense, width: 0.5, lines: 1, floor: true),
                          TKMotion(TKAnim(.appear, by: .char, ease: .linear, start: 0.6, end: 1, share: 0.05))),
                ], spacing: 1.2, align: .center),
                .cross(size: 2.4, weight: 0.3, ink: .accent.opacity(0.8), TKMotion(TKAnim(.scale(0), .rotate(90), ease: .outBack, start: 0.3, end: 0.7))).offset(0, 0),
            ], pad: 5, padY: 3.6)),

        // Veri satırları: yarı saydam panelde üç ölçüm, satırlar soldan açılır, değerler mono yazılır
        BrollTitleDesign(
            id: "type.readout", name: BrollWords("Veri satırları", "Data readout"), category: .typography,
            fields: [.number("42,2 km", "26.2 mi", limit: 10).named("Mesafe", "Distance"), .number("3:41:08", "3:41:08", limit: 10).named("Süre", "Time"),
                     .number("14 °C", "57 °F", limit: 10).named("Sıcaklık", "Temperature")],
            enter: 1.2, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.5),
            colors: BrollTitleColors(text: .white, accent: tpC(1, 0.8, 0.2), tone: tpC(0.04, 0.05, 0.06), slots: [.text, .accent, .tone]),
            uppercase: nil, tags: ["data", "veri", "stats", "istatistik", "sport", "spor", "readout", "mono"], symbol: "gauge.with.dots.needle.33percent",
            exitAll: nil,
            root: .box(.vstack([
                tpReadoutRow(BrollWords("MESAFE", "DISTANCE"), 0, 0.15),
                .rect(w: .fill, h: 0.2, fill: .text.opacity(0.3), TKMotion(TKAnim(.scaleX(0, .leading), ease: .outExpo, start: 0.3, end: 0.7))),
                tpReadoutRow(BrollWords("SÜRE", "TIME"), 1, 0.3),
                .rect(w: .fill, h: 0.2, fill: .text.opacity(0.3), TKMotion(TKAnim(.scaleX(0, .leading), ease: .outExpo, start: 0.45, end: 0.85))),
                tpReadoutRow(BrollWords("SICAKLIK", "TEMP"), 2, 0.45),
            ], spacing: 1.6, align: .leading),
                fill: .tone.opacity(0.8), corner: 0.8, pad: 3, padY: 2.6, shadow: .lift,
                boxMotion: TKMotion(TKAnim(.scaleY(0, .top), ease: .outExpo, end: 0.4)),
                TKMotion(exit: TKAnim(.scaleY(0, .top), .fade, ease: .inExpo)))),

        // Tarama çizgisi: parlak çizgi yukarıdan aşağı iner, yazı çizginin arkasında açılır, çizgi söner
        BrollTitleDesign(
            id: "type.scanline", name: BrollWords("Tarama çizgisi", "Scanline reveal"), category: .typography,
            fields: [.title("Gece vardiyası", "Night shift", limit: 22), .subtitle("Dosya 2049 · Kayıt 3", "File 2049 · Record 3", limit: 30)],
            enter: 1.2, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(0.3, 0.85, 1)),
            uppercase: true, tags: ["scan", "tarama", "tech", "reveal", "sci-fi", "line"], symbol: "barcode.viewfinder",
            exitAll: nil,
            root: .vstack([
                .layer([
                    .text(0, TKStyle(font: .dinWide, size: 15, tracking: 0.06, leading: 0.95, shadow: .strong, width: 0.9, lines: 1),
                          TKMotion(TKAnim(.wipe(.top), ease: .inOutCubic, start: 0.05, end: 0.6),
                                   exit: TKAnim(.wipe(.bottom), ease: .inOutCubic, start: 0.1))),
                    .rect(w: .fill, h: 0.5, fill: .accent, glow: TKGlow(blur: 1.5, ink: .accent, opacity: 0.9),
                          TKMotion(TKAnim(.move(0, 13), .fade, ease: .inOutCubic, start: 0, end: 0.6),
                                   then: TKAnim(.fade, .scaleX(0, .center), ease: .inCubic, start: 0.6, end: 0.85))).offset(0, -6.5),
                ], pad: 2, padY: 0.5),
                .text(1, TKStyle(font: TKFont.mono.fixed, size: 3.6, tracking: 0.1, casing: .upper, fill: .text, shadow: tpDense, width: 0.8, lines: 1, floor: true),
                      TKMotion(TKAnim(.appear, by: .char, ease: .linear, start: 0.55, end: 1, share: 0.05), exit: TKAnim(.fade, ease: .inCubic, end: 0.4))),
            ], spacing: 1.4)),
    ]

    /// Veri satırı: küçük sabit etiket, altında kullanıcının değeri
    static func tpReadoutRow(_ head: BrollWords, _ field: Int, _ d: Double) -> TKNode {
        .vstack([
            .fixed(head, TKStyle(font: TKFont.mono.fixed, size: 3.6, tracking: 0.12, align: .leading, casing: .upper, fill: .accent, shadow: nil,
                                 width: 0.3, lines: 1, floor: true),
                   TKMotion(TKAnim(.fade, start: d, end: d + 0.15))),
            .text(field, TKStyle(font: TKFont.monoBold.fixed, size: 11, tracking: -0.04, align: .leading, casing: .asTyped, fill: .text, shadow: nil,
                                 width: 0.35, lines: 1),
                  TKMotion(TKAnim(.appear, by: .char, ease: .linear, start: d + 0.1, end: d + 0.5, share: 0.08))),
        ], spacing: 0.6, align: .leading)
    }
}

// MARK: - Neon, sinema, bölüm ve tarih

extension BrollTitlePackType {
    // MARK: Neon

    static let neon: [BrollTitleDesign] = [
        // Neon tabela: harfler rastgele sırayla yanar, sonra hafifçe titrer; altında ikinci renkte küçük tabela
        BrollTitleDesign(
            id: "type.neon-sign", name: BrollWords("Neon tabela", "Neon sign"), category: .typography,
            fields: [.title("gece açık", "open late", limit: 20), .subtitle("Mutfak 02:00'ye kadar", "Kitchen until 2 am", limit: 30)],
            enter: 1.3, exit: 0.45,
            colors: BrollTitleColors(text: tpC(1, 0.93, 0.97), accent: tpC(1, 0.2, 0.6), tone: tpC(0.25, 0.85, 1), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["neon", "glow", "parıltı", "sign", "tabela", "night", "gece"], symbol: "lightbulb",
            exitAll: TKAnim(.fade, ease: .inExpo),
            root: .vstack([
                .text(0, TKStyle(font: .futura(.medium), size: 17, tracking: 0.02, leading: 1, casing: .lower, fill: .text,
                                 stroke: TKStroke(0.012, .accent), shadow: nil, glow: TKGlow(blur: 2.6, ink: .accent, opacity: 1), width: 0.85, lines: 2),
                      TKMotion(TKAnim(.appear, by: .word, ease: .linear, end: 0.6, share: 0.3, order: .random), loop: [.flicker])),
                .text(1, TKStyle(font: .futura(.medium), size: 4.6, tracking: 0.2, casing: .upper, fill: .text, shadow: nil,
                                 glow: TKGlow(blur: 1.4, ink: .tone, opacity: 1), width: 0.8, lines: 1, floor: true),
                      TKMotion(TKAnim(.appear, by: .char, ease: .linear, start: 0.6, end: 1, share: 0.25, order: .random))),
            ], spacing: 1.6)),

        // Neon çerçeve: hap biçimli ışık tüpü ortadan açılır, içinde kontur harfler sırayla yanar
        BrollTitleDesign(
            id: "type.neon-frame", name: BrollWords("Neon çerçeve", "Neon frame"), category: .typography,
            fields: [.title("Canlı müzik", "Live music", limit: 20)],
            enter: 1.2, exit: 0.45,
            colors: BrollTitleColors(text: tpC(0.95, 1, 1), accent: tpC(0.2, 0.9, 1)),
            uppercase: true, tags: ["neon", "glow", "frame", "çerçeve", "outline", "kontur", "music"], symbol: "capsule",
            exitAll: TKAnim(.fade, ease: .inExpo),
            root: .layer([
                .pill(w: .fill, h: .fill, fill: nil, stroke: TKStroke(0.55, .text), glow: TKGlow(blur: 2.2, ink: .accent, opacity: 1),
                      TKMotion(TKAnim(.wipe(.leading), ease: .inOutCubic, end: 0.45), loop: [.flicker])),
                .text(0, TKStyle(font: .sans(.bold), size: 12, tracking: 0.08, leading: 1, fill: nil, stroke: TKStroke(0.035, .text), shadow: nil,
                                 glow: TKGlow(blur: 1.8, ink: .accent, opacity: 1), width: 0.8, lines: 1),
                      TKMotion(TKAnim(.appear, by: .char, ease: .linear, start: 0.35, end: 1, share: 0.2, order: .random))),
            ], pad: 6, padY: 3.4)),

        // Neon ikili: iki satır iki renk ışıkta, ilki soldan bulanık süzülür, ikincisi yanıp sönerek tutuşur
        BrollTitleDesign(
            id: "type.neon-duo", name: BrollWords("Neon ikili", "Neon duo"), category: .typography,
            fields: [.title("Retro", "Retro", limit: 14), .subtitle("gece", "nights", limit: 14)],
            enter: 1.2, exit: 0.5,
            colors: BrollTitleColors(text: tpC(1, 0.95, 1), accent: tpC(1, 0.25, 0.75), tone: tpC(0.3, 0.6, 1), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["neon", "glow", "retro", "80s", "two tone", "iki renk"], symbol: "sparkle",
            exitAll: nil,
            root: .vstack([
                .text(0, TKStyle(font: .bodoni(.bold, italic: true), size: 17, tracking: -0.01, leading: 0.95, fill: .text,
                                 stroke: TKStroke(0.01, .accent), shadow: nil, glow: TKGlow(blur: 2.4, ink: .accent, opacity: 1), width: 0.85, lines: 1),
                      TKMotion(TKAnim(.move(-12, 0), .blur(3), .fade, ease: .outQuart, end: 0.6),
                               exit: TKAnim(.move(12, 0), .blur(3), .fade, ease: .inCubic))).offset(-5, 0),
                .text(1, TKStyle(font: .futura(.heavy), size: 13, tracking: 0.18, leading: 0.95, casing: .upper, fill: .text,
                                 stroke: TKStroke(0.012, .tone), shadow: nil, glow: TKGlow(blur: 2.4, ink: .tone, opacity: 1), width: 0.85, lines: 1),
                      TKMotion(TKAnim(.appear, by: .char, ease: .linear, start: 0.4, end: 1, share: 0.15, order: .random),
                               exit: TKAnim(.fade, ease: .inExpo, end: 0.5))).offset(6, 0),
            ], spacing: -1.6)),
    ]

    // MARK: Sinema

    static let cinema: [BrollTitleDesign] = [
        // Fragman: geniş aralıklı serif büyük harfler bulanıktan yavaşça yaklaşır, üstte çizgiler arasında kısa satır
        BrollTitleDesign(
            id: "type.trailer", name: BrollWords("Fragman", "Trailer"), category: .typography,
            fields: [.kicker("Bu kış", "This winter", limit: 20), .title("Son liman", "The last harbor", limit: 26)],
            seconds: 5, enter: 1.4, exit: 0.8,
            colors: BrollTitleColors(text: tpC(1, 0.97, 0.92), accent: tpC(0.9, 0.75, 0.5)),
            uppercase: true, tags: ["cinematic", "sinematik", "trailer", "fragman", "movie", "film", "serif"], symbol: "film",
            exitAll: TKAnim(.fade, .blur(3), .scale(0.97), ease: .inCubic),
            root: .vstack([
                .hstack([
                    .rect(w: 10, h: 0.3, fill: .accent, shadow: tpDense, TKMotion(TKAnim(.scaleX(0, .trailing), ease: .outQuart, start: 0.4, end: 1))),
                    .text(0, TKStyle(font: .sans(.semibold), size: 4, tracking: 0.5, casing: .upper, fill: .text, shadow: tpDense, width: 0.5, lines: 1, floor: true),
                          TKMotion(TKAnim(.fade, ease: .outCubic, start: 0.35, end: 0.9))),
                    .rect(w: 10, h: 0.3, fill: .accent, shadow: tpDense, TKMotion(TKAnim(.scaleX(0, .leading), ease: .outQuart, start: 0.4, end: 1))),
                ], spacing: 2.4),
                .text(1, TKStyle(font: .caslon(), size: 14, tracking: 0.2, leading: 1.05, shadow: .strong, width: 0.92, lines: 2),
                      TKMotion(TKAnim(.fade, .blur(4), .scale(1.18), ease: .outQuart, end: 1))),
            ], spacing: 2)),

        // Anamorfik parlama: yatay ışık çizgisi ortadan uzar, başlık çizginin içinden dikey açılır, çizgi incelir
        BrollTitleDesign(
            id: "type.anamorphic", name: BrollWords("Anamorfik parlama", "Anamorphic flare"), category: .typography,
            fields: [.title("Deniz feneri", "Lighthouse", limit: 22), .subtitle("Bir belgesel", "A documentary", limit: 30)],
            enter: 1.3, exit: 0.55,
            colors: BrollTitleColors(text: .white, accent: tpC(0.35, 0.7, 1)),
            uppercase: true, tags: ["cinematic", "sinematik", "flare", "parlama", "anamorphic", "light", "ışık"], symbol: "light.max",
            exitAll: nil,
            root: .vstack([
                .layer([
                    .rect(w: 150, h: 0.35, fill: .white, glow: TKGlow(blur: 2, ink: .accent, opacity: 1),
                          TKMotion(TKAnim(.scaleX(0, .center), .fade, ease: .outExpo, end: 0.45),
                                   then: TKAnim(.scaleX(0.3, .center), .fade, ease: .inOutCubic, start: 0.5, end: 1))),
                    .text(0, TKStyle(font: .grotesk(.regular), size: 14, tracking: 0.32, leading: 1, shadow: .strong, glow: TKGlow(blur: 1.5, ink: .accent, opacity: 0.6),
                                     width: 0.9, lines: 1),
                          TKMotion(TKAnim(.scaleY(0, .center), .fade, ease: .outExpo, start: 0.25, end: 0.85),
                                   exit: TKAnim(.scaleY(0, .center), .fade, ease: .inExpo))),
                ]),
                .text(1, TKStyle(font: .grotesk(.medium), size: 3.8, tracking: 0.45, casing: .upper, fill: .text, shadow: tpDense, width: 0.8, lines: 1, floor: true),
                      TKMotion(TKAnim(.fade, ease: .outCubic, start: 0.65, end: 1), exit: TKAnim(.fade, ease: .inCubic, end: 0.5))),
            ], spacing: 1.4)),

        // Sinema şeritleri: üstte ve altta kalın şeritler karşı yanlardan gelir, aralarında başlık maskeyle açılır
        BrollTitleDesign(
            id: "type.cinema-bars", name: BrollWords("Sinema şeritleri", "Cinema bars"), category: .typography,
            fields: [.title("Kuzeye yolculuk", "Journey north", limit: 26), .kicker("Bölüm 1", "Part one", limit: 18)],
            enter: 1.1, exit: 0.55,
            colors: BrollTitleColors(text: .white, accent: tpC(0.95, 0.75, 0.4)),
            uppercase: true, tags: ["cinematic", "sinematik", "letterbox", "bars", "şerit", "film"], symbol: "rectangle.ratio.16.to.9",
            exitAll: nil,
            root: .vstack([
                .rect(w: .fill, h: 1.2, fill: .accent, shadow: .soft,
                      TKMotion(TKAnim(.scaleX(0, .leading), ease: .inOutExpo, end: 0.55), exit: TKAnim(.scaleX(0, .trailing), ease: .inExpo))),
                .text(1, TKStyle(font: .sans(.semibold), size: 4, tracking: 0.42, casing: .upper, fill: .text, shadow: tpDense, width: 0.8, lines: 1, floor: true),
                      TKMotion(TKAnim(.rise(.top), ease: .outExpo, start: 0.5, end: 1), exit: TKAnim(.fade, ease: .inCubic, end: 0.4))),
                .text(0, TKStyle(font: .condensed(.bold), size: 15, tracking: 0.06, leading: 0.95, shadow: .strong, width: 0.9, lines: 1),
                      TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: 0.35, end: 0.95), exit: TKAnim(.rise(.top), ease: .inExpo, end: 0.7))),
                .rect(w: .fill, h: 1.2, fill: .accent, shadow: .soft,
                      TKMotion(TKAnim(.scaleX(0, .trailing), ease: .inOutExpo, end: 0.55), exit: TKAnim(.scaleX(0, .leading), ease: .inExpo))),
            ], spacing: 1.6)),

        // Jenerik: iki görev ve ad çifti ortadaki eksene yaslanır, çiftler sırayla yukarı süzülerek belirir
        BrollTitleDesign(
            id: "type.credits", name: BrollWords("Jenerik", "Credits"), category: .typography,
            fields: [.role("Yönetmen", "Directed by", limit: 24).named("Görev 1", "Role 1"), .name("Ece Durmaz", "Nora Vance", limit: 28).named("Ad 1", "Name 1"),
                     .role("Müzik", "Music by", limit: 24).named("Görev 2", "Role 2"), .name("Kaan Öztürk", "Felix Rowe", limit: 28).named("Ad 2", "Name 2")],
            seconds: 5, enter: 1.3, exit: 0.7,
            colors: BrollTitleColors(text: .white, accent: tpC(0.85, 0.8, 0.7)),
            uppercase: false, tags: ["credits", "jenerik", "cinematic", "names", "isimler", "film"], symbol: "list.bullet.rectangle",
            exitAll: TKAnim(.fade, .move(0, 3), ease: .inCubic),
            root: .vstack([
                tpCreditRow(0, 1),
                tpCreditRow(2, 3),
            ], spacing: 2.4,
            TKMotion(TKAnim(.fade, .move(0, -3), .blur(1.2), by: .word, ease: .outCubic, end: 1, share: 0.65)))),
    ]

    /// Jenerik satırı: sağa yaslı küçük görev, ince ayraç, sola yaslı ad
    static func tpCreditRow(_ role: Int, _ name: Int) -> TKNode {
        .hstack([
            .text(role, TKStyle(font: .sans(.semibold), size: 4.2, tracking: 0.28, align: .trailing, casing: .upper, fill: .text.opacity(0.85), shadow: tpDense,
                                width: 0.36, lines: 1, floor: true)),
            .rect(w: 0.3, h: 7, fill: .accent, shadow: .soft),
            .text(name, TKStyle(font: .sans(.semibold), size: 9.5, tracking: -0.01, align: .leading, shadow: .strong, width: 0.4, lines: 1)),
        ], spacing: 2.4, align: .center)
    }

    // MARK: Bölüm, tarih, yer, geri sayım

    static let chapters: [BrollTitleDesign] = [
        // Dev numara: arkada iri kontur numara aşağıdan büyür, önünde bölüm etiketi ve serif başlık
        BrollTitleDesign(
            id: "type.chapter-numeral", name: BrollWords("Dev numara", "Big numeral"), category: .typography,
            fields: [.number("02", "02", limit: 3), .title("Pazar sabahı", "Sunday morning", limit: 28)],
            enter: 1.2, exit: 0.55,
            colors: BrollTitleColors(accent: tpC(1, 0.8, 0.35)),
            uppercase: false, tags: ["chapter", "bölüm", "number", "numara", "outline", "serif"], symbol: "number.square",
            exitAll: TKAnim(.fade, .blur(1.5), ease: .inCubic),
            root: .vstack([
                .fixed(BrollWords("BÖLÜM", "CHAPTER"), TKStyle(font: .sans(.bold), size: 3.6, tracking: 0.5, casing: .upper, fill: .text, shadow: tpDense,
                                                                width: 0.4, lines: 1, floor: true),
                       TKMotion(TKAnim(.fade, .spread(0.5), by: .char, ease: .outCubic, start: 0.3, end: 0.8, share: 0.8, order: .center))),
                .text(0, TKStyle(font: .didot(.bold), size: 40, tracking: -0.04, leading: 0.82, fill: nil, stroke: TKStroke(0.02, .accent),
                                 shadow: tpDense, width: 0.5, lines: 1),
                      TKMotion(TKAnim(.rise(.bottom), ease: .outQuart, end: 0.7))),
                .text(1, TKStyle(font: .didot(.regular, italic: true), size: 13, tracking: -0.01, leading: 1, casing: .asTyped, shadow: .strong,
                                 width: 0.8, lines: 2),
                      TKMotion(TKAnim(.fade, .blur(2), .move(0, -2), by: .word, ease: .outQuart, start: 0.4, end: 1, share: 0.7))),
            ], spacing: 0.8)),

        // Takvim yaprağı: iri gün numarası vurur, ince ayraç çizilir, ay ve gün adı yanından yükselir
        BrollTitleDesign(
            id: "type.date-stack", name: BrollWords("Takvim yaprağı", "Date stack"), category: .typography,
            fields: [.number("14", "14", limit: 3), .date("Şubat", "February", limit: 14), .kicker("Cumartesi · 2027", "Saturday · 2027", limit: 22)],
            enter: 1.1, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(1, 0.35, 0.4)),
            uppercase: true, tags: ["date", "tarih", "calendar", "takvim", "day", "gün"], symbol: "calendar",
            exitAll: nil,
            root: .hstack([
                .text(0, TKStyle(font: TKFont.din.fixed, size: 34, tracking: -0.03, leading: 0.88, fill: .accent, shadow: tpDense, width: 0.35, lines: 1),
                      TKMotion(TKAnim(.scale(0.4), .fade, ease: .outBackStrong, end: 0.5), exit: TKAnim(.scale(0.5), .fade, ease: .inExpo, start: 0.3))),
                .rect(w: 0.35, h: .fill, fill: .text, shadow: .soft,
                      TKMotion(TKAnim(.scaleY(0, .top), ease: .inOutExpo, start: 0.2, end: 0.65), exit: TKAnim(.scaleY(0, .bottom), ease: .inExpo))),
                .vstack([
                    .text(1, TKStyle(font: .sans(.heavy), size: 10, tracking: -0.01, leading: 1, align: .leading, shadow: .strong, width: 0.45, lines: 1),
                          TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: 0.4, end: 0.9), exit: TKAnim(.rise(.top), ease: .inExpo))),
                    .text(2, TKStyle(font: .sans(.medium), size: 4, tracking: 0.2, align: .leading, casing: .upper, shadow: tpDense, width: 0.45, lines: 1, floor: true),
                          TKMotion(TKAnim(.rise(.top), ease: .outExpo, start: 0.55, end: 1), exit: TKAnim(.fade, ease: .inCubic, end: 0.5))),
                ], spacing: 1, align: .leading),
            ], spacing: 2.6, align: .center)),

        // Konum iğnesi: iğne yukarıdan düşüp zıplar, yer adı iri, koordinatlar daktiloyla
        BrollTitleDesign(
            id: "type.location-pin", name: BrollWords("Konum iğnesi", "Location pin"), category: .typography,
            fields: [.place("Mavi koy", "Blue cove", limit: 24), .subtitle("36°33′ K · 29°08′ D", "36°33′ N · 29°08′ E", limit: 30)],
            enter: 1.2, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(1, 0.32, 0.3)),
            uppercase: false, tags: ["location", "konum", "place", "yer", "pin", "map", "harita", "travel", "seyahat"], symbol: "mappin.and.ellipse",
            exitAll: TKAnim(.fade, .move(0, -2), ease: .inCubic),
            root: .vstack([
                .vstack([
                    .layer([
                        .ellipse(w: 10, h: 10, fill: .accent, shadow: .soft),
                        .ellipse(w: 3.8, h: 3.8, fill: .white),
                    ]),
                    .triangle(w: 7.2, h: 6.4, point: .bottom, fill: .accent),
                ], spacing: -2.6,
                TKMotion(TKAnim(.move(0, 16), .fade, ease: .outBounce, end: 0.6))),
                .text(0, TKStyle(font: .sans(.heavy), size: 14, tracking: -0.03, leading: 1, shadow: .strong, width: 0.85, lines: 2),
                      TKMotion(TKAnim(.rise(.bottom), by: .line, ease: .outExpo, start: 0.3, end: 0.85, share: 0.7))),
                .text(1, TKStyle(font: TKFont.mono.fixed, size: 3.8, tracking: 0.04, casing: .asTyped, fill: .text, shadow: tpDense, width: 0.8, lines: 1, floor: true),
                      TKMotion(TKAnim(.appear, by: .char, ease: .linear, start: 0.55, end: 1, share: 0.05))),
            ], spacing: 1.2)),

        // Geri sayım: 3, 2, 1 sırayla büyükten vurup kaybolur, ardından başlık patlar (sayaç değil, sabit kareler)
        BrollTitleDesign(
            id: "type.countdown", name: BrollWords("Geri sayım", "Countdown"), category: .typography,
            fields: [.title("Başlıyoruz", "Here we go", limit: 18)],
            enter: 1.4, exit: 0.45,
            colors: BrollTitleColors(accent: tpC(1, 0.85, 0.2)),
            uppercase: true, tags: ["countdown", "geri sayım", "intro", "açılış", "3 2 1", "start"], symbol: "timer",
            exitAll: nil,
            root: .layer([
                tpCountNumber("3", 0.0), tpCountNumber("2", 0.2), tpCountNumber("1", 0.4),
                .ellipse(w: 30, h: 30, fill: nil, stroke: TKStroke(0.5, .accent), shadow: .soft,
                         TKMotion(TKAnim(.scale(0.6), .fade, ease: .outExpo, end: 0.2),
                                  then: TKAnim(.scale(1.8), .fade, ease: .outCubic, start: 0.58, end: 0.8))),
                .text(0, TKStyle(font: .condensed(.heavy), size: 22, tracking: -0.01, leading: 0.9, shadow: .strong, width: 0.9, lines: 1),
                      TKMotion(TKAnim(.scale(2.2), .blur(2), .fade, ease: .outExpo, start: 0.62, end: 0.95),
                               exit: TKAnim(.scale(0.6), .fade, ease: .inExpo))),
            ])),

        // Günlük damgası: kayıt noktası yanıp söner, gün etiketi kutuda, saat ve yer mono
        BrollTitleDesign(
            id: "type.vlog-stamp", name: BrollWords("Günlük damgası", "Vlog stamp"), category: .typography,
            fields: [.label("Gün 03", "Day 03", limit: 10), .kicker("07:45", "7:45 am", limit: 10), .place("Eski liman", "Old harbor", limit: 22)],
            enter: 1.0, exit: 0.45, anchor: .leading, position: CGPoint(x: 0.07, y: 0.84),
            colors: BrollTitleColors(text: .white, accent: tpC(1, 0.25, 0.25), tone: .white, slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["vlog", "günlük", "timestamp", "zaman", "day", "gün", "rec"], symbol: "record.circle",
            exitAll: TKAnim(.fade, .move(-3, 0), ease: .inCubic),
            root: .hstack([
                .ellipse(w: 3.8, h: 3.8, fill: .accent, shadow: .soft, TKMotion(TKAnim(.scale(0), ease: .outBackStrong, end: 0.3), loop: [.pulse(0.18, 1.2)])),
                .box(.text(0, TKStyle(font: .sans(.black), size: 9, tracking: 0.02, casing: .upper, fill: .black, shadow: nil, width: 0.3, lines: 1)),
                     fill: .tone, corner: 0.4, pad: 1.6, padY: 0.7, shadow: .soft,
                     TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, start: 0.15, end: 0.55))),
                .vstack([
                    .text(1, TKStyle(font: TKFont.monoBold.fixed, size: 5.6, align: .leading, casing: .asTyped, shadow: tpDense, width: 0.3, lines: 1),
                          TKMotion(TKAnim(.wipe(.leading), ease: .linear, start: 0.4, end: 0.7))),
                    .text(2, TKStyle(font: TKFont.mono.fixed, size: 4, tracking: 0.06, align: .leading, casing: .upper, shadow: tpDense, width: 0.35, lines: 1, floor: true),
                          TKMotion(TKAnim(.wipe(.leading), ease: .linear, start: 0.6, end: 1))),
                ], spacing: 0.6, align: .leading),
            ], spacing: 1.6, align: .center)),

        // İri istatistik: sayı bulanıktan vurur, birimi sağdan kayar, açıklama altından silinerek açılır
        BrollTitleDesign(
            id: "type.big-stat", name: BrollWords("İri istatistik", "Big stat"), category: .typography,
            fields: [.number("2.400", "2,400", limit: 8), .label("km", "km", limit: 6), .subtitle("iki tekerlekle üç ülke", "three countries on two wheels", limit: 40)],
            enter: 1.1, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(0.35, 0.95, 0.6), tone: tpC(0.05, 0.06, 0.06), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["stat", "istatistik", "number", "sayı", "data", "sport", "travel"], symbol: "chart.bar",
            exitAll: TKAnim(.fade, .scale(0.95), ease: .inCubic),
            root: .vstack([
                .hstack([
                    .text(0, TKStyle(font: .sans(.black), size: 30, tracking: -0.05, leading: 0.9, casing: .asTyped, shadow: .strong, width: 0.75, lines: 1),
                          TKMotion(TKAnim(.scale(1.6), .blur(3), .fade, ease: .outExpo, end: 0.6))),
                    .box(.text(1, TKStyle(font: .sans(.heavy), size: 7, tracking: -0.01, leading: 0.9, casing: .asTyped, fill: .tone, shadow: nil, width: 0.2, lines: 1)),
                         fill: .accent, corner: 0.6, pad: 1.4, padY: 0.6, shadow: .soft,
                         TKMotion(TKAnim(.scale(0), .rotate(-20), ease: .outBackStrong, start: 0.4, end: 0.85))).offset(0, 1.5),
                ], spacing: 1.2, align: .trailing),
                .gap(0.8),
                .text(2, TKStyle(font: .sans(.semibold), size: 4.8, tracking: 0.02, shadow: tpDense, width: 0.8, lines: 1, floor: true),
                      TKMotion(TKAnim(.wipe(.leading), ease: .outCubic, start: 0.55, end: 1))),
            ], spacing: 0.4)),
    ]

    static func tpCountNumber(_ n: String, _ t: Double) -> TKNode {
        .fixed(BrollWords(n), TKStyle(font: TKFont.din.fixed, size: 26, leading: 0.9, casing: .asTyped, fill: .accent, shadow: tpDense, width: 0.4, lines: 1),
               TKMotion(TKAnim(.scale(1.8), .fade, ease: .outExpo, start: t, end: t + 0.08),
                        then: TKAnim(.scale(0.6), .fade, ease: .inCubic, start: t + 0.14, end: t + 0.2)))
    }
}

// MARK: - Alıntı, açılış ve kapanış, dikey video

extension BrollTitlePackType {
    // MARK: Alıntı

    static let quotes: [BrollTitleDesign] = [
        // Büyük tırnak: dev renkli tırnak dönerek düşer, italik alıntı kelime kelime netleşir, imza çizgiyle gelir
        BrollTitleDesign(
            id: "type.big-quote", name: BrollWords("Büyük tırnak", "Big quote"), category: .typography,
            fields: [.text("Yol, yürüyene kendini gösterir.", "The road reveals itself to those who walk it.", limit: 90),
                     .name("Bir yolcu", "A traveler", limit: 30)],
            seconds: 5, enter: 1.4, exit: 0.6,
            colors: BrollTitleColors(accent: tpC(1, 0.75, 0.3)),
            uppercase: false, tags: ["quote", "alıntı", "söz", "serif", "italic", "italik"], symbol: "quote.opening",
            exitAll: TKAnim(.fade, .blur(1.5), ease: .inCubic),
            root: .vstack([
                .fixed(BrollWords("“"), TKStyle(font: .bodoni(.bold).fixed, size: 42, leading: 0.6, casing: .asTyped, fill: .accent, shadow: tpDense, width: 0.3, lines: 1),
                       TKMotion(TKAnim(.move(0, 8), .rotate(-30), .fade, ease: .outBack, end: 0.45))),
                .text(0, TKStyle(font: .baskerville(.semibold, italic: true), size: 10.5, tracking: -0.01, leading: 1.12, casing: .asTyped, shadow: .strong,
                                 width: 0.62, lines: 3),
                      TKMotion(TKAnim(.fade, .blur(1.6), .move(0, -1.5), by: .line, ease: .outCubic, start: 0.2, end: 0.9, share: 0.6))),
                .hstack([
                    .rect(w: 5, h: 0.3, fill: .accent, shadow: tpDense, TKMotion(TKAnim(.scaleX(0, .trailing), ease: .outExpo, start: 0.65, end: 1))),
                    .text(1, TKStyle(font: .sans(.semibold), size: 3.8, tracking: 0.25, casing: .upper, shadow: tpDense, width: 0.5, lines: 1, floor: true),
                          TKMotion(TKAnim(.fade, .move(-2, 0), ease: .outCubic, start: 0.7, end: 1))),
                ], spacing: 1.6),
            ], spacing: 1.6)),

        // Çubuklu alıntı: sola dayalı kalın renkli çubuk yukarıdan büyür, alıntı satır satır çubuğun yanından açılır
        BrollTitleDesign(
            id: "type.quote-bar", name: BrollWords("Çubuklu alıntı", "Quote bar"), category: .typography,
            fields: [.text("Her tabak, bir hikâyenin son cümlesidir.", "Every plate is the last line of a story.", limit: 90),
                     .name("Usta aşçı, 4. bölüm", "Head chef, episode 4", limit: 34)],
            seconds: 5, enter: 1.2, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.08, y: 0.5),
            colors: BrollTitleColors(accent: tpC(0.3, 0.85, 0.75)),
            uppercase: false, tags: ["quote", "alıntı", "bar", "çubuk", "interview", "röportaj"], symbol: "text.quote",
            exitAll: nil,
            root: .hstack([
                .rect(w: 1, h: .fill, fill: .accent, shadow: .soft,
                      TKMotion(TKAnim(.scaleY(0, .top), ease: .inOutExpo, end: 0.5), exit: TKAnim(.scaleY(0, .bottom), ease: .inExpo, start: 0.3))),
                .vstack([
                    .text(0, TKStyle(font: .grotesk(.medium), size: 10.5, tracking: -0.03, leading: 1.08, align: .leading, shadow: .strong, width: 0.55, lines: 3),
                          TKMotion(TKAnim(.rise(.bottom), by: .line, ease: .outExpo, start: 0.2, end: 0.85, share: 0.6),
                                   exit: TKAnim(.rise(.top), by: .line, ease: .inExpo, share: 0.7))),
                    .text(1, TKStyle(font: .grotesk(.bold), size: 3.8, tracking: 0.2, align: .leading, casing: .upper, fill: .text, shadow: tpDense,
                                     width: 0.6, lines: 1, floor: true),
                          TKMotion(TKAnim(.wipe(.leading), ease: .outCubic, start: 0.6, end: 1), exit: TKAnim(.fade, ease: .inCubic, end: 0.5))),
                ], spacing: 2, align: .leading),
            ], spacing: 3, align: .center)),
    ]

    // MARK: Açılış ve kapanış

    static let endCards: [BrollTitleDesign] = [
        // Teşekkürler: iri italik serif kelime bulanıktan gelir, altında el yazısı gibi kıvrılan çizgi açılır
        BrollTitleDesign(
            id: "type.thanks", name: BrollWords("Teşekkürler", "Thanks for watching"), category: .typography,
            fields: [.title("Teşekkürler", "Thank you", limit: 20), .subtitle("izlediğin için", "for watching", limit: 30)],
            enter: 1.2, exit: 0.6,
            colors: BrollTitleColors(accent: tpC(1, 0.5, 0.55)),
            uppercase: false, tags: ["end", "kapanış", "thanks", "teşekkür", "outro", "end card"], symbol: "heart",
            exitAll: TKAnim(.fade, .move(0, 3), .blur(1.5), ease: .inCubic),
            root: .vstack([
                .text(0, TKStyle(font: .bodoni(.regular, italic: true), size: 20, tracking: -0.02, leading: 1, casing: .asTyped, shadow: .strong, width: 0.9, lines: 1),
                      TKMotion(TKAnim(.fade, .blur(3), .spread(0.4), by: .word, ease: .outQuart, end: 0.8, share: 0.75))),
                .rect(w: 14, h: 0.4, fill: .accent, corner: 0.2, shadow: tpDense, TKMotion(TKAnim(.scaleX(0, .center), ease: .inOutExpo, start: 0.4, end: 0.85))),
                .text(1, TKStyle(font: .sans(.semibold), size: 4.4, tracking: 0.45, casing: .upper, shadow: tpDense, width: 0.8, lines: 1, floor: true),
                      TKMotion(TKAnim(.fade, .spread(0.6), by: .char, ease: .outCubic, start: 0.5, end: 1, share: 0.8, order: .center))),
            ], spacing: 1.4)),

        // Abone ol düğmesi: düğme zıplar, imleç gelip tıklar, düğme "abone olundu" durumuna döner
        BrollTitleDesign(
            id: "type.subscribe", name: BrollWords("Abone ol düğmesi", "Subscribe button"), category: .typography,
            fields: [.label("Abone ol", "Subscribe", limit: 18).named("Düğme", "Button"), .label("Abone olundu", "Subscribed", limit: 18).named("Basılınca", "After click"),
                     .kicker("Her hafta yeni tarif", "New recipes every week", limit: 30)],
            seconds: 4, enter: 1.4, exit: 0.45, position: CGPoint(x: 0.5, y: 0.3),
            colors: BrollTitleColors(text: .white, accent: tpC(1, 0.2, 0.25), tone: tpC(0.25, 0.25, 0.28), slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["subscribe", "abone", "button", "düğme", "end card", "kapanış", "social", "follow"], symbol: "hand.tap",
            exitAll: TKAnim(.fade, .scale(0.9), ease: .inCubic),
            root: .vstack([
                .layer([
                    .box(.text(0, TKStyle(font: .sans(.heavy), size: 7, tracking: 0.06, casing: .user, fill: .text, shadow: nil, width: 0.5, lines: 1)),
                         fill: .accent, corner: 99, pad: 4, padY: 1.8, shadow: .lift,
                         TKMotion(TKAnim(.scale(0), ease: .outBackStrong, end: 0.3),
                                  then: TKAnim(.scale(0.85), .fade, ease: .inCubic, start: 0.66, end: 0.72))),
                    .box(.text(1, TKStyle(font: .sans(.heavy), size: 7, tracking: 0.06, casing: .user, fill: .text, shadow: nil, width: 0.5, lines: 1)),
                         fill: .tone, corner: 99, pad: 4, padY: 1.8, shadow: .lift,
                         TKMotion(TKAnim(.scale(0.85), .fade, ease: .outBackStrong, start: 0.7, end: 0.9))),
                    .layer([
                        .triangle(w: 5.4, h: 7, point: .top, fill: .black.opacity(0.85)),
                        .triangle(w: 3.6, h: 4.8, point: .top, fill: .white).offset(0, -0.5),
                    ], TKMotion(TKAnim(.move(16, -12), .fade, ease: .outCubic, start: 0.3, end: 0.64),
                                then: TKAnim(.fade, ease: .inCubic, start: 0.88, end: 1))).offset(6, -4.5),
                ]),
                .text(2, TKStyle(font: .sans(.semibold), size: 4.4, tracking: 0.04, casing: .asTyped, shadow: tpDense, width: 0.8, lines: 1, floor: true),
                      TKMotion(TKAnim(.fade, .move(0, 1.2), ease: .outCubic, start: 0.75, end: 1))),
            ], spacing: 1.6)),

        // Sonraki video: başlık ve iki boş video yuvası; yuvalar sırayla zıplar, kullanıcı üstüne kendi kliplerini koyar
        BrollTitleDesign(
            id: "type.end-screen", name: BrollWords("Kapanış ekranı", "End screen"), category: .typography,
            fields: [.title("Sıradaki yolculuk", "Up next", limit: 24), .subtitle("Bir sonraki bölümde görüşürüz", "See you in the next episode", limit: 40)],
            seconds: 6, enter: 1.2, exit: 0.5,
            colors: BrollTitleColors(accent: tpC(1, 0.8, 0.25), tone: tpC(0.05, 0.05, 0.06), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["end screen", "kapanış", "outro", "next", "sonraki", "video"], symbol: "rectangle.split.2x1",
            exitAll: TKAnim(.fade, .scale(0.96), ease: .inCubic),
            root: .vstack([
                .text(0, TKStyle(font: .sans(.heavy), size: 13, tracking: -0.03, leading: 1, shadow: .strong, width: 0.9, lines: 1),
                      TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, end: 0.6))),
                .hstack([tpSlot(0.2), tpSlot(0.35)], spacing: 4,
                        TKMotion(TKAnim(.scale(0.6), .fade, by: .word, ease: .outBack, start: 0.2, end: 0.9, share: 0.75))),
                .text(1, TKStyle(font: .sans(.semibold), size: 4.4, tracking: 0.02, shadow: tpDense, width: 0.8, lines: 1, floor: true),
                      TKMotion(TKAnim(.fade, ease: .outCubic, start: 0.65, end: 1))),
            ], spacing: 2.4)),
    ]

    /// Kapanış ekranında boş video yuvası (16:9 çerçeve, ortada oynat üçgeni)
    static func tpSlot(_ d: Double) -> TKNode {
        .layer([
            .rect(w: 48, h: 27, fill: .tone.opacity(0.55), stroke: TKStroke(0.4, .text), corner: 1.2, shadow: .lift),
            .triangle(w: 5, h: 6, point: .trailing, fill: .accent),
        ])
    }

    // MARK: Dikey video

    static let vertical: [BrollTitleDesign] = [
        // Dikey kanca: kelimeler alt alta dev boyda tek tek vurur, son kelime renkli; dikey video için dar ve uzun
        BrollTitleDesign(
            id: "type.vertical-hook", name: BrollWords("Dikey kanca", "Vertical hook"), category: .typography,
            fields: [.text("Bunu kimse sana söylemedi", "Nobody told you this", limit: 40)],
            enter: 1.3, exit: 0.45, position: CGPoint(x: 0.5, y: 0.55),
            colors: BrollTitleColors(accent: tpC(1, 0.9, 0.2)),
            uppercase: true, tags: ["vertical", "dikey", "hook", "kanca", "shorts", "reels", "social", "stack"], symbol: "rectangle.portrait",
            exitAll: nil,
            root: .text(0, TKStyle(font: .narrow(.black), size: 19, tracking: -0.02, leading: 0.86, shadow: .strong, width: 0.5, lines: 5,
                                   accentWords: .last),
                        TKMotion(TKAnim(.scale(0.2), .fade, .rotate(-8), by: .word, ease: .outBackStrong, end: 1, share: 0.3),
                                 exit: TKAnim(.move(0, -6), .fade, by: .word, ease: .inExpo, share: 0.5)))),

        // Devamı geliyor: dikey kart, iri "2" numaralı rozet, altında yukarı çağıran oklar sırayla yanar
        BrollTitleDesign(
            id: "type.part-two", name: BrollWords("Devamı geliyor", "Part two"), category: .typography,
            fields: [.kicker("Devamı", "Part", limit: 14), .number("2", "2", limit: 3), .label("Takipte kal", "Stay tuned", limit: 20)],
            enter: 1.2, exit: 0.45, position: CGPoint(x: 0.5, y: 0.5),
            colors: BrollTitleColors(text: .white, accent: tpC(0.45, 0.4, 1), tone: tpC(0.06, 0.06, 0.08), slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["vertical", "dikey", "part 2", "devamı", "series", "follow", "social"], symbol: "2.circle",
            exitAll: TKAnim(.fade, .scale(0.9), ease: .inCubic),
            root: .vstack([
                .text(0, TKStyle(font: .sans(.heavy), size: 8, tracking: 0.14, casing: .upper, shadow: .strong, width: 0.6, lines: 1),
                      TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, end: 0.45))),
                .layer([
                    .ellipse(w: 30, h: 30, fill: .accent, shadow: .lift,
                             TKMotion(TKAnim(.scale(0), ease: .outBackStrong, start: 0.15, end: 0.6))),
                    .text(1, TKStyle(font: .sans(.black), size: 28, tracking: -0.04, leading: 0.9, casing: .asTyped, shadow: nil, width: 0.3, lines: 1),
                          TKMotion(TKAnim(.scale(2), .fade, ease: .outExpo, start: 0.35, end: 0.8))),
                ]),
                .vstack([
                    .triangle(w: 6, h: 3, point: .bottom, fill: .text.opacity(0.4)),
                    .triangle(w: 6, h: 3, point: .bottom, fill: .text.opacity(0.7)),
                    .triangle(w: 6, h: 3, point: .bottom, fill: .text),
                ], spacing: 0.8,
                TKMotion(TKAnim(.fade, .move(0, 2), by: .word, ease: .outCubic, start: 0.55, end: 0.9, share: 0.5))),
                .box(.text(2, TKStyle(font: .sans(.heavy), size: 5.5, tracking: 0.12, casing: .upper, fill: .text, shadow: nil, width: 0.6, lines: 1)),
                     fill: .tone, corner: 99, pad: 2.6, padY: 1.2, shadow: .lift,
                     TKMotion(TKAnim(.scaleX(0, .center), .fade, ease: .outBack, start: 0.7, end: 1))),
            ], spacing: 1.6)),

        // Numaralı ipuçları: dikey liste, numaralar renkli dairelerde zıplar, maddeler sağa doğru açılır
        BrollTitleDesign(
            id: "type.tip-list", name: BrollWords("Numaralı ipuçları", "Tip list"), category: .typography,
            fields: [.title("Erken kalk", "Wake up early", limit: 22).named("Madde 1", "Item 1"), .title("Bol su iç", "Drink more water", limit: 22).named("Madde 2", "Item 2"),
                     .title("Her gün yürü", "Walk every day", limit: 22).named("Madde 3", "Item 3")],
            seconds: 5, enter: 1.3, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.1, y: 0.5),
            colors: BrollTitleColors(text: .white, accent: tpC(1, 0.45, 0.3), tone: .white, slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["list", "liste", "tips", "ipucu", "steps", "adım", "vertical", "dikey"], symbol: "list.number",
            exitAll: nil,
            root: .vstack([tpTip("1", 0), tpTip("2", 1), tpTip("3", 2)], spacing: 2.4, align: .leading,
                          TKMotion(TKAnim(.fade, .move(-4, 0), by: .word, ease: .outExpo, end: 1, share: 0.55),
                                   exit: TKAnim(.fade, .move(-4, 0), by: .word, ease: .inExpo, share: 0.6, order: .reverse)))),
    ]

    static func tpTip(_ n: String, _ field: Int) -> TKNode {
        .hstack([
            .layer([
                .ellipse(w: 10, h: 10, fill: .accent, shadow: .soft),
                .fixed(BrollWords(n), TKStyle(font: .sans(.black).fixed, size: 7, casing: .asTyped, fill: .white, shadow: nil, width: 0.1, lines: 1)),
            ]),
            .text(field, TKStyle(font: .sans(.heavy), size: 9, tracking: -0.025, leading: 1, align: .leading, shadow: .strong, width: 0.6, lines: 1)),
        ], spacing: 2.4, align: .center)
    }
}
