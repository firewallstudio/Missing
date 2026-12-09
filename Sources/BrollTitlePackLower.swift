import Foundation
import CoreGraphics

// MARK: - B-roll başlık paketi (Lower)
//
// Bu dosya paket ajanının: tasarımlar veri olarak, BrollTitleKit.swift türleriyle (bkz. TITLEKIT.md).
// Alt bantlar kullanıma göre gruplu: söyleşi ve belgesel, haber ve canlı, sosyal medya, podcast ve sohbet,
// yer ve tarih, alıntı ve altyazı, spor ve oyun, düğün ve etkinlik, teknoloji ve ürün, dikey video.

enum BrollTitlePackLower {
    static let designs: [BrollTitleDesign] = interview + news + social + talk + place + quote + sport + event + tech + vertical + extra

    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> BrollRGBA { BrollRGBA(r: r, g: g, b: b) }

    // MARK: Söyleşi ve belgesel

    static let interview: [BrollTitleDesign] = [
        // Yan çubuklu plaka: dikey vurgu çubuğu ortadan büyür, koyu plaka çubuğun arkasından açılır, ad yükselir
        BrollTitleDesign(
            id: "lower.side-plate", name: BrollWords("Çubuklu plaka", "Side bar plate"), category: .lowerThird,
            fields: [.name("Şebnem Arıkoğlu", "Clara Whitfield", limit: 34),
                     .role("Deniz biyoloğu, araştırma ekibi", "Marine biologist, field team", limit: 54)],
            enter: 1.0, exit: 0.6, anchor: .leading, position: CGPoint(x: 0.07, y: 0.19),
            colors: BrollTitleColors(text: .white, accent: rgb(0.2, 0.62, 1), tone: rgb(0.05, 0.07, 0.1), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["plate", "plaka", "corporate", "kurumsal", "interview", "röportaj"], symbol: "sidebar.left",
            exitAll: nil,
            root: .hstack([
                .rect(w: 1.1, h: .fill, fill: .accent,
                      TKMotion(TKAnim(.scaleY(0, .center), ease: .outExpo, end: 0.4),
                               exit: TKAnim(.scaleY(0, .center), ease: .inExpo, start: 0.5))),
                .layer([
                    .rect(w: .fill, h: .fill, fill: .tone.opacity(0.84), shadow: .lift,
                          TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, start: 0.18, end: 0.75),
                                   exit: TKAnim(.wipe(.leading), ease: .inExpo, start: 0.2, end: 0.75))),
                    .vstack([
                        .text(0, TKStyle(font: .grotesk(.bold), size: 9.2, tracking: -0.015, align: .leading, shadow: nil, width: 0.52, lines: 2),
                              TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: 0.35, end: 0.9),
                                       exit: TKAnim(.rise(.bottom), ease: .inCubic, start: 0.2, end: 0.55))),
                        .text(1, TKStyle(font: .grotesk(.medium), size: 4.4, tracking: 0.02, align: .leading, fill: .text.opacity(0.8),
                                         shadow: nil, width: 0.52, lines: 2, floor: true),
                              TKMotion(TKAnim(.wipe(.leading), ease: .outCubic, start: 0.55, end: 1),
                                       exit: TKAnim(.fade, ease: .inCubic, end: 0.22))),
                    ], spacing: 0.9, align: .leading),
                ], pad: 2.6, padY: 1.7, align: .leading),
            ], spacing: 0, align: .center)),

        // Serif çizgi: ince altın çizgi soldan çizilir, serif ad kelime kelime bulanıktan netleşir, görev açılır
        BrollTitleDesign(
            id: "lower.serif-rule", name: BrollWords("Serif çizgi", "Serif rule"), category: .lowerThird,
            fields: [.name("Leyla Gümüşsoy", "Evelyn Marsh", limit: 34),
                     .role("Belgesel yönetmeni", "Documentary director", limit: 50)],
            enter: 1.2, exit: 0.6, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: rgb(1, 0.97, 0.92), accent: rgb(0.88, 0.73, 0.48)),
            uppercase: false, tags: ["serif", "elegant", "zarif", "documentary", "belgesel"], symbol: "line.3.horizontal.decrease",
            root: .vstack([
                .rect(w: 12, h: 0.28, fill: .accent, shadow: .soft,
                      TKMotion(TKAnim(.scaleX(0, .leading), ease: .inOutCubic, end: 0.5),
                               exit: TKAnim(.scaleX(0, .trailing), ease: .inCubic, end: 0.6))),
                .text(0, TKStyle(font: .baskerville(.regular), size: 10.8, tracking: 0.005, align: .leading, shadow: .strong, width: 0.55, lines: 2),
                      TKMotion(TKAnim(.fade, .blur(1.4), .move(0, -1.2), by: .word, ease: .outQuart, start: 0.15, end: 0.85, share: 0.7),
                               exit: TKAnim(.fade, .blur(1.2), ease: .inCubic))),
                .text(1, TKStyle(font: .futura(.medium), size: 4, tracking: 0.3, align: .leading, casing: .upper, fill: .accent,
                                 shadow: .strong, width: 0.55, lines: 2, floor: true),
                      TKMotion(TKAnim(.fade, .spread(0.35), by: .word, ease: .outCubic, start: 0.45, end: 1, share: 0.8))),
            ], spacing: 1.3, align: .leading)),

        // Ortada serif: görev üstte aralıklı büyük harf, altında iki yanından çizgilerin uzandığı serif ad
        BrollTitleDesign(
            id: "lower.flank-serif", name: BrollWords("Kanatlı serif", "Flanked serif"), category: .lowerThird,
            fields: [.name("Ahmet Çağlar", "Henry Calloway", limit: 30),
                     .role("Tarihçi", "Historian", limit: 40)],
            enter: 1.2, exit: 0.6, position: CGPoint(x: 0.5, y: 0.17),
            colors: BrollTitleColors(text: .white, accent: rgb(0.95, 0.78, 0.55)),
            uppercase: false, tags: ["serif", "center", "orta", "elegant", "documentary"], symbol: "text.aligncenter",
            root: .vstack([
                .text(1, TKStyle(font: .futura(.bold), size: 4, tracking: 0.42, casing: .upper, fill: .text, shadow: .strong,
                                 width: 0.6, lines: 1, floor: true),
                      TKMotion(TKAnim(.fade, .move(0, -1.2), ease: .outCubic, start: 0.45, end: 1))),
                .hstack([
                    .rect(w: 7, h: 0.32, fill: .accent, shadow: .strong,
                          TKMotion(TKAnim(.scaleX(0, .trailing), ease: .outExpo, start: 0.3, end: 0.95),
                                   exit: TKAnim(.scaleX(0, .trailing), ease: .inCubic))),
                    .text(0, TKStyle(font: .caslon(), size: 10.8, tracking: 0.02, shadow: .strong, width: 0.7, lines: 1),
                          TKMotion(TKAnim(.fade, .scale(1.08), .blur(1.6), ease: .outQuart, end: 0.7),
                                   exit: TKAnim(.fade, .blur(1.2), ease: .inCubic))),
                    .rect(w: 7, h: 0.32, fill: .accent, shadow: .strong,
                          TKMotion(TKAnim(.scaleX(0, .leading), ease: .outExpo, start: 0.3, end: 0.95),
                                   exit: TKAnim(.scaleX(0, .leading), ease: .inCubic))),
                ], spacing: 2.6, align: .center),
            ], spacing: 0.6)),

        // Açık kart: beyaz yuvarlak köşeli kart yaylanarak açılır, isteğe bağlı kare avatar, koyu yazı, durum noktası
        BrollTitleDesign(
            id: "lower.light-card", name: BrollWords("Açık kart", "Light card"), category: .lowerThird,
            fields: [.name("Zeynep Öztürkmen", "Nora Lindqvist", limit: 32),
                     .role("Ürün tasarımcısı", "Product designer", limit: 44)],
            enter: 0.95, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: rgb(0.09, 0.09, 0.11), accent: rgb(0.16, 0.78, 0.45), tone: .white, slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["card", "kart", "avatar", "light", "açık", "clean"], symbol: "person.text.rectangle",
            root: .layer([
                .rect(w: .fill, h: .fill, fill: .tone.opacity(0.95), corner: 1.6, shadow: .lift,
                      TKMotion(TKAnim(.scale(0.86), .fade, .move(0, -2), ease: .outBack, end: 0.55),
                               exit: TKAnim(.scale(0.94), .fade, ease: .inCubic))),
                .hstack([
                    .image(height: 12, corner: 1.2, shadow: nil, optional: true,
                           TKMotion(TKAnim(.scale(0.6), .fade, ease: .outBack, start: 0.25, end: 0.75))),
                    .vstack([
                        .text(0, TKStyle(font: .grotesk(.bold), size: 8.4, tracking: -0.015, align: .leading, shadow: nil, width: 0.5, lines: 2),
                              TKMotion(TKAnim(.fade, .move(0, -1.5), ease: .outCubic, start: 0.3, end: 0.8))),
                        .hstack([
                            .ellipse(w: 1.3, h: 1.3, fill: .accent,
                                     TKMotion(TKAnim(.scale(0), ease: .outBackStrong, start: 0.55, end: 0.9))),
                            .text(1, TKStyle(font: .grotesk(.medium), size: 4.3, align: .leading, fill: .text.opacity(0.65),
                                             shadow: nil, width: 0.46, lines: 2, floor: true),
                                  TKMotion(TKAnim(.fade, .move(0, -1.2), ease: .outCubic, start: 0.45, end: 0.95))),
                        ], spacing: 1, align: .center),
                    ], spacing: 0.7, align: .leading),
                ], spacing: 2, align: .center),
            ], pad: 2.6, padY: 1.9, align: .leading,
            TKMotion(exit: TKAnim(.fade, ease: .inCubic, end: 0.6)))),

        // Fosforlu kalem: vurgu bandı adın alt yarısını soldan boyar, ad üstünde, görev aralıklı büyük harf
        BrollTitleDesign(
            id: "lower.highlighter", name: BrollWords("Fosforlu kalem", "Highlighter"), category: .lowerThird,
            fields: [.name("Ebru Saraçoğlu", "Tessa Vaughn", limit: 30),
                     .role("Mimar, şehir plancısı", "Architect, urban planner", limit: 44)],
            enter: 1.0, exit: 0.55, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.28, 0.42)),
            uppercase: false, tags: ["marker", "kalem", "highlight", "vurgu", "social"], symbol: "highlighter",
            root: .vstack([
                .layer([
                    .rect(w: .fill, h: 3.8, fill: .accent.opacity(0.92),
                          TKMotion(TKAnim(.scaleX(0, .leading), ease: .inOutCubic, end: 0.55),
                                   exit: TKAnim(.scaleX(0, .trailing), ease: .inCubic, start: 0.3))).offset(0, -1.6),
                    .text(0, TKStyle(font: .sans(.heavy), size: 9.8, tracking: -0.02, align: .leading, shadow: .strong, width: 0.8, lines: 1),
                          TKMotion(TKAnim(.fade, .move(-2, 0), by: .word, ease: .outExpo, start: 0.2, end: 0.8, share: 0.7),
                                   exit: TKAnim(.fade, .move(2, 0), ease: .inCubic, end: 0.7))),
                ], pad: 1, padY: 0),
                .layer([
                    .text(1, TKStyle(font: .sans(.semibold), size: 4.2, tracking: 0.18, align: .leading, casing: .upper, shadow: .strong,
                                     width: 0.55, lines: 2, floor: true),
                          TKMotion(TKAnim(.rise(.top), ease: .outExpo, start: 0.5, end: 1))),
                ], pad: 1, padY: 0),
            ], spacing: 0.6, align: .leading)),

        // Sağ kenar: sağa yaslı ad ve görev, sağda dikey çubuk yukarıdan iner, yazılar çubuğun arkasından kayar
        BrollTitleDesign(
            id: "lower.edge-right", name: BrollWords("Sağ kenar", "Right edge"), category: .lowerThird,
            fields: [.name("Burak Şenyüz", "Daniel Okafor", limit: 32),
                     .role("Ekonomi muhabiri", "Business correspondent", limit: 48)],
            enter: 0.9, exit: 0.5, anchor: .trailing, position: CGPoint(x: 0.93, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.6, 0.12)),
            uppercase: true, tags: ["right", "sağ", "bar", "çubuk", "condensed"], symbol: "text.alignright",
            exitAll: nil,
            root: .hstack([
                .vstack([
                    .text(0, TKStyle(font: .condensed(.bold), size: 10.6, tracking: 0.01, align: .trailing, shadow: .strong, width: 0.5, lines: 2),
                          TKMotion(TKAnim(.rise(.trailing), ease: .outExpo, start: 0.25, end: 0.85),
                                   exit: TKAnim(.rise(.trailing), ease: .inExpo, end: 0.6))),
                    .text(1, TKStyle(font: .condensed(.medium), size: 4.8, tracking: 0.12, align: .trailing, casing: .upper,
                                     fill: .text, shadow: .strong, width: 0.5, lines: 2, floor: true),
                          TKMotion(TKAnim(.rise(.trailing), ease: .outExpo, start: 0.45, end: 1),
                                   exit: TKAnim(.rise(.trailing), ease: .inExpo, end: 0.5))),
                ], spacing: 0.4, align: .trailing),
                .rect(w: 0.9, h: .fill, fill: .accent, shadow: .soft,
                      TKMotion(TKAnim(.scaleY(0, .top), ease: .outExpo, end: 0.45),
                               exit: TKAnim(.scaleY(0, .bottom), ease: .inExpo, start: 0.4))),
            ], spacing: 2, align: .center)),

        // Nokta ve ince ad: vurgu noktası aşarak belirir, ince ağırlıklı ad harf harf toplanır
        BrollTitleDesign(
            id: "lower.dot-light", name: BrollWords("Nokta ve ince ad", "Dot and light name"), category: .lowerThird,
            fields: [.name("Melis Doğançay", "Iris Novak", limit: 30),
                     .role("Seramik sanatçısı", "Ceramic artist", limit: 44)],
            enter: 1.1, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.5, 0.35)),
            uppercase: false, tags: ["minimal", "light", "ince", "dot", "nokta", "tracking"], symbol: "circle.fill",
            root: .hstack([
                .vstack([
                    .ellipse(w: 2.6, h: 2.6, fill: .accent, shadow: .soft,
                             TKMotion(TKAnim(.scale(0), ease: .outBackStrong, end: 0.4),
                                      exit: TKAnim(.scale(0), ease: .inCubic, start: 0.4))),
                    .rect(w: 0.22, h: 7, fill: .accent.opacity(0.7),
                          TKMotion(TKAnim(.scaleY(0, .top), ease: .outCubic, start: 0.3, end: 0.8),
                                   exit: TKAnim(.scaleY(0, .top), ease: .inCubic))),
                ], spacing: 0.8, align: .center),
                .vstack([
                    .text(0, TKStyle(font: .sans(.regular), size: 10.4, tracking: 0.02, align: .leading, shadow: TKShadow(blur: 1.2, y: 0.3, opacity: 0.68), width: 0.8, lines: 1),
                          TKMotion(TKAnim(.fade, .spread(0.5), by: .char, ease: .outQuart, start: 0.15, end: 0.9, share: 0.75),
                                   exit: TKAnim(.fade, .move(0, 1.5), ease: .inCubic))),
                    .text(1, TKStyle(font: .sans(.medium), size: 4.4, tracking: 0.04, align: .leading, fill: .text.opacity(0.9),
                                     shadow: .strong, width: 0.55, lines: 2, floor: true),
                          TKMotion(TKAnim(.fade, .move(0, -1), ease: .outCubic, start: 0.55, end: 1),
                                   exit: TKAnim(.fade, ease: .inCubic, end: 0.6))),
                ], spacing: 0.3, align: .leading),
            ], spacing: 2, align: .leading)),

        // Basamaklı kutular: önce görev sekmesi açılır, ad kutusu onun altından aşağı doğru katlanarak açılır
        BrollTitleDesign(
            id: "lower.fold-down", name: BrollWords("Katlanan kutular", "Fold-down boxes"), category: .lowerThird,
            fields: [.name("Okan Kalaycıoğlu", "Marcus Reed", limit: 30),
                     .role("Konuk şef", "Guest chef", limit: 30)],
            enter: 1.0, exit: 0.55, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: rgb(0.08, 0.08, 0.1), accent: rgb(0.98, 0.42, 0.12), tone: rgb(0.98, 0.97, 0.94),
                                     slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["box", "kutu", "fold", "katla", "stack", "tab"], symbol: "square.stack",
            exitAll: nil,
            root: .vstack([
                .box(.text(1, TKStyle(font: .futura(.bold), size: 4, tracking: 0.2, align: .leading, casing: .upper, fill: .white,
                                      shadow: nil, width: 0.5, lines: 1, floor: true),
                           TKMotion(TKAnim(.fade, ease: .outCubic, start: 0.15, end: 0.35))),
                     fill: .accent, pad: 1.5, padY: 0.75,
                     boxMotion: TKMotion(TKAnim(.scaleX(0, .leading), ease: .outExpo, end: 0.3)),
                     TKMotion(exit: TKAnim(.wipe(.leading), ease: .inExpo, start: 0.45))),
                .box(.text(0, TKStyle(font: .futura(.bold), size: 8.8, tracking: -0.01, align: .leading, shadow: nil, width: 0.55, lines: 2),
                           TKMotion(TKAnim(.rise(.top), ease: .outExpo, start: 0.45, end: 1),
                                    exit: TKAnim(.rise(.top), ease: .inCubic, end: 0.4))),
                     fill: .tone, pad: 2, padY: 1.2, shadow: .lift,
                     boxMotion: TKMotion(TKAnim(.scaleY(0, .top), ease: .outExpo, start: 0.25, end: 0.75),
                                         exit: TKAnim(.scaleY(0, .top), ease: .inExpo, start: 0.25, end: 0.8))),
            ], spacing: 0, align: .leading)),
    ]

    // MARK: Haber ve canlı

    static let news: [BrollTitleDesign] = [
        // Son dakika: vurgu etiketi vurarak gelir, beyaz başlık kutusu ve koyu alt satır sırayla soldan açılır
        BrollTitleDesign(
            id: "lower.breaking", name: BrollWords("Son dakika", "Breaking"), category: .lowerThird,
            fields: [.title("Köprü trafiğe yeniden açıldı", "Harbour bridge reopens to traffic", limit: 60),
                     .subtitle("Çalışmalar planlanandan iki gün önce bitti", "Repairs finished two days ahead of schedule", limit: 80)],
            enter: 1.0, exit: 0.55, anchor: .leading, position: CGPoint(x: 0.07, y: 0.18),
            colors: BrollTitleColors(text: rgb(0.07, 0.07, 0.09), accent: rgb(0.88, 0.1, 0.16), tone: .white, slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["news", "haber", "breaking", "son dakika", "headline"], symbol: "exclamationmark.bubble",
            exitAll: nil,
            root: .vstack([
                .box(.fixed(BrollWords("SON DAKİKA", "BREAKING"),
                            TKStyle(font: TKFont.narrow(.black).fixed, size: 4.8, tracking: 0.1, casing: .upper, fill: .white, shadow: nil,
                                    lines: 1, floor: true)),
                     fill: .accent, pad: 1.6, padY: 0.7,
                     TKMotion(TKAnim(.scale(1.6), .fade, ease: .outBackStrong, end: 0.35),
                              exit: TKAnim(.wipe(.leading), ease: .inExpo, start: 0.5), loop: [.shine(2.8, 5)])),
                .box(.text(0, TKStyle(font: .narrow(.bold), size: 8.4, tracking: -0.01, leading: 1.05, align: .leading, shadow: nil, width: 0.62, lines: 2),
                           TKMotion(TKAnim(.rise(.bottom), by: .line, ease: .outExpo, start: 0.4, end: 0.9, share: 0.8))),
                     fill: .tone, pad: 2, padY: 1.1, shadow: .lift,
                     boxMotion: TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, start: 0.2, end: 0.7)),
                     TKMotion(exit: TKAnim(.wipe(.leading), ease: .inExpo, start: 0.2, end: 0.8))),
                .box(.text(1, TKStyle(font: .grotesk(.medium), size: 4.4, align: .leading, fill: .white, shadow: nil, width: 0.62, lines: 2, floor: true),
                           TKMotion(TKAnim(.fade, .move(-2, 0), ease: .outCubic, start: 0.6, end: 1))),
                     fill: .rgb(0.08, 0.08, 0.1).opacity(0.9), pad: 2, padY: 0.9,
                     boxMotion: TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, start: 0.4, end: 0.9)),
                     TKMotion(exit: TKAnim(.wipe(.leading), ease: .inExpo, end: 0.6))),
            ], spacing: 0, align: .leading)),

        // Kayan şerit: ekranın altında tam genişlik bant, solda etiket, sağda sürekli akan haber metni
        BrollTitleDesign(
            id: "lower.ticker", name: BrollWords("Kayan şerit", "News ticker"), category: .lowerThird,
            fields: [.label("Gündem", "Update", limit: 14),
                     .text("Kıyı yolunda bakım çalışması hafta sonu sürecek • Yarın hava parçalı bulutlu",
                           "Coastal road works continue through the weekend • Partly cloudy tomorrow",
                           limit: 90)],
            seconds: 6, enter: 0.8, exit: 0.5, position: CGPoint(x: 0.5, y: 0.075), fullWidth: true,
            colors: BrollTitleColors(text: .white, accent: rgb(0.1, 0.45, 0.95), tone: rgb(0.05, 0.06, 0.09), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["ticker", "şerit", "marquee", "kayan", "news", "haber", "crawl"], symbol: "text.line.first.and.arrowtriangle.forward",
            exitAll: nil,
            root: .layer([
                .rect(w: .fill, h: .fill, fill: .tone.opacity(0.92),
                      TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, end: 0.6))),
                .hstack([
                    .box(.text(0, TKStyle(font: TKFont.din.fixed, size: 6, tracking: 0.08, casing: .upper, fill: .white, shadow: nil, lines: 1, floor: true)),
                         fill: .accent, pad: 2.4, padY: 1.3,
                         TKMotion(TKAnim(.wipe(.bottom), ease: .outExpo, start: 0.25, end: 0.75))),
                    .text(1, TKStyle(font: .grotesk(.medium), size: 5, align: .leading, shadow: nil, width: 1, lines: 1),
                          TKMotion(TKAnim(.fade, ease: .outCubic, start: 0.55, end: 1), loop: [.marquee(13)])),
                ], spacing: 2.4, align: .center),
            ], pad: 0, padY: 0, align: .leading,
            TKMotion(exit: TKAnim(.rise(.bottom), ease: .inExpo)))),

        // Saat ve başlık: kare vurgu bloğunda saat kart gibi döner, başlık ve alt satır bloğun arkasından kayar
        BrollTitleDesign(
            id: "lower.clock-headline", name: BrollWords("Saatli başlık", "Clock headline"), category: .lowerThird,
            fields: [.label("14:30", "2:30 PM", limit: 10),
                     .title("Liman bölgesinde yeni dönem", "A new era for the harbour district", limit: 56),
                     .subtitle("Belediye meclisi projeyi oybirliğiyle onayladı", "Council approves the plan unanimously", limit: 70)],
            enter: 1.1, exit: 0.55, anchor: .leading, position: CGPoint(x: 0.07, y: 0.19),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.78, 0.1), tone: rgb(0.06, 0.1, 0.2), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["news", "haber", "time", "saat", "headline", "başlık"], symbol: "clock",
            exitAll: nil,
            root: .hstack([
                .box(.text(0, TKStyle(font: TKFont.dinWide.fixed, size: 6.4, tracking: 0.02, fill: .rgb(0.06, 0.06, 0.08), shadow: nil, lines: 1)),
                     fill: .accent, pad: 2, padY: 2.4,
                     TKMotion(TKAnim(.scaleX(0, .center), .fade, ease: .outBack, end: 0.35),
                              exit: TKAnim(.scaleX(0, .center), ease: .inExpo, start: 0.5))),
                .vstack([
                    .box(.text(1, TKStyle(font: .grotesk(.bold), size: 7.4, tracking: -0.01, align: .leading, shadow: nil, width: 0.58, lines: 2)),
                         fill: .tone.opacity(0.94), pad: 2, padY: 1.1),
                    .box(.text(2, TKStyle(font: .grotesk(.medium), size: 4.4, align: .leading, fill: .rgb(0.1, 0.1, 0.12), shadow: nil,
                                          width: 0.58, lines: 2, floor: true)),
                         fill: .white, pad: 2, padY: 0.8),
                ], spacing: 0, align: .leading,
                TKMotion(TKAnim(.rise(.leading), by: .line, ease: .outExpo, start: 0.3, end: 1, share: 0.75),
                         exit: TKAnim(.rise(.leading), by: .line, ease: .inExpo, end: 0.7, share: 0.8, order: .reverse))),
            ], spacing: 0, align: .center)),

        // Canlı köşe: ekranın sağ üstünde yanıp sönen noktalı CANLI hapı ve yer adı, ikisi sırayla vurarak gelir
        BrollTitleDesign(
            id: "lower.live-corner", name: BrollWords("Canlı köşe", "Live corner"), category: .lowerThird,
            fields: [.place("Merkez meydan", "Town square", limit: 28)],
            enter: 0.8, exit: 0.45, anchor: .trailing, position: CGPoint(x: 0.93, y: 0.9),
            colors: BrollTitleColors(text: .white, accent: rgb(0.95, 0.14, 0.2), tone: rgb(0.04, 0.04, 0.06), slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["live", "canlı", "top", "üst", "corner", "köşe", "badge"], symbol: "dot.radiowaves.right",
            root: .hstack([
                .box(.hstack([
                        .ellipse(w: 1.6, h: 1.6, fill: .white, TKMotion(loop: [.blink(1.1)])),
                        .fixed(BrollWords("CANLI", "LIVE"), TKStyle(font: TKFont.grotesk(.bold).fixed, size: 5, tracking: 0.14, casing: .upper,
                                                                     fill: .white, shadow: nil, lines: 1, floor: true)),
                     ], spacing: 1),
                     fill: .accent, corner: 0.6, pad: 1.6, padY: 0.9, shadow: .lift),
                .box(.text(0, TKStyle(font: .grotesk(.bold), size: 5, tracking: 0.06, shadow: nil, width: 0.4, lines: 1, floor: true)),
                     fill: .tone.opacity(0.82), corner: 0.6, pad: 1.6, padY: 0.9, shadow: .lift),
            ], spacing: 0.8, align: .center,
            TKMotion(TKAnim(.scale(0.4), .fade, by: .line, ease: .outBackStrong, end: 0.9, share: 0.7)))),
    ]

    // MARK: Sosyal medya ve vlog

    static let social: [BrollTitleDesign] = [
        // Hesap hapı: beyaz hap soldan yaylanarak açılır, vurgu dairesinde @ dönerek gelir, hesap adı kayar
        BrollTitleDesign(
            id: "lower.handle-pill", name: BrollWords("Hesap hapı", "Handle pill"), category: .lowerThird,
            fields: [.handle("gezgin.mutfak", "wander.kitchen", limit: 28)],
            enter: 0.9, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: rgb(0.08, 0.08, 0.1), accent: rgb(1, 0.3, 0.45), tone: .white, slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["social", "sosyal", "handle", "hesap", "pill", "vlog"], symbol: "at",
            root: .layer([
                .pill(w: .fill, h: .fill, fill: .tone, shadow: .lift,
                      TKMotion(TKAnim(.scaleX(0.2, .leading), .fade, ease: .outBack, end: 0.6),
                               exit: TKAnim(.scaleX(0.2, .leading), .fade, ease: .inCubic, start: 0.3))),
                .hstack([
                    .layer([
                        .ellipse(w: 7.6, h: 7.6, fill: .accent),
                        .fixed(BrollWords("@"), TKStyle(font: TKFont.sans(.bold).fixed, size: 5.6, fill: .white, shadow: nil, lines: 1)).offset(0, 0.3),
                    ], TKMotion(TKAnim(.scale(0), .rotate(-120), ease: .outBackStrong, start: 0.15, end: 0.6),
                                exit: TKAnim(.scale(0), ease: .inCubic, end: 0.6))),
                    .text(0, TKStyle(font: .sans(.bold), size: 6.6, tracking: -0.01, align: .leading, shadow: nil, width: 0.55, lines: 1),
                          TKMotion(TKAnim(.rise(.leading), ease: .outExpo, start: 0.35, end: 0.95),
                                   exit: TKAnim(.fade, ease: .inCubic, end: 0.5))),
                    .rect(w: 1.2, h: 0.1, fill: nil),
                ], spacing: 1.8, align: .center),
            ], pad: 1.1, padY: 1.1, align: .leading)),

        // Takip çağrısı: ortada koyu cam kutuda hesap adı ve nabız atan artılı vurgu düğmesi, aşağıdan zıplayarak gelir
        BrollTitleDesign(
            id: "lower.follow-cta", name: BrollWords("Takip çağrısı", "Follow call-out"), category: .lowerThird,
            fields: [.handle("@atolye.notlari", "@studio.notes", limit: 28), .label("Takip et", "Follow", limit: 16)],
            enter: 1.0, exit: 0.5, position: CGPoint(x: 0.5, y: 0.17),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.22, 0.3), tone: rgb(0.06, 0.06, 0.08), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["follow", "takip", "subscribe", "abone", "social", "button", "düğme", "vertical", "dikey"], symbol: "plus.circle",
            root: .layer([
                .rect(w: .fill, h: .fill, fill: .tone.opacity(0.72), stroke: TKStroke(0.12, .white.opacity(0.16)), corner: 2, shadow: .lift),
                .hstack([
                    .text(0, TKStyle(font: .sans(.bold), size: 6, tracking: -0.01, align: .leading, shadow: nil, width: 0.5, lines: 1),
                          TKMotion(TKAnim(.fade, .move(-1.5, 0), ease: .outCubic, start: 0.3, end: 0.8))),
                    .box(.hstack([
                            .cross(size: 2.2, weight: 0.5, ink: .white),
                            .text(1, TKStyle(font: .sans(.bold), size: 4.6, tracking: 0.02, fill: .white, shadow: nil, width: 0.3, lines: 1, floor: true)),
                         ], spacing: 1),
                         fill: .accent, corner: 99, pad: 2, padY: 1,
                         TKMotion(TKAnim(.scale(0), ease: .outBackStrong, start: 0.5, end: 0.95), loop: [.pulse(0.035, 1.3)])),
                ], spacing: 2.6, align: .center),
            ], pad: 2, padY: 1.6,
            TKMotion(TKAnim(.move(0, -8), .fade, ease: .outBack, end: 0.6), exit: TKAnim(.move(0, -6), .fade, ease: .inCubic)))),

        // Çıkartmalar: eğik beyaz ad etiketi ve vurgu rengi görev etiketi dönerek yapışır
        BrollTitleDesign(
            id: "lower.stickers", name: BrollWords("Çıkartmalar", "Stickers"), category: .lowerThird,
            fields: [.name("Ilgın Şahbaz", "Poppy Kerrigan", limit: 28), .role("Gezi ve yemek", "Travel and food", limit: 36)],
            enter: 1.0, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: rgb(0.06, 0.06, 0.08), accent: rgb(0.55, 0.35, 1), tone: .white, slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["sticker", "çıkartma", "fun", "eğlenceli", "social", "vlog", "pop"], symbol: "seal",
            root: .vstack([
                .box(.text(0, TKStyle(font: .sans(.heavy), size: 8.6, tracking: -0.02, shadow: nil, width: 0.55, lines: 1)),
                     fill: .tone, stroke: TKStroke(0.35, .text), corner: 1, pad: 2, padY: 0.9, skew: -6, shadow: .lift),
                .box(.text(1, TKStyle(font: .sans(.bold), size: 4.6, tracking: 0.02, fill: .white, shadow: nil, width: 0.5, lines: 1, floor: true)),
                     fill: .accent, stroke: TKStroke(0.3, .text), corner: 0.8, pad: 1.6, padY: 0.7, skew: -6, shadow: .lift).offset(4, 0.6),
            ], spacing: -0.6, align: .leading,
            TKMotion(TKAnim(.scale(0), .rotate(-14), by: .line, ease: .outBackStrong, end: 0.85, share: 0.6),
                     exit: TKAnim(.scale(0), .rotate(10), by: .line, ease: .inCubic, share: 0.7, order: .reverse)))),

        // Konuşma balonu: kuyruklu yuvarlak balon köşeden şişerek açılır, hesap ve mesaj kelime kelime belirir
        BrollTitleDesign(
            id: "lower.chat-bubble", name: BrollWords("Konuşma balonu", "Chat bubble"), category: .lowerThird,
            fields: [.handle("@denizkenari", "@seaside.days", limit: 28), .text("Bu manzara için üç saat yürüdük!", "We hiked three hours for this view!", limit: 70)],
            enter: 1.1, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.22),
            colors: BrollTitleColors(text: rgb(0.07, 0.07, 0.09), accent: rgb(0.1, 0.55, 1), tone: .white, slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["bubble", "balon", "chat", "mesaj", "comment", "yorum", "social"], symbol: "bubble.left",
            root: .vstack([
                .box(.vstack([
                        .text(0, TKStyle(font: .sans(.bold), size: 4.4, align: .leading, fill: .accent, shadow: nil, width: 0.5, lines: 1, floor: true)),
                        .text(1, TKStyle(font: .sans(.semibold), size: 6, tracking: -0.01, leading: 1.12, align: .leading, shadow: nil, width: 0.5, lines: 2),
                              TKMotion(TKAnim(.fade, .move(0, -1), by: .word, ease: .outCubic, start: 0.35, end: 1, share: 0.4))),
                     ], spacing: 0.5, align: .leading),
                     fill: .tone, corner: 2.2, pad: 2.4, padY: 1.6, shadow: .lift),
                .triangle(w: 3.2, h: 2.2, point: .bottom, fill: .tone).offset(3, 0),
            ], spacing: -0.1, align: .leading,
            TKMotion(TKAnim(.scale(0.2), .move(-4, -4), .fade, ease: .outBackStrong, end: 0.5),
                     exit: TKAnim(.scale(0.3), .move(-3, -3), .fade, ease: .inCubic)))),

        // Degrade kart: iki tonlu degrade kart eğilerek soldan kayar, üstünden ışık geçer
        BrollTitleDesign(
            id: "lower.gradient-slide", name: BrollWords("Degrade kayış", "Gradient slide"), category: .lowerThird,
            fields: [.name("Arda Gülşen", "Kai Rowland", limit: 28), .handle("@ardanin.rotasi", "@kai.on.the.road", limit: 28)],
            enter: 0.9, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.35, 0.55), tone: rgb(0.35, 0.25, 1), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["gradient", "degrade", "social", "creator", "shine", "skew", "eğik"], symbol: "rectangle.fill.on.rectangle.fill",
            root: .box(.vstack([
                    .text(0, TKStyle(font: .sans(.heavy), size: 8, tracking: -0.02, align: .leading, shadow: .soft, width: 0.5, lines: 1)),
                    .text(1, TKStyle(font: .sans(.semibold), size: 4.4, align: .leading, fill: .text.opacity(0.9), shadow: nil, width: 0.5, lines: 1, floor: true)),
                 ], spacing: 0.3, align: .leading),
                 fill: .gradient(.accent, .tone, 0), corner: 1.4, pad: 2.6, padY: 1.5, skew: -8, shadow: .lift,
                 boxMotion: TKMotion(loop: [.shine(3, 7)]),
                 TKMotion(TKAnim(.move(-18, 0), .skew(28), .fade, ease: .outExpo, end: 0.75),
                          exit: TKAnim(.move(14, 0), .skew(-20), .fade, ease: .inExpo)))),

        // Kanal kartı: koyu hapta isteğe bağlı yuvarlak avatar, kanal adı, abone sayısı ve vurgu düğmesi
        BrollTitleDesign(
            id: "lower.channel-card", name: BrollWords("Kanal kartı", "Channel card"), category: .lowerThird,
            fields: [.name("Bahçe Günlüğü", "Garden Diaries", limit: 28), .number("24,6 B abone", "24.6K subscribers", limit: 20),
                     .label("Abone ol", "Subscribe", limit: 14)],
            enter: 1.1, exit: 0.55, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(0.95, 0.15, 0.2), tone: rgb(0.07, 0.07, 0.09), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["subscribe", "abone", "channel", "kanal", "avatar", "social", "button"], symbol: "person.crop.circle.badge.plus",
            exitAll: nil,
            root: .layer([
                .pill(w: .fill, h: .fill, fill: .tone.opacity(0.88), stroke: TKStroke(0.1, .white.opacity(0.14)), shadow: .lift,
                      TKMotion(TKAnim(.scaleX(0.1, .leading), .fade, ease: .outExpo, end: 0.55),
                               exit: TKAnim(.scaleX(0.1, .leading), .fade, ease: .inExpo, start: 0.35))),
                .hstack([
                    .image(height: 9, circle: true, stroke: TKStroke(0.3, .white), shadow: nil, optional: true,
                           TKMotion(TKAnim(.scale(0), ease: .outBack, start: 0.2, end: 0.6))),
                    .vstack([
                        .text(0, TKStyle(font: .sans(.bold), size: 6, tracking: -0.01, align: .leading, shadow: nil, width: 0.4, lines: 1)),
                        .text(1, TKStyle(font: .sans(.medium), size: 3.9, align: .leading, fill: .text.opacity(0.7), shadow: nil, width: 0.4, lines: 1, floor: true)),
                    ], spacing: 0.3, align: .leading,
                    TKMotion(TKAnim(.fade, .move(-2, 0), by: .line, ease: .outCubic, start: 0.3, end: 0.85, share: 0.7),
                             exit: TKAnim(.fade, ease: .inCubic, end: 0.4))),
                    .box(.text(2, TKStyle(font: .sans(.bold), size: 4.4, tracking: 0.04, fill: .white, shadow: nil, width: 0.25, lines: 1, floor: true)),
                         fill: .accent, corner: 99, pad: 2.2, padY: 1.1,
                         TKMotion(TKAnim(.scale(0), ease: .outBackStrong, start: 0.6, end: 1), exit: TKAnim(.scale(0), ease: .inCubic, end: 0.45))),
                    .rect(w: 0.4, h: 0.1, fill: nil),
                ], spacing: 2, align: .center),
            ], pad: 1.4, padY: 1.4, align: .leading)),
    ]

    // MARK: Podcast ve sohbet

    static let talk: [BrollTitleDesign] = [
        // Bölüm numarası: büyük numara vurarak gelir, ince ayraç büyür, konuşmacı ve konu çizginin arkasından yükselir
        BrollTitleDesign(
            id: "lower.episode", name: BrollWords("Bölüm numarası", "Episode number"), category: .lowerThird,
            fields: [.number("B.12", "EP.12", limit: 8), .name("Cem Yağcıoğlu", "Owen Fairley", limit: 30),
                     .subtitle("Şehirde sessizliğin peşinde", "Chasing silence in the city", limit: 50)],
            enter: 1.1, exit: 0.55, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(0.3, 0.9, 0.7)),
            uppercase: false, tags: ["podcast", "episode", "bölüm", "number", "numara", "talk"], symbol: "number",
            root: .hstack([
                .text(0, TKStyle(font: TKFont.din.fixed, size: 15, tracking: -0.01, casing: .upper, fill: .accent, shadow: .strong, width: 0.3, lines: 1),
                      TKMotion(TKAnim(.scale(1.8), .fade, ease: .outBackStrong, end: 0.45),
                               exit: TKAnim(.scale(0.6), .fade, ease: .inCubic))),
                .rect(w: 0.3, h: .fill, fill: .text.opacity(0.8), shadow: .soft,
                      TKMotion(TKAnim(.scaleY(0, .center), ease: .inOutCubic, start: 0.25, end: 0.65),
                               exit: TKAnim(.scaleY(0, .center), ease: .inCubic))),
                .vstack([
                    .text(1, TKStyle(font: .sans(.bold), size: 7.8, tracking: -0.01, align: .leading, shadow: .strong, width: 0.5, lines: 1),
                          TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: 0.4, end: 0.9), exit: TKAnim(.rise(.bottom), ease: .inCubic, start: 0.25))),
                    .text(2, TKStyle(font: .sans(.medium), size: 4.3, align: .leading, fill: .text.opacity(0.9), shadow: .strong, width: 0.5, lines: 2, floor: true),
                          TKMotion(TKAnim(.wipe(.leading), ease: .outCubic, start: 0.55, end: 1), exit: TKAnim(.fade, ease: .inCubic, end: 0.25))),
                ], spacing: 0.4, align: .leading),
            ], spacing: 2.4, align: .center)),

        // İki konuşmacı: ortada & işareti büyür, iki ad iki yandan ortaya doğru kayarak gelir
        BrollTitleDesign(
            id: "lower.two-speakers", name: BrollWords("İki konuşmacı", "Two speakers"), category: .lowerThird,
            fields: [.name("Selin Güneş", "Ava Brennan", limit: 26), .role("Sunucu", "Host", limit: 30),
                     BrollTitleField(BrollWords("İkinci ad", "Second name"), BrollWords("Barış Öztoprak", "Theo Lang"), limit: 26),
                     BrollTitleField(BrollWords("İkinci görev", "Second role"), BrollWords("Konuk, ekolojist", "Guest, ecologist"), limit: 30)],
            enter: 1.1, exit: 0.55, position: CGPoint(x: 0.5, y: 0.17),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.72, 0.3)),
            uppercase: false, tags: ["podcast", "two", "iki", "guest", "konuk", "talk", "sohbet", "duo"], symbol: "person.2",
            root: .hstack([
                .vstack([
                    .text(0, TKStyle(font: .grotesk(.bold), size: 7.8, tracking: -0.01, align: .trailing, shadow: .strong, width: 0.32, lines: 2)),
                    .text(1, TKStyle(font: .grotesk(.medium), size: 4, tracking: 0.1, align: .trailing, casing: .upper, fill: .text.opacity(0.9), shadow: .strong,
                                     width: 0.32, lines: 1, floor: true)),
                ], spacing: 0.5, align: .trailing,
                TKMotion(TKAnim(.move(6, 0), .fade, ease: .outExpo, start: 0.25, end: 0.9), exit: TKAnim(.move(5, 0), .fade, ease: .inCubic))),
                .fixed(BrollWords("&"), TKStyle(font: TKFont.didot(.regular, italic: true).fixed, size: 13, fill: .accent, shadow: .strong, lines: 1),
                       TKMotion(TKAnim(.scale(0), .rotate(-40), ease: .outBackStrong, end: 0.5), exit: TKAnim(.scale(0), ease: .inCubic, start: 0.3))),
                .vstack([
                    .text(2, TKStyle(font: .grotesk(.bold), size: 7.8, tracking: -0.01, align: .leading, shadow: .strong, width: 0.32, lines: 2)),
                    .text(3, TKStyle(font: .grotesk(.medium), size: 4, tracking: 0.1, align: .leading, casing: .upper, fill: .text.opacity(0.9), shadow: .strong,
                                     width: 0.32, lines: 1, floor: true)),
                ], spacing: 0.5, align: .leading,
                TKMotion(TKAnim(.move(-6, 0), .fade, ease: .outExpo, start: 0.25, end: 0.9), exit: TKAnim(.move(-5, 0), .fade, ease: .inCubic))),
            ], spacing: 2.8, align: .center)),

        // Ses göstergesi: koyu kutuda farklı hızlarda nabız atan ses çubukları, konuşmacı ve program adı
        BrollTitleDesign(
            id: "lower.audio-meter", name: BrollWords("Ses göstergesi", "Audio meter"), category: .lowerThird,
            fields: [.name("Derya Kılıçarslan", "Hannah Voss", limit: 30), .subtitle("Gece Yarısı Sohbetleri", "Midnight Conversations", limit: 40)],
            enter: 1.0, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(0.45, 0.85, 1), tone: rgb(0.06, 0.07, 0.1), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["podcast", "audio", "ses", "equalizer", "radio", "radyo", "talk"], symbol: "waveform",
            root: .box(.hstack([
                    .hstack([
                        .pill(w: 0.9, h: 3.2, fill: .accent, TKMotion(loop: [.pulse(0.3, 0.55)])),
                        .pill(w: 0.9, h: 6.4, fill: .accent, TKMotion(loop: [.pulse(0.22, 0.8)])),
                        .pill(w: 0.9, h: 4.6, fill: .accent, TKMotion(loop: [.pulse(0.32, 0.45)])),
                        .pill(w: 0.9, h: 7.6, fill: .accent, TKMotion(loop: [.pulse(0.18, 0.7)])),
                        .pill(w: 0.9, h: 3.8, fill: .accent, TKMotion(loop: [.pulse(0.3, 0.6)])),
                    ], spacing: 0.6, align: .center,
                    TKMotion(TKAnim(.scaleY(0, .center), by: .line, ease: .outBack, start: 0.2, end: 0.7, share: 0.5))),
                    .vstack([
                        .text(0, TKStyle(font: .sans(.bold), size: 7, tracking: -0.01, align: .leading, shadow: nil, width: 0.5, lines: 1)),
                        .text(1, TKStyle(font: .sans(.medium), size: 4.2, tracking: 0.06, align: .leading, casing: .upper, fill: .accent, shadow: nil,
                                         width: 0.5, lines: 1, floor: true)),
                    ], spacing: 0.4, align: .leading,
                    TKMotion(TKAnim(.rise(.bottom), by: .line, ease: .outExpo, start: 0.35, end: 1, share: 0.7))),
                ], spacing: 2.4, align: .center),
                fill: .tone.opacity(0.86), corner: 1.2, pad: 2.4, padY: 1.6, shadow: .lift,
                boxMotion: TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, end: 0.55)))),

        // Konu: KONU etiketi ve konuşmacı üstte, büyük konu metni kelime kelime yükselir, altında çizgi uzanır
        BrollTitleDesign(
            id: "lower.topic", name: BrollWords("Konu başlığı", "Topic line"), category: .lowerThird,
            fields: [.title("Uzaktan çalışmanın görünmeyen yüzü", "The hidden side of remote work", limit: 56),
                     .name("Konuşan: Pınar Ateş", "Speaking: Rosa Hartley", limit: 36)],
            enter: 1.2, exit: 0.55, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.85, 0.2)),
            uppercase: false, tags: ["topic", "konu", "podcast", "talk", "panel", "discussion"], symbol: "text.bubble",
            root: .vstack([
                .hstack([
                    .box(.fixed(BrollWords("KONU", "TOPIC"), TKStyle(font: TKFont.futura(.bold).fixed, size: 3.8, tracking: 0.2, casing: .upper,
                                                                     fill: .rgb(0.06, 0.06, 0.08), shadow: nil, lines: 1, floor: true)),
                         fill: .accent, pad: 1.3, padY: 0.6,
                         TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, end: 0.35))),
                    .text(1, TKStyle(font: .futura(.medium), size: 4, tracking: 0.04, align: .leading, shadow: .strong, width: 0.45, lines: 1, floor: true),
                          TKMotion(TKAnim(.fade, .move(-1.5, 0), ease: .outCubic, start: 0.2, end: 0.6))),
                ], spacing: 1.6, align: .center),
                .text(0, TKStyle(font: .futura(.bold), size: 8, tracking: -0.01, leading: 1.08, align: .leading, shadow: .strong, width: 0.6, lines: 2),
                      TKMotion(TKAnim(.rise(.bottom), by: .word, ease: .outExpo, start: 0.25, end: 0.95, share: 0.45),
                               exit: TKAnim(.rise(.bottom), by: .line, ease: .inCubic, share: 0.8))),
                .rect(w: .fill, h: 0.35, fill: .accent, shadow: .soft,
                      TKMotion(TKAnim(.scaleX(0, .leading), ease: .inOutCubic, start: 0.4, end: 1),
                               exit: TKAnim(.scaleX(0, .trailing), ease: .inCubic))),
            ], spacing: 1, align: .leading)),
    ]

    // MARK: Yer ve tarih

    static let place: [BrollTitleDesign] = [
        // Yer ve tarih: dar büyük harfli yer adı harf harf yükselir, eğik ayraç büyür, tarih daktiloyla yazılır
        BrollTitleDesign(
            id: "lower.place-date", name: BrollWords("Konum ve gün", "Location and day"), category: .lowerThird,
            fields: [.place("Kapadokya", "Highland Valley", limit: 26), .date("12 Ekim 2026", "12 October 2026", limit: 22)],
            enter: 1.0, exit: 0.4, anchor: .leading, position: CGPoint(x: 0.07, y: 0.18),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.55, 0.2)),
            uppercase: true, tags: ["place", "yer", "date", "tarih", "location", "konum", "travel"], symbol: "calendar",
            root: .hstack([
                .text(0, TKStyle(font: .din, size: 11, tracking: 0.03, align: .leading, shadow: TKShadow(blur: 1.2, y: 0.3, opacity: 0.65), width: 0.55, lines: 1),
                      TKMotion(TKAnim(.rise(.bottom), by: .char, ease: .outExpo, end: 0.7, share: 0.5),
                               exit: TKAnim(.rise(.top), by: .char, ease: .inCubic, share: 0.6))),
                .rect(w: 0.7, h: .fill, fill: .accent, skew: -16, shadow: .soft,
                      TKMotion(TKAnim(.scaleY(0, .bottom), ease: .outExpo, start: 0.3, end: 0.7),
                               exit: TKAnim(.scaleY(0, .top), ease: .inCubic))),
                .text(1, TKStyle(font: TKFont.monoBold.fixed, size: 4.6, tracking: 0.02, align: .leading, casing: .upper, shadow: .strong, width: 0.3, lines: 2, floor: true),
                      TKMotion(TKAnim(.appear, by: .char, ease: .linear, start: 0.55, end: 1, share: 0.05),
                               exit: TKAnim(.fade, ease: .inCubic, end: 0.5))),
            ], spacing: 2, align: .center)),

        // Koordinat: ekranın sol üstünde artı işareti dönerek gelir, yer adı ve koordinat satırı
        BrollTitleDesign(
            id: "lower.coordinates", name: BrollWords("Koordinat", "Coordinates"), category: .lowerThird,
            fields: [.place("Kuzey Fener Burnu", "North Lighthouse Point", limit: 30), .label("40°58′ K · 29°03′ D", "40°58′ N · 29°03′ E", limit: 30)],
            enter: 1.0, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.88),
            colors: BrollTitleColors(text: .white, accent: rgb(0.4, 1, 0.75)),
            uppercase: false, tags: ["top", "üst", "coordinates", "koordinat", "location", "map", "harita", "travel"], symbol: "scope",
            root: .hstack([
                .layer([
                    .ellipse(w: 8, h: 8, fill: .rgb(0, 0, 0).opacity(0.35), stroke: TKStroke(0.4, .accent), shadow: .soft,
                             TKMotion(TKAnim(.scale(2.2), .fade, ease: .outExpo, end: 0.55), exit: TKAnim(.scale(0.3), .fade, ease: .inCubic))),
                    .cross(size: 5, weight: 0.4, ink: .accent,
                           TKMotion(TKAnim(.rotate(-90), .scale(0), ease: .outBack, start: 0.1, end: 0.6), exit: TKAnim(.rotate(90), .scale(0), ease: .inCubic))),
                ]),
                .vstack([
                    .text(0, TKStyle(font: .futura(.bold), size: 8, tracking: 0.01, align: .leading, shadow: .strong, width: 0.6, lines: 1),
                          TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, start: 0.3, end: 0.85))),
                    .box(.text(1, TKStyle(font: TKFont.monoBold.fixed, size: 4.2, tracking: 0.04, align: .leading, fill: .accent, shadow: nil, width: 0.6, lines: 1, floor: true),
                               TKMotion(TKAnim(.appear, by: .char, ease: .linear, start: 0.5, end: 1, share: 0.05))),
                         fill: .rgb(0, 0, 0).opacity(0.6), pad: 1, padY: 0.45),
                ], spacing: 0.5, align: .leading,
                TKMotion(exit: TKAnim(.wipe(.leading), by: .line, ease: .inExpo, share: 0.8, order: .reverse))),
            ], spacing: 2.2, align: .center)),

        // Üstte bölüm: ekranın üstünde ortada, iki yanda çizgili küçük tarih ve italik serif yer adı
        BrollTitleDesign(
            id: "lower.top-chapter", name: BrollWords("Üstte yer adı", "Top place"), category: .lowerThird,
            fields: [.place("Eski liman, sabah", "The old harbour, morning", limit: 34), .date("Mart 1998", "March 1998", limit: 24)],
            enter: 1.3, exit: 0.6, position: CGPoint(x: 0.5, y: 0.86),
            colors: BrollTitleColors(text: rgb(1, 0.97, 0.93), accent: rgb(0.95, 0.82, 0.62)),
            uppercase: false, tags: ["top", "üst", "chapter", "bölüm", "serif", "italic", "documentary", "date"], symbol: "rectangle.topthird.inset.filled",
            root: .vstack([
                .hstack([
                    .rect(w: 5, h: 0.3, fill: .accent, shadow: .strong, TKMotion(TKAnim(.scaleX(0, .trailing), ease: .outExpo, start: 0.4, end: 1))),
                    .text(1, TKStyle(font: .futura(.bold), size: 4.2, tracking: 0.36, casing: .upper, fill: .text, shadow: TKShadow(blur: 2.2, y: 0.3, opacity: 0.85), width: 0.5, lines: 1, floor: true),
                          TKMotion(TKAnim(.fade, ease: .outCubic, start: 0.35, end: 0.8))),
                    .rect(w: 5, h: 0.3, fill: .accent, shadow: .strong, TKMotion(TKAnim(.scaleX(0, .leading), ease: .outExpo, start: 0.4, end: 1))),
                ], spacing: 1.8, align: .center),
                .text(0, TKStyle(font: .didot(.bold, italic: true), size: 10.4, tracking: 0.01, shadow: TKShadow(blur: 2.4, y: 0.4, opacity: 0.85), width: 0.75, lines: 2),
                      TKMotion(TKAnim(.fade, .blur(1.5), .spread(0.3), by: .word, ease: .outQuart, end: 0.85, share: 0.8, order: .center),
                               exit: TKAnim(.fade, .blur(1.5), ease: .inCubic))),
            ], spacing: 0.8)),

        // Mühür: çerçeveli yer ve tarih, büyükten vurarak basılır; sağ altta
        BrollTitleDesign(
            id: "lower.stamp", name: BrollWords("Mühür", "Stamp"), category: .lowerThird,
            fields: [.place("Sahil kasabası", "Coastal town", limit: 26), .date("Gün 04 · 07:42", "Day 04 · 07:42", limit: 22)],
            enter: 0.8, exit: 0.45, anchor: .trailing, position: CGPoint(x: 0.93, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.4, 0.3), tone: rgb(0.06, 0.06, 0.07), slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["stamp", "mühür", "date", "tarih", "travel", "vlog", "day", "gün"], symbol: "seal.fill",
            root: .box(.vstack([
                    .text(0, TKStyle(font: TKFont.monoBold.fixed, size: 6, tracking: 0.04, shadow: nil, width: 0.45, lines: 1)),
                    .rect(w: .fill, h: 0.25, fill: .accent),
                    .text(1, TKStyle(font: TKFont.mono.fixed, size: 4, tracking: 0.1, fill: .accent, shadow: nil, width: 0.45, lines: 1, floor: true)),
                 ], spacing: 0.8),
                 fill: .tone.opacity(0.55), stroke: TKStroke(0.45, .accent), corner: 0.6, pad: 2.2, padY: 1.4, shadow: .soft,
                 TKMotion(TKAnim(.scale(1.9), .rotate(8), .fade, ease: .outBackStrong, end: 0.6),
                          exit: TKAnim(.scale(0.85), .fade, ease: .inCubic)))),

        // Konum iğnesi: iğne yukarıdan düşüp zıplar, yer adı ve bölge yanında açılır
        BrollTitleDesign(
            id: "lower.pin-drop", name: BrollWords("Konum iğnesi", "Pin drop"), category: .lowerThird,
            fields: [.place("Yaylada bir köy", "A mountain village", limit: 30), .subtitle("Karadeniz kıyısı", "Northern coast", limit: 36)],
            enter: 1.1, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.27, 0.3)),
            uppercase: false, tags: ["pin", "iğne", "map", "harita", "location", "konum", "travel", "gezi"], symbol: "mappin.and.ellipse",
            root: .hstack([
                .vstack([
                    .layer([
                        .ellipse(w: 7.4, h: 7.4, fill: .accent, shadow: .soft),
                        .ellipse(w: 2.8, h: 2.8, fill: .white),
                    ]),
                    .triangle(w: 4.8, h: 3.8, point: .bottom, fill: .accent),
                ], spacing: -1.6,
                TKMotion(TKAnim(.move(0, 14), .fade, ease: .outBounce, end: 0.6), exit: TKAnim(.move(0, 6), .fade, ease: .inCubic, end: 0.6))),
                .vstack([
                    .text(0, TKStyle(font: .sans(.bold), size: 9, tracking: -0.01, align: .leading, shadow: .strong, width: 0.7, lines: 1)),
                    .text(1, TKStyle(font: .sans(.medium), size: 4.6, tracking: 0.08, align: .leading, casing: .upper, fill: .text.opacity(0.9),
                                     shadow: .strong, width: 0.55, lines: 1, floor: true)),
                ], spacing: 0.3, align: .leading,
                TKMotion(TKAnim(.rise(.leading), by: .line, ease: .outExpo, start: 0.4, end: 1, share: 0.75),
                         exit: TKAnim(.rise(.leading), by: .line, ease: .inExpo, share: 0.8))),
            ], spacing: 2.2, align: .center)),
    ]

    // MARK: Alıntı ve altyazı

    static let quote: [BrollTitleDesign] = [
        // Tırnak: büyük serif tırnak işareti vurarak gelir, alıntı satır satır yükselir, söyleyen altta
        BrollTitleDesign(
            id: "lower.quote-mark", name: BrollWords("Tırnak", "Quote mark"), category: .lowerThird,
            fields: [.text("Asıl yolculuk, yeni manzaralar aramak değil, yeni gözlerle bakmaktır.",
                           "The real journey is not seeking new views but seeing with new eyes.", limit: 110),
                     .name("Elif Yazıcıoğlu", "Grace Holloway", limit: 30)],
            seconds: 5, enter: 1.3, exit: 0.6, anchor: .leading, position: CGPoint(x: 0.07, y: 0.22),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.78, 0.3)),
            uppercase: false, tags: ["quote", "alıntı", "söz", "serif", "italic"], symbol: "quote.opening",
            root: .hstack([
                .fixed(BrollWords("“"), TKStyle(font: TKFont.didot(.bold).fixed, size: 22, fill: .accent, shadow: .soft, lines: 1),
                       TKMotion(TKAnim(.scale(0), .rotate(-30), ease: .outBackStrong, end: 0.4), exit: TKAnim(.scale(0), ease: .inCubic))).offset(0, 2.5),
                .vstack([
                    .text(0, TKStyle(font: .georgia(.regular, italic: true), size: 6.4, leading: 1.25, align: .leading, shadow: .strong, width: 0.58, lines: 3),
                          TKMotion(TKAnim(.rise(.bottom), .fade, by: .line, ease: .outExpo, start: 0.15, end: 0.85, share: 0.6),
                                   exit: TKAnim(.fade, .move(0, 1.5), by: .line, ease: .inCubic, share: 0.7))),
                    .hstack([
                        .rect(w: 3, h: 0.25, fill: .accent, TKMotion(TKAnim(.scaleX(0, .leading), ease: .outExpo, start: 0.55, end: 0.9))),
                        .text(1, TKStyle(font: .futura(.medium), size: 3.8, tracking: 0.24, align: .leading, casing: .upper, shadow: .strong, width: 0.45, lines: 1, floor: true),
                              TKMotion(TKAnim(.fade, .move(-1.5, 0), ease: .outCubic, start: 0.65, end: 1))),
                    ], spacing: 1.2, align: .center),
                ], spacing: 1.4, align: .leading),
            ], spacing: 1.4, align: .leading)),

        // Altyazı bandı: ortada yarı saydam koyu bant, cümle kelime kelime belirir; dikey videoya da uygun
        BrollTitleDesign(
            id: "lower.caption-band", name: BrollWords("Altyazı bandı", "Caption band"), category: .lowerThird,
            fields: [.text("Burada her sabah aynı saatte güneş dağın arkasından doğuyor", "Every morning the sun rises behind the mountain at the same hour", limit: 100)],
            seconds: 5, enter: 1.4, exit: 0.45, position: CGPoint(x: 0.5, y: 0.14),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.85, 0.25), tone: .black, slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["caption", "altyazı", "subtitle", "karaoke", "vertical", "dikey", "word"], symbol: "captions.bubble",
            root: .box(.text(0, TKStyle(font: .sans(.semibold), size: 5.6, leading: 1.25, shadow: nil, width: 0.7, lines: 3, accentWords: .last),
                             TKMotion(TKAnim(.fade, .move(0, -0.8), by: .word, ease: .outCubic, start: 0.15, end: 1, share: 0.18))),
                       fill: .tone.opacity(0.62), corner: 1, pad: 2.4, padY: 1.3,
                       boxMotion: TKMotion(TKAnim(.scaleX(0.6, .center), .fade, ease: .outExpo, end: 0.3)))),

        // Görüş kartı: sol kenarı vurgulu koyu kart, italik görüş, isteğe bağlı yuvarlak avatar ve ad
        BrollTitleDesign(
            id: "lower.testimonial", name: BrollWords("Görüş kartı", "Testimonial"), category: .lowerThird,
            fields: [.text("İlk günden beri ekip gibi çalıştık, sonuç da öyle oldu.", "We worked as one team from day one, and it shows.", limit: 90),
                     .name("Hande Kurtuluş, katılımcı", "Lena Fischer, participant", limit: 40)],
            seconds: 5, enter: 1.1, exit: 0.55, anchor: .leading, position: CGPoint(x: 0.07, y: 0.22),
            colors: BrollTitleColors(text: .white, accent: rgb(0.55, 0.8, 1), tone: rgb(0.07, 0.08, 0.11), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["testimonial", "görüş", "review", "yorum", "quote", "avatar", "card"], symbol: "text.quote",
            root: .hstack([
                .rect(w: 0.8, h: .fill, fill: .accent, TKMotion(TKAnim(.scaleY(0, .top), ease: .outExpo, end: 0.45), exit: TKAnim(.scaleY(0, .bottom), ease: .inCubic))),
                .box(.vstack([
                        .text(0, TKStyle(font: .charter(.regular, italic: true), size: 6.2, leading: 1.25, align: .leading, shadow: nil, width: 0.55, lines: 3),
                              TKMotion(TKAnim(.fade, .move(0, -1), by: .line, ease: .outCubic, start: 0.3, end: 0.85, share: 0.7))),
                        .hstack([
                            .image(height: 5.6, circle: true, shadow: nil, optional: true, TKMotion(TKAnim(.scale(0), ease: .outBack, start: 0.55, end: 0.9))),
                            .text(1, TKStyle(font: .sans(.bold), size: 4.3, tracking: 0.04, align: .leading, fill: .accent, shadow: nil, width: 0.5, lines: 1, floor: true),
                                  TKMotion(TKAnim(.fade, ease: .outCubic, start: 0.6, end: 1))),
                        ], spacing: 1.2, align: .center),
                     ], spacing: 1.3, align: .leading),
                     fill: .tone.opacity(0.86), pad: 2.6, padY: 1.8, shadow: .lift,
                     boxMotion: TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, start: 0.15, end: 0.7))),
            ], spacing: 0, align: .center)),
    ]

    // MARK: Spor ve oyun

    static let sport: [BrollTitleDesign] = [
        // Forma numarası: dev konturlu numara, eğik ad kutusu ve pozisyon kutusu hızla eğilerek kayar
        BrollTitleDesign(
            id: "lower.jersey", name: BrollWords("Forma numarası", "Jersey number"), category: .lowerThird,
            fields: [.number("23", "23", limit: 3), .name("Kerem Akdoğan", "Luca Marin", limit: 26), .role("Orta saha", "Midfielder", limit: 24)],
            enter: 0.9, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.82, 0), tone: rgb(0.05, 0.1, 0.25), slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["sport", "spor", "player", "oyuncu", "number", "forma", "football", "futbol"], symbol: "tshirt",
            root: .hstack([
                .text(0, TKStyle(font: TKFont.impact.fixed, size: 17, fill: nil, stroke: TKStroke(0.035, .accent), shadow: .soft, width: 0.2, lines: 1),
                      TKMotion(TKAnim(.move(-10, 0), .skew(30), .fade, ease: .outExpo, end: 0.55), exit: TKAnim(.move(-8, 0), .fade, ease: .inExpo))),
                .vstack([
                    .box(.text(1, TKStyle(font: .narrow(.black), size: 7.6, tracking: 0.01, align: .leading, shadow: nil, width: 0.5, lines: 1)),
                         fill: .tone, pad: 2.2, padY: 0.9, skew: -12, shadow: .lift),
                    .box(.text(2, TKStyle(font: .narrow(.bold), size: 4.2, tracking: 0.12, align: .leading, casing: .upper, fill: .rgb(0.05, 0.05, 0.08),
                                          shadow: nil, width: 0.4, lines: 1, floor: true)),
                         fill: .accent, pad: 1.8, padY: 0.6, skew: -12).offset(-1.2, 0),
                ], spacing: 0, align: .leading,
                TKMotion(TKAnim(.move(-16, 0), .skew(24), .fade, by: .line, ease: .outExpo, start: 0.15, end: 0.85, share: 0.75),
                         exit: TKAnim(.move(16, 0), .skew(-20), .fade, by: .line, ease: .inExpo, share: 0.75))),
            ], spacing: 1.6, align: .center)),

        // Skor tabelası: ekranın üstünde ortada; skor vurarak açılır, iki takım kutusu ondan dışa doğru açılır
        BrollTitleDesign(
            id: "lower.scoreboard", name: BrollWords("Skor tabelası", "Scoreboard"), category: .lowerThird,
            fields: [.label("Kartallar", "Falcons", limit: 12).named("Ev sahibi", "Home team"), .number("2 – 1", "2 – 1", limit: 9).named("Skor", "Score"),
                     .label("Dalgalar", "Waves", limit: 12).named("Deplasman", "Away team"), .label("2. yarı 67'", "2nd half 67'", limit: 16).named("Devre", "Period")],
            enter: 1.0, exit: 0.5, position: CGPoint(x: 0.5, y: 0.9),
            colors: BrollTitleColors(text: .white, accent: rgb(0.1, 0.85, 0.5), tone: rgb(0.06, 0.07, 0.1), slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["score", "skor", "sport", "spor", "match", "maç", "top", "üst", "game"], symbol: "sportscourt",
            root: .vstack([
                .hstack([
                    .box(.text(0, TKStyle(font: .din, size: 6.8, tracking: 0.06, shadow: nil, width: 0.25, lines: 1)),
                         fill: .tone.opacity(0.9), pad: 2.4, padY: 1.1,
                         TKMotion(TKAnim(.wipe(.trailing), ease: .outExpo, start: 0.3, end: 0.85), exit: TKAnim(.wipe(.trailing), ease: .inExpo, start: 0.2))),
                    .box(.text(1, TKStyle(font: TKFont.dinWide.fixed, size: 7.2, tracking: 0.02, fill: .rgb(0.03, 0.05, 0.05), shadow: nil, width: 0.2, lines: 1)),
                         fill: .accent, pad: 2, padY: 1.1,
                         TKMotion(TKAnim(.scale(0), ease: .outBackStrong, end: 0.4), exit: TKAnim(.scale(0), ease: .inCubic, start: 0.5))),
                    .box(.text(2, TKStyle(font: .din, size: 6.8, tracking: 0.06, shadow: nil, width: 0.25, lines: 1)),
                         fill: .tone.opacity(0.9), pad: 2.4, padY: 1.1,
                         TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, start: 0.3, end: 0.85), exit: TKAnim(.wipe(.leading), ease: .inExpo, start: 0.2))),
                ], spacing: 0, align: .center),
                .box(.text(3, TKStyle(font: .din, size: 4.4, tracking: 0.12, fill: .white, shadow: nil, width: 0.3, lines: 1, floor: true)),
                     fill: .rgb(0, 0, 0).opacity(0.6), pad: 1.6, padY: 0.5,
                     TKMotion(TKAnim(.rise(.top), ease: .outExpo, start: 0.6, end: 1), exit: TKAnim(.rise(.top), ease: .inCubic, end: 0.5))),
            ], spacing: 0, align: .center)),

        // Oyuncu etiketi: neon konturlu eğik kutu parazitle açılır, ara sıra yeniden bozulur; takma ad ve rütbe
        BrollTitleDesign(
            id: "lower.gamer-tag", name: BrollWords("Oyuncu etiketi", "Gamer tag"), category: .lowerThird,
            fields: [.handle("GeceKuşu_07", "NightOwl_07", limit: 20), .label("Elmas lig · 2. sıra", "Diamond league · Rank 2", limit: 26)],
            enter: 0.9, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(0.75, 0.3, 1), tone: rgb(0.04, 0.03, 0.08), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["gaming", "oyun", "gamer", "neon", "glitch", "parazit", "esports", "stream", "yayın"], symbol: "gamecontroller",
            root: .box(.vstack([
                    .text(0, TKStyle(font: TKFont.monoBold.fixed, size: 6.6, tracking: 0.02, align: .leading, shadow: nil,
                                     glow: TKGlow(blur: 1.2, ink: .accent, opacity: 0.7), width: 0.5, lines: 1)),
                    .text(1, TKStyle(font: .sans(.bold), size: 4, tracking: 0.16, align: .leading, casing: .upper, fill: .accent, shadow: nil, width: 0.5, lines: 1, floor: true)),
                 ], spacing: 0.5, align: .leading),
                 fill: .tone.opacity(0.9), stroke: TKStroke(0.3, .accent), pad: 2.6, padY: 1.4, skew: -10, glow: TKGlow(blur: 1.4, ink: .accent, opacity: 0.6),
                 TKMotion(TKAnim(.glitch(3), .fade, .scaleX(1.3, .leading), ease: .outExpo, end: 0.75),
                          exit: TKAnim(.glitch(3), .fade, ease: .inCubic), loop: [.glitch(0.8, 2.9)]))),

        // İstatistik çubuğu: vurgu sütunu grafik gibi aşağıdan yükselir, büyük sayı vurur, birim ve oyuncu adı yanında
        BrollTitleDesign(
            id: "lower.stat-bar", name: BrollWords("İstatistik", "Stat bar"), category: .lowerThird,
            fields: [.number("28", "28", limit: 5), .label("Sayı", "Points", limit: 14), .name("Deniz Çakıroğlu", "Riley Stone", limit: 28)],
            enter: 1.0, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.4, 0.1), tone: rgb(0.06, 0.06, 0.08), slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["stat", "istatistik", "sport", "spor", "number", "sayı", "score"], symbol: "chart.bar.fill",
            exitAll: nil,
            root: .hstack([
                .box(.text(0, TKStyle(font: TKFont.din.fixed, size: 12, fill: .white, shadow: nil, width: 0.2, lines: 1),
                           TKMotion(TKAnim(.scale(1.6), .fade, ease: .outBackStrong, start: 0.35, end: 0.75))),
                     fill: .accent, pad: 2, padY: 0.8,
                     boxMotion: TKMotion(TKAnim(.scaleY(0, .bottom), ease: .outExpo, end: 0.45)),
                     TKMotion(exit: TKAnim(.scaleY(0, .bottom), ease: .inExpo, start: 0.35))),
                .box(.vstack([
                        .text(1, TKStyle(font: .din, size: 4.6, tracking: 0.14, align: .leading, fill: .accent, shadow: nil, width: 0.4, lines: 1, floor: true)),
                        .text(2, TKStyle(font: .din, size: 7.4, tracking: 0.02, align: .leading, shadow: nil, width: 0.45, lines: 1)),
                     ], spacing: 0.3, align: .leading,
                     TKMotion(TKAnim(.rise(.bottom), by: .line, ease: .outExpo, start: 0.45, end: 1, share: 0.7))),
                     fill: .tone.opacity(0.88), pad: 2.2, padY: 1.2,
                     boxMotion: TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, start: 0.3, end: 0.8)),
                     TKMotion(exit: TKAnim(.wipe(.leading), ease: .inExpo, end: 0.7))),
            ], spacing: 0, align: .center)),

        // Okbaşları: üç vurgu ok başı sırayla fırlar, ardından eğik ad kutusu ve görev açılır
        BrollTitleDesign(
            id: "lower.chevrons", name: BrollWords("Ok başları", "Chevrons"), category: .lowerThird,
            fields: [.name("Tuğçe Erdoğmuş", "Jade Mercer", limit: 28), .role("Kaptan", "Captain", limit: 24)],
            enter: 1.0, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(0.1, 0.9, 1), tone: rgb(0.04, 0.05, 0.08), slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["arrow", "ok", "chevron", "sport", "spor", "action", "dynamic", "dinamik"], symbol: "chevron.right.2",
            root: .hstack([
                .hstack([
                    .triangle(w: 2.6, h: 7, point: .trailing, fill: .accent.opacity(0.4)),
                    .triangle(w: 2.6, h: 7, point: .trailing, fill: .accent.opacity(0.7)),
                    .triangle(w: 2.6, h: 7, point: .trailing, fill: .accent),
                ], spacing: 0.5, align: .center,
                TKMotion(TKAnim(.move(-6, 0), .fade, by: .line, ease: .outExpo, end: 0.55, share: 0.55),
                         exit: TKAnim(.move(6, 0), .fade, by: .line, ease: .inExpo, share: 0.6, order: .reverse))),
                .vstack([
                    .box(.text(0, TKStyle(font: .futuraCondensed, size: 8.4, tracking: 0.02, align: .leading, shadow: nil, width: 0.5, lines: 1)),
                         fill: .tone.opacity(0.9), pad: 2.2, padY: 0.8, skew: -14),
                    .text(1, TKStyle(font: .futura(.bold), size: 4.2, tracking: 0.3, align: .leading, casing: .upper, fill: .accent, shadow: .strong,
                                     width: 0.45, lines: 1, floor: true)).offset(1.4, 0),
                ], spacing: 0.6, align: .leading,
                TKMotion(TKAnim(.wipe(.leading), by: .line, ease: .outExpo, start: 0.3, end: 1, share: 0.7),
                         exit: TKAnim(.wipe(.leading), by: .line, ease: .inExpo, share: 0.8))),
            ], spacing: 1.6, align: .center)),
    ]

    // MARK: Düğün ve etkinlik

    static let event: [BrollTitleDesign] = [
        // Düğün: italik serif iki ad, & vurgulu; harfler ortadan bulanıktan toplanır, ince çizgiler ortadan açılır
        BrollTitleDesign(
            id: "lower.wedding", name: BrollWords("Düğün", "Wedding"), category: .lowerThird,
            fields: [.title("Ayşe & Mert", "Olivia & James", limit: 32), .date("14 Haziran 2026 · Bodrum", "14 June 2026 · Lakeside", limit: 40)],
            seconds: 5, enter: 1.4, exit: 0.7, position: CGPoint(x: 0.5, y: 0.17),
            colors: BrollTitleColors(text: .white, accent: rgb(0.93, 0.78, 0.62)),
            uppercase: false, tags: ["wedding", "düğün", "love", "aşk", "event", "etkinlik", "serif", "elegant", "zarif"], symbol: "heart",
            root: .vstack([
                .rect(w: 18, h: 0.3, fill: .text, shadow: .strong,
                      TKMotion(TKAnim(.scaleX(0, .center), ease: .inOutCubic, start: 0.2, end: 0.8), exit: TKAnim(.scaleX(0, .center), ease: .inCubic))),
                .text(0, TKStyle(font: .didot(.regular, italic: true), size: 12, tracking: 0.02, shadow: TKShadow(blur: 2, y: 0.35, opacity: 0.8), width: 0.75, lines: 1,
                                 accentWords: .index(1)),
                      TKMotion(TKAnim(.fade, .spread(0.6), .move(0, -1), by: .word, ease: .outQuart, end: 0.85, share: 0.75, order: .center),
                               exit: TKAnim(.fade, .move(0, 1), ease: .inCubic))),
                .text(1, TKStyle(font: .futura(.medium), size: 3.8, tracking: 0.34, casing: .upper, shadow: .strong, width: 0.75, lines: 1, floor: true),
                      TKMotion(TKAnim(.fade, .spread(0.4), by: .word, ease: .outCubic, start: 0.5, end: 1, share: 0.8, order: .center))),
                .rect(w: 18, h: 0.3, fill: .text, shadow: .strong,
                      TKMotion(TKAnim(.scaleX(0, .center), ease: .inOutCubic, start: 0.3, end: 0.9), exit: TKAnim(.scaleX(0, .center), ease: .inCubic))),
            ], spacing: 1.3)),

        // Davetiye çerçevesi: ince çerçeveli koyu kart büyükten yerine oturur, üst satır, Bodoni ad ve etkinlik
        BrollTitleDesign(
            id: "lower.invitation", name: BrollWords("Davetiye", "Invitation"), category: .lowerThird,
            fields: [.kicker("Açılış konuşması", "Opening keynote", limit: 30), .name("Prof. Nesrin Ilıcak", "Dr. Amelia Grant", limit: 32),
                     .subtitle("Kış Tasarım Buluşması", "Winter Design Forum", limit: 40)],
            enter: 1.2, exit: 0.6, position: CGPoint(x: 0.5, y: 0.18),
            colors: BrollTitleColors(text: rgb(1, 0.98, 0.94), accent: rgb(0.85, 0.72, 0.5), tone: rgb(0.06, 0.05, 0.05), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["event", "etkinlik", "invitation", "davet", "frame", "çerçeve", "conference", "konferans", "speaker"], symbol: "rectangle.inset.filled",
            root: .layer([
                .rect(w: .fill, h: .fill, fill: .tone.opacity(0.66), stroke: TKStroke(0.2, .accent),
                      TKMotion(TKAnim(.scale(1.12), .fade, ease: .outQuart, end: 0.6), exit: TKAnim(.scale(1.06), .fade, ease: .inCubic))),
                .vstack([
                    .text(0, TKStyle(font: .futura(.medium), size: 3.6, tracking: 0.36, casing: .upper, fill: .accent, shadow: nil, width: 0.6, lines: 1, floor: true)),
                    .text(1, TKStyle(font: .bodoni(.regular), size: 9, tracking: 0.01, shadow: nil, width: 0.6, lines: 1)),
                    .text(2, TKStyle(font: .bodoni(.regular, italic: true), size: 4.6, fill: .text.opacity(0.85), shadow: nil, width: 0.6, lines: 1, floor: true)),
                ], spacing: 0.8,
                TKMotion(TKAnim(.fade, .move(0, -1.2), by: .line, ease: .outCubic, start: 0.3, end: 1, share: 0.6),
                         exit: TKAnim(.fade, ease: .inCubic, end: 0.6))),
            ], pad: 4, padY: 2.2)),

        // Ok etiket: sağa bakan uçlu etiket soldan maskeli kayar; sıradaki konuşmacı ve saat
        BrollTitleDesign(
            id: "lower.arrow-tag", name: BrollWords("Ok etiket", "Arrow tag"), category: .lowerThird,
            fields: [.kicker("Sıradaki", "Up next", limit: 18), .name("Onur Bağcı · 14:30", "Ethan Cole · 2:30 PM", limit: 30)],
            enter: 0.9, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(0.2, 0.75, 0.55), tone: rgb(0.05, 0.06, 0.08), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["arrow", "ok", "tag", "etiket", "next", "sıradaki", "event", "program", "agenda"], symbol: "arrowshape.right.fill",
            root: .hstack([
                .box(.text(0, TKStyle(font: .sans(.bold), size: 4.4, tracking: 0.16, casing: .upper, fill: .white, shadow: nil, width: 0.3, lines: 1, floor: true)),
                     fill: .tone.opacity(0.92), pad: 2, padY: 2.2),
                .box(.text(1, TKStyle(font: .sans(.bold), size: 7, tracking: -0.01, align: .leading, fill: .white, shadow: nil, width: 0.5, lines: 1)),
                     fill: .accent, pad: 2.2, padY: 1.4),
                .triangle(w: 4, h: .fill, point: .trailing, fill: .accent),
            ], spacing: 0, align: .center,
            TKMotion(TKAnim(.rise(.leading), by: .line, ease: .outExpo, end: 1, share: 0.6),
                     exit: TKAnim(.rise(.trailing), by: .line, ease: .inExpo, share: 0.6, order: .reverse)))),

        // Kutlama: ad ortada, çevresinde renkli noktalar sırayla patlayarak belirir ve hafifçe süzülür
        BrollTitleDesign(
            id: "lower.celebrate", name: BrollWords("Kutlama", "Celebration"), category: .lowerThird,
            fields: [.title("İyi ki doğdun Ece!", "Happy birthday, Mia!", limit: 30), .subtitle("Sevgiyle, bütün aile", "With love, the whole family", limit: 40)],
            enter: 1.1, exit: 0.5, position: CGPoint(x: 0.5, y: 0.18),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.4, 0.6), tone: rgb(1, 0.82, 0.2), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["party", "parti", "birthday", "doğum günü", "celebration", "kutlama", "confetti", "fun"], symbol: "party.popper",
            root: .hstack([
                .layer([
                    .rect(w: 8, h: 9, fill: nil),
                    .ellipse(w: 2.2, h: 2.2, fill: .accent).offset(-2, 3),
                    .ellipse(w: 1.4, h: 1.4, fill: .tone).offset(2.4, 1.2),
                    .ellipse(w: 1.8, h: 1.8, fill: .rgb(0.35, 0.8, 1)).offset(-1, -2.6),
                    .rect(w: 2.4, h: 0.7, fill: .tone, corner: 0.35).offset(2.6, -3.2),
                ], TKMotion(TKAnim(.scale(0), .move(4, 0), by: .line, ease: .outBackStrong, start: 0.35, end: 1, share: 0.5, order: .random),
                            exit: TKAnim(.scale(0), by: .line, ease: .inCubic, share: 0.5, order: .random))),
                .vstack([
                    .text(0, TKStyle(font: .sans(.heavy), size: 9, tracking: -0.02, shadow: .strong, width: 0.62, lines: 2),
                          TKMotion(TKAnim(.scale(0.3), .fade, .move(0, -2), by: .word, ease: .outBackStrong, end: 0.7, share: 0.5),
                                   exit: TKAnim(.scale(0.6), .fade, by: .word, ease: .inCubic, share: 0.6))),
                    .text(1, TKStyle(font: .sans(.semibold), size: 4.6, fill: .tone, shadow: .strong, width: 0.55, lines: 1, floor: true),
                          TKMotion(TKAnim(.fade, .move(0, -1.2), ease: .outCubic, start: 0.55, end: 1))),
                ], spacing: 0.6),
                .layer([
                    .rect(w: 8, h: 9, fill: nil),
                    .ellipse(w: 1.6, h: 1.6, fill: .tone).offset(-2.4, 3.2),
                    .ellipse(w: 2.4, h: 2.4, fill: .accent).offset(1.6, 1.4),
                    .rect(w: 2.4, h: 0.7, fill: .rgb(0.35, 0.8, 1), corner: 0.35).offset(-2.2, -1.6),
                    .ellipse(w: 1.3, h: 1.3, fill: .rgb(0.35, 0.8, 1)).offset(2.4, -3.4),
                ], TKMotion(TKAnim(.scale(0), .move(-4, 0), by: .line, ease: .outBackStrong, start: 0.35, end: 1, share: 0.5, order: .random),
                            exit: TKAnim(.scale(0), by: .line, ease: .inCubic, share: 0.5, order: .random))),
            ], spacing: 1.2, align: .center)),
    ]

    // MARK: Teknoloji ve ürün

    static let tech: [BrollTitleDesign] = [
        // Özellik oku: halkalı nokta belirir, ince çizgi ondan sağa çizilir, etiket ve büyük değer çizginin üstünde açılır
        BrollTitleDesign(
            id: "lower.spec-callout", name: BrollWords("Özellik oku", "Spec call-out"), category: .lowerThird,
            fields: [.label("Pil ömrü", "Battery life", limit: 22), .number("18 saat", "18 hours", limit: 12)],
            enter: 1.1, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.24),
            colors: BrollTitleColors(text: .white, accent: rgb(0.3, 0.85, 1)),
            uppercase: false, tags: ["tech", "teknoloji", "spec", "özellik", "product", "ürün", "callout", "line"], symbol: "smallcircle.filled.circle",
            root: .hstack([
                .layer([
                    .ellipse(w: 4.4, h: 4.4, fill: nil, stroke: TKStroke(0.3, .accent), shadow: .soft,
                             TKMotion(TKAnim(.scale(0), ease: .outBack, start: 0.08, end: 0.4), loop: [.pulse(0.08, 1.4)])),
                    .ellipse(w: 1.6, h: 1.6, fill: .accent, TKMotion(TKAnim(.scale(0), ease: .outBackStrong, end: 0.3))),
                ]),
                .rect(w: 9, h: 0.25, fill: .accent, shadow: .soft,
                      TKMotion(TKAnim(.scaleX(0, .leading), ease: .inOutCubic, start: 0.2, end: 0.55), exit: TKAnim(.scaleX(0, .leading), ease: .inCubic))),
                .vstack([
                    .text(0, TKStyle(font: TKFont.mono.fixed, size: 4, tracking: 0.08, align: .leading, casing: .upper, fill: .accent, shadow: .strong, width: 0.4, lines: 1, floor: true)),
                    .text(1, TKStyle(font: .dinWide, size: 9.6, tracking: -0.01, align: .leading, shadow: .strong, width: 0.45, lines: 1)),
                ], spacing: 0.2, align: .leading,
                TKMotion(TKAnim(.rise(.leading), by: .line, ease: .outExpo, start: 0.5, end: 1, share: 0.75),
                         exit: TKAnim(.rise(.leading), by: .line, ease: .inExpo, end: 0.7, share: 0.8))),
            ], spacing: 0.4, align: .center)),

        // Terminal: koyu kutuda komut istemi, ad daktiloyla yazılır, imleç yanıp söner, görev yeşil satırda
        BrollTitleDesign(
            id: "lower.terminal", name: BrollWords("Terminal", "Terminal"), category: .lowerThird,
            fields: [.name("Gökhan Işıktaş", "Priya Raman", limit: 26), .role("Yazılım mühendisi", "Software engineer", limit: 36)],
            enter: 1.3, exit: 0.45, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(0.35, 1, 0.5), tone: rgb(0.04, 0.05, 0.05), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["tech", "teknoloji", "code", "kod", "terminal", "typewriter", "daktilo", "developer"], symbol: "terminal",
            root: .box(.vstack([
                    .hstack([
                        .fixed(BrollWords(">"), TKStyle(font: TKFont.monoBold.fixed, size: 6.2, fill: .accent, shadow: nil, lines: 1)),
                        .text(0, TKStyle(font: TKFont.monoBold.fixed, size: 6.2, align: .leading, shadow: nil, width: 0.5, lines: 1),
                              TKMotion(TKAnim(.appear, by: .char, ease: .linear, start: 0.2, end: 0.75, share: 0.05))),
                        .rect(w: 2.6, h: 4.6, fill: .accent, TKMotion(loop: [.blink(0.9)])),
                    ], spacing: 1.2, align: .center),
                    .text(1, TKStyle(font: TKFont.mono.fixed, size: 4.2, align: .leading, fill: .accent, shadow: nil, width: 0.5, lines: 1, floor: true),
                          TKMotion(TKAnim(.appear, by: .word, ease: .linear, start: 0.75, end: 1, share: 0.1))),
                 ], spacing: 0.8, align: .leading),
                 fill: .tone.opacity(0.88), stroke: TKStroke(0.12, .accent.opacity(0.5)), corner: 0.8, pad: 2.4, padY: 1.6,
                 boxMotion: TKMotion(TKAnim(.scaleY(0.04, .center), .fade, ease: .outExpo, end: 0.25)),
                 TKMotion(exit: TKAnim(.scaleY(0.04, .center), .fade, ease: .inExpo)))),

        // Ürün etiketi: ürün adı ve özellik satırı, fiyat rozeti zıplayarak yanına oturur
        BrollTitleDesign(
            id: "lower.price-tag", name: BrollWords("Ürün etiketi", "Product tag"), category: .lowerThird,
            fields: [.title("Kamp feneri Mini", "Camp lantern Mini", limit: 30), .subtitle("Şarjlı · su geçirmez · 320 g", "Rechargeable · waterproof · 320 g", limit: 44),
                     .number("₺1.299", "$49", limit: 10)],
            enter: 1.0, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.85, 0.15), tone: rgb(0.07, 0.07, 0.09), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["product", "ürün", "price", "fiyat", "shop", "alışveriş", "review", "inceleme"], symbol: "tag",
            root: .hstack([
                .box(.vstack([
                        .text(0, TKStyle(font: .sans(.bold), size: 7.4, tracking: -0.01, align: .leading, shadow: nil, width: 0.5, lines: 1)),
                        .text(1, TKStyle(font: .sans(.medium), size: 4.1, align: .leading, fill: .text.opacity(0.75), shadow: nil, width: 0.5, lines: 1, floor: true)),
                     ], spacing: 0.4, align: .leading,
                     TKMotion(TKAnim(.fade, .move(-1.5, 0), by: .line, ease: .outCubic, start: 0.2, end: 0.8, share: 0.7))),
                     fill: .tone.opacity(0.88), corner: 1.2, pad: 2.4, padY: 1.5, shadow: .lift,
                     boxMotion: TKMotion(TKAnim(.scaleX(0.3, .leading), .fade, ease: .outExpo, end: 0.5))),
                .box(.text(2, TKStyle(font: TKFont.dinWide.fixed, size: 7.4, fill: .rgb(0.08, 0.07, 0.02), shadow: nil, width: 0.2, lines: 1)),
                     fill: .accent, corner: 99, pad: 2, padY: 2, shadow: .lift,
                     TKMotion(TKAnim(.move(0, 10), .fade, ease: .outBounce, start: 0.4, end: 1), exit: TKAnim(.scale(0), ease: .inCubic, end: 0.6))),
            ], spacing: -1, align: .center)),

        // Özellik çipleri: başlık ve altında üç hap çip sırayla zıplar
        BrollTitleDesign(
            id: "lower.feature-chips", name: BrollWords("Özellik çipleri", "Feature chips"), category: .lowerThird,
            fields: [.title("Yeni sürüm 3.0", "New in version 3.0", limit: 30),
                     BrollTitleField(BrollWords("Çip 1", "Chip 1"), BrollWords("Karanlık mod", "Dark mode"), limit: 18),
                     BrollTitleField(BrollWords("Çip 2", "Chip 2"), BrollWords("Çevrimdışı", "Offline"), limit: 18),
                     BrollTitleField(BrollWords("Çip 3", "Chip 3"), BrollWords("İki kat hız", "2× faster"), limit: 18)],
            enter: 1.1, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(0.45, 0.55, 1), tone: rgb(0.06, 0.07, 0.12), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["tech", "teknoloji", "chips", "çip", "features", "özellik", "update", "güncelleme", "app"], symbol: "square.grid.3x1.below.line.grid.1x2",
            root: .vstack([
                .text(0, TKStyle(font: .grotesk(.bold), size: 8, tracking: -0.015, align: .leading, shadow: .strong, width: 0.6, lines: 1),
                      TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, end: 0.5), exit: TKAnim(.rise(.bottom), ease: .inCubic))),
                .hstack([
                    .box(.text(1, TKStyle(font: .grotesk(.medium), size: 4.8, shadow: nil, width: 0.25, lines: 1, floor: true)),
                         fill: .tone.opacity(0.85), stroke: TKStroke(0.15, .accent), corner: 99, pad: 1.8, padY: 0.8),
                    .box(.text(2, TKStyle(font: .grotesk(.medium), size: 4.8, shadow: nil, width: 0.25, lines: 1, floor: true)),
                         fill: .tone.opacity(0.85), stroke: TKStroke(0.15, .accent), corner: 99, pad: 1.8, padY: 0.8),
                    .box(.text(3, TKStyle(font: .grotesk(.medium), size: 4.8, fill: .white, shadow: nil, width: 0.25, lines: 1, floor: true)),
                         fill: .accent, corner: 99, pad: 1.8, padY: 0.8),
                ], spacing: 1, align: .center,
                TKMotion(TKAnim(.scale(0), .move(0, -2), by: .line, ease: .outBackStrong, start: 0.35, end: 1, share: 0.5),
                         exit: TKAnim(.scale(0), by: .line, ease: .inCubic, share: 0.6, order: .reverse))),
            ], spacing: 1.2, align: .leading)),

        // Yükleme çubuğu: ad ve görevin altında ince çubuk soldan sağa dolar, yüzde gibi küçük etiket ucunda
        BrollTitleDesign(
            id: "lower.progress", name: BrollWords("Yükleme çubuğu", "Progress bar"), category: .lowerThird,
            fields: [.name("Ozan Türkoğlu", "Felix Moreau", limit: 28), .role("Donanım tasarımcısı", "Hardware designer", limit: 40)],
            enter: 1.4, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(0.25, 1, 0.8)),
            uppercase: false, tags: ["tech", "teknoloji", "progress", "yükleme", "loading", "bar", "çubuk"], symbol: "slider.horizontal.below.rectangle",
            root: .vstack([
                .vstack([
                    .text(0, TKStyle(font: .dinWide, size: 8.4, tracking: -0.01, align: .leading, shadow: .strong, width: 0.6, lines: 1),
                          TKMotion(TKAnim(.fade, .blur(1.2), ease: .outCubic, start: 0.1, end: 0.6), exit: TKAnim(.fade, .move(0, 1), ease: .inCubic))),
                    .rect(w: .fill, h: 0.6, fill: .white.opacity(0.3), shadow: .soft,
                          TKMotion(TKAnim(.fade, ease: .linear, end: 0.15), exit: TKAnim(.scaleX(0, .trailing), ease: .inExpo))),
                    .rect(w: .fill, h: 0.6, fill: .accent, glow: TKGlow(blur: 0.8, ink: .accent, opacity: 0.8),
                          TKMotion(TKAnim(.scaleX(0, .leading), ease: .inOutCubic, start: 0.15, end: 1),
                                   exit: TKAnim(.scaleX(0, .trailing), ease: .inExpo))).offset(0, 1.6),
                ], spacing: 1, align: .leading),
                .text(1, TKStyle(font: .sans(.medium), size: 4.4, tracking: 0.1, align: .leading, casing: .upper, fill: .accent, shadow: .strong,
                                 width: 0.6, lines: 1, floor: true),
                      TKMotion(TKAnim(.appear, by: .char, ease: .linear, start: 0.15, end: 1, share: 0.05))),
            ], spacing: -0.6, align: .leading)),
    ]

    // MARK: Dikey video ve diğerleri

    static let vertical: [BrollTitleDesign] = [
        // Dikey kimlik: ortada isteğe bağlı büyük yuvarlak avatar, iri ad ve hap içinde hesap; aşağıdan sırayla yükselir
        BrollTitleDesign(
            id: "lower.vertical-id", name: BrollWords("Dikey kimlik", "Vertical ID"), category: .lowerThird,
            fields: [.name("Nehir Akçağ", "Zoe Adler", limit: 26), .handle("@nehir.ciziyor", "@zoe.draws", limit: 28)],
            enter: 1.1, exit: 0.5, position: CGPoint(x: 0.5, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.5, 0.25)),
            uppercase: false, tags: ["vertical", "dikey", "reels", "story", "hikâye", "avatar", "social", "center"], symbol: "iphone",
            root: .vstack([
                .image(height: 13, circle: true, stroke: TKStroke(0.45, .accent), shadow: .soft, optional: true),
                .text(0, TKStyle(font: .sans(.heavy), size: 10, tracking: -0.025, shadow: .strong, width: 0.85, lines: 2)),
                .box(.text(1, TKStyle(font: .sans(.bold), size: 4.8, fill: .white, shadow: nil, width: 0.7, lines: 1, floor: true)),
                     fill: .accent, corner: 99, pad: 2, padY: 0.8),
            ], spacing: 1,
            TKMotion(TKAnim(.move(0, -5), .fade, by: .line, ease: .outBack, end: 1, share: 0.55),
                     exit: TKAnim(.move(0, -3), .fade, by: .line, ease: .inCubic, share: 0.7, order: .reverse)))),

        // Hikâye başlığı: ekranın üstünde bölüm hapı, satır satır beyaz kutularda büyük başlık
        BrollTitleDesign(
            id: "lower.story-top", name: BrollWords("Hikâye başlığı", "Story header"), category: .lowerThird,
            fields: [.label("Bölüm 2", "Part 2", limit: 14), .title("Bir günde üç şehir gezdik", "Three cities in a single day", limit: 50)],
            enter: 1.0, exit: 0.5, position: CGPoint(x: 0.5, y: 0.84),
            colors: BrollTitleColors(text: rgb(0.06, 0.06, 0.08), accent: rgb(1, 0.25, 0.4), tone: .white, slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["vertical", "dikey", "story", "hikâye", "top", "üst", "part", "bölüm", "social", "series"], symbol: "rectangle.portrait.topthird.inset.filled",
            root: .vstack([
                .box(.text(0, TKStyle(font: .sans(.bold), size: 4.4, tracking: 0.12, casing: .upper, fill: .white, shadow: nil, width: 0.5, lines: 1, floor: true)),
                     fill: .accent, corner: 99, pad: 2, padY: 0.8,
                     TKMotion(TKAnim(.scale(0), ease: .outBackStrong, end: 0.4), exit: TKAnim(.scale(0), ease: .inCubic, start: 0.4))),
                .text(1, TKStyle(font: .sans(.heavy), size: 8, tracking: -0.02, leading: 1.3, shadow: nil, width: 0.8, lines: 3,
                                 lineBox: TKBox(fill: .tone, padX: 0.3, padY: 0.16, corner: 0.18, shadow: .lift)),
                      TKMotion(TKAnim(.scale(0.6), .fade, by: .line, ease: .outBack, start: 0.2, end: 1, share: 0.6),
                               exit: TKAnim(.scale(0.8), .fade, by: .line, ease: .inCubic, share: 0.7))),
            ], spacing: 1.4)),

        // İki renkli ad: ad ve soyad iki satırda iri dar büyük harf, soyad vurgu renginde; kelimeler zıplayarak düşer
        BrollTitleDesign(
            id: "lower.bold-split", name: BrollWords("İki renkli ad", "Two-tone name"), category: .lowerThird,
            fields: [.name("İrem Şahinoğlu", "Ruby Castell", limit: 28), .role("Dansçı ve koreograf", "Dancer and choreographer", limit: 40)],
            enter: 1.1, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.22),
            colors: BrollTitleColors(text: .white, accent: rgb(0.3, 0.9, 0.95)),
            uppercase: true, tags: ["bold", "kalın", "bounce", "zıpla", "vertical", "dikey", "condensed", "two-tone"], symbol: "textformat.size",
            root: .vstack([
                .text(0, TKStyle(font: .narrow(.black), size: 12, tracking: -0.01, leading: 0.92, align: .leading, shadow: .strong, width: 0.6, lines: 2,
                                 accentWords: .last),
                      TKMotion(TKAnim(.move(0, 10), .fade, by: .word, ease: .outBounce, end: 0.75, share: 0.6),
                               exit: TKAnim(.move(0, -6), .fade, by: .word, ease: .inCubic, share: 0.7))),
                .text(1, TKStyle(font: .grotesk(.medium), size: 4.4, tracking: 0.14, align: .leading, casing: .upper, shadow: .strong, width: 0.5, lines: 2, floor: true),
                      TKMotion(TKAnim(.fade, .move(-2, 0), ease: .outCubic, start: 0.6, end: 1))),
            ], spacing: 1, align: .leading)),

        // Perde: vurgu rengi perde soldan kapanıp sağa açılır, altında ad ve görev hazır bekler
        BrollTitleDesign(
            id: "lower.curtain", name: BrollWords("Perde", "Curtain reveal"), category: .lowerThird,
            fields: [.name("Volkan Erişen", "Adrian Wolfe", limit: 28), .role("Ses kayıt teknisyeni", "Recording engineer", limit: 40)],
            enter: 1.2, exit: 0.6, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.82, 0.1), tone: rgb(0.06, 0.06, 0.08), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["curtain", "perde", "wipe", "sil", "reveal", "color", "renk"], symbol: "rectangle.lefthalf.inset.filled.arrow.left",
            exitAll: nil,
            root: .layer([
                .rect(w: .fill, h: .fill, fill: .tone.opacity(0.85),
                      TKMotion(TKAnim(.fade, ease: .linear, start: 0.36, end: 0.38), exit: TKAnim(.wipe(.leading), ease: .inExpo, start: 0.3))),
                .vstack([
                    .text(0, TKStyle(font: .sans(.bold), size: 8.4, tracking: -0.015, align: .leading, shadow: nil, width: 0.55, lines: 1)),
                    .text(1, TKStyle(font: .sans(.medium), size: 4.3, tracking: 0.1, align: .leading, casing: .upper, fill: .accent, shadow: nil, width: 0.55, lines: 1, floor: true)),
                ], spacing: 0.4, align: .leading,
                TKMotion(TKAnim(.fade, ease: .linear, start: 0.36, end: 0.38), exit: TKAnim(.wipe(.leading), ease: .inExpo, end: 0.75))),
                .rect(w: .fill, h: .fill, fill: .accent,
                      TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, end: 0.38), then: TKAnim(.wipe(.trailing), ease: .inOutCubic, start: 0.38, end: 0.8))),
            ], pad: 2.4, padY: 1.5, align: .leading)),

        // Kontur yankısı: dolu ad konturlu kopyasının üstüne kayarak oturur, görev kelime kelime gelir
        BrollTitleDesign(
            id: "lower.outline-shadow", name: BrollWords("Kontur gölge", "Outline shadow"), category: .lowerThird,
            fields: [.name("Selim Karabağ", "Nico Barrett", limit: 26), .role("Kaykay sporcusu", "Skateboarder", limit: 36)],
            enter: 1.0, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.35, 0.2)),
            uppercase: true, tags: ["outline", "kontur", "retro", "echo", "yankı", "street", "sokak"], symbol: "square.on.square",
            root: .vstack([
                .layer([
                    .text(0, TKStyle(font: .futuraCondensed, size: 11, tracking: 0.01, align: .leading, fill: nil, stroke: TKStroke(0.03, .accent),
                                     shadow: nil, width: 0.55, lines: 1),
                          TKMotion(TKAnim(.fade, ease: .outCubic, end: 0.3), exit: TKAnim(.fade, ease: .inCubic))).offset(0.8, -0.8),
                    .text(0, TKStyle(font: .futuraCondensed, size: 11, tracking: 0.01, align: .leading, shadow: .soft, width: 0.55, lines: 1),
                          TKMotion(TKAnim(.move(5, -5), .fade, ease: .outExpo, start: 0.15, end: 0.7), exit: TKAnim(.move(0.8, -0.8), .fade, ease: .inCubic, end: 0.6))),
                ], pad: 0.8, padY: 0.8, align: .leading),
                .text(1, TKStyle(font: .futura(.bold), size: 4.4, tracking: 0.22, align: .leading, casing: .upper, fill: .accent, shadow: .strong, width: 0.5, lines: 1, floor: true),
                      TKMotion(TKAnim(.fade, .move(0, -1.5), by: .word, ease: .outBack, start: 0.5, end: 1, share: 0.6))),
            ], spacing: 0.2, align: .leading)),

        // Raylar: iki ince çizgi karşı yönlerden çizilir, aradaki ad ve görev ortadan açılır; sağda
        BrollTitleDesign(
            id: "lower.rails", name: BrollWords("Raylar", "Rails"), category: .lowerThird,
            fields: [.name("Canan Yılmazer", "Iris Calder", limit: 28), .role("Bilim iletişimcisi", "Science communicator", limit: 40)],
            enter: 1.1, exit: 0.5, anchor: .trailing, position: CGPoint(x: 0.93, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(0.65, 0.9, 0.3)),
            uppercase: false, tags: ["lines", "çizgi", "rails", "ray", "right", "sağ", "minimal", "clean"], symbol: "equal",
            root: .vstack([
                .rect(w: .fill, h: 0.42, fill: .accent, shadow: .soft,
                      TKMotion(TKAnim(.scaleX(0, .trailing), ease: .inOutCubic, end: 0.5), exit: TKAnim(.scaleX(0, .leading), ease: .inCubic))),
                .text(0, TKStyle(font: .sans(.semibold), size: 8.6, tracking: -0.01, align: .trailing, shadow: .strong, width: 0.55, lines: 1),
                      TKMotion(TKAnim(.fade, .scaleY(0, .center), ease: .outExpo, start: 0.35, end: 0.85), exit: TKAnim(.fade, .scaleY(0, .center), ease: .inExpo))),
                .text(1, TKStyle(font: .sans(.medium), size: 4.2, tracking: 0.16, align: .trailing, casing: .upper, shadow: .strong, width: 0.55, lines: 1, floor: true),
                      TKMotion(TKAnim(.fade, ease: .outCubic, start: 0.55, end: 1), exit: TKAnim(.fade, ease: .inCubic, end: 0.6))),
                .rect(w: .fill, h: 0.42, fill: .accent, shadow: .soft,
                      TKMotion(TKAnim(.scaleX(0, .leading), ease: .inOutCubic, end: 0.5), exit: TKAnim(.scaleX(0, .trailing), ease: .inCubic))),
            ], spacing: 1, align: .trailing)),

        // Sağda cam kart: sağa yaslı koyu cam kart, sağda isteğe bağlı yuvarlak avatar; kart sağdan açılır
        BrollTitleDesign(
            id: "lower.glass-right", name: BrollWords("Sağda cam kart", "Right glass card"), category: .lowerThird,
            fields: [.name("Doğa Erkılıç", "Mila Sorensen", limit: 28), .role("Restoran sahibi", "Restaurant owner", limit: 40)],
            enter: 1.0, exit: 0.5, anchor: .trailing, position: CGPoint(x: 0.93, y: 0.2),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.7, 0.4), tone: rgb(0.1, 0.1, 0.12), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["glass", "cam", "card", "kart", "avatar", "right", "sağ"], symbol: "person.crop.rectangle",
            root: .layer([
                .rect(w: .fill, h: .fill, fill: .gradient(.tone.opacity(0.55), .tone.opacity(0.9), 0), stroke: TKStroke(0.12, .white.opacity(0.25)), corner: 2, shadow: .lift,
                      TKMotion(TKAnim(.scaleX(0.15, .trailing), .fade, ease: .outExpo, end: 0.55), exit: TKAnim(.scaleX(0.15, .trailing), .fade, ease: .inExpo, start: 0.3))),
                .hstack([
                    .vstack([
                        .text(0, TKStyle(font: .grotesk(.bold), size: 7.8, tracking: -0.015, align: .trailing, shadow: nil, width: 0.5, lines: 1)),
                        .text(1, TKStyle(font: .grotesk(.medium), size: 4.2, align: .trailing, fill: .accent, shadow: nil, width: 0.5, lines: 1, floor: true)),
                    ], spacing: 0.4, align: .trailing,
                    TKMotion(TKAnim(.fade, .move(2, 0), by: .line, ease: .outCubic, start: 0.3, end: 0.9, share: 0.7), exit: TKAnim(.fade, ease: .inCubic, end: 0.4))),
                    .image(height: 10, circle: true, stroke: TKStroke(0.3, .accent), shadow: nil, optional: true,
                           TKMotion(TKAnim(.scale(0), .rotate(30), ease: .outBack, start: 0.2, end: 0.7), exit: TKAnim(.scale(0), ease: .inCubic, end: 0.5))),
                ], spacing: 2, align: .center),
            ], pad: 2.6, padY: 1.6, align: .trailing)),
    ]

    // MARK: Ek tasarımlar

    static let extra: [BrollTitleDesign] = [
        // Ortadan açılan bloklar: vurgu bloğunda görev, beyaz blokta ad; ikisi aradaki çizgiden iki yana açılır
        BrollTitleDesign(
            id: "lower.split-block", name: BrollWords("Ortadan açılan", "Split blocks"), category: .lowerThird,
            fields: [.role("Konuk", "Guest", limit: 18), .name("Sinan Özdemiroğlu", "Victor Hale", limit: 28)],
            enter: 0.95, exit: 0.5, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: rgb(0.07, 0.07, 0.09), accent: rgb(0.1, 0.3, 0.95), tone: .white, slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["split", "block", "blok", "corporate", "kurumsal", "interview", "seam"], symbol: "rectangle.split.2x1.fill",
            exitAll: nil,
            root: .hstack([
                .box(.text(0, TKStyle(font: .grotesk(.bold), size: 4.4, tracking: 0.18, casing: .upper, fill: .white, shadow: nil, width: 0.22, lines: 1, floor: true),
                           TKMotion(TKAnim(.fade, ease: .outCubic, start: 0.35, end: 0.7))),
                     fill: .accent, pad: 2.2, padY: 2.25,
                     TKMotion(TKAnim(.scaleX(0, .trailing), ease: .outExpo, start: 0.05, end: 0.55),
                              exit: TKAnim(.scaleX(0, .trailing), ease: .inExpo, start: 0.3))),
                .rect(w: 0.5, h: .fill, fill: .white,
                      TKMotion(TKAnim(.scaleY(0, .center), ease: .outExpo, end: 0.3), exit: TKAnim(.scaleY(0, .center), ease: .inExpo, start: 0.6))),
                .box(.text(1, TKStyle(font: .grotesk(.bold), size: 8.4, tracking: -0.015, align: .leading, shadow: nil, width: 0.5, lines: 1),
                           TKMotion(TKAnim(.rise(.leading), ease: .outExpo, start: 0.35, end: 0.95))),
                     fill: .tone, pad: 2.4, padY: 1.1, shadow: .lift,
                     TKMotion(TKAnim(.scaleX(0, .leading), ease: .outExpo, start: 0.05, end: 0.6),
                              exit: TKAnim(.scaleX(0, .leading), ease: .inExpo, start: 0.2))),
            ], spacing: 0, align: .center)),

        // Esnek çizgi: ortada ad, altında kalın vurgu çizgisi yay gibi esneyerek açılır, görev çizginin altında
        BrollTitleDesign(
            id: "lower.elastic-line", name: BrollWords("Esnek çizgi", "Elastic line"), category: .lowerThird,
            fields: [.name("Beril Tanyıldız", "Maya Quinn", limit: 28), .role("Sokak fotoğrafçısı", "Street photographer", limit: 40)],
            enter: 1.1, exit: 0.5, position: CGPoint(x: 0.5, y: 0.17),
            colors: BrollTitleColors(text: .white, accent: rgb(1, 0.45, 0.15)),
            uppercase: false, tags: ["elastic", "esnek", "bounce", "center", "orta", "vlog", "line", "çizgi", "vertical", "dikey"], symbol: "arrow.left.and.right",
            root: .vstack([
                .text(0, TKStyle(font: .futura(.bold), size: 9, tracking: -0.01, shadow: .strong, width: 0.8, lines: 2),
                      TKMotion(TKAnim(.fade, .move(0, -3), .scale(0.9), ease: .outBack, end: 0.55), exit: TKAnim(.fade, .move(0, 2), ease: .inCubic))),
                .rect(w: 18, h: 0.9, fill: .accent, corner: 0.45, shadow: .soft,
                      TKMotion(TKAnim(.scaleX(0, .center), ease: .outElastic, start: 0.25, end: 1), exit: TKAnim(.scaleX(0, .center), ease: .inCubic))),
                .text(1, TKStyle(font: .futura(.medium), size: 4.4, tracking: 0.2, casing: .upper, shadow: .strong, width: 0.8, lines: 1, floor: true),
                      TKMotion(TKAnim(.fade, .move(0, 1.5), ease: .outCubic, start: 0.5, end: 1), exit: TKAnim(.fade, ease: .inCubic, end: 0.5))),
            ], spacing: 1.2)),
    ]
}
