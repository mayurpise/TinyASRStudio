import Foundation

/// A single timed word, character, or paragraph-break token produced by TinyASR.
public struct TimedWord: Codable, Hashable, Sendable {
    public var text: String
    public var start: Double
    public var end: Double
    /// When `true`, this token attaches directly to the preceding token without a space
    /// (used for CJK characters, Khmer syllables, and `\n`/`\n\n` paragraph breaks).
    public var join: Bool

    public init(text: String, start: Double, end: Double, join: Bool = false) {
        self.text = text
        self.start = start
        self.end = end
        self.join = join
    }

    enum CodingKeys: String, CodingKey {
        case text, start, end, join
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.text = try container.decode(String.self, forKey: .text)
        self.start = try container.decode(Double.self, forKey: .start)
        self.end = try container.decode(Double.self, forKey: .end)
        self.join = try container.decodeIfPresent(Bool.self, forKey: .join) ?? false
    }

    public var isLineBreak: Bool {
        text == "\n" || text == "\n\n"
    }
}

/// Decoded event emitted by `tinyasr_session_push` / `tinyasr_session_finish`.
public enum TranscriptEvent: Sendable, Decodable, Equatable {
    case commit([TimedWord])
    case replace([TimedWord])
    case partial(open: [TimedWord], tail: [TimedWord])
    case eou(at: Double, probability: Double)

    enum CodingKeys: String, CodingKey {
        case type, words, open, tail, at, p
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(String.self, forKey: .type)
        switch kind {
        case "commit":
            let words = try container.decodeIfPresent([TimedWord].self, forKey: .words) ?? []
            self = .commit(words)
        case "replace":
            let words = try container.decodeIfPresent([TimedWord].self, forKey: .words) ?? []
            self = .replace(words)
        case "partial":
            let open = try container.decodeIfPresent([TimedWord].self, forKey: .open) ?? []
            let tail = try container.decodeIfPresent([TimedWord].self, forKey: .tail) ?? []
            self = .partial(open: open, tail: tail)
        case "eou":
            let at = try container.decodeIfPresent(Double.self, forKey: .at) ?? 0
            let p = try container.decodeIfPresent(Double.self, forKey: .p) ?? 0
            self = .eou(at: at, probability: p)
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .type,
                in: container,
                debugDescription: "Unknown TinyASR event type: \(kind)"
            )
        }
    }
}

/// Joins timed words obeying TinyASR's `join` flag and TinyPar `\n`/`\n\n` breaks.
public enum WordJoiner {
    public static func join(_ words: [TimedWord]) -> String {
        var out = ""
        for word in words {
            if word.isLineBreak {
                out.append(word.text)
                continue
            }
            if !out.isEmpty && !out.hasSuffix("\n") && !word.join {
                out.append(" ")
            }
            out.append(word.text)
        }
        return out
    }

    /// Joins live committed, open-sentence, and streaming-tail words with accurate boundary spacing.
    public static func joinLive(
        committed: [TimedWord],
        open: [TimedWord],
        tail: [TimedWord]
    ) -> (committedText: String, openText: String, tailText: String) {
        let committedText = join(committed)

        var openText = join(open)
        if !committedText.isEmpty,
           !committedText.hasSuffix("\n"),
           let firstOpen = open.first,
           !firstOpen.isLineBreak,
           !firstOpen.join {
            openText = " " + openText
        }

        var tailText = join(tail)
        let prefixExists = !committedText.isEmpty || !open.isEmpty
        let prefixEndsNewline = open.isEmpty
            ? committedText.hasSuffix("\n")
            : openText.hasSuffix("\n")
        if prefixExists,
           !prefixEndsNewline,
           let firstTail = tail.first,
           !firstTail.isLineBreak,
           !firstTail.join {
            tailText = " " + tailText
        }

        return (committedText, openText, tailText)
    }

    /// Splits a token stream into paragraph strings whenever `\n\n` or `\n` tokens occur.
    public static func paragraphs(from words: [TimedWord]) -> [[TimedWord]] {
        var groups: [[TimedWord]] = []
        var current: [TimedWord] = []
        for word in words {
            if word.isLineBreak {
                if !current.isEmpty {
                    groups.append(current)
                    current = []
                }
            } else {
                current.append(word)
            }
        }
        if !current.isEmpty {
            groups.append(current)
        }
        return groups
    }
}

