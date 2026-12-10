import Cocoa
import Carbon
import SwiftUI

// MARK: - Değiştirilebilir genel kısayollar
//
// Kısayollar sayfasında sağ tıkla değiştirilen ya da kapatılan genel kısayollar. Tuş dinleyicileri her olayda
// buraya sorar: değişiklik hemen geçerli olur, hiçbir şey kaydedilip önbelleğe alınmaz.
//
// Kapalı durumu, özelliğin var olan bayrağında tutulur (Ayarlar'daki anahtarla aynı durum, ikinci bir kaynak yok):
// ⌘⇧3/4/5/6 → capture.key.*, ⌘⇧< → keepAwake.key, ⌘" → files.tabSwitcher, ⌘Tab / ⌥Tab → cmd/opt.enabled,
// ses → hotkey.enabled. Yalnız ⌘< ve ⌘Space'in kendine ait bir bayrağı yok (tile.enabled ve fileSearch.enabled
// özelliğin kendisi: menü çubuğu düğmeleri de onlara bağlı); bu ikisinin "kapalı"sı burada, "shortcuts.bindings"te.
//
// Değiştirilmemiş kısayol bugünkü eşleştiriciyle tanınır (klavye düzenine bağlı "<" ve " dahil, birebir aynı).
// Kaydedilen kısayol basılabilir bir tuşsa karakteriyle (düzen değişse de tuşun üstündeki harf), değilse tuş koduyla eşleşir.
//
// macOS'un kendi kısayolu (⌘⇧3, ⌘<, Spotlight…) yalnızca Missing'in açık bir kısayolu tam o tuşu kullanırken kapatılır:
// `nativeIDsToDisable` saf fonksiyonu karar verir, çağrı ExtraKeys / Switcher'da kalır.

/// ⌘ ⇧ ⌥ ⌃ (Caps Lock ve fn sayılmaz)
struct KeyMods: OptionSet, Codable, Hashable {
    let rawValue: Int
    init(rawValue: Int) { self.rawValue = rawValue }

    static let cmd = KeyMods(rawValue: 1)
    static let shift = KeyMods(rawValue: 2)
    static let opt = KeyMods(rawValue: 4)
    static let ctrl = KeyMods(rawValue: 8)

    init(_ f: CGEventFlags) {
        var m: KeyMods = []
        if f.contains(.maskCommand) { m.insert(.cmd) }
        if f.contains(.maskShift) { m.insert(.shift) }
        if f.contains(.maskAlternate) { m.insert(.opt) }
        if f.contains(.maskControl) { m.insert(.ctrl) }
        self = m
    }

    init(_ f: NSEvent.ModifierFlags) {
        var m: KeyMods = []
        if f.contains(.command) { m.insert(.cmd) }
        if f.contains(.shift) { m.insert(.shift) }
        if f.contains(.option) { m.insert(.opt) }
        if f.contains(.control) { m.insert(.ctrl) }
        self = m
    }

    /// Sayfadaki sıra: ⌘ ⌥ ⌃ ⇧ (⌘⇧3 gibi)
    var caps: [String] {
        var out: [String] = []
        if contains(.cmd) { out.append("⌘") }
        if contains(.opt) { out.append("⌥") }
        if contains(.ctrl) { out.append("⌃") }
        if contains(.shift) { out.append("⇧") }
        return out
    }
}

/// Bir tuş basışı: kod, değiştiriciler ve geçerli klavye düzeninde yazdığı karakterler
struct KeyInput: Equatable {
    var code: Int64
    var mods: KeyMods
    /// Değiştiricisiz karakter (Türkçe Q'da "<" tuşu ⇧ ile de "<")
    var plain: String?
    /// ⇧ dahil karakter (ABD'de ⇧, → "<")
    var ignoring: String?

    init(code: Int64, mods: KeyMods, plain: String? = nil, ignoring: String? = nil) {
        self.code = code
        self.mods = mods
        self.plain = plain
        self.ignoring = ignoring ?? plain
    }

    /// Tuş yakalayıcıdan gelen keyDown (yalnız tuş olaylarında çağrılır)
    static func from(_ event: CGEvent) -> KeyInput {
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        let ns = NSEvent(cgEvent: event)
        let isKey = ns?.type == .keyDown || ns?.type == .keyUp
        return KeyInput(code: code, mods: KeyMods(event.flags),
                        plain: isKey ? ns?.characters(byApplyingModifiers: []) : nil,
                        ignoring: isKey ? ns?.charactersIgnoringModifiers : nil)
    }

    static func from(_ e: NSEvent) -> KeyInput {
        let isKey = e.type == .keyDown || e.type == .keyUp
        return KeyInput(code: Int64(e.keyCode), mods: KeyMods(e.modifierFlags),
                        plain: isKey ? e.characters(byApplyingModifiers: []) : nil,
                        ignoring: isKey ? e.charactersIgnoringModifiers : nil)
    }
}

/// Kullanıcının seçtiği tuş birleşimi
struct ShortcutCombo: Codable, Hashable {
    var code: Int64
    var mods: KeyMods
    /// Basılabilir tuşun değiştiricisiz karakteri (küçük harf): düzen değişince de üstünde yazan tuşla eşleşir
    var char: String?
    /// Tuşun adı ("K", "Space", "F5")
    var key: String

    var caps: [String] { mods.caps + [key] }
    var symbols: String { caps.joined() }

    func matches(_ k: KeyInput) -> Bool {
        guard k.mods == mods else { return false }
        if let char, let p = k.plain?.lowercased(), !p.isEmpty { return p == char }
        return k.code == code
    }

    /// Çakışma denetimi için bu birleşimin bir basışı
    var input: KeyInput { KeyInput(code: code, mods: mods, plain: char, ignoring: char) }

    /// Kaydedicide basılan tuştan
    static func recorded(_ k: KeyInput) -> ShortcutCombo {
        let ch = k.plain.flatMap { printable($0) ? $0.lowercased() : nil }
        let name = specialNames[k.code] ?? ch.map { $0.uppercased() } ?? "#\(k.code)"
        return ShortcutCombo(code: k.code, mods: k.mods, char: specialNames[k.code] == nil ? ch : nil, key: name)
    }

