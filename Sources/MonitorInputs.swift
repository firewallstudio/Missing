import Foundation

// MARK: - Harici monitörlerde giriş değiştirme (DDC/CI): protokol, yetenek dizesi, profiller
//
// Bu dosyada ekran yok; sadece monitörle konuşan katman ve kalıcı profiller.
// Paket biçimleri ve süreler ezbere değil, şu kaynaklardaki koda bakılarak yazıldı (2026-11):
//  - ddcutil, src/base/ddc_packets.c: paket = hedef 0x6E, kaynak 0x51, 0x80|uzunluk, veri, sağlama.
//    Sağlama: gönderirken 0x6E'den başlayıp hepsinin XOR'u; yanıtta 0x50'den başlar (ddc_checksum altmode).
//    Null mesaj: 6E 80 BE. Yetenek isteği: F3 ofsetH ofsetL; yanıt: E3 ofsetH ofsetL + en çok 32 bayt.
//  - ddcutil, src/ddc/ddc_multi_part_io.c: parçalar ofset sırasıyla istenir, yanıttaki ofset denetlenir,
//    boş parça bitiş demektir; null mesaj gelirse bir süre bekleyip yeniden denenir.
//  - ddcutil, src/base/parms.h: getvcp yaz/oku arası 40 ms, yetenek parçaları arası 50 ms,
//    setvcp sonrası 50 ms. ddcutil, src/ddc/ddc_packet_io.c: yanıtın başında bazen iki kez 0x6E gelir.
//  - ddcutil, src/vcp/vcp_feature_codes.c (x60_v2_input_source_values): MCCS 2.x giriş değerleri.
//  - ddcutil man sayfası: --i2c-source-addr, "bazı ekranlarda, özellikle LG'de" başka kaynak adresi.
//  - m1ddc, sources/i2c.h + i2c.m + README: Apple Silicon'da IOAVServiceWriteI2C(svc, 0x37, kaynak, paket);
//    input-alt = VCP 0xF4, kaynak adresi 0x50 (sağlama da 0x50 ile); değerler DP1 208, DP2 209,
//    HDMI1 144, HDMI2 145, USB-C / DP3 210. Yaygın girişler: DP1 15, DP2 16, HDMI1 17, HDMI2 18, USB-C 27.
//    Yanıt: 6E 88 02 sonuç vcp tür enYüksekH enYüksekL şimdiH şimdiL sağlama (0x50 ile).
//  - MonitorControl, Support/Arm64DDC.swift: aynı yazma yolu; 11 baytlık yanıt, sağlama 0x50 ile.
//    (Not: MonitorControl okuma isteğinin sağlamasına 0x51'i katmıyor; ddcutil ve m1ddc katıyor. Burada
//    standarda uyan ddcutil / m1ddc biçimi kullanılır.)
//  - ddcutil wiki "Samsung" sayfası: bazı Samsung modelleri yetenek dizesinde 11 12 0F yazıp HDMI için
//    05 / 06 bekler (U32H750, Odyssey G9); LS32A70'te DisplayPort için yazarken 06, okurken 0F.

/// Monitörle bayt alışverişi. Gerçeği IOAVService'i sarar (Monitors.swift); denemelerde sahte monitör kullanılır.
protocol DDCTransport: AnyObject {
    /// I2C 0x37'ye yaz. `source`: kablodaki kaynak adresi (normalde 0x51, LG yöntemi 0x50);
    /// `packet`: uzunluk baytından sağlamaya kadar
    func write(source: UInt8, _ packet: [UInt8]) -> Bool
    /// 0x37'den `count` bayt oku
    func read(count: Int) -> [UInt8]?
    /// Bekle (mikrosaniye). Sahte monitörde sanal saat ilerler.
    func pause(_ microseconds: UInt32)
    /// Süre ölçümü için saniye
    var now: TimeInterval { get }
    /// Monitör bir isteğe boş yanıt verdi (ya da hiç vermedi). Bazı monitörler bir komutu ancak art arda iki kez
    /// yazılınca işler; gerçek yol bundan sonra her paketi iki kez yazar.
    func noteNoReply()
}

extension DDCTransport {
    func noteNoReply() {}
}

// MARK: - Paketler

enum DDCPacket {
    static let defaultSource: UInt8 = 0x51
    /// LG'nin başka yöntemi: kaynak adresi 0x50 (m1ddc ALTERNATE_INPUT_ADDRESS, ddcutil --i2c-source-addr)
    static let lgSource: UInt8 = 0x50

