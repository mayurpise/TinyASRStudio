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

    func testUnreadableHistoryIsKeptWhenANewRecordIsSaved() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("TinyASRHistoryTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let fileURL = tempDir.appendingPathComponent("history.json")
        let damaged = Data("[{\"title\": \"cut off".utf8)
        try damaged.write(to: fileURL)

        let store = HistoryStore(fileURL: fileURL)
        XCTAssertNotNil(store.lastError)
        XCTAssertTrue(store.add(TranscriptRecord(
            title: "New",
            source: .dictation,
            languageCode: "en",
            durationSeconds: 1,
            words: [TimedWord(text: "Hi", start: 0, end: 0.3)]
        )))

        let names = try FileManager.default.contentsOfDirectory(atPath: tempDir.path)
        let backup = try XCTUnwrap(names.first { $0.hasPrefix("history.json.corrupt-") })
        XCTAssertEqual(try Data(contentsOf: tempDir.appendingPathComponent(backup)), damaged)
        XCTAssertEqual(HistoryStore(fileURL: fileURL).records.count, 1)
    }

    func testFailedSaveIsReported() throws {
        let blocker = FileManager.default.temporaryDirectory
            .appendingPathComponent("TinyASRHistoryTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: blocker) }
        try Data().write(to: blocker)

        let store = HistoryStore(fileURL: blocker.appendingPathComponent("history.json"))
        let saved = store.add(TranscriptRecord(
            title: "New",
            source: .dictation,
            languageCode: "en",
            durationSeconds: 1,
            words: [TimedWord(text: "Hi", start: 0, end: 0.3)]
        ))

        XCTAssertFalse(saved)
        XCTAssertNotNil(store.lastError)
    }
}
