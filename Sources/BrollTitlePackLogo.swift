import Foundation
import CoreGraphics

// MARK: - B-roll başlık paketi (Logo)
//
// Bu dosya paket ajanının: tasarımlar veri olarak, BrollTitleKit.swift türleriyle (bkz. TITLEKIT.md).
// Gruplar: açılış vuruşları (ortada, büyük), çerçeve ve rozetler, yan yana / üst üste kilitler, köşe imleri
// (bütün klip boyunca küçük), kapanış kartları, tek renk ve zeminli sürümler.

enum BrollTitlePackLogo {
    private static func c(_ r: Double, _ g: Double, _ b: Double) -> BrollRGBA { BrollRGBA(r: r, g: g, b: b) }

    static let designs: [BrollTitleDesign] = stings + badges + corners + plates

    // MARK: Açılış vuruşları

    static let stings: [BrollTitleDesign] = [
        // Patlama: logo hiçlikten aşarak fırlar, arkasında bir halka açılıp dağılır; slogan kelime kelime zıplar
        BrollTitleDesign(
            id: "logo.pop", name: BrollWords("Patlama", "Pop"), category: .logo,
            fields: [.tagline("Şimdi başlıyoruz", "Here we go")],
            enter: 1.0, exit: 0.5, colors: BrollTitleColors(accent: c(1, 0.78, 0.2)),
            uppercase: false, tags: ["logo", "pop", "patlama", "zıpla", "bounce"], symbol: "burst",
            root: .vstack([
                .layer([
                    .ellipse(w: .fill, h: .fill, fill: nil, stroke: TKStroke(0.7, .accent),
                             TKMotion(TKAnim(.scale(0.3), ease: .outExpo, start: 0.12, end: 0.5),
                                      then: TKAnim(.scale(1.35), .fade, ease: .outCubic, start: 0.5, end: 0.85))),
                    .image(height: 32, maxWidth: 72,
                           TKMotion(TKAnim(.scale(0), ease: .outBackStrong, end: 0.6),
                                    exit: TKAnim(.scale(0.2), .fade, ease: .inCubic))),
                ], pad: 4),
                .text(0, TKStyle(font: .sans(.bold), size: 4.6, tracking: 0.01, width: 0.7, floor: true),
                      TKMotion(TKAnim(.scale(0.3), .fade, by: .word, ease: .outBack, start: 0.45, end: 1, share: 0.6),
                               exit: TKAnim(.move(0, -2), .fade, ease: .inCubic, end: 0.7))),
            ], spacing: 0)),

        // Odak: logo büyükten, tamamen bulanık hâlde netleşerek yerine çekilir (kamera odağı gibi)
        BrollTitleDesign(
            id: "logo.focus", name: BrollWords("Odak çekme", "Rack focus"), category: .logo,
            fields: [.tagline("Gerçek hikâyeler", "Real stories")],
            seconds: 4.5, enter: 1.4, exit: 0.7, colors: BrollTitleColors(accent: c(0.75, 0.85, 1)),
            uppercase: true, tags: ["logo", "blur", "bulanık", "focus", "odak", "soft", "yumuşak"], symbol: "camera.aperture",
            root: .vstack([
                .image(height: 34, maxWidth: 76,
                       TKMotion(TKAnim(.blur(6), .scale(1.18), .fade, ease: .outQuart, end: 0.9),
                                exit: TKAnim(.blur(5), .scale(0.94), .fade, ease: .inCubic))),
                .text(0, TKStyle(font: .grotesk(.light), size: 3.8, tracking: 0.42, casing: .user, shadow: .strong, width: 0.7, floor: true),
                      TKMotion(TKAnim(.blur(2.5), .fade, by: .word, ease: .outCubic, start: 0.45, end: 1, share: 0.75),
                               exit: TKAnim(.blur(2), .fade, ease: .inCubic, end: 0.7))),
            ], spacing: 3.4)),

        // Düşüş: logo yukarıdan düşer ve zıplayarak oturur, altında gölgesi toplanır
        BrollTitleDesign(
            id: "logo.drop", name: BrollWords("Zıplayarak düşüş", "Bounce drop"), category: .logo,
            fields: [.tagline("Hafta sonu keyfi", "Weekend mode")],
            enter: 1.3, exit: 0.5, colors: BrollTitleColors(accent: c(0.4, 0.9, 0.55)),
            uppercase: false, tags: ["logo", "drop", "düş", "bounce", "zıpla", "elastic"], symbol: "arrow.down.to.line",
            root: .vstack([
                .vstack([
                    .image(height: 30, maxWidth: 70,
                           TKMotion(TKAnim(.move(0, 30), .fade, ease: .outBounce, end: 0.72),
                                    exit: TKAnim(.move(0, 14), .fade, ease: .inCubic))),
                    .ellipse(w: .fill, h: 1.3, fill: .black.opacity(0.28),
                             TKMotion(TKAnim(.scaleX(0.15, .center), .fade, ease: .outBounce, end: 0.72),
                                      exit: TKAnim(.scaleX(0.3, .center), .fade, ease: .inCubic))),
                ], spacing: 0.8),
                .text(0, TKStyle(font: .futura(.bold), size: 4.6, width: 0.7, floor: true),
                      TKMotion(TKAnim(.rise(.top), by: .word, ease: .outExpo, start: 0.62, end: 1, share: 0.7),
                               exit: TKAnim(.fade, ease: .inCubic, end: 0.6))),
            ], spacing: 3.4)),

        // Kart çevirme: logo koyu bir kartın üstünde, kart ters yüzünden dönerek önüne gelir
        BrollTitleDesign(
            id: "logo.flip", name: BrollWords("Kart çevirme", "Card flip"), category: .logo,
            fields: [.tagline("Yeni sezon yayında", "New season out now")],
            enter: 1.2, exit: 0.55,
            colors: BrollTitleColors(accent: c(0.55, 0.6, 1), tone: c(0.07, 0.07, 0.1), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["logo", "flip", "çevir", "3d", "card", "kart"], symbol: "rectangle.portrait.on.rectangle.portrait",
            root: .vstack([
                .box(.image(height: 26, maxWidth: 62, shadow: nil), fill: .tone.opacity(0.92),
                     stroke: TKStroke(0.18, .white.opacity(0.18)), corner: 3, pad: 4.5, shadow: .lift,
                     TKMotion(TKAnim(.scaleX(-1, .center), .fade, ease: .outBack, end: 0.7),
                              exit: TKAnim(.scaleX(0, .center), ease: .inCubic))),
                .text(0, TKStyle(font: .sans(.semibold), size: 4.2, width: 0.7, floor: true),
                      TKMotion(TKAnim(.scaleY(0, .center), .fade, by: .word, ease: .outBack, start: 0.5, end: 1, share: 0.7),
                               exit: TKAnim(.scaleY(0, .center), ease: .inCubic, end: 0.7))),
            ], spacing: 3)),

        // Yakından: logo kameranın önünden, çok büyük ve bulanık gelip yerine çarpar; slogan renkli şeritte açılır
        BrollTitleDesign(
            id: "logo.punch", name: BrollWords("Yakından vuruş", "Punch in"), category: .logo,
            fields: [.tagline("Sınırları zorla", "Push the limits", limit: 40)],
            enter: 0.9, exit: 0.5, colors: BrollTitleColors(accent: c(1, 0.25, 0.3)),
            uppercase: true, tags: ["logo", "zoom", "yakınlaş", "punch", "vuruş", "sport", "spor"], symbol: "plus.magnifyingglass",
            root: .vstack([
                .image(height: 32, maxWidth: 72,
                       TKMotion(TKAnim(.scale(3.2), .fade, .blur(3), ease: .outExpo, end: 0.55),
                                exit: TKAnim(.scale(3), .fade, .blur(3), ease: .inExpo))),
                .text(0, TKStyle(font: .narrow(.black), size: 4.6, tracking: 0.06, casing: .user, fill: .white, shadow: nil,
                                 width: 0.7, lines: 1, floor: true, lineBox: TKBox(fill: .accent, padX: 0.45, padY: 0.2)),
                      TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, start: 0.45, end: 0.95),
                               exit: TKAnim(.wipe(.trailing), ease: .inCubic, end: 0.7))),
            ], spacing: 3)),

