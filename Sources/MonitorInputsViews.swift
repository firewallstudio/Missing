import SwiftUI
import AppKit

// MARK: - Harici monitörler: Ayarlar kartının içi ve menü panelindeki satır
//
// Kart başlığı (Card) Settings.swift'te kalır; içi buradadır. Giriş değiştirme sadece DDC'si çalışan
// monitörde görünür; DDC yoksa (Intel, DisplayLink) yeni bir şey çıkmaz.

/// Ayarlar › Ekran › Harici monitörler kartının içi
struct MonitorsCardContent: View {
    @ObservedObject var monitors: Monitors

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !monitors.ddcAvailable {
                Text(L("Bu Mac'te monitör kontrolü desteklenmiyor (Apple Silicon gerekir)."))
                    .font(.system(size: 11.5)).foregroundStyle(.orange)
            } else if monitors.shownDisplays.isEmpty, monitors.parked.isEmpty {
                Text(L("Bağlı harici monitör yok"))
                    .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
            } else {
                ForEach(monitors.shownDisplays) { d in SettingsMonitorRow(monitors: monitors, display: d) }
                ForEach(monitors.parked) { p in SettingsParkedRow(monitors: monitors, parked: p) }
            }
            HStack {
                Spacer()
                Button { monitors.refresh(rescan: true) } label: { Label(L("Yenile"), systemImage: "arrow.clockwise") }
            }
        }
        .onAppear { monitors.inputs.cardAppeared() }
        .onDisappear { monitors.inputs.cardDisappeared() }
        .alert(monitors.inputs.confirmRequest.map { L("%@ girişine geçilsin mi?", $0.inputName) } ?? "",
               isPresented: Binding(get: { monitors.inputs.confirmRequest != nil },
                                    set: { if !$0, monitors.inputs.confirmRequest != nil { monitors.inputs.answerConfirm(false) } })) {
            Button(L("Geç")) { monitors.inputs.answerConfirm(true) }
            Button(L("Vazgeç"), role: .cancel) { monitors.inputs.answerConfirm(false) }
        } message: {
            Text(L("Monitör o girişe geçer.") + "\n" +
                 L("Orada bir şey bağlı değilse çoğu monitör kendiliğinden geri döner; dönmezse monitörün kendi düğmesini kullan."))
        }
    }
}

/// Bir monitör: parlaklık, ses ve girişler
struct SettingsMonitorRow: View {
    @ObservedObject var monitors: Monitors
    let display: Monitors.Display

    var body: some View {
        let d = display, id = d.id
        let bright = Binding<Double>(get: { monitors.displays.first { $0.id == id }?.brightness ?? 0 },
                                     set: { monitors.setBrightness($0, for: id) })
        let vol = Binding<Double>(get: { monitors.displays.first { $0.id == id }?.volume ?? 0 },
                                  set: { monitors.setVolume($0, for: id) })
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "display")
                Text(d.name).font(.system(size: 13, weight: .semibold))
                if !d.ddc {
                    Text(L("desteklemiyor")).font(.system(size: 10.5)).foregroundStyle(.orange)
                }
            }
            HStack(spacing: 10) {
                Image(systemName: "sun.max.fill").frame(width: 18).foregroundStyle(.white.opacity(0.7))
                Slider(value: bright, in: 0...100)
                Text("\(Int(bright.wrappedValue))").font(.system(size: 11, design: .monospaced)).frame(width: 30, alignment: .trailing)
            }
            .disabled(!d.ddc)
            if monitors.showsVolume(d) {
                HStack(spacing: 10) {
                    Image(systemName: "speaker.wave.2.fill").frame(width: 18).foregroundStyle(.white.opacity(0.7))
                    Slider(value: vol, in: 0...100)
                    Text("\(Int(vol.wrappedValue))").font(.system(size: 11, design: .monospaced)).frame(width: 30, alignment: .trailing)
                }
            }
            if d.ddc {
                Divider().opacity(0.3).padding(.vertical, 2)
                MonitorInputsSection(monitors: monitors, display: d)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.white.opacity(0.05)))
    }
}