    private static func printable(_ s: String) -> Bool {
        guard s.count == 1, let u = s.unicodeScalars.first else { return false }
        if u.value < 0x21 || u.value == 0x7F { return false }          // boşluk ve denetim karakterleri
        if (0xF700...0xF8FF).contains(u.value) { return false }       // ok ve F tuşları
        return true
    }

    /// Karakteri olmayan (ya da karakteriyle gösterilmeyen) tuşlar; sayfadaki yazımla aynı
    static let specialNames: [Int64: String] = [
        49: "Space", 36: "↩", 76: "⌤", 48: "Tab", 51: "⌫", 117: "⌦", 53: "Esc",
        123: "←", 124: "→", 125: "↓", 126: "↑", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
        106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]
}

/// Değiştirilebilen ya da kapatılabilen genel kısayollar
enum ShortcutID: String, CaseIterable, Codable {
    case screen, area, video, scroll, tile, fileSearch, keepAwake, filesTabs, cmdTab, optTab, audio

    enum Kind { case recordable, toggleOnly, audioChord }

    /// ⌘Tab / ⌥Tab: profil, değiştirici tuşa ve Tab'a bağlı (⌘ bırakınca seç, ⇧Tab geri); yalnız aç / kapa.
    /// Ses: iki sabit dokunuş (⌘⇧ ya da ⌘⇪) arasında seçim ve aç / kapa.
    var kind: Kind {
        switch self {
        case .cmdTab, .optTab: return .toggleOnly
        case .audio: return .audioChord
        default: return .recordable
        }
    }

    var demo: ShortcutDemo {
        switch self {
        case .screen: return .shot
        case .area: return .area
        case .video: return .record
        case .scroll: return .scroll
        case .tile: return .tile
        case .fileSearch: return .search
        case .keepAwake: return .awake
        case .filesTabs: return .filesTabs
        case .cmdTab: return .switcher
        case .optTab: return .preview
        case .audio: return .audio
        }
    }

    var title: String { demo.title }

    /// Bugünkü tuşlar, bugünkü yazımıyla
    var defaultCaps: [String] {
        switch self {
        case .screen: return ["⌘", "⇧", "3"]
        case .area: return ["⌘", "⇧", "4"]
        case .video: return ["⌘", "⇧", "5"]
        case .scroll: return ["⌘", "⇧", "6"]
        case .tile: return ["⌘", "<"]
        case .fileSearch: return ["⌘", "Space"]
        case .keepAwake: return ["⌘", "⇧", "<"]
        case .filesTabs: return ["⌘", ShortcutKeys.grave]
        case .cmdTab: return ["⌘", "Tab"]
        case .optTab: return ["⌥", "Tab"]
        case .audio: return ShortcutKeys.audio
        }
    }

    /// Varsayılanın tek bir basışı (çakışma ve macOS kısayolu kararı için; tanıma bugünkü eşleştiriciyle)
    var defaultCombo: ShortcutCombo {
        switch self {
        case .screen: return ShortcutCombo(code: 20, mods: [.cmd, .shift], char: "3", key: "3")
        case .area: return ShortcutCombo(code: 21, mods: [.cmd, .shift], char: "4", key: "4")
        case .video: return ShortcutCombo(code: 23, mods: [.cmd, .shift], char: "5", key: "5")
        case .scroll: return ShortcutCombo(code: 22, mods: [.cmd, .shift], char: "6", key: "6")
        case .tile: return ShortcutCombo(code: 50, mods: .cmd, char: "<", key: "<")
        case .fileSearch: return ShortcutCombo(code: 49, mods: .cmd, char: nil, key: "Space")
        case .keepAwake: return ShortcutCombo(code: 50, mods: [.cmd, .shift], char: "<", key: "<")
        case .filesTabs:
            let ansi = KBGetLayoutType(Int16(LMGetKbdType())) == kKeyboardANSI
            return ShortcutCombo(code: ansi ? 50 : 10, mods: .cmd, char: ansi ? "`" : "\"", key: ShortcutKeys.grave)
        case .cmdTab: return ShortcutCombo(code: 48, mods: .cmd, char: nil, key: "Tab")
        case .optTab: return ShortcutCombo(code: 48, mods: .opt, char: nil, key: "Tab")
        case .audio: return ShortcutCombo(code: -1, mods: [.cmd], char: nil, key: ShortcutKeys.audio.last ?? "⇧")
        }
    }

    /// Kaydedilmiş ayardan bağımsız sıra: ilk eşleşen kazanır (bugünkü ExtraKeys sırası)
    static let extraKeysOrder: [ShortcutID] = [.keepAwake, .screen, .area, .video, .scroll, .fileSearch, .tile]
}

/// Bir kısayolun kayıtlı hali (yoksa varsayılan ve açık)
struct ShortcutRecord: Codable, Equatable {
    /// nil: varsayılan tuşlar
    var combo: ShortcutCombo?
    /// Yalnız kendi bayrağı olmayanlar için (⌘<, ⌘Space)
    var off: Bool?

    init(combo: ShortcutCombo? = nil, off: Bool? = nil) {
        self.combo = combo
        self.off = off
    }

    var isEmpty: Bool { combo == nil && off != true }
}

/// Kaydedicinin itirazı
enum ShortcutProblem: Equatable {
    case needsModifier
    case reserved
    case taken(ShortcutID)

    var text: String {
        switch self {
        case .needsModifier: return L("⌘ ya da ⌃ ekle")
        case .reserved: return L("macOS bu kısayolu kullanıyor")
        case .taken(let other): return L("Kullanımda: %@", other.title)
        }
    }
}

/// Sayfa yeniden çizilsin diye
final class ShortcutBindingsObserver: ObservableObject {
    @Published private(set) var revision = 0
    func bump() { revision += 1 }
}

