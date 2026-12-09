import Foundation

// MARK: - Cihaza göre ekolayzır ayarı
//
// Ekolayzır ve ses dengeleyici ayarı her çıkış cihazı için ayrı saklanır (anahtar: cihazın UID'si).
// `EQSettings` / `LevelerSettings` her zaman şu anki çıkış cihazının ayarını okur ve yazar.
// İlk açılışta eski genel ayar şu anki cihaza ve bilinen bütün cihazlara kopyalanır; daha sonra ilk kez
// görülen bir cihaz düz ve kapalı başlar.

/// Bir çıkış cihazının ses ayarı
struct EQProfile: Codable, Equatable {
    static let bandCount = 10
    static let flatGains = [Double](repeating: 0, count: bandCount)

    var eqOn = false
    var preamp = 0.0
    var gains = EQProfile.flatGains
    var levelerOn = false
    var level = 60.0

    /// Düz ve kapalı: ilk kez görülen cihaz böyle başlar
    static let flat = EQProfile()

    init() {}

    init(eqOn: Bool, preamp: Double, gains: [Double], levelerOn: Bool, level: Double) {
        self.eqOn = eqOn
        self.preamp = preamp
        self.gains = gains
        self.levelerOn = levelerOn
        self.level = level
        sanitize()
    }

    private enum CodingKeys: String, CodingKey {
        case eqOn = "eq", preamp, gains, levelerOn = "leveler", level
    }

    /// Bozuk ya da eksik kayıt: okunamayan her alan varsayılana (düz / kapalı) düşer, hiçbir zaman hata vermez
    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        eqOn = ((try? c.decodeIfPresent(Bool.self, forKey: .eqOn)) ?? nil) ?? false
        preamp = ((try? c.decodeIfPresent(Double.self, forKey: .preamp)) ?? nil) ?? 0
        gains = ((try? c.decodeIfPresent([Double].self, forKey: .gains)) ?? nil) ?? Self.flatGains
        levelerOn = ((try? c.decodeIfPresent(Bool.self, forKey: .levelerOn)) ?? nil) ?? false
        level = ((try? c.decodeIfPresent(Double.self, forKey: .level)) ?? nil) ?? 60
        sanitize()
    }

    /// Değerleri geçerli aralığa çeker (-12…+12 dB, %0…100, tam 10 bant)
    mutating func sanitize() {
        func clamp(_ v: Double, _ lo: Double, _ hi: Double, _ fallback: Double) -> Double {
            v.isFinite ? min(hi, max(lo, v)) : fallback
        }
        preamp = clamp(preamp, -12, 12, 0)
        gains = gains.count == Self.bandCount ? gains.map { clamp($0, -12, 12, 0) } : Self.flatGains
        level = clamp(level, 0, 100, 60)
    }
}

/// Özelliklerin genel aç / kapa düğmesi (bütün cihazlar için). Cihaza göre açık / kapalı ayarından ayrıdır:
/// ses yalnız özellik açıksa VE bu cihaz için açıksa işlenir.
enum EQFeature {
    /// Denemelerde ayrı bir UserDefaults ile değiştirilir
    static var defaults: UserDefaults = .standard
    static let equalizerKey = "feature.equalizer"
    static let levelerKey = "feature.leveler"

    static var equalizer: Bool {
        get { defaults.object(forKey: equalizerKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: equalizerKey) }
    }
    static var leveler: Bool {
        get { defaults.object(forKey: levelerKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: levelerKey) }
    }

    /// Ekolayzır şu an sesi işlemeli mi (özellik açık ve bu cihaz için açık)
    static var equalizerActive: Bool { equalizer && EQSettings.enabled }
    /// Dengeleyici şu an sesi işlemeli mi
    static var levelerActive: Bool { leveler && LevelerSettings.enabled }
    /// Ses yolu kurulmalı mı
    static var anyActive: Bool { equalizerActive || levelerActive }
}

final class EQProfileStore {
    /// Uygulamanın kullandığı kayıt. Denemelerde ayrı bir UserDefaults ve sahte cihazlarla değiştirilir.
    static var shared = EQProfileStore(
        defaults: .standard,
        currentUID: { DeviceStore.shared.current?.uid },
        knownUIDs: { DeviceStore.shared.knownDevices.map(\.uid) },
        deviceName: { DeviceStore.shared.knownDevice($0)?.name })

    static let profilesKey = "eq.profiles"
    static let migratedKey = "eq.profiles.migrated"

    private let defaults: UserDefaults
    private let currentUID: () -> String?
    private let knownUIDs: () -> [String]
    private let deviceName: (String) -> String?

    private var profiles: [String: EQProfile] = [:]
    private var loaded = false
    private var migrated = false
    /// Son geçerli cihaz: çıkış bir an bilinmez olursa (ya da Missing'in kendi cihazı görünürse) ayar ona yazılır
    private var lastKey: String?

