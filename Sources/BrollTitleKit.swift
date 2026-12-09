import Foundation
import CoreGraphics

// MARK: - B-roll başlık kiti: tasarım veri olarak
//
// Bir tasarım (BrollTitleDesign) bir değerdir: kimlik, ad, kategori, kullanıcının düzenleyeceği alanlar, süre ve bir
// katman ağacı (TKNode). Ağaçtaki her düğümün isteğe bağlı bir hareketi (TKMotion: giriş, çıkış, döngü) vardır.
// Çizim BrollTitleKitRender.swift'te; tasarım yazarı oraya bakmadan bu dosyadaki türlerle ve TITLEKIT.md ile çalışır.
//
// Birimler: 1 birim = tuvalin kısa kenarının %1'i (1080p'de 10,8 piksel), kullanıcının "Boyut" çarpanıyla. Yazı
// boyutu da birimdir (büyük harf yüksekliği aşağı yukarı 0,7 × boyut). Harf aralığı ve yazı konturu em'dir.
// Koordinatlar: y yukarı. Bütün tasarım güvenli alana (kenarlardan kısa kenarın %3'ü) sığmazsa orantılı küçülür.

/// İki dilde metin (Türkçe, İngilizce); Missing'in diline göre biri seçilir
struct BrollWords: Equatable, Hashable {
    let tr: String
    let en: String
    init(_ tr: String, _ en: String) { self.tr = tr; self.en = en }
    /// İki dilde aynı (özel ad, sayı)
    init(_ both: String) { tr = both; en = both }
    var current: String { AppLanguage.active == .tr ? tr : en }
}

/// Denetçide gösterilecek renkler
enum BrollTitleColorSlot: String, CaseIterable, Hashable {
    /// Yazı rengi: `TKInk.text`
    case text
    /// Vurgu rengi: `TKInk.accent`
    case accent
    /// Zemin rengi (kutu, şerit): `TKInk.tone`
    case tone

    var label: String {
        switch self {
        case .text: return L("Yazı rengi")
        case .accent: return L("Vurgu rengi")
        case .tone: return L("Zemin rengi")
        }
    }
}

/// Tasarımın varsayılan renkleri ve denetçide hangilerinin değiştirilebildiği
struct BrollTitleColors {
    var text: BrollRGBA
    var accent: BrollRGBA
    var tone: BrollRGBA
    var slots: [BrollTitleColorSlot]

    init(text: BrollRGBA = .white, accent: BrollRGBA = BrollRGBA(r: 1, g: 0.33, b: 0.25),
         tone: BrollRGBA = BrollRGBA(r: 0.08, g: 0.08, b: 0.10), slots: [BrollTitleColorSlot] = [.text, .accent]) {
        self.text = text; self.accent = accent; self.tone = tone; self.slots = slots
    }
}

/// Kullanıcının düzenleyeceği bir metin alanı: denetçideki adı, iki dilde örnek metni, harf sınırı
struct BrollTitleField {
    var label: BrollWords
    var sample: BrollWords
    var limit: Int

    init(_ label: BrollWords, _ sample: BrollWords, limit: Int = 60) {
        self.label = label; self.sample = sample; self.limit = max(1, limit)
    }

    static func title(_ tr: String, _ en: String, limit: Int = 40) -> Self { Self(BrollWords("Başlık", "Title"), BrollWords(tr, en), limit: limit) }
    static func subtitle(_ tr: String, _ en: String, limit: Int = 60) -> Self { Self(BrollWords("Alt satır", "Subtitle"), BrollWords(tr, en), limit: limit) }
    static func kicker(_ tr: String, _ en: String, limit: Int = 30) -> Self { Self(BrollWords("Üst satır", "Kicker"), BrollWords(tr, en), limit: limit) }
    static func text(_ tr: String, _ en: String, limit: Int = 120) -> Self { Self(BrollWords("Metin", "Text"), BrollWords(tr, en), limit: limit) }
    static func name(_ tr: String, _ en: String, limit: Int = 40) -> Self { Self(BrollWords("Ad", "Name"), BrollWords(tr, en), limit: limit) }
    static func role(_ tr: String, _ en: String, limit: Int = 60) -> Self { Self(BrollWords("Görev", "Role"), BrollWords(tr, en), limit: limit) }
    static func label(_ tr: String, _ en: String, limit: Int = 24) -> Self { Self(BrollWords("Etiket", "Label"), BrollWords(tr, en), limit: limit) }
    static func tagline(_ tr: String, _ en: String, limit: Int = 50) -> Self { Self(BrollWords("Slogan", "Tagline"), BrollWords(tr, en), limit: limit) }
    static func place(_ tr: String, _ en: String, limit: Int = 40) -> Self { Self(BrollWords("Yer", "Place"), BrollWords(tr, en), limit: limit) }
    static func date(_ tr: String, _ en: String, limit: Int = 30) -> Self { Self(BrollWords("Tarih", "Date"), BrollWords(tr, en), limit: limit) }
    static func number(_ tr: String, _ en: String, limit: Int = 12) -> Self { Self(BrollWords("Sayı", "Number"), BrollWords(tr, en), limit: limit) }
    static func handle(_ tr: String, _ en: String, limit: Int = 32) -> Self { Self(BrollWords("Hesap", "Handle"), BrollWords(tr, en), limit: limit) }

