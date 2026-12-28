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
        transcriptArea
            .safeAreaInset(edge: .top, spacing: 0) { topBar }
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomFooter }
            .studioText()
    }

    private var topBar: some View {
        VStack(spacing: Theme.sm) {
            topControlBar

            if let banner = appState.statusBanner {
                HStack(spacing: Theme.xs) {
                    Image(systemName: "info.circle.fill")
                    Text(banner)
                        .font(Theme.caption)
                    Spacer()
                    Button("Dismiss") {
                        appState.statusBanner = nil
                    }
                    .buttonStyle(.secondaryPill)
                }
            }

            if !appState.lidPredictions.isEmpty {
                tinyLIDConfidenceBar
            }
        }
        .floatingBar()
    }

    private var topControlBar: some View {
        HStack(spacing: Theme.sm) {
            Button {
                appState.toggleStudioRecording()
            } label: {
                HStack(spacing: Theme.xs) {
                    Image(systemName: isStudioRecording ? "stop.fill" : "mic.fill")
                    Text(isStudioRecording ? "Stop Recording" : "Start Live Studio")
                }
            }
            .buttonStyle(PillButtonStyle(fill: isStudioRecording ? Theme.criticalFill : Theme.actionFill))
            .disabled(appState.activeCaptureMode == .globalDictation)

            MiniWaveformView(
                level: isStudioRecording ? appState.audioLevel : 0,
                barCount: 16,
                tint: isStudioRecording ? Theme.critical : Theme.primary
            )
            .frame(width: 96, height: 28)

            if isStudioRecording {
                Text(TranscriptExporter.formatDuration(appState.sessionElapsedSeconds))
                    .font(Theme.caption.monospacedDigit())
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
            .buttonStyle(.secondaryPill)
            .disabled(appState.activeCaptureMode != nil || (appState.committedWords.isEmpty && appState.openWords.isEmpty))
        }
    }

    private var tinyLIDConfidenceBar: some View {
        HStack(spacing: Theme.xs) {
            Label(
                String(format: "TinyLID (%.1fs speech):", appState.lidSpeechSeconds),
                systemImage: "waveform.and.magnifyingglass"
            )
            .font(Theme.finePrint)
            .foregroundStyle(.secondary)

            ForEach(appState.lidPredictions.prefix(5)) { pred in
                HStack(spacing: Theme.xxs) {
                    Text(pred.code)
                        .fontWeight(.semibold)
                    Text("\(Int((pred.probability * 100).rounded()))%")
                        .monospacedDigit()
                }
                .chip(selected: pred.code == ModelCatalog.baseLanguage(of: appState.activeLanguageCode))
            }
            Spacer()
        }
    }

    private var transcriptArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.sm) {
                    let joined = appState.liveDisplayText
                    if joined.committedText.isEmpty && joined.openText.isEmpty && joined.tailText.isEmpty {
                        VStack(spacing: Theme.sm) {
                            Image(systemName: "waveform.circle")
                                .font(Theme.displayLarge)
                                .foregroundStyle(.secondary)
                            Text("Ready to transcribe locally")
                                .font(Theme.tagline)
                            Text("Click **Start Live Studio**, or press **\(appState.settings.hotkeyPreset.displayLabel)** from any app for instant dictation.\nAll speech recognition runs on-device with TinyASR (~46 MB RAM).")
                                .font(Theme.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 440)
                        }
                        .frame(maxWidth: .infinity, minHeight: 340)
                    } else {
                        (Text(joined.committedText)
                            .foregroundColor(Theme.ink)
                         + Text(joined.openText)
                            .foregroundColor(Theme.ink)
                            .underline(true, color: Theme.primary)
                         + Text(joined.tailText)
                            .foregroundColor(Theme.inkMuted))
                            .font(Theme.body)
                            .lineSpacing(Theme.bodyLineSpacing)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Color.clear.frame(height: 1).id("live-bottom")
                }
                .padding(Theme.lg)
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
        .background(Theme.canvas)
    }

    private var bottomFooter: some View {
        let words = appState.committedWords + appState.openWords
        let text = WordJoiner.join(words).trimmingCharacters(in: .whitespacesAndNewlines)

        return HStack(spacing: Theme.sm) {
            if !appState.activeLanguageCode.isEmpty {
                Label(LanguageDisplayInfo.englishName(for: appState.activeLanguageCode), systemImage: "globe")
                    .font(Theme.finePrint)
                    .foregroundStyle(.secondary)
            }
            Text("\(words.filter { !$0.isLineBreak }.count) words")
                .font(Theme.finePrint)
                .foregroundStyle(.secondary)

            if copiedBanner {
                Label("Copied!", systemImage: "checkmark")
                    .font(Theme.finePrint)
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
            .buttonStyle(.secondaryPill)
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
            .menuStyle(.button)
            .buttonStyle(.secondaryPill)
            .fixedSize()
            .disabled(text.isEmpty)
        }
        .floatingBar()
    }
}