/// Ayarlar'da girişler: Tanımla, liste, Dene ve soru
struct MonitorInputsSection: View {
    @ObservedObject var monitors: Monitors
    let display: Monitors.Display

    private var model: MonitorInputsModel { monitors.inputs }

    var body: some View {
        let key = display.key
        let flow = model.flow(for: key)
        if let p = model.profile(for: key), flow != .identifying {
            identified(p, flow: flow)
        } else {
            switch flow {
            case .identifying:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(L("Monitör tanımlanıyor…")).font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                }
                .frame(height: 22)
            case .unsupported:
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(L("Bu monitör giriş değiştirmeyi desteklemiyor"))
                        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.8))
                        .lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 6)
                    Button(L("Yine de dene")) { model.tryAnyway(display) }
                        .help(L("Bazı monitörler yanıt vermez ama komutu yine de uygular"))
                }
            default:
                HStack {
                    Button { model.identify(display) } label: {
                        Label(L("Girişleri tanımla"), systemImage: "rectangle.on.rectangle.angled")
                    }
                    .help(L("Mac, monitörün hangi girişleri olduğunu kendisi öğrenir; hiçbir ayar değişmez"))
                    Spacer()
                }
            }
        }
    }

    @ViewBuilder private func identified(_ p: MonitorProfile, flow: MonitorInputsModel.Flow?) -> some View {
        let key = display.key
        let mac = p.macInput
        // "Şu an": sadece monitörden okunmuş değer; bilinmiyorsa işaret yok
        let current = monitors.displays.first { $0.id == display.id }?.input
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(L("Girişler")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
                if p.estimated {
                    Text(L("tahmini"))
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 1))
                        .help(L("Monitör girişlerini bildirmedi; yaygın girişler gösteriliyor"))
                }
                Spacer()
                Menu {
                    Button(L("Yeniden tanımla")) { model.identify(display) }
                    Menu(L("Bu Mac bu girişte")) {
                        ForEach(p.listedInputs) { i in
                            Button { model.setMacInput(key, value: i.value) } label: {
                                if i.value == mac { Label(i.name, systemImage: "checkmark") } else { Text(i.name) }
                            }
                        }
                    }
                    Menu(L("Ses kaydırıcısı")) {
                        ForEach(MonitorVolumeMode.allCases, id: \.self) { m in
                            Button { model.setVolumeMode(key, m) } label: {
                                if p.volume == m { Label(volumeModeTitle(m), systemImage: "checkmark") } else { Text(volumeModeTitle(m)) }
                            }
                        }
                    }
                    Divider()
                    Button(L("Unut"), role: .destructive) { model.forget(key) }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.system(size: 13))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .tint(.white.opacity(0.6))
                .foregroundStyle(.white.opacity(0.6))
                .help(L("Girişler"))
            }
            ForEach(p.listedInputs) { input in
                inputRow(input, key: key, isMac: input.value == mac, mac: mac, current: current, busy: flow != nil)
                if let q = question(for: input, isMac: input.value == mac, flow: flow) { q }
            }
            addMenu(p, key: key)
            ParkSwitchRow(monitors: monitors, key: key)
                .padding(.top, 4)
        }
    }

    private func volumeModeTitle(_ m: MonitorVolumeMode) -> String {
        switch m {
        case .auto: return L("Otomatik")
        case .show: return L("Hep göster")
        case .hide: return L("Gösterme")
        }
    }

    /// "Giriş ekle": kaldırılanlar, sonra profilde olmayan yaygın girişler, geri kalanı "Diğer" altında
    @ViewBuilder private func addMenu(_ p: MonitorProfile, key: MonitorKey) -> some View {
        let removed = p.removedInputs
        let common = p.missing(from: InputCatalog.common)
        let others = p.missing(from: InputCatalog.others)
        if !removed.isEmpty || !common.isEmpty || !others.isEmpty {
            Menu {
                ForEach(removed) { i in
                    Button { model.add(key, value: i.value) } label: { Label(i.name, systemImage: i.kind.symbol) }
                }
                if !removed.isEmpty, !common.isEmpty || !others.isEmpty { Divider() }
                ForEach(common, id: \.self) { v in
                    Button { model.add(key, value: v) } label: {
                        Label(InputCatalog.displayName(v), systemImage: InputCatalog.describe(v).kind.symbol)
                    }
                }
                if !others.isEmpty {
                    Menu(L("Diğer")) {
                        ForEach(others, id: \.self) { v in
                            Button(InputCatalog.displayName(v)) { model.add(key, value: v) }
                        }
                    }
                }
            } label: {
                Label(L("Giriş ekle"), systemImage: "plus.circle").font(.system(size: 12))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .tint(.white.opacity(0.6))
            .foregroundStyle(.white.opacity(0.6))
            .padding(.leading, 16)
            .padding(.top, 2)
            .help(L("Monitörde olan ama listede olmayan bir girişi ekler"))
        }
    }

    private func inputRow(_ input: MonitorInput, key: MonitorKey, isMac: Bool, mac: Int?, current: Int?, busy: Bool) -> some View {
        let isCurrent = current == input.value
        return HStack(spacing: 8) {
            // Şu an: küçük dolu nokta
            Circle()
                .fill(Color.white.opacity(isCurrent ? 0.85 : 0))
                .frame(width: 6, height: 6)
                .frame(width: 8)
                .help(isCurrent ? L("Monitör şu an bu girişte") : "")
            Image(systemName: input.kind.symbol)
                .font(.system(size: 12))
                .frame(width: 20)
                .foregroundStyle(.white.opacity(0.75))
            InputNameField(name: input.customName ?? "", placeholder: InputCatalog.displayName(input.value)) {
                model.rename(key, value: input.value, to: $0)
            }
            if isMac {
                Text(L("Bu Mac"))
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(Brand.red.opacity(0.85)))
                    .fixedSize()
            }
            Spacer(minLength: 4)
            testMark(input.test)
            // Bu Mac'in girişi kaldırılamaz (panelden geri dönmenin yolu)
            Button { model.remove(key, value: input.value) } label: {
                Image(systemName: "minus.circle")
                    .font(.system(size: 12))
                    .frame(width: 22, height: 20)
                    .foregroundStyle(.white.opacity(0.7))
            }
            .buttonStyle(.borderless)
            .disabled(busy)
            .opacity(isMac ? 0 : 1)
            .allowsHitTesting(!isMac)
            .help(isMac ? "" : L("Girişi kaldır"))
            ZStack(alignment: .trailing) {
                // Aynı genişlik: satırlar hizalı kalsın
                Button(L("Geri dön")) {}.controlSize(.small).hidden()
                if isMac {
                    if let current, current != input.value, !busy {
                        Button(L("Geri dön")) { model.returnToMac(display) }
                            .controlSize(.small)
                            .help(L("Monitörü bu Mac'in girişine geri geçirir"))
                    }
                } else {
                    Button(L("Dene")) { model.requestTest(display, value: input.value) }
                        .controlSize(.small)
                        .disabled(busy || isCurrent)
                        .help(L("Monitörü bu girişe geçirip dener"))
                }
            }
        }
        .frame(minHeight: 24)
        .padding(.vertical, 1)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.white.opacity(isCurrent ? 0.05 : 0)))
        .contextMenu {
            if !isMac {
                Button(L("Bu Mac bu girişte")) { model.setMacInput(key, value: input.value) }
            }
        }
    }

    @ViewBuilder private func testMark(_ t: InputTest) -> some View {
        switch t {
        case .works:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).help(L("Denendi, çalışıyor"))
        case .fails:
            Image(systemName: "xmark.circle.fill").foregroundStyle(.orange).help(L("Denendi, çalışmadı"))
        case .untested:
            Image(systemName: "circle.dashed").foregroundStyle(.white.opacity(0.3)).help(L("Denenmedi"))
        }
    }

    /// Ne gözlendi: kutunun ipucu
    private func observationHelp(_ o: SwitchObservation) -> String {
        if o.resent { return L("Komut iki kez gönderildi ama monitör uygulamadı") }
        return L("Komut gönderildi ama monitör uygulamadı")
    }

    /// Bu girişin altındaki soru / durum satırı
    private func question(for input: MonitorInput, isMac: Bool, flow: MonitorInputsModel.Flow?) -> AnyView? {
        let key = display.key, v = input.value
        switch flow {
        case .switching(v):
            return AnyView(questionBox {
                ProgressView().controlSize(.small)
                Text(L("Geçiliyor…")).font(.system(size: 12))
                Spacer()
            })
        case .returning where isMac:
            return AnyView(questionBox {
                ProgressView().controlSize(.small)
                Text(L("Geçiliyor…")).font(.system(size: 12))
                Spacer()
            })
        case .asking(v):
            return AnyView(questionBox {
                Text(L("%@ girişine geçti mi?", input.name)).font(.system(size: 12, weight: .medium))
                    .lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 6)
                Button(L("Evet")) { model.answer(key, value: v, worked: true) }.controlSize(.small)
                Button(L("Hayır")) { model.answer(key, value: v, worked: false) }.controlSize(.small)
            })
        case .neverLeft(v, let obs):
            return AnyView(questionBox {
                Text(L("Monitör geçmedi")).font(.system(size: 12, weight: .medium))
                    .lineLimit(1).truncationMode(.tail)
                    .help(observationHelp(obs))
                Spacer(minLength: 6)
                if model.nextMethod(for: key) != nil {
                    Button(L("Başka yöntemle dene")) { model.tryAlternate(display, value: v) }.controlSize(.small)
                        .help(L("Bu marka için bilinen başka bir komutu dener"))
                }
                Button(L("Tamam")) { model.dismiss(key) }.controlSize(.small)
            })
        case .returnFailed(let obs) where isMac:
            return AnyView(questionBox {
                Text(L("Monitör geçmedi")).font(.system(size: 12, weight: .medium))
                    .lineLimit(1).truncationMode(.tail)
                    .help(observationHelp(obs))
                Spacer(minLength: 6)
                Button(L("Tamam")) { model.dismiss(key) }.controlSize(.small)
            })
        case .failed(v):
            return AnyView(questionBox {
                Text(L("%@ çalışmadı", input.name)).font(.system(size: 12, weight: .medium))
                    .lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 6)
                Button(L("Başka yöntemle dene")) { model.tryAlternate(display, value: v) }.controlSize(.small)
                    .help(L("Bu marka için bilinen başka bir komutu dener"))
                Button(L("Tamam")) { model.dismiss(key) }.controlSize(.small)
            })
        default:
            return nil
        }
    }

    private func questionBox<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 8) { content() }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Brand.red.opacity(0.18)))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Brand.red.opacity(0.45), lineWidth: 1))
            .padding(.leading, 44)
    }
}

