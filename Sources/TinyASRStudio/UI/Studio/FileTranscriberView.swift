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
                RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous)
                    .strokeBorder(Theme.primary, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                    .background(
                        Theme.canvas.opacity(0.9),
                        in: RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous)
                    )
                    .overlay {
                        VStack(spacing: Theme.xs) {
                            Image(systemName: "arrow.down.doc.fill")
                                .font(Theme.displayLarge)
                                .foregroundStyle(Theme.primary)
                            Text("Drop audio or video files to transcribe")
                                .font(Theme.bodyStrong)
                                .foregroundStyle(Theme.ink)
                        }
                    }
                    .padding(Theme.sm)
            }
        }
        .onChange(of: appState.selectedFileID) { _, _ in
            loadPlayerForSelection()
        }
        .onAppear {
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
                    .font(Theme.tagline)
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button {
                    openFiles()
                } label: {
                    Label("Add Files", systemImage: "plus")
                }
                .buttonStyle(.secondaryPill)
            }
            .padding(Theme.sm)

            Divider()

            if appState.fileQueue.isEmpty {
                VStack(spacing: Theme.xs) {
                    Image(systemName: "waveform.badge.plus")
                        .font(Theme.displayMedium)
                    Text("No files yet")
                        .font(Theme.captionStrong)
                    Text("Drop MP3, M4A, WAV, MP4, MOV, or OGG/Opus files here.")
                        .font(Theme.finePrint)
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(Theme.inkMuted)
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
        VStack(alignment: .leading, spacing: Theme.xxs) {
            HStack(spacing: Theme.xs) {
                Image(systemName: item.info.isVideo ? "film" : "music.note")
                    .listRowForeground()
                Text(item.info.fileName)
                    .font(Theme.caption)
                    .lineLimit(1)
                Spacer()
                statusIcon(item.status)
            }

            HStack {
                Text(TranscriptExporter.formatDuration(item.info.durationSeconds))
                    .font(Theme.finePrint.monospacedDigit())
                    .listRowForeground()
                if !item.languageCode.isEmpty {
                    Text(item.languageCode)
                        .chip()
                }
                Spacer()
                if let rtf = item.realtimeFactor, item.status == .completed {
                    Text(String(format: "%.1f× RT", rtf))
                        .font(Theme.finePrint)
                        .listRowForeground()
                } else if item.status == .transcribing {
                    Text("\(Int((item.progress * 100).rounded()))%")
                        .font(Theme.finePrint.monospacedDigit())
                        .listRowForeground()
                }
            }

            if item.status == .transcribing {
                ProgressView(value: item.progress)
                    .progressViewStyle(.linear)
            }
        }
        .padding(.vertical, Theme.xxs)
    }

    @ViewBuilder
    private func statusIcon(_ status: FileTranscriptionItem.Status) -> some View {
        switch status {
        case .queued:
            Image(systemName: "clock").listRowForeground().font(Theme.finePrint)
        case .detectingLanguage, .transcribing:
            ProgressView().controlSize(.mini)
        case .completed:
            Image(systemName: "checkmark.circle.fill").listRowForeground().font(Theme.finePrint)
        case .needsModelPack:
            Image(systemName: "arrow.down.circle.fill").listRowForeground(Theme.critical).font(Theme.finePrint)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill").listRowForeground(Theme.critical).font(Theme.finePrint)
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
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.critical)
                        Text(err).font(Theme.caption)
                        Spacer()
                        Button("Retry") { appState.retryFile(id: item.id) }
                            .buttonStyle(.secondaryPill)
                    }
                    .padding(.horizontal, Theme.md)
                    .padding(.vertical, Theme.sm)
                    .background(Theme.parchment)
                    Divider()
                }

                if let player {
                    playerSection(player: player, isVideo: item.info.isVideo)
                    Divider()
                }

                wordTimelineScroll(item)
                    .safeAreaInset(edge: .bottom, spacing: 0) { fileFooter(item) }
            }
            .background(Theme.canvas)
            .studioText()
        } else {
            VStack(spacing: Theme.sm) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(Theme.displayLarge)
                    .foregroundStyle(.secondary)
                Text("Drop audio or video files to transcribe")
                    .font(Theme.tagline)
                Text("Runs full-context second-pass decoding with automatic paragraphs and clickable word timestamps — often 80–120× faster than real time on Apple Silicon.")
                    .font(Theme.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
                Button("Choose Files…") {
                    openFiles()
                }
                .buttonStyle(PillButtonStyle(compact: false))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.canvas)
            .studioText()
        }
    }

    private func fileHeader(_ item: FileTranscriptionItem) -> some View {
        HStack(spacing: Theme.sm) {
            VStack(alignment: .leading, spacing: Theme.xxs) {
                Text(item.info.fileName)
                    .font(Theme.tagline)
                    .lineLimit(1)
                HStack(spacing: Theme.xs) {
                    Text(TranscriptExporter.formatDuration(item.info.durationSeconds))
                        .font(Theme.finePrint)
                        .foregroundStyle(.secondary)
                    if !item.languageCode.isEmpty {
                        Label(LanguageDisplayInfo.englishName(for: item.languageCode), systemImage: "globe")
                            .font(Theme.finePrint)
                            .foregroundStyle(.secondary)
                    }
                    if let rtf = item.realtimeFactor {
                        Text(String(format: "%.1f× faster than real time", rtf))
                            .font(Theme.finePrint)
                            .foregroundStyle(.secondary)
                    } else if item.status == .detectingLanguage {
                        Text("Detecting language with TinyLID…")
                            .font(Theme.finePrint)
                            .foregroundStyle(.secondary)
                    } else if item.status == .transcribing {
                        Text("Transcribing \(Int((item.progress * 100).rounded()))%…")
                            .font(Theme.finePrint)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            SearchField(prompt: "Search transcript", text: $searchQuery)
                .frame(width: 200)
        }
        .padding(.horizontal, Theme.md)
        .padding(.vertical, Theme.sm)
    }

    private func missingModelBanner(item: FileTranscriptionItem, pack: LanguagePack) -> some View {
        HStack(spacing: Theme.sm) {
            Image(systemName: "arrow.down.circle.fill")
                .font(Theme.tagline)
                .foregroundStyle(Theme.critical)
            VStack(alignment: .leading, spacing: Theme.xxs) {
                Text("TinyLID detected \(LanguageDisplayInfo.englishName(for: item.languageCode))")
                    .font(Theme.captionStrong)
                Text("Download \"\(pack.displayName)\" (\(String(format: "%.1f", pack.sizeMB)) MB) to transcribe this file offline.")
                    .font(Theme.finePrint)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Download & Transcribe") {
                appState.downloadMissingPackAndRetry(itemID: item.id, pack: pack)
            }
            .buttonStyle(.primaryPill)
        }
        .padding(.horizontal, Theme.md)
        .padding(.vertical, Theme.sm)
        .background(Theme.parchment)
    }

    private func playerSection(player: AVPlayer, isVideo: Bool) -> some View {
        VStack(spacing: 0) {
            if isVideo {
                VideoPlayer(player: player)
                    .frame(height: 190)
            } else {
                HStack(spacing: Theme.sm) {
                    Button {
                        if player.rate == 0 {
                            player.play()
                        } else {
                            player.pause()
                        }
                    } label: {
                        Image(systemName: player.rate == 0 ? "play.circle.fill" : "pause.circle.fill")
                            .font(Theme.tagline)
                    }
                    .buttonStyle(.quiet)
                    .accessibilityLabel(player.rate == 0 ? "Play" : "Pause")

                    Text(TranscriptExporter.formatTimestampShort(currentPlaybackTime))
                        .font(Theme.finePrint.monospacedDigit())
                        .foregroundStyle(.secondary)

                    Text("Click any word below to jump playback")
                        .font(Theme.finePrint)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, Theme.md)
                .padding(.vertical, Theme.xs)
                .background(Theme.parchment)
            }
        }
    }

    private func wordTimelineScroll(_ item: FileTranscriptionItem) -> some View {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let paragraphs = WordJoiner.paragraphs(from: item.words)

        return ScrollView {
            VStack(alignment: .leading, spacing: Theme.md) {
                if item.words.isEmpty {
                    Text(item.status == .transcribing ? "Decoding speech…" : "Transcript words will appear here.")
                        .font(Theme.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 160)
                } else {
                    ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, group in
                        let startTime = group.first?.start ?? 0
                        VStack(alignment: .leading, spacing: Theme.xxs) {
                            Button {
                                seek(to: startTime)
                            } label: {
                                Text(TranscriptExporter.formatTimestampShort(startTime))
                                    .font(Theme.finePrint.monospacedDigit())
                            }
                            .buttonStyle(.quiet)
                            // Aligns the label, not its hover fill, with the paragraph below.
                            .padding(.leading, -Theme.xs)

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
            .padding(Theme.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.canvas)
    }

    private func fileFooter(_ item: FileTranscriptionItem) -> some View {
        HStack(spacing: Theme.sm) {
            Text("\(item.words.filter { !$0.isLineBreak }.count) words")
                .font(Theme.finePrint)
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                TextInjectionService.copyToClipboard(item.plainText)
            } label: {
                Label("Copy Text", systemImage: "doc.on.doc")
            }
            .buttonStyle(.secondaryPill)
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
            .menuStyle(.button)
            .buttonStyle(.secondaryPill)
            .fixedSize()
            .disabled(item.words.isEmpty)
        }
        .floatingBar()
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
            .font(Theme.body)
            .lineSpacing(Theme.bodyLineSpacing)
            // Every word is a link; keep them ink-colored even where link runs take the tint.
            .tint(Theme.ink)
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
                token.backgroundColor = Theme.primary.opacity(0.25)
                token.foregroundColor = Theme.ink
            } else if isMatch {
                token.backgroundColor = Theme.hairline
                token.foregroundColor = Theme.ink
            } else {
                token.foregroundColor = Theme.ink
            }
            token.link = URL(string: String(format: "tinyasr-seek://%.3f", word.start))
            result.append(token)
        }
        return result
    }
}
