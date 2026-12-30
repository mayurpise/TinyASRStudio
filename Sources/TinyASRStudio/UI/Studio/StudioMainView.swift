import SwiftUI

/// Primary Studio window hosting Live Studio, File Transcriber, History, and Model Manager.
struct StudioMainView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        NavigationSplitView {
            List(StudioTab.allCases, selection: $appState.selectedTab) { tab in
                Label(tab.title, systemImage: tab.systemImage)
                    .badge(badgeCount(for: tab))
                    .tag(tab)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 190, ideal: 215, max: 260)
            .safeAreaInset(edge: .bottom) {
                sidebarFooter
            }
        } detail: {
            Group {
                switch appState.selectedTab {
                case .liveStudio:
                    LiveStudioView()
                case .fileTranscriber:
                    FileTranscriberView()
                case .history:
                    HistoryView()
                case .models:
                    ModelManagerView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                if !appState.modelManager.activeDownloads.isEmpty {
                    HStack(spacing: Theme.xs) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Downloading \(appState.modelManager.activeDownloads.count)…")
                            .font(Theme.finePrint)
                            .foregroundStyle(Theme.inkMuted)
                    }
                }
                Button {
                    appState.showOnboarding = true
                } label: {
                    Label("Setup Guide", systemImage: "sparkles")
                }
                .help("Open initial setup and permissions guide")
            }
        }
        .tint(Theme.primary)
        .sheet(isPresented: $appState.showOnboarding) {
            OnboardingSheetView()
                .environmentObject(appState)
        }
    }

    private func badgeCount(for tab: StudioTab) -> Int {
        switch tab {
        case .fileTranscriber:
            return appState.fileQueue.filter { $0.status == .queued || $0.status == .transcribing || $0.status == .detectingLanguage }.count
        case .history:
            return appState.historyStore.records.count
        case .models:
            return appState.modelManager.installedPacks.count
        case .liveStudio:
            return 0
        }
    }

    private var modelsReady: Bool {
        appState.modelManager.coreAssetsReady && appState.modelManager.hasAnyPackInstalled
    }

    private var sidebarFooter: some View {
        VStack(alignment: .leading, spacing: Theme.xxs) {
            Divider()
            HStack(spacing: Theme.xs) {
                Circle()
                    .fill(modelsReady ? Theme.primary : Theme.critical)
                    .frame(width: 7, height: 7)
                Text(modelsReady ? "100% On-Device" : "Models Needed")
                    .font(Theme.captionStrong)
            }
            Text("Hotkey: \(appState.settings.hotkeyPreset.displayLabel)")
                .font(Theme.finePrint)
                .foregroundStyle(.secondary)
            Text("Engine v\(TinyASREngine.libraryVersion) · \(appState.loadedPackIDs.count) in RAM")
                .font(Theme.finePrint)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, Theme.md)
        .padding(.vertical, Theme.sm)
        .studioText()
    }
}