    /// Denetçide gösterilen ad (aynı tasarımda iki alan aynı adı taşımasın): `.label("Kartallar", "Falcons").named("Ev sahibi", "Home team")`
    func named(_ tr: String, _ en: String) -> Self { var f = self; f.label = BrollWords(tr, en); return f }
}

/// Dayanak: `title.center` tasarımın hangi noktasını gösterir (dikeyde her zaman ortası)
enum TKAnchor: Equatable { case leading, center, trailing }

/// Bir başlık tasarımı (kit). Bütün değerler veri; çizim motoru BrollTitleKitRender.swift'te
struct BrollTitleDesign {
    /// Benzersiz kimlik, "kategori.ad" biçiminde (ör. "type.rise-slab", "lower.glass-pill", "logo.shine")
    var id: String
    var name: BrollWords
    var category: BrollTitleCategory
    /// Kullanıcının metinleri (sırası `TKNode.text(i, …)`'deki i)
    var fields: [BrollTitleField]
    /// Zaman çizelgesine eklenince öğenin süresi (sn)
    var seconds: Double
    /// Giriş ve çıkış süreleri (sn). Kısa öğede ikisi birlikte sürenin %70'ini geçmeyecek biçimde kısalır
    var enter: Double
    var exit: Double
    var anchor: TKAnchor
    /// Varsayılan dayanak yeri (normalize, y yukarı; alt bant için ör. (0.07, 0.2))
    var position: CGPoint
    /// Tuvalin bütün genişliği (şerit): yatay konum kullanılmaz, kök düğümün `.fill` genişliği tuval genişliğidir
    var fullWidth: Bool
    var colors: BrollTitleColors
    /// nil: büyük harf düğmesi gösterilmez; true / false: `.user` biçimli yazıların varsayılanı
    var uppercase: Bool?
    /// Aramada eşleşen ek sözcükler (iki dilde)
    var tags: [String]
    /// Menüde gösterilen SF Symbol
    var symbol: String
    /// Bütün tasarıma çıkışta uygulanan hareket (düğümlerin kendi çıkışlarının üstüne); nil: yalnız düğümlerinki
    var exitAll: TKAnim?
    var root: TKNode

    init(id: String, name: BrollWords, category: BrollTitleCategory, fields: [BrollTitleField],
         seconds: Double = 4, enter: Double = 0.9, exit: Double = 0.5,
         anchor: TKAnchor = .center, position: CGPoint = CGPoint(x: 0.5, y: 0.5), fullWidth: Bool = false,
         colors: BrollTitleColors = BrollTitleColors(), uppercase: Bool? = nil, tags: [String] = [],
         symbol: String = "textformat", exitAll: TKAnim? = TKAnim(.fade, ease: .inCubic), root: TKNode) {
        self.id = id; self.name = name; self.category = category; self.fields = fields
        self.seconds = seconds; self.enter = enter; self.exit = exit
        self.anchor = anchor; self.position = position; self.fullWidth = fullWidth
        self.colors = colors; self.uppercase = uppercase; self.tags = tags; self.symbol = symbol
        self.exitAll = exitAll; self.root = root
    }

    var usesImage: Bool { root.containsImage }
}

// MARK: - Ağaç