    /// Gönderilen paketin sağlaması: 0x6E ^ kaynak ^ paket baytları
    static func checksum(source: UInt8, _ bytes: [UInt8]) -> UInt8 {
        bytes.reduce(0x6E ^ source) { $0 ^ $1 }
    }

    /// VCP okuma isteği: 82 01 vcp sağlama
    static func getRequest(vcp: UInt8, source: UInt8 = defaultSource) -> [UInt8] {
        let p: [UInt8] = [0x82, 0x01, vcp]
        return p + [checksum(source: source, p)]
    }

    /// VCP yazma isteği: 84 03 vcp değerH değerL sağlama
    static func setRequest(vcp: UInt8, value: UInt16, source: UInt8 = defaultSource) -> [UInt8] {
        let p: [UInt8] = [0x84, 0x03, vcp, UInt8(value >> 8), UInt8(value & 0xFF)]
        return p + [checksum(source: source, p)]
    }

    /// Yetenek isteği: 83 F3 ofsetH ofsetL sağlama
    static func capabilitiesRequest(offset: Int) -> [UInt8] {
        let p: [UInt8] = [0x83, 0xF3, UInt8((offset >> 8) & 0xFF), UInt8(offset & 0xFF)]
        return p + [checksum(source: defaultSource, p)]
    }

    enum Frame: Equatable {
        case data([UInt8])
        case null
        case invalid
    }

    /// Okunan baytlardan yanıt çerçevesini çıkar: 6E, 80|n, n bayt veri, sağlama (0x50 ^ öncekiler).
    /// Başta fazladan bir 0x6E olabilir (ddcutil'deki tuhaflık).
    static func parseFrame(_ raw: [UInt8]) -> Frame {
        var b = raw[...]
        if b.count >= 2, b[b.startIndex] == 0x6E, b[b.startIndex + 1] == 0x6E { b = b.dropFirst() }
        guard b.count >= 3, b[b.startIndex] == 0x6E else { return .invalid }
        let lenByte = b[b.startIndex + 1]
        guard lenByte & 0x80 != 0 else { return .invalid }
        let n = Int(lenByte & 0x7F)
        guard n <= 35, b.count >= 3 + n else { return .invalid }
        let body = Array(b.prefix(2 + n))
        let sum = body.reduce(UInt8(0x50)) { $0 ^ $1 }
        guard sum == b[b.startIndex + 2 + n] else { return .invalid }
        return n == 0 ? .null : .data(Array(body.dropFirst(2)))
    }
}

// MARK: - İşlemler (her biri transport'un kuyruğunda, ana iş parçacığı dışında çalışır)

enum VCPRead: Equatable {
    case value(current: Int, max: Int)
    /// Monitör yanıt verdi ama bu kodu desteklemiyor (sonuç 0x01)
    case unsupported
    case noReply
}

struct CapabilitiesRead: Equatable {
    enum Status: Equatable { case complete, partial, noReply }
    var text: String?
    var status: Status
    var fragments = 0
    var retries = 0
    var nulls = 0
    var elapsed: TimeInterval = 0
}

enum DDCOps {
    /// VCP oku; yanıt sağlaması tutmazsa yeniden dener
    static func get(_ t: DDCTransport, vcp: UInt8, attempts: Int = 3) -> VCPRead {
        let req = DDCPacket.getRequest(vcp: vcp)
        var sawUnsupported = false
        for _ in 0..<attempts {
            t.pause(10_000)
            guard t.write(source: DDCPacket.defaultSource, req) else { continue }
            t.pause(50_000)           // en az 40 ms (ddcutil), m1ddc 50 ms
            guard let raw = t.read(count: 12) else { continue }
            guard case .data(let d) = DDCPacket.parseFrame(raw), d.count == 8, d[0] == 0x02, d[2] == vcp else {
                t.noteNoReply()
                continue
            }
            if d[1] == 0x01 { sawUnsupported = true; continue }
            guard d[1] == 0x00 else { continue }
            return .value(current: Int(d[6]) << 8 | Int(d[7]), max: Int(d[4]) << 8 | Int(d[5]))
        }
        return sawUnsupported ? .unsupported : .noReply
    }

    /// VCP yaz (parlaklık / ses için var olan yolla aynı: en çok 3 deneme, ilk başarıda durur)
    static func set(_ t: DDCTransport, vcp: UInt8, value: Int, source: UInt8 = DDCPacket.defaultSource) -> Bool {
        let packet = DDCPacket.setRequest(vcp: vcp, value: UInt16(clamping: max(0, value)), source: source)
        for _ in 0..<3 {
            t.pause(10_000)
            if t.write(source: source, packet) { return true }
        }
        return false
    }

