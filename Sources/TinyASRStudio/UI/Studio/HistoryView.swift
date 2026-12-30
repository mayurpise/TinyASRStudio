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
                VStack(spacing: Theme.xs) {
                    SearchField(prompt: "Search transcripts…", text: $searchQuery)

                    Picker("Source", selection: $selectedSource) {
                        Text("All").tag(TranscriptSource?.none)
                        ForEach(TranscriptSource.allCases) { source in
                            Text(source.displayName).tag(TranscriptSource?.some(source))
                        }
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.small)

                    if let err = appState.historyStore.lastError {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.critical)
                            Text(err).font(Theme.caption)
                            Spacer()
                            Button("Dismiss") { appState.historyStore.lastError = nil }
                                .buttonStyle(.secondaryPill)
                        }
                    }
                }
                .padding(Theme.sm)

                Divider()

                if filteredRecords.isEmpty {
                    VStack(spacing: Theme.xs) {
                        Image(systemName: "clock")
                            .font(Theme.displayMedium)
                        Text(appState.historyStore.records.isEmpty ? "No transcripts yet" : "No matches found")
                            .font(Theme.caption)
                    }
                    .foregroundStyle(Theme.inkMuted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(filteredRecords, selection: $selectedRecordID) { record in
                        VStack(alignment: .leading, spacing: Theme.xxs) {
                            HStack {
                                Image(systemName: record.source.systemImage)
                                    .font(Theme.finePrint)
                                    .listRowForeground()
                                Text(record.title)
                                    .font(Theme.captionStrong)
                                    .lineLimit(1)
                            }
                            Text(record.plainText)
                                .font(Theme.finePrint)
                                .listRowForeground()
                                .lineLimit(2)
                            HStack {
                                Text(LanguageDisplayInfo.englishName(for: record.languageCode))
                                Text("·")
                                Text(record.createdAt, style: .relative)
                                Spacer()
                                Text(TranscriptExporter.formatDuration(record.durationSeconds))
                            }
                            .font(Theme.finePrint)
                            .listRowForeground()
                        }
                        .padding(.vertical, Theme.xxs)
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
            ScrollView {
                Text(record.plainText)
                    .font(Theme.body)
                    .lineSpacing(Theme.bodyLineSpacing)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Theme.lg)
            }
            .background(Theme.canvas)
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: Theme.xxs) {
                        Text(record.title)
                            .font(Theme.tagline)
                        HStack(spacing: Theme.xs) {
                            Label(record.source.displayName, systemImage: record.source.systemImage)
                            Label(LanguageDisplayInfo.englishName(for: record.languageCode), systemImage: "globe")
                            Text("\(record.wordCount) words")
                            Text(TranscriptExporter.formatDuration(record.durationSeconds))
                            if let app = record.sourceAppName {
                                Text("in \(app)")
                            }
                        }
                        .font(Theme.finePrint)
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(role: .destructive) {
                        appState.historyStore.delete(record)
                        selectedRecordID = nil
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(Theme.critical)
                    }
                    .buttonStyle(.quiet)
                    .help("Delete transcript")
                }
                .floatingBar()
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack {
                    Spacer()
                    Button {
                        TextInjectionService.copyToClipboard(record.plainText)
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(.secondaryPill)
                    Menu {
                        ForEach(ExportFormat.allCases) { format in
                            Button(format.label) {
                                ExportPanelHelper.export(record: record, format: format)
                            }
                        }
                    } label: {
                        Label("Export", systemImage: "square.and.arrow.up")
                    }
                    .menuStyle(.button)
                    .buttonStyle(.secondaryPill)
                    .fixedSize()
                }
                .floatingBar()
            }
            .studioText()
        } else {
            ContentUnavailableView(
                "Select a Transcript",
                systemImage: "doc.text",
                description: Text("Your dictations, live studio recordings, and transcribed files are saved privately on this Mac.")
            )
        }
    }
}