        // Yarık: ince bir çizgi ortadan açılır, logo o çizgiden dikey olarak açılır; çizgi kapanıp kaybolur
        BrollTitleDesign(
            id: "logo.slit", name: BrollWords("Yarık", "Slit open"), category: .logo,
            fields: [.tagline("Işığa açılan kapı", "A door to the light")],
            enter: 1.2, exit: 0.6, colors: BrollTitleColors(accent: c(1, 0.92, 0.75)),
            uppercase: true, tags: ["logo", "line", "çizgi", "slit", "yarık", "open", "aç"], symbol: "arrow.up.and.down",
            root: .vstack([
                .layer([
                    .image(height: 30, maxWidth: 70,
                           TKMotion(TKAnim(.scaleY(0, .center), .fade, ease: .outExpo, start: 0.35, end: 0.9),
                                    exit: TKAnim(.scaleY(0, .center), ease: .inExpo))),
                    .rect(w: .fill, h: 0.35, fill: .accent, glow: TKGlow(blur: 1.5, ink: .accent, opacity: 0.8),
                          TKMotion(TKAnim(.scaleX(0, .center), ease: .inOutCubic, end: 0.4),
                                   then: TKAnim(.scaleX(0, .center), .fade, ease: .inCubic, start: 0.55, end: 0.9))),
                ], pad: 8, padY: 0),
                .text(0, TKStyle(font: .futura(.medium), size: 3.6, tracking: 0.36, casing: .user, width: 0.7, floor: true),
                      TKMotion(TKAnim(.rise(.top), ease: .outExpo, start: 0.6, end: 1),
                               exit: TKAnim(.fade, ease: .inCubic, end: 0.6))),
            ], spacing: 2.6)),