/// Katman ağacının düğümü
indirect enum TKNode {
    case text(TKText)
    case shape(TKShape)
    case image(TKImage)
    case stack(TKStack)
    case layer(TKLayer)
    /// Yığında boşluk (birim)
    case gap(CGFloat)
    /// Düzeni etkilemeden kaydır (birim)
    case offset(TKNode, CGFloat, CGFloat)

    var containsImage: Bool {
        switch self {
        case .image: return true
        case .stack(let s): return s.children.contains { $0.containsImage }
        case .layer(let l): return l.children.contains { $0.containsImage }
        case .offset(let n, _, _): return n.containsImage
        default: return false
        }
    }

    // Kurucular

    /// Kullanıcının `field`. alanının metni
    static func text(_ field: Int, _ style: TKStyle, _ motion: TKMotion = .none) -> TKNode {
        .text(TKText(source: .field(field), style: style, motion: motion))
    }
    /// Tasarımın sabit metni (ör. "CANLI" / "LIVE")
    static func fixed(_ words: BrollWords, _ style: TKStyle, _ motion: TKMotion = .none) -> TKNode {
        .text(TKText(source: .fixed(words), style: style, motion: motion))
    }
    static func vstack(_ children: [TKNode], spacing: CGFloat = 1, align: TKAlign = .center, _ motion: TKMotion = .none) -> TKNode {
        .stack(TKStack(axis: .vertical, spacing: spacing, align: align, children: children, motion: motion))
    }
    static func hstack(_ children: [TKNode], spacing: CGFloat = 1, align: TKAlign = .center, _ motion: TKMotion = .none) -> TKNode {
        .stack(TKStack(axis: .horizontal, spacing: spacing, align: align, children: children, motion: motion))
    }
    /// Üst üste katmanlar: boyutu `.fill` olmayan çocukların en büyüğü + iç boşluk; `.fill` çocuklar bu kutuyu doldurur
    static func layer(_ children: [TKNode], pad: CGFloat = 0, padY: CGFloat? = nil, align: TKAlign = .center, _ motion: TKMotion = .none) -> TKNode {
        .layer(TKLayer(children: children, padX: pad, padY: padY ?? pad, align: align, motion: motion))
    }
    /// İçeriğin arkasında kutu (kutunun kendi hareketi `boxMotion`, içerikle birlikte olanı `motion`)
    static func box(_ content: TKNode, fill: TKInk? = .tone, stroke: TKStroke? = nil, corner: CGFloat = 0, pad: CGFloat = 2,
                    padY: CGFloat? = nil, skew: CGFloat = 0, shadow: TKShadow? = nil, glow: TKGlow? = nil,
                    boxMotion: TKMotion = .none, _ motion: TKMotion = .none) -> TKNode {
        .layer(TKLayer(children: [
            .shape(TKShape(kind: .rect, w: .fill, h: .fill, fill: fill, stroke: stroke, corner: corner, skew: skew,
                           shadow: shadow, glow: glow, motion: boxMotion)),
            content,
        ], padX: pad, padY: padY ?? pad, align: .center, motion: motion))
    }
    static func rect(w: TKLen, h: TKLen, fill: TKInk? = .accent, stroke: TKStroke? = nil, corner: CGFloat = 0, skew: CGFloat = 0,
                     shadow: TKShadow? = nil, glow: TKGlow? = nil, _ motion: TKMotion = .none) -> TKNode {
        .shape(TKShape(kind: .rect, w: w, h: h, fill: fill, stroke: stroke, corner: corner, skew: skew, shadow: shadow, glow: glow, motion: motion))
    }
    /// Köşeleri tam yuvarlak dikdörtgen
    static func pill(w: TKLen, h: TKLen, fill: TKInk? = .accent, stroke: TKStroke? = nil, shadow: TKShadow? = nil,
                     glow: TKGlow? = nil, _ motion: TKMotion = .none) -> TKNode {
        .shape(TKShape(kind: .pill, w: w, h: h, fill: fill, stroke: stroke, shadow: shadow, glow: glow, motion: motion))
    }
    static func ellipse(w: TKLen, h: TKLen, fill: TKInk? = .accent, stroke: TKStroke? = nil, shadow: TKShadow? = nil,
                        glow: TKGlow? = nil, _ motion: TKMotion = .none) -> TKNode {
        .shape(TKShape(kind: .ellipse, w: w, h: h, fill: fill, stroke: stroke, shadow: shadow, glow: glow, motion: motion))
    }
    /// Köşe parantezleri (çerçevenin dört köşesi); `arm` kolun boyu (birim), `weight` kalınlık (birim)
    static func brackets(w: TKLen = .fill, h: TKLen = .fill, arm: CGFloat = 3, weight: CGFloat = 0.4, ink: TKInk = .accent,
                         _ motion: TKMotion = .none) -> TKNode {
        .shape(TKShape(kind: .brackets(arm: arm, weight: weight), w: w, h: h, fill: ink, motion: motion))
    }
    /// Üçgen (sivri ucu `point` yönünde)
    static func triangle(w: TKLen, h: TKLen, point: TKEdge = .trailing, fill: TKInk? = .accent, _ motion: TKMotion = .none) -> TKNode {
        .shape(TKShape(kind: .triangle(point), w: w, h: h, fill: fill, motion: motion))
    }
    /// Artı işareti (`weight` çizgi kalınlığı, birim)
    static func cross(size: CGFloat, weight: CGFloat = 0.35, ink: TKInk = .accent, _ motion: TKMotion = .none) -> TKNode {
        .shape(TKShape(kind: .cross(weight: weight), w: .u(size), h: .u(size), fill: ink, motion: motion))
    }
    /// Kullanıcının seçtiği görsel (logo / avatar). Görsel yoksa: `optional` ise yuva hiç çizilmez, değilse yer tutucu işaret
    static func image(height: CGFloat, maxWidth: CGFloat? = nil, corner: CGFloat = 0, circle: Bool = false, tint: TKInk? = nil,
                      stroke: TKStroke? = nil, shadow: TKShadow? = .soft, optional: Bool = false, _ motion: TKMotion = .none) -> TKNode {
        .image(TKImage(height: height, maxWidth: maxWidth ?? height * 3, corner: corner, circle: circle, tint: tint,
                       stroke: stroke, shadow: shadow, optional: optional, motion: motion))
    }
    func offset(_ x: CGFloat, _ y: CGFloat) -> TKNode { .offset(self, x, y) }
}