    static let capabilitiesMaxLength = 1536
    static let capabilitiesTimeLimit: TimeInterval = 3.0

    /// Yetenek dizesini parça parça oku. Her parça en çok 4 kez denenir; toplam süre ve uzunluk sınırlı.
    static func readCapabilities(_ t: DDCTransport,
                                 timeLimit: TimeInterval = capabilitiesTimeLimit,
                                 maxLength: Int = capabilitiesMaxLength) -> CapabilitiesRead {
        let start = t.now
        var out = CapabilitiesRead(text: nil, status: .noReply)
        var buf: [UInt8] = []
        var offset = 0
        var anyFrame = false
        fragments: while true {
            var got: [UInt8]?
            for attempt in 0..<4 {
                if t.now - start > timeLimit { break fragments }
                if attempt > 0 { out.retries += 1; t.pause(50_000) }
                guard t.write(source: DDCPacket.defaultSource, DDCPacket.capabilitiesRequest(offset: offset)) else { continue }
                t.pause(50_000)       // ddcutil: tablo komutundan sonra 50 ms
                guard let raw = t.read(count: 40) else { continue }
                switch DDCPacket.parseFrame(raw) {
                case .null:
                    out.nulls += 1; anyFrame = true
                    t.noteNoReply()
                    continue
                case .invalid:
                    continue
                case .data(let d):
                    guard d.count >= 3, d[0] == 0xE3, Int(d[1]) << 8 | Int(d[2]) == offset else { continue }
                    anyFrame = true
                    got = Array(d.dropFirst(3))
                }
                if got != nil { break }
            }
            guard let fragment = got else { break }
            if fragment.isEmpty { out.status = .complete; break }
            out.fragments += 1
            buf += fragment
            offset += fragment.count
            if buf.count >= maxLength { break }
            t.pause(50_000)           // parçalar arası 50 ms
        }
        out.elapsed = t.now - start
        let text = String(decoding: buf.filter { $0 >= 0x20 && $0 < 0x7F }, as: UTF8.self)
        if !text.isEmpty {
            out.text = String(text.prefix(maxLength))
            if out.status != .complete { out.status = .partial }
        } else if anyFrame, out.status == .complete {
            out.status = .complete      // boş ama geçerli yanıt
        } else {
            out.status = .noReply
        }
        return out
    }
}

// MARK: - Yetenek dizesi

struct ParsedCapabilities: Equatable {
    var model: String?
    var type: String?
    var mccs: String?
    var hasVCP = false
    var vcpCodes: [Int] = []
    /// 60'ın değerleri; nil: vcp( … ) içinde 60 yok; boş: 60 var ama değer listesi yok
    var inputValues: [Int]?

    /// Liste kullanılabilir mi: boş değil, makul sayıda, geçerli değerler
    var plausibleInputs: [Int]? {
        guard let v = inputValues, !v.isEmpty, v.count <= 20, v.allSatisfy({ (1...0xFF).contains($0) }) else { return nil }
        return v
    }
}