/// Satır içinde yeniden adlandırma: yazarken değil, Return'de ya da odak gidince kaydedilir
private struct InputNameField: View {
    let name: String
    let placeholder: String
    let commit: (String) -> Void
    @State private var text: String
    @FocusState private var focused: Bool

    init(name: String, placeholder: String, commit: @escaping (String) -> Void) {
        self.name = name
        self.placeholder = placeholder
        self.commit = commit
        _text = State(initialValue: name)
    }

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 12.5, weight: .medium))
            .lineLimit(1)
            .frame(maxWidth: 180, alignment: .leading)
            .focused($focused)
            .onSubmit { commit(text) }
            .onChange(of: focused) { f in if !f, text != name { commit(text) } }
            .onChange(of: name) { n in if !focused { text = n } }
            .help(L("Adını değiştirmek için tıkla"))
    }
}

// MARK: - Menü paneli

/// Panelde "Harici monitörler" bölümü
struct PanelMonitorSection: View {
    @ObservedObject var monitors: Monitors

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(LUpper(L("Harici monitörler")))
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.45))
                .padding(.leading, 4)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(monitors.shownDisplays) { d in PanelMonitorRow(monitors: monitors, display: d) }
                ForEach(monitors.parked) { p in PanelParkedRow(monitors: monitors, parked: p) }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.06)))
        }
    }
}

