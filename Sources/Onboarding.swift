import Cocoa
import SwiftUI
import ApplicationServices

// MARK: - İlk kurulum
//
// İlk açılışta her özellik tek tek seçilir; hepsi kapalı başlar. Erişilebilirlik isteyenlerin satırında sarı ünlem
// var. Seçilmeyenler kapalı kalır, izinleri istenmez; hepsi sonradan Ayarlar › Özellikler'den (ya da Genel ›
// Kurulum'dan) açılabilir.

enum Onboarding {
    private static let d = UserDefaults.standard
    private static let key = "onboarding.done"

    static var done: Bool {
        get { d.bool(forKey: key) }
        set { d.set(newValue, forKey: key) }
    }

    /// Bu açılış gerçekten yeni bir kurulum mu (prepare karar verir; PermissionLegacy.run buna bakar)
    private(set) static var freshInstall = false

    /// macOS'un kendisinin her uygulamanın alanına yazdığı anahtarlar (pencere yerleri, dil…): Missing'in değil
    static let systemKeyPrefixes = ["NS", "Apple", "com.apple.", "AK", "WebKit", "_"]

    /// Yeni kurulum yalnız şu durumda: onboarding.done yok VE alanda Missing'e ait tek bir anahtar bile yok.
    /// Şüphede eski kurulum sayılır (durum korunur, hiçbir şey kapatılmaz). Missing Video kendi alanına yazar
    /// (com.firewallstudio.audiotab.video; Missing'inkini yalnız okur), onun anahtarları burada görünmez.
    static func isFresh(_ domain: [String: Any]) -> Bool {
        guard domain[key] == nil else { return false }
        return domain.keys.allSatisfy { k in systemKeyPrefixes.contains { k.hasPrefix($0) } }
    }

    /// İlk açılışta onboarding.done yazılır. Migration.run()'dan ve her ayar yazımından önce çağrılır.
    /// - Missing'in alanında anahtarı olan kopya: eski kurulum, done = true (kurulum gösterilmez, hiçbir şey değişmez).
    /// - Alan boş ama GlassTab / AudioHop ayarları var (Migration onları birazdan taşır): kurulum gösterilir,
    ///   taşınan değerler seçili gelir (4.9'daki gibi); yeni kurulum sayılmaz, hiçbir şey kapatılmaz.
    /// - Hiçbiri yok: yeni kurulum, done = false (kurulum bitmeden çıkılırsa anahtar false kalır: yine gösterilir).
    /// - 4.9'da kurulumu yarıda bırakmış kopya (done = false yazılı, 4.10 göçü hiç çalışmamış): yeni kurulum gibi,
    ///   her şey kapalı başlar (anahtarsız varsayılanlar 20'den fazla özelliği seçili getirirdi).
    static func prepare(_ defaults: UserDefaults = .standard, domain: [String: Any]? = nil,
                        oldDomains: [[String: Any]]? = nil) {
        freshInstall = false
        if defaults.object(forKey: key) != nil {
            if !defaults.bool(forKey: key), defaults.object(forKey: PermissionLegacy.migratedKey) == nil { freshInstall = true }
            return
        }
        let all = domain ?? defaults.persistentDomain(forName: Bundle.main.bundleIdentifier ?? AppResources.mainID) ?? [:]
        guard isFresh(all) else { defaults.set(true, forKey: key); return }
        let old = oldDomains ?? Migration.sourceDomains.compactMap { defaults.persistentDomain(forName: $0) }
        freshInstall = old.allSatisfy(isFresh)
        defaults.set(false, forKey: key)
    }

    /// Açık bir özellik Erişilebilirlik istiyor mu (eski ad; doğrusu PermissionNeeds'te)
    static var needsAccessibility: Bool { PermissionNeeds.accessibility }

    /// Açık bir özellik Ekran Kaydı istiyor mu
    static var needsScreenRecording: Bool { PermissionNeeds.screenRecording }
}