enum ShortcutBindings {
    static let defaultsKey = "shortcuts.bindings"
    /// Denemelerde ayrı bir alan verilir
    nonisolated(unsafe) static var defaults: UserDefaults = .standard
    /// Kaydedici açıkken tuş yakalayıcı hiçbir şeyi yutmaz (⌘⇧3 gibi tuşlar kaydediciye ulaşsın).
    /// Son güvenlik: kaydedici kapanmayı kaçırsa da süre dolunca kısayollar yeniden çalışır.
    static var isRecording: Bool {
        get { recordingUntil.map { $0 > Date() } ?? false }
        set { recordingUntil = newValue ? Date().addingTimeInterval(recordingLimit) : nil }
    }
    nonisolated(unsafe) static var recordingUntil: Date?
    /// Kaydedici en fazla bu kadar boş bekler (her tuşta yeniden başlar)
    static let recordingLimit: TimeInterval = 30

    static let didChange = Notification.Name("ShortcutBindings.didChange")
    static let observer = ShortcutBindingsObserver()

    // MARK: Kayıt

    /// Kayıt bundan büyükse hiç okunmaz, varsayılanlar geçerli (gerçek bir kayıt 1 KB'ı geçmez)
    static let maxBytes = 16 * 1024

    /// Çözülmüş ve denetlenmiş kayıt: her tuş basışında JSON yeniden çözülmesin. Herhangi bir ayar yazılınca
    /// (UserDefaults.didChangeNotification; içe aktarma anahtarı doğrudan yazabilir) yalnız "kirli" işaretlenir;
    /// sonraki okumada kayıtlı veri son çözülenle karşılaştırılır, aynıysa yeniden çözülmez.
    private static let cacheLock = NSLock()
    nonisolated(unsafe) private static var cache: [ShortcutID: ShortcutRecord]?
    nonisolated(unsafe) private static var cacheRaw: Data?
    nonisolated(unsafe) private static var dirty = true
    nonisolated(unsafe) private static var watchingDefaults = false
    /// Denemeler için: JSON kaç kez çözüldü
    nonisolated(unsafe) static var decodeCount = 0

    static func invalidateCache() {
        cacheLock.lock(); dirty = true; cacheLock.unlock()
    }