    init(defaults: UserDefaults,
         currentUID: @escaping () -> String?,
         knownUIDs: @escaping () -> [String] = { [] },
         deviceName: @escaping (String) -> String? = { _ in nil }) {
        self.defaults = defaults
        self.currentUID = currentUID
        self.knownUIDs = knownUIDs
        self.deviceName = deviceName
    }

    /// Missing'in kendi ses cihazı (ekolayzırın birleşik cihazı) ya da eqMac gibi bir aracı:
    /// ayar bunlara asla bağlanmaz, her zaman sesin gerçekten gittiği cihaza bağlanır
    static func isOwnOrPassthrough(_ uid: String) -> Bool {
        uid.isEmpty || uid.hasPrefix("com.firewallstudio.missing.") || DeviceStore.isPassthrough(uid: uid, name: "")
    }

    /// Ayarın ait olduğu cihazın UID'si ("" : hiç cihaz bilinmiyor)
    var currentKey: String {
        if let uid = currentUID(), !Self.isOwnOrPassthrough(uid) { lastKey = uid; return uid }
        return lastKey ?? ""
    }

    var currentDeviceName: String? {
        let k = currentKey
        return k.isEmpty ? nil : deviceName(k)
    }

    /// Şu anki cihazın ayarı (hiç kaydı yoksa düz ve kapalı)
    var current: EQProfile {
        get { load(); return profiles[currentKey] ?? .flat }
        set {
            load()
            var p = newValue
            p.sanitize()
            let k = currentKey
            guard profiles[k] != p else { return }
            profiles[k] = p
            save()
        }
    }

    func profile(for uid: String) -> EQProfile? {
        load()
        return profiles[uid]
    }

    /// Ayarı kopyalanabilecek, hatırlanan diğer cihazlar (ada göre sıralı)
    func copySources() -> [(uid: String, name: String)] {
        load()
        let me = currentKey
        return profiles.keys
            .filter { $0 != me && !Self.isOwnOrPassthrough($0) }
            .compactMap { uid in deviceName(uid).map { (uid: uid, name: $0) } }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Başka bir cihazın ayarını şu anki cihaza kopyala
    @discardableResult
    func copy(from uid: String) -> Bool {
        guard let p = profile(for: uid) else { return false }
        current = p
        return true
    }

    /// Aynı cihaz başka bir porta takılıp UID'si değişti: ayarı yeni UID'ye taşı.
    /// Yeni UID'de zaten bir ayar varsa ona dokunulmaz.
    /// DeviceStore'un kendi yenilemesinden çağrılır: burada DeviceStore'a geri sorulmaz (taşıma göçü başlatmaz)
    func moveProfile(from old: String, to new: String) {
        load(migrate: false)
        guard old != new, let p = profiles[old], profiles[new] == nil,
              !Self.isOwnOrPassthrough(new) else { return }
        profiles[new] = p
        profiles[old] = nil
        if lastKey == old { lastKey = new }
        save()
    }

    // MARK: Kayıt

    private func load(migrate: Bool = true) {
        defer { if migrate { migrateIfNeeded() } }
        guard !loaded else { return }
        loaded = true
        migrated = defaults.bool(forKey: Self.migratedKey)
        if let data = defaults.data(forKey: Self.profilesKey),
           let list = try? JSONDecoder().decode([String: EQProfile].self, from: data) {
            profiles = list
        } else {
            profiles = [:]   // hiç kayıt yok ya da okunamadı: her cihaz düz ve kapalı
        }
    }

    /// Bu sürümün ilk açılışı: eski genel ayar şu anki cihaza ve bilinen bütün cihazlara kopyalanır
    private func migrateIfNeeded() {
        guard !migrated else { return }
        var uids = knownUIDs().filter { !Self.isOwnOrPassthrough($0) }
        let cur = currentKey
        if !cur.isEmpty { uids.append(cur) }
        // Henüz hiç cihaz bilinmiyor: eski ayar kaybolmasın, bir cihaz görülünce taşınır
        guard !uids.isEmpty else { return }
        migrated = true
        let d = defaults
        let legacyGains = d.array(forKey: "eq.gains") as? [Double] ?? []
        let legacy = EQProfile(eqOn: d.bool(forKey: "eq.enabled"),
                               preamp: d.object(forKey: "eq.preamp") as? Double ?? 0,
                               gains: legacyGains.count == EQProfile.bandCount ? legacyGains : EQProfile.flatGains,
                               levelerOn: d.bool(forKey: "leveler.enabled"),
                               level: d.object(forKey: "leveler.level") as? Double ?? 60)
        for uid in uids where profiles[uid] == nil { profiles[uid] = legacy }
        save()
        d.set(true, forKey: Self.migratedKey)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(profiles) { defaults.set(data, forKey: Self.profilesKey) }
    }
}
