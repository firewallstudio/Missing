import Cocoa
import Combine

// MARK: - Giriş profilleri ve akışlar (Tanımla, Dene, soru)
//
// Profil monitörün EDID kimliğiyle saklanır; monitör çıkarılıp takılınca (yeni CGDirectDisplayID ile bile)
// kendiliğinden bulunur. Akışların durumu bellekte, kimliğe bağlı: monitör girişi değiştirip Mac'ten
// kopunca soru kaybolmaz, geri gelince sorulur.
//
// İki ayrı bilgi var, karıştırılmamalı:
//  - "Bu Mac" = profildeki macInput: bu Mac'in kablosunun takılı olduğu giriş. Tanımlarken okunur, geçişlerle değişmez;
//    yanlışsa kullanıcı "Bu Mac bu girişte" ile düzeltir.
//  - "Şu an" = monitörün o anda gösterdiği giriş (Display.input), her okumada yenilenir. Bilinmiyorsa gösterilmez.
// Dizüstünde Mac'in ekranı açıkken harici monitör başka girişe geçse de macOS onu bağlı sayabilir (HDMI): o zaman
// okumalar sürer ve geçişin olup olmadığı okumayla anlaşılır.

/// Ayarlar'da onay penceresi için istek
struct InputConfirm: Identifiable, Equatable {
    let id = UUID()
    let monitor: String
    let value: Int
    let inputName: String
}

/// Bir geçişte ne gözlendi (Ayarlar'da ipucu olarak gösterilir)
struct SwitchObservation: Equatable {
    /// Göndermeden hemen önce okunan giriş (okunamadıysa nil)
    var before: Int?
    /// Göndermeden ~2 sn sonra okunan
    var first: Int?
    /// Monitör uygulamadı göründüğü için komut bir kez daha gönderildi
    var resent = false
    /// Son okuma
    var last: Int?
    /// Monitör Mac'ten koptu
    var gone = false
    /// Monitör zaten bu girişteydi: hiçbir şey gönderilmedi
    var skipped = false
}

@MainActor final class MonitorInputsModel: ObservableObject {
    enum Flow: Equatable {
        /// Otomatik kısım sürüyor
        case identifying
        /// Monitör DDC'de hiç yanıt vermedi
        case unsupported
        /// Deneme geçişi gönderildi, sonucu bekleniyor
        case switching(Int)
        /// "HDMI 2 girişine geçti mi?" (monitör koptu ya da okunamadı)
        case asking(Int)
        /// Monitör hâlâ ilk girişi gösteriyor
        case neverLeft(Int, SwitchObservation)
        /// "Hayır" dendi ve denenmemiş başka bir yöntem var
        case failed(Int)
        /// "Geri dön" gönderildi
        case returning
        /// "Geri dön" gönderildi ama monitör uygulamadı
        case returnFailed(SwitchObservation)

        /// Durumun yenilenmesi önemli mi (zamanlayıcı bunun için çalışır)
        var wantsFreshInput: Bool {
            switch self {
            case .switching, .asking, .returning: return true
            default: return false
            }
        }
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
    /// Geçişten sonra okumadan önce beklenen süre (tekrar gönderimde bir kez daha)
    var verifyDelay: TimeInterval = 2.2
    /// Panelden geçişten sonra yeniden okuma
    var afterSelectDelay: TimeInterval = 3
    /// Kart açıkken ya da akış sürerken giriş bu aralıkla yenilenir
    var pollInterval: TimeInterval = 5
    private var switchToken: [String: UUID] = [:]
    /// Ayarlar kartı ekranda mı (görünüm bildirir)
    private var cardVisible = 0
    /// Yenileme zamanlayıcısı çalışıyor mu (denemeler için açık)
    private(set) var pollActive = false

