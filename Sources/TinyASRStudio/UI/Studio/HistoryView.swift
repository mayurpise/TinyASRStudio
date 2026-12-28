import SwiftUI

/// Searchable master-detail history of dictations, live studio sessions, and file transcriptions.
struct HistoryView: View {
    @EnvironmentObject private var appState: AppState
    @State private var searchQuery = ""
    @State private var selectedSource: TranscriptSource?
    @State private var selectedRecordID: UUID?

    private var filteredRecords: [TranscriptRecord] {
        appState.historyStore.filtered(query: searchQuery, source: selectedSource)
    }

    private var selectedRecord: TranscriptRecord? {
        guard let id = selectedRecordID else { return filteredRecords.first }
        return filteredRecords.first { $0.id == id } ?? filteredRecords.first
    }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    TextField("Search transcripts…", text: $searchQuery)
                        .textFieldStyle(.roundedBorder)

                    Picker("Source", selection: $selectedSource) {
                        Text("All").tag(TranscriptSource?.none)
                        ForEach(TranscriptSource.allCases) { source in
                            Text(source.displayName).tag(TranscriptSource?.some(source))
                        }
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                }
                .padding(12)

                Divider()

                if filteredRecords.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "clock")
                            .font(.system(size: 32))
                            .foregroundStyle(.tertiary)
                        Text(appState.historyStore.records.isEmpty ? "No transcripts yet" : "No matches found")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(filteredRecords, selection: $selectedRecordID) { record in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Image(systemName: record.source.systemImage)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(record.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .lineLimit(1)
                            }
                            Text(record.plainText)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                            HStack {
                                Text(LanguageDisplayInfo.englishName(for: record.languageCode))
                                Text("·")
                                Text(record.createdAt, style: .relative)
                                Spacer()
                                Text(TranscriptExporter.formatDuration(record.durationSeconds))
                            }
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 3)
                        .tag(record.id)
                    }
                    .listStyle(.inset)
                }
            }
            .frame(minWidth: 260, idealWidth: 300, maxWidth: 380)

            detailView
                .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var detailView: some View {
        if let record = selectedRecord {
            VStack(spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(record.title)
                            .font(.title3.weight(.semibold))
                        HStack(spacing: 10) {
                            Label(record.source.displayName, systemImage: record.source.systemImage)
                            Label(LanguageDisplayInfo.englishName(for: record.languageCode), systemImage: "globe")
                            Text("\(record.wordCount) words")
                            Text(TranscriptExporter.formatDuration(record.durationSeconds))
                            if let app = record.sourceAppName {
                                Text("in \(app)")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(role: .destructive) {
                        appState.historyStore.delete(record)
                        selectedRecordID = nil
                    } label: {
                        Image(systemName: "trash")
                    }
                    .help("Delete transcript")
                }
                .padding(18)

                Divider()

                ScrollView {
                    Text(record.plainText)
                        .font(.system(size: 15))
                        .lineSpacing(6)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(22)
                }
                .background(Color(nsColor: .textBackgroundColor))

                Divider()

                HStack {
                    Spacer()
                    Button {
                        TextInjectionService.copyToClipboard(record.plainText)
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                    }
                    Menu {
                        ForEach(ExportFormat.allCases) { format in
                            Button(format.label) {
                                ExportPanelHelper.export(record: record, format: format)
                            }
                        }
                    } label: {
                        Label("Export", systemImage: "square.and.arrow.up")
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
            }
        } else {
            ContentUnavailableView(
                "Select a Transcript",
                systemImage: "doc.text",
                description: Text("Your dictations, live studio recordings, and transcribed files are saved privately on this Mac.")
            )
        }
    }
}