// MARK: - İzin okuma ve sorma (tek kapı)
//
// İzin durumunu okuyan ve macOS'un izin sorusunu açan her çağrı buradan geçer; denemeler kapakları değiştirip
// kaç kez okunduğunu / sorulduğunu sayar.

enum PermissionAccess {
    static var axTrusted: () -> Bool = { AXIsProcessTrusted() }
    static var axPrompt: () -> Void = {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }
    static var screenTrusted: () -> Bool = { CGPreflightScreenCaptureAccess() }
    static var screenPrompt: () -> Void = { _ = CGRequestScreenCaptureAccess() }
    static var fullDiskAccess: () -> Bool = { OnboardingModel.hasFullDiskAccess }
    /// Sistem Ayarları'nda bölüm aç
    static var openPane: (String) -> Void = { SettingsModel.open($0) }
    static var defaults: UserDefaults = .standard

    /// Kurulum seçimleri yazarken soru açılmaz (kurulumun kendi izin adımı ve bitişi sorar)
    static var suppressPrompts = false

    /// İzin yoksa Erişilebilirlik sorusunu aç. İzin var mı döner.
    @discardableResult
    static func askAccessibility() -> Bool {
        if axTrusted() { return true }
        if !suppressPrompts { axPrompt() }
        return false
    }

    static func askScreenRecording() {
        if screenTrusted() { return }
        if !suppressPrompts { screenPrompt() }
    }

    /// Ayarlar kapanırken: açık ve sorabilecek bir özellik istiyorsa sor (özellik Ayarlar'da açıldıysa o an)
    static func askForOpenFeatures() {
        if PermissionNeeds.accessibilityPrompt { askAccessibility() }
        if PermissionNeeds.screenRecording { askScreenRecording() }
    }

    static func granted(_ p: FeaturePermission) -> Bool {
        switch p {
        case .accessibility: return axTrusted()
        case .screenRecording: return screenTrusted()
        case .fullDiskAccess: return fullDiskAccess()
        case .automation, .audioCapture, .admin: return false
        }
    }

    /// Kurulumdaki "İzin ver": ilk basışta macOS'un kendi sorusu, sonrakilerde Sistem Ayarları'ndaki bölüm
    static func request(_ p: FeaturePermission) {
        guard let pane = p.pane else { return }
        let askedKey = "onboarding.asked.\(pane)"
        let asked = defaults.bool(forKey: askedKey)
        defaults.set(true, forKey: askedKey)
        switch p {
        case .accessibility where !asked: axPrompt()
        case .screenRecording where !asked: screenPrompt()
        default: openPane(pane)
        }
    }
}

// MARK: - Dinleyicilerin kapısı
//
// Erişilebilirlik isteyen hiçbir özellik açık değilse: izin durumu okunmaz, bekleme zamanlayıcısı kurulmaz,
// ortak tuş yakalayıcı kurulmaz (izin zaten verilmiş olsa bile), varsa kaldırılır. Biri açılınca izin varsa
// hemen kurulur, yoksa izin gelene kadar 1,5 sn'de bir bakılır. Son özellik kapanınca yakalayıcı ve bekleme durur.

@MainActor final class InputGate {
    struct Ops {
        var startSharedTap: () -> Void
        var stopSharedTap: () -> Void
        var sharedTapRunning: () -> Bool
        /// Diğer dinleyiciler kendi bayraklarına göre başlar / durur (Mouse, Finder araması, Dock, bölme çubuğu…)
        var syncListeners: () -> Void
        /// Tekrarlayan zamanlayıcı; dönen kapanış onu durdurur
        var schedule: (TimeInterval, @escaping () -> Void) -> () -> Void
    }

    static let pollInterval: TimeInterval = 1.5

    private let ops: Ops
    private var cancelPoll: (() -> Void)?
    /// Dinleyiciler bir kez izinle başladı mı
    private(set) var inputStarted = false
    var isPolling: Bool { cancelPoll != nil }

    init(ops: Ops) { self.ops = ops }