    init(store: MonitorProfileStore, after: @escaping (TimeInterval, @escaping () -> Void) -> Void) {
        self.store = store
        self.after = after
        profiles = store.load()       // eski profiller burada onarılır (MonitorProfile.migrate)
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

    /// Akışı değiştir; biten akıştan sonra giriş yeniden okunur, zamanlayıcı gerekiyorsa başlar
    private func setFlow(_ key: MonitorKey, _ f: Flow?) {
        let old = flows[key.string]
        flows[key.string] = f
        if old != nil, f == nil, let d = display(key) { monitors?.readInput(d.id) { _ in } }
        ensurePolling()
    }

    /// Bu Mac'in girişi (profilde saklı; geçişlerle değişmez)
    func macInput(for d: Monitors.Display) -> Int? { profile(for: d.key)?.macInput }

    /// Deneme sonucunu yaz. Mac'in kendi girişi hiçbir zaman "çalışmadı" yapılmaz. Çalışmayan giriş listede kalır
    /// (kaldırmak kullanıcının işi); panelde düğmesi çıkmaz (MonitorProfile.panelInputs).
    private func setTest(_ key: MonitorKey, value: Int, _ t: InputTest) {
        update(key) { p in
            guard let i = p.inputs.firstIndex(where: { $0.value == value }) else { return }
            if value == p.macInput, t == .fails { return }
            p.inputs[i].test = t
        }
    }

    // MARK: Yenileme

    func cardAppeared() {
        cardVisible += 1
        monitors?.refreshInputs()
        ensurePolling()
    }

    func cardDisappeared() {
        cardVisible = max(0, cardVisible - 1)
    }

    /// Ayarlar penceresi açık mı: kapanınca kartın onDisappear'ı gelmeyebilir, sayaç yanılmasın
    private var settingsOpen = true

    /// Ayarlar penceresi gösterildi / kapandı (SettingsWindowController)
    func settingsWindow(open: Bool) {
        settingsOpen = open
        guard open, cardVisible > 0 else { return }
        monitors?.refreshInputs()
        ensurePolling()
    }

    private var needsPolling: Bool {
        (cardVisible > 0 && settingsOpen && MonitorSettings.showInMenu) || flows.values.contains { $0.wantsFreshInput }
    }

    private func ensurePolling() {
        guard !pollActive, needsPolling else { return }
        pollActive = true
        after(pollInterval) { [weak self] in MainActor.assumeIsolated { self?.pollTick() } }
    }

    private func pollTick() {
        guard needsPolling else { pollActive = false; return }
        monitors?.refreshInputs()
        after(pollInterval) { [weak self] in MainActor.assumeIsolated { self?.pollTick() } }
    }

    // MARK: Tanımla

    func identify(_ d: Monitors.Display) {
        guard let t = d.transport, flows[d.key.string] != .identifying, let monitors else { return }
        let key = d.key, name = d.name, id = d.id
        setFlow(key, .identifying)
        monitors.io.async {
            let outcome = InputIdentifier.run(t, vendor: key.vendor, product: key.product)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.finishIdentify(key: key, id: id, name: name, outcome: outcome) }
            }
        }
    }

    private func finishIdentify(key: MonitorKey, id: CGDirectDisplayID, name: String, outcome: IdentifyOutcome) {
        if outcome.silent {
            setFlow(key, .unsupported)
            return
        }
        let old = profiles[key.string]
        var p = MonitorProfile(name: name, method: outcome.method, inputs: outcome.inputs.map(MonitorInput.init(value:)),
                               macInput: outcome.current, identifiedAt: Date(), estimated: outcome.estimated,
                               capabilities: outcome.capabilities.text)
        if let old { carryOver(from: old, into: &p) }
        _ = p.repairMacInput()
        profiles[key.string] = p
        save()
        monitors?.recordInputRead(outcome.current, for: id)
        flows[key.string] = nil
        ensurePolling()
    }

