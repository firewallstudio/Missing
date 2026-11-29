import Cocoa
import Combine

// MARK: - Giriş profilleri ve akışlar (Tanımla, Dene, soru)
//
// Profil monitörün EDID kimliğiyle saklanır; monitör çıkarılıp takılınca (yeni CGDirectDisplayID ile bile)
// kendiliğinden bulunur. Akışların durumu bellekte, kimliğe bağlı: monitör girişi değiştirip Mac'ten
// kopunca soru kaybolmaz, geri gelince sorulur.

/// Ayarlar'da onay penceresi için istek
struct InputConfirm: Identifiable, Equatable {
    let id = UUID()
    let monitor: String
    let value: Int
    let inputName: String
}

@MainActor final class MonitorInputsModel: ObservableObject {
    enum Flow: Equatable {
        /// Otomatik kısım sürüyor
        case identifying
        /// Monitör DDC'de hiç yanıt vermedi
        case unsupported
        /// Geçiş gönderildi, sonucu bekleniyor
        case switching(Int)
        /// "HDMI 2'ye geçti mi?"
        case asking(Int)
        /// Monitör hiç ayrılmadı: hâlâ eski girişte
        case neverLeft(Int)
        /// "Hayır" dendi ve denenmemiş başka bir yöntem var
        case failed(Int)
    }

    @Published private(set) var profiles: [String: MonitorProfile]
    @Published private(set) var flows: [String: Flow] = [:]
    /// Ayarlar'daki onay penceresi (görünümün .alert'i bunu gösterir)
    @Published var confirmRequest: InputConfirm?

    weak var monitors: Monitors?
    let store: MonitorProfileStore
    private let after: (TimeInterval, @escaping () -> Void) -> Void
    /// Onay sorusu. Varsayılanı Ayarlar'daki pencereyi açar; deneme düzeneği kendi kapanışını verir.
    var confirm: ((InputConfirm, @escaping (Bool) -> Void) -> Void)?
    private var confirmCompletion: ((Bool) -> Void)?
    /// Geçişten sonra monitörün ayrılıp ayrılmadığına bakmadan önce beklenen süre
    var checkDelay: TimeInterval = 3
    /// Geçişten önce okunan giriş (ayrılmadı mı diye karşılaştırmak için)
    private var beforeSwitch: [String: Int] = [:]
    private var switchToken: [String: UUID] = [:]

    init(store: MonitorProfileStore, after: @escaping (TimeInterval, @escaping () -> Void) -> Void) {
        self.store = store
        self.after = after
        profiles = store.load()
    }

    func profile(for key: MonitorKey) -> MonitorProfile? { profiles[key.string] }
    func flow(for key: MonitorKey) -> Flow? { flows[key.string] }

    private func display(_ key: MonitorKey) -> Monitors.Display? {
        monitors?.displays.first { $0.key == key }
    }

    private func save() { store.save(profiles) }

    private func update(_ key: MonitorKey, _ change: (inout MonitorProfile) -> Void) {
        guard var p = profiles[key.string] else { return }
        change(&p)
        profiles[key.string] = p
        save()
    }

    /// Mac'in şu an bağlı olduğu giriş: son okunan, yoksa tanımlarken okunan
    func macInput(for d: Monitors.Display) -> Int? {
        d.input ?? profile(for: d.key)?.macInput
    }

    // MARK: Tanımla

