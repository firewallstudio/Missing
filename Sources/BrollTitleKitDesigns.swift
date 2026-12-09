import Foundation
import CoreGraphics

// MARK: - Kitin kendi tasarımları (her kategoriden 6)
//
// Kitin örnekleri ve ilk modern tasarımlar. Paket ajanları kendi dosyalarına (BrollTitlePack*.swift) yazar.

enum BrollTitleKitDesigns {
    static let all: [BrollTitleDesign] = typography + lowerThirds + logos

    // MARK: Yazı

    static let typography: [BrollTitleDesign] = [
        // Yükselen blok: dar, ağır büyük harfler satır satır görünmez bir çizginin arkasından yükselir
        BrollTitleDesign(
            id: "type.rise-slab", name: BrollWords("Yükselen blok", "Rising slab"), category: .typography,
            fields: [.title("Işığın peşinde", "Chasing the light"), .subtitle("Bir kısa film", "A short film")],
            enter: 1.1, exit: 0.55, colors: BrollTitleColors(accent: BrollRGBA(r: 1, g: 0.42, b: 0.2)),
            uppercase: true, tags: ["mask", "maske", "condensed"], symbol: "textformat.size.larger",
            root: .vstack([
                .rect(w: 7, h: 0.7, fill: .accent, TKMotion(TKAnim(.scaleX(0, .center), ease: .outExpo, end: 0.5),
                                                           exit: TKAnim(.scaleX(0, .center), ease: .inCubic))),
                .gap(0.6),
                .text(0, TKStyle(font: .condensed(.heavy), size: 15, tracking: -0.01, leading: 0.95, width: 0.9, lines: 3),
                      TKMotion(TKAnim(.rise(.bottom), by: .line, ease: .outExpo, start: 0.1, end: 0.85, share: 0.7),
                               exit: TKAnim(.rise(.top), by: .line, ease: .inCubic, share: 0.75))),
                .text(1, TKStyle(font: .sans(.medium), size: 3.6, tracking: 0.32, casing: .upper, floor: true),
                      TKMotion(TKAnim(.fade, .spread(0.5), by: .char, ease: .outCubic, start: 0.45, end: 1, share: 0.6, order: .center))),
            ], spacing: 1.2)),

        // Karışık ağırlık: ince ve siyah iki satır, kelimeler bulanıktan netleşir
        BrollTitleDesign(
            id: "type.weight-mix", name: BrollWords("İnce ve kalın", "Thin and bold"), category: .typography,
            fields: [.title("Her şey", "Everything", limit: 30), .subtitle("değişir", "changes", limit: 30)],
            enter: 1.0, colors: BrollTitleColors(accent: BrollRGBA(r: 0.45, g: 0.8, b: 1)),
            uppercase: false, tags: ["mixed", "blur", "bulanık"], symbol: "bold.italic.underline",
            root: .vstack([
                .text(0, TKStyle(font: .sans(.light), size: 11, tracking: -0.02, leading: 1, shadow: .strong, width: 0.9),
                      TKMotion(TKAnim(.fade, .blur(2.2), .scale(1.12), by: .word, ease: .outCubic, end: 0.7, share: 0.7))),
                .text(1, TKStyle(font: .sans(.black), size: 13.5, tracking: -0.035, leading: 1, width: 0.9, accentWords: .last),
                      TKMotion(TKAnim(.fade, .blur(2.2), .scale(1.12), by: .word, ease: .outCubic, start: 0.25, end: 1, share: 0.7),
                               exit: TKAnim(.fade, .blur(1.5), ease: .inCubic))),
            ], spacing: -1.2)),

        // Kontur yankısı: ortada dolu kelime, üstünde ve altında içi boş kopyaları karşı yönlerden kayar
        BrollTitleDesign(
            id: "type.outline-echo", name: BrollWords("Kontur yankısı", "Outline echo"), category: .typography,
            fields: [.title("Ritim", "Rhythm", limit: 18)],
            enter: 1.0, colors: BrollTitleColors(text: .white, accent: BrollRGBA(r: 1, g: 0.85, b: 0.2)),
            uppercase: true, tags: ["stroke", "kontur", "outline"], symbol: "character.textbox",
            root: .vstack([
                .text(0, TKStyle(font: .narrow(.black), size: 12, tracking: 0.02, leading: 1, fill: nil,
                                 stroke: TKStroke(0.018, .text.opacity(0.75)), shadow: nil, width: 0.9, lines: 1),
                      TKMotion(TKAnim(.move(-30, 0), .fade, ease: .outExpo, start: 0.15, end: 0.9),
                               exit: TKAnim(.move(20, 0), .fade, ease: .inCubic))),
                .text(0, TKStyle(font: .narrow(.black), size: 12, tracking: 0.02, leading: 1, width: 0.9, lines: 1),
                      TKMotion(TKAnim(.scale(0.6), .fade, ease: .outBackStrong, end: 0.6),
                               exit: TKAnim(.scale(1.15), .fade, ease: .inCubic))),
                .text(0, TKStyle(font: .narrow(.black), size: 12, tracking: 0.02, leading: 1, fill: nil,
                                 stroke: TKStroke(0.018, .accent), shadow: nil, width: 0.9, lines: 1),
                      TKMotion(TKAnim(.move(30, 0), .fade, ease: .outExpo, start: 0.15, end: 0.9),
                               exit: TKAnim(.move(-20, 0), .fade, ease: .inCubic))),
            ], spacing: -1.2)),

        // Degrade vuruş: iki tonlu dolgu, harfler sırayla büyüyerek yerine oturur
        BrollTitleDesign(
            id: "type.gradient-pop", name: BrollWords("Degrade vuruş", "Gradient pop"), category: .typography,
            fields: [.label("Şimdi", "Now", limit: 18), .title("Yaz geliyor", "Summer is coming")],
            enter: 1.1, colors: BrollTitleColors(text: BrollRGBA(r: 1, g: 0.86, b: 0.35), accent: BrollRGBA(r: 1, g: 0.3, b: 0.55),
                                                  slots: [.text, .accent]),
            uppercase: false, tags: ["gradient", "degrade", "duotone", "bounce"], symbol: "paintpalette",
            root: .vstack([
                .box(.text(0, TKStyle(font: .sans(.bold), size: 2.8, tracking: 0.18, casing: .upper, fill: .white, shadow: nil, floor: true)),
                     fill: .accent, corner: 99, pad: 1.6, padY: 0.7,
                     boxMotion: TKMotion(TKAnim(.scale(0), ease: .outBackStrong, end: 0.4)),
                     TKMotion(TKAnim(.fade, end: 0.3))),
                .text(1, TKStyle(font: .sans(.black), size: 13, tracking: -0.03, leading: 0.98,
                                 fill: .gradient(.text, .accent, -90), shadow: .soft, width: 0.9),
                      TKMotion(TKAnim(.scale(0.2), .fade, .move(0, -3), by: .char, ease: .outBackStrong, start: 0.15, end: 1, share: 0.35),
                               exit: TKAnim(.scale(0.6), .fade, by: .char, ease: .inCubic, share: 0.5, order: .reverse))),
            ], spacing: 1.6)),

        // Kutularda satırlar: her satır kendi koyu kutusunda, kutular soldan açılır, son kelime vurgulu
        BrollTitleDesign(
            id: "type.boxed-lines", name: BrollWords("Kutulu satırlar", "Boxed lines"), category: .typography,
            fields: [.text("Asıl hikâye şimdi başlıyor", "The real story starts now", limit: 90)],
            enter: 1.0, colors: BrollTitleColors(text: .white, accent: BrollRGBA(r: 0.35, g: 1, b: 0.6), tone: BrollRGBA(r: 0.06, g: 0.06, b: 0.08),
                                                  slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["box", "kutu", "social", "caption"], symbol: "text.alignleft",
            root: .text(0, TKStyle(font: .sans(.heavy), size: 7.4, tracking: -0.01, leading: 1.32, align: .leading, shadow: nil,
                                   width: 0.7, lines: 4, accentWords: .last,
                                   lineBox: TKBox(fill: .tone, padX: 0.3, padY: 0.2, corner: 0.08, shadow: .lift)),
                        TKMotion(TKAnim(.wipe(.leading), by: .line, ease: .outExpo, end: 0.9, share: 0.65),
                                 exit: TKAnim(.wipe(.trailing), by: .line, ease: .inCubic, share: 0.8)))),

        // Serif açılış: harfler geniş aralıktan bulanık toplanır, ortadan ince bir çizgi açılır
        BrollTitleDesign(
            id: "type.serif-track", name: BrollWords("Serif açılış", "Serif tracking"), category: .typography,
            fields: [.title("Sessiz kıyı", "Quiet shore"), .subtitle("Bölüm bir", "Chapter one")],
            enter: 1.4, exit: 0.6, colors: BrollTitleColors(text: BrollRGBA(r: 1, g: 0.97, b: 0.92), accent: BrollRGBA(r: 0.88, g: 0.74, b: 0.5)),
            uppercase: false, tags: ["serif", "elegant", "zarif", "tracking", "cinematic"], symbol: "textformat.alt",
            root: .vstack([
                .text(0, TKStyle(font: .didot(), size: 12, tracking: 0.06, shadow: .strong, width: 0.86),
                      TKMotion(TKAnim(.fade, .blur(1.2), .spread(0.5), by: .char, ease: .outQuart, end: 0.95, share: 0.85, order: .center),
                               exit: TKAnim(.fade, .blur(1.2), ease: .inCubic))),
                .rect(w: 16, h: 0.22, fill: .accent, TKMotion(TKAnim(.scaleX(0, .center), ease: .inOutCubic, start: 0.35, end: 0.95))),
                .text(1, TKStyle(font: .futura(.medium), size: 3.2, tracking: 0.45, casing: .upper, floor: true),
                      TKMotion(TKAnim(.fade, .move(0, -1.2), ease: .outCubic, start: 0.55, end: 1))),
            ], spacing: 1.8)),
    ]

    // MARK: Alt bant

    static let lowerThirds: [BrollTitleDesign] = [
        // Çubuk ve maske: vurgu çubuğu büyür, ad çizginin arkasından yükselir, görev silinerek açılır
        BrollTitleDesign(
            id: "lower.bar-rise", name: BrollWords("Çubuk ve yükseliş", "Bar rise"), category: .lowerThird,
            fields: [.name("Deniz Aydın", "Robin Hale"), .role("Ses tasarımcısı", "Sound designer")],
            enter: 0.9, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(accent: BrollRGBA(r: 1, g: 0.75, b: 0.15)),
            uppercase: false, tags: ["bar", "çubuk", "name"], symbol: "rectangle.bottomthird.inset.filled",
            root: .hstack([
                .rect(w: 0.7, h: .fill, fill: .accent, TKMotion(TKAnim(.scaleY(0, .bottom), ease: .outExpo, end: 0.45),
                                                               exit: TKAnim(.scaleY(0, .top), ease: .inCubic, start: 0.3))),
                .vstack([
                    .text(0, TKStyle(font: .sans(.bold), size: 7, tracking: -0.01, align: .leading, width: 0.55),
                          TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: 0.2, end: 0.8),
                                   exit: TKAnim(.rise(.bottom), ease: .inCubic, end: 0.7))),
                    .text(1, TKStyle(font: .sans(.medium), size: 3.4, tracking: 0.16, align: .leading, casing: .upper, width: 0.55, floor: true),
                          TKMotion(TKAnim(.wipe(.leading), ease: .outCubic, start: 0.45, end: 1),
                                   exit: TKAnim(.fade, ease: .inCubic, end: 0.5))),
                ], spacing: 1.2, align: .leading),
            ], spacing: 2.2, align: .center)),