        // Vizör: dört köşe parantezi dışarıdan logoya kilitlenir, logo netleşir, alt satır yükselir
        BrollTitleDesign(
            id: "logo.frame-lock", name: BrollWords("Vizör kilidi", "Frame lock"), category: .logo,
            fields: [.tagline("Kayıtta", "Now recording", limit: 40)],
            enter: 1.1, exit: 0.5, colors: BrollTitleColors(accent: c(0.3, 0.95, 0.85)),
            uppercase: true, tags: ["logo", "brackets", "parantez", "frame", "çerçeve", "camera", "kamera"], symbol: "viewfinder",
            root: .vstack([
                .layer([
                    .brackets(arm: 4.5, weight: 0.55, ink: .accent,
                              TKMotion(TKAnim(.scale(1.7), .fade, ease: .outExpo, end: 0.55),
                                       exit: TKAnim(.scale(1.4), .fade, ease: .inCubic))),
                    .image(height: 26, maxWidth: 64,
                           TKMotion(TKAnim(.scale(0.85), .fade, .blur(2), ease: .outCubic, start: 0.3, end: 0.85),
                                    exit: TKAnim(.scale(0.9), .fade, ease: .inCubic))),
                ], pad: 4.5),
                .text(0, TKStyle(font: .din.fixed, size: 4.6, tracking: 0.24, casing: .user, width: 0.7, floor: true),
                      TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: 0.55, end: 1),
                               exit: TKAnim(.rise(.bottom), ease: .inCubic, end: 0.7))),
            ], spacing: 1.8)),

        // Nabız: logo yumuşak bir ışık halesiyle belirir ve kalp atışı gibi hafifçe atar
        BrollTitleDesign(
            id: "logo.heartbeat", name: BrollWords("Nabız", "Heartbeat"), category: .logo,
            fields: [.tagline("Her an canlı", "Alive every moment")],
            enter: 1.0, exit: 0.5, colors: BrollTitleColors(accent: c(1, 0.35, 0.5)),
            uppercase: false, tags: ["logo", "pulse", "nabız", "loop", "döngü", "heart", "kalp"], symbol: "heart",
            root: .vstack([
                .layer([
                    .ellipse(w: .fill, h: .fill, fill: .accent.opacity(0.1), stroke: TKStroke(0.3, .accent.opacity(0.8)),
                             TKMotion(TKAnim(.scale(0), .fade, ease: .outExpo, end: 0.7),
                                      exit: TKAnim(.scale(0.4), .fade, ease: .inCubic), loop: [.pulse(0.07, 0.9)])),
                    .image(height: 28, maxWidth: 66,
                           TKMotion(TKAnim(.scale(0.5), .fade, ease: .outBack, start: 0.1, end: 0.75),
                                    exit: TKAnim(.scale(0.6), .fade, ease: .inCubic), loop: [.pulse(0.03, 0.9)])),
                ], pad: 7),
                .text(0, TKStyle(font: .sans(.medium), size: 4, tracking: 0.04, width: 0.7, floor: true),
                      TKMotion(TKAnim(.fade, .move(0, 1.5), ease: .outCubic, start: 0.5, end: 1),
                               exit: TKAnim(.fade, ease: .inCubic, end: 0.6))),
            ], spacing: 2.2)),
    ]

    // MARK: Rozetler, kilitler ve kapanış kartları

    static let badges: [BrollTitleDesign] = [
        // Yuvarlak rozet: koyu daire aşarak büyür, logo dönerek içine oturur, dış halka toplanır
        BrollTitleDesign(
            id: "logo.round-badge", name: BrollWords("Yuvarlak rozet", "Round badge"), category: .logo,
            fields: [.tagline("Kalite onaylı", "Quality approved", limit: 40)],
            enter: 1.1, exit: 0.5,
            colors: BrollTitleColors(accent: c(0.95, 0.75, 0.35), tone: c(0.08, 0.08, 0.1), slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["logo", "badge", "rozet", "circle", "daire", "seal", "mühür"], symbol: "seal",
            root: .vstack([
                .layer([
                    .ellipse(w: 46, h: 46, fill: nil, stroke: TKStroke(0.4, .accent),
                             TKMotion(TKAnim(.scale(1.4), .fade, ease: .outExpo, start: 0.3, end: 0.9),
                                      exit: TKAnim(.scale(1.2), .fade, ease: .inCubic))),
                    .ellipse(w: 41, h: 41, fill: .tone.opacity(0.92), shadow: .lift,
                             TKMotion(TKAnim(.scale(0), ease: .outBackStrong, end: 0.55),
                                      exit: TKAnim(.scale(0), ease: .inCubic, start: 0.2))),
                    .image(height: 21, maxWidth: 31, shadow: nil,
                           TKMotion(TKAnim(.rotate(-90), .scale(0.3), .fade, ease: .outBack, start: 0.25, end: 0.8),
                                    exit: TKAnim(.rotate(45), .scale(0.3), .fade, ease: .inCubic, end: 0.7))),
                ]),
                .text(0, TKStyle(font: .sans(.bold), size: 3.4, tracking: 0.3, casing: .user, fill: .accent, shadow: .strong,
                                 width: 0.7, lines: 1, floor: true),
                      TKMotion(TKAnim(.fade, .spread(0.4), by: .char, ease: .outCubic, start: 0.55, end: 1, share: 0.7, order: .center),
                               exit: TKAnim(.fade, ease: .inCubic, end: 0.5))),
            ], spacing: 2.6)),

        // Hap: koyu hap ortadan açılır, içinde logo ve ad soldan kayar; altında küçük slogan
        BrollTitleDesign(
            id: "logo.pill", name: BrollWords("Hap rozet", "Pill badge"), category: .logo,
            fields: [.name("Deniz Mutfağı", "Harbor Kitchen", limit: 30), .tagline("Taze ve yerel", "Fresh and local", limit: 40)],
            enter: 1.0, exit: 0.5,
            colors: BrollTitleColors(accent: c(0.45, 0.85, 1), tone: c(0.06, 0.07, 0.09), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["logo", "pill", "hap", "badge", "rozet", "name", "ad"], symbol: "capsule",
            root: .vstack([
                .layer([
                    .pill(w: .fill, h: .fill, fill: .tone.opacity(0.88), stroke: TKStroke(0.2, .accent.opacity(0.7)), shadow: .lift,
                          TKMotion(TKAnim(.scaleX(0.1, .center), .fade, ease: .outExpo, end: 0.55),
                                   exit: TKAnim(.scaleX(0.1, .center), .fade, ease: .inCubic, start: 0.1))),
                    .hstack([
                        .image(height: 12, maxWidth: 32, shadow: nil,
                               TKMotion(TKAnim(.scale(0.4), .fade, ease: .outBack, start: 0.3, end: 0.75),
                                        exit: TKAnim(.fade, ease: .inCubic, end: 0.3))),
                        .text(0, TKStyle(font: .sans(.bold), size: 7, leading: 1.0, align: .leading, shadow: nil, width: 0.6, lines: 2),
                              TKMotion(TKAnim(.rise(.leading), ease: .outExpo, start: 0.4, end: 0.95),
                                       exit: TKAnim(.fade, ease: .inCubic, end: 0.3))),
                    ], spacing: 2.4),
                ], pad: 4, padY: 2.4),
                .text(1, TKStyle(font: .sans(.medium), size: 3.4, tracking: 0.2, casing: .upper, width: 0.7, lines: 1, floor: true),
                      TKMotion(TKAnim(.fade, .move(0, 1.5), ease: .outCubic, start: 0.6, end: 1),
                               exit: TKAnim(.fade, ease: .inCubic, end: 0.5))),
            ], spacing: 2)),

        // Etiket: beyaz yapıştırma etiketi eğik ve büyük çarpar, logo tek renk (zemin rengi) basılı
        BrollTitleDesign(
            id: "logo.sticker", name: BrollWords("Etiket", "Sticker slap"), category: .logo,
            fields: [.tagline("El yapımı", "Handmade", limit: 30)],
            enter: 0.9, exit: 0.45,
            colors: BrollTitleColors(text: c(0.1, 0.1, 0.12), accent: c(1, 0.4, 0.25), tone: c(0.1, 0.1, 0.12), slots: [.text, .accent, .tone]),
            uppercase: true, tags: ["logo", "sticker", "etiket", "stamp", "damga", "mono", "tek renk"], symbol: "seal.fill",
            root: .box(.vstack([
                    .image(height: 22, maxWidth: 56, tint: .tone, shadow: nil),
                    .rect(w: .fill, h: 0.45, fill: .accent),
                    .text(0, TKStyle(font: .futura(.bold), size: 4, tracking: 0.22, casing: .user, shadow: nil, width: 0.6, lines: 1, floor: true)),
                ], spacing: 1.8),
                fill: .white, corner: 2.2, pad: 4, shadow: TKShadow(blur: 1.6, y: 0.6, opacity: 0.45),
                TKMotion(TKAnim(.scale(1.6), .rotate(-14), .fade, ease: .outBackStrong, end: 0.55),
                         exit: TKAnim(.scale(0.6), .rotate(10), .fade, ease: .inCubic)))),

        // Kayan kilit: logo ortadan sola kayar, adı ve sloganı arkasından açılır
        BrollTitleDesign(
            id: "logo.slide-lockup", name: BrollWords("Kayan kilit", "Slide lockup"), category: .logo,
            fields: [.name("Mavi Tepe", "Blue Ridge Co", limit: 30), .tagline("Doğadan sofraya", "From nature to table", limit: 40)],
            enter: 1.3, exit: 0.55, colors: BrollTitleColors(accent: c(0.5, 0.8, 1)),
            uppercase: false, tags: ["logo", "lockup", "kilit", "slide", "kay", "name", "ad"], symbol: "rectangle.lefthalf.inset.filled",
            root: .hstack([
                .image(height: 21, maxWidth: 48,
                       TKMotion(TKAnim(.move(24, 0), .scale(0.6), .fade, ease: .outQuart, end: 0.75),
                                exit: TKAnim(.move(16, 0), .fade, ease: .inCubic, start: 0.3))),
                .vstack([
                    .text(0, TKStyle(font: .sans(.bold), size: 8.8, tracking: -0.01, leading: 1.0, align: .leading, width: 0.5, lines: 2),
                          TKMotion(TKAnim(.rise(.leading), ease: .outExpo, start: 0.45, end: 0.95),
                                   exit: TKAnim(.rise(.leading), ease: .inCubic, end: 0.7))),
                    .text(1, TKStyle(font: .sans(.semibold), size: 3.6, tracking: 0.18, align: .leading, casing: .upper, fill: .text.opacity(0.9), shadow: .strong,
                                     width: 0.5, lines: 1, floor: true),
                          TKMotion(TKAnim(.rise(.leading), ease: .outExpo, start: 0.6, end: 1),
                                   exit: TKAnim(.rise(.leading), ease: .inCubic, end: 0.6))),
                ], spacing: 0.6, align: .leading),
            ], spacing: 3.2, align: .center)),

        // Üst üste kilit: logo, ad, kısa çizgi, slogan; parçalar sırayla aşağıdan yükselir ve tersine iner
        BrollTitleDesign(
            id: "logo.stacked", name: BrollWords("Üst üste kilit", "Stacked lockup"), category: .logo,
            fields: [.name("Altın Başak", "Golden Field", limit: 30), .tagline("Fırından taze", "Fresh from the oven", limit: 40)],
            enter: 1.2, exit: 0.6, colors: BrollTitleColors(accent: c(1, 0.75, 0.3)),
            uppercase: true, tags: ["logo", "stack", "üst üste", "lockup", "kilit", "vertical", "dikey"], symbol: "square.stack",
            root: .vstack([
                .image(height: 22, maxWidth: 52),
                .gap(1),
                .text(0, TKStyle(font: .condensed(.bold), size: 8.4, tracking: 0.02, casing: .user, width: 0.8, lines: 1)),
                .rect(w: 9, h: 0.45, fill: .accent),
                .text(1, TKStyle(font: .sans(.medium), size: 3.4, tracking: 0.28, casing: .upper, width: 0.7, lines: 1, floor: true)),
            ], spacing: 1.6,
            TKMotion(TKAnim(.fade, .move(0, -3), .blur(1), by: .line, ease: .outExpo, share: 0.45),
                     exit: TKAnim(.fade, .move(0, 2), by: .line, ease: .inCubic, share: 0.6, order: .reverse)))),

        // İki renkli plaka: solda vurgu renginde logo bloğu aşağıdan, sağda koyu ad plakası soldan açılır
        BrollTitleDesign(
            id: "logo.split-plate", name: BrollWords("İki renkli plaka", "Split plate"), category: .logo,
            fields: [.name("Usta Ahşap", "Oak & Iron", limit: 30), .tagline("1998'den beri", "Since 1998", limit: 30)],
            enter: 1.1, exit: 0.5,
            colors: BrollTitleColors(accent: c(0.95, 0.45, 0.2), tone: c(0.07, 0.07, 0.08), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["logo", "plate", "plaka", "solid", "busy", "kalabalık", "lockup"], symbol: "rectangle.split.2x1.fill",
            root: .hstack([
                .layer([
                    .rect(w: .fill, h: .fill, fill: .accent, TKMotion(TKAnim(.wipe(.bottom), ease: .outExpo, end: 0.5),
                                                                     exit: TKAnim(.wipe(.top), ease: .inCubic, start: 0.35))),
                    .rect(w: 1, h: 17, fill: nil),
                    .image(height: 11, maxWidth: 30, shadow: nil,
                           TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: 0.25, end: 0.75),
                                    exit: TKAnim(.fade, ease: .inCubic, end: 0.4))),
                ], pad: 3, padY: 0),
                .layer([
                    .rect(w: .fill, h: .fill, fill: .tone.opacity(0.9), TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, start: 0.25, end: 0.75),
                                                                                exit: TKAnim(.wipe(.leading), ease: .inCubic, end: 0.75))),
                    .rect(w: 1, h: 17, fill: nil),
                    .vstack([
                        .text(0, TKStyle(font: .sans(.bold), size: 6, align: .leading, shadow: nil, width: 0.5, lines: 1),
                              TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: 0.5, end: 0.95))),
                        .text(1, TKStyle(font: .sans(.medium), size: 3.3, tracking: 0.16, align: .leading, casing: .upper, fill: .accent,
                                         shadow: nil, width: 0.5, lines: 1, floor: true),
                              TKMotion(TKAnim(.rise(.top), ease: .outExpo, start: 0.6, end: 1))),
                    ], spacing: 0.5, align: .leading, TKMotion(exit: TKAnim(.fade, ease: .inCubic, end: 0.4))),
                ], pad: 3.4, padY: 0, align: .leading),
            ], spacing: 0, align: .center, TKMotion(exit: TKAnim(.fade, ease: .inCubic, start: 0.6)))),

        // Kapanış kartı: logo, teşekkür satırı ve çerçeveli çağrı satırı sırayla gelir
        BrollTitleDesign(
            id: "logo.end-card", name: BrollWords("Kapanış kartı", "End card"), category: .logo,
            fields: [.title("İzlediğin için teşekkürler", "Thanks for watching", limit: 34),
                     .subtitle("Yeni bölümler her cuma", "New episodes every Friday", limit: 40)],
            seconds: 5, enter: 1.3, exit: 0.6, colors: BrollTitleColors(accent: c(1, 0.82, 0.3)),
            uppercase: false, tags: ["logo", "outro", "kapanış", "end card", "son", "thanks", "teşekkür", "cta"], symbol: "rectangle.and.text.magnifyingglass",
            root: .vstack([
                .image(height: 25, maxWidth: 60,
                       TKMotion(TKAnim(.scale(0.7), .fade, ease: .outBack, end: 0.5),
                                exit: TKAnim(.scale(0.9), .fade, ease: .inCubic))),
                .text(0, TKStyle(font: .sans(.bold), size: 8, tracking: -0.01, width: 0.86, lines: 2),
                      TKMotion(TKAnim(.rise(.bottom), by: .word, ease: .outExpo, start: 0.25, end: 0.8, share: 0.6),
                               exit: TKAnim(.fade, .move(0, -2), ease: .inCubic))),
                .box(.text(1, TKStyle(font: .sans(.semibold), size: 4.2, tracking: 0.04, fill: .accent, shadow: nil, width: 0.7, lines: 1, floor: true)),
                     fill: .black.opacity(0.35), stroke: TKStroke(0.25, .accent), corner: 3.2, pad: 3, padY: 1.4,
                     TKMotion(TKAnim(.scaleX(0.3, .center), .fade, ease: .outExpo, start: 0.55, end: 1),
                              exit: TKAnim(.fade, ease: .inCubic, end: 0.6))),
            ], spacing: 2.6)),

        // Geniş kapanış: solda büyük logo, sağda veda satırı ve hesap adı, altta boydan boya çizgi ve çağrı
        BrollTitleDesign(
            id: "logo.outro-wide", name: BrollWords("Geniş kapanış", "Wide outro"), category: .logo,
            fields: [.title("Bir dahaki sefere", "See you next time", limit: 30), .handle("@ornekkanal", "@samplechannel"),
                     .subtitle("Takipte kal, yenisi yolda", "Stay tuned, more is coming", limit: 44)],
            seconds: 5, enter: 1.3, exit: 0.6, colors: BrollTitleColors(accent: c(0.55, 0.95, 0.75)),
            uppercase: false, tags: ["logo", "outro", "kapanış", "end card", "son", "handle", "hesap", "cta"], symbol: "rectangle.bottomhalf.inset.filled",
            root: .vstack([
                .hstack([
                    .image(height: 24, maxWidth: 54,
                           TKMotion(TKAnim(.scale(0.5), .fade, .rotate(-20), ease: .outBack, end: 0.55),
                                    exit: TKAnim(.scale(0.8), .fade, ease: .inCubic))),
                    .vstack([
                        .text(0, TKStyle(font: .sans(.heavy), size: 7.4, tracking: -0.015, align: .leading, width: 0.55, lines: 2),
                              TKMotion(TKAnim(.rise(.bottom), by: .line, ease: .outExpo, start: 0.2, end: 0.75))),
                        .box(.text(1, TKStyle(font: .sans(.bold), size: 4, align: .leading, casing: .asTyped, fill: .black, shadow: nil,
                                               width: 0.55, lines: 1, floor: true)),
                             fill: .accent, corner: 0.6, pad: 1, padY: 0.5,
                             TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, start: 0.4, end: 0.9))),
                    ], spacing: 0.8, align: .leading),
                ], spacing: 3.4, align: .center),
                .rect(w: .fill, h: 0.3, fill: .text.opacity(0.7),
                      TKMotion(TKAnim(.scaleX(0, .leading), ease: .inOutCubic, start: 0.35, end: 0.85),
                               exit: TKAnim(.scaleX(0, .trailing), ease: .inCubic))),
                .hstack([
                    .text(2, TKStyle(font: .sans(.medium), size: 3.6, tracking: 0.04, align: .leading, width: 0.75, lines: 1, floor: true)),
                    .triangle(w: 1.8, h: 2, point: .trailing, fill: .accent),
                ], spacing: 1.4, align: .center,
                TKMotion(TKAnim(.fade, .move(-2, 0), ease: .outCubic, start: 0.65, end: 1))),
            ], spacing: 2.4, align: .leading, TKMotion(exit: TKAnim(.fade, .move(0, -2), ease: .inCubic)))),
    ]

    // MARK: Köşe imleri (küçük, bütün klip boyunca)

    static let corners: [BrollTitleDesign] = [
        // Sağ üst im: hesap adı, ince ayraç ve logo; sağdan yumuşakça süzülür
        BrollTitleDesign(
            id: "logo.bug-top-right", name: BrollWords("Sağ üst im", "Top-right bug"), category: .logo,
            fields: [.handle("@ornekkanal", "@samplechannel", limit: 24)],
            seconds: 10, enter: 0.9, exit: 0.6, anchor: .trailing, position: CGPoint(x: 0.97, y: 0.92),
            colors: BrollTitleColors(accent: c(1, 1, 1)),
            uppercase: nil, tags: ["logo", "bug", "watermark", "filigran", "corner", "köşe", "im", "handle"], symbol: "square.topthird.inset.filled",
            root: .hstack([
                .text(0, TKStyle(font: .sans(.semibold), size: 3.2, tracking: 0.02, align: .trailing, casing: .asTyped, fill: .text.opacity(0.9),
                                 shadow: .strong, width: 0.4, lines: 1, floor: true),
                      TKMotion(TKAnim(.rise(.trailing), ease: .outExpo, start: 0.35, end: 1))),
                .rect(w: 0.22, h: 4.4, fill: .accent.opacity(0.7), TKMotion(TKAnim(.scaleY(0, .center), ease: .outCubic, start: 0.2, end: 0.7))),
                .image(height: 8.5, maxWidth: 26, shadow: .strong,
                       TKMotion(TKAnim(.fade, .move(3, 0), .blur(1), ease: .outCubic, end: 0.6))),
            ], spacing: 1.6, align: .center)),

        // Sağ alt im: tek renk (beyaz) logo ve altında küçük slogan, alttan maskeyle yükselir
        BrollTitleDesign(
            id: "logo.bug-bottom-right", name: BrollWords("Sağ alt im", "Bottom-right bug"), category: .logo,
            fields: [.label("Özel yapım", "Original", limit: 20)],
            seconds: 10, enter: 0.9, exit: 0.6, anchor: .trailing, position: CGPoint(x: 0.97, y: 0.09),
            colors: BrollTitleColors(text: .white, accent: c(1, 1, 1)),
            uppercase: true, tags: ["logo", "bug", "watermark", "filigran", "corner", "köşe", "im", "mono", "tek renk"], symbol: "square.bottomthird.inset.filled",
            root: .vstack([
                .image(height: 7, maxWidth: 24, tint: .text.opacity(0.85), shadow: .strong,
                       TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, end: 0.7), exit: TKAnim(.rise(.bottom), ease: .inCubic))),
                .text(0, TKStyle(font: .sans(.bold), size: 2.6, tracking: 0.3, align: .trailing, casing: .user, fill: .text.opacity(0.85),
                                 shadow: .strong, width: 0.3, lines: 1, floor: true),
                      TKMotion(TKAnim(.fade, ease: .outCubic, start: 0.45, end: 1), exit: TKAnim(.fade, ease: .inCubic, end: 0.5))),
            ], spacing: 0.9, align: .trailing)),

        // Sol alt çip: yarı saydam koyu hap içinde logo ve kısa ad; hap soldan açılır
        BrollTitleDesign(
            id: "logo.bug-chip", name: BrollWords("Sol alt çip", "Bottom-left chip"), category: .logo,
            fields: [.name("Kuzey Haber", "North Daily", limit: 24)],
            seconds: 10, enter: 0.9, exit: 0.6, anchor: .leading, position: CGPoint(x: 0.03, y: 0.08),
            colors: BrollTitleColors(accent: c(0.4, 0.85, 1), tone: c(0.04, 0.05, 0.07), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["logo", "bug", "watermark", "filigran", "corner", "köşe", "chip", "çip", "glass"], symbol: "capsule.inset.filled",
            root: .layer([
                .pill(w: .fill, h: .fill, fill: .tone.opacity(0.55), stroke: TKStroke(0.12, .white.opacity(0.2)),
                      TKMotion(TKAnim(.scaleX(0.2, .leading), .fade, ease: .outExpo, end: 0.6),
                               exit: TKAnim(.scaleX(0.2, .leading), .fade, ease: .inCubic, start: 0.3))),
                .hstack([
                    .ellipse(w: 1.2, h: 1.2, fill: .accent, TKMotion(TKAnim(.scale(0), ease: .outBack, start: 0.4, end: 0.8))),
                    .image(height: 6, maxWidth: 20, shadow: nil, TKMotion(TKAnim(.fade, .scale(0.6), ease: .outBack, start: 0.2, end: 0.7))),
                    .text(0, TKStyle(font: .sans(.semibold), size: 3.6, align: .leading, shadow: nil, width: 0.35, lines: 1, floor: true),
                          TKMotion(TKAnim(.rise(.leading), ease: .outExpo, start: 0.35, end: 1))),
                ], spacing: 1.4, TKMotion(exit: TKAnim(.fade, ease: .inCubic, end: 0.4))),
            ], pad: 2.2, padY: 1.3, align: .leading)),
    ]

    // MARK: Tek renk, zeminli ve özel girişler

    static let plates: [BrollTitleDesign] = [
        // Tek renk çizgiler: beyaza boyanmış logo, iki yanında ince çizgiler dışa uzanır; ince slogan
        BrollTitleDesign(
            id: "logo.mono-lines", name: BrollWords("Tek renk çizgiler", "Mono lines"), category: .logo,
            fields: [.tagline("Sade ve zamansız", "Simple and timeless")],
            enter: 1.2, exit: 0.6, colors: BrollTitleColors(text: .white, accent: c(1, 1, 1)),
            uppercase: true, tags: ["logo", "mono", "tek renk", "minimal", "sade", "line", "çizgi", "white", "beyaz"], symbol: "minus",
            root: .vstack([
                .hstack([
                    .rect(w: 12, h: 0.22, fill: .accent.opacity(0.85),
                          TKMotion(TKAnim(.scaleX(0, .trailing), ease: .outExpo, start: 0.35, end: 1), exit: TKAnim(.scaleX(0, .trailing), ease: .inCubic))),
                    .image(height: 26, maxWidth: 60, tint: .text, shadow: .strong,
                           TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, end: 0.65), exit: TKAnim(.rise(.top), ease: .inCubic))),
                    .rect(w: 12, h: 0.22, fill: .accent.opacity(0.85),
                          TKMotion(TKAnim(.scaleX(0, .leading), ease: .outExpo, start: 0.35, end: 1), exit: TKAnim(.scaleX(0, .leading), ease: .inCubic))),
                ], spacing: 4, align: .center),
                .text(0, TKStyle(font: .grotesk(.regular), size: 3.8, tracking: 0.45, casing: .user, shadow: .strong, width: 0.7, lines: 1, floor: true),
                      TKMotion(TKAnim(.fade, .move(0, 1), ease: .outCubic, start: 0.5, end: 1), exit: TKAnim(.fade, ease: .inCubic, end: 0.6))),
            ], spacing: 3.2)),

        // Cam kart: yarı saydam, ince kenarlı koyu cam kart bulanıktan netleşip yükselir; logo ve slogan içinde
        BrollTitleDesign(
            id: "logo.glass", name: BrollWords("Cam kart", "Glass card"), category: .logo,
            fields: [.tagline("Şehrin sesi", "Voice of the city", limit: 40)],
            enter: 1.1, exit: 0.55, colors: BrollTitleColors(accent: c(0.7, 0.85, 1)),
            uppercase: false, tags: ["logo", "glass", "cam", "plate", "kart", "busy", "kalabalık", "frosted"], symbol: "rectangle.on.rectangle",
            root: .layer([
                .rect(w: .fill, h: .fill, fill: .black.opacity(0.38), stroke: TKStroke(0.15, .white.opacity(0.35)), corner: 3.5, shadow: .lift),
                .rect(w: .fill, h: .fill, fill: .gradient(.white.opacity(0.16), .white.opacity(0.0), -90), corner: 3.5),
                .vstack([
                    .image(height: 22, maxWidth: 54, shadow: nil,
                           TKMotion(TKAnim(.fade, .scale(0.9), ease: .outCubic, start: 0.3, end: 0.85))),
                    .rect(w: 6, h: 0.3, fill: .accent, TKMotion(TKAnim(.scaleX(0, .center), ease: .outExpo, start: 0.5, end: 1))),
                    .text(0, TKStyle(font: .sans(.medium), size: 3.8, tracking: 0.06, shadow: nil, width: 0.6, lines: 1, floor: true),
                          TKMotion(TKAnim(.fade, .move(0, -1), ease: .outCubic, start: 0.55, end: 1))),
                ], spacing: 2),
            ], pad: 6, padY: 4.5,
            TKMotion(TKAnim(.fade, .move(0, -5), .blur(2.5), ease: .outQuart, end: 0.7),
                     exit: TKAnim(.fade, .move(0, 3), .blur(2), ease: .inCubic)))),

        // Şerit: boydan boya koyu bir şerit soldan açılır, ortada logo ve slogan yükselir (kalabalık görüntüde okunur)
        BrollTitleDesign(
            id: "logo.band", name: BrollWords("Koyu bant", "Dark banner"), category: .logo,
            fields: [.tagline("Her hafta yeni bir tarif", "A new recipe every week")],
            enter: 1.0, exit: 0.5,
            colors: BrollTitleColors(accent: c(1, 0.7, 0.25), tone: c(0.06, 0.06, 0.07), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["logo", "band", "bant", "banner", "şerit", "busy", "kalabalık", "solid"], symbol: "rectangle.center.inset.filled",
            root: .vstack([.layer([
                .rect(w: .fill, h: .fill, fill: .tone.opacity(0.9),
                      TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, end: 0.55), exit: TKAnim(.wipe(.trailing), ease: .inCubic, start: 0.1))),
                .hstack([
                    .image(height: 13, maxWidth: 38, shadow: nil, TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: 0.35, end: 0.85))),
                    .rect(w: 0.25, h: 7, fill: .accent, TKMotion(TKAnim(.scaleY(0, .center), ease: .outCubic, start: 0.45, end: 0.85))),
                    .text(0, TKStyle(font: .sans(.semibold), size: 4.6, align: .leading, shadow: nil, width: 0.55, lines: 2),
                          TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: 0.5, end: 1))),
                ], spacing: 3, TKMotion(exit: TKAnim(.fade, ease: .inCubic, end: 0.35))),
            ], pad: 6, padY: 3.4),
                .rect(w: .fill, h: 0.45, fill: .accent,
                      TKMotion(TKAnim(.scaleX(0, .leading), ease: .outExpo, start: 0.1, end: 0.6), exit: TKAnim(.scaleX(0, .trailing), ease: .inCubic))),
            ], spacing: 0)),

        // Sinema açılışı: logo yavaşça yaklaşarak belirir, italik slogan geniş harf aralığından toplanır, iki yanında çizgiler
        BrollTitleDesign(
            id: "logo.cinema", name: BrollWords("Sinema açılışı", "Cinema intro"), category: .logo,
            fields: [.tagline("Bir yaz hikâyesi", "A summer story", limit: 40)],
            seconds: 5, enter: 1.4, exit: 0.8, colors: BrollTitleColors(accent: c(0.95, 0.85, 0.65)),
            uppercase: false, tags: ["logo", "cinema", "sinema", "intro", "açılış", "film", "serif", "tracking"], symbol: "film",
            root: .vstack([
                .image(height: 34, maxWidth: 80,
                       TKMotion(TKAnim(.fade, .scale(0.9), ease: .outQuart, end: 0.85),
                                exit: TKAnim(.fade, .scale(1.05), ease: .inCubic))),
                .hstack([
                    .rect(w: 7, h: 0.3, fill: .accent, TKMotion(TKAnim(.scaleX(0, .leading), ease: .outExpo, start: 0.55, end: 1))),
                    .text(0, TKStyle(font: .didot(.regular, italic: true), size: 6, tracking: 0.06, fill: .text, shadow: .strong, width: 0.6, lines: 1),
                          TKMotion(TKAnim(.fade, .spread(0.9), by: .char, ease: .outCubic, start: 0.4, end: 1, share: 0.75, order: .center))),
                    .rect(w: 7, h: 0.3, fill: .accent, TKMotion(TKAnim(.scaleX(0, .trailing), ease: .outExpo, start: 0.55, end: 1))),
                ], spacing: 2.6, TKMotion(exit: TKAnim(.fade, ease: .inCubic, end: 0.7))),
            ], spacing: 3.6)),

        // Parazitli kayış: logo eğik ve RGB'si kaymış olarak yandan kayar, yerine oturunca netleşir; slogan kutuda
        BrollTitleDesign(
            id: "logo.glitch-slide", name: BrollWords("Parazitli kayış", "Glitch slide"), category: .logo,
            fields: [.tagline("Sistem çevrimiçi", "System online", limit: 30)],
            enter: 0.9, exit: 0.45, colors: BrollTitleColors(accent: c(0.25, 0.95, 1)),
            uppercase: true, tags: ["logo", "glitch", "parazit", "rgb", "tech", "teknoloji", "slide", "kay"], symbol: "bolt.horizontal",
            root: .vstack([
                .image(height: 30, maxWidth: 70,
                       TKMotion(TKAnim(.move(-18, 0), .skew(28), .glitch(4), .fade, ease: .outExpo, end: 0.7),
                                exit: TKAnim(.move(18, 0), .skew(-28), .glitch(4), .fade, ease: .inExpo))),
                .text(0, TKStyle(font: .monoBold.fixed, size: 3.6, tracking: 0.16, casing: .user, fill: .black, shadow: nil, width: 0.7, lines: 1,
                                 floor: true, lineBox: TKBox(fill: .accent, padX: 0.5, padY: 0.25)),
                      TKMotion(TKAnim(.glitch(2), .wipe(.leading), ease: .outExpo, start: 0.45, end: 0.95),
                               exit: TKAnim(.glitch(2), .fade, ease: .inCubic, end: 0.6))),
            ], spacing: 3)),

        // Yandan silme: logo soldan açılır, önünde vurgu çizgisi koşar; slogan aynı yönde gelir, çıkışta sağa silinir
        BrollTitleDesign(
            id: "logo.side-wipe", name: BrollWords("Yandan silme", "Side wipe"), category: .logo,
            fields: [.tagline("Hızlı, temiz, net", "Fast, clean, clear", limit: 40)],
            enter: 1.0, exit: 0.55, colors: BrollTitleColors(accent: c(0.6, 1, 0.35)),
            uppercase: false, tags: ["logo", "wipe", "sil", "side", "yan", "mask", "maske", "clean"], symbol: "arrow.right.to.line",
            root: .vstack([
                .image(height: 30, maxWidth: 70,
                       TKMotion(TKAnim(.wipe(.leading), ease: .inOutCubic, start: 0.1, end: 0.75), exit: TKAnim(.wipe(.trailing), ease: .inCubic))),
                .rect(w: .fill, h: 0.45, fill: .accent,
                      TKMotion(TKAnim(.scaleX(0, .leading), ease: .inOutCubic, end: 0.65), exit: TKAnim(.scaleX(0, .trailing), ease: .inCubic, end: 0.8))),
                .text(0, TKStyle(font: .grotesk(.bold), size: 4.2, tracking: 0.01, width: 0.7, lines: 1, floor: true),
                      TKMotion(TKAnim(.wipe(.leading), ease: .outCubic, start: 0.45, end: 1), exit: TKAnim(.wipe(.trailing), ease: .inCubic, end: 0.7))),
            ], spacing: 2.2)),

        // Dikey kart: koyu, uzun kart alttan büyür; içinde büyük logo, ad ve slogan sırayla (dikey video için)
        BrollTitleDesign(
            id: "logo.tall-card", name: BrollWords("Dikey kart", "Tall card"), category: .logo,
            fields: [.name("Gece Pazarı", "Night Market", limit: 30), .tagline("Cumartesi 20.00", "Saturday 8 pm", limit: 30)],
            seconds: 4.5, enter: 1.2, exit: 0.55,
            colors: BrollTitleColors(accent: c(1, 0.5, 0.55), tone: c(0.08, 0.06, 0.1), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["logo", "vertical", "dikey", "story", "hikâye", "card", "kart", "reels"], symbol: "rectangle.portrait",
            root: .layer([
                .rect(w: .fill, h: .fill, fill: .gradient(.tone.opacity(0.95), .mix(.tone, .accent, 0.35).opacity(0.95), 90), corner: 4, shadow: .lift,
                      TKMotion(TKAnim(.scaleY(0, .bottom), ease: .outExpo, end: 0.55), exit: TKAnim(.scaleY(0, .bottom), ease: .inCubic, start: 0.1))),
                .rect(w: 1, h: 52, fill: nil),
                .vstack([
                    .image(height: 26, maxWidth: 40, shadow: nil),
                    .gap(1),
                    .text(0, TKStyle(font: .sans(.heavy), size: 6.4, tracking: -0.01, shadow: nil, width: 0.4, lines: 2)),
                    .text(1, TKStyle(font: .sans(.semibold), size: 3.4, tracking: 0.18, casing: .upper, fill: .accent, shadow: nil, width: 0.4, lines: 1, floor: true)),
                ], spacing: 1.6,
                TKMotion(TKAnim(.fade, .move(0, -3), by: .line, ease: .outExpo, start: 0.3, end: 1, share: 0.5),
                         exit: TKAnim(.fade, ease: .inCubic, end: 0.3))),
            ], pad: 5)),

        // Terminal: logo yanında ad harf harf yazılır, sonunda imleç yanıp söner
        BrollTitleDesign(
            id: "logo.typewriter", name: BrollWords("Daktilo imleci", "Typed cursor"), category: .logo,
            fields: [.name("kod_atölyesi", "code_workshop", limit: 22)],
            enter: 1.3, exit: 0.5, colors: BrollTitleColors(accent: c(0.35, 1, 0.55)),
            uppercase: false, tags: ["logo", "type", "daktilo", "terminal", "code", "kod", "cursor", "imleç"], symbol: "terminal",
            root: .hstack([
                .image(height: 20, maxWidth: 40,
                       TKMotion(TKAnim(.fade, .scale(0.8), ease: .outBack, end: 0.35), exit: TKAnim(.fade, ease: .inCubic))),
                .hstack([
                    .fixed(BrollWords(">"), TKStyle(font: .monoBold.fixed, size: 6.6, fill: .accent, shadow: .strong, lines: 1),
                           TKMotion(TKAnim(.appear, start: 0.3, end: 0.32))),
                    .text(0, TKStyle(font: .monoBold.fixed, size: 6.6, align: .leading, casing: .asTyped, shadow: .strong, width: 0.5, lines: 1),
                          TKMotion(TKAnim(.appear, by: .char, ease: .linear, start: 0.35, end: 0.95, share: 0.05))),
                    .rect(w: 0.7, h: 6.6, fill: .accent, TKMotion(TKAnim(.appear, start: 0.3, end: 0.32), loop: [.blink(0.9)])),
                ], spacing: 1.2, TKMotion(exit: TKAnim(.fade, ease: .inCubic, end: 0.6))),
            ], spacing: 3.4)),
    ]
}
