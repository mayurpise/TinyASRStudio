import AppKit
import AVKit
import CoreMedia
import SwiftUI
import UniformTypeIdentifiers

/// Drag-and-drop audio/video file transcriber with batch queue, synced AVPlayer playback,
/// clickable word-level timestamps, realtime factor readout, and multi-format export.
struct FileTranscriberView: View {
    @EnvironmentObject private var appState: AppState
    @State private var isDropTargeted = false
    @State private var searchQuery = ""
    @State private var player: AVPlayer?
    @State private var currentPlaybackTime: Double = 0
    @State private var timeObserver: Any?
    @State private var observedPlayer: AVPlayer?

    private var selectedItem: FileTranscriptionItem? {
        if let id = appState.selectedFileID {
            return appState.fileQueue.first { $0.id == id }
        }
        return appState.fileQueue.first
    }

    var body: some View {
        HSplitView {
            queuePane
                .frame(minWidth: 250, idealWidth: 290, maxWidth: 360)

            detailPane
                .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8, 6]))
                    .background(Color.accentColor.opacity(0.08))
                    .overlay {
                        VStack(spacing: 8) {
                            Image(systemName: "arrow.down.doc.fill")
                                .font(.system(size: 40))
                                .foregroundStyle(Color.accentColor)
                            Text("Drop audio or video files to transcribe")
                                .font(.headline)
                        }
                    }
                    .padding(12)
            }
        }
        .onChange(of: appState.selectedFileID) { _, _ in
            loadPlayerForSelection()
        }
        .onDisappear {
            tearDownPlayer()
        }
    }

    private var queuePane: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Queue")
                    .font(.headline)
                Spacer()
                Button {
                    openFiles()
                } label: {
                    Label("Add Files", systemImage: "plus")
                }
                .controlSize(.small)
            }
            .padding(12)

            Divider()

            if appState.fileQueue.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "waveform.badge.plus")
                        .font(.system(size: 32))
                        .foregroundStyle(.tertiary)
                    Text("No files yet")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text("Drop MP3, M4A, WAV, MP4, MOV, or OGG/Opus files here.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(appState.fileQueue, selection: $appState.selectedFileID) { item in
                    queueRow(item)
                        .tag(item.id)
                        .contextMenu {
                            Button("Retry") { appState.retryFile(id: item.id) }
                            Button("Remove", role: .destructive) { appState.removeFile(id: item.id) }
                        }
                }
                .listStyle(.inset)
            }
        }
    }

    private func queueRow(_ item: FileTranscriptionItem) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: item.info.isVideo ? "film" : "music.note")
                    .foregroundStyle(.secondary)
                Text(item.info.fileName)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                Spacer()
                statusIcon(item.status)
            }

            HStack {
                Text(TranscriptExporter.formatDuration(item.info.durationSeconds))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                if !item.languageCode.isEmpty {
                    Text(item.languageCode)
                        .font(.caption2.monospaced())
                        .padding(.horizontal, 4)
                        .background(Color.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 3))
                }
                Spacer()
                if let rtf = item.realtimeFactor, item.status == .completed {
                    Text(String(format: "%.1f× RT", rtf))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.green)
                } else if item.status == .transcribing {
                    Text("\(Int((item.progress * 100).rounded()))%")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            if item.status == .transcribing {
                ProgressView(value: item.progress)
                    .progressViewStyle(.linear)
            }
        }
        .padding(.vertical, 3)
    }

    @ViewBuilder
    private func statusIcon(_ status: FileTranscriptionItem.Status) -> some View {
        switch status {
        case .queued:
            Image(systemName: "clock").foregroundStyle(.secondary).font(.caption)
        case .detectingLanguage, .transcribing:
            ProgressView().controlSize(.mini)
        case .completed:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.caption)
        case .needsModelPack:
            Image(systemName: "arrow.down.circle.fill").foregroundStyle(.orange).font(.caption)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red).font(.caption)
        }
    }

    @ViewBuilder
    private var detailPane: some View {
        if let item = selectedItem {
            VStack(spacing: 0) {
                fileHeader(item)
                Divider()

                if item.status == .needsModelPack, let missing = item.missingPack {
                    missingModelBanner(item: item, pack: missing)
                    Divider()
                } else if item.status == .failed, let err = item.errorMessage {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                        Text(err).font(.caption)
                        Spacer()
                        Button("Retry") { appState.retryFile(id: item.id) }
                            .controlSize(.small)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Color.red.opacity(0.08))
                    Divider()
                }

                if let player {
                    playerSection(player: player, isVideo: item.info.isVideo)
                    Divider()
                }

                wordTimelineScroll(item)
                Divider()
                fileFooter(item)
            }
        } else {
            VStack(spacing: 16) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 52))
                    .foregroundStyle(.tertiary)
                Text("Drop audio or video files to transcribe")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text("Runs full-context second-pass decoding with automatic paragraphs and clickable word timestamps — often 80–120× faster than real time on Apple Silicon.")
                    .font(.subheadline)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
                Button("Choose Files…") {
                    openFiles()
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func fileHeader(_ item: FileTranscriptionItem) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.info.fileName)
                    .font(.headline)
                    .lineLimit(1)
                HStack(spacing: 10) {
                    Text(TranscriptExporter.formatDuration(item.info.durationSeconds))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if !item.languageCode.isEmpty {
                        Label(LanguageDisplayInfo.englishName(for: item.languageCode), systemImage: "globe")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let rtf = item.realtimeFactor {
                        Text(String(format: "%.1f× faster than real time", rtf))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.green)
                    } else if item.status == .detectingLanguage {
                        Text("Detecting language with TinyLID…")
                            .font(.caption)
                            .foregroundStyle(Color.accentColor)
                    } else if item.status == .transcribing {
                        Text("Transcribing \(Int((item.progress * 100).rounded()))%…")
                            .font(.caption)
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }

            Spacer()

            TextField("Search transcript", text: $searchQuery)
                .textFieldStyle(.roundedBorder)
                .frame(width: 180)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private func missingModelBanner(item: FileTranscriptionItem, pack: LanguagePack) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.title3)
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("TinyLID detected \(LanguageDisplayInfo.englishName(for: item.languageCode))")
                    .font(.subheadline.weight(.semibold))
                Text("Download \"\(pack.displayName)\" (\(String(format: "%.1f", pack.sizeMB)) MB) to transcribe this file offline.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Download & Transcribe") {
                appState.downloadMissingPackAndRetry(itemID: item.id, pack: pack)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(Color.orange.opacity(0.1))
    }

    private func playerSection(player: AVPlayer, isVideo: Bool) -> some View {
        VStack(spacing: 0) {
            if isVideo {
                VideoPlayer(player: player)
                    .frame(height: 190)
            } else {
                HStack(spacing: 12) {
                    Button {
                        if player.rate == 0 {
                            player.play()
                        } else {
                            player.pause()
                        }
                    } label: {
                        Image(systemName: player.rate == 0 ? "play.circle.fill" : "pause.circle.fill")
                            .font(.title2)
                    }
                    .buttonStyle(.plain)

                    Text(TranscriptExporter.formatTimestampShort(currentPlaybackTime))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)

                    Text("Click any word below to jump playback")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Spacer()
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(Color(nsColor: .controlBackgroundColor))
            }
        }
    }

    private func wordTimelineScroll(_ item: FileTranscriptionItem) -> some View {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let paragraphs = WordJoiner.paragraphs(from: item.words)

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if item.words.isEmpty {
                    Text(item.status == .transcribing ? "Decoding speech…" : "Transcript words will appear here.")
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, minHeight: 160)
                } else {
                    ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, group in
                        let startTime = group.first?.start ?? 0
                        VStack(alignment: .leading, spacing: 6) {
                            Button {
                                seek(to: startTime)
                            } label: {
                                Text(TranscriptExporter.formatTimestampShort(startTime))
                                    .font(.caption2.monospacedDigit().weight(.semibold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.accentColor.opacity(0.14), in: Capsule())
                                    .foregroundStyle(Color.accentColor)
                            }
                            .buttonStyle(.plain)

                            WrappedClickableWordsView(
                                words: group,
                                currentTime: currentPlaybackTime,
                                searchQuery: query
                            ) { word in
                                seek(to: word.start)
                            }
                        }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    private func fileFooter(_ item: FileTranscriptionItem) -> some View {
        HStack(spacing: 12) {
            Text("\(item.words.filter { !$0.isLineBreak }.count) words")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                TextInjectionService.copyToClipboard(item.plainText)
            } label: {
                Label("Copy Text", systemImage: "doc.on.doc")
            }
            .disabled(item.words.isEmpty)

            Menu {
                ForEach(ExportFormat.allCases) { format in
                    Button(format.label) {
                        ExportPanelHelper.export(record: item.toRecord(), format: format)
                    }
                }
            } label: {
                Label("Export", systemImage: "square.and.arrow.up")
            }
            .disabled(item.words.isEmpty)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }

    private func openFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.audio, .movie]
        if panel.runModal() == .OK {
            appState.enqueueFiles(panel.urls)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var found = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                found = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, _ in
                    if let urlData = data as? Data,
                       let url = URL(dataRepresentation: urlData, relativeTo: nil) {
                        Task { @MainActor in
                            appState.enqueueFiles([url])
                        }
                    } else if let url = data as? URL {
                        Task { @MainActor in
                            appState.enqueueFiles([url])
                        }
                    }
                }
            }
        }
        return found
    }

    private func loadPlayerForSelection() {
        tearDownPlayer()
        guard let item = selectedItem else { return }
        let ext = item.info.url.pathExtension.lowercased()
        guard !["ogg", "opus", "webm", "mkv"].contains(ext) else { return }
        let newPlayer = AVPlayer(url: item.info.url)
        let interval = CMTime(seconds: 0.1, preferredTimescale: 600)
        timeObserver = newPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { time in
            if time.isNumeric {
                currentPlaybackTime = time.seconds
            }
        }
        observedPlayer = newPlayer
        player = newPlayer
    }

    private func tearDownPlayer() {
        if let obs = timeObserver, let p = observedPlayer {
            p.removeTimeObserver(obs)
        }
        timeObserver = nil
        observedPlayer?.pause()
        observedPlayer = nil
        player = nil
        currentPlaybackTime = 0
    }

    private func seek(to seconds: Double) {
        guard let player else { return }
        let target = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
        player.play()
    }
}