/// Uzunluk: sayı (birim) ya da `.fill` (yığında karşı eksende yığının, katmanda katmanın boyu)
enum TKLen: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral, Equatable {
    case u(CGFloat)
    case fill
    init(floatLiteral v: Double) { self = .u(CGFloat(v)) }
    init(integerLiteral v: Int) { self = .u(CGFloat(v)) }
}

enum TKAxis { case vertical, horizontal }
/// Karşı eksende hizalama (dikey yığında soldan / ortadan / sağdan; yatay yığında üstten / ortadan / alttan)
enum TKAlign { case leading, center, trailing }
/// Kenar: .leading sol, .trailing sağ, .top üst, .bottom alt
enum TKEdge { case leading, trailing, top, bottom }

struct TKText {
    enum Source { case field(Int), fixed(BrollWords) }
    var source: Source
    var style: TKStyle
    var motion: TKMotion
}

struct TKShape {
    enum Kind {
        case rect, pill, ellipse
        case brackets(arm: CGFloat, weight: CGFloat)
        case triangle(TKEdge)
        case cross(weight: CGFloat)
    }
    var kind: Kind
    var w: TKLen
    var h: TKLen
    var fill: TKInk? = .accent
    var stroke: TKStroke? = nil
    /// Köşe yarıçapı (birim)
    var corner: CGFloat = 0
    /// Yatay eğme (derece; + üst sağa yatar)
    var skew: CGFloat = 0
    var shadow: TKShadow? = nil
    var glow: TKGlow? = nil
    var motion: TKMotion = .none
}

struct TKImage {
    var height: CGFloat
    var maxWidth: CGFloat
    var corner: CGFloat
    var circle: Bool
    /// Görseli tek renge boya (şeffaflığı korunur)
    var tint: TKInk?
    var stroke: TKStroke?
    var shadow: TKShadow?
    var optional: Bool
    var motion: TKMotion
}

struct TKStack {
    var axis: TKAxis
    var spacing: CGFloat
    var align: TKAlign
    var children: [TKNode]
    /// `enter.by` .whole değilse çocuklar sırayla (kademeli) girer
    var motion: TKMotion
}

struct TKLayer {
    var children: [TKNode]
    var padX: CGFloat
    var padY: CGFloat
    var align: TKAlign
    var motion: TKMotion
}

// MARK: - Yazı biçimi