/// Origin of a saved transcript record.
public enum TranscriptSource: String, Codable, CaseIterable, Identifiable, Sendable {
    case dictation
    case liveStudio
    case audioFile

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dictation: return "Dictation"
        case .liveStudio: return "Live Studio"
        case .audioFile: return "File"
        }
    }

    public var systemImage: String {
        switch self {
        case .dictation: return "mic.badge.plus"
        case .liveStudio: return "waveform"
        case .audioFile: return "doc.text.fill"
        }
    }
}

/// Persisted transcript entry stored by `HistoryStore`.
public struct TranscriptRecord: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var createdAt: Date
    public var source: TranscriptSource
    public var languageCode: String
    public var durationSeconds: Double
    public var words: [TimedWord]
    public var plainText: String
    public var sourceAppName: String?
    public var mediaFilePath: String?
    public var realtimeFactor: Double?

    public init(
        id: UUID = UUID(),
        title: String,
        createdAt: Date = Date(),
        source: TranscriptSource,
        languageCode: String,
        durationSeconds: Double,
        words: [TimedWord],
        plainText: String? = nil,
        sourceAppName: String? = nil,
        mediaFilePath: String? = nil,
        realtimeFactor: Double? = nil
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.source = source
        self.languageCode = languageCode
        self.durationSeconds = durationSeconds
        self.words = words
        self.plainText = plainText ?? WordJoiner.join(words)
        self.sourceAppName = sourceAppName
        self.mediaFilePath = mediaFilePath
        self.realtimeFactor = realtimeFactor
    }

    public var wordCount: Int {
        words.filter { !$0.isLineBreak }.count
    }
}

/// Supported export formats for transcripts.
public enum ExportFormat: String, CaseIterable, Identifiable, Sendable {
    case txt
    case markdown
    case srt
    case vtt
    case json

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .txt: return "Plain Text (.txt)"
        case .markdown: return "Markdown (.md)"
        case .srt: return "SubRip Subtitles (.srt)"
        case .vtt: return "WebVTT Subtitles (.vtt)"
        case .json: return "JSON with Timestamps (.json)"
        }
    }

    public var fileExtension: String {
        switch self {
        case .txt: return "txt"
        case .markdown: return "md"
        case .srt: return "srt"
        case .vtt: return "vtt"
        case .json: return "json"
        }
    }
}

/// A single subtitle cue computed from word-level timestamps.
public struct SubtitleCue: Equatable, Sendable {
    public let index: Int
    public let start: Double
    public let end: Double
    public let text: String
}

/// Formats transcripts as TXT, Markdown, SRT, VTT, and structured JSON.
public enum TranscriptExporter {
    public static func exportTXT(_ record: TranscriptRecord) -> String {
        let body = record.plainText.isEmpty ? WordJoiner.join(record.words) : record.plainText
        return body + (body.hasSuffix("\n") ? "" : "\n")
    }

