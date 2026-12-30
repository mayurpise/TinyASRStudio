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
            HStack(spacing: Theme.xs) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule()
                        .fill(index <= step ? Theme.primary : Theme.hairline)
                        .frame(height: 4)
                }
            }
            .padding(.horizontal, Theme.lg)
            .padding(.top, Theme.lg)

            Group {
                switch step {
                case 0: welcomeStep
                case 1: downloadStep
                default: permissionsStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(Theme.lg)

            Divider()

            HStack {
                if step > 0 {
                    Button("Back") { step -= 1 }
                        .buttonStyle(PillButtonStyle(fill: nil, compact: false))
                }
                Spacer()
                if step < 2 {
                    Button("Set Up Later") { dismiss() }
                        .buttonStyle(PillButtonStyle(fill: nil, compact: false))
                        .keyboardShortcut(.cancelAction)
                }
                if step == 0 {
                    Button("Continue") { step = 1 }
                        .buttonStyle(PillButtonStyle(compact: false))
                } else if step == 1 {
                    if appState.modelManager.coreAssetsReady && appState.modelManager.hasAnyPackInstalled {
                        Button("Continue") { step = 2 }
                            .buttonStyle(PillButtonStyle(compact: false))
                    } else {
                        Button(isDownloading ? "Downloading…" : "Download & Continue") {
                            downloadStarterAssets()
                        }
                        .buttonStyle(PillButtonStyle(compact: false))
                        .disabled(isDownloading)
                    }
                } else {
                    Button("Finish Setup") {
                        appState.settings.hasCompletedOnboarding = true
                        dismiss()
                    }
                    .buttonStyle(PillButtonStyle(compact: false))
                }
            }
            .padding(.horizontal, Theme.lg)
            .padding(.vertical, Theme.sm)
        }
        .frame(width: 640, height: 580)
        .background(Theme.canvas)
        .studioText()
        .tint(Theme.primary)
        .onAppear {
            appState.permissions.refresh()
        }
    }

    private var welcomeStep: some View {
        VStack(spacing: Theme.sm) {
            Image(systemName: "waveform.circle.fill")
                .font(Theme.heroDisplay)
                .foregroundStyle(Theme.primary)

            Text("Welcome to TinyASR Studio")
                .font(Theme.displayMedium)

            Text("Private, blazing-fast speech recognition powered by TelegramMessenger/TinyASR — running 100% locally on your MacBook.")
                .font(Theme.body)
                .lineSpacing(Theme.bodyLineSpacing)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)

            VStack(alignment: .leading, spacing: Theme.xs) {
                featureRow("lock.shield.fill", "Audio never leaves your MacBook — zero cloud APIs or fees")
                featureRow("bolt.fill", "~120 MB RAM per loaded model, up to ~120× realtime on Apple Silicon")
                featureRow("globe", "75 languages & script variants with automatic TinyLID detection")
                featureRow("keyboard", "Global dictation (\(appState.settings.hotkeyPreset.displayLabel)) plus drag-and-drop file studio")
            }
            .padding(.top, Theme.xs)
        }
    }

    private func featureRow(_ icon: String, _ text: String) -> some View {
        HStack(spacing: Theme.sm) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: 22)
            Text(text)
                .font(Theme.caption)
        }
    }

    private var downloadStep: some View {
        VStack(alignment: .leading, spacing: Theme.md) {
            Text("Download Starter Models")
                .font(Theme.tagline)
            Text("TinyASR Studio needs the tiny core runtime (~6.5 MB: Silero VAD, TinyLID, TinyPar) plus at least one regional speech pack (~30–38 MB).")
                .font(Theme.caption)
                .foregroundStyle(.secondary)

            Picker("Starter Language Pack", selection: $selectedPackID) {
                ForEach(ModelCatalog.allPacks) { pack in
                    Text("\(pack.displayName) (\(String(format: "%.1f", pack.sizeMB)) MB)")
                        .tag(pack.id)
                }
            }
            .disabled(isDownloading)

            VStack(alignment: .leading, spacing: Theme.xs) {
                ForEach(appState.modelManager.activeDownloads.values.sorted(by: { $0.id < $1.id }), id: \.id) { dl in
                    VStack(alignment: .leading, spacing: Theme.xxs) {
                        HStack {
                            Text(dl.label).font(Theme.finePrint)
                            Spacer()
                            Text(dl.phase == .decompressing ? "Unpacking…" : "\(Int(dl.fraction * 100))%")
                                .font(Theme.finePrint.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        ProgressView(value: dl.fraction)
                    }
                }
            }
            .padding(.top, Theme.xs)

            if let err = downloadError {
                Label(err, systemImage: "exclamationmark.triangle.fill")
                    .font(Theme.caption)
                    .foregroundStyle(Theme.critical)
            } else if appState.modelManager.allCoreAssetsInstalled && appState.modelManager.hasAnyPackInstalled {
                Label("Core assets and starter pack are ready!", systemImage: "checkmark.circle.fill")
                    .font(Theme.captionStrong)
            }
            Spacer()
        }
    }

    private var microphoneRefused: Bool {
        appState.permissions.microphoneStatus == .denied
    }

    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: Theme.md) {
            Text("macOS Permissions")
                .font(Theme.tagline)
            Text("Grant Microphone access to capture speech. Accessibility is optional and enables automatic ⌘V pasting into any focused app.")
                .font(Theme.caption)
                .foregroundStyle(.secondary)

            permissionCard(
                icon: "mic.fill",
                title: "Microphone Access",
                subtitle: "Required for menu bar dictation and Live Studio.",
                granted: appState.permissions.microphoneGranted,
                buttonLabel: microphoneRefused ? "Open Settings" : "Grant Access"
            ) {
                // macOS shows its prompt only once; after a refusal only System Settings can grant access.
                if microphoneRefused {
                    appState.permissions.openMicrophoneSettings()
                } else {
                    Task { _ = await appState.permissions.requestMicrophoneAccess() }
                }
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
            .font(Theme.caption)
            .buttonStyle(.quiet)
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
        HStack(spacing: Theme.sm) {
            Image(systemName: icon)
                .font(Theme.tagline)
                .foregroundStyle(.secondary)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: Theme.xxs) {
                Text(title).font(Theme.bodyStrong)
                Text(subtitle).font(Theme.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if granted {
                Label("Granted", systemImage: "checkmark.circle.fill")
                    .font(Theme.captionStrong)
            } else {
                Button(buttonLabel, action: action)
                    .buttonStyle(.secondaryPill)
            }
        }
        .utilityCard()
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