/// Yazı ağırlığı (Core Text ağırlığı)
enum TKWeight: CGFloat {
    case thin = -0.6, light = -0.4, regular = 0, medium = 0.23, semibold = 0.3, bold = 0.4, heavy = 0.56, black = 0.62
}

/// Yazı tipi: aile + ağırlık + italik + dar. Aile bu Mac'te yoksa sistem yazı tipine düşer.
/// Kısayolların hepsi macOS 13 ile gelir ve Türkçe harfleri içerir (Gill Sans ve Arial Rounded içermez: kullanma)
/// `locked` false ise kullanıcının denetçide seçtiği aile bunun yerine kullanılır (ağırlık korunur)
struct TKFont {
    var family: String
    var weight: TKWeight
    var italic = false
    var condensed = false
    var locked = false

    static func sans(_ w: TKWeight = .bold) -> TKFont { TKFont(family: "Avenir Next", weight: w) }
    static func condensed(_ w: TKWeight = .heavy) -> TKFont { TKFont(family: "Avenir Next Condensed", weight: w, condensed: true) }
    static func grotesk(_ w: TKWeight = .bold) -> TKFont { TKFont(family: "Helvetica Neue", weight: w) }
    /// Helvetica Neue'nun dar kesimleri (Condensed Bold / Black)
    static func narrow(_ w: TKWeight = .black) -> TKFont { TKFont(family: "Helvetica Neue", weight: w, condensed: true) }
    /// DIN Condensed (tek kesim, kalın; sıkı, teknik)
    static var din: TKFont { TKFont(family: "DIN Condensed", weight: .bold, condensed: true) }
    /// DIN Alternate (kalın, geniş)
    static var dinWide: TKFont { TKFont(family: "DIN Alternate", weight: .bold) }
    static func futura(_ w: TKWeight = .medium) -> TKFont { TKFont(family: "Futura", weight: w) }
    static var futuraCondensed: TKFont { TKFont(family: "Futura", weight: .heavy, condensed: true) }
    static func didot(_ w: TKWeight = .regular, italic: Bool = false) -> TKFont { TKFont(family: "Didot", weight: w, italic: italic) }
    static func bodoni(_ w: TKWeight = .regular, italic: Bool = false) -> TKFont { TKFont(family: "Bodoni 72", weight: w, italic: italic) }
    static func baskerville(_ w: TKWeight = .regular, italic: Bool = false) -> TKFont { TKFont(family: "Baskerville", weight: w, italic: italic) }
    static func caslon(_ w: TKWeight = .regular, italic: Bool = false) -> TKFont { TKFont(family: "Big Caslon", weight: w, italic: italic) }
    static func georgia(_ w: TKWeight = .regular, italic: Bool = false) -> TKFont { TKFont(family: "Georgia", weight: w, italic: italic) }
    static func charter(_ w: TKWeight = .regular, italic: Bool = false) -> TKFont { TKFont(family: "Charter", weight: w, italic: italic) }
    static var mono: TKFont { TKFont(family: "Menlo", weight: .regular) }
    static var monoBold: TKFont { TKFont(family: "Menlo", weight: .bold) }
    static var impact: TKFont { TKFont(family: "Impact", weight: .black, condensed: true) }
    static func named(_ family: String, _ w: TKWeight = .regular, italic: Bool = false, condensed: Bool = false) -> TKFont {
        TKFont(family: family, weight: w, italic: italic, condensed: condensed)
    }
    /// Kullanıcının yazı tipi seçimi bu yazıyı değiştirmesin
    var fixed: TKFont { var f = self; f.locked = true; return f }
}

/// Harf biçimi: `.user` kullanıcının "Büyük harf" düğmesine uyar; Türkçe / İngilizce kuralı metinden anlaşılır
enum TKCase { case user, upper, lower, asTyped }

/// Hangi kelimeler vurgu rengiyle (0'dan sayılır, satırlar boyunca)
enum TKWords { case first, last, index(Int), from(Int), odd, even }

/// Her satırın arkasında kutu (kutular üstünde yazı)
struct TKBox {
    var fill: TKInk = .tone
    /// Yatay / dikey iç boşluk (em)
    var padX: CGFloat = 0.28
    var padY: CGFloat = 0.2
    /// Köşe (em)
    var corner: CGFloat = 0
    var skew: CGFloat = 0
    var shadow: TKShadow? = nil
}