enum CapabilitiesParser {
    static func parse(_ s: String) -> ParsedCapabilities {
        let chars = Array(s)
        var result = ParsedCapabilities()
        var stack: [(name: String, start: Int)] = []
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "(" {
                var j = i - 1
                while j >= 0, chars[j].isLetter || chars[j].isNumber || chars[j] == "_" { j -= 1 }
                let name = String(chars[(j + 1)..<i]).lowercased()
                stack.append((name, i + 1))
            } else if c == ")" {
                if let top = stack.popLast() {
                    let content = String(chars[top.start..<i])
                    switch top.name {
                    case "vcp" where !result.hasVCP:
                        result.hasVCP = true
                        parseVCP(content, into: &result)
                    case "model" where result.model == nil:
                        result.model = content.trimmingCharacters(in: .whitespaces)
                    case "type" where result.type == nil:
                        result.type = content.trimmingCharacters(in: .whitespaces)
                    case "mccs_ver" where result.mccs == nil:
                        result.mccs = content.trimmingCharacters(in: .whitespaces)
                    default: break
                    }
                }
            }
            i += 1
        }
        // Parantez kapanmadıysa (kesik dize) vcp'yi sonuna kadar oku
        if !result.hasVCP, let open = stack.first(where: { $0.name == "vcp" }) {
            result.hasVCP = true
            parseVCP(String(chars[open.start...]), into: &result)
        }
        // Bozuk biçim: "model LCDPB287 cmds(" (parantezsiz)
        if result.model == nil, let r = s.range(of: #"model\s+([A-Za-z0-9_\-]+)"#, options: .regularExpression) {
            result.model = String(s[r].dropFirst(5)).trimmingCharacters(in: .whitespaces)
        }
        return result
    }

    /// "02 04 14(05 08) 60(0F 11) …" → kodlar ve 60'ın değerleri. Boşluksuz yazılmış "0F11" ikişer ikişer bölünür.
    private static func parseVCP(_ content: String, into r: inout ParsedCapabilities) {
        let chars = Array(content)
        var i = 0
        var lastCode: Int?
        func hexRun(_ from: Int) -> (String, Int) {
            var j = from
            while j < chars.count, chars[j].isHexDigit { j += 1 }
            return (String(chars[from..<j]), j)
        }
        func pairs(_ s: String) -> [Int] {
            let a = Array(s)
            guard a.count % 2 == 0 else { return Int(s, radix: 16).map { [$0] } ?? [] }
            return stride(from: 0, to: a.count, by: 2).compactMap { Int(String(a[$0...$0 + 1]), radix: 16) }
        }
        while i < chars.count {
            let c = chars[i]
            if c.isHexDigit {
                let (run, next) = hexRun(i)
                let codes = pairs(run)
                r.vcpCodes += codes
                lastCode = codes.last
                if codes.contains(0x60), r.inputValues == nil { r.inputValues = [] }
                i = next
            } else if c == "(" {
                // Değer listesi: iç içe parantezleri atla
                var depth = 1, j = i + 1
                while j < chars.count, depth > 0 {
                    if chars[j] == "(" { depth += 1 } else if chars[j] == ")" { depth -= 1 }
                    j += 1
                }
                let inner = String(chars[(i + 1)..<max(i + 1, depth == 0 ? j - 1 : j)])
                if lastCode == 0x60 {
                    var values: [Int] = []
                    for token in inner.split(whereSeparator: { !$0.isHexDigit }) {
                        for v in pairs(String(token)) where !values.contains(v) { values.append(v) }
                    }
                    r.inputValues = values
                }
                lastCode = nil
                i = j
            } else {
                i += 1
            }
        }
    }
}

// MARK: - Giriş adları (MCCS 0x60) ve üreticiye özel değerler

enum InputKind: String, Codable, CaseIterable {
    case displayPort, hdmi, usbC, dvi, vga, analog, other

    var symbol: String {
        switch self {
        case .displayPort: return "rectangle.connected.to.line.below"
        case .hdmi: return "tv"
        case .usbC: return "cable.connector"
        case .dvi, .vga, .analog: return "cable.connector.horizontal"
        case .other: return "square.dashed"
        }
    }
}

enum InputCatalog {
    /// MCCS 2.x tablosu (ddcutil x60_v2_input_source_values) + m1ddc'nin USB-C değeri.
    /// Adlar Türkçe kaynak metin; ekranda L() ile çevrilir.
    static func describe(_ value: Int) -> (kind: InputKind, name: String) {
        switch value {
        case 0x01: return (.vga, "VGA 1")
        case 0x02: return (.vga, "VGA 2")
        case 0x03: return (.dvi, "DVI 1")
        case 0x04: return (.dvi, "DVI 2")
        case 0x05: return (.analog, "Kompozit 1")
        case 0x06: return (.analog, "Kompozit 2")
        case 0x07: return (.analog, "S-Video 1")
        case 0x08: return (.analog, "S-Video 2")
        case 0x09: return (.analog, "Anten 1")
        case 0x0A: return (.analog, "Anten 2")
        case 0x0B: return (.analog, "Anten 3")
        case 0x0C: return (.analog, "Komponent 1")
        case 0x0D: return (.analog, "Komponent 2")
        case 0x0E: return (.analog, "Komponent 3")
        case 0x0F: return (.displayPort, "DisplayPort 1")
        case 0x10: return (.displayPort, "DisplayPort 2")
        case 0x11: return (.hdmi, "HDMI 1")
        case 0x12: return (.hdmi, "HDMI 2")
        // Standart dışı, birçok monitörde görülen: m1ddc README "USB-C = 27" (0x1B).
        case 0x1B: return (.usbC, "USB-C")
        // 0x13 (BenQ RD240Q'nun listesinde) ve 0x19 için güvenilir bir kaynak bulunamadı:
        // ad uydurulmaz, "Giriş 0x13" gibi gösterilir; kullanıcı yeniden adlandırabilir.
        default: return (.other, String(format: "0x%02X", value))
        }
    }

