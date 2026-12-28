import SwiftUI

/// Guided 3-step onboarding sheet: welcome/privacy, core assets + starter pack download,
/// and macOS Microphone / Accessibility permissions setup.
struct OnboardingSheetView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    @State private var selectedPackID = ModelCatalog.defaultStarterPackID
    @State private var isDownloading = false
    @State private var downloadError: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule()
                        .fill(index <= step ? Color.accentColor : Color.secondary.opacity(0.25))
                        .frame(height: 4)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 20)

            Group {
                switch step {
                case 0: welcomeStep
                case 1: downloadStep
                default: permissionsStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(28)

            Divider()

            HStack {
                if step > 0 {
                    Button("Back") { step -= 1 }
                }
                Spacer()
                if step == 0 {
                    Button("Continue") { step = 1 }
                        .buttonStyle(.borderedProminent)
                } else if step == 1 {
                    if appState.modelManager.coreAssetsReady && appState.modelManager.hasAnyPackInstalled {
                        Button("Continue") { step = 2 }
                            .buttonStyle(.borderedProminent)
                    } else {
                        Button(isDownloading ? "Downloading…" : "Download & Continue") {
                            downloadStarterAssets()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isDownloading)
                    }
                } else {
                    Button("Finish Setup") {
                        appState.settings.hasCompletedOnboarding = true
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
        }
        .frame(width: 560, height: 430)
        .onAppear {
            appState.permissions.refresh()
        }
    }

    private var welcomeStep: some View {
        VStack(spacing: 16) {
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(Color.accentColor.gradient)

            Text("Welcome to TinyASR Studio")
                .font(.title.bold())

            Text("Private, blazing-fast speech recognition powered by TelegramMessenger/TinyASR — running 100% locally on your MacBook.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)

            VStack(alignment: .leading, spacing: 10) {
                featureRow("lock.shield.fill", "Audio never leaves your MacBook — zero cloud APIs or fees")
                featureRow("bolt.fill", "~46 MB RAM per loaded model, up to ~120× realtime on Apple Silicon")
                featureRow("globe", "75 languages & script variants with automatic TinyLID detection")
                featureRow("keyboard", "Global dictation (\(appState.settings.hotkeyPreset.displayLabel)) plus drag-and-drop file studio")
            }
            .padding(.top, 8)
        }
    }

    private func featureRow(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(Color.accentColor)
                .frame(width: 22)
            Text(text)
                .font(.subheadline)
        }
    }

    private var downloadStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Download Starter Models")
                .font(.title2.bold())
            Text("TinyASR Studio needs the tiny core runtime (~6.5 MB: Silero VAD, TinyLID, TinyPar) plus at least one regional speech pack (~30–38 MB).")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Picker("Starter Language Pack", selection: $selectedPackID) {
                ForEach(ModelCatalog.allPacks) { pack in
                    Text("\(pack.displayName) (\(String(format: "%.1f", pack.sizeMB)) MB)")
                        .tag(pack.id)
                }
            }
            .disabled(isDownloading)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(appState.modelManager.activeDownloads.values.sorted(by: { $0.id < $1.id }), id: \.id) { dl in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(dl.label).font(.caption.weight(.medium))
                            Spacer()
                            Text(dl.phase == .decompressing ? "Unpacking…" : "\(Int(dl.fraction * 100))%")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        ProgressView(value: dl.fraction)
                    }
                }
            }
            .padding(.top, 6)

            if let err = downloadError {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(.red)
            } else if appState.modelManager.allCoreAssetsInstalled && appState.modelManager.hasAnyPackInstalled {
                Label("Core assets and starter pack are ready!", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.green)
            }
            Spacer()
        }
    }

    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("macOS Permissions")
                .font(.title2.bold())
            Text("Grant Microphone access to capture speech. Accessibility is optional and enables automatic ⌘V pasting into any focused app.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            permissionCard(
                icon: "mic.fill",
                title: "Microphone Access",
                subtitle: "Required for menu bar dictation and Live Studio.",
                granted: appState.permissions.microphoneGranted,
                buttonLabel: "Grant Access"
            ) {
                Task { _ = await appState.permissions.requestMicrophoneAccess() }
            }

            permissionCard(
                icon: "hand.raised.fill",
                title: "Accessibility (Optional)",
                subtitle: "Lets TinyASR Studio auto-paste dictated text into your active app.",
                granted: appState.permissions.accessibilityTrusted,
                buttonLabel: "Enable in Settings"
            ) {
                appState.permissions.promptAccessibility()
            }

            Button("Refresh Status") {
                appState.permissions.refresh()
            }
            .controlSize(.small)
            .buttonStyle(.link)
            Spacer()
        }
    }

    private func permissionCard(
        icon: String,
        title: String,
        subtitle: String,
        granted: Bool,
        buttonLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(granted ? .green : Color.accentColor)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if granted {
                Label("Granted", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.caption.weight(.semibold))
            } else {
                Button(buttonLabel, action: action)
                    .controlSize(.small)
            }
        }
        .padding(14)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    private func downloadStarterAssets() {
        isDownloading = true
        downloadError = nil
        Task {
            do {
                try await appState.modelManager.ensureCoreAssetsDownloaded()
                if let pack = ModelCatalog.pack(withID: selectedPackID) {
                    try await appState.modelManager.downloadPack(pack)
                }
                await appState.preloadLIDIfAvailable()
                isDownloading = false
                step = 2
            } catch {
                downloadError = error.localizedDescription
                isDownloading = false
            }
        }
    }
}
