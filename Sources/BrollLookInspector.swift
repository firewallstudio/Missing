import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - B-roll: görünüm denetçisi (DaVinci denetçisi gibi)
//
// Bölümler: Dönüşüm (büyütme, en / boy, konum, döndürme, çevirme), Kırpma, Birleştirme (karışım, opaklık),
// Sığdırma (sığdırma biçimi, köşeler) ve uygulanan Efektler. Yazılarda Kırpma ve Sığdırma yoktur.
// Görünüm girdilerinin saf işlevidir: değerleri kendisi tutmaz, her değişikliği `onTransform` / `onEffects` ile
// alan anahtarıyla bildirir; ev sahibi yeni değeri verince (geri alma, seçim değişimi) onu gösterir.
// Her sayısal satır: kaydırıcı, tıklanınca yazılabilen değer (Return kaydeder, Esc vazgeçer), etikete ya da
// tutamağa çift tıklayınca o alan sıfırlanır, ⌥ ile sürükleyince ince adım.

/// Denetçinin saf mantığı (görünümsüz denenebilir)
enum BrollLookEdit {
    enum Unit { case percent, degrees, factor }

    struct Field {
        let key: String
        let label: String
        let range: ClosedRange<Double>
        /// Kaydırıcıda logaritmik ölçek (büyütme, hız)
        let log: Bool
        let unit: Unit
        let def: Double
        let get: (BrollTransform) -> Double
        let set: (inout BrollTransform, Double) -> Void

        /// Değer → kaydırıcı konumu (0…1)
        func pos(_ v: Double) -> Double { BrollLookEdit.pos(v, range, log: log) }
        func value(_ u: Double) -> Double { BrollLookEdit.value(u, range, log: log) }
    }

    static func pos(_ v: Double, _ r: ClosedRange<Double>, log: Bool) -> Double {
        let c = min(r.upperBound, max(r.lowerBound, v.isFinite ? v : r.lowerBound))
        if log { return (Foundation.log(c) - Foundation.log(r.lowerBound)) / (Foundation.log(r.upperBound) - Foundation.log(r.lowerBound)) }
        return (c - r.lowerBound) / (r.upperBound - r.lowerBound)
    }

    static func value(_ u: Double, _ r: ClosedRange<Double>, log: Bool) -> Double {
        let k = min(1, max(0, u.isFinite ? u : 0))
        if log { return exp(Foundation.log(r.lowerBound) + k * (Foundation.log(r.upperBound) - Foundation.log(r.lowerBound))) }
        return r.lowerBound + k * (r.upperBound - r.lowerBound)
    }

    // MARK: Alanlar

    static let fields: [Field] = [
        Field(key: "zoom", label: L("Büyütme"), range: 0.1...5, log: true, unit: .percent, def: 1,
              get: { $0.zoom }, set: { $0.zoom = $1 }),
        Field(key: "zoomX", label: L("Genişlik"), range: 0.1...5, log: true, unit: .percent, def: 1,
              get: { $0.zoomX }, set: { $0.zoomX = $1 }),
        Field(key: "zoomY", label: L("Yükseklik"), range: 0.1...5, log: true, unit: .percent, def: 1,
              get: { $0.zoomY }, set: { $0.zoomY = $1 }),
        Field(key: "posX", label: L("Konum X"), range: -1...1, log: false, unit: .percent, def: 0,
              get: { Double($0.position.x) }, set: { $0.position.x = CGFloat($1) }),
        Field(key: "posY", label: L("Konum Y"), range: -1...1, log: false, unit: .percent, def: 0,
              get: { Double($0.position.y) }, set: { $0.position.y = CGFloat($1) }),
        Field(key: "rotation", label: L("Döndürme"), range: -180...180, log: false, unit: .degrees, def: 0,
              get: { $0.rotation }, set: { $0.rotation = $1 }),
        // Kırpma: karşı kenarla toplam en çok %95
        Field(key: "cropL", label: L("Sol"), range: 0...0.9, log: false, unit: .percent, def: 0,
              get: { $0.cropL }, set: { $0.cropL = min($1, 0.95 - $0.cropR) }),
        Field(key: "cropR", label: L("Sağ"), range: 0...0.9, log: false, unit: .percent, def: 0,
              get: { $0.cropR }, set: { $0.cropR = min($1, 0.95 - $0.cropL) }),
        Field(key: "cropT", label: L("Üst"), range: 0...0.9, log: false, unit: .percent, def: 0,
              get: { $0.cropT }, set: { $0.cropT = min($1, 0.95 - $0.cropB) }),
        Field(key: "cropB", label: L("Alt"), range: 0...0.9, log: false, unit: .percent, def: 0,
              get: { $0.cropB }, set: { $0.cropB = min($1, 0.95 - $0.cropT) }),
        Field(key: "cropSoftness", label: L("Yumuşaklık"), range: 0...1, log: false, unit: .percent, def: 0,
              get: { $0.cropSoftness }, set: { $0.cropSoftness = $1 }),
        Field(key: "opacity", label: L("Opaklık"), range: 0...1, log: false, unit: .percent, def: 1,
              get: { $0.opacity }, set: { $0.opacity = $1 }),
        Field(key: "cornerRadius", label: L("Köşeler"), range: 0...0.5, log: false, unit: .percent, def: 0,
              get: { $0.cornerRadius }, set: { $0.cornerRadius = $1 }),
    ]

