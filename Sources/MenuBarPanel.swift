import Cocoa
import SwiftUI

// MARK: - Menü çubuğu paneli
//
// Missing simgesine tıklayınca açılan cam panel (Denetim Merkezi gibi): üstte ses çıkışı,
// ortada büyük hızlı eylem kutucukları, altta monitör kaydırıcıları ve ayarlar.
// Düz bir menü listesi yerine; dışarı tıklayınca ya da Esc ile kapanır.

/// Panelin AppDelegate'ten aldığı eylemler ve anlık durumlar
final class MenuBarActions: ObservableObject {
    var tile: () -> Void = {}
    var capture: (CaptureAction) -> Void = { _ in }
    var stopRecording: () -> Void = {}
    var openSettings: (SettingsPage) -> Void = { _ in }
    var openMouse: () -> Void = {}
    var checkUpdates: () -> Void = {}
    var installUpdate: () -> Void = {}
    var quit: () -> Void = {}
    var isRecording: () -> Bool = { false }
    var eqChanged: () -> Void = {}
    /// Dosyalar penceresini aç (açıksa öne getir)
    var openFiles: () -> Void = {}
    /// ⌘Space dosya arama penceresi
    var openFileSearch: () -> Void = {}
    /// Ses kısayolundaki gibi sıradaki ses cihazına geç
    var nextAudioDevice: () -> Void = {}

    func refresh() { objectWillChange.send() }
}

private final class MenuPanelWindow: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor final class MenuBarPanelController: NSObject {
    let actions = MenuBarActions()
    private var panel: NSPanel?
    private var clickMonitor: Any?
    private var keyMonitor: Any?
    /// Kendi pencerelerimizdeki (Dosyalar, Ayarlar) tıklamalar global monitöre düşmez; onları yerelde yakala
    private var localClickMonitor: Any?
    private var spaceObserver: NSObjectProtocol?
    var onVisibilityChanged: (Bool) -> Void = { _ in }

    var isVisible: Bool { panel?.isVisible == true }

    func toggle(below button: NSStatusBarButton?) {
        if isVisible { close() } else { show(below: button) }
    }

    func show(below button: NSStatusBarButton?) {
        DeviceStore.shared.refresh()
        // Monitör bölümü panelde gizliyse DDC okunmaz
        let monitorsRead = MonitorSettings.showInMenu && MenuBarLayoutStore.shared.layout.isOn(section: .monitors)
        if monitorsRead { Monitors.shared.refresh() }
        // Monitörün sesi ilk seferde okunamadıysa panel açılınca yeniden denenir
        VolumeControl.shared.retryRead(alreadyReading: monitorsRead)
        actions.refresh()
        let p = panel ?? make()
        panel = p
        let size = p.contentView?.fittingSize ?? NSSize(width: 340, height: 420)
        var origin = NSPoint(x: 0, y: 0)
        if let b = button, let w = b.window {
            let r = w.convertToScreen(b.convert(b.bounds, to: nil))
            origin = NSPoint(x: r.midX - size.width / 2, y: r.minY - size.height - 6)
            if let screen = w.screen {
                let vf = screen.visibleFrame
                origin.x = min(max(origin.x, vf.minX + 8), vf.maxX - size.width - 8)
            }
        }
        p.setFrame(NSRect(origin: origin, size: size), display: true)
        p.alphaValue = 0
        // Uygulamayı öne getirme: getirirsek açık Dosyalar / Ayarlar pencereleri de öne gelir.
        // Panel etkinleştirmeyen panel; uygulama arkada kalsa da klavyeyi alır.
        p.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            p.animator().alphaValue = 1
        }
        installMonitors()
        onVisibilityChanged(true)
    }

    func close() {
        guard let p = panel, p.isVisible else { return }
        removeMonitors()
        p.orderOut(nil)
        onVisibilityChanged(false)
    }

    /// Bir eylemden önce paneli kapat, eylemi bir sonraki turda çalıştır (panel ekran görüntüsüne girmesin)
    func run(after delay: Double = 0.12, _ action: @escaping () -> Void) {
        close()
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { action() }
    }

    private func make() -> NSPanel {
        let p = MenuPanelWindow(contentRect: NSRect(x: 0, y: 0, width: 340, height: 420),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .popUpMenu
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        p.appearance = NSAppearance(named: .darkAqua)
        let view = MenuBarView(actions: actions, store: DeviceStore.shared, updater: Updater.shared,
                               monitors: Monitors.shared, layout: MenuBarLayoutStore.shared, controller: self)
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: 340, height: 420)
        p.contentView = host
        return p
    }

    private func installMonitors() {
        removeMonitors()
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] e in
            guard let self, let p = self.panel else { return e }
            // Panelin kendisine ve menü çubuğu simgesine tıklama kapatmaz (simge zaten aç/kapa yapar)
            if e.window === p || e.window?.className.contains("StatusBar") == true { return e }
            // Panelin açtığı menü / açılır pencereler de kapatmasın
            if let w = e.window, w.parent === p || w.level.rawValue >= NSWindow.Level.popUpMenu.rawValue { return e }
            self.close()
            return e
        }
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, self.panel?.isKeyWindow == true else { return e }
            if e.keyCode == 53 { self.close(); return nil }   // Esc
            return e
        }
    }

    private func removeMonitors() {
        if let m = clickMonitor { NSEvent.removeMonitor(m) }
        if let m = keyMonitor { NSEvent.removeMonitor(m) }
        if let m = localClickMonitor { NSEvent.removeMonitor(m) }
        if let o = spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(o) }
        clickMonitor = nil
        keyMonitor = nil
        localClickMonitor = nil
        spaceObserver = nil
    }
}

