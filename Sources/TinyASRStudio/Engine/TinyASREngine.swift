import CTinyASR
import Foundation

/// Errors raised by `TinyASREngine` and `TinyLIDEngine`.
public enum TinyASRError: LocalizedError, Sendable {
    case loadFailed(String)
    case sessionFailed(String)
    case fileJobFailed(String)
    case missingAsset(String)
    case unsupportedLanguage(String)
    case decompressionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .loadFailed(let msg): return "Failed to load TinyASR model: \(msg)"
        case .sessionFailed(let msg): return "Failed to start live recognition: \(msg)"
        case .fileJobFailed(let msg): return "Failed to start file transcription: \(msg)"
        case .missingAsset(let msg): return "Missing required model asset: \(msg)"
        case .unsupportedLanguage(let code): return "No installed model supports language '\(code)'."
        case .decompressionFailed(let msg): return "Model decompression failed: \(msg)"
        }
    }
}

/// Thread-safe owner for a loaded `tinyasr_models` instance.
public final class LoadedModelPack: @unchecked Sendable {
    public let packID: String
    public let supportedLanguages: [String]
    public let chunkMilliseconds: UInt32
    public let hasParagraphModel: Bool
    fileprivate let ptr: OpaquePointer
    fileprivate let queue: DispatchQueue

    fileprivate init(
        packID: String,
        ptr: OpaquePointer,
        hasParagraphModel: Bool,
        queue: DispatchQueue
    ) {
        self.packID = packID
        self.ptr = ptr
        self.hasParagraphModel = hasParagraphModel
        self.queue = queue
        self.chunkMilliseconds = tinyasr_chunk_ms(ptr)

        let count = tinyasr_lang_count(ptr)
        var langs: [String] = []
        langs.reserveCapacity(Int(count))
        for i in 0..<count {
            if let cStr = tinyasr_lang(ptr, i) {
                langs.append(String(cString: cStr))
            }
        }
        self.supportedLanguages = langs
    }

    deinit {
        tinyasr_free(ptr)
    }
}

/// Streaming live recognition session backed by `tinyasr_session`.
/// All C calls execute sequentially on a dedicated high-QoS queue.
public final class LiveRecognitionSession: @unchecked Sendable {
    private let pack: LoadedModelPack
    private var session: OpaquePointer?
    private let queue: DispatchQueue
    private let decoder = JSONDecoder()
    public let languageCode: String

    fileprivate init(pack: LoadedModelPack, session: OpaquePointer, queue: DispatchQueue) {
        self.pack = pack
        self.session = session
        self.queue = queue
        if let langPtr = tinyasr_session_lang(session) {
            self.languageCode = String(cString: langPtr)
        } else {
            self.languageCode = ""
        }
    }

    deinit {
        if let ptr = session {
            tinyasr_session_free(ptr)
            session = nil
        }
    }

    public func setContext(
        title: String?,
        description: String? = nil,
        caption: String? = nil,
        score: Float = 1.5
    ) {
        queue.sync {
            guard let ptr = self.session else { return }
            let t = title ?? ""
            let d = description ?? ""
            let c = caption ?? ""
            t.withCString { tPtr in
                d.withCString { dPtr in
                    c.withCString { cPtr in
                        tinyasr_session_set_context(ptr, tPtr, dPtr, cPtr, score)
                    }
                }
            }
        }
    }

    public func push(samples: [Float]) -> [TranscriptEvent] {
        guard !samples.isEmpty else { return [] }
        return queue.sync {
            guard let ptr = self.session else { return [] }
            return samples.withUnsafeBufferPointer { buf -> [TranscriptEvent] in
                guard let base = buf.baseAddress,
                      let raw = tinyasr_session_push(ptr, base, buf.count) else {
                    return []
                }
                return decodeEvents(raw)
            }
        }
    }

    public func finish() -> [TranscriptEvent] {
        queue.sync {
            guard let ptr = self.session else { return [] }
            guard let raw = tinyasr_session_finish(ptr) else { return [] }
            return decodeEvents(raw)
        }
    }

    public func close() {
        queue.sync {
            if let ptr = self.session {
                tinyasr_session_free(ptr)
                self.session = nil
            }
        }
    }

    private func decodeEvents(_ cString: UnsafePointer<CChar>) -> [TranscriptEvent] {
        let data = Data(bytes: cString, count: strlen(cString))
        return (try? decoder.decode([TranscriptEvent].self, from: data)) ?? []
    }
}