    private static let byKey: [String: Field] = Dictionary(uniqueKeysWithValues: fields.map { ($0.key, $0) })
    static func field(_ key: String) -> Field? { byKey[key] }

    /// Alanı değiştirilmiş kopya (aralığa ve kırpma toplamına çekilir; döndürme −180…180'e sarılır)
    static func setting(_ t: BrollTransform, _ key: String, _ v: Double) -> BrollTransform {
        guard let f = byKey[key], v.isFinite else { return t }
        var n = t
        var x = v
        if key == "rotation" {
            x = x.truncatingRemainder(dividingBy: 360)
            if x > 180 { x -= 360 } else if x < -180 { x += 360 }
        }
        x = min(f.range.upperBound, max(f.range.lowerBound, x))
        f.set(&n, x)
        // Kırpmanın üst sınırı karşı kenardan dolayı küçülmüş olabilir: hiçbir zaman eksi olmasın
        if key.hasPrefix("crop") { n.cropL = max(0, n.cropL); n.cropR = max(0, n.cropR); n.cropT = max(0, n.cropT); n.cropB = max(0, n.cropB) }
        return n
    }

    static func value(_ t: BrollTransform, _ key: String) -> Double { byKey[key]?.get(t) ?? 0 }

    // MARK: Yazım ve okuma

    private static var tr: Bool { AppLanguage.active == .tr }

    /// Sayı, dilin ondalık işaretiyle; gereksiz sıfırsız
    static func number(_ v: Double, decimals: Int) -> String {
        var s = String(format: "%.\(decimals)f", v)
        if decimals > 0 {
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s.removeLast() }
        }
        if s == "-0" { s = "0" }
        return tr ? s.replacingOccurrences(of: ".", with: ",") : s
    }

    /// Görünen değer: "%150" / "150%", "−12,5°", "1,5×"
    static func format(_ unit: Unit, _ v: Double) -> String {
        switch unit {
        case .percent:
            let n = Int((v * 100).rounded())
            let s = LPercent(abs(n))
            return n < 0 ? "−" + s : s
        case .degrees:
            let s = number(abs(v), decimals: 1)
            return (v <= -0.05 ? "−" : "") + s + "°"
        case .factor:
            return number(v, decimals: 2) + "×"
        }
    }

    /// Yazma alanının ilk metni (birimsiz)
    static func editable(_ unit: Unit, _ v: Double) -> String {
        switch unit {
        case .percent: return number(v * 100, decimals: 1)
        case .degrees: return number(v, decimals: 1)
        case .factor: return number(v, decimals: 2)
        }
    }

    /// Yazılan değer → model birimi. Virgül ya da nokta, %, °, × ve boşluk kabul edilir
    static func parse(_ text: String, _ unit: Unit) -> Double? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for (a, b) in [("−", "-"), ("–", "-"), (",", "."), ("%", ""), ("°", ""), ("×", ""), ("x", ""), ("X", ""), (" ", ""), ("\u{00A0}", "")] {
            s = s.replacingOccurrences(of: a, with: b)
        }
        guard !s.isEmpty, let d = Double(s), d.isFinite else { return nil }
        switch unit {
        case .percent: return d / 100
        case .degrees, .factor: return d
        }
    }

    // MARK: Bağlantı (en / boy)

    /// Yeniden bağlama: genişlik ve yükseklik 1'e döner, büyütme ikisinin geometrik ortalamasıyla çarpılır
    /// (görüntünün alanı aşağı yukarı aynı kalır, yalnız gerilme kalkar)
    static func relinked(_ t: BrollTransform) -> BrollTransform {
        guard t.zoomX != 1 || t.zoomY != 1 else { return t }
        var n = t
        let g = (max(0.1, t.zoomX) * max(0.1, t.zoomY)).squareRoot()
        n.zoom = min(5, max(0.1, t.zoom * g))
        n.zoomX = 1
        n.zoomY = 1
        return n
    }

    // MARK: Bölümler

    enum Section: String, CaseIterable {
        case transform, crop, composite, fit, effects

        var title: String {
            switch self {
            case .transform: return L("Dönüşüm")
            case .crop: return L("Kırpma")
            case .composite: return L("Birleştirme")
            case .fit: return L("Sığdırma")
            case .effects: return L("Efektler")
            }
        }

        /// Yazılarda yok
        var forTitles: Bool { self != .crop && self != .fit }

        func isDefault(_ t: BrollTransform) -> Bool { reset(t) == t }

        /// Bölümün alanları kimliğe döner, öbürleri kalır
        func reset(_ t: BrollTransform) -> BrollTransform {
            let i = BrollTransform.identity
            var n = t
            switch self {
            case .transform:
                n.zoom = i.zoom; n.zoomX = i.zoomX; n.zoomY = i.zoomY; n.position = i.position
                n.rotation = i.rotation; n.flipH = i.flipH; n.flipV = i.flipV
            case .crop:
                n.cropL = i.cropL; n.cropR = i.cropR; n.cropT = i.cropT; n.cropB = i.cropB; n.cropSoftness = i.cropSoftness
            case .composite:
                n.blend = i.blend; n.opacity = i.opacity
            case .fit:
                n.fit = i.fit; n.cornerRadius = i.cornerRadius
            case .effects:
                break
            }
            return n
        }
    }

    // MARK: Karışım ve sığdırma adları

    static func title(_ b: BrollBlend) -> String {
        switch b.rawValue {
        case "normal": return L("Normal")
        case "screen": return L("Ekran")
        case "add": return L("Toplama")
        case "multiply": return L("Çarpma")
        case "overlay": return L("Bindirme")
        case "softLight": return L("Yumuşak ışık")
        case "darken": return L("Koyulaştır")
        case "lighten": return L("Açıklaştır")
        case "difference": return L("Fark")
        default: return b.rawValue
        }
    }

    static func title(_ f: BrollFit) -> String {
        switch f.rawValue {
        case "fill": return L("Otomatik")
        case "cover": return L("Doldur")
        case "fit": return L("Sığdır")
        case "stretch": return L("Uzat")
        default: return f.rawValue
        }
    }

    static func help(_ f: BrollFit) -> String {
        switch f.rawValue {
        case "fill": return L("Doldurur; oranı çok farklıysa bulanık zeminde sığdırır")
        case "cover": return L("Kırparak doldurur")
        case "fit": return L("Tamamı görünür")
        case "stretch": return L("Tuvale gerer")
        default: return ""
        }
    }

    // MARK: Uygulanan efektler

    static let speedRange: ClosedRange<Double> = 0.25...4

    static func toggled(_ list: [BrollEffect], _ id: UUID) -> [BrollEffect] {
        list.map { var e = $0; if e.id == id { e.on.toggle() }; return e }
    }

    static func withAmount(_ list: [BrollEffect], _ id: UUID, _ v: Double) -> [BrollEffect] {
        guard v.isFinite else { return list }
        return list.map { var e = $0; if e.id == id { e.amount = min(1, max(0, v)) }; return e }
    }

    static func withSpeed(_ list: [BrollEffect], _ id: UUID, _ v: Double) -> [BrollEffect] {
        guard v.isFinite else { return list }
        return list.map { var e = $0; if e.id == id, e.kind.hasSpeed { e.speed = min(4, max(0.25, v)) }; return e }
    }

    /// Bir adım yukarı (−1) ya da aşağı (+1); uçta değişmez
    static func moved(_ list: [BrollEffect], _ id: UUID, by d: Int) -> [BrollEffect] {
        guard let i = list.firstIndex(where: { $0.id == id }) else { return list }
        let j = i + d
        guard j >= 0, j < list.count, j != i else { return list }
        var n = list
        n.swapAt(i, j)
        return n
    }

    /// Sürükleyerek: `id` öğesini `target` öğesinin yerine taşı
    static func moved(_ list: [BrollEffect], _ id: UUID, to target: UUID) -> [BrollEffect] {
        guard id != target, let i = list.firstIndex(where: { $0.id == id }),
              let j = list.firstIndex(where: { $0.id == target }) else { return list }
        var n = list
        let e = n.remove(at: i)
        n.insert(e, at: j)
        return n
    }

    static func removed(_ list: [BrollEffect], _ id: UUID) -> [BrollEffect] { list.filter { $0.id != id } }

    /// Bölüm sıfırlama: her efektin miktarı, hızı ve açıklığı varsayılana döner (liste kalır)
    static func resetEffects(_ list: [BrollEffect]) -> [BrollEffect] {
        list.map { var e = $0; e.amount = e.kind.defaultAmount; e.speed = 1; e.on = true; return e }
    }

    static func effectsAreDefault(_ list: [BrollEffect]) -> Bool { resetEffects(list) == list }
}

