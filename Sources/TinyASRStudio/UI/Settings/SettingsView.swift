import SwiftUI

/// Native macOS Settings window with General, Recognition, Audio, and About tabs.
struct SettingsView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        TabView {
            GeneralSettingsTab()
                .environmentObject(appState)
                .tabItem { Label("General", systemImage: "gearshape") }

            RecognitionSettingsTab()
                .environmentObject(appState)
                .tabItem { Label("Recognition", systemImage: "waveform") }

            AudioSettingsTab()
                .environmentObject(appState)
                .tabItem { Label("Audio", systemImage: "mic") }

            AboutSettingsTab()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 540, height: 420)
    }
}

private struct GeneralSettingsTab: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        Form {
            Section("Global Dictation Hotkey") {
                Picker("Shortcut", selection: $appState.settings.hotkeyPreset) {
                    ForEach(HotkeyPreset.allCases) { preset in
                        Text(preset.displayLabel).tag(preset)
                    }
                }
                Picker("Behavior", selection: $appState.settings.triggerMode) {
                    ForEach(DictationTriggerMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Toggle("Also allow holding Right Option (⌥) for push-to-talk", isOn: $appState.settings.rightOptionPTT)
            }

            Section("Text Insertion & Feedback") {
                Toggle("Auto-paste into focused app (requires Accessibility)", isOn: $appState.settings.autoPasteEnabled)
                Toggle("Restore previous clipboard after pasting", isOn: $appState.settings.restoreClipboard)
                Toggle("Play subtle start/stop sounds", isOn: $appState.settings.soundFeedback)
                Picker("Floating HUD position", selection: $appState.settings.hudPosition) {
                    ForEach(HUDPosition.allCases) { pos in
                        Text(pos.displayName).tag(pos)
                    }
                }
                Toggle("Show app icon in Dock", isOn: $appState.settings.showDockIcon)
            }
        }
        .formStyle(.grouped)
        .padding(8)
    }
}

private struct RecognitionSettingsTab: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        Form {
            Section("Decoder Quality & Performance") {
                Picker("Second-pass Beam Width", selection: $appState.settings.beamWidth) {
                    Text("1 — Greedy (Fastest)").tag(1)
                    Text("2 — Balanced").tag(2)
                    Text("4 — Default (Recommended)").tag(4)
                    Text("6 — High Accuracy").tag(6)
                }
                Toggle("Automatic paragraphs & line breaks (TinyPar)", isOn: $appState.settings.autoParagraphs)
                Toggle("Low-CPU mode (save battery during live streaming)", isOn: $appState.settings.lowCPUMode)
                Stepper(
                    value: $appState.settings.threadCount,
                    in: 0...8
                ) {
                    if appState.settings.threadCount == 0 {
                        Text("CPU Threads: Auto (\(TinyASREngine.recommendedThreads) perf cores)")
                    } else {
                        Text("CPU Threads: \(appState.settings.threadCount)")
                    }
                }
            }

            Section("Context Biasing (Custom Vocabulary)") {
                Toggle("Boost words from the active app name", isOn: $appState.settings.biasWithActiveApp)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Names, technical jargon, or product terms:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $appState.settings.customVocabulary)
                        .font(.system(.body, design: .monospaced))
                        .frame(height: 84)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                        )
                }
            }
        }
        .formStyle(.grouped)
        .padding(8)
    }
}

private struct AudioSettingsTab: View {
    @EnvironmentObject private var appState: AppState
    @State private var devices: [AudioInputDevice] = []

    var body: some View {
        Form {
            Section("Microphone Input") {
                Picker("Input Device", selection: $appState.settings.selectedAudioDeviceUID) {
                    ForEach(devices) { device in
                        Text(device.name).tag(device.id)
                    }
                }
                Button("Refresh Audio Devices") {
                    devices = AudioCaptureService.availableInputDevices()
                }
                .controlSize(.small)
            }

            Section("Permissions") {
                HStack {
                    Text("Microphone")
                    Spacer()
                    Text(appState.permissions.microphoneGranted ? "Granted" : "Not Granted")
                        .foregroundStyle(appState.permissions.microphoneGranted ? .green : .orange)
                    Button("Open Settings") {
                        appState.permissions.openMicrophoneSettings()
                    }
                    .controlSize(.small)
                }
                HStack {
                    Text("Accessibility (Auto-Paste)")
                    Spacer()
                    Text(appState.permissions.accessibilityTrusted ? "Granted" : "Not Granted")
                        .foregroundStyle(appState.permissions.accessibilityTrusted ? .green : .secondary)
                    Button("Open Settings") {
                        appState.permissions.openAccessibilitySettings()
                    }
                    .controlSize(.small)
                }
            }
        }
        .formStyle(.grouped)
        .padding(8)
        .onAppear {
            devices = AudioCaptureService.availableInputDevices()
            appState.permissions.refresh()
        }
    }
}

private struct AboutSettingsTab: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(Color.accentColor.gradient)

            Text("TinyASR Studio")
                .font(.title2.bold())
            Text("Version 1.0.0 · TinyASR C API v\(TinyASREngine.libraryVersion)")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("Native macOS dictation & transcription studio powered by TelegramMessenger/TinyASR (dkaraush/tinyasr), TinyLID, TinyPar, and Silero VAD.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)

            Text("Licensed under the GNU General Public License v3.0 or later (GPL-3.0-or-later). Silero VAD is MIT licensed. Models trained primarily on YODAS v3 (CC BY 3.0).")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)

            HStack(spacing: 16) {
                Link("TinyASR on GitHub", destination: URL(string: "https://github.com/dkaraush/tinyasr")!)
                Link("Models on Hugging Face", destination: URL(string: "https://huggingface.co/TelegramMessenger/TinyASR")!)
            }
            .font(.caption)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
