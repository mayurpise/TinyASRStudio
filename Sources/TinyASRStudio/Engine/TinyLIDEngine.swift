import CTinyASR
import Foundation

/// Spoken language identification prediction returned by `TinyLIDEngine`.
public struct LIDPrediction: Identifiable, Equatable, Sendable {
    public var id: String { code }
    public let code: String
    public let probability: Float

    public init(code: String, probability: Float) {
        self.code = code
        self.probability = probability
    }
}

/// Result of running TinyLID on a slice of 16 kHz mono audio.
public struct LIDResult: Equatable, Sendable {
    public let speechSeconds: Double
    public let predictions: [LIDPrediction]

    public var top: LIDPrediction? { predictions.first }
}

/// Thread-safe wrapper around `TinylidModel` running on its own high-QoS queue
/// so spoken language detection never blocks live ASR recognition.
public final class TinyLIDEngine: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.tinyasr.studio.tinylid", qos: .userInitiated)
    private var model: OpaquePointer?
    private var hasVAD = false
    private var languageCodes: [String] = []
    private let loadedLock = NSLock()
    private var loaded = false

    public init() {}

    deinit {
        if let ptr = model {
            tinylid_free(ptr)
            model = nil
        }
    }

    /// Read for every audio chunk on the main thread, so it must not wait for a detection on `queue`.
    public var isLoaded: Bool {
        loadedLock.withLock { loaded }
    }

    public func load(modelURL: URL, vadURL: URL?, threads: UInt32 = 0) async throws {
        let resolvedThreads = threads > 0 ? threads : tinyasr_recommended_threads()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    let modelData = try Data(contentsOf: modelURL)
                    let loadedOpt = modelData.withUnsafeBytes { raw -> OpaquePointer? in
                        guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return nil }
                        return tinylid_load(base, raw.count)
                    }
                    guard let newModel = loadedOpt else {
                        throw TinyASRError.loadFailed("Invalid TinyLID model file at \(modelURL.lastPathComponent)")
                    }

                    var vadAttached = false
                    if let vadURL, let vadData = try? Data(contentsOf: vadURL), !vadData.isEmpty {
                        let rc = vadData.withUnsafeBytes { raw -> Int32 in
                            guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return -1 }
                            return tinylid_set_vad(newModel, base, raw.count)
                        }
                        vadAttached = (rc == 0)
                    }

                    tinylid_enable_platform_parallel(newModel, resolvedThreads)

                    let count = tinylid_num_languages(newModel)
                    var codes: [String] = []
                    codes.reserveCapacity(Int(count))
                    for i in 0..<count {
                        if let ptr = tinylid_language(newModel, i) {
                            codes.append(String(cString: ptr))
                        }
                    }

                    if let old = self.model {
                        tinylid_free(old)
                    }
                    self.model = newModel
                    self.hasVAD = vadAttached
                    self.languageCodes = codes
                    self.loadedLock.withLock { self.loaded = true }
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Detects the most likely language among `candidates` using `tinylid_detect`.
    /// Passing an empty `candidates` array searches all languages TinyLID knows.
    public func detect(pcm16k: [Float], candidates: [String]) async -> LIDPrediction? {
        guard !pcm16k.isEmpty else { return nil }
        return await withCheckedContinuation { continuation in
            queue.async {
                guard let ptr = self.model else {
                    continuation.resume(returning: nil)
                    return
                }
                let joined = candidates.joined(separator: ",")
                var outLang = [CChar](repeating: 0, count: 32)
                var outProb: Float = 0

                let rc = pcm16k.withUnsafeBufferPointer { pcmBuf -> Int32 in
                    guard let base = pcmBuf.baseAddress else { return -1 }
                    return joined.withCString { candPtr in
                        tinylid_detect(ptr, base, pcmBuf.count, candPtr, &outLang, outLang.count, &outProb)
                    }
                }
                if rc == 1 {
                    let code = String(cString: outLang)
                    if !code.isEmpty {
                        continuation.resume(returning: LIDPrediction(code: code, probability: outProb))
                        return
                    }
                }
                continuation.resume(returning: nil)
            }
        }
    }

    /// Extracts VAD speech segments (when Silero VAD is attached) and returns top-K
    /// language probabilities across all TinyLID classes.
    public func predictTop(pcm16k: [Float], topK: Int = 5) async -> LIDResult {
        guard !pcm16k.isEmpty else {
            return LIDResult(speechSeconds: 0, predictions: [])
        }
        return await withCheckedContinuation { continuation in
            queue.async {
                guard let ptr = self.model, !self.languageCodes.isEmpty else {
                    continuation.resume(returning: LIDResult(speechSeconds: 0, predictions: []))
                    return
                }

                let speechAudio: [Float]
                if self.hasVAD {
                    var extracted = [Float](repeating: 0, count: pcm16k.count)
                    let written = pcm16k.withUnsafeBufferPointer { inBuf -> Int64 in
                        extracted.withUnsafeMutableBufferPointer { outBuf -> Int64 in
                            guard let inBase = inBuf.baseAddress, let outBase = outBuf.baseAddress else {
                                return -1
                            }
                            return tinylid_speech(ptr, inBase, inBuf.count, outBase)
                        }
                    }
                    if written < 0 {
                        speechAudio = pcm16k
                    } else if written == 0 {
                        continuation.resume(returning: LIDResult(speechSeconds: 0, predictions: []))
                        return
                    } else {
                        speechAudio = Array(extracted.prefix(Int(written)))
                    }
                } else {
                    speechAudio = pcm16k
                }

                let speechSeconds = Double(speechAudio.count) / 16_000.0
                var probs = [Float](repeating: 0, count: self.languageCodes.count)
                let rc = speechAudio.withUnsafeBufferPointer { buf -> Int32 in
                    probs.withUnsafeMutableBufferPointer { outBuf -> Int32 in
                        guard let inBase = buf.baseAddress, let outBase = outBuf.baseAddress else {
                            return -1
                        }
                        return tinylid_predict_parallel(ptr, inBase, buf.count, 16_000, 0, outBase)
                    }
                }
                guard rc == 0 else {
                    continuation.resume(returning: LIDResult(speechSeconds: speechSeconds, predictions: []))
                    return
                }

                let ranked = zip(self.languageCodes, probs)
                    .map { LIDPrediction(code: $0.0, probability: $0.1) }
                    .sorted { $0.probability > $1.probability }
                    .prefix(max(1, topK))

                continuation.resume(returning: LIDResult(speechSeconds: speechSeconds, predictions: Array(ranked)))
            }
        }
    }
}