// MARK: - Denetçi

struct FilesBrollLookInspector: View {
    let transform: BrollTransform
    let effects: [BrollEffect]
    let isTitle: Bool
    /// Karışım satırı (ana parçada altında bir şey yok: gizlenir, bölüm sıfırlaması karışıma dokunmaz)
    let showsBlend: Bool
    let onTransform: (BrollTransform, _ field: String) -> Void
    let onEffects: ([BrollEffect], _ field: String) -> Void
    let onEnd: () -> Void

    static let width: CGFloat = 288
    static let labelWidth: CGFloat = 80
    static let valueWidth: CGFloat = 48

    /// Kapalı bölümler (oturum boyunca; ayarlara yazılmaz)
    @MainActor static var collapsed: Set<String> = []

    @State private var closed: Set<String> = FilesBrollLookInspector.collapsed
    /// Kullanıcı bağlantıyı kopardı (değerler henüz 1 olsa da en / boy satırları görünsün)
    @State private var axesShown = false
    @State private var editing: String?
    @State private var draft = ""
    @State private var session: FilesLookEditSession?
    @State private var hoverEffect: UUID?
    @FocusState private var fieldFocus: Bool
    @Environment(\.filesPalette) private var p

    init(transform: BrollTransform,
         effects: [BrollEffect],
         isTitle: Bool,
         showsBlend: Bool = true,
         onTransform: @escaping (BrollTransform, _ field: String) -> Void,
         onEffects: @escaping ([BrollEffect], _ field: String) -> Void,
         onEnd: @escaping () -> Void) {
        self.transform = transform
        self.effects = effects
        self.isTitle = isTitle
        self.showsBlend = showsBlend
        self.onTransform = onTransform
        self.onEffects = onEffects
        self.onEnd = onEnd
    }

    /// Deneme düzeneği: bu alanın yazma kutusu açık çizilsin
    @MainActor static var previewEditing: (key: String, text: String)?
    /// Deneme düzeneği: imleç bu efektin üstünde çizilsin
    @MainActor static var previewHoverEffect: UUID?

    var sections: [BrollLookEdit.Section] { BrollLookEdit.Section.allCases.filter { !isTitle || $0.forTitles } }

