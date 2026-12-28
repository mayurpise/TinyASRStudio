import AVFoundation
import CoreAudio
import Foundation

/// Represents a macOS CoreAudio microphone input device.
public struct AudioInputDevice: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let audioDeviceID: AudioDeviceID?

    public static let systemDefault = AudioInputDevice(id: "", name: "System Default", audioDeviceID: nil)
}

/// Errors thrown while starting or reading from microphone capture.
public enum AudioCaptureError: LocalizedError {
    case noInputDevice
    case invalidFormat
    case converterCreationFailed
    case deviceSelectionFailed(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .noInputDevice:
            return "No microphone input device is available."
        case .invalidFormat:
            return "The selected microphone returned an unsupported audio format."
        case .converterCreationFailed:
            return "Unable to create a 16 kHz mono audio converter."
        case .deviceSelectionFailed(let status):
            return "Could not select the microphone (CoreAudio status \(status))."
        }
    }
}

/// Captures microphone audio via `AVAudioEngine` and converts it in real time
/// to 16 kHz mono Float32 PCM chunks suitable for TinyASR and TinyLID.
public final class AudioCaptureService: @unchecked Sendable {
    public var onPCMChunk: (([Float]) -> Void)?
    public var onLevelUpdate: ((Float) -> Void)?
    public var onError: ((Error) -> Void)?

    private let stateQueue = DispatchQueue(label: "com.tinyasr.studio.audio")
    private var engine: AVAudioEngine?
    private var configObserver: NSObjectProtocol?
    private var currentDeviceUID: String = ""
    private var smoothedLevel: Float = 0
    private var isRunning = false

    private let targetFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32,
        sampleRate: 16_000,
        channels: 1,
        interleaved: false
    )!

    public init() {}

    deinit {
        stop()
    }

    public var capturing: Bool {
        stateQueue.sync { isRunning }
    }

    /// Lists available audio input devices using CoreAudio.
    public static func availableInputDevices() -> [AudioInputDevice] {
        var devices: [AudioInputDevice] = [.systemDefault]

        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &propertyAddress,
            0,
            nil,
            &dataSize
        ) == noErr, dataSize > 0 else {
            return devices
        }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &propertyAddress,
            0,
            nil,
            &dataSize,
            &deviceIDs
        ) == noErr else {
            return devices
        }

        for deviceID in deviceIDs where hasInputChannels(deviceID) {
            if let uid = deviceStringProperty(deviceID, selector: kAudioDevicePropertyDeviceUID),
               let name = deviceStringProperty(deviceID, selector: kAudioDevicePropertyDeviceNameCFString) {
                devices.append(AudioInputDevice(id: uid, name: name, audioDeviceID: deviceID))
            }
        }
        return devices
    }

    public func start(deviceUID: String = "") throws {
        try stateQueue.sync {
            stopLocked()
            currentDeviceUID = deviceUID
            try startLocked(deviceUID: deviceUID)
        }
    }

    public func stop() {
        stateQueue.sync {
            stopLocked()
        }
    }

    private func startLocked(deviceUID: String) throws {
        let engine = AVAudioEngine()
        let inputNode = engine.inputNode

        if !deviceUID.isEmpty,
           let device = Self.availableInputDevices().first(where: { $0.id == deviceUID }),
           let devID = device.audioDeviceID,
           let audioUnit = inputNode.audioUnit {
            var id = devID
            let status = AudioUnitSetProperty(
                audioUnit,
                kAudioOutputUnitProperty_CurrentDevice,
                kAudioUnitScope_Global,
                0,
                &id,
                UInt32(MemoryLayout<AudioDeviceID>.size)
            )
            if status != noErr {
                throw AudioCaptureError.deviceSelectionFailed(status)
            }
        }

        let hwFormat = inputNode.outputFormat(forBus: 0)
        guard hwFormat.channelCount > 0, hwFormat.sampleRate > 0 else {
            throw AudioCaptureError.noInputDevice
        }

        guard let converter = AVAudioConverter(from: hwFormat, to: targetFormat) else {
            throw AudioCaptureError.converterCreationFailed
        }

        inputNode.removeTap(onBus: 0)
        let bufferSize = AVAudioFrameCount(max(512, Int(hwFormat.sampleRate * 0.08)))
        inputNode.installTap(onBus: 0, bufferSize: bufferSize, format: hwFormat) { [weak self] buffer, _ in
            guard let self else { return }
            self.process(buffer: buffer, converter: converter)
        }

        engine.prepare()
        try engine.start()

        self.engine = engine
        self.isRunning = true

        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            self.stateQueue.async {
                guard self.isRunning else { return }
                let uid = self.currentDeviceUID
                self.stopLocked()
                do {
                    try self.startLocked(deviceUID: uid)
                } catch {
                    self.onError?(error)
                }
            }
        }
    }

    private func stopLocked() {
        isRunning = false
        smoothedLevel = 0
        if let observer = configObserver {
            NotificationCenter.default.removeObserver(observer)
            configObserver = nil
        }
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            self.engine = nil
        }
        onLevelUpdate?(0)
    }

    private func process(buffer: AVAudioPCMBuffer, converter: AVAudioConverter) {
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let outputCapacity = AVAudioFrameCount(ceil(Double(buffer.frameLength) * ratio)) + 16
        guard let outputBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: outputCapacity) else {
            return
        }

        var hasSuppliedInput = false
        var conversionError: NSError?
        let status = converter.convert(to: outputBuffer, error: &conversionError) { _, outStatus in
            if hasSuppliedInput {
                outStatus.pointee = .noDataNow
                return nil
            }
            hasSuppliedInput = true
            outStatus.pointee = .haveData
            return buffer
        }

        guard status != .error,
              conversionError == nil,
              outputBuffer.frameLength > 0,
              let channelData = outputBuffer.floatChannelData?[0] else {
            return
        }

        let count = Int(outputBuffer.frameLength)
        let samples = Array(UnsafeBufferPointer(start: channelData, count: count))

        // Compute normalized RMS level for the waveform visualization.
        var sumSquares: Float = 0
        for sample in samples {
            sumSquares += sample * sample
        }
        let rms = sqrt(sumSquares / Float(max(1, count)))
        let db = 20 * log10(max(rms, 1e-5))
        let normalized = max(0, min(1, (db + 55) / 45))
        smoothedLevel = smoothedLevel * 0.65 + normalized * 0.35

        onLevelUpdate?(smoothedLevel)
        onPCMChunk?(samples)
    }

    private static func hasInputChannels(_ deviceID: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return false
        }
        let raw = UnsafeMutableRawPointer.allocate(
            byteCount: Int(dataSize),
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { raw.deallocate() }

        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, raw) == noErr else {
            return false
        }
        let bufferList = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return bufferList.reduce(0) { $0 + Int($1.mNumberChannels) } > 0
    }

    private static func deviceStringProperty(_ deviceID: AudioDeviceID, selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var unmanaged: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &unmanaged) == noErr,
              let cfStr = unmanaged?.takeRetainedValue() else {
            return nil
        }
        return cfStr as String
    }
}
