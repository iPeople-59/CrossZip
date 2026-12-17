import Foundation

enum InterfaceLanguage: String {
    case simplifiedChinese = "zh-Hans"
    case english = "en"

    static var system: Self {
        // Use the same bundle localization as Finder's service menu.
        let localization = Bundle.main.preferredLocalizations.first
        return localization.flatMap(Self.init(rawValue:)) ?? .english
    }

    func text(_ simplified: String, _ english: String) -> String {
        self == .simplifiedChinese ? simplified : english
    }
}
