import CTinyASR
import Foundation

/// Live download progress state for a model pack or core asset.
public struct DownloadProgress: Equatable, Sendable {
    public let id: String
    public let label: String
    public var bytesWritten: Int64
    public var totalBytes: Int64
    public var phase: Phase

    public enum Phase: Equatable, Sendable {
        case downloading
        case decompressing
    }

    public var fraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(bytesWritten) / Double(totalBytes)))
    }
}

/// Manages downloading, streaming gzip decompression, verification, and deletion
/// of TinyASR's core runtime assets and 37 regional language packs.
@MainActor
public final class ModelManager: NSObject, ObservableObject {
    @Published public private(set) var installedPacks: Set<String> = []
    @Published public private(set) var installedCoreAssets: Set<CoreAsset> = []
    @Published public private(set) var activeDownloads: [String: DownloadProgress] = [:]
    @Published public private(set) var totalDiskBytes: Int64 = 0
    @Published public var lastError: String?

    public let modelsDirectory: URL

    private var urlSession: URLSession!
    private var inFlightDownloads: [String: Task<Void, Error>] = [:]
    private var taskContexts: [Int: DownloadTaskContext] = [:]

    private final class DownloadTaskContext {
        let id: String
        let label: String
        let fallbackURL: URL
        let destinationURL: URL
        let isCoreAsset: CoreAsset?
        let expectedBytes: Int64
        var usedFallback: Bool = false
        let continuation: CheckedContinuation<Void, Error>
        var task: URLSessionDownloadTask?

        init(
            id: String,
            label: String,
            fallbackURL: URL,
            destinationURL: URL,
            isCoreAsset: CoreAsset?,
            expectedBytes: Int64,
            continuation: CheckedContinuation<Void, Error>
        ) {
            self.id = id
            self.label = label
            self.fallbackURL = fallbackURL
            self.destinationURL = destinationURL
            self.isCoreAsset = isCoreAsset
            self.expectedBytes = expectedBytes
            self.continuation = continuation
        }
    }

    public init(modelsDirectory: URL? = nil) {
        if let modelsDirectory {
            self.modelsDirectory = modelsDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.modelsDirectory = appSupport
                .appendingPathComponent("TinyASRStudio", isDirectory: true)
                .appendingPathComponent("Models", isDirectory: true)
        }
        super.init()

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 600
        self.urlSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)