    private static func watchDefaults() {
        guard !watchingDefaults else { return }
        watchingDefaults = true
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: nil) { _ in
            invalidateCache()
        }
    }

    static func load() -> [ShortcutID: ShortcutRecord] {
        cacheLock.lock()
        if !watchingDefaults { watchDefaults() }
        if !dirty, let c = cache { cacheLock.unlock(); return c }
        dirty = false
        cacheLock.unlock()
        let raw = defaults.data(forKey: defaultsKey)
        cacheLock.lock()
        if let c = cache, raw == cacheRaw { cacheLock.unlock(); return c }
        cacheLock.unlock()
        let m = raw.map { validated(decode($0)) } ?? [:]
        cacheLock.lock(); cache = m; cacheRaw = raw; cacheLock.unlock()
        return m
    }

    /// Gevşek çözüm: bilinmeyen ve değiştirilemeyen kimlikler, bozuk kayıtlar, sınırı aşan veri atılır
    private static func decode(_ data: Data) -> [ShortcutID: ShortcutRecord] {
        guard data.count <= maxBytes else { return [:] }
        decodeCount += 1
        guard let raw = try? JSONDecoder().decode([String: Lenient].self, from: data) else { return [:] }
        var out: [ShortcutID: ShortcutRecord] = [:]
        for (k, v) in raw {
            guard let id = ShortcutID(rawValue: k), let r = v.record, id.kind == .recordable else { continue }
            out[id] = r
        }
        return out
    }

    /// Kaydedicinin reddedeceği birleşimler yüklenirken de atılır (kimlik varsayılana döner):
    /// ⌘ / ⌃'siz, sabit listede ayrılmış ya da aynı birleşimi daha önce alan bir başkası varsa. Ayarlardan bağımsızdır;
    /// macOS'un kısayol tablosu burada okunmaz (tuş yolunda hiç okunmaz): ona kaydederken ve içe aktarırken bakılır.
    /// Sıra sabit: ShortcutID.allCases; iki özel birleşim çakışırsa ilki kalır. Özel birleşim ile bir başkasının
    /// VARSAYILANI çakışırsa özel olan kalır, varsayılanı tutulan kısayol "engelli" sayılır (blockedBy).
    static func validated(_ map: [ShortcutID: ShortcutRecord]) -> [ShortcutID: ShortcutRecord] {
        var out = map
        var taken: [(ShortcutID, ShortcutCombo)] = []
        for id in ShortcutID.allCases {
            guard var r = out[id], let c = r.combo else { continue }
            let k = c.input
            var bad = c.mods.intersection([.cmd, .ctrl]).isEmpty || c.key.isEmpty || isReservedStatic(k, for: id)
            if !bad {
                for (_, o) in taken where o.matches(k) || c.matches(o.input) { bad = true }
                if id == .filesTabs, !c.mods.contains(.shift) {
                    var b = k; b.mods.insert(.shift)
                    for (_, o) in taken where o.matches(b) { bad = true }
                }
            }
            if bad { r.combo = nil; out[id] = r.isEmpty ? nil : r } else { taken.append((id, c)) }
        }
        return out
    }

    /// İçe aktarılan ayar için: yalnız bilinen, değiştirilebilen kimlikler ve geçerli, ayrılmamış, çakışmayan
    /// birleşimler kalır; düzenli JSON. Hiçbir şey kalmazsa ya da veri sınırı aşıyorsa nil.
    static func sanitized(_ data: Data) -> Data? {
        guard data.count <= maxBytes else { return nil }
        let table = systemHotkeys()
        var m = validated(decode(data))
        for (id, r) in m {
            if let c = r.combo, isReserved(c.input, for: id, table: table) { var r2 = r; r2.combo = nil; m[id] = r2 }
        }
        m = m.filter { !$0.value.isEmpty }
        guard !m.isEmpty else { return nil }
        return encode(m)
    }

    private static func encode(_ m: [ShortcutID: ShortcutRecord]) -> Data? {
        let raw = Dictionary(uniqueKeysWithValues: m.map { ($0.key.rawValue, $0.value) })
        let enc = JSONEncoder()
        enc.outputFormatting = .sortedKeys
        return try? enc.encode(raw)
    }

    static func save(_ map: [ShortcutID: ShortcutRecord]) {
        let clean = map.filter { !$0.value.isEmpty }
        if clean.isEmpty { defaults.removeObject(forKey: defaultsKey) }
        else if let data = encode(clean) { defaults.set(data, forKey: defaultsKey) }
        invalidateCache()
    }

    /// Bozuk tek bir kayıt ötekileri düşürmesin
    private struct Lenient: Decodable {
        let record: ShortcutRecord?
        init(from decoder: Decoder) throws {
            let r = try? ShortcutRecord(from: decoder)
            // Geçersiz tuş birleşimi (değiştiricisiz ya da boş) yok sayılır
            if let c = r?.combo, c.mods.intersection([.cmd, .ctrl]).isEmpty || c.key.isEmpty {
                record = ShortcutRecord(combo: nil, off: r?.off)
            } else {
                record = r
            }
        }
    }

    static func record(_ id: ShortcutID) -> ShortcutRecord { load()[id] ?? ShortcutRecord() }

    /// Kullanıcının tuşları (nil: varsayılan)
    static func custom(_ id: ShortcutID) -> ShortcutCombo? { id.kind == .recordable ? record(id).combo : nil }

    static func setCustom(_ id: ShortcutID, _ combo: ShortcutCombo?) {
        guard id.kind == .recordable else { return }
        var m = load()
        var r = m[id] ?? ShortcutRecord()
        r.combo = combo
        m[id] = r
        save(m)
        changed()
    }

    /// Şu anki tuşlar (çakışma ve macOS kısayolu kararı için)
    static func combo(_ id: ShortcutID) -> ShortcutCombo { custom(id) ?? id.defaultCombo }

    /// Sayfada, sahnede, panelde yazılacak tuşlar
    static func caps(_ id: ShortcutID) -> [String] { custom(id)?.caps ?? id.defaultCaps }

    /// Başka dosyalardaki yazılar için: "⌘⇧3". Kısayol kapalıysa "" (ölü bir kısayol yazılmasın; isOff(_:) ile bak)
    static func symbols(for id: ShortcutID) -> String { isOff(id) ? "" : caps(id).joined() }

    /// Kapalı olsa da şu anki tuşlar ("⌘⇧3"): yalnız tuşu her durumda adlandırması gereken yazılar için
    static func currentSymbols(for id: ShortcutID) -> String { caps(id).joined() }

    // MARK: Açık / kapalı (var olan bayraklar)

    /// Kısayolun özelliği açık mı (kısayolun kendi aç / kapa'sı hariç)
    static func featureOn(_ id: ShortcutID) -> Bool {
        switch id {
        case .screen, .area, .video, .scroll: return CaptureSettings.enabled
        case .tile: return TileSettings.enabled
        case .fileSearch: return FileSearchSettings.enabled
        case .keepAwake: return KeepAwakeSettings.enabled
        case .filesTabs: return FilesSettings.enabled
        case .cmdTab, .optTab, .audio: return true
        }
    }

    static func isOff(_ id: ShortcutID) -> Bool {
        switch id {
        case .screen: return !CaptureSettings.screenKey
        case .area: return !CaptureSettings.areaKey
        case .video: return !CaptureSettings.videoKey
        case .scroll: return !CaptureSettings.scrollKey
        case .keepAwake: return !KeepAwakeSettings.key
        case .filesTabs: return !FilesSettings.tabSwitcherEnabled
        case .cmdTab: return !Profile.cmd.enabled
        case .optTab: return !Profile.opt.enabled
        case .audio: return !DeviceStore.shared.hotkeyEnabled
        case .tile, .fileSearch: return record(id).off == true
        }
    }

    /// Özelliği açık, kısayolu kapalı değil ve tuşları başka bir kısayolda değil
    static func isActive(_ id: ShortcutID) -> Bool { featureOn(id) && !isOff(id) && blockedBy(id) == nil }

    /// Varsayılan tuşları, kapalı olmayan başka bir kısayola özel olarak verilmiş mi (ör. ⌘⇧4 ekran görüntüsüne
    /// verildi, ekran alıntısı sonra Ayarlar'dan açıldı). Kural sabit: kaydedilmiş özel birleşim varsayılanı yener;
    /// engellenen kısayol hiçbir şeyi tetiklemez, sayfada "Kullanımda: …" görünür. Özel birleşimler kendi aralarında
    /// çakışamaz (kaydedici ve yükleme denetimi).
    static func blockedBy(_ id: ShortcutID) -> ShortcutID? {
        guard id.kind == .recordable, custom(id) == nil, !isOff(id) else { return nil }
        let d = id.defaultCombo.input
        for other in ShortcutID.allCases where other != id && other.kind == .recordable {
            // Yalnız etkin bir kısayol engeller: özelliği kapalıysa tuşları serbest (Missing'inki çalışır)
            guard let c = custom(other), featureOn(other), !isOff(other) else { continue }
            if matchesDefault(id, c.input, viaTap: false) || c.matches(d) { return other }
            if id == .filesTabs { var b = d; b.mods.insert(.shift); if c.matches(b) { return other } }
        }
        return nil
    }

    /// Bu kısayolun şu anki tuşlarını kim tutuyor (Ayarlar'daki anahtar açılınca gösterilecek); nil: kimse
    static func conflict(for id: ShortcutID) -> ShortcutID? { blockedBy(id) }

    /// Kısayolu aç / kapat: varsa var olan bayrağa yazar (Ayarlar'daki anahtarla aynı durum)
    @MainActor static func setOff(_ id: ShortcutID, _ off: Bool, model: SettingsModel?) {
        switch id {
        case .screen: CaptureSettings.screenKey = !off; model?.onShortcutsChanged()
        case .area: CaptureSettings.areaKey = !off; model?.onShortcutsChanged()
        case .video: CaptureSettings.videoKey = !off; model?.onShortcutsChanged()
        case .scroll: CaptureSettings.scrollKey = !off; model?.onShortcutsChanged()
        case .keepAwake: KeepAwakeSettings.key = !off
        case .filesTabs: FeatureID.filesTabSwitcher.set(!off, model: model)
        case .cmdTab: FeatureID.cmdTab.set(!off, model: model)
        case .optTab: FeatureID.optTab.set(!off, model: model)
        case .audio: FeatureID.audioHotkey.set(!off, model: model)
        case .tile, .fileSearch:
            var m = load()
            var r = m[id] ?? ShortcutRecord()
            r.off = off ? true : nil
            m[id] = r
            save(m)
            model?.onShortcutsChanged()
        }
        changed()
    }

    /// Ses kısayolu: ⌘⇧ ya da ⌘⇪
    @MainActor static func setAudioChoice(_ c: HotkeyChoice, model: SettingsModel?) {
        DeviceStore.shared.hotkeyChoice = c
        model?.onHotkeyChanged()
        changed()
    }

    /// Kaydedicide basılan tuşlar bu kısayolun oldu (varsayılanla aynıysa varsayılana döner); kapalıysa açılır
    @MainActor static func assign(_ k: KeyInput, to id: ShortcutID, model: SettingsModel?) {
        let isDefault = matchesDefault(id, k, viaTap: false)
        setCustom(id, isDefault ? nil : ShortcutCombo.recorded(k))
        if isOff(id) { setOff(id, false, model: model) }
    }

    /// Ayar değişti: sayfa yeniden çizilir, tuş dinleyicileri macOS kısayollarını yeniden uygular
    static func changed() {
        invalidateCache()
        observer.bump()
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    // MARK: Eşleştirme

    /// Bugünkü eşleştiriciler (değiştirilmemiş kısayol). viaTap: ⌘" tuş yakalayıcıda yalnız tuş koduyla bakılır (bugünkü gibi)
    static func matchesDefault(_ id: ShortcutID, _ k: KeyInput, viaTap: Bool = true) -> Bool {
        let cs: KeyMods = [.cmd, .shift]
        switch id {
        case .screen: return k.mods == cs && k.code == 20
        case .area: return k.mods == cs && k.code == 21
        case .video: return k.mods == cs && k.code == 23
        case .scroll: return k.mods == cs && k.code == 22
        // Türkçe Q'da "<" tuşu (⇧ ile ">" olur), ABD düzeninde ⇧+virgül
        case .keepAwake: return k.mods == cs && (k.plain == "<" || k.ignoring == "<")
        case .tile: return k.mods == .cmd && k.ignoring == "<"
        case .fileSearch: return k.mods == .cmd && k.code == 49
        case .filesTabs:
            return (k.mods == .cmd || k.mods == cs) && FilesTabSwitcher.isSwitchKey(k.code, chars: viaTap ? nil : k.ignoring)
        case .cmdTab: return k.mods == .cmd && k.code == 48
        case .optTab: return k.mods == .opt && k.code == 48
        case .audio: return false
        }
    }

    /// Basış bu kısayolu tetikler mi (açık / kapalıya bakmaz). ⌘": ⇧'li hali geri gider
    static func matches(_ id: ShortcutID, _ k: KeyInput, viaTap: Bool = true) -> Bool {
        guard let c = custom(id) else { return matchesDefault(id, k, viaTap: viaTap) }
        if c.matches(k) { return true }
        if id == .filesTabs, !c.mods.contains(.shift), k.mods.contains(.shift) {
            var plain = k
            plain.mods.remove(.shift)
            return c.matches(plain)
        }
        return false
    }

    /// ⌘" sekme değiştirici: nil eşleşmedi, değilse geri mi
    static func filesTabsMatch(_ k: KeyInput, viaTap: Bool) -> Bool? {
        guard matches(.filesTabs, k, viaTap: viaTap), blockedBy(.filesTabs) == nil else { return nil }
        if let c = custom(.filesTabs) { return !c.mods.contains(.shift) && k.mods.contains(.shift) }
        return k.mods.contains(.shift)
    }

    /// ⌘" değiştiricisinde basılı tutulan değiştiriciler (bırakılınca seçilen sekmeye geçilir)
    static var filesTabsHold: KeyMods {
        let m = (custom(.filesTabs)?.mods ?? .cmd).subtracting(.shift)
        return m.isEmpty ? .cmd : m
    }

    /// Sayfadaki "Önceki sekmeyi seç" satırının tuşları (⇧'li kısayolda geri yok)
    static var filesTabsBackCaps: [String]? {
        guard let c = custom(.filesTabs) else { return ["⌘", "⇧", ShortcutKeys.grave] }
        if c.mods.contains(.shift) { return nil }
        var b = c
        b.mods.insert(.shift)
        return b.caps
    }

    // MARK: Kurallar

    /// Değiştirilemeyen birleşimler: macOS'un ve hemen her uygulamanın kullandıkları
    static func isReservedStatic(_ k: KeyInput, for target: ShortcutID) -> Bool {
        let m = k.mods
        if k.code == 48 || k.code == 53 { return true }                          // Tab (pencere değiştiriciler), Esc
        if k.code == 49 {
            if target != .fileSearch && (m == .cmd || m == [.cmd, .opt]) { return true }   // Spotlight, Finder araması
            if m.contains(.ctrl) && !m.contains(.cmd) { return true }                       // giriş kaynağı
        }
        if [123, 124, 125, 126].contains(k.code) && m == .ctrl { return true }  // Mission Control, masaüstleri
        if (k.code == 51 || k.code == 117) && m == .cmd { return true }          // Çöp Sepetine taşı
        guard let ch = k.plain?.lowercased(), ch.count == 1 else { return false }
        if m == .cmd && "qwcvxzasophmntf,.".contains(ch) { return true }
        if m == [.cmd, .shift] && "zq".contains(ch) { return true }              // yinele, oturumu kapat
        if m == [.cmd, .ctrl] && "qf".contains(ch) { return true }               // ekranı kilitle, tam ekran
        return false
    }

    /// Ayrılmış mı: sabit liste ya da macOS'un açık bir kısayolu (Sistem Ayarları › Klavye Kısayolları).
    /// Missing'in kendi yönettiği macOS kısayolları (⌘⇧3/4/5/6, ⌘<, Spotlight, ⌘Tab) sayılmaz: onları
    /// Missing'in bir kısayolu kullandıkça Missing kapatır (nativeIDsToDisable).
    /// Kaydedicinin kararı: tablo bir kayıt oturumu boyunca bir kez okunur (recordingTable)
    static func isReserved(_ k: KeyInput, for target: ShortcutID) -> Bool {
        isReserved(k, for: target, table: recordingTable())
    }

    /// Kurallar: (1) sabit liste; (2) tablodaki AÇIK bir macOS kısayolu, Missing'in yönettikleri hariç;
    /// (3) bilinen macOS kısayolları (fallbackSystemCombos) tablo o kimliği açıkça KAPALI göstermedikçe ayrılmıştır
    /// (tablo yoksa ya da varsayılan kaydı içermiyorsa da). Kimliği bilinmeyen (⌃⌘Space) her zaman ayrılmıştır.
    static func isReserved(_ k: KeyInput, for target: ShortcutID, table: [SystemHotkey]?) -> Bool {
        if isReservedStatic(k, for: target) { return true }
        let managed: Set<Int> = [1, 2, 27, 28, 30, 64, 181, 184]
        if let table, table.contains(where: { $0.enabled && !managed.contains($0.id) && $0.code == k.code && $0.mods == k.mods }) {
            return true
        }
        for f in fallbackSystemCombos where f.code == k.code && f.mods == k.mods {
            guard let id = f.id else { return true }
            let disabled = table?.contains { $0.id == id && !$0.enabled } ?? false
            if !disabled { return true }
        }
        return false
    }

    /// macOS'un bir kısayolu: kimlik, tuş kodu, değiştiriciler, açık mı
    struct SystemHotkey: Equatable {
        let id: Int
        let code: Int64
        let mods: KeyMods
        var enabled = true
    }

    /// Bilinen macOS kısayolları (kimlik: AppleSymbolicHotKeys): 184 değil 29 ⌃⌘⇧3 ve 31 ⌃⌘⇧4 (panoya ekran
    /// görüntüsü), 65 ⌥⌘Space (Finder araması), 52 ⌥⌘D (Dock'u gizle), 98 ⌘⇧/ (Yardım menüsü);
    /// ⌃⌘Space (karakter görüntüleyici) tabloda değil: kimliksiz, her zaman ayrılmış
    struct KnownCombo { let id: Int?; let code: Int64; let mods: KeyMods }
    static let fallbackSystemCombos: [KnownCombo] = [
        KnownCombo(id: 29, code: 20, mods: [.cmd, .shift, .ctrl]),
        KnownCombo(id: 31, code: 21, mods: [.cmd, .shift, .ctrl]),
        KnownCombo(id: nil, code: 49, mods: [.cmd, .ctrl]),
        KnownCombo(id: 65, code: 49, mods: [.cmd, .opt]),
        KnownCombo(id: 52, code: 2, mods: [.cmd, .opt]),
        KnownCombo(id: 98, code: 44, mods: [.cmd, .shift]),
    ]

    /// macOS'un kısayol tablosu (yalnız okunur; denemelerde sahtesi verilir). nil: okunamadı.
    /// Tuş yolunda hiç çağrılmaz: yalnız kaydedici bir birleşimi denetlerken ve içe aktarırken.
    nonisolated(unsafe) static var systemHotkeys: () -> [SystemHotkey]? = { readSystemHotkeys() }
    /// Denemeler için: tablo kaç kez okundu
    nonisolated(unsafe) static var systemTableReads = 0
    nonisolated(unsafe) private static var sessionTable: [SystemHotkey]??

    /// Kayıt oturumu boyunca bir kez okunan tablo (oturum bitince unutulur)
    static func recordingTable() -> [SystemHotkey]? {
        if let t = sessionTable { return t }
        systemTableReads += 1
        let t = systemHotkeys()
        sessionTable = .some(t)
        return t
    }

    /// Kaydedici başlarken ve biterken: macOS ayarı arada değişmiş olabilir
    static func forgetRecordingTable() { sessionTable = nil }

    static func readSystemHotkeys() -> [SystemHotkey]? {
        guard let dict = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, "com.apple.symbolichotkeys" as CFString) as? [String: Any]
        else { return nil }
        var out: [SystemHotkey] = []
        for (key, v) in dict {
            guard let id = Int(key), let e = v as? [String: Any] else { continue }
            let on = (e["enabled"] as? Bool) ?? ((e["enabled"] as? Int) == 1)
            guard let value = e["value"] as? [String: Any], let p = value["parameters"] as? [Int], p.count >= 3,
                  p[1] != 65535 else {
                if !on { out.append(SystemHotkey(id: id, code: -1, mods: [], enabled: false)) }   // açıkça kapalı
                continue
            }
            var m: KeyMods = []
            if p[2] & 0x20000 != 0 { m.insert(.shift) }
            if p[2] & 0x40000 != 0 { m.insert(.ctrl) }
            if p[2] & 0x80000 != 0 { m.insert(.opt) }
            if p[2] & 0x100000 != 0 { m.insert(.cmd) }
            out.append(SystemHotkey(id: id, code: Int64(p[1]), mods: m, enabled: on))
        }
        return out
    }

    /// Bu basışı başka hangi (kapalı olmayan) Missing kısayolu kullanıyor. Özelliği kapalı olsa da sayılır:
    /// kaydedici reddeder, yoksa özellik açılınca iki kısayol aynı tuşu ister.
    static func taken(by k: KeyInput, except target: ShortcutID) -> ShortcutID? {
        for other in ShortcutID.allCases where other != target && other.kind == .recordable && !isOff(other) {
            if blockedBy(other) == nil, matches(other, k, viaTap: false) { return other }
        }
        return nil
    }

    /// Kaydedicinin denetimi
    static func problem(for k: KeyInput, target: ShortcutID) -> ShortcutProblem? {
        if k.mods.intersection([.cmd, .ctrl]).isEmpty { return .needsModifier }
        if !matchesDefault(target, k, viaTap: false), isReserved(k, for: target) { return .reserved }
        if let other = takenAny(ShortcutCombo.recorded(k), k, target: target) { return .taken(other) }
        return nil
    }

    /// Bu tuşlarla açılsa başka bir açık kısayolla çakışır mı (sağ tıkla açarken, varsayılana dönerken)
    static func wouldConflict(for id: ShortcutID, combo: ShortcutCombo? = nil) -> ShortcutID? {
        guard id.kind == .recordable else { return nil }
        let c = combo ?? self.combo(id)
        return takenAny(c, c.input, target: id)
    }

    private static func takenAny(_ c: ShortcutCombo, _ k: KeyInput, target: ShortcutID) -> ShortcutID? {
        if let o = taken(by: k, except: target) { return o }
        // ⌘" değiştiricisi ⇧'li halini de kullanır
        if target == .filesTabs, !c.mods.contains(.shift) {
            var b = k
            b.mods.insert(.shift)
            return taken(by: b, except: target)
        }
        return nil
    }

    // MARK: macOS'un kendi kısayolları

    struct NativeHotkey {
        let id: Int32
        let code: Int64
        let mods: KeyMods
    }

    /// Missing'in kapatıp açtığı macOS kısayolları: 28 ⌘⇧3, 30 ⌘⇧4, 184 ⌘⇧5, 181 ⌘⇧6, 27 ⌘< (ABD'de ⌘`),
    /// 64 Spotlight, 1-2 ⌘Tab / ⌘⇧Tab
    static let natives: [NativeHotkey] = [
        NativeHotkey(id: 28, code: 20, mods: [.cmd, .shift]),
        NativeHotkey(id: 30, code: 21, mods: [.cmd, .shift]),
        NativeHotkey(id: 184, code: 23, mods: [.cmd, .shift]),
        NativeHotkey(id: 181, code: 22, mods: [.cmd, .shift]),
        NativeHotkey(id: 27, code: 50, mods: .cmd),
        NativeHotkey(id: 64, code: 49, mods: .cmd),
    ]

    /// Saf karar: açık kısayollar (kimlik → şu anki tuşları) ve ⌘Space'in o an bizim olup olmadığı →
    /// kapatılacak macOS kısayolları. Bir macOS kısayolu yalnızca açık bir kısayolumuz tam onun tuşlarını
    /// kullanırken kapanır; ⌘" (yalnız Dosyalar'da, macOS'unkinden önce yakalanır) hiçbirini kapatmaz.
    /// Kaydedilmiş özel birleşim karakteriyle eşleşir: macOS kısayoluyla karşılaştırırken de o karakterin şu anki
    /// düzendeki tuşu kullanılır (düzen değişince ExtraKeys yeniden uygular). Varsayılanlar bugünkü gibi tuş koduyla.
    static func nativeIDsToDisable(active: [ShortcutID: ShortcutCombo], ownsCommandSpace: Bool,
                                   keyCode: (String) -> Int64? = { keyCodeForChar($0) }) -> Set<Int32> {
        var out = Set<Int32>()
        if active[.cmdTab] != nil { out.formUnion([1, 2]) }
        for (id, c) in active where id.kind == .recordable && id != .filesTabs {
            let isDefault = c == id.defaultCombo
            let code = (!isDefault ? c.char.flatMap(keyCode) : nil) ?? c.code
            for n in natives where n.code == code && n.mods == c.mods {
                if n.id == 64 && !(id == .fileSearch && ownsCommandSpace) { continue }
                out.insert(n.id)
            }
        }
        return out
    }

    /// Şu anki ayarlarla açık kısayollar ve tuşları
    static func activeCombos() -> [ShortcutID: ShortcutCombo] {
        var out: [ShortcutID: ShortcutCombo] = [:]
        for id in ShortcutID.allCases where isActive(id) { out[id] = combo(id) }
        return out
    }

    /// Geçerli klavye düzeninde bu karakteri yazan tuş (denemelerde sahtesi verilir)
    nonisolated(unsafe) static var keyCodeForChar: (String) -> Int64? = { ch in
        for code in 0..<128 where KeyNames.character(for: code)?.lowercased() == ch { return Int64(code) }
        return nil
    }

    static func liveNativeIDsToDisable(ownsCommandSpace: Bool) -> Set<Int32> {
        nativeIDsToDisable(active: activeCombos(), ownsCommandSpace: ownsCommandSpace)
    }
}

