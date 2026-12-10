import SwiftUI

// MARK: - Ayarlarda arama
//
// Kenar çubuğunun üstündeki kutu. Yazı varken sayfa yerine sonuçlar görünür: özellikler (adı ve
// anahtar sözcükleri) ve kalan kartlar / sayfalar. Kapalı özellikler de çıkar, "Kapalı" işaretiyle;
// onlara tıklayınca Özellikler sayfası açılır. Eşleştirme Türkçe harfleri ve büyük/küçük harfi önemsemez.

struct SettingsSearchEntry: Identifiable {
    let id: String
    let title: String
    let icon: String
    let page: SettingsPage
    /// Açılacak kart (nil: sayfanın kendisi)
    let card: String?
    /// Eşleşmede kullanılan ek sözcükler (gösterilmez)
    let keywords: String
    /// Özelliğin kendisiyse
    let feature: FeatureID?
    /// Kapalıyken nereye gidilir: özellik kapalıysa Özellikler
    var isOff: Bool { feature.map { !$0.isOn } ?? false }
    var destination: SettingsPage { isOff ? .features : page }
}

enum SettingsSearch {
    /// Türkçe ve aksan duyarsız, küçük harf: "Ekolayzır" → "ekolayzir", "İZİN" → "izin"
    static func fold(_ s: String) -> String {
        s.lowercased(with: Locale(identifier: "tr"))
            .replacingOccurrences(of: "ı", with: "i")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
    }

    /// Sorudaki her sözcük metinde geçiyorsa eşleşir
    static func matches(_ query: String, _ haystack: String) -> Bool {
        let words = fold(query).split(whereSeparator: { $0 == " " || $0 == "\t" })
        guard !words.isEmpty else { return false }
        let h = fold(haystack)
        return words.allSatisfy { h.contains($0) }
    }

    /// Aranabilen her şey: özellikler (sunulanlar) ve özelliğe bağlı olmayan ya da özelliği açık kartlar / sayfalar
    @MainActor static var entries: [SettingsSearchEntry] {
        var out: [SettingsSearchEntry] = FeatureID.allCases.filter(\.isOffered).map { f in
            SettingsSearchEntry(id: "f." + f.rawValue, title: f.title, icon: f.icon, page: f.page, card: f.cardTitle,
                                keywords: f.keywords + " " + f.help + " " + f.group.title, feature: f)
        }
        func add(_ title: String, _ icon: String, _ page: SettingsPage, card: String? = nil, _ keywords: String,
                 when visible: Bool = true) {
            guard visible, page.isVisible else { return }
            out.append(SettingsSearchEntry(id: "c.\(page).\(card ?? "-").\(title)", title: title, icon: icon, page: page,
                                           card: card, keywords: keywords, feature: nil))
        }
        // Sayfalar
        add(SettingsPage.features.title, SettingsPage.features.icon, .features, "features özellikler aç kapat on off enable disable")
        add(SettingsPage.menubar.title, SettingsPage.menubar.icon, .menubar, "menu bar menü çubuğu panel status")
        add(SettingsPage.permissions.title, SettingsPage.permissions.icon, .permissions, "permissions izin privacy gizlilik")
        add(SettingsPage.shortcuts.title, SettingsPage.shortcuts.icon, .shortcuts, "shortcuts keyboard kısayol tuş hotkey")
        add(SettingsPage.versions.title, SettingsPage.versions.icon, .versions, "versions changelog release notes sürüm geçmiş eski downgrade")
        add(SettingsPage.request.title, SettingsPage.request.icon, .request, "feature request suggestion öneri istek github")
        add(SettingsPage.about.title, SettingsPage.about.icon, .about, "about hakkında missing")
        add(SettingsPage.transfer.title, SettingsPage.transfer.icon, .transfer, "transfer move export import backup restore new mac settings file ayarları taşı dışa içe aktar yedek yeni mac dosya")
        // Genel
        add("Language · Dil", "globe", .general, card: "Language · Dil", "language dil english türkçe ingilizce turkish")
        add(L("Girişte başlat"), "power", .general, card: L("Başlangıç"), "login start launch giriş başlangıç açılış")
        add(L("Kurulum"), "power", .general, card: L("Başlangıç"), "setup onboarding kurulum")
        add(L("Güncellemeler"), "arrow.down.app", .general, card: L("Güncellemeler"), "update güncelle otomatik denetle auto check")
        // Menü Çubuğu
        add(L("Bölümler"), "menubar.rectangle", .menubar, card: L("Bölümler"), "sections bölümler menu bar panel")
        add(L("Hızlı kutucuklar"), "square.grid.2x2.fill", .menubar, card: L("Hızlı kutucuklar"), "tiles quick kutucuk menu bar")
        add(L("Ses çıkışı"), "speaker.wave.2.fill", .menubar, card: L("Ses çıkışı"), "audio output menu bar ses çıkış",
            when: MenuBarSectionID.audio.isAvailable)
        // İzinler
        add(L("Erişilebilirlik"), "accessibility", .permissions, card: L("Gerekli izinler"), "accessibility erişilebilirlik izin",
            when: Onboarding.needsAccessibility)
        add(L("Ekran Kaydı"), "rectangle.dashed.badge.record", .permissions, card: L("Gerekli izinler"), "screen recording ekran kaydı izin",
            when: Onboarding.needsScreenRecording)
        add(L("Tam Disk Erişimi"), "internaldrive", .permissions, card: L("Gerekli izinler"), "full disk access tam disk erişimi izin",
            when: FeatureID.fileSearch.isOn)
        // Özelliklere bağlı kartlar
        add(L("Ses cihazları"), "hifispeaker.2.fill", .audio, card: L("Ses cihazları"), "audio devices output ses cihaz hoparlör kulaklık speaker headphones forget unut",
            when: FeatureID.audioHotkey.isOn || FeatureID.appAudio.isOn)
        let profile = Profile.allCases.first(where: \.enabled)
        add(L("Pencere önizlemeleri"), "photo.on.rectangle", .switcher, card: profile?.title, "previews thumbnails önizleme",
            when: profile != nil)
        add(L("Video kaydı"), "record.circle", .screen, card: L("Video kaydı"), "video recording fps h.264 h.265 hevc kalite quality ses cursor imleç",
            when: FeatureID.capture.isOn)
        add(L("Kenar çubuğu düzeni"), "sidebar.left", .files, card: L("Kenar çubuğu düzeni"), "sidebar kenar çubuğu başlık",
            when: FeatureID.files.isOn)
        add(L("Tema"), "paintbrush.fill", .files, card: L("Tema"), "theme tema görünüm appearance windows cam glass",
            when: FeatureID.files.isOn)
        add(L("Arama ve kenar çubuğu"), "magnifyingglass", .files, card: L("Arama ve kenar çubuğu"), "search favorites sık kullanılanlar arama",
            when: FeatureID.files.isOn)
        return out
    }