struct PanelMonitorRow: View {
    @ObservedObject var monitors: Monitors
    let display: Monitors.Display

    var body: some View {
        let d = display, id = d.id
        let bright = Binding<Double>(get: { monitors.displays.first { $0.id == id }?.brightness ?? 0 },
                                     set: { monitors.setBrightness($0, for: id) })
        let vol = Binding<Double>(get: { monitors.displays.first { $0.id == id }?.volume ?? 0 },
                                  set: { monitors.setVolume($0, for: id) })
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(d.ddc ? d.name : L("%@ · desteklemiyor", d.name)).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                if let r = monitors.refusal(id) { ParkRefusalLabel(refusal: r) }
            }
            HStack(spacing: 8) {
                Image(systemName: "sun.max.fill").font(.system(size: 11)).frame(width: 16).foregroundStyle(.white.opacity(0.6))
                Slider(value: bright, in: 0...100).tint(Brand.red)
            }
            .disabled(!d.ddc)
            if monitors.showsVolume(d) {
                HStack(spacing: 8) {
                    Image(systemName: "speaker.wave.2.fill").font(.system(size: 11)).frame(width: 16).foregroundStyle(.white.opacity(0.6))
                    Slider(value: vol, in: 0...100).tint(Brand.red)
                }
            }
            if d.ddc, let p = monitors.inputs.profile(for: d.key) {
                inputChips(p)
            }
        }
    }

    @ViewBuilder private func inputChips(_ p: MonitorProfile) -> some View {
        // Vurgulanan: monitörün şu anki girişi (okunan ya da az önce seçilen); bilinmiyorsa hiçbiri
        let current = monitors.displays.first { $0.id == display.id }?.currentInput
        let visible = p.panelInputs
        if visible.contains(where: { $0.value != current }) {
            let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: min(visible.count, 3))
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(visible) { input in chip(input, on: input.value == current, mac: input.value == p.macInput) }
            }
            .padding(.top, 2)
        }
    }

    private func chip(_ input: MonitorInput, on: Bool, mac: Bool) -> some View {
        PanelInputChip(input: input, on: on, mac: mac) {
            guard !on else { return }
            monitors.inputs.select(display, value: input.value)
        }
    }
}

