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
        VStack(spacing: 0) {
            headerBar
            Divider()

            if let err = appState.modelManager.lastError {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    Text(err).font(.caption)
                    Spacer()
                    Button("Dismiss") { appState.modelManager.lastError = nil }
                        .buttonStyle(.plain)
                        .font(.caption)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(Color.red.opacity(0.08))
                Divider()
            }

            List {
                Section("Core Runtime Assets (~6.5 MB total)") {
                    ForEach(CoreAsset.allCases) { asset in
                        coreAssetRow(asset)
                    }
                }

                Section("Language Packs (\(filteredPacks.count) of \(ModelCatalog.allPacks.count))") {
                    ForEach(filteredPacks) { pack in
                        languagePackRow(pack)
                    }
                }
            }
            .listStyle(.inset)
        }
    }

    private var headerBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Models & Languages")
                    .font(.headline)
                Text("\(appState.modelManager.installedPacks.count) packs installed · \(formattedBytes(appState.modelManager.totalDiskBytes)) on disk · INT4 weights stay quantized (~46 MB RAM)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()

            Picker("Region", selection: $selectedRegion) {
                ForEach(regions, id: \.self) { region in
                    Text(region).tag(region)
                }
            }
            .frame(maxWidth: 190)

            TextField("Search language or ISO code…", text: $searchQuery)
                .textFieldStyle(.roundedBorder)
                .frame(width: 220)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private func coreAssetRow(_ asset: CoreAsset) -> some View {
        let installed = appState.modelManager.isInstalled(asset)
        let progress = appState.modelManager.activeDownloads[asset.id]

        return HStack(spacing: 12) {
            Image(systemName: asset == .sileroVAD ? "waveform.path" : (asset == .tinyLID ? "globe.badge.chevron.backward" : "text.alignleft"))
                .font(.title3)
                .foregroundStyle(installed ? Color.green : Color.accentColor)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(asset.displayName)
                        .font(.system(size: 13, weight: .semibold))
                    if asset.isRequired {
                        Text("Required")
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.18), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                }
                Text(asset.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(String(format: "%.2f MB", asset.sizeMB))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)

            if let progress {
                downloadProgressControl(progress)
            } else if installed {
                Label("Installed", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.green)
            } else {
                Button("Download") {
                    Task { try? await appState.modelManager.downloadCoreAsset(asset) }
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.vertical, 4)
    }

    private func languagePackRow(_ pack: LanguagePack) -> some View {
        let installed = appState.modelManager.isInstalled(pack)
        let inRAM = appState.loadedPackIDs.contains(pack.id)
        let progress = appState.modelManager.activeDownloads[pack.id]

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(pack.displayName)
                        .font(.system(size: 13, weight: .semibold))
                    if pack.isRecommendedStarter {
                        Text("Starter")
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.accentColor.opacity(0.15), in: Capsule())
                            .foregroundStyle(Color.accentColor)
                    }
                    if inRAM {
                        Text("In RAM")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.purple.opacity(0.18), in: Capsule())
                            .foregroundStyle(.purple)
                    }
                }

                HStack(spacing: 6) {
                    Text(pack.region)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text(pack.languages.joined(separator: ", "))
                        .font(.caption2.monospaced())
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Text(String(format: "%.1f MB", pack.sizeMB))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)

            if let progress {
                downloadProgressControl(progress)
            } else if installed {
                Button(role: .destructive) {
                    appState.asrEngine.evictPack(packID: pack.id)
                    try? appState.modelManager.deletePack(pack)
                    appState.loadedPackIDs = appState.asrEngine.loadedPackIDs()
                } label: {
                    Image(systemName: "trash")
                }
                .controlSize(.small)
                .help("Delete local pack")

                Label("Ready", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.green)
            } else {
                Button("Download") {
                    Task {
                        if !appState.modelManager.coreAssetsReady {
                            try? await appState.modelManager.ensureCoreAssetsDownloaded()
                        }
                        try? await appState.modelManager.downloadPack(pack)
                    }
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.vertical, 4)
    }

    private func downloadProgressControl(_ progress: DownloadProgress) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .trailing, spacing: 2) {
                ProgressView(value: progress.fraction)
                    .frame(width: 96)
                Text(progress.phase == .decompressing
                     ? "Unpacking…"
                     : String(format: "%.1f / %.1f MB", Double(progress.bytesWritten) / 1_000_000, Double(progress.totalBytes) / 1_000_000))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            if progress.phase == .downloading {
                Button {
                    appState.modelManager.cancelDownload(id: progress.id)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func formattedBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}
