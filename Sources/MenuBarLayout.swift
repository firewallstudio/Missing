import Foundation
import SwiftUI

// MARK: - Menü çubuğu paneli düzeni
//
// Panelde hangi bölümlerin ve hızlı kutucukların hangi sırayla görüneceği, ses çıkışı listesinin
// tüm cihazları mı yoksa seçilenleri mi göstereceği. Tek bir UserDefaults anahtarında JSON olarak durur.
// Bilinmeyen kimlikler (ileri bir sürümden kalan) atlanır; katalogda olup kayıtta olmayan öğeler sona,
// kapalı olarak eklenir. Kayıt yoksa varsayılan düzen = eski sabit panel.

/// Paneldeki bölümler (üst kısım ve güncelleme / izin uyarıları her zaman görünür)
enum MenuBarSectionID: String, CaseIterable, Identifiable {
    case audio, volume, equalizer, quick, awake, monitors, footer
    /// 4.10.4: disk doluluğu ve Temizlik bölümlerine kestirmeler. Varsayılan: kapalı (Menü Çubuğu'ndan açılır)
    case cleanup

    var id: String { rawValue }

    var title: String {
        switch self {
        case .audio: return L("Ses çıkışı")
        case .volume: return L("Ses düzeyi")
        case .equalizer: return L("Ekolayzır")
        case .quick: return L("Hızlı")
        case .awake: return L("Uyanık tut")
        case .monitors: return L("Harici monitörler")
        case .footer: return L("Alt bağlantılar")
        case .cleanup: return L("Temizlik")
        }
    }

    var icon: String {
        switch self {
        case .audio: return "speaker.wave.2.fill"
        case .volume: return "speaker.wave.3.fill"
        case .equalizer: return "slider.vertical.3"
        case .quick: return "square.grid.2x2.fill"
        case .awake: return KeepAwake.symbol
        case .monitors: return "display.2"
        case .footer: return "link"
        case .cleanup: return "sparkles"
        }
    }

    /// Bölümün özelliği açık mı (panelde ve Ayarlar listesinde yalnızca açık olanlar görünür).
    /// Özellik bayrakları değişirse burası tek yer.
    @MainActor var isAvailable: Bool {
        switch self {
        case .audio: return true   // çıkış cihazı seçimi bir özellik değil; istenmezse Menü Çubuğu'ndan gizlenir
        case .volume: return VolumeControl.shared.isAvailable   // duyduğun çıkışın sesi okunabiliyorsa
        case .equalizer: return FeatureID.equalizer.isOn || FeatureID.leveler.isOn
        case .quick: return true
        case .awake: return FeatureID.keepAwake.isOn
        case .monitors: return FeatureID.monitors.isOn
        case .footer: return true
        case .cleanup: return FeatureID.cleanup.isOn
        }
    }

    /// Kayıt yokken açık mı (sonradan eklenen bölümler kapalı başlar)
    var defaultOn: Bool { self != .cleanup }
}

/// Hızlı bölümündeki kutucuk kataloğu
enum MenuBarTileID: String, CaseIterable, Identifiable {
    // Eski paneldeki kutucuklar (varsayılan: açık, bu sırayla)
    case tile, area, record, scroll, power, shortcuts, mouse
    // Sonradan eklenenler (varsayılan: kapalı)
    case screen, window, files, fileSearch, cleanup, keepAwake, equalizer, nextAudio, settings

    var id: String { rawValue }

    static let defaultOn: [MenuBarTileID] = [.tile, .area, .record, .scroll, .power, .shortcuts, .mouse]

    /// Ayarlar listesindeki ad (panelde durumuna göre değişebilir: Kaydı durdur)
    var title: String {
        switch self {
        case .tile: return L("Ekranı böl")
        case .area: return L("Ekran alıntısı")
        case .record: return L("Ekranı kaydet")
        case .scroll: return L("Kaydırmalı")
        case .power: return L("Güç profili")
        case .shortcuts: return L("Kısayollar")
        case .mouse: return L("Mouse")
        case .screen: return L("Tüm ekran")
        case .window: return L("Pencere görüntüsü")
        case .files: return L("Dosyalar")
        case .fileSearch: return L("Dosya ara")
        case .cleanup: return L("Temizlik")
        case .keepAwake: return L("Uyanık tut")
        case .equalizer: return L("Ekolayzır")
        case .nextAudio: return L("Sonraki ses cihazı")
        case .settings: return L("Ayarlar")
        }
    }

    var icon: String {
        switch self {
        case .tile: return "rectangle.split.3x1"
        case .area: return "rectangle.dashed"
        case .record: return "record.circle"
        case .scroll: return "scroll"
        case .power: return "bolt.fill"
        case .shortcuts: return "keyboard"
        case .mouse: return "computermouse.fill"
        case .screen: return "camera.viewfinder"
        case .window: return "macwindow"
        case .files: return "folder.fill"
        case .fileSearch: return "magnifyingglass"
        case .cleanup: return "sparkles"
        case .keepAwake: return KeepAwake.symbol
        case .equalizer: return "slider.vertical.3"
        case .nextAudio: return "speaker.wave.2.fill"
        case .settings: return "gearshape.fill"
        }
    }