    /// Yeniden tanımlarken: hâlâ var olan girişlerin adı, kaldırılmışlığı ve deneme sonucu korunur; elle eklenenler
    /// kalır; ses kaydırıcısı seçimi kalır; kullanıcı başka yöntem denediyse o yöntem kalır. Bu Mac'in girişi de korunur: monitör o sırada başka bir
    /// cihazı gösteriyor olabilir, okunan değer Mac'in girişi olmayabilir (yanlışsa kullanıcı elle düzeltir).
    private func carryOver(from old: MonitorProfile, into p: inout MonitorProfile) {
        for i in p.inputs.indices {
            guard let o = old.inputs.first(where: { $0.value == p.inputs[i].value }) else { continue }
            p.inputs[i].customName = o.customName
            p.inputs[i].removed = o.removed
            p.inputs[i].test = o.test
        }
        for o in old.inputs where o.manual && !p.inputs.contains(where: { $0.value == o.value }) {
            p.inputs.append(o)
        }
        p.volume = old.volume
        p.parkOnOtherInput = old.parkOnOtherInput
        if old.triedMethods.contains(old.method), old.method != .standard60 {
            p.method = old.method
        }
        p.triedMethods = old.triedMethods
        if let m = old.macInput {
            p.macInput = m
            if !p.inputs.contains(where: { $0.value == m }) { p.inputs.append(MonitorInput(value: m)) }
        }
        p.keepMacInput()
    }

    /// Monitör yanıt vermedi ama kullanıcı yine de denemek istiyor: tahmini liste
    func tryAnyway(_ d: Monitors.Display) {
        var p = MonitorProfile(name: d.name, method: .standard60, inputs: InputCatalog.fallback.map(MonitorInput.init(value:)),
                               macInput: nil, identifiedAt: Date(), estimated: true, capabilities: nil)
        if let old = profiles[d.key.string] { carryOver(from: old, into: &p) }
        profiles[d.key.string] = p
        save()
        setFlow(d.key, nil)
    }