// MARK: - Sağ tık menüsü

/// Menünün bir öğesi (SwiftUI menüsü de, denemelerdeki NSMenu da buradan kurulur)
struct ShortcutMenuItem: Equatable {
    enum Action: Equatable { case change, turnOff, turnOn, reset, audio(HotkeyChoice), none, separator }
    let title: String
    let action: Action
    var enabled = true
    var checked: Bool? = nil

    static let separator = ShortcutMenuItem(title: "", action: .separator)
}

enum ShortcutMenu {
    /// nil: sabit kısayol (uygulama içi tuşlar, panel tuşları)
    static func items(for id: ShortcutID?) -> [ShortcutMenuItem] {
        guard let id else { return [fixed] }
        let off = ShortcutBindings.isOff(id)
        let toggle = off ? ShortcutMenuItem(title: L("Kısayolu aç"), action: .turnOn)
                         : ShortcutMenuItem(title: L("Kısayolu kapat"), action: .turnOff)
        switch id.kind {
        case .recordable:
            var out = [ShortcutMenuItem(title: L("Kısayolu değiştir…"), action: .change), toggle]
            if ShortcutBindings.custom(id) != nil {
                out.append(ShortcutMenuItem(title: L("Varsayılan kısayola dön"), action: .reset))
            }
            return out
        case .toggleOnly:
            return [fixed, .separator, toggle]
        case .audioChord:
            let cur = DeviceStore.shared.hotkeyChoice
            return [ShortcutMenuItem(title: HotkeyChoice.cmdShift.symbol, action: .audio(.cmdShift), enabled: !off, checked: cur == .cmdShift),
                    ShortcutMenuItem(title: HotkeyChoice.cmdCaps.symbol, action: .audio(.cmdCaps), enabled: !off, checked: cur == .cmdCaps),
                    .separator, toggle]
        }
    }