// MARK: - Görünüm

struct MenuBarView: View {
    @ObservedObject var actions: MenuBarActions
    @ObservedObject var store: DeviceStore
    @ObservedObject var updater: Updater
    @ObservedObject var monitors: Monitors
    @ObservedObject var layout: MenuBarLayoutStore
    /// Duyduğun çıkışın ses düzeyi (yoksa bölüm gizli)
    @ObservedObject var volume: VolumeControl = .shared
    /// nil: Ayarlar'daki önizleme (hiçbir eylem çalışmaz)
    let controller: MenuBarPanelController?
    /// Ayarlar'daki küçük önizleme: cam bulanıklığı yerine düz koyu zemin
    var preview = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if updater.updateAvailable, let v = updater.latest?.version { updateBanner(v) }
            if needsAccess { accessBanner }
            ForEach(shownSections) { section($0) }
        }
        .padding(14)
        .frame(width: 340)
        .fixedSize(horizontal: false, vertical: true)
        .background(
            ZStack {
                if preview { Color(white: 0.13) } else { GlassBlur(material: .hudWindow) }
                Color.black.opacity(0.25)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    private var needsAccess: Bool {
        #if SNAPSHOT
        return false
        #else
        // Yalnız sorabilecek açık bir özellik istiyorsa (hiçbiri istemiyorsa izin okunmaz bile)
        return !preview && PermissionNeeds.accessibilityPrompt && !PermissionAccess.axTrusted()
        #endif
    }

    /// Paneli kapatıp eylemi çalıştır; önizlemede hiçbir şey yapma
    private func run(after delay: Double = 0.12, _ action: @escaping () -> Void) {
        controller?.run(after: delay, action)
    }

    // MARK: Düzen

    /// Düzende açık, özelliği açık ve gösterecek bir şeyi olan bölümler, kullanıcının sırasıyla
    private var shownSections: [MenuBarSectionID] {
        let l = layout.layout
        return l.sectionOrder.filter { s in
            guard l.isOn(section: s), s.isAvailable else { return false }
            switch s {
            case .monitors: return !monitors.displays.isEmpty || !monitors.parked.isEmpty
            case .quick: return !shownTiles.isEmpty
            default: return true
            }
        }
    }

    private var shownTiles: [MenuBarTileID] {
        let l = layout.layout
        return l.tileOrder.filter { l.isOn(tile: $0) && $0.isAvailable }
    }

    @ViewBuilder private func section(_ s: MenuBarSectionID) -> some View {
        switch s {
        case .audio: audioSection
        case .volume: VolumePanelRow(volume: volume)
        case .equalizer: eqSection
        case .quick: quickGrid
        case .awake: awakeSection
        case .monitors: PanelMonitorSection(monitors: monitors)
        case .footer: footer
        case .cleanup:
            PanelCleanupSection { target in
                run {
                    CleanupController.shared.section = target
                    actions.openSettings(.cleanup)
                }
            }
        }
    }

    // MARK: Üst

    private var header: some View {
        HStack(spacing: 8) {
            Image(nsImage: Brand.leaf).resizable().frame(width: 20, height: 20)
            Text("Missing").font(.system(size: 14, weight: .bold))
            Spacer()
            iconButton("gearshape.fill", L("Ayarlar…")) { run { actions.openSettings(.general) } }
            iconButton("power", L("Missing'den Çık")) { actions.quit() }
        }
    }

    private func iconButton(_ symbol: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 28, height: 28)
                .background(Circle().fill(.white.opacity(0.10)))
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func updateBanner(_ v: String) -> some View {
        Button { run { actions.installUpdate() } } label: {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill").font(.system(size: 16))
                Text(L("Güncelleme var: %@ · Yükle", v)).font(.system(size: 12, weight: .semibold))
                Spacer()
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Brand.red))
        }
        .buttonStyle(.plain)
    }

    private var accessBanner: some View {
        Button { run { SettingsModel.open("Privacy_Accessibility") } } label: {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(L("Erişilebilirlik izni ver")).font(.system(size: 12, weight: .medium))
                Spacer()
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
    }

    // MARK: Ses

    private var audioSection: some View {
        let rows = layout.layout.audioRows(store.rows)
        return VStack(alignment: .leading, spacing: 6) {
            sectionTitle(L("Ses çıkışı"))
            VStack(spacing: 2) {
                ForEach(rows) { row in deviceRow(row) }
            }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.06)))
            if store.passthroughActive {
                Text(L("eqMac üzerinden yönlendiriliyor")).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5))
            }
        }
    }

    private func deviceRow(_ row: DeviceRow) -> some View {
        Button { store.switchTo(uid: row.id) } label: {
            HStack(spacing: 10) {
                Image(systemName: row.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(row.isCurrent ? Brand.red : Color.white.opacity(0.12)))
                Text(row.name).font(.system(size: 12.5, weight: row.isCurrent ? .semibold : .regular)).lineLimit(1)
                Spacer()
                if row.isCurrent {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white.opacity(0.7))
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(MenuRowStyle())
    }

    // MARK: Ekolayzır

    /// Hızlı ön ayarlar ve ön kazanç. Ön ayara basmak ekolayzırı açar; seçiliye tekrar basmak kapatır.
    private var eqSection: some View {
        let on = EQSettings.enabled
        // Ön ayar ve ön kazanç satırları ekolayzır, son satır dengeleyici özelliği açıkken
        let eqFeature = FeatureID.equalizer.isOn
        let gains = EQSettings.gains
        let current = EQSettings.presets.firstIndex { zip($0.gains, gains).allSatisfy { abs($0 - $1) < 0.05 } }
        let preamp = Binding<Double>(get: { EQSettings.preamp }, set: { v in
            EQSettings.preamp = (v * 2).rounded() / 2
            Equalizer.shared.settingsChanged()
            eqChanged()
        })
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                sectionTitle(eqFeature ? L("Ekolayzır") : L("Ses dengeleyici"))
                Spacer()
                if on && eqFeature {
                    Text(current.map { EQSettings.presets[$0].name } ?? L("Özel"))
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Brand.red)
                        .lineLimit(1)
                }
                if let err = Equalizer.shared.lastError, on || LevelerSettings.enabled {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10)).foregroundStyle(.orange)
                        .help(err)
                }
                Button { run { actions.openSettings(.audio) } } label: {
                    Image(systemName: "gearshape.fill").font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                        .frame(width: 18, height: 18).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L("Ayarlar…"))
            }
            if eqFeature {
            HStack(spacing: 5) {
                Button { setEQ(!on) } label: {
                    Image(systemName: "slider.vertical.3")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(on ? Brand.red : Color.white.opacity(0.10)))
                        .foregroundStyle(on ? .white : .white.opacity(0.6))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(on ? L("Ekolayzırı kapat") : L("Ekolayzırı aç"))
                ForEach(EQSettings.presets.indices, id: \.self) { i in
                    let selected = on && current == i
                    awakeChip(EQSettings.presets[i].name, on: selected) {
                        if selected { setEQ(false); return }
                        EQSettings.gains = EQSettings.presets[i].gains
                        Equalizer.shared.settingsChanged()
                        if !on { setEQ(true) } else { eqChanged() }
                    }
                }
            }
            HStack(spacing: 8) {
                Image(systemName: "dial.medium.fill").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                    .frame(width: 28)
                    .help(L("Ön kazanç"))
                Slider(value: preamp, in: -12...12).tint(Brand.red)
                Text(SettingsView.db(EQSettings.preamp))
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(on ? 0.8 : 0.45))
                    .frame(width: 54, alignment: .trailing)
                    .onTapGesture(count: 2) { preamp.wrappedValue = 0 }
                    .help(L("Sıfırlamak için çift tıkla"))
            }
            .padding(.trailing, 2)
            }
            if FeatureID.leveler.isOn { levelerRow }
        }
    }

    /// Ses dengeleyici: aç / kapa ve hedef seviye
    private var levelerRow: some View {
        let on = LevelerSettings.enabled
        let level = Binding<Double>(get: { LevelerSettings.level }, set: { v in
            LevelerSettings.level = v.rounded()
            Equalizer.shared.settingsChanged()
            eqChanged()
        })
        return HStack(spacing: 8) {
            Button {
                LevelerSettings.enabled = !on
                Equalizer.shared.apply()
                eqChanged()
            } label: {
                Image(systemName: "waveform.path")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(on ? Brand.red : Color.white.opacity(0.10)))
                    .foregroundStyle(on ? .white : .white.opacity(0.6))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(on ? L("Ses dengeleyiciyi kapat") : L("Ses dengeleyiciyi aç: her ses aynı yükseklikte"))
            Slider(value: level, in: 0...100).tint(Brand.red)
                .disabled(!on)
                .opacity(on ? 1 : 0.5)
            Text(LPercent(Int(LevelerSettings.level)))
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(on ? 0.8 : 0.45))
                .frame(width: 54, alignment: .trailing)
        }
        .padding(.trailing, 2)
    }

    private func setEQ(_ v: Bool) {
        EQSettings.enabled = v
        Equalizer.shared.apply()
        eqChanged()
    }

    private func eqChanged() {
        actions.eqChanged()
        actions.refresh()
    }

    // MARK: Hızlı eylemler

    /// Kullanıcının seçtiği kutucuklar, iki sütun. Tek kalan son kutucuk tam genişlikte.
    private var quickGrid: some View {
        let tiles = shownTiles
        let rows = stride(from: 0, to: tiles.count, by: 2).map { Array(tiles[$0..<min($0 + 2, tiles.count)]) }
        return VStack(alignment: .leading, spacing: 6) {
            sectionTitle(L("Hızlı"))
            VStack(spacing: 8) {
                ForEach(rows, id: \.first) { pair in
                    HStack(spacing: 8) {
                        ForEach(pair) { quickTile($0) }
                    }
                }
            }
        }
    }

    /// Kutucuğun paneldeki hali: simge, ad, ipucu, durum ve eylem
    private struct TileSpec {
        var symbol: String
        var title: String
        var help: String?
        var active = false
        var action: () -> Void
    }

    private func spec(_ t: MenuBarTileID) -> TileSpec {
        switch t {
        case .tile:
            return TileSpec(symbol: t.icon, title: t.title, help: ShortcutText.tip(.tile)) { run { actions.tile() } }
        case .area:
            return TileSpec(symbol: t.icon, title: t.title, help: ShortcutText.tip(.area)) { run(after: 0.25) { actions.capture(.area) } }
        case .record:
            if actions.isRecording() {
                return TileSpec(symbol: "stop.circle.fill", title: L("Kaydı durdur"), help: ShortcutText.tip(.video), active: true) {
                    run { actions.stopRecording() }
                }
            }
            return TileSpec(symbol: t.icon, title: t.title, help: ShortcutText.tip(.video)) { run(after: 0.25) { actions.capture(.recordScreen) } }
        case .scroll:
            return TileSpec(symbol: t.icon, title: t.title, help: ShortcutText.tip(.scroll)) { run(after: 0.25) { actions.capture(.scroll) } }
        case .screen:
            return TileSpec(symbol: t.icon, title: t.title, help: ShortcutText.tip(.screen)) { run(after: 0.25) { actions.capture(.screen) } }
        case .window:
            return TileSpec(symbol: t.icon, title: t.title, help: nil) { run(after: 0.25) { actions.capture(.window) } }
        case .power:
            let p = PowerProfiles.shared.current ?? (PowerProfiles.shared.onBattery ? .saver : .performance)
            return TileSpec(symbol: p.symbol, title: t.title, help: L("Güç: %@", p.title) + " · " + p.detail, active: p == .saver) {
                PowerProfiles.shared.toggle()
                actions.refresh()
            }
        case .shortcuts:
            return TileSpec(symbol: t.icon, title: t.title, help: nil) { run { actions.openSettings(.shortcuts) } }
        case .mouse:
            let on = MouseEngine.shared.config.enabled
            return TileSpec(symbol: t.icon, title: t.title, help: on ? L("Açık") : L("Kapalı"), active: on) {
                run { actions.openMouse() }
            }
        case .files:
            return TileSpec(symbol: t.icon, title: t.title, help: nil) { run { actions.openFiles() } }
        case .fileSearch:
            return TileSpec(symbol: t.icon, title: t.title, help: ShortcutText.tip(.fileSearch)) { run { actions.openFileSearch() } }
        case .cleanup:
            return TileSpec(symbol: t.icon, title: t.title, help: nil) { run { actions.openSettings(.cleanup) } }
        case .keepAwake:
            let awake = KeepAwake.shared
            return TileSpec(symbol: t.icon, title: t.title, help: awake.statusText, active: awake.isOn) {
                guard controller != nil else { return }
                awake.toggle()
                actions.refresh()
            }
        case .equalizer:
            let on = EQSettings.enabled
            return TileSpec(symbol: t.icon, title: t.title, help: on ? L("Ekolayzırı kapat") : L("Ekolayzırı aç"), active: on) {
                guard controller != nil else { return }
                setEQ(!on)
            }
        case .nextAudio:
            return TileSpec(symbol: t.icon, title: t.title, help: store.nextDevice().map { L("Sıradaki: %@", $0.name) }) {
                guard controller != nil else { return }
                actions.nextAudioDevice()
                actions.refresh()
            }
        case .settings:
            return TileSpec(symbol: t.icon, title: t.title, help: nil) { run { actions.openSettings(.general) } }
        }
    }

    private func quickTile(_ t: MenuBarTileID) -> some View {
        let s = spec(t)
        return Button(action: s.action) {
            HStack(spacing: 9) {
                Image(systemName: s.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(s.active ? Color.white : Brand.red))
                    .foregroundStyle(s.active ? Brand.red : .white)
                Text(s.title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(s.active ? Brand.red.opacity(0.35) : Color.white.opacity(0.08)))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(MenuRowStyle(radius: 14))
        .help(s.help ?? "")
    }

    // MARK: Uyanık tut

    /// Tek seçimli hızlı ayar: bir süre ya da seçilen uygulama açık kaldıkça. Seçiliye tekrar basınca kapanır.
    private var awakeSection: some View {
        let awake = KeepAwake.shared
        // Açık uygulamalar, ada göre: hangisi önde olursa olsun sıra değişmez
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != nil && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
            .sorted { ($0.localizedName ?? "").localizedCaseInsensitiveCompare($1.localizedName ?? "") == .orderedAscending }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                sectionTitle(L("Uyanık tut"))
                Spacer()
                if awake.isOn {
                    Text(awake.statusText)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(awake.isHolding ? Brand.red : .white.opacity(0.5))
                        .lineLimit(1)
                }
                Button { run { actions.openSettings(.awake) } } label: {
                    Image(systemName: "gearshape.fill").font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                        .frame(width: 18, height: 18).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L("Ayarlar…"))
            }
            HStack(spacing: 5) {
                Image(systemName: awake.isOn ? KeepAwake.symbol : "cup.and.saucer")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(awake.isOn ? Brand.red : Color.white.opacity(0.10)))
                    .foregroundStyle(awake.isOn ? .white : .white.opacity(0.6))
                ForEach(KeepAwakeDuration.allCases.filter { $0 != .forever } + [.forever]) { d in
                    awakeChip(d.short, on: awake.choice == .duration(d)) { awake.select(.duration(d)) }
                }
            }
            if !apps.isEmpty || awake.choice.map({ if case .app = $0 { return true } else { return false } }) == true {
                HStack(spacing: 8) {
                    Text(L("Program açıkken"))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize()
                    Spacer(minLength: 4)
                    Picker("", selection: Binding<String>(
                        get: { if case .app(let id)? = awake.choice { return id } else { return "" } },
                        set: { id in
                            if id.isEmpty { awake.end() } else { awake.begin(app: id) }
                            actions.refresh()
                        })) {
                        Text(L("Program seç")).tag("")
                        Divider()
                        ForEach(apps, id: \.processIdentifier) { a in
                            HStack {
                                Image(nsImage: Self.menuIcon(a.icon))
                                Text(a.localizedName ?? a.bundleIdentifier ?? "?")
                            }
                            .tag(a.bundleIdentifier ?? "")
                        }
                    }
                    .labelsHidden()
                    .frame(width: 180)
                }
                .padding(.leading, 4)
            }
        }
    }

    /// Açılır listede 16 pt'lik uygulama simgesi
    private static func menuIcon(_ icon: NSImage?) -> NSImage {
        guard let copy = icon?.copy() as? NSImage else { return NSImage() }
        copy.size = NSSize(width: 16, height: 16)
        return copy
    }

    private func awakeChip(_ title: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button {
            action()
            actions.refresh()
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(on ? Brand.red : Color.white.opacity(0.08)))
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(MenuRowStyle(radius: 9))
    }

    // MARK: Alt

    private var footer: some View {
        HStack {
            Button { run { actions.checkUpdates() } } label: {
                Label(L("Güncellemeleri denetle…"), systemImage: "arrow.triangle.2.circlepath").font(.system(size: 11.5))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.6))
            Spacer()
            Button { run { actions.openSettings(.request) } } label: {
                Label(L("Özellik iste"), systemImage: "lightbulb").font(.system(size: 11.5))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.6))
        }
    }

    private func sectionTitle(_ s: String) -> some View {
        Text(LUpper(s))
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.white.opacity(0.45))
            .padding(.leading, 4)
    }
}

