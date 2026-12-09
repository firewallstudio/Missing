import AppKit
import os

// MARK: - Klavyenin ses tuşları (monitör sesi)
//
// Ses bir DDC'li monitörden çıkarken macOS'un yazılım sesi yoktur; ses tuşları bir şey yapmaz.
// O durumda (ve yalnız o durumda) ses aç / kıs / sessiz tuşları Missing'e geçer: olay yutulur, monitörün
// DDC sesi 16 adımdan biri kadar değişir (⌥⇧ ile dörtte bir adım), küçük bir bildirim görünür.
// Başka her durumda olay hiç dokunulmadan geçer. Yol yakalayıcının kendi iş parçacığında, ana iş
// parçacığını beklemeden çalışır; en ufak şüphede olay geçer.

enum VolumeKeySettings {
    static let key = "monitorVolumeKeys.enabled"
    /// Ses tuşlarıyla monitör sesi (Özellikler; varsayılan açık)
    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

/// Yakalayıcı iş parçacığının okuduğu tek bayrak: ses tuşları şu an Missing'de mi
enum VolumeKeyGate {
    private static let state = OSAllocatedUnfairLock(initialState: false)
    static func set(_ on: Bool) { state.withLock { $0 = on } }
    static var isOn: Bool { state.withLock { $0 } }
}

enum VolumeKeyDecision: Equatable {
    /// Olay olduğu gibi geçer
    case pass
    /// Yutulur, bir şey yapılmaz (bırakma, sessiz tuşunun tekrarı)
    case swallow
    /// Yutulur ve komut çalışır
    case act(VolumeKeyAction)

    /// NX_SYSDEFINED olayının alt türü: yardımcı tuşlar (ses, parlaklık, oynat…)
    static let auxSubtype = 8
    static let soundUp = 0, soundDown = 1, mute = 7

    /// Saf karar: alt tür, data1 (tuş kodu, durum, tekrar), değiştirici tuşlar ve kapının durumu
    static func decide(subtype: Int, data1: Int, flags: CGEventFlags, intercept: Bool) -> VolumeKeyDecision {
        guard intercept, subtype == auxSubtype else { return .pass }
        let code = (data1 & 0xFFFF_0000) >> 16
        guard code == soundUp || code == soundDown || code == mute else { return .pass }
        // ⌘ / ⌃ ile: bizim değil. Yalnız ⌥: macOS Ses ayarlarını açar.
        if flags.contains(.maskCommand) || flags.contains(.maskControl) { return .pass }
        let alt = flags.contains(.maskAlternate), shift = flags.contains(.maskShift)
        if alt && !shift { return .pass }
        let fine = alt && shift
        let keyFlags = data1 & 0xFFFF
        let state = (keyFlags & 0xFF00) >> 8
        let isRepeat = keyFlags & 0x1 != 0
        switch state {
        case 0x0A:   // basıldı (ya da basılı tutuluyor)
            if code == mute { return isRepeat ? .swallow : .act(.mute) }
            return .act(code == soundUp ? .up(fine: fine) : .down(fine: fine))
        case 0x0B:   // bırakıldı: basışı yuttuk, bırakmayı da yut
            return .swallow
        default:
            return .pass
        }
    }
}

enum VolumeKeyTap {
    /// CGEventType için NX_SYSDEFINED (Swift'te adı yok)
    static let systemDefinedType: UInt32 = 14
    static let mask: UInt64 = 1 << 14

    /// Yakalayıcı iş parçacığında çağrılır. true: olay yutulur. Kapı kapalıyken hiçbir şeye bakmadan geçer.
    static func handle(_ event: CGEvent) -> Bool {
        guard VolumeKeyGate.isOn else { return false }
        guard let ns = NSEvent(cgEvent: event), ns.type == .systemDefined else { return false }
        let d = VolumeKeyDecision.decide(subtype: Int(ns.subtype.rawValue), data1: ns.data1, flags: event.flags, intercept: true)
        switch d {
        case .pass: return false
        case .swallow: return true
        case .act(let a):
            DispatchQueue.main.async { MainActor.assumeIsolated { VolumeKeys.perform(a) } }
            return true
        }
    }
}

/// Ana iş parçacığında: komutu modele uygula, bildirimi göster
@MainActor enum VolumeKeys {
    static var hud: VolumeHUDController?

    static func perform(_ a: VolumeKeyAction) {
        let v = VolumeControl.shared
        guard v.handleKey(a) else { return }
        hud?.show(level: v.level, muted: v.muted, name: v.monitorName ?? "")
    }
}