    /// En / boy ayrı mı (değerlerden ya da kullanıcının koparmasından)
    var unlinked: Bool { axesShown || transform.zoomX != 1 || transform.zoomY != 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(sections, id: \.self) { s in
                section(s)
                if s != sections.last { Rectangle().fill(p.divider).frame(height: 1) }
            }
        }
        .frame(width: Self.width, alignment: .topLeading)
        .foregroundStyle(p.fg)
        // Yazarken girdiler dışarıdan değişti (geri alma, başka seçim): açık kutu kaydedilmeden kapanır, yazılan
        // değer başka bir öğeye ya da eski değerlerin üstüne yazılmaz
        .onChange(of: transform) { _ in session?.cancel() }
        .onChange(of: effects) { _ in session?.cancel() }
        .onDisappear { session?.cancel() }
    }

    /// Değer kutusunu aç. Başka bir kutu açıksa bu tıklama yalnız onu kaydeder (yeni kutunun kayıt kapanışı eski
    /// değerleri taşırdı); bir sonraki tıklama açar. Kayıt kapanışı, açıldığı andaki öğenin geri çağrılarını taşır
    private func openField(_ fieldID: String, _ editText: String, _ onCommit: @escaping (String) -> Bool) {
        if let s = session, !s.finished { s.commit(draft); return }
        let s = FilesLookEditSession(field: fieldID, onCommit: onCommit)
        s.close = { if editing == fieldID { editing = nil } }
        draft = editText
        session = s
        editing = fieldID
    }

    /// Pencere Esc'i kendisi işlerken (metin düzenlemeyi bitirmeden önce) çağırır: açık değer kutusu varsa
    /// yazılanı atar, kutuyu kapatır, hiçbir geri çağrı göndermez ve true döner
    @MainActor @discardableResult static func cancelEditing() -> Bool {
        guard let s = FilesLookEditSession.open, !s.finished else { return false }
        s.cancel()
        return true
    }

    // MARK: Eylemler (deneme düzeneği de çağırır)

    /// Bir alanı değiştir (sürüklerken sürekli)
    func set(_ key: String, _ v: Double) {
        let n = BrollLookEdit.setting(transform, key, v)
        guard n != transform else { return }
        onTransform(n, key)
    }

    /// Alanı varsayılana al
    func resetField(_ key: String) {
        guard let f = BrollLookEdit.field(key) else { return }
        set(key, f.def)
        onEnd()
    }

    /// Yazılan değer: geçerliyse uygular ve true döner
    @discardableResult func commitTyped(_ key: String, _ text: String) -> Bool {
        guard let f = BrollLookEdit.field(key), let v = BrollLookEdit.parse(text, f.unit) else { return false }
        set(key, v)
        onEnd()
        return true
    }

    func resetSection(_ s: BrollLookEdit.Section) {
        if s == .effects {
            let n = BrollLookEdit.resetEffects(effects)
            guard n != effects else { return }
            onEffects(n, "effects.reset")
        } else {
            let n = sectionReset(s)
            guard n != transform else { return }
            onTransform(n, "reset." + s.rawValue)
        }
        onEnd()
    }

    /// Bölümün sıfırlanmış hâli (karışım gizliyse karışım kalır)
    func sectionReset(_ s: BrollLookEdit.Section) -> BrollTransform {
        var n = s.reset(transform)
        if !showsBlend { n.blend = transform.blend }
        return n
    }

    func setFlip(horizontal: Bool) {
        var n = transform
        if horizontal { n.flipH.toggle() } else { n.flipV.toggle() }
        onTransform(n, horizontal ? "flipH" : "flipV")
        onEnd()
    }

    func setBlend(_ b: BrollBlend) {
        guard b != transform.blend else { return }
        var n = transform
        n.blend = b
        onTransform(n, "blend")
        onEnd()
    }

    func setFit(_ f: BrollFit) {
        guard f != transform.fit else { return }
        var n = transform
        n.fit = f
        onTransform(n, "fit")
        onEnd()
    }

    /// Bağlantı düğmesi. Koparmak yalnız en / boy satırlarını açar (değer değişmez); yeniden bağlamak gerilmeyi
    /// kaldırır (BrollLookEdit.relinked). Döner: düğmeden sonra bağlı mı
    @discardableResult func toggleLink(currentlyUnlinked: Bool) -> Bool {
        if !currentlyUnlinked { return false }
        let n = BrollLookEdit.relinked(transform)
        if n != transform {
            onTransform(n, "link")
            onEnd()
        }
        return true
    }

    func toggleEffect(_ id: UUID) {
        onEffects(BrollLookEdit.toggled(effects, id), "effect.\(id.uuidString).on")
        onEnd()
    }

    func setAmount(_ id: UUID, _ v: Double) {
        let n = BrollLookEdit.withAmount(effects, id, v)
        guard n != effects else { return }
        onEffects(n, "effect.\(id.uuidString).amount")
    }

    func setSpeed(_ id: UUID, _ v: Double) {
        let n = BrollLookEdit.withSpeed(effects, id, v)
        guard n != effects else { return }
        onEffects(n, "effect.\(id.uuidString).speed")
    }

    /// Yazılan miktar (%) ya da hız (×)
    @discardableResult func commitEffectTyped(_ id: UUID, speed: Bool, _ text: String) -> Bool {
        guard let v = BrollLookEdit.parse(text, speed ? .factor : .percent) else { return false }
        if speed { setSpeed(id, v) } else { setAmount(id, v) }
        onEnd()
        return true
    }

    func moveEffect(_ id: UUID, by d: Int) {
        let n = BrollLookEdit.moved(effects, id, by: d)
        guard n != effects else { return }
        onEffects(n, "effects.order")
        onEnd()
    }

    func removeEffect(_ id: UUID) {
        onEffects(BrollLookEdit.removed(effects, id), "effects.remove")
        onEnd()
    }

    func resetEffectField(_ id: UUID, speed: Bool) {
        guard let e = effects.first(where: { $0.id == id }) else { return }
        if speed { setSpeed(id, 1) } else { setAmount(id, e.kind.defaultAmount) }
        onEnd()
    }

    // MARK: Bölüm

    func isModified(_ s: BrollLookEdit.Section) -> Bool {
        s == .effects ? !BrollLookEdit.effectsAreDefault(effects) : sectionReset(s) != transform
    }

    @ViewBuilder private func section(_ s: BrollLookEdit.Section) -> some View {
        let open = !closed.contains(s.rawValue)
        VStack(alignment: .leading, spacing: 0) {
            header(s, open: open)
            if open {
                VStack(alignment: .leading, spacing: 9) {
                    content(s)
                }
                .padding(.horizontal, 14)
                .padding(.top, 2)
                .padding(.bottom, 14)
            }
        }
    }

    private func header(_ s: BrollLookEdit.Section, open: Bool) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .bold))
                .rotationEffect(.degrees(open ? 90 : 0))
                .foregroundStyle(p.fg.opacity(0.45))
                .frame(width: 10)
            Text(s.title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(p.fg.opacity(0.92))
                .lineLimit(1)
            if s == .effects, !effects.isEmpty {
                Text(verbatim: "\(effects.count)")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color(nsColor: p.brollInk))
                    .padding(.horizontal, 5)
                    .frame(minWidth: 16, minHeight: 15)
                    .background(Capsule().fill(p.accent.opacity(0.18)))
            }
            Spacer(minLength: 4)
            if isModified(s) {
                Button { resetSection(s) } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(p.fg.opacity(0.6))
                .help(L("Sıfırla"))
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .frame(height: 34)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeOut(duration: 0.15)) {
                if closed.contains(s.rawValue) { closed.remove(s.rawValue) } else { closed.insert(s.rawValue) }
            }
            Self.collapsed = closed
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func content(_ s: BrollLookEdit.Section) -> some View {
        switch s {
        case .transform:
            zoomRow
            if unlinked {
                fieldRow("zoomX")
                fieldRow("zoomY")
            }
            fieldRow("posX")
            fieldRow("posY")
            fieldRow("rotation")
            flipRow
        case .crop:
            fieldRow("cropL")
            fieldRow("cropR")
            fieldRow("cropT")
            fieldRow("cropB")
            fieldRow("cropSoftness")
        case .composite:
            if showsBlend { blendRow }
            fieldRow("opacity")
        case .fit:
            fitPicker
            fieldRow("cornerRadius")
        case .effects:
            effectList
        }
    }

    // MARK: Satırlar

    /// İkincil metin: palette.secondary Missing temasında hep beyaz; açık görünümde okunmaz, fg'den türetilir
    private var label: Color { p.theme == .finder ? p.secondary : p.fg.opacity(p.dark ? 0.55 : 0.56) }

    private func caption(_ s: String) -> some View {
        Text(s).font(.system(size: 11.5)).foregroundStyle(label).lineLimit(1)
    }

    private func fieldRow(_ key: String, accessory: AnyView? = nil) -> some View {
        let f = BrollLookEdit.field(key)!
        let v = f.get(transform)
        return numericRow(label: f.label, accessory: accessory, fieldID: key,
                          pos: f.pos(v), origin: f.pos(f.def), snap: f.pos(f.def),
                          text: BrollLookEdit.format(f.unit, v), editText: BrollLookEdit.editable(f.unit, v),
                          onUnit: { u in set(key, f.value(u)) },
                          onReset: { resetField(key) },
                          onCommit: { commitTyped(key, $0) })
    }

    private var zoomRow: some View {
        let un = unlinked
        let link = Button {
            axesShown = !toggleLink(currentlyUnlinked: un)
        } label: {
            Image(systemName: un ? "link.badge.plus" : "link")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(un ? p.fg.opacity(0.5) : Color(nsColor: p.brollInk))
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(un ? L("Genişlik ve yüksekliği bağla") : L("Genişlik ve yüksekliği ayrı ayarla"))
        return fieldRow("zoom", accessory: AnyView(link))
    }

    /// Etiket, kaydırıcı, değer
    private func numericRow(label: String, accessory: AnyView? = nil, fieldID: String, pos: Double, origin: Double, snap: Double?,
                            text: String, editText: String, onUnit: @escaping (Double) -> Void,
                            onReset: @escaping () -> Void, onCommit: @escaping (String) -> Bool) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                caption(label)
                    .onTapGesture(count: 2) { onReset() }
                    .help(L("Çift tıklayınca sıfırlanır"))
                Spacer(minLength: 0)
                if let a = accessory { a }
            }
            .frame(width: Self.labelWidth, alignment: .leading)
            FilesLookSlider(pos: pos, origin: origin, snap: snap, label: label,
                            onChange: onUnit, onEnd: onEnd, onReset: onReset)
            valueBox(fieldID: fieldID, text: text, editText: editText, onCommit: onCommit)
        }
        .frame(height: 22)
    }

    @ViewBuilder private func valueBox(fieldID: String, text: String, editText: String, onCommit: @escaping (String) -> Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: p.theme == .glass ? 6 : 4, style: .continuous)
        let preview = Self.previewEditing?.key == fieldID ? Self.previewEditing : nil
        if editing == fieldID || preview != nil {
            TextField("", text: preview != nil ? .constant(preview!.text) : $draft)
                .textFieldStyle(.plain)
                .font(.system(size: 11).monospacedDigit())
                .multilineTextAlignment(.trailing)
                .padding(.horizontal, 5)
                .frame(width: Self.valueWidth, height: 20)
                .background(shape.fill(p.dark ? Color.black.opacity(0.35) : Color.white))
                .overlay(shape.strokeBorder(p.accent, lineWidth: 1.2))
                .focused($fieldFocus)
                // Geçersiz yazı: değer değişmez, kutu kapanır. Oturum bir kez biter: kaydedilen ya da vazgeçilen
                // kutu odak kaybında yeniden kaydedilmez
                .onSubmit { _ = session?.commit(draft) }
                .onExitCommand { session?.cancel() }
                .onChange(of: fieldFocus) { f in
                    if !f, editing == fieldID { _ = session?.commit(draft) }
                }
                .onAppear {
                    guard preview == nil else { return }
                    DispatchQueue.main.async { fieldFocus = true }
                }
        } else {
            Text(text)
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(p.fg.opacity(0.8))
                .lineLimit(1)
                .padding(.horizontal, 5)
                .frame(width: Self.valueWidth, height: 20, alignment: .trailing)
                .background(shape.fill(p.controlFill.opacity(0.7)))
                .contentShape(Rectangle())
                .onTapGesture { openField(fieldID, editText, onCommit) }
                .help(L("Tıklayıp yaz"))
        }
    }

    private var flipRow: some View {
        HStack(spacing: 8) {
            caption(L("Çevir")).frame(width: Self.labelWidth, alignment: .leading)
            iconToggle("arrow.left.and.right.righttriangle.left.righttriangle.right", on: transform.flipH, help: L("Yatay çevir")) {
                setFlip(horizontal: true)
            }
            // Aynı simge, dik
            iconToggle("arrow.left.and.right.righttriangle.left.righttriangle.right", turned: true, on: transform.flipV, help: L("Dikey çevir")) {
                setFlip(horizontal: false)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 24)
    }

    private func iconToggle(_ symbol: String, turned: Bool = false, on: Bool, help: String, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: p.theme == .glass ? 8 : 5, style: .continuous)
        return Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .medium))
                .rotationEffect(.degrees(turned ? 90 : 0))
                .frame(width: 34, height: 22)
                .foregroundStyle(on ? Color(nsColor: p.brollInk) : p.fg.opacity(0.7))
                .background(shape.fill(on ? p.accent.opacity(0.22) : p.controlFill))
                .overlay(shape.strokeBorder(on ? p.accent.opacity(0.6) : .clear, lineWidth: 1))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var blendRow: some View {
        HStack(spacing: 8) {
            caption(L("Karışım"))
                .onTapGesture(count: 2) { setBlend(.normal) }
                .frame(width: Self.labelWidth, alignment: .leading)
            Button {
                BrollTitleMenu.pop(BrollBlend.allCases.map { b in
                    BrollTitleMenu.Item(title: BrollLookEdit.title(b), checked: b == transform.blend) { setBlend(b) }
                })
            } label: {
                HStack(spacing: 6) {
                    Text(BrollLookEdit.title(transform.blend)).font(.system(size: 12)).lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)).opacity(0.55)
                }
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(RoundedRectangle(cornerRadius: p.theme == .glass ? 12 : (p.theme == .windows ? 4 : 6), style: .continuous)
                    .fill(p.controlFill))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var fitPicker: some View {
        let shape = RoundedRectangle(cornerRadius: p.theme == .glass ? 9 : (p.theme == .windows ? 4 : 6), style: .continuous)
        let inner = RoundedRectangle(cornerRadius: p.theme == .glass ? 7 : (p.theme == .windows ? 3 : 4.5), style: .continuous)
        return HStack(spacing: 2) {
            ForEach(BrollFit.allCases, id: \.self) { f in
                let on = transform.fit == f
                Button { setFit(f) } label: {
                    Text(BrollLookEdit.title(f))
                        .font(.system(size: 11, weight: on ? .semibold : .regular))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .frame(height: 22)
                        .foregroundStyle(on ? Color(nsColor: p.brollInk) : p.fg.opacity(0.78))
                        .background(inner.fill(on ? p.accent.opacity(0.22) : .clear))
                        .contentShape(inner)
                }
                .buttonStyle(.plain)
                .help(BrollLookEdit.help(f))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(shape.fill(p.controlFill))
    }

    // MARK: Efektler

    @ViewBuilder private var effectList: some View {
        if effects.isEmpty {
            Text(L("Efekt yok"))
                .font(.system(size: 11.5))
                .foregroundStyle(label)
                .help(L("Soldaki kitaplıktan ekle ya da sürükle"))
        } else {
            VStack(spacing: 6) {
                ForEach(Array(effects.enumerated()), id: \.element.id) { i, e in
                    effectRow(e, index: i)
                }
            }
        }
    }

    private func effectRow(_ e: BrollEffect, index i: Int) -> some View {
        let hovered = hoverEffect == e.id || Self.previewHoverEffect == e.id
        let shape = RoundedRectangle(cornerRadius: p.theme == .glass ? 10 : (p.theme == .windows ? 4 : 7), style: .continuous)
        let speedRange = BrollLookEdit.speedRange
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Toggle("", isOn: Binding(get: { e.on }, set: { _ in toggleEffect(e.id) }))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
                    .tint(p.accent)
                    .help(L("Efekti aç ya da kapat"))
                Image(systemName: e.kind.symbol)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(e.on ? Color(nsColor: p.brollInk) : p.fg.opacity(0.4))
                    .frame(width: 16)
                Text(e.kind.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(p.fg.opacity(e.on ? 0.92 : 0.5))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(e.kind.title)
                Spacer(minLength: 2)
                if hovered {
                    smallButton("chevron.up", L("Yukarı taşı"), enabled: i > 0) { moveEffect(e.id, by: -1) }
                    smallButton("chevron.down", L("Aşağı taşı"), enabled: i < effects.count - 1) { moveEffect(e.id, by: 1) }
                }
                smallButton("xmark", L("Efekti kaldır"), enabled: true) { removeEffect(e.id) }
            }
            .frame(height: 20)
            .contentShape(Rectangle())
            .onDrag { Self.rowDragProvider(e.id) }
            Group {
                numericRow(label: L("Miktar"), fieldID: "effect.\(e.id.uuidString).amount",
                           pos: e.amount, origin: 0, snap: e.kind.defaultAmount,
                           text: BrollLookEdit.format(.percent, e.amount), editText: BrollLookEdit.editable(.percent, e.amount),
                           onUnit: { setAmount(e.id, $0) },
                           onReset: { resetEffectField(e.id, speed: false) },
                           onCommit: { commitEffectTyped(e.id, speed: false, $0) })
                if e.kind.hasSpeed {
                    numericRow(label: L("Hız"), fieldID: "effect.\(e.id.uuidString).speed",
                               pos: BrollLookEdit.pos(e.speed, speedRange, log: true), origin: BrollLookEdit.pos(1, speedRange, log: true),
                               snap: BrollLookEdit.pos(1, speedRange, log: true),
                               text: BrollLookEdit.format(.factor, e.speed), editText: BrollLookEdit.editable(.factor, e.speed),
                               onUnit: { setSpeed(e.id, BrollLookEdit.value($0, speedRange, log: true)) },
                               onReset: { resetEffectField(e.id, speed: true) },
                               onCommit: { commitEffectTyped(e.id, speed: true, $0) })
                }
            }
            .opacity(e.on ? 1 : 0.45)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(shape.fill(p.fg.opacity(p.dark ? 0.045 : 0.035)))
        .overlay(shape.strokeBorder(p.fg.opacity(hovered ? 0.16 : 0.07), lineWidth: 1))
        .onHover { h in
            if h { hoverEffect = e.id } else if hoverEffect == e.id { hoverEffect = nil }
        }
        .onDrop(of: [Self.rowUTType], delegate: EffectDrop(target: e.id, inspector: self))
        .contextMenu {
            Button(L("Yukarı taşı")) { moveEffect(e.id, by: -1) }.disabled(i == 0)
            Button(L("Aşağı taşı")) { moveEffect(e.id, by: 1) }.disabled(i == effects.count - 1)
            Divider()
            Button(L("Efekti kaldır")) { removeEffect(e.id) }
        }
    }

    private func smallButton(_ symbol: String, _ help: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9.5, weight: .bold))
                .frame(width: 18, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(p.fg.opacity(enabled ? 0.6 : 0.2))
        .disabled(!enabled)
        .help(help)
    }

    /// Efekt satırını sürükleyerek sıralama: yalnız bu özel tür kabul edilir (düz metin sürüklemesi kabul edilmez,
    /// satır yükü bir metin alanına bırakılınca da hiçbir şey yazılmaz). Sıra yalnız bırakınca bir kez değişir
    /// ("effects.order" + onEnd); dışarı bırakılan ya da vazgeçilen sürükleme hiçbir şey göndermez, açık iş kalmaz
    static let rowDragType = "com.firewallstudio.audiotab.broll-effect-row"
    static let rowUTType = UTType(importedAs: rowDragType)

    static func rowDragProvider(_ id: UUID) -> NSItemProvider {
        let item = NSItemProvider()
        item.registerDataRepresentation(forTypeIdentifier: rowDragType, visibility: .ownProcess) { done in
            done(Data(id.uuidString.utf8), nil)
            return nil
        }
        return item
    }

    /// Bırakılan satırı hedefin yerine taşı ve işi kapat. Döner: sıra değişti mi
    @discardableResult func dropEffect(_ id: UUID, on target: UUID) -> Bool {
        let n = BrollLookEdit.moved(effects, id, to: target)
        guard n != effects else { return false }
        onEffects(n, "effects.order")
        onEnd()
        return true
    }

    private struct EffectDrop: DropDelegate {
        let target: UUID
        let inspector: FilesBrollLookInspector

        func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [FilesBrollLookInspector.rowUTType]) }

        func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

        func performDrop(info: DropInfo) -> Bool {
            guard let item = info.itemProviders(for: [FilesBrollLookInspector.rowUTType]).first else { return false }
            let target = self.target, inspector = self.inspector
            _ = item.loadDataRepresentation(forTypeIdentifier: FilesBrollLookInspector.rowDragType) { data, _ in
                guard let d = data, let s = String(data: d, encoding: .utf8), let id = UUID(uuidString: s) else { return }
                DispatchQueue.main.async { MainActor.assumeIsolated { _ = inspector.dropEffect(id, on: target) } }
            }
            return true
        }
    }
}