/// Üstüne gelince hafifçe aydınlanan satır
// MARK: - Temizlik bölümü

/// Panelde "Temizlik": başlangıç diskinin doluluğu ve Temizlik sayfasının bölümlerine kestirmeler.
/// Panelden hiçbir şey silinmez; düğmeler Ayarlar › Temizlik'i o bölümde açar.
struct PanelCleanupSection: View {
    /// Seçilen bölümü aç (önizlemede hiçbir şey yapmaz)
    let open: (CleanupSection) -> Void

    private struct Disk: Equatable {
        var name: String
        var free: Int64
        var total: Int64
        var used: Double { total > 0 ? min(1, max(0, 1 - Double(free) / Double(total))) : 0 }
    }

    @State private var disk: Disk?
    private static let shortcuts: [CleanupSection] = [.clean, .memory, .uninstall, .analyze]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(LUpper(L("Temizlik")))
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.45))
                .padding(.leading, 4)
            VStack(alignment: .leading, spacing: 9) {
                if let d = disk {
                    Button { open(.status) } label: { diskRow(d) }
                        .buttonStyle(.plain)
                        .help(L("Sistem durumu"))
                }
                HStack(spacing: 6) {
                    ForEach(Self.shortcuts) { s in
                        Button { open(s) } label: {
                            VStack(spacing: 4) {
                                Image(systemName: s.icon).font(.system(size: 13, weight: .semibold)).frame(height: 16)
                                Text(s.shortTitle).font(.system(size: 10.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(MenuRowStyle(radius: 10))
                        .help(s.title)
                    }
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.06)))
        }
        .onAppear { disk = Self.readDisk() }
    }

    private func diskRow(_ d: Disk) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "internaldrive.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                Text(d.name).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                Spacer(minLength: 8)
                Text(L("%@ boş", ByteCountFormatter.string(fromByteCount: d.free, countStyle: .file)))
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.6))
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.12))
                    Capsule().fill(d.used > 0.9 ? Brand.red : Color.white.opacity(0.75))
                        .frame(width: max(4, g.size.width * d.used))
                }
            }
            .frame(height: 4)
        }
        .contentShape(Rectangle())
    }

    /// Başlangıç diski: ad, boş alan (silinebilir önbellekler dahil, Finder'ın gösterdiği) ve toplam
    private static func readDisk() -> Disk? {
        let keys: Set<URLResourceKey> = [.volumeLocalizedNameKey, .volumeAvailableCapacityForImportantUsageKey,
                                         .volumeAvailableCapacityKey, .volumeTotalCapacityKey]
        guard let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys), let total = v.volumeTotalCapacity, total > 0
        else { return nil }
        let free = v.volumeAvailableCapacityForImportantUsage ?? Int64(v.volumeAvailableCapacity ?? 0)
        return Disk(name: v.volumeLocalizedName ?? L("Disk"), free: free, total: Int64(total))
    }
}

struct MenuRowStyle: ButtonStyle {
    var radius: CGFloat = 9

    func makeBody(configuration: Configuration) -> some View {
        MenuRowBody(configuration: configuration, radius: radius)
    }

    private struct MenuRowBody: View {
        let configuration: ButtonStyleConfiguration
        let radius: CGFloat
        @State private var hover = false

        var body: some View {
            configuration.label
                .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(.white.opacity(configuration.isPressed ? 0.14 : (hover ? 0.07 : 0))))
                .onHover { hover = $0 }
        }
    }
}
