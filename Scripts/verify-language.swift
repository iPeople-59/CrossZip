import Foundation
@main struct LanguageSmoke {
    static func main() {
        precondition(InterfaceLanguage.simplifiedChinese.text("解压密码","Archive password")=="解压密码")
        precondition(InterfaceLanguage.english.text("解压密码","Archive password")=="Archive password")
        print("Language smoke passed: 简体中文 / English")
    }
}