// MARK: - Değer kutusu oturumu

/// Açık bir değer kutusu. Bir kez biter: `commit` (Return, odak kaybı, başka kutuya geçiş) ya da `cancel`
/// (Esc, `FilesBrollLookInspector.cancelEditing()`, girdilerin dışarıdan değişmesi, denetçinin kapanması)
@MainActor final class FilesLookEditSession {
    /// Şu an açık olan (en çok bir)
    static var open: FilesLookEditSession?

    let field: String
    private let onCommit: (String) -> Bool
    private(set) var finished = false
    /// Kutuyu kapatır (görünüm durumu)
    var close: () -> Void = {}

    init(field: String, onCommit: @escaping (String) -> Bool) {
        self.field = field
        self.onCommit = onCommit
        Self.open?.cancel()
        Self.open = self
    }

    private func finish() -> Bool {
        guard !finished else { return false }
        finished = true
        if Self.open === self { Self.open = nil }
        close()
        return true
    }

    /// Yazılanı kaydet (geçersizse değer değişmez). Döner: değer gönderildi mi
    @discardableResult func commit(_ draft: String) -> Bool {
        guard finish() else { return false }
        return onCommit(draft)
    }

    func cancel() { _ = finish() }
}

// MARK: - Kaydırıcı

/// Temaya uyan ince kaydırıcı. `pos` 0…1; dolgu `origin`'den değere uzanır (sıfır ortadaysa iki yana).
/// Tutamağa tıklayınca değer zıplamaz; boş yere tıklayınca oraya gider. ⌥ basılıyken onda bir hızla ilerler.
/// Varsayılana yakın bırakılan değer ona yapışır. Tutamağa çift tıklayınca sıfırlanır.
struct FilesLookSlider: View {
    let pos: Double
    let origin: Double
    let snap: Double?
    let label: String
    let onChange: (Double) -> Void
    let onEnd: () -> Void
    let onReset: () -> Void
    @Environment(\.filesPalette) private var p
    @State private var anchor: Anchor?
    @State private var moved = false