    static var fixed: ShortcutMenuItem { ShortcutMenuItem(title: L("Bu kısayol değiştirilemez"), action: .none, enabled: false) }

    /// Aynı öğelerden gerçek bir NSMenu (denemelerde içeriği yazdırmak için; gösterilmez)
    @MainActor static func nsMenu(_ items: [ShortcutMenuItem]) -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        for i in items {
            if i.action == .separator { m.addItem(.separator()); continue }
            let it = NSMenuItem(title: i.title, action: nil, keyEquivalent: "")
            it.isEnabled = i.enabled
            if let c = i.checked { it.state = c ? .on : .off }
            m.addItem(it)
        }
        return m
    }
}

/// SwiftUI sağ tık menüsünün içeriği
struct ShortcutMenuContent: View {
    let items: [ShortcutMenuItem]
    let perform: (ShortcutMenuItem.Action) -> Void

    var body: some View {
        ForEach(Array(items.enumerated()), id: \.offset) { _, i in
            if i.action == .separator {
                Divider()
            } else if let c = i.checked {
                Toggle(i.title, isOn: Binding(get: { c }, set: { _ in perform(i.action) }))
                    .disabled(!i.enabled)
            } else {
                Button(i.title) { perform(i.action) }
                    .disabled(!i.enabled)
            }
        }
    }
}