        try? FileManager.default.createDirectory(at: self.modelsDirectory, withIntermediateDirectories: true)
        refreshInventory()
    }

    public var coreAssetsReady: Bool {
        installedCoreAssets.contains(.sileroVAD)
    }

    public var allCoreAssetsInstalled: Bool {
        CoreAsset.allCases.allSatisfy { installedCoreAssets.contains($0) }
    }

    public var hasAnyPackInstalled: Bool {
        !installedPacks.isEmpty
    }

    public func localURL(forPack pack: LanguagePack) -> URL {
        modelsDirectory.appendingPathComponent(pack.file)
    }

    public func coreAssetURL(_ asset: CoreAsset) -> URL {
        modelsDirectory.appendingPathComponent(asset.localFile)
    }

    public func isInstalled(_ pack: LanguagePack) -> Bool {
        installedPacks.contains(pack.id)
    }

    public func isInstalled(_ asset: CoreAsset) -> Bool {
        installedCoreAssets.contains(asset)
    }

    public func installedLanguageCodes() -> [String] {
        ModelCatalog.languageCodes(forInstalledPacks: installedPacks)
    }

    /// Scans the local Models folder and updates installed flags and disk usage.
    public func refreshInventory() {
        let fm = FileManager.default
        var packs = Set<String>()
        var core = Set<CoreAsset>()
        var totalSize: Int64 = 0

        for asset in CoreAsset.allCases {
            let url = coreAssetURL(asset)
            if let attrs = try? fm.attributesOfItem(atPath: url.path),
               let size = attrs[.size] as? Int64, size > 1024 {
                core.insert(asset)
                totalSize += size
            }
        }

        for pack in ModelCatalog.allPacks {
            let url = localURL(forPack: pack)
            if let attrs = try? fm.attributesOfItem(atPath: url.path),
               let size = attrs[.size] as? Int64, size > 1024 * 1024 {
                packs.insert(pack.id)
                totalSize += size
            }
        }

        installedCoreAssets = core
        installedPacks = packs
        totalDiskBytes = totalSize
    }

    /// Ensures Silero VAD, TinyLID, and TinyPar are downloaded and extracted locally.
    public func ensureCoreAssetsDownloaded() async throws {
        lastError = nil
        for asset in CoreAsset.allCases where !installedCoreAssets.contains(asset) {
            try await downloadCoreAsset(asset)
        }
    }

    public func downloadCoreAsset(_ asset: CoreAsset) async throws {
        let dest = coreAssetURL(asset)
        if installedCoreAssets.contains(asset) && FileManager.default.fileExists(atPath: dest.path) {
            return
        }
        try await startDownload(
            id: asset.id,
            label: asset.displayName,
            primaryURL: asset.primaryURL,
            fallbackURL: asset.fallbackURL,
            destinationURL: dest,
            expectedBytes: Int64(asset.sizeMB * 1_000_000),
            isCoreAsset: asset
        )
    }

    public func downloadPack(_ pack: LanguagePack) async throws {
        lastError = nil
        let dest = localURL(forPack: pack)
        if installedPacks.contains(pack.id) && FileManager.default.fileExists(atPath: dest.path) {
            return
        }
        try await startDownload(
            id: pack.id,
            label: pack.displayName,
            primaryURL: pack.primaryURL,
            fallbackURL: pack.fallbackURL,
            destinationURL: dest,
            expectedBytes: Int64(pack.sizeMB * 1_000_000),
            isCoreAsset: nil
        )
    }

    public func cancelDownload(id: String) {
        if let entry = taskContexts.values.first(where: { $0.id == id }) {
            entry.task?.cancel()
        }
    }

    public func deletePack(_ pack: LanguagePack) throws {
        let url = localURL(forPack: pack)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        refreshInventory()
    }

    private func startDownload(
        id: String,
        label: String,
        primaryURL: URL,
        fallbackURL: URL,
        destinationURL: URL,
        expectedBytes: Int64,
        isCoreAsset: CoreAsset?
    ) async throws {
        if let running = inFlightDownloads[id] {
            return try await running.value
        }
        let task = Task {
            try await performDownload(
                id: id,
                label: label,
                primaryURL: primaryURL,
                fallbackURL: fallbackURL,
                destinationURL: destinationURL,
                expectedBytes: expectedBytes,
                isCoreAsset: isCoreAsset
            )
        }
        inFlightDownloads[id] = task
        defer { inFlightDownloads[id] = nil }
        try await task.value
    }

    private func performDownload(
        id: String,
        label: String,
        primaryURL: URL,
        fallbackURL: URL,
        destinationURL: URL,
        expectedBytes: Int64,
        isCoreAsset: CoreAsset?
    ) async throws {
        try FileManager.default.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
        activeDownloads[id] = DownloadProgress(
            id: id,
            label: label,
            bytesWritten: 0,
            totalBytes: expectedBytes,
            phase: .downloading
        )

        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let ctx = DownloadTaskContext(
                    id: id,
                    label: label,
                    fallbackURL: fallbackURL,
                    destinationURL: destinationURL,
                    isCoreAsset: isCoreAsset,
                    expectedBytes: expectedBytes,
                    continuation: continuation
                )
                let task = urlSession.downloadTask(with: primaryURL)
                ctx.task = task
                taskContexts[task.taskIdentifier] = ctx
                task.resume()
            }
            activeDownloads.removeValue(forKey: id)
            refreshInventory()
        } catch {
            activeDownloads.removeValue(forKey: id)
            if (error as NSError).code != NSURLErrorCancelled {
                lastError = "Download failed for \(label): \(error.localizedDescription)"
            }
            throw error
        }
    }

    private func retryWithFallback(context: DownloadTaskContext) {
        context.usedFallback = true
        let task = urlSession.downloadTask(with: context.fallbackURL)
        context.task = task
        taskContexts[task.taskIdentifier] = context
        activeDownloads[context.id] = DownloadProgress(
            id: context.id,
            label: context.label,
            bytesWritten: 0,
            totalBytes: context.expectedBytes,
            phase: .downloading
        )
        task.resume()
    }

    private func decompressAndInstall(tempFileURL: URL, context: DownloadTaskContext) {
        activeDownloads[context.id]?.phase = .decompressing
        let dest = context.destinationURL
        let continuation = context.continuation

        Task.detached(priority: .userInitiated) {
            defer {
                try? FileManager.default.removeItem(at: tempFileURL)
            }
            var errBuf = [CChar](repeating: 0, count: 512)
            let ok = tempFileURL.path.withCString { srcPtr in
                dest.path.withCString { dstPtr in
                    tinyasr_gunzip_file(srcPtr, dstPtr, &errBuf, errBuf.count)
                }
            }
            if ok == 1 {
                continuation.resume()
            } else {
                let reason = String(cString: errBuf)
                continuation.resume(throwing: TinyASRError.decompressionFailed(reason.isEmpty ? "Unknown zlib error" : reason))
            }
        }
    }
}

