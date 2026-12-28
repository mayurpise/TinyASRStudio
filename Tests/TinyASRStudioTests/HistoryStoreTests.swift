import XCTest
@testable import TinyASRStudio

@MainActor
final class HistoryStoreTests: XCTestCase {
    func testPersistenceFilteringAndDeletion() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("TinyASRHistoryTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("history.json")
        let store = HistoryStore(fileURL: fileURL)

        let dictation = TranscriptRecord(
            title: "Quick Dictation",
            source: .dictation,
            languageCode: "en",
            durationSeconds: 4.2,
            words: [TimedWord(text: "Ship", start: 0, end: 0.3), TimedWord(text: "it.", start: 0.3, end: 0.7)],
            sourceAppName: "Notes"
        )
        let fileRec = TranscriptRecord(
            title: "meeting.m4a",
            source: .audioFile,
            languageCode: "ru",
            durationSeconds: 120.0,
            words: [TimedWord(text: "Привет", start: 0, end: 0.5)]
        )

        store.add(dictation)
        store.add(fileRec)
        XCTAssertEqual(store.records.count, 2)

        let reloaded = HistoryStore(fileURL: fileURL)
        XCTAssertEqual(reloaded.records.count, 2)
        XCTAssertEqual(reloaded.filtered(query: "notes", source: nil).count, 1)
        XCTAssertEqual(reloaded.filtered(query: "", source: .audioFile).count, 1)
        XCTAssertEqual(reloaded.filtered(query: "привет", source: .audioFile).first?.id, fileRec.id)

        reloaded.delete(dictation)
        XCTAssertEqual(reloaded.records.count, 1)

        let afterDelete = HistoryStore(fileURL: fileURL)
        XCTAssertEqual(afterDelete.records.count, 1)
        XCTAssertEqual(afterDelete.records.first?.id, fileRec.id)
    }
}
