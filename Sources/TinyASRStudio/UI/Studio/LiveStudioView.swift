import SwiftUI

/// Live microphone transcription studio with waveform meter, TinyLID confidence breakdown,
/// streaming open/tail text rendering, and quick export actions.
struct LiveStudioView: View {
    @EnvironmentObject private var appState: AppState
    @State private var copiedBanner = false

    private var isStudioRecording: Bool {
        appState.activeCaptureMode == .studioLive
    }

    var body: some View {
        VStack(spacing: 0) {
            topControlBar
            Divider()

            if let banner = appState.statusBanner {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(Color.accentColor)
                    Text(banner)
                        .font(.caption)
                    Spacer()
                    Button("Dismiss") {
                        appState.statusBanner = nil
                    }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(Color.accentColor.opacity(0.08))
                Divider()
            }

            if !appState.lidPredictions.isEmpty {
                tinyLIDConfidenceBar
                Divider()
            }

            transcriptArea
            Divider()
            bottomFooter
        }
    }

    private var topControlBar: some View {
        HStack(spacing: 14) {
            Button {
                appState.toggleStudioRecording()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: isStudioRecording ? "stop.fill" : "mic.fill")
                    Text(isStudioRecording ? "Stop Recording" : "Start Live Studio")
                        .fontWeight(.semibold)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
            }
            .buttonStyle(.borderedProminent)
            .tint(isStudioRecording ? .red : .accentColor)
            .disabled(appState.activeCaptureMode == .globalDictation)

            MiniWaveformView(
                level: isStudioRecording ? appState.audioLevel : 0,
                barCount: 16,
                tint: isStudioRecording ? .red : .accentColor
            )
            .frame(width: 96, height: 28)

            if isStudioRecording {
                Text(TranscriptExporter.formatDuration(appState.sessionElapsedSeconds))
                    .font(.system(.subheadline, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Picker("Language", selection: $appState.settings.selectedLanguageMode) {
                Text("Auto-Detect (TinyLID)").tag("auto")
                Divider()
                ForEach(appState.modelManager.installedLanguageCodes(), id: \.self) { code in
                    Text(LanguageDisplayInfo.label(for: code)).tag(code)
                }
            }
            .frame(maxWidth: 230)
            .disabled(appState.activeCaptureMode != nil)
            .onChange(of: appState.settings.selectedLanguageMode) { _, newValue in
                if newValue != "auto" {
                    appState.settings.setPreferredVariant(newValue)
                }
            }

            Button("Clear") {
                appState.clearLiveTranscript()
            }
            .disabled(appState.activeCaptureMode != nil || (appState.committedWords.isEmpty && appState.openWords.isEmpty))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var tinyLIDConfidenceBar: some View {
        HStack(spacing: 10) {
            Label(
                String(format: "TinyLID (%.1fs speech):", appState.lidSpeechSeconds),
                systemImage: "waveform.and.magnifyingglass"
            )
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)

            ForEach(appState.lidPredictions.prefix(5)) { pred in
                HStack(spacing: 4) {
                    Text(pred.code)
                        .font(.caption.monospaced().weight(.semibold))
                    Text("\(Int((pred.probability * 100).rounded()))%")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    pred.code == ModelCatalog.baseLanguage(of: appState.activeLanguageCode)
                        ? Color.accentColor.opacity(0.16)
                        : Color.secondary.opacity(0.1),
                    in: Capsule()
                )
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var transcriptArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    let joined = appState.liveDisplayText
                    if joined.committedText.isEmpty && joined.openText.isEmpty && joined.tailText.isEmpty {
                        VStack(spacing: 14) {
                            Image(systemName: "waveform.circle")
                                .font(.system(size: 52))
                                .foregroundStyle(.tertiary)
                            Text("Ready to transcribe locally")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text("Click **Start Live Studio**, or press **\(appState.settings.hotkeyPreset.displayLabel)** from any app for instant dictation.\nAll speech recognition runs on-device with TinyASR (~46 MB RAM).")
                                .font(.subheadline)
                                .foregroundStyle(.tertiary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 440)
                        }
                        .frame(maxWidth: .infinity, minHeight: 340)
                    } else {
                        (Text(joined.committedText)
                            .foregroundColor(.primary)
                         + Text(joined.openText)
                            .foregroundColor(.primary)
                            .underline(true, color: .accentColor.opacity(0.45))
                         + Text(joined.tailText)
                            .foregroundColor(.secondary))
                            .font(.system(size: 16, weight: .regular))
                            .lineSpacing(6)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Color.clear.frame(height: 1).id("live-bottom")
                }
                .padding(24)
            }
            .onChange(of: appState.openWords.count) { _, _ in
                withAnimation(.easeOut(duration: 0.15)) {
                    proxy.scrollTo("live-bottom", anchor: .bottom)
                }
            }
            .onChange(of: appState.committedWords.count) { _, _ in
                withAnimation(.easeOut(duration: 0.15)) {
                    proxy.scrollTo("live-bottom", anchor: .bottom)
                }
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    private var bottomFooter: some View {
        let words = appState.committedWords + appState.openWords
        let text = WordJoiner.join(words).trimmingCharacters(in: .whitespacesAndNewlines)

        return HStack(spacing: 12) {
            if !appState.activeLanguageCode.isEmpty {
                Label(LanguageDisplayInfo.englishName(for: appState.activeLanguageCode), systemImage: "globe")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("\(words.filter { !$0.isLineBreak }.count) words")
                .font(.caption)
                .foregroundStyle(.secondary)

            if copiedBanner {
                Text("Copied!")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.green)
            }

            Spacer()

            Button {
                TextInjectionService.copyToClipboard(text)
                copiedBanner = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    copiedBanner = false
                }
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }
            .disabled(text.isEmpty)

            Menu {
                ForEach(ExportFormat.allCases) { format in
                    Button(format.label) {
                        let record = TranscriptRecord(
                            title: "Live Studio Transcript",
                            source: .liveStudio,
                            languageCode: appState.activeLanguageCode,
                            durationSeconds: appState.sessionElapsedSeconds,
                            words: words,
                            plainText: text
                        )
                        ExportPanelHelper.export(record: record, format: format)
                    }
                }
            } label: {
                Label("Export", systemImage: "square.and.arrow.up")
            }
            .disabled(text.isEmpty)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
