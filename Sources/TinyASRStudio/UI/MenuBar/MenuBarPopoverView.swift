import AppKit
import SwiftUI

/// Menu bar dropdown popover offering instant push-to-talk controls, quick language
/// selection, recent dictations, and a button to launch the full Studio window.
struct MenuBarPopoverView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection
            dictateButton
            Divider()
            languagePicker
            if !appState.historyStore.records.isEmpty {
                Divider()
                recentSection
            }
            Divider()
            footerActions
        }
        .padding(14)
        .frame(width: 320)
    }

    private var headerSection: some View {
        HStack {
            HStack(spacing: 8) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 8, height: 8)
                Text(statusTitle)
                    .font(.system(size: 13, weight: .semibold))
            }
            Spacer()
            Text("\(appState.loadedPackIDs.count) loaded")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.secondary.opacity(0.12), in: Capsule())
        }
    }

    private var dictateButton: some View {
        Button {
            appState.toggleDictation()
        } label: {
            HStack {
                Image(systemName: appState.isRecording ? "stop.circle.fill" : "mic.fill")
                    .font(.system(size: 15, weight: .semibold))
                Text(appState.isRecording ? "Stop & Paste" : "Start Dictation")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Text(appState.settings.hotkeyPreset.displayLabel)
                    .font(.system(size: 11, design: .monospaced))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 5))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(appState.isRecording ? Color.red : Color.accentColor, in: RoundedRectangle(cornerRadius: 10))
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }

    private var languagePicker: some View {
        HStack {
            Label("Language", systemImage: "globe")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Picker("", selection: $appState.settings.selectedLanguageMode) {
                Text("Auto-Detect (TinyLID)").tag("auto")
                ForEach(appState.modelManager.installedLanguageCodes(), id: \.self) { code in
                    Text(LanguageDisplayInfo.englishName(for: code)).tag(code)
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(maxWidth: 185)
        }
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Recent")
                .font(.caption)
                .foregroundStyle(.secondary)

            ForEach(appState.historyStore.records.prefix(5)) { record in
                Button {
                    TextInjectionService.copyToClipboard(record.plainText)
                } label: {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: record.source.systemImage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(record.plainText)
                                .font(.system(size: 12))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text("\(LanguageDisplayInfo.englishName(for: record.languageCode)) · \(record.createdAt, style: .relative)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "doc.on.doc")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, 6)
                    .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .help("Copy transcript to clipboard")
            }
        }
    }

    private var footerActions: some View {
        HStack {
            Button("Open Studio") {
                openWindow(id: "studio")
                NSApp.activate(ignoringOtherApps: true)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

            Spacer()

            Button("Settings…") {
                openSettings()
                NSApp.activate(ignoringOtherApps: true)
            }
            .buttonStyle(.plain)
            .font(.caption)

            Button("Quit") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var statusColor: Color {
        switch appState.dictationPhase {
        case .listening: return .red
        case .preparing, .finishing: return .orange
        case .error: return .yellow
        default: return appState.modelManager.hasAnyPackInstalled ? .green : .secondary
        }
    }

    private var statusTitle: String {
        switch appState.dictationPhase {
        case .listening: return "Listening…"
        case .preparing: return "Preparing…"
        case .finishing: return "Finalizing…"
        case .completed(let msg): return msg
        case .error: return "Attention Needed"
        case .idle: return appState.modelManager.hasAnyPackInstalled ? "Ready (Offline)" : "Setup Required"
        }
    }
}
