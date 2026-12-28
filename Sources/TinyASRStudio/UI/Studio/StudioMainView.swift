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
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Downloading \(appState.modelManager.activeDownloads.count)…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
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

    private var sidebarFooter: some View {
        VStack(alignment: .leading, spacing: 4) {
            Divider()
            HStack(spacing: 6) {
                Circle()
                    .fill(appState.modelManager.coreAssetsReady && appState.modelManager.hasAnyPackInstalled ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                Text(appState.modelManager.hasAnyPackInstalled ? "100% On-Device" : "Models Needed")
                    .font(.caption.weight(.medium))
            }
            Text("Hotkey: \(appState.settings.hotkeyPreset.displayLabel)")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text("Engine v\(TinyASREngine.libraryVersion) · \(appState.loadedPackIDs.count) in RAM")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
