import AVFoundation
import CoreMedia
import Foundation
import UniformTypeIdentifiers

/// Basic metadata about an audio or video file queued for transcription.
public struct MediaFileInfo: Identifiable, Hashable, Sendable {
    public var id: URL { url }
    public let url: URL
    public let fileName: String
    public let durationSeconds: Double
    public let isVideo: Bool
}

public enum MediaLoaderError: LocalizedError {
    case noAudioTrack
    case readerFailed(String)
    case unsupportedContainer(String)

    public var errorDescription: String? {
        switch self {
        case .noAudioTrack:
            return "This file does not contain a readable audio track."
        case .readerFailed(let reason):
            return "Failed to decode audio: \(reason)"
        case .unsupportedContainer(let ext):
            return "Unsupported container '.\(ext)'. Install ffmpeg (brew install ffmpeg) to decode Ogg/Opus/WebM/MKV files."
        }
    }
}

/// Decodes audio and video files to 16 kHz mono Float32 PCM chunks using `AVAssetReader`,
/// with an automatic `ffmpeg` subprocess fallback for formats such as `.ogg`/`.opus`/`.webm`.
public enum MediaFileLoader {
    public static let defaultChunkSamples = 80_000 // 5.0 seconds @ 16 kHz

    public static func inspect(url: URL) async throws -> MediaFileInfo {
        let asset = AVURLAsset(url: url)
        let ext = url.pathExtension.lowercased()
        let contentType = UTType(filenameExtension: ext)
        let isVideo = contentType?.conforms(to: .movie) == true || contentType?.conforms(to: .video) == true

        var durationSec: Double = 0
        if let duration = try? await asset.load(.duration), duration.isNumeric {
            durationSec = max(0, duration.seconds)
        }
        return MediaFileInfo(
            url: url,
            fileName: url.lastPathComponent,
            durationSeconds: durationSec,
            isVideo: isVideo
        )
    }

    /// Reads up to `maxSeconds` of audio for TinyLID language identification.
    public static func extractSampleForLID(url: URL, maxSeconds: Double = 60.0) async throws -> [Float] {
        let maxSamples = Int(maxSeconds * 16_000.0)
        var collected: [Float] = []
        collected.reserveCapacity(min(maxSamples, 16_000 * 30))

        try await streamPCM16k(url: url, chunkSamples: 32_000) { chunk in
            if collected.count >= maxSamples { return false }
            let remaining = maxSamples - collected.count
            if chunk.count <= remaining {
                collected.append(contentsOf: chunk)
                return collected.count < maxSamples
            } else {
                collected.append(contentsOf: chunk.prefix(remaining))
                return false
            }
        }
        return collected
    }

    /// Streams decoded 16 kHz mono Float32 PCM chunks to `onChunk`.
    /// Return `false` from `onChunk` to stop decoding early.
    public static func streamPCM16k(
        url: URL,
        chunkSamples: Int = defaultChunkSamples,
        onChunk: ([Float]) throws -> Bool
    ) async throws {
        var delivered = false
        do {
            try await streamWithAVFoundation(url: url, chunkSamples: chunkSamples) { chunk in
                delivered = true
                return try onChunk(chunk)
            }
        } catch let avError {
            // ffmpeg starts over at zero, which would repeat the audio already delivered.
            if delivered { throw avError }
            try Task.checkCancellation()
            if let ffmpegPath = findFFmpeg() {
                try streamWithFFmpeg(ffmpegPath: ffmpegPath, url: url, chunkSamples: chunkSamples, onChunk: onChunk)
            } else {
                let ext = url.pathExtension.lowercased()
                if ["ogg", "opus", "webm", "mkv", "oga", "flac"].contains(ext) {
                    throw MediaLoaderError.unsupportedContainer(ext)
                }
                throw avError
            }
        }
    }

    private static func streamWithAVFoundation(
        url: URL,
        chunkSamples: Int,
        onChunk: ([Float]) throws -> Bool
    ) async throws {
        let asset = AVURLAsset(url: url)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard let track = audioTracks.first else {
            throw MediaLoaderError.noAudioTrack
        }

        let reader = try AVAssetReader(asset: asset)
        let outputSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: outputSettings)
        output.alwaysCopiesSampleData = false

