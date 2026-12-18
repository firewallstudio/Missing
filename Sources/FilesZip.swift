import Compression
import Foundation

// MARK: - En küçük ZIP okuyucu / yazıcı
//
// Excel (.xlsx) ve Word (.docx) dosyaları ZIP içinde XML'dir. Foundation'da ZIP okuyan herkese açık bir arayüz yok;
// burada yalnız bize gerekeni yapan küçük bir uygulama var: merkezi dizini okur, "stored" (0) ve "deflate" (8) girdileri
// açar; yazarken değişmeyen girdileri sıkıştırılmış hâliyle aynen kopyalar, değişenleri yeniden sıkıştırır.
// ZIP64 (4 GB'tan büyük) ve şifreli arşivler desteklenmez. Deflate için Compression çerçevesinin COMPRESSION_ZLIB'i
// (çıplak RFC 1951 akışı) kullanılır.

enum FilesZipError: Error { case notZip, unsupported, corrupt }

struct FilesZipEntry {
    let name: String
    let flags: UInt16
    let method: UInt16
    let modTime: UInt16
    let modDate: UInt16
    let crc: UInt32
    let compressedSize: Int
    let size: Int
    let localOffset: Int
}

final class FilesZipReader {
    let data: Data
    private(set) var entries: [FilesZipEntry] = []
    private var byName: [String: Int] = [:]

    convenience init(url: URL) throws {
        try self.init(data: Data(contentsOf: url, options: .mappedIfSafe))
    }

    init(data: Data) throws {
        self.data = data
        try parse()
    }

    func entry(_ name: String) -> FilesZipEntry? { byName[name].map { entries[$0] } }
    func contains(_ name: String) -> Bool { byName[name] != nil }

    /// Girdinin açılmış içeriği; yoksa nil
    func read(_ name: String) throws -> Data? {
        guard let e = entry(name) else { return nil }
        return try read(e)
    }

    func read(_ e: FilesZipEntry) throws -> Data {
        let raw = try compressed(e)
        switch e.method {
        case 0:
            return raw
        case 8:
            if e.size == 0 { return Data() }
            var out = Data(count: e.size)
            let n = out.withUnsafeMutableBytes { dst in
                raw.withUnsafeBytes { src in
                    compression_decode_buffer(dst.bindMemory(to: UInt8.self).baseAddress!, e.size,
                                              src.bindMemory(to: UInt8.self).baseAddress!, raw.count, nil, COMPRESSION_ZLIB)
                }
            }
            guard n == e.size else { throw FilesZipError.corrupt }
            return out
        default:
            throw FilesZipError.unsupported
        }
    }

    /// Girdinin arşivdeki (sıkıştırılmış) baytları: değişmeyen girdiyi yeniden sıkıştırmadan kopyalamak için
    func compressed(_ e: FilesZipEntry) throws -> Data {
        let o = e.localOffset
        guard o + 30 <= data.count, u32(o) == 0x04034b50 else { throw FilesZipError.corrupt }
        let start = o + 30 + Int(u16(o + 26)) + Int(u16(o + 28))
        guard start + e.compressedSize <= data.count else { throw FilesZipError.corrupt }
        return data.subdata(in: data.startIndex + start ..< data.startIndex + start + e.compressedSize)
    }

    // MARK: Ayrıştırma

    private func u16(_ i: Int) -> UInt16 {
        let b = data.startIndex + i
        return UInt16(data[b]) | UInt16(data[b + 1]) << 8
    }

    private func u32(_ i: Int) -> UInt32 {
        let b = data.startIndex + i
        return UInt32(data[b]) | UInt32(data[b + 1]) << 8 | UInt32(data[b + 2]) << 16 | UInt32(data[b + 3]) << 24
    }

    private func parse() throws {
        let n = data.count
        guard n >= 22 else { throw FilesZipError.notZip }
        // Merkezi dizinin sonu: sondan geriye (yorum en çok 65535 bayt)
        var eocd = -1
        var i = n - 22
        let lowest = max(0, n - 22 - 65535)
        while i >= lowest {
            if u32(i) == 0x06054b50 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { throw FilesZipError.notZip }
        let count = Int(u16(eocd + 10))
        let cdSize = Int(u32(eocd + 12))
        let cdOffset = Int(u32(eocd + 16))
        if count == 0xFFFF || cdOffset == 0xFFFF_FFFF || cdSize == 0xFFFF_FFFF { throw FilesZipError.unsupported }
        guard cdOffset + cdSize <= n else { throw FilesZipError.corrupt }
        var p = cdOffset
        var list: [FilesZipEntry] = []
        list.reserveCapacity(count)
        for _ in 0..<count {
            guard p + 46 <= n, u32(p) == 0x02014b50 else { throw FilesZipError.corrupt }
            let flags = u16(p + 8)
            if flags & 1 != 0 { throw FilesZipError.unsupported }   // şifreli
            let nameLen = Int(u16(p + 28)), extraLen = Int(u16(p + 30)), commentLen = Int(u16(p + 32))
            guard p + 46 + nameLen <= n else { throw FilesZipError.corrupt }
            let nameData = data.subdata(in: data.startIndex + p + 46 ..< data.startIndex + p + 46 + nameLen)
            let name = String(data: nameData, encoding: flags & 0x800 != 0 ? .utf8 : .isoLatin1)
                ?? String(decoding: nameData, as: UTF8.self)
            let csize = u32(p + 20), usize = u32(p + 24), off = u32(p + 42)
            if csize == 0xFFFF_FFFF || usize == 0xFFFF_FFFF || off == 0xFFFF_FFFF { throw FilesZipError.unsupported }
            list.append(FilesZipEntry(name: name, flags: flags, method: u16(p + 10), modTime: u16(p + 12), modDate: u16(p + 14),
                                      crc: u32(p + 16), compressedSize: Int(csize), size: Int(usize), localOffset: Int(off)))
            p += 46 + nameLen + extraLen + commentLen
        }
        entries = list
        for (k, e) in list.enumerated() where byName[e.name] == nil { byName[e.name] = k }
    }
}

struct FilesZipWriter {
    private var out = Data()
    private var central = Data()
    private var count = 0

