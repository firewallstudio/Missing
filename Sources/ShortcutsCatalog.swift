import SwiftUI
import Carbon

// MARK: - Kısayollar sayfasının listesi
//
// Uygulamanın gerçekten işlediği bütün tuşlar ve fare hareketleri, özelliğe göre gruplu.
// Grup yalnızca özelliği açıksa, satır yalnızca kendi ayarı açıksa görünür. Ayarla değişen
// tuşlar (ses kısayolu, fare kaydırma tuşları, klavye düzenine bağlı tuşlar) o anki haliyle yazılır.
//
// Tuş dizisinde: "sf:ad" bir SF Symbol (fare hareketleri), "/" iki seçenek arasındaki ayraç.

/// Satırın yanında oynayan küçük hareket
enum ShortcutMotion: Equatable {
    case none
    case slide(String, CGFloat, CGFloat)   // simge bu yöne kayar
    case pulse(String)                     // büyüyüp küçülür
    case pop(String)                       // yoktan belirir
    case shrink(String)                    // küçülüp kaybolur
    case click(String)                     // simge ve çevresinde halka
    case spin(String)                      // döner
    case cycle                             // üç nokta, vurgu sırayla gezer

    var symbol: String? {
        switch self {
        case .none, .cycle: return nil
        case .slide(let s, _, _), .pulse(let s), .pop(let s), .shrink(let s), .click(let s), .spin(let s): return s
        }
    }
}

struct ShortcutEntry: Identifiable {
    let id: String
    let keys: [String]
    let title: String
    var detail: String = ""
    var motion: ShortcutMotion = .none
    /// Varsa satır öne çıkar, tıklayınca tam sahne oynar
    var demo: ShortcutDemo? = nil
    /// Sağ tıkla değiştirilebilen ya da kapatılabilen genel kısayol (nil: sabit)
    var binding: ShortcutID? = nil
    /// Kısayol kapalı: satır soluk ve "Kapalı" etiketli kalır, sağ tıkla yeniden açılır
    var off = false
    /// Tuşları başka bir kısayola verilmiş: satır soluk, "Kullanımda: …" etiketli; hiçbir şey tetiklemez
    var blockedBy: ShortcutID? = nil

    init(_ id: String, _ keys: [String], _ title: String, _ detail: String = "", _ motion: ShortcutMotion = .none) {
        self.id = id
        self.keys = keys
        self.title = title
        self.detail = detail
        self.motion = motion
    }

    init(demo d: ShortcutDemo, _ motion: ShortcutMotion = .none) {
        id = "demo." + d.rawValue
        keys = d.keys
        title = d.title
        detail = d.detail
        self.motion = motion
        demo = d
        binding = d.binding
        off = d.binding.map(ShortcutBindings.isOff) ?? false
        blockedBy = off ? nil : d.binding.flatMap(ShortcutBindings.blockedBy)
    }
}

struct ShortcutGroup: Identifiable {
    let id: String
    let title: String
    let icon: String
    let entries: [ShortcutEntry]
}

/// Klavye düzenine bağlı tuşların o anki adı
enum ShortcutKeys {
    /// Tab'ın üstündeki tuş: Türkçe Q'da ", ABD'de `. ⌘" (Dosyalar sekmeleri) ve ⌘Tab panelindeki süzgeç
    static var grave: String {
        let ansi = KBGetLayoutType(Int16(LMGetKbdType())) == kKeyboardANSI
        return KeyNames.character(for: ansi ? 50 : 10) ?? (ansi ? "`" : "\"")
    }

    /// ⌘⇧ ya da ⌘⇪ (Ayarlar › Ses ya da Kısayollar sayfasında sağ tık)
    static var audio: [String] {
        DeviceStore.shared.hotkeyChoice == .cmdCaps ? ["⌘", "⇪"] : ["⌘", "⇧"]
    }
}