/// Flow layout of clickable timestamped words that highlight during AVPlayer playback.
private struct WrappedClickableWordsView: View {
    let words: [TimedWord]
    let currentTime: Double
    let searchQuery: String
    let onTap: (TimedWord) -> Void

    var body: some View {
        let attributed = buildAttributedString()
        Text(attributed)
            .font(.system(size: 14.5))
            .lineSpacing(5)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.openURL, OpenURLAction { url in
                if url.scheme == "tinyasr-seek",
                   let sec = Double(url.host ?? ""),
                   let match = words.min(by: { abs($0.start - sec) < abs($1.start - sec) }) {
                    onTap(match)
                    return .handled
                }
                return .systemAction
            })
    }

    private func buildAttributedString() -> AttributedString {
        var result = AttributedString()
        for (idx, word) in words.enumerated() {
            if idx > 0 && !word.join {
                result.append(AttributedString(" "))
            }
            var token = AttributedString(word.text)
            let isActive = currentTime >= word.start && currentTime <= word.end + 0.05
            let isMatch = !searchQuery.isEmpty && word.text.lowercased().contains(searchQuery)

            if isActive {
                token.backgroundColor = Color.accentColor.opacity(0.28)
                token.foregroundColor = .primary
            } else if isMatch {
                token.backgroundColor = Color.yellow.opacity(0.45)
                token.foregroundColor = .black
            } else {
                token.foregroundColor = .primary
            }
            token.link = URL(string: String(format: "tinyasr-seek://%.3f", word.start))
            result.append(token)
        }
        return result
    }
}
