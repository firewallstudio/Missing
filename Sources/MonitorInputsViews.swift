import SwiftUI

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
            } else if monitors.displays.isEmpty {
                Text(L("Bağlı harici monitör yok"))
                    .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
            } else {
                ForEach(monitors.displays) { d in SettingsMonitorRow(monitors: monitors, display: d) }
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
                ForEach(monitors.displays) { d in PanelMonitorRow(monitors: monitors, display: d) }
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
            Text(d.ddc ? d.name : L("%@ · desteklemiyor", d.name)).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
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
        Button {
            guard !on else { return }
            monitors.inputs.select(display, value: input.value)
        } label: {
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
        .help(mac ? L("%@ · Bu Mac", input.name) : input.name)
    }
}