/// Paneldeki giriş düğmesi
private struct PanelInputChip: View {
    let input: MonitorInput
    let on: Bool
    let mac: Bool
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                // Bu Mac'in girişi dizüstü simgesiyle
                Image(systemName: mac ? "laptopcomputer" : input.kind.symbol).font(.system(size: 9.5, weight: .semibold))
                Text(input.shortName)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .frame(height: 26)
            .foregroundStyle(on ? Color.white : Color.white.opacity(0.85))
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? Brand.red : Color.white.opacity(0.08)))
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(MenuRowStyle(radius: 8))
        .disabled(!enabled)
        .opacity(enabled || on ? 1 : 0.4)
        .help(mac ? L("%@ · Bu Mac", input.name) : input.name)
    }
}

// MARK: - Kapalı sayılan monitör

/// "Başka girişteyken kapalı say" anahtarı: Bu Mac'in girişi biliniyorsa ve bu Mac'te kullanılabiliyorsa
struct ParkSwitchRow: View {
    @ObservedObject var monitors: Monitors
    let key: MonitorKey

    var body: some View {
        if monitors.canPark, let p = monitors.inputs.profile(for: key), p.macInput != nil {
            HStack(spacing: 8) {
                Image(systemName: "rectangle.slash")
                    .font(.system(size: 12))
                    .frame(width: 20)
                    .foregroundStyle(.white.opacity(0.75))
                Text(L("Başka girişteyken kapalı say")).font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 6)
                BrandToggle(isOn: Binding(get: { monitors.inputs.profile(for: key)?.parkOnOtherInput ?? false },
                                          set: { monitors.inputs.setParkOnOtherInput(key, $0) }))
            }
            .padding(.leading, 16)
            .help(L("Missing bu monitörü başka bir girişe geçirince Mac onu çıkarılmış sayar: pencereler ve imleç diğer ekranlara geçer. Bu Mac'in girişine dönünce geri gelir."))
        }
    }
}