/// Chunked full-context file transcriber backed by `tinyasr_file`.
public final class FileRecognitionJob: @unchecked Sendable {
    private let pack: LoadedModelPack
    private var handle: OpaquePointer?
    private let queue: DispatchQueue
    private let decoder = JSONDecoder()
    public let languageCode: String

    fileprivate init(pack: LoadedModelPack, handle: OpaquePointer, queue: DispatchQueue) {
        self.pack = pack
        self.handle = handle
        self.queue = queue
        if let langPtr = tinyasr_file_lang(handle) {
            self.languageCode = String(cString: langPtr)
        } else {
            self.languageCode = ""
        }
    }

    deinit {
        if let ptr = handle {
            tinyasr_file_free(ptr)
            handle = nil
        }
    }

    public func setContext(
        title: String?,
        description: String? = nil,
        caption: String? = nil,
        score: Float = 1.5
    ) {
        queue.sync {
            guard let ptr = self.handle else { return }
            let t = title ?? ""
            let d = description ?? ""
            let c = caption ?? ""
            t.withCString { tPtr in
                d.withCString { dPtr in
                    c.withCString { cPtr in
                        tinyasr_file_set_context(ptr, tPtr, dPtr, cPtr, score)
                    }
                }
            }
        }
    }

    public func push(samples: [Float]) {
        guard !samples.isEmpty else { return }
        queue.sync {
            guard let ptr = self.handle else { return }
            samples.withUnsafeBufferPointer { buf in
                if let base = buf.baseAddress {
                    tinyasr_file_push(ptr, base, buf.count)
                }
            }
        }
    }

    public func drainNext() -> [[TimedWord]] {
        queue.sync {
            guard let ptr = self.handle else { return [] }
            var batches: [[TimedWord]] = []
            while let raw = tinyasr_file_next(ptr) {
                let data = Data(bytes: raw, count: strlen(raw))
                if let words = try? decoder.decode([TimedWord].self, from: data), !words.isEmpty {
                    batches.append(words)
                }
            }
            return batches
        }
    }

    public func finishAndDrain() -> [[TimedWord]] {
        queue.sync {
            guard let ptr = self.handle else { return [] }
            tinyasr_file_finish(ptr)
            var batches: [[TimedWord]] = []
            while let raw = tinyasr_file_next(ptr) {
                let data = Data(bytes: raw, count: strlen(raw))
                if let words = try? decoder.decode([TimedWord].self, from: data), !words.isEmpty {
                    batches.append(words)
                }
            }
            return batches
        }
    }

    public func progress() -> Float {
        queue.sync {
            guard let ptr = self.handle else { return 0 }
            return max(0, tinyasr_file_progress(ptr))
        }
    }

    public func position() -> Float {
        queue.sync {
            guard let ptr = self.handle else { return 0 }
            return max(0, tinyasr_file_position(ptr))
        }
    }

    public func close() {
        queue.sync {
            if let ptr = self.handle {
                tinyasr_file_free(ptr)
                self.handle = nil
            }
        }
    }
}

/// Manages an LRU cache (capacity 2) of loaded TinyASR model packs and spawns
/// live streaming sessions and file transcription jobs on high-QoS serial queues.
public final class TinyASREngine: @unchecked Sendable {
    public static let sampleRate: Double = 16_000.0
    private let maxCachedPacks: Int
    private let engineQueue = DispatchQueue(label: "com.tinyasr.studio.engine", qos: .userInitiated)
    private var cache: [String: LoadedModelPack] = [:]
    private var lruOrder: [String] = []
    private var loadedConfig: [String: (hasPara: Bool, threads: UInt32)] = [:]

    public init(maxCachedPacks: Int = 2) {
        self.maxCachedPacks = max(1, maxCachedPacks)
    }

    public static var libraryVersion: UInt32 {
        tinyasr_version()
    }

    public static var recommendedThreads: UInt32 {
        tinyasr_recommended_threads()
    }

    public func loadedPackIDs() -> [String] {
        engineQueue.sync { lruOrder }
    }

