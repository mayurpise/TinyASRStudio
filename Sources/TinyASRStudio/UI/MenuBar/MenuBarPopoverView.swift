import AppKit
import SwiftUI

/// Menu bar dropdown popover offering instant push-to-talk controls, quick language
/// selection, recent dictations, and a button to launch the full Studio window.
struct MenuBarPopoverView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.sm) {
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
        .padding(Theme.md)
        .frame(width: 340)
        .studioText()
        .tint(Theme.primary)
    }

    private var headerSection: some View {
        HStack {
            HStack(spacing: Theme.xs) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 8, height: 8)
                Text(statusTitle)
                    .font(Theme.captionStrong)
                    .lineLimit(2)
            }
            Spacer()
            Text("\(appState.loadedPackIDs.count) loaded")
                .chip()
        }
    }

    private var isDictating: Bool {
        appState.activeCaptureMode == .globalDictation
    }

    private var dictateButton: some View {
        Button {
            appState.toggleDictation()
        } label: {
            HStack {
                Image(systemName: isDictating ? "stop.circle.fill" : "mic.fill")
                Text(isDictating ? "Stop & Paste" : "Start Dictation")
                Spacer()
                Text(appState.settings.hotkeyPreset.displayLabel)
                    .font(Theme.finePrint)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PillButtonStyle(
            fill: isDictating ? Theme.criticalFill : Theme.actionFill,
            compact: false
        ))
        .disabled(appState.activeCaptureMode == .studioLive)
    }

    private var languagePicker: some View {
        HStack {
            Label("Language", systemImage: "globe")
                .font(Theme.finePrint)
                .foregroundStyle(.secondary)
            Spacer()
            Picker("Language", selection: $appState.settings.selectedLanguageMode) {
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
        VStack(alignment: .leading, spacing: Theme.xxs) {
            Text("Recent")
                .font(Theme.captionStrong)

            ForEach(appState.historyStore.records.prefix(5)) { record in
                Button {
                    TextInjectionService.copyToClipboard(record.plainText)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: Theme.xs) {
                        Image(systemName: record.source.systemImage)
                            .font(Theme.finePrint)
                            .foregroundStyle(Theme.inkMuted)
                        VStack(alignment: .leading, spacing: Theme.xxs) {
                            Text(record.plainText)
                                .font(Theme.caption)
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                            Text("\(LanguageDisplayInfo.englishName(for: record.languageCode)) · \(record.createdAt, style: .relative)")
                                .font(Theme.finePrint)
                                .foregroundStyle(Theme.inkMuted)
                        }
                        Spacer()
                        Image(systemName: "doc.on.doc")
                            .font(Theme.finePrint)
                    }
                }
                .buttonStyle(.quiet)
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
            .buttonStyle(.primaryPill)

            Spacer()

            Button("Settings…") {
                openSettings()
                NSApp.activate(ignoringOtherApps: true)
            }
            .buttonStyle(.quiet)
            .font(Theme.caption)

            Button("Quit") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.quiet)
            .font(Theme.caption)
        }
    }

    private var statusColor: Color {
        switch appState.dictationPhase {
        case .listening, .error: return Theme.critical
        case .preparing, .finishing: return Theme.controlBorder
        default: return appState.modelManager.hasAnyPackInstalled ? Theme.primary : Theme.critical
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