        guard reader.canAdd(output) else {
            throw MediaLoaderError.readerFailed("Cannot add audio output to asset reader.")
        }
        reader.add(output)

        guard reader.startReading() else {
            throw MediaLoaderError.readerFailed(reader.error?.localizedDescription ?? "Failed to start reading.")
        }
        defer {
            if reader.status == .reading {
                reader.cancelReading()
            }
        }

        var buffer: [Float] = []
        buffer.reserveCapacity(chunkSamples)

        while reader.status == .reading {
            try Task.checkCancellation()
            guard let sampleBuffer = output.copyNextSampleBuffer() else { break }
            guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { continue }

            var length = 0
            var dataPointer: UnsafeMutablePointer<CChar>?
            let status = CMBlockBufferGetDataPointer(
                blockBuffer,
                atOffset: 0,
                lengthAtOffsetOut: nil,
                totalLengthOut: &length,
                dataPointerOut: &dataPointer
            )
            guard status == kCMBlockBufferNoErr, let ptr = dataPointer, length > 0 else { continue }

            let floatCount = length / MemoryLayout<Float>.size
            let floats = UnsafeRawPointer(ptr).assumingMemoryBound(to: Float.self)
            buffer.append(contentsOf: UnsafeBufferPointer(start: floats, count: floatCount))

            while buffer.count >= chunkSamples {
                let slice = Array(buffer.prefix(chunkSamples))
                buffer.removeFirst(chunkSamples)
                if !(try onChunk(slice)) {
                    return
                }
            }
        }

        if reader.status == .failed {
            throw MediaLoaderError.readerFailed(reader.error?.localizedDescription ?? "Unknown AVAssetReader error.")
        }

        if !buffer.isEmpty {
            _ = try onChunk(buffer)
        }
    }

    private static func findFFmpeg() -> String? {
        let candidates = [
            "/opt/homebrew/bin/ffmpeg",
            "/usr/local/bin/ffmpeg",
            "/usr/bin/ffmpeg"
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private static func streamWithFFmpeg(
        ffmpegPath: String,
        url: URL,
        chunkSamples: Int,
        onChunk: ([Float]) throws -> Bool
    ) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: ffmpegPath)
        process.arguments = [
            "-v", "error",
            "-i", url.path,
            "-f", "f32le",
            "-acodec", "pcm_f32le",
            "-ac", "1",
            "-ar", "16000",
            "pipe:1"
        ]
        let stdout = Pipe()
        process.standardOutput = stdout
        // An undrained pipe would fill up and stall ffmpeg on a file with many decode errors.
        process.standardError = FileHandle.nullDevice

        try process.run()
        defer {
            if process.isRunning {
                process.terminate()
            }
        }

        let handle = stdout.fileHandleForReading
        let bytesPerChunk = chunkSamples * MemoryLayout<Float>.size
        var pending = Data()

        while true {
            try Task.checkCancellation()
            let data = handle.readData(ofLength: 65_536)
            if data.isEmpty { break }
            pending.append(data)

            while pending.count >= bytesPerChunk {
                let sliceData = pending.prefix(bytesPerChunk)
                pending.removeFirst(bytesPerChunk)
                let floats = sliceData.withUnsafeBytes { raw -> [Float] in
                    Array(raw.bindMemory(to: Float.self))
                }
                if !(try onChunk(floats)) {
                    process.terminate()
                    return
                }
            }
        }

        process.waitUntilExit()
        if process.terminationStatus != 0 {
            throw MediaLoaderError.readerFailed("ffmpeg exited with code \(process.terminationStatus)")
        }

        let alignedCount = (pending.count / MemoryLayout<Float>.size) * MemoryLayout<Float>.size
        if alignedCount > 0 {
            let floats = pending.prefix(alignedCount).withUnsafeBytes { raw -> [Float] in
                Array(raw.bindMemory(to: Float.self))
            }
            _ = try onChunk(floats)
        }
    }
}