    public func loadPack(
        packID: String,
        modelURL: URL,
        vadURL: URL,
        paraURL: URL?,
        threads: UInt32 = 0
    ) async throws -> LoadedModelPack {
        let resolvedThreads = threads > 0 ? threads : tinyasr_recommended_threads()
        return try await withCheckedThrowingContinuation { continuation in
            engineQueue.async {
                if let cached = self.cache[packID],
                   let cfg = self.loadedConfig[packID],
                   cfg.hasPara == (paraURL != nil),
                   cfg.threads == resolvedThreads {
                    self.touchLRU(packID)
                    continuation.resume(returning: cached)
                    return
                }

                // Evict stale configuration before reloading.
                if self.cache[packID] != nil {
                    self.cache.removeValue(forKey: packID)
                    self.loadedConfig.removeValue(forKey: packID)
                    self.lruOrder.removeAll { $0 == packID }
                }

                var errBuf = [CChar](repeating: 0, count: 512)
                let ptrOpt = modelURL.path.withCString { asrPath in
                    vadURL.path.withCString { vadPath in
                        tinyasr_load_file(asrPath, vadPath, &errBuf, errBuf.count)
                    }
                }
                guard let ptr = ptrOpt else {
                    let msg = String(cString: errBuf)
                    continuation.resume(throwing: TinyASRError.loadFailed(msg.isEmpty ? "Unknown error" : msg))
                    return
                }

                var paraLoaded = false
                if let paraURL {
                    var paraErr = [CChar](repeating: 0, count: 512)
                    let ok = paraURL.path.withCString { paraPath in
                        tinyasr_set_para_file(ptr, paraPath, &paraErr, paraErr.count)
                    }
                    paraLoaded = (ok == 1)
                }

                tinyasr_enable_platform_parallel(ptr, resolvedThreads)

                let sessionQueue = DispatchQueue(label: "com.tinyasr.studio.asr.\(packID)", qos: .userInteractive)
                let loaded = LoadedModelPack(
                    packID: packID,
                    ptr: ptr,
                    hasParagraphModel: paraLoaded,
                    queue: sessionQueue
                )

                self.cache[packID] = loaded
                self.loadedConfig[packID] = (hasPara: paraLoaded, threads: resolvedThreads)
                self.touchLRU(packID)
                self.evictIfNeeded()
                continuation.resume(returning: loaded)
            }
        }
    }

    public func startLiveSession(
        pack: LoadedModelPack,
        languageCode: String,
        beam: UInt32 = 4,
        lowCPU: Bool = false
    ) async throws -> LiveRecognitionSession {
        let sessionQueue = DispatchQueue(label: "com.tinyasr.studio.live.\(UUID().uuidString)", qos: .userInteractive)
        return try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async {
                var errBuf = [CChar](repeating: 0, count: 512)
                let ptrOpt = languageCode.withCString { langPtr in
                    tinyasr_session_new(
                        pack.ptr,
                        langPtr,
                        tinyasr_monotonic_seconds,
                        beam,
                        lowCPU ? 1 : 0,
                        &errBuf,
                        errBuf.count
                    )
                }
                guard let ptr = ptrOpt else {
                    let msg = String(cString: errBuf)
                    continuation.resume(throwing: TinyASRError.sessionFailed(msg.isEmpty ? "Unknown error" : msg))
                    return
                }
                continuation.resume(returning: LiveRecognitionSession(pack: pack, session: ptr, queue: sessionQueue))
            }
        }
    }

    public func startFileJob(
        pack: LoadedModelPack,
        languageCode: String,
        beam: UInt32 = 4
    ) async throws -> FileRecognitionJob {
        let jobQueue = DispatchQueue(label: "com.tinyasr.studio.file.\(UUID().uuidString)", qos: .userInitiated)
        return try await withCheckedThrowingContinuation { continuation in
            jobQueue.async {
                var errBuf = [CChar](repeating: 0, count: 512)
                let ptrOpt = languageCode.withCString { langPtr in
                    tinyasr_file_new(pack.ptr, langPtr, beam, &errBuf, errBuf.count)
                }
                guard let ptr = ptrOpt else {
                    let msg = String(cString: errBuf)
                    continuation.resume(throwing: TinyASRError.fileJobFailed(msg.isEmpty ? "Unknown error" : msg))
                    return
                }
                continuation.resume(returning: FileRecognitionJob(pack: pack, handle: ptr, queue: jobQueue))
            }
        }
    }

    public func evictPack(packID: String) {
        engineQueue.async {
            self.cache.removeValue(forKey: packID)
            self.loadedConfig.removeValue(forKey: packID)
            self.lruOrder.removeAll { $0 == packID }
        }
    }

    private func touchLRU(_ packID: String) {
        lruOrder.removeAll { $0 == packID }
        lruOrder.append(packID)
    }

    private func evictIfNeeded() {
        while lruOrder.count > maxCachedPacks {
            let victim = lruOrder.removeFirst()
            cache.removeValue(forKey: victim)
            loadedConfig.removeValue(forKey: victim)
        }
    }
}