    struct Anchor { var x: CGFloat; var u: Double; var fine: Bool }

    static let knob: CGFloat = 12
    static let snapZone = 0.012

    /// Sürüklemenin başlangıç değeri: tutamağın üstündeyse değer kalır, değilse tıklanan yer
    static func startValue(at x: CGFloat, width: CGFloat, pos: Double) -> Double {
        let w = max(1, width - knob)
        let knobX = knob / 2 + CGFloat(pos) * w
        if abs(x - knobX) <= knob * 0.75 { return pos }
        return min(1, max(0, Double((x - knob / 2) / w)))
    }

    /// Sürüklemenin değeri (görünümsüz denenebilir)
    static func dragValue(anchor a: Anchor, x: CGFloat, width: CGFloat, snap: Double?) -> Double {
        let w = max(1, width - knob)
        let u = min(1, max(0, a.u + Double(x - a.x) / Double(w) * (a.fine ? 0.1 : 1)))
        if !a.fine, let s = snap, abs(u - s) < snapZone { return s }
        return u
    }

    var body: some View {
        GeometryReader { g in
            let w = max(1, g.size.width - Self.knob)
            let x = Self.knob / 2 + CGFloat(min(1, max(0, pos))) * w
            let o = Self.knob / 2 + CGFloat(min(1, max(0, origin))) * w
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(p.fg.opacity(p.dark ? 0.16 : 0.13))
                    .frame(height: 3)
                Capsule()
                    .fill(p.accent)
                    .frame(width: max(0, abs(x - o)), height: 3)
                    .offset(x: min(x, o))
                if origin > 0.001, origin < 0.999 {
                    Rectangle().fill(p.fg.opacity(0.28)).frame(width: 1, height: 7).offset(x: o - 0.5)
                }
                Circle()
                    .fill(Color.white)
                    .overlay(Circle().strokeBorder(Color.black.opacity(p.dark ? 0.25 : 0.18), lineWidth: 0.5))
                    .shadow(color: .black.opacity(0.3), radius: 1, y: 0.5)
                    .frame(width: Self.knob, height: Self.knob)
                    .offset(x: x - Self.knob / 2)
            }
            .frame(width: g.size.width, height: g.size.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    let fine = NSEvent.modifierFlags.contains(.option)
                    if anchor == nil {
                        anchor = Anchor(x: v.startLocation.x, u: Self.startValue(at: v.startLocation.x, width: g.size.width, pos: pos), fine: fine)
                    } else if anchor!.fine != fine {
                        // ⌥ sürüklerken basıldı / bırakıldı: bu noktadan devam
                        anchor = Anchor(x: v.location.x, u: pos, fine: fine)
                    }
                    guard let a = anchor else { return }
                    if abs(v.location.x - v.startLocation.x) > 1 { moved = true }
                    let u = Self.dragValue(anchor: a, x: v.location.x, width: g.size.width, snap: snap)
                    if abs(u - pos) > 1e-9 { onChange(u) }
                }
                .onEnded { _ in
                    let clicks = NSApp.currentEvent?.clickCount ?? 1
                    let wasMoved = moved
                    anchor = nil
                    moved = false
                    if clicks >= 2, !wasMoved { onReset() } else { onEnd() }
                })
        }
        .frame(height: 18)
        .accessibilityRepresentation {
            Slider(value: Binding(get: { pos }, set: { onChange($0); onEnd() }), in: 0...1) { Text(label) }
        }
    }
}