    /// Açılış (kurulumdan sonra): sorabilecek bir özellik istiyorsa bir kez sor, sonra dinleyicileri ayarla
    func launch() {
        if PermissionNeeds.accessibilityPrompt { PermissionAccess.askAccessibility() }
        sync()
    }

    /// Dinleyicileri açık özelliklere ve izne göre ayarla (özellik açılıp kapanınca da çağrılır)
    func sync() {
        guard PermissionNeeds.accessibility else {
            stopPolling()
            if ops.sharedTapRunning() { ops.stopSharedTap() }
            if inputStarted { ops.syncListeners() }   // açık kalan dinleyiciler kendi bayraklarına göre kapanır
            return
        }
        guard PermissionAccess.axTrusted() else { startPolling(); return }
        stopPolling()
        inputStarted = true
        applyTap()
        ops.syncListeners()
    }

    /// Bekçi turu: yakalayıcı gerekiyor ama yoksa (kurulamadı) izin varken yeniden kur; gerekmiyorsa kaldır
    func guardTick() {
        guard PermissionNeeds.accessibility else {
            if isPolling || ops.sharedTapRunning() { sync() }
            return
        }
        guard !isPolling else { return }
        // Bir alt ayar (ör. uyanık tut tuşu) ihtiyacı sync() olmadan geri getirdiyse: beklemeyi / dinleyicileri kur
        guard inputStarted else { sync(); return }
        let want = PermissionNeeds.sharedTap
        guard want != ops.sharedTapRunning() else { return }
        if want, !PermissionAccess.axTrusted() { startPolling(); return }   // izin geri alındı: gelene kadar bekle
        applyTap()
    }

    private func applyTap() {
        let want = PermissionNeeds.sharedTap
        if want, !ops.sharedTapRunning() { ops.startSharedTap() }
        if !want, ops.sharedTapRunning() { ops.stopSharedTap() }
    }

    private func startPolling() {
        guard cancelPoll == nil else { return }
        cancelPoll = ops.schedule(Self.pollInterval) { [weak self] in self?.pollTick() }
    }

    private func stopPolling() {
        cancelPoll?()
        cancelPoll = nil
    }

    /// İzin bekleme turu: gerek kalmadıysa durur, izin geldiyse dinleyicileri başlatır
    func pollTick() {
        guard PermissionNeeds.accessibility else { stopPolling(); return }
        if PermissionAccess.axTrusted() { sync() }
    }
}

// MARK: - Model

final class OnboardingModel: ObservableObject {
    @Published var step = 0
    @Published private(set) var tick = 0
    /// Seçilenler (bağlı özellikler ana özellikleri seçilmese de hatırlanır; ana özellik seçilince görünür)
    @Published private(set) var selected: Set<FeatureID>
    /// Ayar dosyasından alındı: kapanırken seçimler yazılmaz
    var imported = false
    private var timer: Timer?

    /// Sunulan gruplar (desteklenen özelliği olanlar), Ayarlar › Özellikler'deki sırayla
    let groups: [FeatureGroup] = FeatureGroup.allCases.filter { $0.features.contains(where: \.isSupported) }

    /// Şu anki durumla başlar: yeni kurulumda hepsi kapalı, sonradan açılınca olduğu gibi
    /// Kurulum açılırken seçili olanlar (kullanıcının değiştirdiklerini bulmak için)
    private let initial: Set<FeatureID>

    init() {
        let suspended = FeatureID.suspendedIDs
        let start = Set(FeatureID.allCases.filter { f in
            f.isSupported && (f.rawOn || (!f.parentOn && suspended.contains(f)))
        })
        initial = start
        selected = start
    }

    func isSelected(_ f: FeatureID) -> Bool { selected.contains(f) }

    func set(_ f: FeatureID, _ on: Bool) {
        if on { selected.insert(f) } else { selected.remove(f) }
    }

