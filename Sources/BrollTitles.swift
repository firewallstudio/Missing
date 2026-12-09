import Foundation
import CoreGraphics

// MARK: - B-roll başlıkları: model
//
// Başlık, hazır bir yazı tasarımı (BrollTitlePreset) ile kullanıcının metinleri ve ayrıntılarıdır. Video
// katmanlarına öğe olarak konur (BrollTrackItem.Content.title). Çizim BrollTitleRender.swift'te, galeri ve
// denetçi BrollTitleUI.swift'te.
//
// Alanların anlamı bütün tasarımlarda aynıdır:
// - `texts`: tasarımın her alanı için bir metin (`preset.fields` sırasıyla); boş alan çizilmez
// - `font`: aile adı; "" tasarımın kendi ailesi. Tasarım ağırlığı / italiği bu ailenin en yakın üyesinden alınır
// - `size`: tasarımın kendi boyutunun çarpanı (yine de tuvale sığacak kadar küçülür)
// - `tracking`: tasarımın kendi harf aralığına göre; 1 tasarımın kendisi, 0 sıkı, 2 ve üstü geniş
// - `uppercase`: ana metnin büyük harfle yazılması (küçük etiketler tasarım gereği hep büyük harf)
// - `center`: tasarımın tuvaldeki dayanak noktası, normalize, y yukarı (çoğu tasarımda ortası; alt bant ile
//   yer ve tarihte sol kenarı). Tasarım her zaman tuvalin güvenli alanının içinde kalır
// - `color`: yazı rengi, `accent`: vurgu (çubuk, şerit, imleç, işaretleyici, etiket zemini…)

struct BrollRGBA: Equatable, Hashable {
    var r, g, b, a: Double

    init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    static let white = BrollRGBA(r: 1, g: 1, b: 1)
    static let black = BrollRGBA(r: 0, g: 0, b: 0)

    var cgColor: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }

    /// Algılanan parlaklık (0…1)
    var luminance: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }
}

struct BrollTitle: Equatable {
    var preset: BrollTitlePreset
    var texts: [String]
    var font: String
    var size: Double
    var color: BrollRGBA
    var accent: BrollRGBA
    var center: CGPoint
    var uppercase: Bool
    var tracking: Double

    /// `i`. alanın metni (eksikse boş)
    func text(_ i: Int) -> String { texts.indices.contains(i) ? texts[i] : "" }

    /// Başka bir tasarıma geç: metinler korunur, geri kalanı yeni tasarımın kendi ayarlarıdır
    func switched(to p: BrollTitlePreset) -> BrollTitle {
        var t = p.make()
        for i in t.texts.indices where i < texts.count {
            let s = texts[i].trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { t.texts[i] = p.limited(texts[i], field: i) }
        }
        // Tek alanlı tasarıma geçerken öbür alanlardaki metin kaybolmasın: satırlar birleşir
        if t.texts.count == 1 && texts.count > 1 && p.joinsFields {
            let all = texts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if !all.isEmpty { t.texts[0] = p.limited(all.joined(separator: " "), field: 0) }
        }
        return t
    }
}

extension BrollTitle: Hashable {
    func hash(into h: inout Hasher) {
        h.combine(preset); h.combine(texts); h.combine(font); h.combine(size)
        h.combine(color); h.combine(accent); h.combine(center.x); h.combine(center.y)
        h.combine(uppercase); h.combine(tracking)
    }
}