    @MainActor static func results(_ query: String) -> [SettingsSearchEntry] {
        entries.filter { matches(query, $0.title + " " + $0.page.title + " " + $0.keywords) }
            // Adında geçenler önce, sonra özellikler
            .enumerated()
            .sorted { a, b in
                let ta = matches(query, a.element.title), tb = matches(query, b.element.title)
                if ta != tb { return ta }
                return a.offset < b.offset
            }
            .map(\.element)
    }
}

// MARK: - Görünüm

struct SettingsSearchField: View {
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.5))
            TextField(L("Ara"), text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .focused($focused)
                .onExitCommand { text = "" }
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(focused ? 0.12 : 0.08)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(focused ? Brand.red.opacity(0.7) : .white.opacity(0.08), lineWidth: 1))
    }
}

struct SettingsSearchResults: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        let results = SettingsSearch.results(model.search)
        VStack(alignment: .leading, spacing: 6) {
            if results.isEmpty {
                Text(L("Sonuç yok"))
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.top, 8)
            }
            ForEach(results) { r in SettingsSearchRow(entry: r, model: model) }
        }
    }
}

struct SettingsSearchRow: View {
    let entry: SettingsSearchEntry
    @ObservedObject var model: SettingsModel
    @State private var hover = false

    var body: some View {
        let off = entry.isOff
        Button {
            model.open(entry.destination, card: off ? nil : entry.card)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: entry.icon)
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 28, height: 28)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(entry.feature != nil && !off ? Brand.red.opacity(0.85) : Color.white.opacity(0.10)))
                    .foregroundStyle(off ? Color.white.opacity(0.5) : Color.white)
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text(breadcrumb).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                }
                Spacer(minLength: 8)
                if off {
                    Text(L("Kapalı"))
                        .font(.system(size: 10.5, weight: .bold))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(.white.opacity(0.12)))
                        .foregroundStyle(.white.opacity(0.7))
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(hover ? 0.7 : 0.3))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(hover ? 0.10 : 0.06)))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }

    /// Nerede: sayfa (ve kart); kapalı özellik için Özellikler › grup
    private var breadcrumb: String {
        if let f = entry.feature {
            return entry.isOff ? SettingsPage.features.title + " › " + f.group.title : f.page.title
        }
        if let c = entry.card, c != entry.title { return entry.page.title + " › " + c }
        return entry.page.title
    }
}
