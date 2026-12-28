import Foundation

/// Atomic JSON-backed persistence store for saved transcripts.
@MainActor
public final class HistoryStore: ObservableObject {
    @Published public private(set) var records: [TranscriptRecord] = []

    public let fileURL: URL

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
        }
    }

    public func add(_ record: TranscriptRecord) {
        records.insert(record, at: 0)
        save()
    }

    public func delete(_ record: TranscriptRecord) {
        records.removeAll { $0.id == record.id }
        save()
    }

    public func delete(id: UUID) {
        records.removeAll { $0.id == id }
        save()
    }

    public func clearAll() {
        records.removeAll()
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

    private func save() {
        do {
            let dir = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(records)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // Keep in-memory records intact if writing fails temporarily.
        }
    }
}
