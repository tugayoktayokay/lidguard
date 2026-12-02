import XCTest
@testable import LidGuardCore

final class LocalizationTests: XCTestCase {
    func testAutoResolutionMatchesPreferredLanguage() {
        XCTAssertEqual(AppLanguage.resolve(.auto, preferredLanguages: ["tr-TR", "en-US"]), .tr)
        XCTAssertEqual(AppLanguage.resolve(.auto, preferredLanguages: ["de-DE"]), .de)
        XCTAssertEqual(AppLanguage.resolve(.auto, preferredLanguages: ["es-ES"]), .es)
        XCTAssertEqual(AppLanguage.resolve(.auto, preferredLanguages: ["fr-FR"]), .fr)
        XCTAssertEqual(AppLanguage.resolve(.auto, preferredLanguages: ["ja-JP", "ko-KR"]), .en)
    }

    func testExplicitLanguageOverridesSystemPreference() {
        XCTAssertEqual(AppLanguage.resolve(.en, preferredLanguages: ["tr-TR"]), .en)
        XCTAssertEqual(AppLanguage.resolve(.tr, preferredLanguages: ["en-US"]), .tr)
    }

    func testAllKeysExistForEveryConcreteLanguage() {
        for lang in AppLanguage.concreteLanguages {
            for key in L10nKey.allCases {
                let value = L10n.t(key, lang: lang)
                XCTAssertFalse(value.isEmpty, "Missing translation for \(key) in \(lang.rawValue)")
            }
        }
    }
}