/// Durum: kapalı sayılıyor / geri getiriliyor / geri gelmedi
private struct ParkStateLabel: View {
    let note: Monitors.ParkNote?
    var size: CGFloat = 11

    var body: some View {
        switch note {
        case .returning:
            HStack(spacing: 4) {
                ProgressView().controlSize(.mini)
                Text(L("Geri getiriliyor…")).font(.system(size: size)).foregroundStyle(.white.opacity(0.6))
            }
        case .didNotReturn:
            Text(L("Geri gelmedi")).font(.system(size: size, weight: .medium)).foregroundStyle(.orange)
                .help(L("Kabloyu çıkarıp yeniden tak ya da monitörün kendi giriş düğmesini kullan"))
        case nil:
            Text(L("Kapalı sayılıyor")).font(.system(size: size)).foregroundStyle(.white.opacity(0.5))
                .help(L("Mac bu ekranı çıkarılmış sayıyor"))
        }
    }
}

/// Kapalı sayılmadı (kısa süre görünür); neden ipucunda
struct ParkRefusalLabel: View {
    let refusal: Monitors.ParkRefusal

    var body: some View {
        Text(L("Kapalı sayılmadı")).font(.system(size: 11)).foregroundStyle(.orange)
            .help(Self.reason(refusal))
    }

    static func reason(_ r: Monitors.ParkRefusal) -> String {
        switch r {
        case .lastDisplay: return L("Başka açık ekran kalmayacaktı")
        case .stillOnMac: return L("Monitör hâlâ bu Mac'in girişinde")
        case .flowRunning: return L("Bir deneme sürüyor")
        case .confirmPending: return L("Başka bir ekranın onayı bekleniyor")
        case .failed: return L("macOS ekranı kapatmadı")
        case .notUnique: return L("Aynı modelden iki monitör ayırt edilemiyor")
        case .unavailable, .featureOff, .switchOff, .builtin, .alreadyParked: return L("Şu an kullanılamıyor")
        }
    }
}

/// "Geri getir": ekranı açar, sonra Bu Mac'in girişine geçirir. Ayarlar'da komşu "Dene" / "Geri dön" gibi küçük düğme;
/// panelde giriş düğmeleriyle aynı görünüm.
private struct BringBackButton: View {
    @ObservedObject var monitors: Monitors
    let id: CGDirectDisplayID
    var panel = false

    var body: some View {
        let busy = monitors.parkNote(id) == .returning
        if panel {
            Button { monitors.bringBack(id) } label: {
                Text(L("Geri getir"))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 9)
                    .frame(height: 22)
                    .foregroundStyle(Color.white.opacity(0.9))
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.10)))
                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(MenuRowStyle(radius: 7))
            .disabled(busy)
            .opacity(busy ? 0.5 : 1)
            .help(L("Ekranı yeniden açar ve monitörü bu Mac'in girişine geçirir"))
        } else {
            Button(L("Geri getir")) { monitors.bringBack(id) }
                .controlSize(.small)
                .disabled(busy)
                .help(L("Ekranı yeniden açar ve monitörü bu Mac'in girişine geçirir"))
        }
    }
}

/// Ayarlar'da kapalı sayılan monitör: ad, durum, Geri getir ve anahtar (kapatınca ekran açılır)
struct SettingsParkedRow: View {
    @ObservedObject var monitors: Monitors
    let parked: ParkedMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "display")
                Text(parked.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                ParkStateLabel(note: monitors.parkNote(parked.displayID), size: 11.5)
                Spacer(minLength: 6)
                BringBackButton(monitors: monitors, id: parked.displayID)
            }
            ParkSwitchRow(monitors: monitors, key: parked.key)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.white.opacity(0.05)))
    }
}

/// Panelde kapalı sayılan monitör: kaydırıcı yok (monitör başka cihazı gösteriyor, DDC'ye güvenilmez);
/// girişler görünür, geçilen giriş vurgulu, Bu Mac'in girişi geri getirir, diğerleri pasif.
struct PanelParkedRow: View {
    @ObservedObject var monitors: Monitors
    let parked: ParkedMonitor