    /// Yeni (ya da değişmiş) girdi: sıkıştırma kazandırmıyorsa olduğu gibi saklanır
    mutating func add(_ name: String, _ content: Data, date: Date = Date()) {
        let (time, day) = Self.dosTime(date)
        var method: UInt16 = 0
        var body = content
        if content.count > 64, let packed = Self.deflate(content), packed.count < content.count {
            method = 8
            body = packed
        }
        write(name: name, flags: 0, method: method, time: time, date: day, crc: Self.crc32(content),
              compressed: body, size: content.count)
    }

    /// Değişmeyen girdi: sıkıştırılmış baytlarıyla aynen
    mutating func copy(_ e: FilesZipEntry, from reader: FilesZipReader) throws {
        let body = try reader.compressed(e)
        // Bit 3 (boyutlar sonradan) temizlenir: boyutları yerel başlığa biz yazıyoruz; bit 11 (UTF-8 ad) korunur
        write(name: e.name, flags: e.flags & 0x800, method: e.method, time: e.modTime, date: e.modDate, crc: e.crc,
              compressed: body, size: e.size)
    }

    mutating func finish() -> Data {
        var d = out
        let cdOffset = d.count
        d.append(central)
        d.append(le32(0x06054b50))
        d.append(le16(0)); d.append(le16(0))
        d.append(le16(UInt16(count))); d.append(le16(UInt16(count)))
        d.append(le32(UInt32(central.count)))
        d.append(le32(UInt32(cdOffset)))
        d.append(le16(0))
        return d
    }

    private mutating func write(name: String, flags: UInt16, method: UInt16, time: UInt16, date: UInt16, crc: UInt32,
                                compressed: Data, size: Int) {
        let nameData = Data(name.utf8)
        let utf8 = name.unicodeScalars.contains { $0.value > 127 }
        let f = flags | (utf8 ? 0x800 : 0)
        let offset = out.count
        var h = Data()
        h.append(le32(0x04034b50))
        h.append(le16(20)); h.append(le16(f)); h.append(le16(method))
        h.append(le16(time)); h.append(le16(date))
        h.append(le32(crc)); h.append(le32(UInt32(compressed.count))); h.append(le32(UInt32(size)))
        h.append(le16(UInt16(nameData.count))); h.append(le16(0))
        h.append(nameData)
        out.append(h)
        out.append(compressed)

        var c = Data()
        c.append(le32(0x02014b50))
        c.append(le16(20)); c.append(le16(20)); c.append(le16(f)); c.append(le16(method))
        c.append(le16(time)); c.append(le16(date))
        c.append(le32(crc)); c.append(le32(UInt32(compressed.count))); c.append(le32(UInt32(size)))
        c.append(le16(UInt16(nameData.count))); c.append(le16(0)); c.append(le16(0))
        c.append(le16(0)); c.append(le16(0)); c.append(le32(0))
        c.append(le32(UInt32(offset)))
        c.append(nameData)
        central.append(c)
        count += 1
    }

    private func le16(_ v: UInt16) -> Data { Data([UInt8(v & 0xFF), UInt8(v >> 8)]) }
    private func le32(_ v: UInt32) -> Data { Data([UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8(v >> 24)]) }

    static func deflate(_ d: Data) -> Data? {
        let cap = d.count + d.count / 2 + 1024
        var out = Data(count: cap)
        let n = out.withUnsafeMutableBytes { dst in
            d.withUnsafeBytes { src in
                compression_encode_buffer(dst.bindMemory(to: UInt8.self).baseAddress!, cap,
                                          src.bindMemory(to: UInt8.self).baseAddress!, d.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard n > 0 else { return nil }
        out.count = n
        return out
    }

    static func dosTime(_ date: Date) -> (UInt16, UInt16) {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let time = UInt16((c.hour ?? 0) << 11 | (c.minute ?? 0) << 5 | (c.second ?? 0) / 2)
        let day = UInt16(max(0, (c.year ?? 1980) - 1980) << 9 | (c.month ?? 1) << 5 | (c.day ?? 1))
        return (time, day)
    }

    private static let table: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = c & 1 != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func crc32(_ d: Data) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        d.withUnsafeBytes { buf in
            for b in buf.bindMemory(to: UInt8.self) { c = table[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        }
        return c ^ 0xFFFF_FFFF
    }
}