enum BrollTitlePreset: String, CaseIterable, Identifiable, Equatable {
    case bigTitle, stack, lowerThird, typewriter, wordByWord, elegant, frame
    case neon, glitch, sticker, quote, place, ticker, highlight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bigTitle: return L("Büyük başlık")
        case .stack: return L("Yığın")
        case .lowerThird: return L("Alt bant")
        case .typewriter: return L("Daktilo")
        case .wordByWord: return L("Kelime kelime")
        case .elegant: return L("Zarif")
        case .frame: return L("Çerçeve")
        case .neon: return L("Neon")
        case .glitch: return L("Parazit")
        case .sticker: return L("Çıkartma")
        case .quote: return L("Alıntı")
        case .place: return L("Yer ve tarih")
        case .ticker: return L("Kayan yazı")
        case .highlight: return L("Fosforlu")
        }
    }

    var fields: [String] {
        switch self {
        case .bigTitle: return [L("Satır 1"), L("Satır 2"), L("Satır 3")]
        case .stack: return [L("Kelime")]
        case .lowerThird: return [L("Ad"), L("Görev")]
        case .typewriter: return [L("Metin")]
        case .wordByWord: return [L("Metin")]
        case .elegant: return [L("Ana satır"), L("Alt satır")]
        case .frame: return [L("Ortadaki yazı"), L("Sol üst"), L("Sağ alt")]
        case .neon: return [L("Metin")]
        case .glitch: return [L("Ana satır"), L("Alt satır")]
        case .sticker: return [L("Metin"), L("Küçük etiket")]
        case .quote: return [L("Alıntı"), L("Kimden")]
        case .place: return [L("Yer adı"), L("Tarih")]
        case .ticker: return [L("Kayan metin"), L("Sabit etiket")]
        case .highlight: return [L("Metin")]
        }
    }

    var defaultSeconds: Double {
        switch self {
        case .ticker: return 8
        case .quote, .typewriter, .wordByWord: return 5
        case .sticker, .glitch: return 3
        default: return 4
        }
    }

    /// Bir alana yazılabilecek en çok harf: çizilen de denetçide görünen de budur (kurulum süresi sınırlı kalsın)
    func maxLength(_ field: Int) -> Int {
        switch (self, field) {
        case (.ticker, 0): return 400
        case (.typewriter, _), (.quote, 0): return 280
        case (.wordByWord, _), (.highlight, _): return 160
        case (.stack, _): return 24
        case (.frame, 0), (.ticker, _), (.sticker, 1): return 40
        case (.bigTitle, _), (.frame, _), (.glitch, 0): return 60
        case (.lowerThird, 1), (.elegant, 1), (.quote, 1): return 120
        default: return 80
        }
    }

    /// En çok satır sonu (elle bölünmüş satırlar): fazlası boşlukla birleşir
    static let maxLineBreaks = 8

    /// Alanın sınıra göre kırpılmış metni
    func limited(_ text: String, field: Int) -> String {
        var s = text
        let n = maxLength(field)
        if s.count > n { s = String(s.prefix(n)) }
        if s.contains(where: \.isNewline) {
            let parts = s.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            if parts.count > Self.maxLineBreaks + 1 {
                s = (parts.prefix(Self.maxLineBreaks) + [parts.dropFirst(Self.maxLineBreaks).joined(separator: " ")[...]])
                    .joined(separator: "\n")
            }
        }
        return s
    }

    /// Tuvalin bütün genişliğini kaplar: yatay konum kullanılmaz
    var fullWidth: Bool { self == .stack || self == .ticker }

    /// Tek alanlı ve uzun metne uygun: başka tasarımdan gelince alanlar birleşir
    fileprivate var joinsFields: Bool {
        switch self {
        case .typewriter, .wordByWord, .neon, .highlight: return true
        default: return false
        }
    }

    /// Dayanak noktasının varsayılan yeri (normalize, y yukarı)
    var defaultCenter: CGPoint {
        switch self {
        case .lowerThird: return CGPoint(x: 0.07, y: 0.2)
        case .place: return CGPoint(x: 0.07, y: 0.86)
        case .ticker: return CGPoint(x: 0.5, y: 0.1)
        case .wordByWord: return CGPoint(x: 0.5, y: 0.26)
        default: return CGPoint(x: 0.5, y: 0.5)
        }
    }

    /// Alt bant ile yer ve tarih sol kenarından, öbürleri ortasından konumlanır
    var anchoredLeft: Bool { self == .lowerThird || self == .place }

    var symbol: String {
        switch self {
        case .bigTitle: return "textformat.size.larger"
        case .stack: return "square.stack.3d.up"
        case .lowerThird: return "rectangle.bottomthird.inset.filled"
        case .typewriter: return "keyboard"
        case .wordByWord: return "captions.bubble"
        case .elegant: return "textformat.alt"
        case .frame: return "viewfinder"
        case .neon: return "lightbulb"
        case .glitch: return "waveform.path"
        case .sticker: return "seal"
        case .quote: return "quote.opening"
        case .place: return "mappin.and.ellipse"
        case .ticker: return "text.line.first.and.arrowtriangle.forward"
        case .highlight: return "highlighter"
        }
    }

    /// Örnek metinler (uydurma, tarafsız)
    var samples: [String] {
        switch self {
        case .bigTitle: return [L("Yepyeni"), L("bir"), L("sayfa")]
        case .stack: return [L("hareket")]
        case .lowerThird: return ["Ada Ersoy", L("Görüntü yönetmeni")]
        case .typewriter: return [L("Bir zamanlar, küçük bir kasabada…")]
        case .wordByWord: return [L("Her kelime tam zamanında ekrana gelir")]
        case .elegant: return [L("Sonbahar"), L("Kısa bir film")]
        case .frame: return [L("Işık"), L("Bölüm 01"), L("Kış 2026")]
        case .neon: return [L("Gece yarısı")]
        case .glitch: return [L("Sinyal"), L("Kayıt 04")]
        case .sticker: return [L("Yeni bölüm!"), L("bugün")]
        case .quote: return [L("Yavaş giden, uzağa varır."), L("Eski bir söz")]
        case .place: return [L("Sahil evi"), L("12 Mart")]
        case .ticker: return [L("Yeni sezon yakında · Her hafta yeni bölüm · Takipte kal"), L("Canlı")]
        case .highlight: return [L("Asıl önemli olan bu")]
        }
    }

    var defaultUppercase: Bool {
        switch self {
        case .bigTitle, .stack, .frame, .glitch, .place, .wordByWord: return true
        default: return false
        }
    }

    var defaultColor: BrollRGBA {
        switch self {
        case .elegant: return BrollRGBA(r: 1, g: 0.97, b: 0.92)
        case .neon: return BrollRGBA(r: 1, g: 0.94, b: 0.98)
        case .sticker: return BrollRGBA(r: 0.10, g: 0.09, b: 0.12)
        case .highlight: return BrollRGBA(r: 0.07, g: 0.07, b: 0.09)
        case .typewriter: return BrollRGBA(r: 0.97, g: 0.96, b: 0.93)
        default: return .white
        }
    }

    var defaultAccent: BrollRGBA {
        switch self {
        case .bigTitle: return BrollRGBA(r: 1, g: 0.55, b: 0.22)
        case .stack: return BrollRGBA(r: 0.93, g: 0.29, b: 0.17)
        case .lowerThird: return BrollRGBA(r: 0.98, g: 0.32, b: 0.30)
        case .typewriter: return BrollRGBA(r: 0.38, g: 0.95, b: 0.56)
        case .wordByWord: return BrollRGBA(r: 1, g: 0.85, b: 0.12)
        case .elegant: return BrollRGBA(r: 0.87, g: 0.73, b: 0.48)
        case .frame: return BrollRGBA(r: 1, g: 0.58, b: 0.26)
        case .neon: return BrollRGBA(r: 1, g: 0.22, b: 0.62)
        case .glitch: return BrollRGBA(r: 1, g: 0.12, b: 0.36)
        case .sticker: return BrollRGBA(r: 1, g: 0.56, b: 0.73)
        case .quote: return BrollRGBA(r: 1, g: 0.64, b: 0.30)
        case .place: return BrollRGBA(r: 1, g: 0.30, b: 0.30)
        case .ticker: return BrollRGBA(r: 0.92, g: 0.17, b: 0.22)
        case .highlight: return BrollRGBA(r: 1, g: 0.90, b: 0.20)
        }
    }

    func make() -> BrollTitle {
        BrollTitle(preset: self, texts: samples, font: "", size: 1, color: defaultColor, accent: defaultAccent,
                   center: defaultCenter, uppercase: defaultUppercase, tracking: 1)
    }
}