struct TKStyle {
    var font: TKFont
    /// Yazı boyutu (birim)
    var size: CGFloat
    /// Harf aralığı (em; − sıkı)
    var tracking: CGFloat
    /// Satır aralığı (em; taban çizgileri arası)
    var leading: CGFloat
    /// Satırların hizası
    var align: TKAlign
    var casing: TKCase
    /// Dolgu (nil: yalnız kontur, içi boş yazı)
    var fill: TKInk?
    var stroke: TKStroke?
    var shadow: TKShadow?
    var glow: TKGlow?
    /// En geniş satır: güvenli alan genişliğinin oranı (taşan metin önce %80'e kadar küçülür, sonra satırlara bölünür)
    var width: CGFloat
    /// En çok satır
    var lines: Int
    /// Küçük etiket: büyük harf yüksekliği kısa kenarın %1,6'sının altına inmez
    var floor: Bool
    /// Bu kelimeler `accentFill` ile boyanır
    var accentWords: TKWords?
    var accentFill: TKInk
    var lineBox: TKBox?

    init(font: TKFont = .sans(), size: CGFloat = 8, tracking: CGFloat = 0, leading: CGFloat = 1.1, align: TKAlign = .center,
         casing: TKCase = .user, fill: TKInk? = .text, stroke: TKStroke? = nil, shadow: TKShadow? = .soft, glow: TKGlow? = nil,
         width: CGFloat = 0.86, lines: Int = 2, floor: Bool = false, accentWords: TKWords? = nil, accentFill: TKInk = .accent,
         lineBox: TKBox? = nil) {
        self.font = font; self.size = size; self.tracking = tracking; self.leading = leading; self.align = align
        self.casing = casing; self.fill = fill; self.stroke = stroke; self.shadow = shadow; self.glow = glow
        self.width = width; self.lines = max(1, lines); self.floor = floor; self.accentWords = accentWords
        self.accentFill = accentFill; self.lineBox = lineBox
    }
}

// MARK: - Boya, kontur, gölge

/// Renk ya da degrade. `.text`, `.accent`, `.tone` kullanıcının renkleridir
indirect enum TKInk {
    case text, accent, tone, white, black
    case rgb(Double, Double, Double)
    /// Saydamlık çarpanı
    case alpha(TKInk, Double)
    /// İki rengin karışımı (0 ilk, 1 ikinci)
    case mix(TKInk, TKInk, Double)
    /// Düğümün kutusu boyunca doğrusal degrade (açı derece: 0 soldan sağa, 90 aşağıdan yukarı)
    case gradient(TKInk, TKInk, Double)

    func opacity(_ a: Double) -> TKInk { .alpha(self, a) }
}

/// Kontur: yazıda kalınlık em, şekillerde birim
struct TKStroke {
    var width: CGFloat
    var ink: TKInk
    init(_ width: CGFloat, _ ink: TKInk = .text) { self.width = width; self.ink = ink }
}

/// Yumuşak gölge (birim)
struct TKShadow {
    var blur: CGFloat
    var y: CGFloat
    var opacity: CGFloat
    var ink: TKInk = .black
    /// Her zeminde okunurluk için hafif, yayvan gölge
    static let soft = TKShadow(blur: 1.1, y: 0.25, opacity: 0.5)
    /// Daha belirgin
    static let strong = TKShadow(blur: 1.8, y: 0.4, opacity: 0.7)
    /// Kutular için yükseltilmiş, geniş gölge
    static let lift = TKShadow(blur: 2.4, y: 0.7, opacity: 0.35)
}

/// Parıltı (renkli, merkezde): `blur` birim
struct TKGlow {
    var blur: CGFloat
    var ink: TKInk = .accent
    var opacity: CGFloat = 0.9
}

// MARK: - Hareket

/// Bir düğümün hareketi: giriş (tasarımın giriş süresi içinde), çıkış (çıkış süresi içinde), döngü (bütün süre).
/// `then`: girişin içinde, girişten sonra gelen bir çıkış (pencere yine giriş süresinin kesirleri): perde gibi gelip
/// giden parçalar için (ör. renkli şerit 0…0,35'te açılır, `then` ile 0,35…0,7'de kapanır, altındaki yazı görünür)
struct TKMotion {
    var enter: TKAnim?
    var then: TKAnim?
    var exit: TKAnim?
    var loop: [TKLoop]
    init(_ enter: TKAnim? = nil, then: TKAnim? = nil, exit: TKAnim? = nil, loop: [TKLoop] = []) {
        self.enter = enter; self.then = then; self.exit = exit; self.loop = loop
    }
    static let none = TKMotion()
    var isNone: Bool { enter == nil && then == nil && exit == nil && loop.isEmpty }
}