        // Cam hap: yarı saydam koyu hap soldan açılır, isteğe bağlı yuvarlak avatar, ad ve görev
        BrollTitleDesign(
            id: "lower.glass-pill", name: BrollWords("Cam hap", "Glass pill"), category: .lowerThird,
            fields: [.name("Selin Uçar", "Maya Brooks"), .role("Yönetmen", "Director")],
            enter: 0.9, anchor: .leading, position: CGPoint(x: 0.07, y: 0.18),
            colors: BrollTitleColors(accent: BrollRGBA(r: 0.4, g: 0.85, b: 1), tone: BrollRGBA(r: 0.05, g: 0.06, b: 0.08), slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["pill", "hap", "avatar", "glass"], symbol: "capsule",
            root: .layer([
                .pill(w: .fill, h: .fill, fill: .tone.opacity(0.78), stroke: TKStroke(0.12, .white.opacity(0.18)), shadow: .lift,
                      TKMotion(TKAnim(.scaleX(0.08, .leading), .fade, ease: .outExpo, end: 0.6),
                               exit: TKAnim(.scaleX(0.08, .leading), .fade, ease: .inCubic, start: 0.25))),
                .hstack([
                    .image(height: 9.5, circle: true, stroke: TKStroke(0.3, .accent), shadow: nil, optional: true,
                           TKMotion(TKAnim(.scale(0), ease: .outBack, start: 0.3, end: 0.8))),
                    .vstack([
                        .text(0, TKStyle(font: .sans(.semibold), size: 6.2, align: .leading, shadow: nil, width: 0.5, lines: 1),
                              TKMotion(TKAnim(.fade, .move(-2, 0), ease: .outCubic, start: 0.35, end: 0.85))),
                        .text(1, TKStyle(font: .sans(.medium), size: 3.5, tracking: 0.06, align: .leading, fill: .accent,
                                         shadow: nil, width: 0.5, lines: 1, floor: true),
                              TKMotion(TKAnim(.fade, .move(-2, 0), ease: .outCubic, start: 0.5, end: 1))),
                    ], spacing: 0.5, align: .leading),
                ], spacing: 1.6, align: .center),
            ], pad: 2.4, padY: 1.4, align: .leading,
            TKMotion(exit: TKAnim(.fade, ease: .inCubic, end: 0.4)))),

        // Sekmeler: ad beyaz kutuda, görev altında vurgu sekmesinde; ikisi eğik kayarak gelir
        BrollTitleDesign(
            id: "lower.tabs", name: BrollWords("Sekmeler", "Tabs"), category: .lowerThird,
            fields: [.name("Ece Tunalı", "Jordan Pike"), .role("Muhabir", "Reporter")],
            enter: 0.85, anchor: .leading, position: CGPoint(x: 0.07, y: 0.2),
            colors: BrollTitleColors(text: BrollRGBA(r: 0.08, g: 0.08, b: 0.1), accent: BrollRGBA(r: 0.95, g: 0.2, b: 0.25),
                                     tone: .white, slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["tab", "sekme", "news", "haber", "box"], symbol: "rectangle.split.1x2",
            root: .vstack([
                .box(.text(0, TKStyle(font: .grotesk(.bold), size: 6.6, tracking: -0.01, align: .leading, shadow: nil, width: 0.55, lines: 1)),
                     fill: .tone, pad: 2, padY: 1.1, shadow: .lift,
                     TKMotion(TKAnim(.wipe(.leading), .skew(-14), ease: .outExpo, end: 0.65),
                              exit: TKAnim(.wipe(.leading), ease: .inCubic, start: 0.3))),
                .box(.text(1, TKStyle(font: .grotesk(.bold), size: 3.4, tracking: 0.12, align: .leading, casing: .upper,
                                      fill: .white, shadow: nil, width: 0.55, lines: 1, floor: true)),
                     fill: .accent, pad: 1.6, padY: 0.75,
                     TKMotion(TKAnim(.wipe(.leading), .move(-3, 0), ease: .outExpo, start: 0.3, end: 1),
                              exit: TKAnim(.wipe(.leading), ease: .inCubic, end: 0.7))),
            ], spacing: 0, align: .leading)),

        // Köşe parantezleri: ad ve görevi saran köşeler dışarıdan yerine oturur, yazı bulanıktan netleşir
        BrollTitleDesign(
            id: "lower.brackets", name: BrollWords("Köşeli", "Brackets"), category: .lowerThird,
            fields: [.name("Kaan Yıldız", "Alex Moreno"), .role("Dağcı", "Climber")],
            enter: 1.0, position: CGPoint(x: 0.5, y: 0.17),
            colors: BrollTitleColors(accent: BrollRGBA(r: 0.3, g: 1, b: 0.75)),
            uppercase: true, tags: ["corner", "köşe", "frame", "center"], symbol: "viewfinder",
            root: .layer([
                .brackets(arm: 2.2, weight: 0.35, ink: .accent,
                          TKMotion(TKAnim(.scale(1.35), .fade, ease: .outExpo, end: 0.6), exit: TKAnim(.scale(1.2), .fade, ease: .inCubic))),
                .vstack([
                    .text(0, TKStyle(font: .futura(.bold), size: 6.2, tracking: 0.08, width: 0.6, lines: 1),
                          TKMotion(TKAnim(.fade, .blur(1.4), .spread(0.25), by: .char, ease: .outCubic, start: 0.2, end: 0.9, share: 0.7, order: .center))),
                    .text(1, TKStyle(font: .futura(.medium), size: 3.3, tracking: 0.3, casing: .upper, fill: .accent, width: 0.6, lines: 1, floor: true),
                          TKMotion(TKAnim(.fade, ease: .outCubic, start: 0.55, end: 1))),
                ], spacing: 0.9),
            ], pad: 3, padY: 1.8)),

        // Sağda alt çizgi: sağa yaslı ad, altında soldan sağa çizilen çizgi ve görev
        BrollTitleDesign(
            id: "lower.underline-right", name: BrollWords("Sağda alt çizgi", "Right underline"), category: .lowerThird,
            fields: [.name("Nil Karaca", "Sam Ortiz"), .role("Fotoğrafçı", "Photographer")],
            enter: 0.95, anchor: .trailing, position: CGPoint(x: 0.93, y: 0.2),
            colors: BrollTitleColors(accent: BrollRGBA(r: 1, g: 0.45, b: 0.3)),
            uppercase: false, tags: ["right", "sağ", "underline", "çizgi"], symbol: "text.alignright",
            root: .vstack([
                .text(0, TKStyle(font: .sans(.semibold), size: 7, tracking: -0.01, align: .trailing, width: 0.5),
                      TKMotion(TKAnim(.fade, .move(3, 0), by: .word, ease: .outExpo, end: 0.7, share: 0.75, order: .reverse))),
                .rect(w: .fill, h: 0.32, fill: .accent, TKMotion(TKAnim(.scaleX(0, .trailing), ease: .inOutCubic, start: 0.2, end: 0.8),
                                                                exit: TKAnim(.scaleX(0, .leading), ease: .inCubic))),
                .text(1, TKStyle(font: .sans(.medium), size: 3.5, tracking: 0.1, align: .trailing, width: 0.5, floor: true),
                      TKMotion(TKAnim(.rise(.top), ease: .outCubic, start: 0.5, end: 1))),
            ], spacing: 0.9, align: .trailing)),

        // Canlı şerit: vurgu etiketi (nabız atan nokta), koyu başlık kutusu; ikisi soldan sırayla açılır
        BrollTitleDesign(
            id: "lower.live-band", name: BrollWords("Canlı şerit", "Live band"), category: .lowerThird,
            fields: [.label("Canlı", "Live", limit: 14), .title("Kıyıda büyük temizlik başladı", "Big beach clean-up starts today", limit: 60)],
            enter: 0.9, anchor: .leading, position: CGPoint(x: 0.07, y: 0.14),
            colors: BrollTitleColors(text: .white, accent: BrollRGBA(r: 0.92, g: 0.16, b: 0.2), tone: BrollRGBA(r: 0.06, g: 0.07, b: 0.1),
                                     slots: [.text, .accent, .tone]),
            uppercase: false, tags: ["live", "canlı", "news", "haber", "band"], symbol: "dot.radiowaves.left.and.right",
            root: .hstack([
                .box(.hstack([
                        .ellipse(w: 1.5, h: 1.5, fill: .white, TKMotion(loop: [.pulse(0.25, 1)])),
                        .text(0, TKStyle(font: .grotesk(.bold), size: 4.2, tracking: 0.12, casing: .upper, fill: .white, shadow: nil, lines: 1, floor: true)),
                     ], spacing: 0.9),
                     fill: .accent, pad: 1.6, padY: 1.2,
                     TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, end: 0.5), exit: TKAnim(.wipe(.leading), ease: .inCubic, start: 0.4))),
                .box(.text(1, TKStyle(font: .grotesk(.medium), size: 5, align: .leading, shadow: nil, width: 0.62, lines: 1)),
                     fill: .tone.opacity(0.9), pad: 2, padY: 1.2,
                     TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, start: 0.3, end: 0.95), exit: TKAnim(.wipe(.leading), ease: .inCubic, end: 0.7))),
            ], spacing: 0, align: .center)),
    ]

    // MARK: Logo

    static let logos: [BrollTitleDesign] = [
        // Parıltı: logo bulanıktan büyüyerek netleşir, üstünden ışık geçer, slogan altında belirir
        BrollTitleDesign(
            id: "logo.shine", name: BrollWords("Parıltı", "Shine"), category: .logo,
            fields: [.tagline("Her gün biraz daha iyi", "A little better every day")],
            seconds: 4, enter: 1.2, exit: 0.6, uppercase: false, tags: ["logo", "shine", "parıltı", "glow"], symbol: "sparkles",
            root: .vstack([
                .image(height: 24, maxWidth: 60, shadow: .soft,
                       TKMotion(TKAnim(.fade, .scale(0.82), .blur(2.5), ease: .outQuart, end: 0.85),
                                exit: TKAnim(.scale(1.08), .fade, ease: .inCubic), loop: [.shine(2.6, 6)])),
                .text(0, TKStyle(font: .sans(.medium), size: 3.9, tracking: 0.08, width: 0.7, floor: true),
                      TKMotion(TKAnim(.fade, .move(0, -1.5), ease: .outCubic, start: 0.55, end: 1))),
            ], spacing: 3)),

        // Maskeli yükseliş: logo bir çizginin arkasından yükselir, çizgi ortadan açılır, slogan harf harf yayılır
        BrollTitleDesign(
            id: "logo.rise-line", name: BrollWords("Çizgiden yükseliş", "Line rise"), category: .logo,
            fields: [.tagline("Yolculuk burada başlar", "The journey starts here")],
            enter: 1.2, colors: BrollTitleColors(accent: BrollRGBA(r: 1, g: 0.6, b: 0.25)),
            uppercase: true, tags: ["logo", "mask", "line", "çizgi"], symbol: "arrow.up.to.line",
            root: .vstack([
                .image(height: 22, maxWidth: 56, shadow: .soft,
                       TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: 0.15, end: 0.8), exit: TKAnim(.rise(.bottom), ease: .inCubic))),
                .rect(w: 30, h: 0.3, fill: .accent, TKMotion(TKAnim(.scaleX(0, .center), ease: .inOutCubic, end: 0.45),
                                                           exit: TKAnim(.scaleX(0, .center), ease: .inCubic, start: 0.3))),
                .text(0, TKStyle(font: .futura(.medium), size: 3.4, tracking: 0.4, casing: .user, width: 0.7, floor: true),
                      TKMotion(TKAnim(.fade, .spread(0.6), by: .char, ease: .outCubic, start: 0.5, end: 1, share: 0.8, order: .center))),
            ], spacing: 2)),

        // Dönerek giriş: logo dönüp aşarak yerine oturur, çevresinde ince bir halka açılır
        BrollTitleDesign(
            id: "logo.spin-ring", name: BrollWords("Halka", "Ring spin"), category: .logo,
            fields: [.tagline("Yeni bir başlangıç", "A fresh start")],
            enter: 1.1, colors: BrollTitleColors(accent: BrollRGBA(r: 0.45, g: 0.75, b: 1)),
            uppercase: false, tags: ["logo", "rotate", "dön", "ring", "halka"], symbol: "arrow.triangle.2.circlepath",
            root: .vstack([
                .layer([
                    .ellipse(w: .fill, h: .fill, fill: nil, stroke: TKStroke(0.35, .accent),
                             TKMotion(TKAnim(.scale(0.3), .fade, ease: .outExpo, end: 0.7), exit: TKAnim(.scale(1.3), .fade, ease: .inCubic))),
                    .image(height: 18, maxWidth: 18, corner: 2, shadow: .soft,
                           TKMotion(TKAnim(.rotate(-120), .scale(0.3), .fade, ease: .outBack, start: 0.1, end: 0.8),
                                    exit: TKAnim(.rotate(60), .scale(0.5), .fade, ease: .inCubic))),
                ], pad: 5),
                .text(0, TKStyle(font: .sans(.semibold), size: 4, tracking: 0.04, width: 0.7, floor: true),
                      TKMotion(TKAnim(.fade, .move(0, -2), ease: .outCubic, start: 0.6, end: 1))),
            ], spacing: 2)),

        // Parazit: logo RGB kaymasıyla titreyerek gelir, ara sıra yeniden bozulur; teknik slogan
        BrollTitleDesign(
            id: "logo.glitch", name: BrollWords("Sinyal", "Signal glitch"), category: .logo,
            fields: [.tagline("Yayın başlıyor", "Going live")],
            seconds: 4, enter: 0.9, colors: BrollTitleColors(accent: BrollRGBA(r: 0.3, g: 1, b: 0.6)),
            uppercase: true, tags: ["logo", "glitch", "parazit", "rgb", "tech"], symbol: "waveform.path",
            root: .vstack([
                .image(height: 22, maxWidth: 56, shadow: .soft,
                       TKMotion(TKAnim(.glitch(2.5), .fade, .scaleX(1.25, .center), ease: .outExpo, end: 0.8),
                                exit: TKAnim(.glitch(2.5), .fade, ease: .inCubic), loop: [.glitch(1.2, 1.7)])),
                .text(0, TKStyle(font: .monoBold, size: 3.4, tracking: 0.25, casing: .user, fill: .text, width: 0.7, floor: true),
                      TKMotion(TKAnim(.appear, by: .char, ease: .linear, start: 0.5, end: 1, share: 0.05))),
            ], spacing: 2.4)),

        // Silme: vurgu rengi bir şerit logonun üstünden geçer, ardından logo ve slogan açılır
        BrollTitleDesign(
            id: "logo.swipe", name: BrollWords("Şerit silme", "Color swipe"), category: .logo,
            fields: [.tagline("Birlikte daha güçlü", "Stronger together")],
            enter: 1.2, colors: BrollTitleColors(accent: BrollRGBA(r: 1, g: 0.8, b: 0.15)),
            uppercase: false, tags: ["logo", "wipe", "sil", "swipe"], symbol: "rectangle.righthalf.inset.filled.arrow.right",
            root: .vstack([
                .layer([
                    .image(height: 22, maxWidth: 56, shadow: .soft,
                           TKMotion(TKAnim(.fade, ease: .linear, start: 0.37, end: 0.39), exit: TKAnim(.wipe(.trailing), ease: .inCubic))),
                    .rect(w: .fill, h: .fill, fill: .accent,
                          TKMotion(TKAnim(.wipe(.leading), ease: .outExpo, end: 0.38),
                                   then: TKAnim(.wipe(.trailing), ease: .inOutCubic, start: 0.38, end: 0.78))),
                ]),
                .text(0, TKStyle(font: .sans(.bold), size: 3.8, tracking: 0.02, width: 0.7, floor: true),
                      TKMotion(TKAnim(.rise(.top), ease: .outExpo, start: 0.6, end: 1))),
            ], spacing: 2.4)),

        // Yan yana: solda logo, ince dikey ayraç, sağda ad ve slogan; parçalar sırayla kayar
        BrollTitleDesign(
            id: "logo.lockup", name: BrollWords("Yan yana", "Lockup"), category: .logo,
            fields: [.title("Kuzey Atölye", "North Studio", limit: 30), .tagline("Elle yapılmış", "Made by hand")],
            enter: 1.1, colors: BrollTitleColors(accent: BrollRGBA(r: 1, g: 1, b: 1)),
            uppercase: false, tags: ["logo", "lockup", "brand", "marka"], symbol: "rectangle.split.2x1",
            root: .hstack([
                .image(height: 14, maxWidth: 30, shadow: .soft,
                       TKMotion(TKAnim(.fade, .scale(0.7), ease: .outBack, end: 0.6))),
                .rect(w: 0.25, h: .fill, fill: .accent.opacity(0.85),
                      TKMotion(TKAnim(.scaleY(0, .center), ease: .inOutCubic, start: 0.25, end: 0.7))),
                .vstack([
                    .text(0, TKStyle(font: .sans(.bold), size: 6.4, tracking: -0.01, align: .leading, width: 0.5, lines: 1),
                          TKMotion(TKAnim(.rise(.bottom), ease: .outExpo, start: 0.4, end: 0.9))),
                    .text(1, TKStyle(font: .sans(.medium), size: 3.3, tracking: 0.14, align: .leading, casing: .upper,
                                     fill: .text.opacity(0.8), width: 0.5, lines: 1, floor: true),
                          TKMotion(TKAnim(.rise(.top), ease: .outExpo, start: 0.55, end: 1))),
                ], spacing: 0.8, align: .leading),
            ], spacing: 2.6, align: .center)),
    ]
}