// MARK: - Kaydedici

/// Kaydedicinin saf hali: basılı değiştiriciler, itiraz, sonuç
struct ShortcutRecorderMachine: Equatable {
    enum Phase: Equatable { case waiting, done(ShortcutCombo), cancelled }
    let target: ShortcutID
    var phase: Phase = .waiting
    /// O an basılı değiştiriciler (tuşlar basıldıkça görünür)
    var held: KeyMods = []
    var problem: ShortcutProblem?

    init(target: ShortcutID, problem: ShortcutProblem? = nil) {
        self.target = target
        self.problem = problem
    }

    mutating func flags(_ m: KeyMods) {
        guard phase == .waiting else { return }
        held = m
    }

    /// keyDown. Esc vazgeçer; ⌫ / ⌦ tek başına yok sayılır (kapatmak menüdeki ayrı öğe)
    mutating func key(_ k: KeyInput, check: (KeyInput) -> ShortcutProblem?) {
        guard phase == .waiting else { return }
        if k.code == 53 { phase = .cancelled; return }
        if (k.code == 51 || k.code == 117) && k.mods.isEmpty { return }
        held = k.mods
        if let p = check(k) { problem = p; return }
        problem = nil
        phase = .done(ShortcutCombo.recorded(k))
    }

    /// Başka bir yere tıklandı ya da uygulama arkaya geçti
    mutating func cancel() {
        guard phase == .waiting else { return }
        phase = .cancelled
    }
}

