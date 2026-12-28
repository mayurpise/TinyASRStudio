import AppKit
import Foundation
import UniformTypeIdentifiers

/// Presents `NSSavePanel` to export transcripts as TXT, Markdown, SRT, VTT, or JSON.
@MainActor
enum ExportPanelHelper {
    static func export(record: TranscriptRecord, format: ExportFormat) {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        let baseName = (record.title as NSString).deletingPathExtension
            .replacingOccurrences(of: "/", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        panel.nameFieldStringValue = "\(baseName.isEmpty ? "transcript" : baseName).\(format.fileExtension)"
        if let utType = UTType(filenameExtension: format.fileExtension) {
            panel.allowedContentTypes = [utType]
        }

        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let data: Data
            switch format {
            case .txt:
                data = Data(TranscriptExporter.exportTXT(record).utf8)
            case .markdown:
                data = Data(TranscriptExporter.exportMarkdown(record).utf8)
            case .srt:
                data = Data(TranscriptExporter.exportSRT(record.words).utf8)
            case .vtt:
                data = Data(TranscriptExporter.exportVTT(record.words).utf8)
            case .json:
                data = try TranscriptExporter.exportJSON(record)
            }
            try data.write(to: url, options: .atomic)
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }
}
