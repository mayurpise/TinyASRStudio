import SwiftUI

/// In-app catalog for downloading, managing, and deleting TinyASR core assets
/// and all 37 regional INT4 packs (75 languages & script variants).
struct ModelManagerView: View {
    @EnvironmentObject private var appState: AppState
    @State private var searchQuery = ""
    @State private var selectedRegion = "All Regions"

    private var regions: [String] {
        var unique: [String] = ["All Regions"]
        for pack in ModelCatalog.allPacks where !unique.contains(pack.region) {
            unique.append(pack.region)
        }
        return unique
    }

    private var filteredPacks: [LanguagePack] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return ModelCatalog.allPacks.filter { pack in
            if selectedRegion != "All Regions" && pack.region != selectedRegion {
                return false
            }
            if q.isEmpty { return true }
            return pack.displayName.lowercased().contains(q)
                || pack.file.lowercased().contains(q)
                || pack.region.lowercased().contains(q)
                || pack.languages.contains { code in
                    code.lowercased().contains(q)
                        || LanguageDisplayInfo.englishName(for: code).lowercased().contains(q)
                        || LanguageDisplayInfo.nativeName(for: code).lowercased().contains(q)
                }
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.sm) {
                sectionTitle("Core Runtime Assets (~6.5 MB total)")
                ForEach(CoreAsset.allCases) { asset in
                    coreAssetRow(asset)
                }

                sectionTitle("Language Packs (\(filteredPacks.count) of \(ModelCatalog.allPacks.count))")
                    .padding(.top, Theme.sm)
                ForEach(filteredPacks) { pack in
                    languagePackRow(pack)
                }
            }
            .padding(Theme.lg)
        }
        .background(Theme.parchment)
        .safeAreaInset(edge: .top, spacing: 0) { headerBar }
        .studioText()
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(Theme.bodyStrong)
            .accessibilityAddTraits(.isHeader)
    }

    private var headerBar: some View {
        VStack(alignment: .leading, spacing: Theme.sm) {
            VStack(alignment: .leading, spacing: Theme.xxs) {
                Text("Models & Languages")
                    .font(Theme.tagline)
                Text("\(appState.modelManager.installedPacks.count) packs installed · \(formattedBytes(appState.modelManager.totalDiskBytes)) on disk · INT4 weights stay quantized (~120 MB RAM per loaded pack)")
                    .font(Theme.finePrint)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: Theme.sm) {
                SearchField(prompt: "Search language or ISO code…", text: $searchQuery)

                Picker("Region", selection: $selectedRegion) {
                    ForEach(regions, id: \.self) { region in
                        Text(region).tag(region)
                    }
                }
                .frame(maxWidth: 220)
            }

            if let err = appState.modelManager.lastError {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.critical)
                    Text(err).font(Theme.caption)
                    Spacer()
                    Button("Dismiss") { appState.modelManager.lastError = nil }
                        .buttonStyle(.secondaryPill)
                }
            }
        }
        .floatingBar()
    }

    private func coreAssetRow(_ asset: CoreAsset) -> some View {
        let installed = appState.modelManager.isInstalled(asset)
        let progress = appState.modelManager.activeDownloads[asset.id]

        return HStack(spacing: Theme.sm) {
            Image(systemName: asset == .sileroVAD ? "waveform.path" : (asset == .tinyLID ? "globe.badge.chevron.backward" : "text.alignleft"))
                .font(Theme.tagline)
                .foregroundStyle(.secondary)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: Theme.xxs) {
                HStack(spacing: Theme.xs) {
                    Text(asset.displayName)
                        .font(Theme.captionStrong)
                    if asset.isRequired {
                        Text("Required")
                            .chip()
                    }
                }
                Text(asset.subtitle)
                    .font(Theme.finePrint)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(String(format: "%.2f MB", asset.sizeMB))
                .font(Theme.finePrint.monospacedDigit())
                .foregroundStyle(.secondary)

            if let progress {
                downloadProgressControl(progress)
            } else if installed {
                Label("Installed", systemImage: "checkmark.circle.fill")
                    .font(Theme.finePrint)
            } else {
                Button("Download") {
                    Task { try? await appState.modelManager.downloadCoreAsset(asset) }
                }
                .buttonStyle(.primaryPill)
            }
        }
        .utilityCard()
    }

    private func languagePackRow(_ pack: LanguagePack) -> some View {
        let installed = appState.modelManager.isInstalled(pack)
        let inRAM = appState.loadedPackIDs.contains(pack.id)
        let progress = appState.modelManager.activeDownloads[pack.id]

        return HStack(spacing: Theme.sm) {
            VStack(alignment: .leading, spacing: Theme.xxs) {
                HStack(spacing: Theme.xs) {
                    Text(pack.displayName)
                        .font(Theme.captionStrong)
                    if pack.isRecommendedStarter {
                        Text("Starter")
                            .chip()
                    }
                    if inRAM {
                        Text("In RAM")
                            .chip()
                    }
                }

                HStack(spacing: Theme.xxs) {
                    Text(pack.region)
                        .font(Theme.finePrint)
                        .foregroundStyle(.secondary)
                    Text("·")
                        .foregroundStyle(.secondary)
                    Text(pack.languages.joined(separator: ", "))
                        .font(Theme.finePrint)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Text(String(format: "%.1f MB", pack.sizeMB))
                .font(Theme.finePrint.monospacedDigit())
                .foregroundStyle(.secondary)

            if let progress {
                downloadProgressControl(progress)
            } else if installed {
                Button(role: .destructive) {
                    appState.asrEngine.evictPack(packID: pack.id)
                    try? appState.modelManager.deletePack(pack)
                    appState.loadedPackIDs = appState.asrEngine.loadedPackIDs()
                    if !appState.modelManager.installedLanguageCodes().contains(appState.settings.selectedLanguageMode) {
                        appState.settings.selectedLanguageMode = "auto"
                    }
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(Theme.critical)
                }
                .buttonStyle(.quiet)
                .help("Delete local pack")

                Label("Ready", systemImage: "checkmark.circle.fill")
                    .font(Theme.finePrint)
            } else {
                Button("Download") {
                    Task {
                        if !appState.modelManager.coreAssetsReady {
                            try? await appState.modelManager.ensureCoreAssetsDownloaded()
                        }
                        try? await appState.modelManager.downloadPack(pack)
                    }
                }
                .buttonStyle(.primaryPill)
            }
        }
        .utilityCard()
    }

    private func downloadProgressControl(_ progress: DownloadProgress) -> some View {
        HStack(spacing: Theme.xs) {
            VStack(alignment: .trailing, spacing: Theme.xxs) {
                ProgressView(value: progress.fraction)
                    .frame(width: 96)
                Text(progress.phase == .decompressing
                     ? "Unpacking…"
                     : String(format: "%.1f / %.1f MB", Double(progress.bytesWritten) / 1_000_000, Double(progress.totalBytes) / 1_000_000))
                    .font(Theme.finePrint.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            if progress.phase == .downloading {
                Button {
                    appState.modelManager.cancelDownload(id: progress.id)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.quiet)
                .help("Cancel download")
            }
        }
    }

    private func formattedBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}