extension ModelManager: URLSessionDownloadDelegate {
    nonisolated public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let taskID = downloadTask.taskIdentifier
        Task { @MainActor [weak self] in
            guard let self, let ctx = self.taskContexts[taskID] else { return }
            let expected = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : ctx.expectedBytes
            self.activeDownloads[ctx.id] = DownloadProgress(
                id: ctx.id,
                label: ctx.label,
                bytesWritten: totalBytesWritten,
                totalBytes: expected,
                phase: .downloading
            )
        }
    }

    nonisolated public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let taskID = downloadTask.taskIdentifier
        let httpStatus = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 200
        let stableTemp = FileManager.default.temporaryDirectory
            .appendingPathComponent("tinyasr-dl-\(UUID().uuidString).gz")
        var moveError: Error?
        do {
            try? FileManager.default.removeItem(at: stableTemp)
            try FileManager.default.moveItem(at: location, to: stableTemp)
        } catch {
            moveError = error
        }

        Task { @MainActor [weak self] in
            guard let self, let ctx = self.taskContexts.removeValue(forKey: taskID) else {
                try? FileManager.default.removeItem(at: stableTemp)
                return
            }

            if !(200...299).contains(httpStatus) {
                try? FileManager.default.removeItem(at: stableTemp)
                if !ctx.usedFallback {
                    self.retryWithFallback(context: ctx)
                } else {
                    ctx.continuation.resume(throwing: TinyASRError.missingAsset("HTTP \(httpStatus) downloading \(ctx.label)"))
                }
                return
            }

            if let moveError {
                ctx.continuation.resume(throwing: moveError)
                return
            }

            self.decompressAndInstall(tempFileURL: stableTemp, context: ctx)
        }
    }

    nonisolated public func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let error else { return }
        let taskID = task.taskIdentifier
        Task { @MainActor [weak self] in
            guard let self, let ctx = self.taskContexts.removeValue(forKey: taskID) else { return }
            let nsErr = error as NSError
            if nsErr.code == NSURLErrorCancelled {
                ctx.continuation.resume(throwing: error)
                return
            }
            if !ctx.usedFallback {
                self.retryWithFallback(context: ctx)
            } else {
                ctx.continuation.resume(throwing: error)
            }
        }
    }
}