    /// Kutucuğun özelliği açık mı. Özellik bayrakları değişirse burası tek yer.
    @MainActor var isAvailable: Bool {
        switch self {
        case .tile: return FeatureID.tile.isOn
        case .area, .record, .scroll, .screen, .window: return FeatureID.capture.isOn
        case .power: return FeatureID.power.isOn
        case .shortcuts: return SettingsPage.shortcuts.isVisible
        case .mouse: return FeatureID.mouse.isOn
        case .files: return FeatureID.files.isOn
        case .fileSearch: return FeatureID.fileSearch.isOn
        case .cleanup: return FeatureID.cleanup.isOn
        case .keepAwake: return FeatureID.keepAwake.isOn
        case .equalizer: return FeatureID.equalizer.isOn
        case .nextAudio: return FeatureID.audioHotkey.isOn   // kısayolun döngüsündeki sıradaki cihaz
        case .settings: return true
        }
    }
}

/// Saklanan düzen. Kimlikler metin olarak tutulur: bilinmeyenler okunurken atlanır.
struct MenuBarLayout: Codable, Equatable {
    struct Item: Codable, Equatable {
        var id: String
        var on: Bool
    }

    /// 2 (4.6.1): "Ses düzeyi" bölümü. 1 olan kayıtta Ekolayzır'ın hemen üstüne, açık olarak eklenir
    /// (yeni öğelerin sona kapalı eklenmesi kuralının bilinçli istisnası).
    static let currentVersion = 2

    var version: Int = currentVersion
    var sections: [Item]
    var tiles: [Item]
    /// Ses çıkışı: true → bağlı tüm cihazlar, false → yalnızca seçilenler (+ çalan cihaz)
    var audioShowAll: Bool = true
    /// "Seçtiklerim" listesi (cihaz UID'leri)
    var audioDevices: [String] = []

    static var `default`: MenuBarLayout {
        MenuBarLayout(sections: MenuBarSectionID.allCases.map { Item(id: $0.rawValue, on: $0.defaultOn) },
                      tiles: MenuBarTileID.allCases.map { Item(id: $0.rawValue, on: MenuBarTileID.defaultOn.contains($0)) })
    }

    private enum CodingKeys: String, CodingKey { case version, sections, tiles, audioShowAll, audioDevices }

    init(sections: [Item], tiles: [Item], audioShowAll: Bool = true, audioDevices: [String] = []) {
        self.sections = sections
        self.tiles = tiles
        self.audioShowAll = audioShowAll
        self.audioDevices = audioDevices
    }

    /// Eksik alanlar varsayılana düşer (eski / bozuk kayıt paneli boşaltmasın)
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? c.decode(Int.self, forKey: .version)) ?? 1
        sections = (try? c.decode([Item].self, forKey: .sections)) ?? Self.default.sections
        tiles = (try? c.decode([Item].self, forKey: .tiles)) ?? Self.default.tiles
        audioShowAll = (try? c.decode(Bool.self, forKey: .audioShowAll)) ?? true
        audioDevices = (try? c.decode([String].self, forKey: .audioDevices)) ?? []
    }

    /// Bilinmeyen ve tekrarlanan kimlikleri at, katalogda olup listede olmayanları sona kapalı ekle
    func normalized() -> MenuBarLayout {
        var out = self
        out.version = Self.currentVersion
        out.sections = Self.clean(Self.migrate(sections, from: version), known: MenuBarSectionID.allCases.map(\.rawValue))
        out.tiles = Self.clean(tiles, known: MenuBarTileID.allCases.map(\.rawValue))
        var seen = Set<String>()
        out.audioDevices = audioDevices.filter { seen.insert($0).inserted }
        return out
    }

    /// Sürüm geçişleri: 1 → 2 "Ses düzeyi" Ekolayzır'ın üstüne, açık
    static func migrate(_ items: [Item], from version: Int) -> [Item] {
        var out = items
        if version < 2, !out.contains(where: { $0.id == MenuBarSectionID.volume.rawValue }) {
            let i = out.firstIndex { $0.id == MenuBarSectionID.equalizer.rawValue } ?? out.count
            out.insert(Item(id: MenuBarSectionID.volume.rawValue, on: true), at: i)
        }
        return out
    }

    private static func clean(_ items: [Item], known: [String]) -> [Item] {
        var seen = Set<String>()
        var out = items.filter { known.contains($0.id) && seen.insert($0.id).inserted }
        for id in known where !seen.contains(id) { out.append(Item(id: id, on: false)) }
        return out
    }

    // Okunaklı erişim
    var sectionOrder: [MenuBarSectionID] { sections.compactMap { MenuBarSectionID(rawValue: $0.id) } }
    var tileOrder: [MenuBarTileID] { tiles.compactMap { MenuBarTileID(rawValue: $0.id) } }
    func isOn(section s: MenuBarSectionID) -> Bool { sections.first { $0.id == s.rawValue }?.on ?? false }
    func isOn(tile t: MenuBarTileID) -> Bool { tiles.first { $0.id == t.rawValue }?.on ?? false }

    /// Panelde gösterilecek ses cihazları: bağlı olanlar, ayara göre süzülmüş. Çalan cihaz her zaman görünür.
    static func audioRows(_ rows: [DeviceRow], showAll: Bool, selected: Set<String>) -> [DeviceRow] {
        rows.filter { $0.isConnected && (showAll || $0.isCurrent || selected.contains($0.id)) }
    }

    func audioRows(_ rows: [DeviceRow]) -> [DeviceRow] {
        Self.audioRows(rows, showAll: audioShowAll, selected: Set(audioDevices))
    }
}