    public static func exportMarkdown(_ record: TranscriptRecord) -> String {
        let formatter = ISO8601DateFormatter()
        let dateString = formatter.string(from: record.createdAt)
        var lines: [String] = [
            "# \(record.title)",
            "",
            "- **Date:** \(dateString)",
            "- **Source:** \(record.source.displayName)",
            "- **Language:** \(LanguageDisplayInfo.englishName(for: record.languageCode)) (`\(record.languageCode)`)",
            "- **Duration:** \(formatDuration(record.durationSeconds))"
        ]
        if let app = record.sourceAppName, !app.isEmpty {
            lines.append("- **App:** \(app)")
        }
        if let rtf = record.realtimeFactor, rtf > 0 {
            lines.append(String(format: "- **Speed:** %.1f× realtime", rtf))
        }
        lines.append("")
        lines.append("---")
        lines.append("")

        let groups = WordJoiner.paragraphs(from: record.words)
        if !groups.isEmpty {
            for group in groups {
                let start = group.first?.start ?? 0
                let text = WordJoiner.join(group)
                lines.append("**[\(formatTimestampShort(start))]** \(text)")
                lines.append("")
            }
        } else {
            let body = record.plainText.isEmpty ? WordJoiner.join(record.words) : record.plainText
            lines.append(body)
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    public static func buildSubtitleCues(
        _ words: [TimedWord],
        maxCharsPerLine: Int = 42,
        maxLines: Int = 2,
        maxDuration: Double = 6.0
    ) -> [SubtitleCue] {
        let maxChars = maxCharsPerLine * maxLines
        var cues: [SubtitleCue] = []
        var bucket: [TimedWord] = []

        func flush() {
            guard let first = bucket.first, let last = bucket.last else { return }
            let joined = WordJoiner.join(bucket).trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty {
                let wrapped = wrapLines(joined, maxCharsPerLine: maxCharsPerLine, maxLines: maxLines)
                cues.append(
                    SubtitleCue(
                        index: cues.count + 1,
                        start: max(0, first.start),
                        end: max(first.start + 0.1, last.end),
                        text: wrapped
                    )
                )
            }
            bucket.removeAll(keepingCapacity: true)
        }

        for word in words {
            if word.isLineBreak {
                flush()
                continue
            }
            if !bucket.isEmpty {
                let candidateText = WordJoiner.join(bucket + [word])
                let candidateDuration = word.end - bucket[0].start
                if candidateText.count > maxChars || candidateDuration > maxDuration {
                    flush()
                }
            }
            bucket.append(word)
            if isSentenceTerminal(word.text) && WordJoiner.join(bucket).count >= 18 {
                flush()
            }
        }
        flush()
        return cues
    }

    public static func exportSRT(_ words: [TimedWord]) -> String {
        let cues = buildSubtitleCues(words)
        return cues.map { cue in
            """
            \(cue.index)
            \(formatSRTTime(cue.start)) --> \(formatSRTTime(cue.end))
            \(cue.text)
            """
        }.joined(separator: "\n\n") + (cues.isEmpty ? "" : "\n")
    }

    public static func exportVTT(_ words: [TimedWord]) -> String {
        let cues = buildSubtitleCues(words)
        let body = cues.map { cue in
            """
            \(formatVTTTime(cue.start)) --> \(formatVTTTime(cue.end))
            \(cue.text)
            """
        }.joined(separator: "\n\n")
        return "WEBVTT\n\n" + body + (cues.isEmpty ? "" : "\n")
    }

    public static func exportJSON(_ record: TranscriptRecord) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(record)
    }

    public static func formatSRTTime(_ seconds: Double) -> String {
        formatSubtitleTime(seconds, millisecondSeparator: ",")
    }

    public static func formatVTTTime(_ seconds: Double) -> String {
        formatSubtitleTime(seconds, millisecondSeparator: ".")
    }

    public static func formatDuration(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%d:%02d", m, s)
    }

    public static func formatTimestampShort(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%02d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    private static func formatSubtitleTime(_ seconds: Double, millisecondSeparator: String) -> String {
        let clamped = max(0, seconds)
        let totalMillis = Int((clamped * 1000.0).rounded())
        let h = totalMillis / 3_600_000
        let m = (totalMillis % 3_600_000) / 60_000
        let s = (totalMillis % 60_000) / 1000
        let ms = totalMillis % 1000
        return String(format: "%02d:%02d:%02d%@%03d", h, m, s, millisecondSeparator, ms)
    }

    private static func isSentenceTerminal(_ text: String) -> Bool {
        guard let last = text.trimmingCharacters(in: .whitespaces).last else { return false }
        return ".!?。？！؟।॥។៕။።։۔།".contains(last)
    }

    private static func wrapLines(_ text: String, maxCharsPerLine: Int, maxLines: Int) -> String {
        guard text.count > maxCharsPerLine, maxLines >= 2 else { return text }
        let words = text.split(separator: " ").map(String.init)
        guard words.count > 1 else { return text }

        var lines: [String] = []
        var current = ""
        for word in words {
            let candidate = current.isEmpty ? word : "\(current) \(word)"
            if candidate.count <= maxCharsPerLine || current.isEmpty {
                current = candidate
            } else {
                lines.append(current)
                current = word
                if lines.count == maxLines - 1 {
                    break
                }
            }
        }
        let consumedCount = lines.joined(separator: " ").split(separator: " ").count
        let remaining = words.dropFirst(consumedCount).joined(separator: " ")
        if !remaining.isEmpty {
            lines.append(remaining)
        } else if !current.isEmpty {
            lines.append(current)
        }
        return lines.joined(separator: "\n")
    }
}