    func forget(_ key: MonitorKey) {
        monitors?.unpark(key: key)
        monitors?.forgetTrust(key)
        profiles[key.string] = nil
        flows[key.string] = nil
        switchToken[key.string] = nil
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

    /// Girişi kaldır. Bu Mac'in girişi kaldırılamaz (panelden geri dönmenin yolu o düğme); akış sürerken de olmaz.
    func remove(_ key: MonitorKey, value: Int) {
        guard flows[key.string] == nil else { return }
        update(key) { _ = $0.remove(value) }
    }

    /// Kaldırılmış girişi geri getir ya da monitörün bildirmediği bir girişi ekle (denenmemiş olarak)
    func add(_ key: MonitorKey, value: Int) {
        update(key) { _ = $0.add(value) }
    }

    /// Ses kaydırıcısı: otomatik / hep göster / gösterme
    func setVolumeMode(_ key: MonitorKey, _ mode: MonitorVolumeMode) {
        update(key) { $0.volume = mode }
    }

    /// "Başka girişteyken kapalı say". Kapatılınca kapalı sayılan ekran hemen geri açılır (giriş değiştirilmez).
    func setParkOnOtherInput(_ key: MonitorKey, _ on: Bool) {
        update(key) { $0.parkOnOtherInput = on }
        if !on { monitors?.unpark(key: key) }
    }

    /// "Bu Mac bu girişte": etiketi elle taşı
    func setMacInput(_ key: MonitorKey, value: Int) {
        update(key) { p in
            guard p.inputs.contains(where: { $0.value == value }) else { return }
            p.macInput = value
            _ = p.repairMacInput()
            p.keepMacInput()
        }
    }

    // MARK: Geçiş (Dene ve Geri dön için ortak)

    /// Göndermeden hemen önce oku; gönder; ~2 sn sonra oku; monitör hâlâ bağlı ve eski girişteyse aynı komutu
    /// bir kez daha gönder ve yeniden oku. Okunamayan durumda karar verilmez.
    private func runSwitch(_ key: MonitorKey, value: Int, token: UUID, done: @escaping (SwitchObservation) -> Void) {
        guard let monitors, let d0 = display(key), let p = profile(for: key) else { done(SwitchObservation(gone: true)); return }
        let cmd = p.method.command(for: value)
        let valid: () -> Bool = { [weak self] in self?.switchToken[key.string] == token }
        monitors.readInput(d0.id, fresh: true) { [weak self] before in
            guard let self, valid() else { return }
            var obs = SwitchObservation(before: before)
            if before == value { obs.skipped = true; done(obs); return }
            guard let d = self.display(key) else { obs.gone = true; done(obs); return }
            monitors.sendInput(cmd, to: d.id)
            monitors.noteInput(value, for: d.id)
            self.after(self.verifyDelay) { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, valid() else { return }
                    guard let d = self.display(key), d.ddc else { obs.gone = true; done(obs); return }
                    monitors.readInput(d.id, fresh: true) { [weak self] first in
                        guard let self, valid() else { return }
                        obs.first = first
                        obs.last = first
                        guard let first, let before, first == before, first != value else { done(obs); return }
                        obs.resent = true
                        monitors.sendInput(cmd, to: d.id)
                        self.after(self.verifyDelay) { [weak self] in
                            MainActor.assumeIsolated {
                                guard let self, valid() else { return }
                                guard let d = self.display(key), d.ddc else { obs.gone = true; done(obs); return }
                                monitors.readInput(d.id, fresh: true) { last in
                                    guard valid() else { return }
                                    obs.last = last
                                    done(obs)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Dene

    /// "Dene": önce onay, sonra geçiş. Bu Mac'in girişi denenmez.
    func requestTest(_ d: Monitors.Display, value: Int) {
        guard let p = profile(for: d.key), value != p.macInput,
              let input = p.inputs.first(where: { $0.value == value }) else { return }
        let req = InputConfirm(monitor: d.name, value: value, inputName: input.name)
        let key = d.key
        let done: (Bool) -> Void = { [weak self] ok in
            guard ok, let self, self.display(key) != nil else { return }
            self.performTest(key, value: value)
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

    private func performTest(_ key: MonitorKey, value: Int) {
        guard let p = profile(for: key) else { return }
        if !p.triedMethods.contains(p.method) { update(key) { $0.triedMethods.append($0.method) } }
        let token = UUID()
        switchToken[key.string] = token
        setFlow(key, .switching(value))
        runSwitch(key, value: value, token: token) { [weak self] obs in
            self?.concludeTest(key, value: value, obs)
        }
    }

    /// Sonuç:
    ///  - zaten oradaydı → hiçbir şey
    ///  - koptu ya da okunamadı → sor
    ///  - hâlâ bağlı ve okunan = istenen → çalışıyor (sormaya gerek yok: monitörün kendisi söylüyor)
    ///  - hâlâ bağlı, okunan = önceki → "Monitör geçmedi"; "çalışmadı" sadece monitör bu Mac'teyken işaretlenir
    ///    (başka bir cihazı gösterirken yazmaları yok sayan monitörler var: girişin suçu olmayabilir)
    private func concludeTest(_ key: MonitorKey, value: Int, _ obs: SwitchObservation) {
        guard flows[key.string] == .switching(value) || flows[key.string] == .asking(value) else { return }
        switchToken[key.string] = nil
        if obs.skipped { setFlow(key, nil); return }
        if obs.gone { setFlow(key, .asking(value)); return }
        if obs.last == value {
            setTest(key, value: value, .works)
            setFlow(key, nil)
            return
        }
        if let last = obs.last, let before = obs.before, last == before {
            if before == profile(for: key)?.macInput { setTest(key, value: value, .fails) }
            setFlow(key, .neverLeft(value, obs))
            return
        }
        setFlow(key, .asking(value))
    }

    /// Monitör listesi değişti: geçiş sırasında kaybolan monitör için soru hazır olsun
    func displaysChanged() {
        let present = Set(monitors?.displays.map(\.key.string) ?? [])
        for (k, f) in flows where !present.contains(k) {
            switch f {
            case .switching(let v):
                flows[k] = .asking(v)
                switchToken[k] = nil
            case .returning:
                flows[k] = nil
                switchToken[k] = nil
            default: break
            }
        }
        ensurePolling()
    }

    /// "Geçti mi?" yanıtı
    func answer(_ key: MonitorKey, value: Int, worked: Bool) {
        setTest(key, value: value, worked ? .works : .fails)
        setFlow(key, (!worked && nextMethod(for: key) != nil) ? .failed(value) : nil)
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
            if let i = p.inputs.firstIndex(where: { $0.value == value }) { p.inputs[i].removed = false; p.inputs[i].test = .untested }
        }
        setFlow(d.key, nil)
        requestTest(d, value: value)
    }

    func dismiss(_ key: MonitorKey) { setFlow(key, nil) }

    // MARK: Geri dön

    /// Monitör bağlıyken başka bir girişteyse Bu Mac'in girişine döner: onaysız, sorusuz; başarıda iz bırakmaz
    func returnToMac(_ d: Monitors.Display) {
        guard let mac = macInput(for: d), d.ddc, flows[d.key.string] == nil else { return }
        let key = d.key, token = UUID()
        switchToken[key.string] = token
        setFlow(key, .returning)
        runSwitch(key, value: mac, token: token) { [weak self] obs in
            guard let self, self.flows[key.string] == .returning else { return }
            self.switchToken[key.string] = nil
            if let last = obs.last, let before = obs.before, last == before, last != mac, !obs.gone {
                self.setFlow(key, .returnFailed(obs))
            } else {
                self.setFlow(key, nil)
            }
        }
    }

    // MARK: Menü paneli

    /// Son panel seçimi, ekran başına (arada başka seçim yapılırsa önceki seçimin "kapalı say"ı iptal olur)
    private var selectToken: [CGDirectDisplayID: UUID] = [:]

    /// Panelden seçim: onaysız, hemen gönderilir; birkaç saniye sonra okunur.
    /// "Kapalı say" açıksa ve Bu Mac dışında bir giriş seçildiyse: doğrulama süresi kadar beklenir, giriş okunur,
    /// monitör Bu Mac'in girişinde kalmadıysa ekran kapalı sayılır (Monitors.parkAfterSwitch başka denetimleri de yapar).
    /// "Dene" bunu yapmaz: onun sorusu Ayarlar'da yanıtlanabilir kalmalı ve deneme sadece girişi sınar.
    func select(_ d: Monitors.Display, value: Int) {
        guard let p = profile(for: d.key), p.inputs.contains(where: { $0.value == value }), d.ddc, let monitors else { return }
        // Hedef ekran kimliğiyle izlenir (aynı modelden iki monitör karışmasın)
        let id = d.id
        // Kapalı sayılan monitörde Bu Mac'in girişi: geri getir (önce ekran açılır)
        if monitors.isParked(id) {
            if value == p.macInput { monitors.bringBack(id) }
            return
        }
        monitors.sendInput(p.method.command(for: value), to: id)
        monitors.noteInput(value, for: id)
        let token = UUID()
        selectToken[id] = token
        var wantsPark = p.parkOnOtherInput && p.macInput != nil && value != p.macInput && monitors.canPark
        // Aynı modelden iki monitör ayırt edilemez: girişi değişir ama kapalı sayılmaz (parkAfterSwitch yine denetler)
        if wantsPark, !monitors.identityUnique(d) {
            monitors.noteRefusal(id, .notUnique)
            wantsPark = false
        }
        let parkAfter = wantsPark
        after(parkAfter ? verifyDelay : afterSelectDelay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let monitors = self.monitors, monitors.displays.contains(where: { $0.id == id }) else { return }
                guard parkAfter, self.selectToken[id] == token else {
                    monitors.readInput(id) { _ in }
                    return
                }
                monitors.readInput(id, fresh: true) { [weak self] read in
                    guard let self, self.selectToken[id] == token else { return }
                    self.selectToken[id] = nil
                    self.monitors?.parkAfterSwitch(id: id, target: value, read: read)
                }
            }
        }
    }
}
