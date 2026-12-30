import XCTest
@testable import TinyASRStudio

final class ModelCatalogTests: XCTestCase {
    func testCatalogHas37UniquePacksAndValidURLs() {
        XCTAssertEqual(ModelCatalog.allPacks.count, 37)

        let ids = Set(ModelCatalog.allPacks.map(\.id))
        let remotes = Set(ModelCatalog.allPacks.map(\.remoteFile))
        XCTAssertEqual(ids.count, 37)
        XCTAssertEqual(remotes.count, 37)

        for pack in ModelCatalog.allPacks {
            XCTAssertFalse(pack.languages.isEmpty)
            XCTAssertTrue(pack.sizeMB > 0)
            XCTAssertTrue(pack.primaryURL.absoluteString.hasPrefix("https://huggingface.co/TelegramMessenger/TinyASR/"))
            XCTAssertTrue(pack.fallbackURL.absoluteString.hasPrefix("https://github.com/dkaraush/tinyasr/raw/"))
        }
    }

    func testTinyLIDAliasAndVariantResolution() {
        let nn = ModelCatalog.resolvePack(forLanguageCode: "nn")
        XCTAssertEqual(nn?.pack.id, "nl-sv-no-da-is-af.tzf")
        XCTAssertEqual(nn?.languageCode, "no-Nynorsk")

        let kmr = ModelCatalog.resolvePack(forLanguageCode: "kmr")
        XCTAssertEqual(kmr?.pack.id, "ku.tzf")
        XCTAssertEqual(kmr?.languageCode, "ku-Kurmanji")

        let ckb = ModelCatalog.resolvePack(forLanguageCode: "ckb")
        XCTAssertEqual(ckb?.pack.id, "ku.tzf")
        XCTAssertEqual(ckb?.languageCode, "ku-Sorani")

        let zhPref = ModelCatalog.resolvePack(
            forLanguageCode: "zh",
            preferredVariants: ["zh": "zh-Hant"]
        )
        XCTAssertEqual(zhPref?.pack.id, "zh.tzf")
        XCTAssertEqual(zhPref?.languageCode, "zh-Hant")

        let uz = ModelCatalog.resolvePack(
            forLanguageCode: "uz",
            preferredVariants: ["uz": "uz-Cyrl"]
        )
        XCTAssertEqual(uz?.pack.id, "uz.tzf")
        XCTAssertEqual(uz?.languageCode, "uz-Cyrl")
    }

    func testPreferredVariantWinsOverBareLanguageButNotOverExplicitVariant() {
        let preferred = ["sr": "sr_latn", "no": "no-Nynorsk"]
        XCTAssertEqual(ModelCatalog.resolvePack(forLanguageCode: "sr", preferredVariants: preferred)?.languageCode, "sr_latn")
        XCTAssertEqual(ModelCatalog.resolvePack(forLanguageCode: "no", preferredVariants: preferred)?.languageCode, "no-Nynorsk")
        XCTAssertEqual(ModelCatalog.resolvePack(forLanguageCode: "nb", preferredVariants: preferred)?.languageCode, "no-Bokmål")
        XCTAssertEqual(ModelCatalog.resolvePack(forLanguageCode: "sr")?.languageCode, "sr")
    }

    func testDetectionCandidatesKeepOnlyThePreferredVariant() {
        let candidates = ModelCatalog.detectionCandidates(
            installedCodes: ["en", "zh-Hans", "zh-Hant", "uz-Latn", "uz-Cyrl", "ku-Kurmanji", "ku-Sorani"],
            preferredVariants: ["zh": "zh-Hant", "ku": "ku-Sorani", "sr": "sr_latn"]
        )
        XCTAssertEqual(candidates, ["en", "zh-Hant", "uz-Latn", "uz-Cyrl", "ku-Kurmanji", "ku-Sorani"])
    }

    func testBengaliResolutionPrefersInstalledOrDedicatedPack() {
        let defaultBN = ModelCatalog.resolvePack(forLanguageCode: "bn")
        XCTAssertEqual(defaultBN?.pack.id, "bn.tzf")

        let indicInstalled = ModelCatalog.resolvePack(
            forLanguageCode: "bn",
            installedPackIDs: ["gu-bn-pa-si-or-as.tzf"]
        )
        XCTAssertEqual(indicInstalled?.pack.id, "gu-bn-pa-si-or-as.tzf")
    }
}