    /// Ekranda görünen ad
    static func displayName(_ value: Int) -> String {
        let d = describe(value)
        return d.kind == .other ? L("Giriş %@", d.name) : L(d.name)
    }

    /// Yetenek dizesi yoksa ya da işe yaramazsa: tahmini liste
    static let fallback: [Int] = [0x0F, 0x10, 0x11, 0x12, 0x1B]

    /// "Giriş ekle" menüsü: yaygın girişler önce, tablodaki geri kalanlar "Diğer" altında
    static let common: [Int] = fallback
    static let others: [Int] = Array(0x01...0x0E)
}

/// Girişi değiştirme yöntemi (monitör başına saklanır)
enum InputMethod: String, Codable, CaseIterable {
    /// MCCS: VCP 0x60, kaynak 0x51
    case standard60
    /// Bazı LG'ler: VCP 0xF4, kaynak 0x50 (m1ddc input-alt; ddcutil --i2c-source-addr)
    case lgAlternate
    /// Bazı Samsung'lar: HDMI 1 / 2 için 0x05 / 0x06 (ddcutil wiki "Samsung")
    case samsungHDMI

    struct Command: Equatable { let vcp: UInt8; let source: UInt8; let value: UInt16 }

    /// `input` (MCCS değeri) için gönderilecek komut
    func command(for input: Int) -> Command {
        switch self {
        case .standard60:
            return Command(vcp: 0x60, source: DDCPacket.defaultSource, value: UInt16(input))
        case .lgAlternate:
            // m1ddc README: DP1 208 (D0), DP2 209 (D1), HDMI1 144 (90), HDMI2 145 (91), USB-C / DP3 210 (D2)
            let map: [Int: UInt16] = [0x0F: 0xD0, 0x10: 0xD1, 0x11: 0x90, 0x12: 0x91, 0x1B: 0xD2]
            if let v = map[input] { return Command(vcp: 0xF4, source: DDCPacket.lgSource, value: v) }
            return InputMethod.standard60.command(for: input)    // karşılığı bilinmeyen giriş: standart yol
        case .samsungHDMI:
            // ddcutil wiki: U32H750 ve Odyssey G9'da HDMI 1 = 05, HDMI 2 = 06, DisplayPort = 0F.
            // LS32A70'te DisplayPort için 06 yazılıyormuş (çelişkili): DisplayPort'a dokunulmaz.
            let map: [Int: UInt16] = [0x11: 0x05, 0x12: 0x06]
            return Command(vcp: 0x60, source: DDCPacket.defaultSource, value: map[input] ?? UInt16(input))
        }
    }

    /// Okunan 0x60 değerini listedeki değere çevir
    func normalize(read value: Int, known: [Int]) -> Int {
        guard self == .samsungHDMI, !known.contains(value) else { return value }
        return [0x05: 0x11, 0x06: 0x12][value] ?? value
    }
}

/// Üreticiye göre bilinen sapmalar. Anahtar: EDID üretici kodu (3 harf). Ürün kimliği sadece bir kaynak
/// belirli bir modeli söylüyorsa yazılır; şimdilik hiçbir girdi modele bağlı değil.
struct MonitorQuirk {
    let vendor: String
    let product: Int?
    /// Standart yol işe yaramazsa önerilecek yöntemler (sırayla)
    let alternates: [InputMethod]

    static let table: [MonitorQuirk] = [
        // LG (GSM): bazı modeller 0x60'ı yok sayar (ddcutil #100: 29UM69G, 38WN95C), 0xF4 + kaynak 0x50 ister
        // (m1ddc input-alt, "used for LG exclusively?"; ddcutil man --i2c-source-addr). Hangi modeller olduğu
        // kaynaklarda listelenmiyor: otomatik seçilmez, "Başka yöntemle dene" olarak önerilir.
        MonitorQuirk(vendor: "GSM", product: nil, alternates: [.lgAlternate]),
        // Samsung (SAM): bazıları yetenek dizesinde 11 / 12 yazıp 05 / 06 bekler (ddcutil wiki "Samsung").
        // Mac HDMI'deyken 05 / 06 okunursa tanımlama bunu kendisi seçer; yoksa öneri olarak kalır.
        MonitorQuirk(vendor: "SAM", product: nil, alternates: [.samsungHDMI]),
    ]

    static func alternates(vendor: Int, product: Int) -> [InputMethod] {
        let code = pnpID(vendor)
        return table.filter { $0.vendor == code && ($0.product == nil || $0.product == product) }.flatMap(\.alternates)
    }

