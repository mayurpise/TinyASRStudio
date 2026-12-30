import XCTest
@testable import TinyASRStudio

@MainActor
final class AppSettingsTests: XCTestCase {
    func testPickingALanguageRemembersOrClearsItsPreferredVariant() throws {
        let suite = "AppSettingsTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)

        settings.selectedLanguageMode = "sr_latn"
        XCTAssertEqual(settings.preferredVariants, ["sr": "sr_latn"])

        settings.selectedLanguageMode = "auto"
        XCTAssertEqual(settings.preferredVariants, ["sr": "sr_latn"])

        settings.selectedLanguageMode = "sr"
        XCTAssertEqual(settings.preferredVariants, [:])
    }
}