    func identify(_ d: Monitors.Display) {
        guard let t = d.transport, flows[d.key.string] != .identifying, let monitors else { return }
        let key = d.key, name = d.name, id = d.id
        flows[key.string] = .identifying
        monitors.io.async {
            let outcome = InputIdentifier.run(t, vendor: key.vendor, product: key.product)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.finishIdentify(key: key, id: id, name: name, outcome: outcome) }
            }
        }
    }

    private func finishIdentify(key: MonitorKey, id: CGDirectDisplayID, name: String, outcome: IdentifyOutcome) {
        if outcome.silent {
            flows[key.string] = .unsupported
            return
        }
        flows[key.string] = nil
        let old = profiles[key.string]
        var p = MonitorProfile(name: name, method: outcome.method, inputs: outcome.inputs.map(MonitorInput.init(value:)),
                               macInput: outcome.current, identifiedAt: Date(), estimated: outcome.estimated,
                               capabilities: outcome.capabilities.text)
        if let old { carryOver(from: old, into: &p) }
        profiles[key.string] = p
        save()
        monitors?.noteInput(outcome.current, for: id)
    }

    /// Yeniden tanımlarken: hâlâ var olan girişlerin adı, gizliliği ve deneme sonucu korunur;
    /// kullanıcı başka yöntem denediyse o yöntem kalır
    private func carryOver(from old: MonitorProfile, into p: inout MonitorProfile) {
        for i in p.inputs.indices {
            guard let o = old.inputs.first(where: { $0.value == p.inputs[i].value }) else { continue }
            p.inputs[i].customName = o.customName
            p.inputs[i].hidden = o.hidden
            p.inputs[i].test = o.test
        }
        if old.triedMethods.contains(old.method), old.method != .standard60 {
            p.method = old.method
        }
        p.triedMethods = old.triedMethods
    }

    /// Monitör yanıt vermedi ama kullanıcı yine de denemek istiyor: tahmini liste
    func tryAnyway(_ d: Monitors.Display) {
        flows[d.key.string] = nil
        var p = MonitorProfile(name: d.name, method: .standard60, inputs: InputCatalog.fallback.map(MonitorInput.init(value:)),
                               macInput: nil, identifiedAt: Date(), estimated: true, capabilities: nil)
        if let old = profiles[d.key.string] { carryOver(from: old, into: &p) }
        profiles[d.key.string] = p
        save()
    }

    func forget(_ key: MonitorKey) {
        profiles[key.string] = nil
        flows[key.string] = nil
        save()
    }

    // MARK: Düzenle

    func rename(_ key: MonitorKey, value: Int, to name: String) {
        update(key) { p in
            guard let i = p.inputs.firstIndex(where: { $0.value == value }) else { return }
            let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
            p.inputs[i].customName = n.isEmpty ? nil : String(n.prefix(40))
        }
    }

    func setHidden(_ key: MonitorKey, value: Int, hidden: Bool) {
        update(key) { p in
            guard let i = p.inputs.firstIndex(where: { $0.value == value }) else { return }
            p.inputs[i].hidden = hidden
        }
    }

    // MARK: Dene

    /// "Dene": önce onay, sonra geçiş
    func requestTest(_ d: Monitors.Display, value: Int) {
        guard let p = profile(for: d.key), let input = p.inputs.first(where: { $0.value == value }) else { return }
        let req = InputConfirm(monitor: d.name, value: value, inputName: input.name)
        let key = d.key
        let done: (Bool) -> Void = { [weak self] ok in
            guard ok, let self, let d = self.display(key) else { return }
            self.performTest(d, value: value)
        }
        if let confirm { confirm(req, done) } else {
            confirmCompletion = done
            confirmRequest = req
        }
    }

    /// Ayarlar'daki onay penceresinin yanıtı
    func answerConfirm(_ ok: Bool) {
        let c = confirmCompletion
        confirmCompletion = nil
        confirmRequest = nil
        c?(ok)
    }

    private func performTest(_ d: Monitors.Display, value: Int) {
        guard let p = profile(for: d.key), let monitors else { return }
        let key = d.key
        if !p.triedMethods.contains(p.method) { update(key) { $0.triedMethods.append($0.method) } }
        if let before = macInput(for: d) { beforeSwitch[key.string] = before } else { beforeSwitch[key.string] = nil }
        let token = UUID()
        switchToken[key.string] = token
        flows[key.string] = .switching(value)
        monitors.sendInput(p.method.command(for: value), to: d.id)
        after(checkDelay) { [weak self] in
            MainActor.assumeIsolated { self?.checkSwitch(key, value: value, token: token) }
        }
    }

    /// ~3 sn sonra: monitör hâlâ buradaysa ve eski girişi gösteriyorsa "geçmedi" denir; değilse sorulur
    private func checkSwitch(_ key: MonitorKey, value: Int, token: UUID) {
        guard switchToken[key.string] == token, flows[key.string] == .switching(value) else { return }
        guard let d = display(key), d.ddc, let monitors else {
            flows[key.string] = .asking(value)
            return
        }
        let before = beforeSwitch[key.string]
        monitors.readInput(d.id) { [weak self] now in
            guard let self, self.switchToken[key.string] == token, self.flows[key.string] == .switching(value) else { return }
            if let now, let before, now == before, now != value {
                self.update(key) { p in
                    if let i = p.inputs.firstIndex(where: { $0.value == value }) { p.inputs[i].test = .fails }
                }
                self.flows[key.string] = .neverLeft(value)
            } else {
                self.flows[key.string] = .asking(value)
            }
        }
    }

    /// Monitör listesi değişti: geçiş sırasında kaybolan monitör için soru hazır olsun
    func displaysChanged() {
        let present = Set(monitors?.displays.map(\.key.string) ?? [])
        for (k, f) in flows {
            if case .switching(let v) = f, !present.contains(k) { flows[k] = .asking(v) }
        }
    }

    /// "Geçti mi?" yanıtı
    func answer(_ key: MonitorKey, value: Int, worked: Bool) {
        update(key) { p in
            guard let i = p.inputs.firstIndex(where: { $0.value == value }) else { return }
            p.inputs[i].test = worked ? .works : .fails
            p.inputs[i].hidden = !worked
        }
        flows[key.string] = (!worked && nextMethod(for: key) != nil) ? .failed(value) : nil
    }

    /// Denenmemiş başka yöntem (üreticiye göre)
    func nextMethod(for key: MonitorKey) -> InputMethod? {
        guard let p = profiles[key.string] else { return nil }
        return MonitorQuirk.alternates(vendor: key.vendor, product: key.product)
            .first { $0 != p.method && !p.triedMethods.contains($0) }
    }

    /// "Başka yöntemle dene": yöntemi değiştir, girişi yeniden göster ve aynı girişi yeniden dene (onaylı)
    func tryAlternate(_ d: Monitors.Display, value: Int) {
        guard let m = nextMethod(for: d.key) else { return }
        update(d.key) { p in
            p.method = m
            if let i = p.inputs.firstIndex(where: { $0.value == value }) { p.inputs[i].hidden = false; p.inputs[i].test = .untested }
        }
        flows[d.key.string] = nil
        requestTest(d, value: value)
    }

    func dismiss(_ key: MonitorKey) { flows[key.string] = nil }

    // MARK: Menü paneli

    /// Panelden seçim: onaysız, hemen gönderilir
    func select(_ d: Monitors.Display, value: Int) {
        guard let p = profile(for: d.key), p.inputs.contains(where: { $0.value == value }), d.ddc else { return }
        monitors?.sendInput(p.method.command(for: value), to: d.id)
        monitors?.noteInput(value, for: d.id)
    }
}