/// Düzeni okuyup yazan depo (denemelerde ayrı bir UserDefaults verilir)
final class MenuBarLayoutStore: ObservableObject {
    static let shared = MenuBarLayoutStore(defaults: .standard)
    static let key = "menuBar.layout"

    private let defaults: UserDefaults
    @Published private(set) var layout: MenuBarLayout

    init(defaults: UserDefaults) {
        self.defaults = defaults
        layout = Self.load(defaults)
    }

    static func load(_ d: UserDefaults) -> MenuBarLayout {
        guard let data = d.data(forKey: key),
              let l = try? JSONDecoder().decode(MenuBarLayout.self, from: data) else { return .default }
        return l.normalized()
    }

    private func update(_ change: (inout MenuBarLayout) -> Void) {
        var l = layout
        change(&l)
        l = l.normalized()
        guard l != layout else { return }
        layout = l
        if let data = try? JSONEncoder().encode(l) { defaults.set(data, forKey: Self.key) }
    }

    /// Varsayılana dön: kayıt silinir, panel eski haline gelir
    func reset() {
        defaults.removeObject(forKey: Self.key)
        layout = .default
    }

    // MARK: Bölümler

    func setOn(section s: MenuBarSectionID, _ on: Bool) {
        update { l in if let i = l.sections.firstIndex(where: { $0.id == s.rawValue }) { l.sections[i].on = on } }
    }

    /// Bir adım yukarı / aşağı; yalnızca görünen (özelliği açık) komşular sayılır
    func move(section s: MenuBarSectionID, by step: Int, among visible: [MenuBarSectionID]) {
        update { l in l.sections = Self.step(l.sections, s.rawValue, by: step, among: visible.map(\.rawValue)) }
    }

    /// Sürükle bırak: s, target'ın yerine geçer
    func move(section s: MenuBarSectionID, to target: MenuBarSectionID) {
        update { l in l.sections = Self.place(l.sections, s.rawValue, at: target.rawValue) }
    }

    // MARK: Kutucuklar

    func setOn(tile t: MenuBarTileID, _ on: Bool) {
        update { l in if let i = l.tiles.firstIndex(where: { $0.id == t.rawValue }) { l.tiles[i].on = on } }
    }

    func move(tile t: MenuBarTileID, by step: Int, among visible: [MenuBarTileID]) {
        update { l in l.tiles = Self.step(l.tiles, t.rawValue, by: step, among: visible.map(\.rawValue)) }
    }

    func move(tile t: MenuBarTileID, to target: MenuBarTileID) {
        update { l in l.tiles = Self.place(l.tiles, t.rawValue, at: target.rawValue) }
    }

    // MARK: Ses çıkışı

    func setAudioShowAll(_ v: Bool) { update { $0.audioShowAll = v } }

    func isAudioSelected(_ uid: String) -> Bool { layout.audioDevices.contains(uid) }

    func setAudio(_ uid: String, selected: Bool) {
        update { l in
            l.audioDevices.removeAll { $0 == uid }
            if selected { l.audioDevices.append(uid) }
        }
    }

    // MARK: Sıralama yardımcıları

    static func step(_ items: [MenuBarLayout.Item], _ id: String, by step: Int, among visible: [String]) -> [MenuBarLayout.Item] {
        guard let vi = visible.firstIndex(of: id) else { return items }
        let ni = vi + (step < 0 ? -1 : 1)
        guard visible.indices.contains(ni) else { return items }
        let neighbour = visible[ni]
        var out = items
        guard let from = out.firstIndex(where: { $0.id == id }) else { return items }
        let item = out.remove(at: from)
        guard let n = out.firstIndex(where: { $0.id == neighbour }) else { return items }
        out.insert(item, at: step < 0 ? n : n + 1)
        return out
    }

    static func place(_ items: [MenuBarLayout.Item], _ id: String, at target: String) -> [MenuBarLayout.Item] {
        guard id != target,
              let from = items.firstIndex(where: { $0.id == id }),
              let to = items.firstIndex(where: { $0.id == target }) else { return items }
        var out = items
        let item = out.remove(at: from)
        let t = out.firstIndex(where: { $0.id == target }) ?? to
        // Aşağı sürüklerken hedefin altına, yukarı sürüklerken üstüne
        out.insert(item, at: from < to ? t + 1 : t)
        return out
    }
}