    func binding(_ f: FeatureID) -> Binding<Bool> {
        Binding(get: { [weak self] in self?.isSelected(f) ?? false }, set: { [weak self] v in self?.set(f, v) })
    }

    private func parentChosen(_ f: FeatureID) -> Bool { f.requires.isEmpty || f.requires.contains(where: isChosen) }

    /// Seçili ve ana özelliği seçili (kurulum bitince açık olacak)
    func isChosen(_ f: FeatureID) -> Bool { f.isSupported && selected.contains(f) && parentChosen(f) }

    var chosen: [FeatureID] { FeatureID.allCases.filter(isChosen) }

    /// Grubun satırları: desteklenen ve ana özelliği seçili olanlar
    func rows(_ g: FeatureGroup) -> [FeatureID] { g.features.filter { $0.isSupported && parentChosen($0) } }

    /// Seçilen özelliğin kurulumdan sonra isteyeceği izinler: seçim yazıldıktan sonraki hale göre (değiştiricinin
    /// kendi önizleme ayarı; ⌥Tab'da varsayılanı açık). Gruplu görünüm önizlemeleri açar.
    private func needs(_ f: FeatureID) -> [FeaturePermission] {
        switch f {
        case .grouped: return [.screenRecording]
        case .cmdTab, .optTab:
            let previews = (f == .cmdTab ? Profile.cmd : Profile.opt).previews
            return previews ? [.accessibility, .screenRecording] : [.accessibility]
        default: return f.activePermissions
        }
    }

    /// Bu izni isteyen seçili özellikler
    func needing(_ p: FeaturePermission) -> [FeatureID] { chosen.filter { needs($0).contains(p) } }

    /// İzin adımında listelenenler: yalnız seçilenlerin istediği, önceden verilebilen izinler
    var permissions: [FeaturePermission] {
        FeaturePermission.allCases.filter { $0.grantable && !needing($0).isEmpty }
    }

    func granted(_ p: FeaturePermission) -> Bool { PermissionAccess.granted(p) }

    func request(_ p: FeaturePermission) { PermissionAccess.request(p) }

    /// Tam Disk Erişimi var mı: korunan dosyalardan biri gerçekten açılabiliyor mu.
    /// (İzin dosya izinleriyle değil açarken denetlendiği için isReadableFile yanılır.)
    static var hasFullDiskAccess: Bool {
        let home = NSHomeDirectory()
        let probes = ["/Library/Application Support/com.apple.TCC/TCC.db",
                      home + "/Library/Application Support/com.apple.TCC/TCC.db",
                      home + "/Library/Safari/Bookmarks.plist",
                      home + "/Library/Mail"]
        for path in probes {
            let fd = open(path, O_RDONLY)
            if fd >= 0 { close(fd); return true }
        }
        return false
    }

    /// Seçimleri yaz: Ayarlar › Özellikler'de aynı düğmelere basılmış gibi (FeatureID.applySelection), çalışan
    /// parçalara bir kez uygulanır; sonra her bayrak açıkça yazılır. Hiçbir şey değişmediyse hiçbir şey olmaz.
    func commit(settings: SettingsModel?) {
        guard !imported else { return }
        let was = PermissionAccess.suppressPrompts
        PermissionAccess.suppressPrompts = true
        defer { PermissionAccess.suppressPrompts = was }
        FeatureID.applySelection(from: initial, to: selected, model: settings)
        FeatureID.writeAllExplicitly()
    }

    func startWatching() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.tick += 1
        }
    }

    func stopWatching() {
        timer?.invalidate()
        timer = nil
    }
}

// MARK: - Pencere

