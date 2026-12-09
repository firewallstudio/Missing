import Foundation

// MARK: - Kaynak paketi
//
// Sesler, simgeler ve gömülü araçlar Missing.app'in Resources klasöründe durur. Kod gömülü yardımcı uygulamadan
// (Missing.app/Contents/Helpers/….app) çalışırken Bundle.main o küçük pakettir; kaynaklar için dıştaki Missing.app gerekir.

enum AppResources {
    static let mainID = "com.firewallstudio.audiotab"
    static let helperID = "com.firewallstudio.audiotab.video"

    /// Yardımcının dıştaki Missing.app'i: kimlik yardımcınınki ve yer tam olarak …/X.app/Contents/Helpers/Y.app,
    /// dıştaki paketin kimliği Missing'inki. Klasör adı tek başına yetmez.
    static func outerApp(helperURL url: URL, bundleID: String?) -> Bundle? {
        guard bundleID == helperID else { return nil }
        let me = url.standardizedFileURL
        let helpers = me.deletingLastPathComponent()
        let contents = helpers.deletingLastPathComponent()
        let outer = contents.deletingLastPathComponent()
        guard me.pathExtension == "app", helpers.lastPathComponent == "Helpers", contents.lastPathComponent == "Contents",
              outer.pathExtension == "app", let b = Bundle(url: outer), b.bundleIdentifier == mainID else { return nil }
        return b
    }

    /// Kaynakların durduğu paket: Missing.app (yardımcı uygulamadan çalışırken dıştaki paket)
    static let bundle: Bundle = outerApp(helperURL: Bundle.main.bundleURL, bundleID: Bundle.main.bundleIdentifier) ?? Bundle.main

    /// Yardımcı uygulamanın içinden mi çalışıyoruz (Missing.app'in içinde, yardımcının kimliğiyle)
    static var isHelper: Bool { bundle !== Bundle.main }

    /// Yardımcının kimliğiyle mi çalışıyoruz (paketin dışına kopyalanmış olsa da): menü çubuğu uygulaması asla başlamaz
    static var runsAsHelperID: Bool { Bundle.main.bundleIdentifier == helperID }
}