    /// 16 bitlik EDID üretici numarası → "GSM", "DEL", "SAM"…
    static func pnpID(_ v: Int) -> String {
        let letters = [(v >> 10) & 0x1F, (v >> 5) & 0x1F, v & 0x1F]
        guard letters.allSatisfy({ (1...26).contains($0) }) else { return "" }
        return String(letters.map { Character(UnicodeScalar(UInt8(64 + $0))) })
    }
}

// MARK: - Profil (monitör başına, kalıcı)

/// Monitörün kimliği: EDID üretici + ürün + seri. Seri 0 ise üretici + ürün (aynı iki seri numarasız monitör
/// tek profili paylaşır).
struct MonitorKey: Hashable, Codable {
    let vendor: Int
    let product: Int
    let serial: Int

    var string: String { serial == 0 ? "\(vendor):\(product)" : "\(vendor):\(product):\(serial)" }
}

enum InputTest: String, Codable { case untested, works, fails }

struct MonitorInput: Codable, Equatable, Identifiable {
    var value: Int
    var kind: InputKind
    var defaultName: String
    var customName: String?
    /// Kullanıcı kaldırdı: Ayarlar'daki listede ve panelde yok; "Giriş ekle" ile geri gelir.
    /// (Sürüm 2'deki "hidden" alanı buraya okunur.)
    var removed = false
    /// Monitör bildirmedi, kullanıcı "Giriş ekle" ile ekledi: yeniden tanımlarken korunur, kaldırılınca silinir
    var manual = false
    var test: InputTest = .untested

    var id: Int { value }
    var name: String {
        if let c = customName?.trimmingCharacters(in: .whitespaces), !c.isEmpty { return c }
        return InputCatalog.displayName(value)
    }
    /// Menü panelinin dar düğmeleri için: DisplayPort 1 → DP 1
    var shortName: String {
        if let c = customName?.trimmingCharacters(in: .whitespaces), !c.isEmpty { return c }
        return kind == .displayPort ? name.replacingOccurrences(of: "DisplayPort", with: "DP") : name
    }

    init(value: Int) {
        self.value = value
        let d = InputCatalog.describe(value)
        kind = d.kind
        defaultName = d.name
    }

    private enum K: String, CodingKey { case value, kind, defaultName, customName, removed, manual, test, hidden }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        let v = try c.decode(Int.self, forKey: .value)
        self.init(value: v)
        if let k = try? c.decodeIfPresent(String.self, forKey: .kind), let kk = InputKind(rawValue: k) { kind = kk }
        if let n = try? c.decodeIfPresent(String.self, forKey: .defaultName) { defaultName = n }
        customName = try? c.decodeIfPresent(String.self, forKey: .customName)
        removed = (try? c.decodeIfPresent(Bool.self, forKey: .removed))
            ?? (try? c.decodeIfPresent(Bool.self, forKey: .hidden)) ?? false
        manual = (try? c.decodeIfPresent(Bool.self, forKey: .manual)) ?? false
        if let t = try? c.decodeIfPresent(String.self, forKey: .test), let tt = InputTest(rawValue: t) { test = tt }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: K.self)
        try c.encode(value, forKey: .value)
        try c.encode(kind.rawValue, forKey: .kind)
        try c.encode(defaultName, forKey: .defaultName)
        try c.encodeIfPresent(customName, forKey: .customName)
        try c.encode(removed, forKey: .removed)
        try c.encode(manual, forKey: .manual)
        try c.encode(test.rawValue, forKey: .test)
    }
}

/// Ses kaydırıcısı: otomatik (monitör sesi okunabiliyorsa), hep göster, gösterme
enum MonitorVolumeMode: String, Codable, CaseIterable {
    case auto, show, hide
}

struct MonitorProfile: Codable, Equatable {
    /// 2 (4.5.1): Mac'in kendi girişi bir denemeyle "çalışmadı" ve gizli olarak kalmış olabilir; yüklerken onarılır
    /// 3: "gizli" girişler artık "kaldırılmış" (MonitorInput.removed); ses kaydırıcısı seçimi (volume)
    static let currentVersion = 3
    static let capabilitiesCap = 2048

    var version = MonitorProfile.currentVersion
    var name: String
    var method: InputMethod = .standard60
    /// Denenmiş yöntemler ("Başka yöntemle dene" aynı yöntemi iki kez önermesin)
    var triedMethods: [InputMethod] = []
    var inputs: [MonitorInput]
    /// Tanımlarken Mac'in bağlı olduğu giriş
    var macInput: Int?
    var identifiedAt: Date
    /// Liste monitörden değil tahminden geldi
    var estimated = false
    /// Destek için: ham yetenek dizesi (kısaltılmış)
    var capabilities: String?
    var volume: MonitorVolumeMode = .auto
    /// Missing başka girişe geçirince ekranı kapalı say (macOS çıkarılmış görür); varsayılan kapalı.
    /// Eski profillerde alan yok: false okunur (sürüm artmaz, göç gerekmez).
    var parkOnOtherInput = false