/// Satırın içindeki kaydedici: yalnız Missing'in kendi penceresindeki tuşları dinler (yerel izleyici)
@MainActor final class ShortcutRecorder: ObservableObject {
    @Published private(set) var machine: ShortcutRecorderMachine?
    /// Geçerli bir kısayol basıldı
    var onDone: ((ShortcutID, KeyInput) -> Void)?
    private var monitor: Any?
    private var observers: [NSObjectProtocol] = []
    private var watchdog: Timer?
    /// Kaydı başlatan pencere: kapanır, anahtarlığı bırakır ya da gizlenirse kayıt biter
    private weak var window: NSWindow?

    var target: ShortcutID? { machine?.target }

    /// Kaydın sürmesi için: Missing önde, başlatan pencere görünür ve anahtar, süre dolmamış
    static func shouldContinue(appActive: Bool, window: NSWindow?, hadWindow: Bool, deadlineOK: Bool) -> Bool {
        guard appActive, deadlineOK else { return false }
        guard hadWindow else { return true }
        guard let window else { return false }
        return window.isVisible && window.isKeyWindow
    }

    func start(_ id: ShortcutID, problem: ShortcutProblem? = nil, window: NSWindow? = NSApp.keyWindow) {
        stop()
        machine = ShortcutRecorderMachine(target: id, problem: problem)
        ShortcutBindings.forgetRecordingTable()
        ShortcutBindings.isRecording = true
        self.window = window
        let hadWindow = window != nil
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] e in
            MainActor.assumeIsolated { self?.handle(e) ?? e }
        }
        let nc = NotificationCenter.default
        let end: @Sendable (Notification) -> Void = { [weak self] _ in MainActor.assumeIsolated { self?.stop() } }
        observers.append(nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main, using: end))
        if let window {
            observers.append(nc.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main, using: end))
            observers.append(nc.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main, using: end))
            observers.append(nc.addObserver(forName: NSWindow.didMiniaturizeNotification, object: window, queue: .main, using: end))
        }
        // Bildirim kaçsa da (pencere sessizce gizlendi, sayfa değişti) kayıt pencereden uzun yaşamaz
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.machine != nil else { return }
                if !Self.shouldContinue(appActive: NSApp.isActive, window: self.window, hadWindow: hadWindow,
                                        deadlineOK: ShortcutBindings.isRecording) { self.stop() }
            }
        }
        RunLoop.main.add(t, forMode: .common)
        watchdog = t
    }

    func stop() {
        if let m = monitor { NSEvent.removeMonitor(m) }
        monitor = nil
        for o in observers { NotificationCenter.default.removeObserver(o) }
        observers.removeAll()
        watchdog?.invalidate()
        watchdog = nil
        window = nil
        ShortcutBindings.forgetRecordingTable()
        ShortcutBindings.isRecording = false
        if machine != nil { machine = nil }
    }

    deinit {
        // Sayfa giderken stop() çağrılmadıysa da kısayollar yeniden çalışsın
        ShortcutBindings.recordingUntil = nil
    }

    /// Olayı işle (denemelerde doğrudan çağrılır); nil: olay yutuldu
    func handle(_ e: NSEvent) -> NSEvent? {
        guard var m = machine else { return e }
        ShortcutBindings.isRecording = true   // süre her tuşta yeniden başlar
        switch e.type {
        case .flagsChanged:
            m.flags(KeyMods(e.modifierFlags))
            machine = m
            return e
        case .keyDown:
            let k = KeyInput.from(e)
            feed(k)
            return nil
        default:
            m.cancel()
            stop()
            return e
        }
    }

    func feed(_ k: KeyInput) {
        guard var m = machine else { return }
        let target = m.target
        m.key(k) { ShortcutBindings.problem(for: $0, target: target) }
        switch m.phase {
        case .waiting: machine = m
        case .cancelled: stop()
        case .done:
            let id = m.target
            stop()
            onDone?(id, k)
        }
    }

    func flags(_ mods: KeyMods) {
        guard var m = machine else { return }
        m.flags(mods)
        machine = m
    }
}