enum ShortcutCatalog {
    /// Açık özelliklerin grupları, sırayla
    static func groups() -> [ShortcutGroup] {
        var out: [ShortcutGroup] = []
        func add(_ id: String, _ title: String, _ icon: String, _ entries: [ShortcutEntry?]) {
            let e = entries.compactMap { $0 }
            if !e.isEmpty { out.append(ShortcutGroup(id: id, title: title, icon: icon, entries: e)) }
        }
        func when(_ c: Bool, _ e: @autoclosure () -> ShortcutEntry) -> ShortcutEntry? { c ? e() : nil }
        // Kapalı kısayol özelliği açıksa listede kalır (soluk); özelliği kapalıysa hiç görünmez
        func demo(_ d: ShortcutDemo, _ m: ShortcutMotion = .none) -> ShortcutEntry? { d.visible ? ShortcutEntry(demo: d, m) : nil }

        // ⌘Tab / ⌥Tab
        let anyProfile = Profile.allCases.contains(where: \.enabled)
        if anyProfile {
            let g = ShortcutKeys.grave
            add("switcher", L("Pencere değiştir"), "rectangle.on.rectangle", [
                demo(.switcher, .cycle),
                demo(.preview, .cycle),
                ShortcutEntry("sw.back", ["⇧", "Tab"], L("Geri git"), L("Panel açıkken ⇧Tab bir önceki karta gider."), .slide("chevron.left", -1, 0)),
                ShortcutEntry("sw.arrows", ["←", "→", "↑", "↓"], L("Kartlar arasında gez"), "", .cycle),
                ShortcutEntry("sw.commit", ["↩", "/", "Space"], L("Pencereye geç"), L("⌘'yi bırakmak da seçili pencereye geçer."), .pop("macwindow")),
                ShortcutEntry("sw.esc", ["Esc"], L("İptal"), L("Panel kapanır, hiçbir şey değişmez."), .shrink("xmark")),
                demo(.panelClose, .shrink("xmark.square")),
                ShortcutEntry("sw.min", ["M"], L("Dock'a küçült"), L("Seçili pencere Dock'a küçülür."), .slide("arrow.down.right.and.arrow.up.left", 0, 1)),
                ShortcutEntry("sw.hide", ["H"], L("Gizle"), L("Seçili pencerenin uygulaması gizlenir."), .shrink("eye.slash")),
                ShortcutEntry("sw.quit", ["Q"], L("Uygulamadan çık"), L("Seçili kartın uygulaması kapanır."), .shrink("power")),
                ShortcutEntry("sw.audio", ["S"], L("Uygulamanın ses cihazı"), L("Seçili uygulamaya sıradaki ses cihazını atar; o uygulama öne gelince ses oraya gider."), .pulse("speaker.wave.2.fill")),
                ShortcutEntry("sw.filter", ["A", "/", "⇧", "A"], L("Uygulama süzgeci"), L("Sadece bir uygulamanın pencerelerini gösterir; her basışta sonraki uygulama, ⇧ ile önceki."), .cycle),
                ShortcutEntry("sw.only", [g, "/", "F"], L("Sadece bu uygulama"), L("Seçili kartın uygulamasının pencereleri kalır; tekrar basınca hepsi döner."), .pulse("line.3.horizontal.decrease.circle")),
                ShortcutEntry("sw.click", ["sf:cursorarrow.click"], L("Karta tıkla"), L("Tıklanan pencereye geçer; kartın dışına tıklamak paneli kapatır."), .click("cursorarrow")),
                ShortcutEntry("sw.drop", ["sf:hand.draw"], L("Karta dosya bırak"), L("Sürüklediğin dosyalar o pencereye gider: Finder ya da Dosyalar ise içindeki klasöre taşınır."), .slide("doc.fill", 0, 1)),
            ])
        }

        // Ses
        let store = DeviceStore.shared
        let volumeKeys = FeatureID.monitorVolumeKeys.isOn
        if store.hotkeyEnabled || volumeKeys {
            let panel = store.hotkeyEnabled && store.mode == .panel
            add("audio", L("Ses"), "speaker.wave.2.fill", [
                demo(.audio, .pulse("speaker.wave.2.fill")),
                when(panel, ShortcutEntry("au.move", ["↑", "↓", "/", "Tab"], L("Listede gez"), L("Ses cihazı listesi açıkken."), .cycle)),
                when(panel, ShortcutEntry("au.pick", ["↩", "/", "Space"], L("Cihazı seç"), "", .pop("checkmark.circle.fill"))),
                when(panel, ShortcutEntry("au.num", ["1…9"], L("Numarayla seç"), L("Listedeki sıraya göre doğrudan o cihaza geçer."), .pop("number"))),
                when(panel && store.selectOnRelease, ShortcutEntry("au.release", ["⌘"], L("Bırakınca seç"), L("⌘'yi bırakınca vurgulu cihaza geçer."), .pop("checkmark.circle.fill"))),
                when(panel, ShortcutEntry("au.esc", ["Esc"], L("Kapat"), "", .shrink("xmark"))),
                when(volumeKeys, ShortcutEntry("au.volStep", ["sf:speaker.wave.1.fill", "/", "sf:speaker.wave.3.fill"], L("Monitörün sesini kıs / aç"), L("Ses monitörden çıkarken klavyenin ses tuşları monitörün sesini değiştirir."), .pulse("speaker.wave.3.fill"))),
                when(volumeKeys, ShortcutEntry("au.volFine", ["⌥", "⇧", "sf:speaker.wave.3.fill"], L("Küçük adımlarla"), L("Dörtte bir adım."), .pulse("speaker.wave.1.fill"))),
                when(volumeKeys, ShortcutEntry("au.volMute", ["sf:speaker.slash.fill"], L("Monitörün sesini kapat"), L("Tekrar basınca önceki ses düzeyi geri gelir."), .pop("speaker.slash.fill"))),
            ])
        }

        // Ekran çekimi
        if CaptureSettings.enabled {
            let c = CaptureSettings.self
            add("capture", L("Ekran çekimi"), "camera.viewfinder", [
                demo(.shot, .pulse("camera.fill")),
                demo(.area, .pulse("rectangle.dashed")),
                when(c.areaKey, ShortcutEntry("cap.window", ["Space"], L("Pencere seçimine geç"), L("Alan seçerken Space: imlecin altındaki pencere çekilir."), .pulse("macwindow"))),
                when(c.areaKey, ShortcutEntry("cap.esc", ["Esc"], L("Seçimden vazgeç"), "", .shrink("xmark"))),
                demo(.record, .pulse("record.circle")),
                when(c.videoKey, ShortcutEntry("cap.palette", ["1…7"], L("Paletten seç"), L("⌘⇧5 paleti açıkken: 1 monitör, 2 alan, 3 kaydırmalı, 4 monitör kaydı, 5 alan kaydı, 6 pencere, 7 pencere kaydı."), .cycle)),
                when(c.videoKey, ShortcutEntry("cap.stop", ShortcutBindings.caps(.video), L("Kaydı durdur"), L("Kayıt sürerken tekrar basınca kayıt biter ve kaydedilir."), .pop("stop.circle.fill"))),
                demo(.scroll, .slide("arrow.down", 0, 1)),
                when(c.scrollKey, ShortcutEntry("cap.scrollEsc", ["Esc"], L("Kaydırmayı bitir"), L("Kaydırmalı çekim o ana kadar kaydırılan kısımla biter."), .shrink("xmark"))),
            ])
        }

        // Ekranı böl
        if TileSettings.enabled || SnapBarSettings.enabled {
            let t = TileSettings.enabled
            add("tile", L("Ekranı böl"), "rectangle.split.3x1", [
                demo(.tile, .pulse("rectangle.split.3x1")),
                when(t, ShortcutEntry("tile.arrows", ["←", "→", "↑", "↓"], L("Düzenler arasında gez"), L("Ekranı böl paneli açıkken."), .cycle)),
                when(t, ShortcutEntry("tile.num", ["1…9"], L("Numarayla seç"), L("Monitörü, düzeni ya da bölmeye girecek pencereyi sırasıyla seçer."), .pop("number"))),
                when(t, ShortcutEntry("tile.tab", ["Tab"], L("Sonraki monitör"), "", .slide("display", 1, 0))),
                when(t, ShortcutEntry("tile.pick", ["↩"], L("Seç"), "", .pop("checkmark.circle.fill"))),
                when(t, ShortcutEntry("tile.skip", ["→", "/", "Space"], L("Bölmeyi boş geç"), L("Pencere atarken bu bölmeyi atla."), .slide("arrow.right", 1, 0))),
                when(t, ShortcutEntry("tile.clear", ["⌫"], L("Bölmeyi boşalt"), "", .shrink("rectangle"))),
                when(t, ShortcutEntry("tile.apply", ["⌘", "↩"], L("Hemen yerleştir"), L("Kalan bölmeleri beklemeden pencereleri yerleştirir."), .pop("rectangle.split.2x1.fill"))),
                when(t, ShortcutEntry("tile.back", ["←", "/", "Esc"], L("Geri"), L("Bir önceki adıma döner; ilk adımda paneli kapatır."), .slide("chevron.left", -1, 0))),
                demo(.snap, .slide("macwindow", 0, -1)),
            ])
        }

        // Uyanık tut
        if KeepAwakeSettings.enabled {
            add("awake", L("Uyanık tut"), KeepAwake.symbol, [demo(.awake, .pulse(KeepAwake.symbol))])
        }

        // ⌘Space dosya ara
        if FileSearchSettings.enabled {
            add("search", L("Dosya ara"), "magnifyingglass", [
                demo(.search, .pulse("magnifyingglass")),
                ShortcutEntry("fs.move", ["↑", "↓"], L("Sonuçlarda gez"), "", .cycle),
                ShortcutEntry("fs.page", ["⇞", "⇟"], L("Sayfa sayfa gez"), L("Sekiz sonuç birden atlar."), .slide("arrow.down", 0, 1)),
                ShortcutEntry("fs.open", ["↩", "/", "⌘", "↓"], L("Aç"), L("Klasörse içine girer, dosyaysa açar."), .pop("arrow.up.forward.app")),
                ShortcutEntry("fs.openO", ["⌘", "O"], L("Uygulamasıyla aç"), "", .pop("arrow.up.forward.app")),
                ShortcutEntry("fs.up", ["⌘", "↑"], L("Üst klasör"), "", .slide("arrow.up", 0, -1)),
                ShortcutEntry("fs.reveal", ["⌘", "↩", "/", "⌘", "R"], L("Finder'da göster"), "", .pop("folder")),
                ShortcutEntry("fs.scope", ["Tab"], L("Arama yeri"), L("Bu klasör ile bütün Mac arasında geçer."), .cycle),
                ShortcutEntry("fs.ql", ["Space", "/", "⌘", "Y"], L("Hızlı Bakış"), L("Space, arama kutusu boşken ya da klasörde gezerken çalışır."), .pop("eye")),
                ShortcutEntry("fs.copy", ["⌘", "C"], L("Dosyayı kopyala"), L("Arama kutusunda yazı seçiliyse yazıyı kopyalar."), .pulse("doc.on.doc")),
                ShortcutEntry("fs.path", ["⌥", "⌘", "C"], L("Yolu kopyala"), "", .pulse("link")),
                ShortcutEntry("fs.trash", ["⌘", "⌫"], L("Çöp Sepetine taşı"), "", .slide("trash", 0, 1)),
                ShortcutEntry("fs.esc", ["Esc"], L("Temizle, sonra kapat"), L("İlk basış aramayı siler, ikinci basış kapatır."), .shrink("xmark")),
                ShortcutEntry("fs.close", ["⌘", "W"], L("Kapat"), "", .shrink("xmark")),
            ])
        }

        // Dosyalar
        if FilesSettings.enabled {
            let tabsBack = FilesSettings.tabSwitcherEnabled ? ShortcutBindings.filesTabsBackCaps : nil
            add("files.tabs", L("Dosyalar: sekmeler ve gezinme"), "folder.fill", [
                demo(.filesTabs, .cycle),
                tabsBack.map { ShortcutEntry("ft.back", $0, L("Önceki sekmeyi seç"), L("Sekme değiştirici açıkken ←→ gezer, ↩ geçer, Esc vazgeçer."), .slide("chevron.left", -1, 0)) },
                ShortcutEntry("ft.new", ["⌘", "T"], L("Yeni sekme"), "", .pop("plus.square.on.square")),
                ShortcutEntry("ft.win", ["⌘", "N"], L("Yeni pencere"), "", .pop("macwindow.badge.plus")),
                ShortcutEntry("ft.close", ["⌘", "W"], L("Sekmeyi kapat"), "", .shrink("xmark.square")),
                ShortcutEntry("ft.closeWin", ["⇧", "⌘", "W"], L("Pencereyi kapat"), "", .shrink("macwindow")),
                ShortcutEntry("ft.next", ["⌃", "Tab", "/", "⌘", "}"], L("Sonraki sekme"), "", .slide("chevron.right", 1, 0)),
                ShortcutEntry("ft.prev", ["⌃", "⇧", "Tab", "/", "⌘", "{"], L("Önceki sekme"), "", .slide("chevron.left", -1, 0)),
                ShortcutEntry("ft.middle", ["sf:computermouse"], L("Orta tuşla sekmeyi kapat"), L("Sekmenin üstünde farenin orta tuşuna bas."), .shrink("xmark.square")),
                ShortcutEntry("ft.cmdClick", ["⌘", "sf:cursorarrow.click"], L("Yeni sekmede aç"), L("Klasöre, kenar çubuğundaki bir yere ya da etikete ⌘ ile tıkla."), .pop("plus.square.on.square")),
                ShortcutEntry("ft.crumbTab", ["sf:computermouse", "/", "⌘", "sf:cursorarrow.click"], L("Yol çubuğundan arkada yeni sekme"), L("Yol çubuğundaki bir klasöre orta tuşla ya da ⌘ ile tıkla."), .pop("plus.square.on.square")),
                ShortcutEntry("ft.goBack", ["⌘", "["], L("Geri"), "", .slide("chevron.left", -1, 0)),
                ShortcutEntry("ft.goFwd", ["⌘", "]"], L("İleri"), "", .slide("chevron.right", 1, 0)),
                ShortcutEntry("ft.mouse", ["sf:computermouse"], L("Fare yan tuşları"), L("Farenin geri ve ileri tuşları Dosyalar'da da geri ve ileri gider."), .slide("chevron.left", -1, 0)),
                ShortcutEntry("ft.up", ["⌘", "↑"], L("Üst klasör"), "", .slide("arrow.up", 0, -1)),
                ShortcutEntry("ft.down", ["⌘", "↓", "/", "sf:cursorarrow.click.2"], L("Seçileni aç"), L("Klasöre girer, dosyayı uygulamasıyla açar."), .pop("arrow.up.forward.app")),
                ShortcutEntry("ft.home", ["⇧", "⌘", "H"], L("Ev"), "", .pop("house")),
                ShortcutEntry("ft.desk", ["⇧", "⌘", "D"], L("Masaüstü"), "", .pop("menubar.dock.rectangle")),
                ShortcutEntry("ft.docs", ["⇧", "⌘", "O"], L("Belgeler"), "", .pop("doc")),
                ShortcutEntry("ft.dl", ["⌥", "⌘", "L"], L("İndirilenler"), "", .pop("arrow.down.circle")),
                ShortcutEntry("ft.apps", ["⇧", "⌘", "A"], L("Uygulamalar"), "", .pop("square.grid.2x2")),
                ShortcutEntry("ft.icloud", ["⇧", "⌘", "I"], "iCloud Drive", "", .pop("icloud")),
                ShortcutEntry("ft.goto", ["⇧", "⌘", "G"], L("Klasöre git…"), "", .pop("arrow.right.circle")),
                ShortcutEntry("ft.find", ["⌘", "F"], L("Bul"), L("Bu klasörde ada göre süzer."), .pulse("magnifyingglass")),
                when(ShortcutBindings.isActive(.fileSearch), ShortcutEntry("ft.search", ShortcutBindings.caps(.fileSearch), L("Bu klasörde dosya ara"), L("Dosya ara çubuğu bu klasörde açılır; Tab bütün Mac'te arar."), .pulse("magnifyingglass"))),
                ShortcutEntry("ft.path", ["⌘", "L"], L("Yolu düzenle"), "", .pulse("character.cursor.ibeam")),
            ])
            add("files.edit", L("Dosyalar: seçim ve düzen"), "doc.on.doc", [
                ShortcutEntry("fe.rename", ["↩"], L("Yeniden adlandır"), "", .pulse("character.cursor.ibeam")),
                ShortcutEntry("fe.type", ["sf:character.cursor.ibeam"], L("Adını yazarak seç"), L("Harfleri art arda yaz: adı öyle başlayan ilk öğe seçilir."), .cycle),
                ShortcutEntry("fe.folder", ["⇧", "⌘", "N"], L("Yeni klasör"), "", .pop("folder.badge.plus")),
                ShortcutEntry("fe.open", ["⌘", "O"], L("Aç"), "", .pop("arrow.up.forward.app")),
                ShortcutEntry("fe.dup", ["⌘", "D"], L("Çoğalt"), "", .pop("plus.square.on.square")),
                ShortcutEntry("fe.info", ["⌘", "I"], L("Bilgi al"), "", .pop("info.circle")),
                ShortcutEntry("fe.trash", ["⌘", "⌫"], L("Çöp sepetine taşı"), "", .slide("trash", 0, 1)),
                ShortcutEntry("fe.copy", ["⌘", "C"], L("Kopyala"), "", .pulse("doc.on.doc")),
                ShortcutEntry("fe.cut", ["⌘", "X"], L("Kes"), "", .pulse("scissors")),
                ShortcutEntry("fe.paste", ["⌘", "V"], L("Yapıştır"), "", .pop("doc.on.clipboard")),
                ShortcutEntry("fe.move", ["⌥", "⌘", "V"], L("Öğeyi buraya taşı"), L("Kopyalanan öğe kopyalanmaz, buraya taşınır."), .slide("arrow.right.doc.on.clipboard", 1, 0)),
                ShortcutEntry("fe.pathCopy", ["⌥", "⌘", "C"], L("Yolu kopyala"), "", .pulse("link")),
                ShortcutEntry("fe.all", ["⌘", "A"], L("Tümünü seç"), "", .pulse("checkmark.circle")),
                ShortcutEntry("fe.undo", ["⌘", "Z", "/", "⇧", "⌘", "Z"], L("Geri al / Yinele"), L("Taşıma, kopyalama, yeniden adlandırma ve çöpe atma geri alınır."), .spin("arrow.uturn.backward")),
                ShortcutEntry("fe.drag", ["sf:hand.draw"], L("Sürükle bırak"), L("Aynı diskte taşır, başka diske kopyalar; klasörün simgesine bırakınca içine taşır."), .slide("doc.fill", 1, 0)),
                ShortcutEntry("fe.dragCopy", ["⌥", "sf:hand.draw"], L("Kopyalayarak bırak"), L("⌥ basılıyken bırakınca her zaman kopyalar."), .slide("doc.on.doc", 1, 0)),
                ShortcutEntry("fe.reveal", ["⌥", "⌘", "R"], L("Finder'da göster"), "", .pop("folder")),
                ShortcutEntry("fe.pin", ["⌃", "⌘", "T"], L("Kenar çubuğuna ekle"), "", .pop("pin")),
            ])
            add("files.view", L("Dosyalar: görünüm"), "square.grid.2x2", [
                ShortcutEntry("fv.list", ["⌘", "1"], L("Liste"), "", .pop("list.bullet")),
                ShortcutEntry("fv.grid", ["⌘", "2"], L("Simgeler"), "", .pop("square.grid.2x2")),
                ShortcutEntry("fv.cols", ["⌘", "3"], L("Sütunlar"), "", .pop("rectangle.split.3x1")),
                ShortcutEntry("fv.pinch", ["sf:hand.pinch"], L("Simgeleri büyüt"), L("Simge görünümünde trackpad'de iki parmakla aç ya da kıstır."), .pulse("square.grid.2x2")),
                ShortcutEntry("fv.hidden", ["⇧", "⌘", "."], L("Gizli dosyaları göster"), "", .pulse("eye")),
                ShortcutEntry("fv.sidebar", ["⌥", "⌘", "S"], L("Kenar çubuğu"), "", .slide("sidebar.left", -1, 0)),
                ShortcutEntry("fv.preview", ["⇧", "⌘", "P"], L("Önizleme bölmesi"), "", .slide("sidebar.right", 1, 0)),
                ShortcutEntry("fv.reload", ["⌘", "R"], L("Yenile"), "", .spin("arrow.clockwise")),
                ShortcutEntry("fv.min", ["⌘", "M"], L("Dock'a küçült"), "", .slide("arrow.down.right.and.arrow.up.left", 0, 1)),
                ShortcutEntry("fv.settings", ["⌘", ","], L("Dosyalar Ayarları…"), "", .spin("gearshape")),
                ShortcutEntry("fv.missing", ["⌥", "⌘", ","], L("Missing Ayarları…"), "", .spin("gearshape")),
                ShortcutEntry("fv.hide", ["⌘", "H"], L("Missing'i gizle"), "", .shrink("eye.slash")),
            ])
            add("files.preview", L("Önizleme ve işaretleme"), "eye", [
                demo(.filesPreview, .pop("eye")),
                ShortcutEntry("fp.ql", ["⌘", "Y"], L("Hızlı Bakış"), L("Space ile aynı."), .pop("eye")),
                ShortcutEntry("fp.arrows", ["←", "→", "↑", "↓"], L("Sonraki dosya"), L("Önizleme açıkken oklar seçimi değiştirir, önizleme onu izler."), .cycle),
                ShortcutEntry("fp.dbl", ["sf:cursorarrow.click.2"], L("Uygulamasında aç"), L("Önizlemenin içine çift tıkla."), .pop("arrow.up.forward.app")),
                ShortcutEntry("fp.zoom", FeatureID.optionZoom.isOn ? ["sf:hand.pinch", "/", "⌥", "sf:scroll"] : ["sf:hand.pinch"], L("Fotoğraf ve videoyu yakınlaştır"), L("Trackpad'de iki parmakla aç; kaydırarak gez, çift tıkla sığdır."), .pulse("plus.magnifyingglass")),
                ShortcutEntry("fp.esc", ["Esc"], L("Önizlemeyi kapat"), "", .shrink("xmark")),
                demo(.markup, .slide("pencil.tip", 1, 1)),
                ShortcutEntry("fm.shift", ["⇧", "sf:hand.draw"], L("Düz çiz"), L("Ok yatay, dikey ya da çapraz; dikdörtgen kare, elips daire olur."), .slide("arrow.up.right", 1, -1)),
                ShortcutEntry("fm.undo", ["⌘", "Z", "/", "⇧", "⌘", "Z"], L("Geri al / Yinele"), "", .spin("arrow.uturn.backward")),
                ShortcutEntry("fm.delete", ["⌫"], L("Seçili işareti sil"), "", .shrink("scribble")),
                ShortcutEntry("fm.save", ["↩", "/", "⌘", "S"], L("Kaydet"), "", .pop("checkmark.circle.fill")),
                ShortcutEntry("fm.cancel", ["Esc", "/", "⌘", "W"], L("Vazgeç"), "", .shrink("xmark")),
            ])
            add("files.video", L("Video düzenleyici"), "film", [
                ShortcutEntry("mv.play", ["Space"], L("Oynat / durdur"), "", .pulse("playpause.fill")),
                ShortcutEntry("mv.frame", ["←", "→"], L("Kare kare"), "", .slide("chevron.right", 1, 0)),
                ShortcutEntry("mv.second", ["⇧", "←", "/", "⇧", "→"], L("Saniye saniye"), "", .slide("chevron.right.2", 1, 0)),
                ShortcutEntry("mv.in", ["I", "/", "O"], L("Giriş ve çıkış noktası"), L("Seçilecek aralığın başını ve sonunu koyar."), .pop("selection.pin.in.out")),
                demo(.videoCut, .pulse("scissors")),
                ShortcutEntry("mv.delete", ["⌫"], L("Seçileni sil"), L("Seçili aralığı ya da parçayı çıkarır."), .shrink("film")),
                ShortcutEntry("mv.reorder", ["sf:hand.draw"], L("Parçanın yerini değiştir"), L("Parçayı üstündeki ince şeritten sürükle."), .slide("film", 1, 0)),
                ShortcutEntry("mv.select", ["A"], L("Seçim aracı"), L("Sürüklemek aralık seçer, katman öğesini taşır."), .pop("cursorarrow")),
                ShortcutEntry("mv.slipTool", ["Y"], L("Kaydırma aracı"), L("Parça yerinde ve aynı uzunlukta kalır; sürükleyince videonun hangi kısmı görünecekse o kayar."), .slide("arrow.left.and.right", 1, 0)),
                ShortcutEntry("mv.slip", ["⌥", "sf:hand.draw"], L("Hemen kaydır"), L("Seçim aracındayken parçayı ya da katman öğesini ⌥ ile sürükle."), .slide("arrow.left.and.right", -1, 0)),
                ShortcutEntry("mv.layer", ["sf:hand.draw"], L("Katman öğesini taşı"), L("Başka katmana da olur; en üstteki ya da en alttaki satırın ötesine bırakınca yeni katman açılır. Kenarından sürükle: kırp."), .slide("square.stack", 0, -1)),
                ShortcutEntry("mv.fxDrag", ["sf:hand.draw"], L("Efekt ekle"), L("Efekt kitaplığındaki kartı bir parçanın, katman öğesinin ya da sahnenin üstüne sürükle."), .slide("wand.and.stars", 0, 1)),
                ShortcutEntry("mv.timelineHeight", ["sf:hand.draw"], L("Zaman çizelgesinin yüksekliği"), L("Sahnenin altındaki ayracı yukarı ya da aşağı sürükle; çift tık otomatik yüksekliğe döndürür."), .slide("arrow.up.and.down", 0, -1)),
                ShortcutEntry("mv.zoom", ["⌘", "+", "/", "⌘", "-"], L("Zaman çizelgesini yakınlaştır"), L("Trackpad'de iki parmakla da olur."), .pulse("plus.magnifyingglass")),
                ShortcutEntry("mv.undo", ["⌘", "Z", "/", "⇧", "⌘", "Z"], L("Geri al / Yinele"), "", .spin("arrow.uturn.backward")),
                ShortcutEntry("mv.save", ["⌘", "S"], L("Kaydet"), "", .pop("square.and.arrow.down")),
                ShortcutEntry("mv.esc", ["Esc"], L("Seçimi kaldır, sonra kapat"), "", .shrink("xmark")),
            ])
        }

        // Finder
        let dockFinder = FinderDockSettings.enabled && FilesSettings.enabled
        add("finder", "Finder", "folder", [
            when(FinderMouseNav.enabled, ShortcutEntry("fi.mouse", ["sf:computermouse"], L("Fare yan tuşları"), L("Finder öndeyken farenin geri ve ileri tuşları klasörde geri ve ileri gider."), .slide("chevron.left", -1, 0))),
            when(FileSearchSettings.enabled, ShortcutEntry("fi.list", ["↑", "↓", "↩"], L("Arama listesinde gez ve aç"), L("Finder'ın arama kutusuna yazarken altında çıkan listede."), .cycle)),
            when(FileSearchSettings.enabled, ShortcutEntry("fi.reveal", ["⌘", "↩"], L("Listedekini Finder'da göster"), "", .pop("folder"))),
            when(dockFinder, ShortcutEntry("fi.dock", ["sf:cursorarrow.click"], L("Dock'taki Finder: Dosyalar"), L("Dock'ta Finder'a tıklayınca Dosyalar açılır."), .click("folder.fill"))),
            when(dockFinder, ShortcutEntry("fi.dockAlt", ["⌥", "sf:cursorarrow.click"], L("Gerçek Finder'ı aç"), L("⌥, ⌘, ⌃ ya da ⇧ basılıyken Dock'taki Finder'a tıkla."), .click("folder"))),
        ])

        // Dock
        if DockDragSettings.enabled {
            add("dock", "Dock", "dock.rectangle", [
                ShortcutEntry("dock.drag", ["sf:hand.draw"], L("Dosyayı Dock'taki uygulamada tut"), L("Sürüklerken Dock'taki bir uygulamanın üstünde dur: uygulama hemen öne gelir, dosyayı penceresine bırakırsın."), .slide("doc.fill", 0, 1)),
            ])
        }

        // Fare (yalnız sabit hareketler; kullanıcının tuş eşlemeleri burada değil)
        let mouse = MouseStore.load()
        // ⌥ + tekerlek: Mouse özelliğinden bağımsız
        let optionZoom = when(FeatureID.optionZoom.isOn, ShortcutEntry("mo.optionZoom", ["⌥", "sf:scroll"], L("Tekerlekle yakınlaştır"), L("Chrome'da ve Dosyalar'da, trackpad'de iki parmakla kıstırır gibi."), .pulse("plus.magnifyingglass")))
        if mouse.enabled {
            let r = MouseResolved(MouseLayer.merge([.defaults, mouse.global]))
            var rows: [ShortcutEntry?] = [
                when(r.backForward, ShortcutEntry("mo.back", ["sf:computermouse"], L("Yan tuşlar: geri ve ileri"), L("Farenin geri ve ileri tuşları her uygulamada geri ve ileri gider."), .slide("chevron.left", -1, 0))),
            ]
            for (i, m) in r.scrollModifiers.enumerated() {
                let title: String, motion: ShortcutMotion
                switch m.action {
                case .faster: title = L("Hızlı kaydır"); motion = .slide("chevron.down.2", 0, 1)
                case .swap: title = L("Yatay kaydır"); motion = .slide("arrow.left.and.right", 1, 0)
                case .noSmooth: title = L("Yumuşatmadan kaydır"); motion = .slide("arrow.down", 0, 1)
                case .block: title = L("Kaydırmayı durdur"); motion = .shrink("nosign")
                case .zoom: title = L("Kaydırarak yakınlaştır"); motion = .pulse("plus.magnifyingglass")
                }
                rows.append(ShortcutEntry("mo.mod\(i)", [m.trigger.title, "sf:scroll"], title, L("Basılı tutarken tekerleği çevir."), motion))
            }
            rows.append(when(r.autoScroll, ShortcutEntry("mo.auto", [MouseTrigger.mouse(r.autoScrollButton).title], L("Otomatik kaydır"), L("Tuşa bas, fareyi kaydırmak istediğin yöne götür."), .slide("arrow.up.and.down", 0, 1))))
            rows.append(when(r.gesture, ShortcutEntry("mo.gesture", [MouseTrigger.mouse(r.gestureButton).title, "sf:hand.draw"], L("Hareketle komut"), L("Tuşu basılı tutup fareyi sola, sağa, yukarı ya da aşağı çek."), .slide("arrow.up.left.and.arrow.down.right", 1, -1))))
            rows.append(when(r.redirectToScroll, ShortcutEntry("mo.redirect", [MouseTrigger.mouse(r.redirectButton).title, "sf:hand.draw"], L("Fareyle kaydır"), L("Tuşu basılı tutup fareyi oynatınca sayfa kayar."), .slide("arrow.up.and.down", 0, -1))))
            rows.append(optionZoom)
            add("mouse", L("Fare"), "computermouse", rows)
        } else {
            add("mouse", L("Fare"), "computermouse", [optionZoom])
        }
        return out
    }
}