    init(name: String, method: InputMethod, inputs: [MonitorInput], macInput: Int?, identifiedAt: Date,
         estimated: Bool, capabilities: String?) {
        self.name = name
        self.method = method
        self.inputs = inputs
        self.macInput = macInput
        self.identifiedAt = identifiedAt
        self.estimated = estimated
        self.capabilities = capabilities.map { String($0.prefix(MonitorProfile.capabilitiesCap)) }
    }

    private enum K: String, CodingKey { case version, name, method, triedMethods, inputs, macInput, identifiedAt, estimated, capabilities, volume,
                                    parkOnOtherInput }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        version = (try? c.decodeIfPresent(Int.self, forKey: .version)) ?? 1
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        if let m = try? c.decodeIfPresent(String.self, forKey: .method), let mm = InputMethod(rawValue: m) { method = mm }
        triedMethods = ((try? c.decodeIfPresent([String].self, forKey: .triedMethods)) ?? []).compactMap(InputMethod.init(rawValue:))
        // Bozuk tek bir giriş tüm profili düşürmesin
        inputs = ((try? c.decodeIfPresent([Failable<MonitorInput>].self, forKey: .inputs)) ?? []).compactMap(\.value)
        macInput = try? c.decodeIfPresent(Int.self, forKey: .macInput)
        identifiedAt = (try? c.decodeIfPresent(Date.self, forKey: .identifiedAt)) ?? Date(timeIntervalSince1970: 0)
        estimated = (try? c.decodeIfPresent(Bool.self, forKey: .estimated)) ?? false
        capabilities = try? c.decodeIfPresent(String.self, forKey: .capabilities)
        if let v = try? c.decodeIfPresent(String.self, forKey: .volume), let vv = MonitorVolumeMode(rawValue: v) { volume = vv }
        parkOnOtherInput = (try? c.decodeIfPresent(Bool.self, forKey: .parkOnOtherInput)) ?? false
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: K.self)
        try c.encode(version, forKey: .version)
        try c.encode(name, forKey: .name)
        try c.encode(method.rawValue, forKey: .method)
        try c.encode(triedMethods.map(\.rawValue), forKey: .triedMethods)
        try c.encode(inputs, forKey: .inputs)
        try c.encodeIfPresent(macInput, forKey: .macInput)
        try c.encode(identifiedAt, forKey: .identifiedAt)
        try c.encode(estimated, forKey: .estimated)
        try c.encodeIfPresent(capabilities, forKey: .capabilities)
        try c.encode(volume.rawValue, forKey: .volume)
        try c.encode(parkOnOtherInput, forKey: .parkOnOtherInput)
    }

    /// Ayarlar'daki liste: kaldırılmamış girişler
    var listedInputs: [MonitorInput] { inputs.filter { !$0.removed } }
    /// Paneldeki düğmeler: kaldırılmamış ve denenip çalışmadığı görülmemiş girişler (Bu Mac'inki hep var)
    var panelInputs: [MonitorInput] { inputs.filter { !$0.removed && ($0.test != .fails || $0.value == macInput) } }
    /// "Giriş ekle": monitörün bildirdiği ama kaldırılmış girişler
    var removedInputs: [MonitorInput] { inputs.filter(\.removed) }
    /// "Giriş ekle": profilde hiç olmayan tablo girişleri
    func missing(from catalog: [Int]) -> [Int] { catalog.filter { v in !inputs.contains { $0.value == v } } }

    /// Kaldır. Bu Mac'in girişi kaldırılamaz. Elle eklenen silinir (yeniden "Giriş ekle"de çıkar);
    /// monitörün bildirdiği işaretlenir (yeniden tanımlayınca geri gelmesin).
    mutating func remove(_ value: Int) -> Bool {
        guard value != macInput, let i = inputs.firstIndex(where: { $0.value == value }), !inputs[i].removed else { return false }
        if inputs[i].manual { inputs.remove(at: i) } else { inputs[i].removed = true }
        return true
    }

    /// Ekle: kaldırılmış olanı geri getir ya da yeni (denenmemiş) giriş ekle
    mutating func add(_ value: Int) -> Bool {
        if let i = inputs.firstIndex(where: { $0.value == value }) {
            guard inputs[i].removed else { return false }
            inputs[i].removed = false
            return true
        }
        guard (1...0xFF).contains(value) else { return false }
        var input = MonitorInput(value: value)
        input.manual = true
        inputs.append(input)
        return true
    }

    /// Bu Mac'in girişi listede kalır
    mutating func keepMacInput() {
        guard let m = macInput, let i = inputs.firstIndex(where: { $0.value == m }) else { return }
        inputs[i].removed = false
    }

    /// Mac'in kendi girişi hiçbir zaman "çalışmadı" / gizli kalmaz (4.5.0'daki hata bunu yapabiliyordu)
    mutating func repairMacInput() -> Bool {
        guard let m = macInput, let i = inputs.firstIndex(where: { $0.value == m }), inputs[i].test == .fails else { return false }
        inputs[i].test = .untested
        inputs[i].removed = false
        return true
    }

    /// Eski sürümden yükseltme; değiştiyse true
    mutating func migrate() -> Bool {
        guard version < MonitorProfile.currentVersion else { return false }
        _ = repairMacInput()
        // 2 → 3: "hidden" MonitorInput çözülürken "removed" olarak okundu; Bu Mac'in girişi yine de listede kalır
        keepMacInput()
        version = MonitorProfile.currentVersion
        return true
    }
}