final class OnboardingController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var model: OnboardingModel?
    private var onFinish: (() -> Void)?
    /// Seçimler yazılırken uygulanacak Ayarlar modeli
    weak var settingsModel: SettingsModel?

    static let size = NSSize(width: 540, height: 680)

    var isVisible: Bool { window?.isVisible == true }

    func show(onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
        if let w = window {
            NSApp.activate(ignoringOtherApps: true)
            w.makeKeyAndOrderFront(nil)
            return
        }
        let m = OnboardingModel()
        model = m
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: Self.size),
                         styleMask: [.titled, .closable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.title = L("Missing Kurulumu")
        w.isMovableByWindowBackground = true
        w.isOpaque = false
        w.backgroundColor = .clear
        w.appearance = NSAppearance(named: .darkAqua)
        w.isReleasedWhenClosed = false
        w.delegate = self
        let view = OnboardingView(model: m, close: { [weak self] in self?.window?.close() },
                                  importSettings: { [weak self] in self?.importSettings() })
        w.contentView = NSHostingView(rootView: view)
        w.center()
        window = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    /// Ayar dosyasından alınınca Missing yeniden açılır (SettingsTransfer.relaunchDelay sonra). Bu süre geçip hâlâ
    /// çalışıyorsak yeniden açılış olmadı: kurulum bitmiş gibi devam edilir (özellikler başlar).
    static var importFallbackDelay: TimeInterval = 5
    var afterImport: (TimeInterval, @escaping () -> Void) -> Void = { d, f in
        DispatchQueue.main.asyncAfter(deadline: .now() + d, execute: f)
    }

    /// "Ayar dosyasından al…": alınırsa kurulum biter (seçimler yazılmaz; ayarlar dosyadan geldi)
    private func importSettings() {
        MainActor.assumeIsolated {
            SettingsTransfer.importWithPanel(attachedTo: window) { [weak self] ok in
                guard ok, let self else { return }
                self.model?.imported = true
                self.window?.close()
            }
        }
    }

    /// Kapatma düğmesi de "Bitti" sayılır: o anki seçimler geçerli
    func windowWillClose(_ notification: Notification) {
        model?.stopWatching()
        let imported = model?.imported == true
        model?.commit(settings: settingsModel)
        window = nil
        model = nil
        let done = onFinish
        onFinish = nil
        // Ayar dosyasından alındıysa: içe aktarma kurulumu bitmiş sayar ve Missing'i yeniden açar; izinler
        // yeni açılışta sorulur. Yeniden açılış olmazsa (çıkış iptal edildi) bir süre sonra normal bitişe dönülür.
        if imported {
            afterImport(Self.importFallbackDelay) { done?() }
        } else {
            done?()
        }
    }
}

// MARK: - Görünüm

