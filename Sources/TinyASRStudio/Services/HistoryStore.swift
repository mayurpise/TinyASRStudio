import Foundation

/// Atomic JSON-backed persistence store for saved transcripts.
@MainActor
public final class HistoryStore: ObservableObject {
    @Published public private(set) var records: [TranscriptRecord] = []

    @Published public var lastError: String?

    public let fileURL: URL
    private var unreadableFileInPlace = false

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.fileURL = appSupport
                .appendingPathComponent("TinyASRStudio", isDirectory: true)
                .appendingPathComponent("History", isDirectory: true)
                .appendingPathComponent("history.json")
        }
        load()
    }

    public func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            records = []
            return
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let decoded = try decoder.decode([TranscriptRecord].self, from: data)
            records = decoded.sorted { $0.createdAt > $1.createdAt }
        } catch {
            records = []
            setAsideUnreadableFile()
        }
    }

    /// Moves the unreadable history away so the next save cannot overwrite it.
    private func setAsideUnreadableFile() {
        let backup = fileURL.appendingPathExtension("corrupt-\(Int(Date().timeIntervalSince1970))")
        do {
            try FileManager.default.moveItem(at: fileURL, to: backup)
            lastError = "Saved history could not be read. The file was kept as \(backup.lastPathComponent)."
        } catch {
            unreadableFileInPlace = true
            lastError = "Saved history could not be read, so new transcripts will not be saved. \(error.localizedDescription)"
        }
    }

    /// Returns whether the record reached the disk; `lastError` says why it did not.
    @discardableResult
    public func add(_ record: TranscriptRecord) -> Bool {
        records.insert(record, at: 0)
        return save()
    }

    public func delete(_ record: TranscriptRecord) {
        records.removeAll { $0.id == record.id }
        save()
    }

    public func filtered(query: String, source: TranscriptSource?) -> [TranscriptRecord] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return records.filter { record in
            if let source, record.source != source {
                return false
            }
            if trimmed.isEmpty {
                return true
            }
            return record.title.lowercased().contains(trimmed)
                || record.plainText.lowercased().contains(trimmed)
                || record.languageCode.lowercased().contains(trimmed)
                || (record.sourceAppName?.lowercased().contains(trimmed) ?? false)
        }
    }

    @discardableResult
    private func save() -> Bool {
        guard !unreadableFileInPlace else {
            lastError = "New transcripts are not being saved because the unreadable history file could not be moved."
            return false
        }
        do {
            let dir = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(records)
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            lastError = "History could not be saved. \(error.localizedDescription)"
            return false
        }
    }
}