/// Kademeli parçalar: yazıda satır / kelime / harf; yığın ve katmanda çocuklar (.whole dışındaki her değer)
enum TKUnit { case whole, line, word, char }
/// Kademe sırası
enum TKOrder { case forward, reverse, center, random }
/// Ölçek / genişleme ekseninin sabit noktası
enum TKPivot { case center, leading, trailing, top, bottom }

/// Bir giriş ya da çıkış: etkiler, parçalama, yumuşatma ve pencere
/// Girişte etkiler başlangıç hâlini, çıkışta bitiş hâlini tanımlar (ör. `.move(0, -4)` girişte 4 birim aşağıdan gelir,
/// çıkışta 4 birim aşağı gider)
struct TKAnim {
    var fx: [TKFX]
    var by: TKUnit
    var ease: TKEase
    /// Pencere: tasarımın giriş (ya da çıkış) süresinin kesirleri, 0…1
    var start: Double
    var end: Double
    /// Kademeli parçalarda her parçanın penceredeki payı (0…1; 1 hepsi birlikte, küçüldükçe daha sıralı)
    var share: Double
    var order: TKOrder

    init(_ fx: TKFX..., by: TKUnit = .whole, ease: TKEase = .outCubic, start: Double = 0, end: Double = 1,
         share: Double = 0.45, order: TKOrder = .forward) {
        self.fx = fx; self.by = by; self.ease = ease; self.start = start; self.end = end; self.share = share; self.order = order
    }
}

enum TKFX {
    /// Saydamdan
    case fade
    /// Kaydır (birim; + sağa / yukarı)
    case move(CGFloat, CGFloat)
    /// Ölçek (başlangıç oranı; parçanın ortasından)
    case scale(CGFloat)
    /// Tek eksende ölçek (çubuk, çizgi çizilmesi), sabit nokta
    case scaleX(CGFloat, TKPivot)
    case scaleY(CGFloat, TKPivot)
    /// Döndür (derece, + saat yönünün tersi)
    case rotate(CGFloat)
    /// Yatay eğme (derece)
    case skew(CGFloat)
    /// Bulanık (birim)
    case blur(CGFloat)
    /// Harf aralığı açık (em): parçalar ortadan dışa / içe toplanır (harf ya da kelime parçalarıyla)
    case spread(CGFloat)
    /// Maskeli yükseliş: parça kendi kutusunun içinde o kenardan kayarak gelir (görünmez bir çizginin arkasından)
    case rise(TKEdge)
    /// Silme: kutu o kenardan açılır
    case wipe(TKEdge)
    /// Anında belir (daktilo)
    case appear
    /// RGB kayması ve titreme (birim, giderek azalır)
    case glitch(CGFloat)
}

enum TKEase {
    case linear, inCubic, outCubic, inOutCubic, outQuart, inQuart, outExpo, inExpo, inOutExpo
    /// Hafif aşma
    case outBack
    /// Belirgin aşma (vuruş)
    case outBackStrong
    /// Yaylanma
    case outElastic
    /// Zıplama
    case outBounce
}

/// Döngü (öğe boyunca, giriş ve çıkışla birlikte)
enum TKLoop {
    /// Yukarı aşağı süzülme (birim, periyot sn)
    case float(CGFloat, Double)
    /// Nabız (ölçek genliği, periyot sn)
    case pulse(CGFloat, Double)
    /// Sallanma (derece, periyot sn)
    case sway(CGFloat, Double)
    /// Parlaklık süpürmesi (periyot sn, bant genişliği birim)
    case shine(Double, CGFloat)
    /// Neon titremesi
    case flicker
    /// Ara sıra parazit (güç birim, aralık sn)
    case glitch(CGFloat, Double)
    /// Yanıp sönme (imleç; periyot sn)
    case blink(Double)
    /// Kayan yazı: tek satır, düğümün genişliği boyunca tekrarlanarak akar (birim/sn). Yalnız yazıda
    case marquee(CGFloat)
}
