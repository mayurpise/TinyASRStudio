import XCTest
@testable import TinyASRStudio

final class TranscriptModelsTests: XCTestCase {
    func testWordJoinerHandlesSpacesJoinFlagAndParagraphBreaks() {
        let words = [
            TimedWord(text: "Hello", start: 0.0, end: 0.4),
            TimedWord(text: "world.", start: 0.4, end: 0.9),
            TimedWord(text: "\n\n", start: 0.9, end: 0.9, join: true),
            TimedWord(text: "你", start: 1.0, end: 1.2, join: true),
            TimedWord(text: "好", start: 1.2, end: 1.4, join: true),
            TimedWord(text: "。", start: 1.4, end: 1.5, join: true)
        ]

        XCTAssertEqual(WordJoiner.join(words), "Hello world.\n\n你好。")
    }

    func testWordJoinerLiveBoundaries() {
        let committed = [TimedWord(text: "First", start: 0.0, end: 0.3)]
        let open = [TimedWord(text: "second", start: 0.3, end: 0.7)]
        let tail = [TimedWord(text: "third", start: 0.7, end: 1.0)]

        let joined = WordJoiner.joinLive(committed: committed, open: open, tail: tail)
        XCTAssertEqual(joined.committedText, "First")
        XCTAssertEqual(joined.openText, " second")
        XCTAssertEqual(joined.tailText, " third")

        let cjk = WordJoiner.joinLive(
            committed: [TimedWord(text: "中", start: 0, end: 0.2, join: true)],
            open: [TimedWord(text: "文", start: 0.2, end: 0.4, join: true)],
            tail: [TimedWord(text: "。", start: 0.4, end: 0.5, join: true)]
        )
        XCTAssertEqual(cjk.committedText, "中")
        XCTAssertEqual(cjk.openText, "文")
        XCTAssertEqual(cjk.tailText, "。")
    }

    func testTranscriptEventJSONDecodingAllFourEventTypes() throws {
        let json = """
        [
          {"type":"commit","words":[{"text":"Hello,","start":0.52,"end":0.90},{"text":"world.","start":0.92,"end":1.35}]},
          {"type":"replace","words":[{"text":"Hello,","start":0.52,"end":0.90},{"text":"\\n\\n","start":0.91,"end":0.91,"join":true},{"text":"World.","start":0.92,"end":1.35}]},
          {"type":"partial","open":[{"text":"How","start":1.50,"end":1.70}],"tail":[{"text":"are","start":1.71,"end":1.85}]},
          {"type":"eou","at":3.10,"p":0.935}
        ]
        """.data(using: .utf8)!

        let events = try JSONDecoder().decode([TranscriptEvent].self, from: json)
        XCTAssertEqual(events.count, 4)

        if case .commit(let words) = events[0] {
            XCTAssertEqual(words.count, 2)
            XCTAssertFalse(words[0].join)
        } else {
            XCTFail("Expected commit event")
        }

        if case .replace(let words) = events[1] {
            XCTAssertTrue(words[1].isLineBreak)
            XCTAssertTrue(words[1].join)
        } else {
            XCTFail("Expected replace event")
        }

        if case .partial(let open, let tail) = events[2] {
            XCTAssertEqual(open.first?.text, "How")
            XCTAssertEqual(tail.first?.text, "are")
        } else {
            XCTFail("Expected partial event")
        }

        if case .eou(let at, let p) = events[3] {
            XCTAssertEqual(at, 3.10, accuracy: 0.001)
            XCTAssertEqual(p, 0.935, accuracy: 0.001)
        } else {
            XCTFail("Expected eou event")
        }
    }

    func testExportersProduceValidOutputs() throws {
        let words = [
            TimedWord(text: "Hello", start: 0.0, end: 0.5),
            TimedWord(text: "TinyASR.", start: 0.5, end: 1.25),
            TimedWord(text: "\n\n", start: 1.3, end: 1.3, join: true),
            TimedWord(text: "Second", start: 2.0, end: 2.6),
            TimedWord(text: "paragraph.", start: 2.6, end: 3.4)
        ]
        let record = TranscriptRecord(
            title: "Sample Note",
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            source: .audioFile,
            languageCode: "en",
            durationSeconds: 3.4,
            words: words,
            realtimeFactor: 120.4
        )

        XCTAssertTrue(TranscriptExporter.exportTXT(record).contains("Hello TinyASR.\n\nSecond paragraph."))
        let md = TranscriptExporter.exportMarkdown(record)
        XCTAssertTrue(md.contains("# Sample Note"))
        XCTAssertTrue(md.contains("120.4× realtime"))

        let srt = TranscriptExporter.exportSRT(words)
        XCTAssertTrue(srt.contains("00:00:00,000 --> 00:00:01,250"))
        XCTAssertTrue(srt.contains("00:00:02,000 --> 00:00:03,400"))

        let vtt = TranscriptExporter.exportVTT(words)
        XCTAssertTrue(vtt.hasPrefix("WEBVTT\n\n"))
        XCTAssertTrue(vtt.contains("00:00:00.000 --> 00:00:01.250"))

        let jsonData = try TranscriptExporter.exportJSON(record)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(TranscriptRecord.self, from: jsonData)
        XCTAssertEqual(decoded.id, record.id)
        XCTAssertEqual(decoded.words, record.words)
    }

    func testCueIsSplitAtTheLengthLimit() {
        // 17 words join to 84 characters, the most that fits two 42-character lines.
        let words = (0..<20).map { TimedWord(text: "word", start: Double($0) * 0.25, end: Double($0) * 0.25 + 0.25) }

        let cues = TranscriptExporter.buildSubtitleCues(words)

        XCTAssertEqual(cues.map(\.start), [0, 4.25])
        XCTAssertEqual(cues.map(\.end), [4.25, 5])
    }

    func testCueIsSplitAtTheDurationLimit() {
        let words = (0..<16).map { TimedWord(text: "word", start: Double($0) * 0.5, end: Double($0) * 0.5 + 0.5) }

        let cues = TranscriptExporter.buildSubtitleCues(words)

        XCTAssertEqual(cues.map(\.start), [0, 6])
        XCTAssertEqual(cues.map(\.end), [6, 8])
    }
}