struct Failable<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

/// Profiller UserDefaults'ta tek bir JSON sözlüğü olarak durur ("monitors.profiles")
final class MonitorProfileStore {
    static let key = "monitors.profiles"
    let defaults: UserDefaults

    init(defaults: UserDefaults) { self.defaults = defaults }

    private struct Envelope: Codable {
        var version: Int
        var profiles: [String: Failable<MonitorProfile>]
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: K.self)
            version = (try? c.decodeIfPresent(Int.self, forKey: .version)) ?? 1
            profiles = (try? c.decodeIfPresent([String: Failable<MonitorProfile>].self, forKey: .profiles)) ?? [:]
        }
        enum K: String, CodingKey { case version, profiles }
        func encode(to encoder: Encoder) throws {}
    }
    private struct Out: Encodable { let version: Int; let profiles: [String: MonitorProfile] }

    func load() -> [String: MonitorProfile] {
        guard let data = defaults.data(forKey: Self.key),
              let env = try? JSONDecoder().decode(Envelope.self, from: data) else { return [:] }
        var out = env.profiles.compactMapValues(\.value)
        var changed = false
        for k in out.keys where out[k]!.migrate() { changed = true }
        if changed { save(out) }
        return out
    }

    func save(_ profiles: [String: MonitorProfile]) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        if let data = try? enc.encode(Out(version: MonitorProfile.currentVersion, profiles: profiles)) {
            defaults.set(data, forKey: Self.key)
        }
    }
}

// MARK: - Tanımlama (otomatik kısım)

struct IdentifyOutcome {
    /// Monitör DDC'de hiçbir şey yanıtlamadı
    var silent: Bool
    var current: Int?
    var capabilities: CapabilitiesRead
    var parsed: ParsedCapabilities?
    var method: InputMethod
    var inputs: [Int]
    var estimated: Bool
}

enum InputIdentifier {
    /// Şu anki girişi oku, yetenekleri iste, listeyi kur. Sadece okur; hiçbir ayarı değiştirmez.
    static func run(_ t: DDCTransport, vendor: Int, product: Int) -> IdentifyOutcome {
        let cur = DDCOps.get(t, vcp: 0x60)
        let caps = DDCOps.readCapabilities(t)
        let parsed = caps.text.map(CapabilitiesParser.parse)
        var current: Int?
        if case .value(let c, _) = cur { current = c & 0xFF }     // ddcutil x60'ı düşük bayttan okur
        let silent = cur == .noReply && caps.status == .noReply
        var values = parsed?.plausibleInputs ?? InputCatalog.fallback
        let estimated = parsed?.plausibleInputs == nil
        var method = InputMethod.standard60
        if let c = current, MonitorQuirk.alternates(vendor: vendor, product: product).contains(.samsungHDMI),
           [0x05, 0x06].contains(c), !values.contains(c), values.contains(0x11) || values.contains(0x12) {
            method = .samsungHDMI
        }
        if let c = current.map({ method.normalize(read: $0, known: values) }) {
            current = c
            if (1...0xFF).contains(c), !values.contains(c) { values.append(c) }
        }
        return IdentifyOutcome(silent: silent, current: current, capabilities: caps, parsed: parsed,
                               method: method, inputs: values, estimated: estimated)
    }
}