struct OnboardingView: View {
    @ObservedObject var model: OnboardingModel
    let close: () -> Void
    var importSettings: () -> Void = {}
    /// Denemelerde ilk sayfanın kaydırılmış hali çizilir (ekran dışı çizimde kaydırma yapılamıyor)
    var previewOffset: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            if model.step == 0 { featuresStep } else { permissionsStep }
        }
        .padding(.horizontal, 24)
        .padding(.top, 36)
        .padding(.bottom, 20)
        .frame(width: OnboardingController.size.width, height: OnboardingController.size.height)
        .background(
            ZStack {
                GlassBlur(material: .hudWindow)
                Color.black.opacity(0.30)
                LinearGradient(colors: [.white.opacity(0.10), .clear], startPoint: .top, endPoint: .center)
            }
            .ignoresSafeArea()
        )
        .foregroundStyle(Color.white)
        .environment(\.colorScheme, .dark)
    }

    // MARK: Adım 1: özellikler

    @ViewBuilder private var featuresStep: some View {
        header(icon: nil, title: L("Missing'e hoş geldin"), subtitle: L("Neleri kullanacaksın? Sonra Ayarlar'dan değiştirebilirsin."))
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(model.groups) { g in groupBlock(g) }
            }
            .padding(.trailing, 10)
            .padding(.bottom, 4)
            .offset(y: -previewOffset)
        }
        Spacer(minLength: 10)
        let perms = model.permissions
        HStack(spacing: 12) {
            Button(L("Ayar dosyasından al…"), action: importSettings)
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.6))
            Spacer()
            Button(perms.isEmpty ? L("Bitti") : L("Devam")) {
                if perms.isEmpty { close() } else {
                    model.step = 1
                    model.startWatching()
                }
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(BrandButtonStyle())
        }
    }

    private func groupBlock(_ g: FeatureGroup) -> some View {
        let rows = model.rows(g)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: g.icon).font(.system(size: 10, weight: .semibold))
                Text(LUpper(g.title)).font(.system(size: 10.5, weight: .bold))
            }
            .foregroundStyle(.white.opacity(0.45))
            .padding(.leading, 4)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element) { i, f in
                    if i > 0 { Divider().opacity(0.3).padding(.leading, f.isNested ? 62 : 44) }
                    featureRow(f)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 1))
        }
    }

    private func featureRow(_ f: FeatureID) -> some View {
        let on = model.isChosen(f)
        let nested = f.isNested
        return HStack(spacing: 10) {
            Image(systemName: f.icon)
                .font(.system(size: nested ? 11 : 12.5, weight: .semibold))
                .frame(width: nested ? 22 : 28, height: nested ? 22 : 28)
                .background(RoundedRectangle(cornerRadius: nested ? 6 : 8, style: .continuous)
                    .fill(on ? Brand.red.opacity(nested ? 0.6 : 0.85) : Color.white.opacity(0.10)))
                .foregroundStyle(on ? Color.white : Color.white.opacity(0.55))
            Text(f.title)
                .font(.system(size: nested ? 12.5 : 13, weight: nested ? .regular : .medium))
                .lineLimit(1)
                .layoutPriority(1)
            InfoTip(text: f.about, tip: f.help)
            Spacer(minLength: 6)
            if let s = f.shortcut {
                Text(s)
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
                    .fixedSize()
            }
            PermissionMark(feature: f, size: 11)
            BrandToggle(isOn: model.binding(f))
        }
        .padding(.leading, nested ? 18 : 0)
        .padding(.vertical, 6)
    }

    // MARK: Adım 2: izinler

    @ViewBuilder private var permissionsStep: some View {
        let _ = model.tick
        header(icon: "lock.shield.fill", title: L("İzinler"), subtitle: L("Sadece seçtiklerin için."))
        VStack(spacing: 0) {
            let perms = model.permissions
            ForEach(perms, id: \.self) { p in
                permissionRow(p)
                if p != perms.last { Divider().opacity(0.35).padding(.leading, 44) }
            }
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1))
        Spacer(minLength: 12)
        HStack {
            Button(L("Geri")) {
                model.stopWatching()
                model.step = 0
            }
            .buttonStyle(GlassButtonStyle())
            Spacer()
            Button(L("Bitti"), action: close)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(BrandButtonStyle())
        }
    }

    private func permissionRow(_ p: FeaturePermission) -> some View {
        let ok = model.granted(p)
        let who = model.needing(p).map(\.title).joined(separator: " · ")
        return HStack(spacing: 12) {
            Image(systemName: p.icon)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.10)))
            VStack(alignment: .leading, spacing: 2) {
                Text(p.title).font(.system(size: 13.5, weight: .medium))
                Text(p.optional ? L("İsteğe bağlı · %@", who) : who)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if ok {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(Color.green)
            } else {
                Button(L("İzin ver")) { model.request(p) }.buttonStyle(BrandButtonStyle())
            }
        }
        .padding(.vertical, 10)
    }

    // MARK: Başlık

    private func header(icon: String?, title: String, subtitle: String) -> some View {
        VStack(spacing: 6) {
            if let icon {
                Image(systemName: icon).font(.system(size: 32)).foregroundStyle(Brand.red).frame(height: 52)
            } else {
                Image(nsImage: Brand.leaf).resizable().frame(width: 52, height: 52)
            }
            Text(title).font(.system(size: 21, weight: .bold))
            Text(subtitle)
                .font(.system(size: 12.5))
                .foregroundStyle(.white.opacity(0.6))
        }
        .padding(.bottom, 16)
    }
}