    var body: some View {
        let id = parked.displayID
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(parked.name).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1).truncationMode(.tail)
                ParkStateLabel(note: monitors.parkNote(id))
                Spacer(minLength: 4)
                BringBackButton(monitors: monitors, id: id, panel: true)
            }
            if let p = monitors.inputs.profile(for: parked.key) {
                let visible = p.panelInputs
                let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: max(1, min(visible.count, 3)))
                LazyVGrid(columns: columns, spacing: 4) {
                    ForEach(visible) { input in
                        let mac = input.value == p.macInput
                        PanelInputChip(input: input, on: input.value == parked.input, mac: mac,
                                       enabled: mac && monitors.parkNote(id) != .returning) {
                            if mac { monitors.bringBack(id) }
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
    }
}

// MARK: - Geçici kapatmanın onayı ("Bu çözünürlük kalsın mı?" gibi)

/// Kalan her ekranda gösterilen kart: tek satır, geri sayım, "Kalsın" ve "Geri al"
struct ParkConfirmView: View {
    @ObservedObject var monitors: Monitors
    /// Kartın gösterildiği ekran ("Kalsın" bu ekranı görünür sayar)
    let screenID: CGDirectDisplayID

    var body: some View {
        let c = monitors.pendingConfirm
        HStack(spacing: 12) {
            Image(systemName: "rectangle.slash")
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 32, height: 32)
                .background(Circle().fill(.white.opacity(0.14)))
            Text(L("%@ kapalı sayılıyor", c?.name ?? ""))
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: 240, alignment: .leading)
            Text("\(c?.remaining ?? 0)")
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.6))
                .frame(minWidth: 20)
                .help(L("Yanıt vermezsen bu kadar saniye sonra geri alınır"))
            Button(L("Geri al")) { monitors.undoPark() }
                .buttonStyle(GlassButtonStyle())
            Button(L("Kalsın")) { monitors.keepParked(clickedOn: screenID) }
                .buttonStyle(BrandButtonStyle())
        }
        .foregroundStyle(Color.white)
        .padding(.leading, 10)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .darkGlass(radius: 22)
        .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
        .padding(HUDView.margin)
        .environment(\.colorScheme, .dark)
    }
}

/// Tıklanabilen ama hiçbir zaman anahtar / ana pencere olmayan, odak çalmayan panel
final class ParkConfirmPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Onay panelleri: kalan her etkin ekranda bir tane, ekranın üst ortasında, normal pencerelerin üstünde, tüm Masaüstlerinde.
@MainActor final class ParkConfirmPanels {
    static let shared = ParkConfirmPanels()
    private var panels: [ParkConfirmPanel] = []

    /// Panel kurulur (gösterilmez). Deneme düzeneği de bunu kullanıp ekran dışında, saydam çizer.
    static func makePanel(monitors: Monitors, screenID: CGDirectDisplayID) -> ParkConfirmPanel {
        let p = ParkConfirmPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 90),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .floating
        p.isFloatingPanel = true
        p.hidesOnDeactivate = false
        p.becomesKeyOnlyIfNeeded = true
        p.isReleasedWhenClosed = false
        p.animationBehavior = .none
        p.appearance = NSAppearance(named: .darkAqua)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        let host = GlassHostingView(rootView: ParkConfirmView(monitors: monitors, screenID: screenID))
        p.contentView = host
        p.setContentSize(host.fittingSize)
        return p
    }

    func show(on ids: [CGDirectDisplayID], monitors: Monitors) {
        hide()
        for id in ids {
            guard let screen = NSScreen.screens.first(where: {
                ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) == id
            }) else { continue }
            let p = Self.makePanel(monitors: monitors, screenID: id)
            let f = screen.visibleFrame, size = p.frame.size
            p.setFrameOrigin(NSPoint(x: (f.midX - size.width / 2).rounded(), y: f.maxY - size.height - 40))
            p.orderFrontRegardless()      // öne çıkar ama etkinleştirmez, odak almaz
            panels.append(p)
        }
    }

    func hide() {
        panels.forEach { $0.orderOut(nil) }
        panels = []
    }
}
