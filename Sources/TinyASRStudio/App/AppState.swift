import AppKit
import Combine
import Foundation

/// Sidebar navigation tabs inside the main Studio window.
public enum StudioTab: String, CaseIterable, Identifiable, Sendable {
    case liveStudio
    case fileTranscriber
    case history
    case models

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .liveStudio: return "Live Studio"
        case .fileTranscriber: return "File Transcriber"
        case .history: return "History"
        case .models: return "Models"
        }
    }

    public var systemImage: String {
        switch self {
        case .liveStudio: return "waveform"
        case .fileTranscriber: return "doc.badge.plus"
        case .history: return "clock.arrow.circlepath"
        case .models: return "square.and.arrow.down"
        }
    }
}

/// High-level state of live dictation / HUD.
public enum DictationPhase: Equatable, Sendable {
    case idle
    case preparing
    case listening
    case finishing
    case completed(String)
    case error(String)
}

/// State of a single file in the File Transcriber queue.
public struct FileTranscriptionItem: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let info: MediaFileInfo
    public var status: Status
    public var progress: Double
    public var decodedSeconds: Double
    public var realtimeFactor: Double?
    public var languageCode: String
    public var detectedPredictions: [LIDPrediction]
    public var words: [TimedWord]
    public var missingPack: LanguagePack?
    public var errorMessage: String?

    public enum Status: Equatable, Sendable {
        case queued
        case detectingLanguage
        case transcribing
        case completed
        case needsModelPack
        case failed
    }

    public init(
        id: UUID = UUID(),
        info: MediaFileInfo,
        status: Status = .queued,
        progress: Double = 0,
        decodedSeconds: Double = 0,
        realtimeFactor: Double? = nil,
        languageCode: String = "",
        detectedPredictions: [LIDPrediction] = [],
        words: [TimedWord] = [],
        missingPack: LanguagePack? = nil,
        errorMessage: String? = nil
    ) {
        self.id = id
        self.info = info
        self.status = status
        self.progress = progress
        self.decodedSeconds = decodedSeconds
        self.realtimeFactor = realtimeFactor
        self.languageCode = languageCode
        self.detectedPredictions = detectedPredictions
        self.words = words
        self.missingPack = missingPack
        self.errorMessage = errorMessage
    }

    public var plainText: String {
        WordJoiner.join(words)
    }

    public func toRecord() -> TranscriptRecord {
        TranscriptRecord(
            title: info.fileName,
            source: .audioFile,
            languageCode: languageCode.isEmpty ? "en" : languageCode,
            durationSeconds: max(info.durationSeconds, decodedSeconds),
            words: words,
            mediaFilePath: info.url.path,
            realtimeFactor: realtimeFactor
        )
    }
}

/// Central `@MainActor` coordinator connecting global hotkeys, audio capture,
/// TinyASR / TinyLID engines, model management, floating HUD, clipboard injection, and UI.
@MainActor
public final class AppState: ObservableObject {
    public var settings = AppSettings()
    public let modelManager = ModelManager()
    public let asrEngine = TinyASREngine(maxCachedPacks: 2)
    public let lidEngine = TinyLIDEngine()
    public let audioCapture = AudioCaptureService()
    public let hotkeyService = GlobalHotkeyService()
    public let historyStore = HistoryStore()
    public let permissions = PermissionsService()
    public private(set) lazy var hudController = FloatingHUDController(appState: self)

    @Published public var selectedTab: StudioTab = .liveStudio
    @Published public var showOnboarding: Bool = false

    // Live dictation / studio state
    @Published public var dictationPhase: DictationPhase = .idle
    @Published public var activeCaptureMode: CaptureMode?
    @Published public var audioLevel: Float = 0
    @Published public var activeLanguageCode: String = "en"
    @Published public var loadedPackIDs: [String] = []
    @Published public var committedWords: [TimedWord] = []
    @Published public var openWords: [TimedWord] = []
    @Published public var tailWords: [TimedWord] = []
    @Published public var lidPredictions: [LIDPrediction] = []
    @Published public var lidSpeechSeconds: Double = 0
    @Published public var sessionElapsedSeconds: Double = 0
    @Published public var statusBanner: String?

    // File transcriber state
    @Published public var fileQueue: [FileTranscriptionItem] = []
    @Published public var selectedFileID: UUID?
    @Published public var isTranscribingFile: Bool = false

    public enum CaptureMode: Equatable, Sendable {
        case globalDictation
        case studioLive
    }

    private var activeSession: LiveRecognitionSession?
    private var captureRouter: LiveAudioRouter<LiveRecognitionSession>?
    /// Identifies the current start; stop and cancel replace it so a start still loading gives up.
    private var captureToken = UUID()
    private var targetAppName: String?
    private var sessionStartTime: Date?
    private var elapsedTimer: Timer?
    private var dismissHUDTask: Task<Void, Never>?
    private var fileTask: Task<Void, Never>?
    private var transcribingFileID: UUID?
    private var cancellables = Set<AnyCancellable>()

    // Live TinyLID buffering & replay state (matching dkaraush/tinyasr web/index.html thresholds)
    private let maxLIDSamples = 25 * 16_000
    private var accumulatedSampleCount: Int = 0
    private var lidStepIndex: Int = 0
    private var lidBusy: Bool = false
    private let lidSchedule: [(speechSec: Double, minProb: Float)] = [
        (1.0, 0.85),
        (2.0, 0.75),
        (5.0, 0.60),
        (10.0, 0.60)
    ]
    private var hotkeyHeldForDictation = false

    public init() {
        applyDockPolicy()
        setupBindings()
        configureHotkeys()
        if !settings.hasCompletedOnboarding || !modelManager.coreAssetsReady || !modelManager.hasAnyPackInstalled {
            showOnboarding = true
        }
        Task {
            await preloadLIDIfAvailable()
        }
    }

    public var isRecording: Bool {
        activeCaptureMode != nil && (dictationPhase == .listening || dictationPhase == .preparing)
    }

    public var liveDisplayText: (committedText: String, openText: String, tailText: String) {
        WordJoiner.joinLive(committed: committedWords, open: openWords, tail: tailWords)
    }

    private func setupBindings() {
        settings.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        historyStore.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        permissions.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        // @Published emits before the property changes; hop to the next turn so the sinks read the new value.
        settings.$hotkeyPreset
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.configureHotkeys() }
            .store(in: &cancellables)

        settings.$rightOptionPTT
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.configureHotkeys() }
            .store(in: &cancellables)

        settings.$showDockIcon
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.applyDockPolicy() }
            .store(in: &cancellables)

        modelManager.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        modelManager.$installedCoreAssets
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor in
                    await self?.preloadLIDIfAvailable()
                }
            }
            .store(in: &cancellables)
    }

    public func applyDockPolicy() {
        let policy: NSApplication.ActivationPolicy = settings.showDockIcon ? .regular : .accessory
        NSApp.setActivationPolicy(policy)
    }

    public func configureHotkeys() {
        hotkeyService.onPress = { [weak self] in
            guard let self else { return }
            if self.settings.triggerMode == .pushToTalk {
                self.beginHold()
            } else {
                self.toggleDictation()
            }
        }
        hotkeyService.onRelease = { [weak self] in
            guard let self, self.settings.triggerMode == .pushToTalk else { return }
            self.endHold()
        }
        // Right Option is always push-to-talk, whatever the shortcut's trigger mode.
        hotkeyService.onRightOptionPress = { [weak self] in
            self?.beginHold()
        }
        hotkeyService.onRightOptionRelease = { [weak self] in
            self?.endHold()
        }
        if !hotkeyService.register(preset: settings.hotkeyPreset, enableRightOptionPTT: settings.rightOptionPTT) {
            statusBanner = "The shortcut \(settings.hotkeyPreset.displayLabel) could not be registered. Another app may be using it; choose a different one in Settings."
        }
    }

    private func beginHold() {
        guard !hotkeyHeldForDictation else { return }
        hotkeyHeldForDictation = true
        Task {
            guard hotkeyHeldForDictation else { return }
            await startRecording(mode: .globalDictation)
        }
    }

    private func endHold() {
        guard hotkeyHeldForDictation else { return }
        hotkeyHeldForDictation = false
        if activeCaptureMode == .globalDictation {
            Task { await stopRecording() }
        } else if activeCaptureMode == nil {
            // The start may still be waiting for the microphone prompt.
            captureToken = UUID()
        }
    }

    public func toggleDictation() {
        Task {
            if activeCaptureMode == .globalDictation {
                await stopRecording()
            } else if activeCaptureMode == nil {
                await startRecording(mode: .globalDictation)
            }
        }
    }

    public func toggleStudioRecording() {
        Task {
            if activeCaptureMode == .studioLive {
                await stopRecording()
            } else if activeCaptureMode == nil {
                await startRecording(mode: .studioLive)
            }
        }
    }

    public func preloadLIDIfAvailable() async {
        guard !lidEngine.isLoaded,
              modelManager.isInstalled(.tinyLID) else { return }
        let lidURL = modelManager.coreAssetURL(.tinyLID)
        let vadURL = modelManager.isInstalled(.sileroVAD) ? modelManager.coreAssetURL(.sileroVAD) : nil
        let threads = UInt32(max(0, settings.threadCount))
        do {
            try await lidEngine.load(modelURL: lidURL, vadURL: vadURL, threads: threads)
        } catch {
            statusBanner = "Language detection is unavailable. \(error.localizedDescription)"
        }
    }

    public func clearLiveTranscript() {
        guard activeCaptureMode == nil else { return }
        committedWords = []
        openWords = []
        tailWords = []
        lidPredictions = []
        lidSpeechSeconds = 0
        sessionElapsedSeconds = 0
        dictationPhase = .idle
        statusBanner = nil
    }

    public func startRecording(mode: CaptureMode) async {
        guard activeCaptureMode == nil else { return }
        let token = UUID()
        captureToken = token
        dismissHUDTask?.cancel()
        permissions.refresh()

        guard modelManager.coreAssetsReady, modelManager.hasAnyPackInstalled else {
            showOnboarding = true
            statusBanner = "Download Silero VAD and at least one language pack to start."
            return
        }

        if !permissions.microphoneGranted {
            let granted = await permissions.requestMicrophoneAccess()
            guard captureToken == token else { return }
            guard granted else {
                dictationPhase = .error("Microphone permission required")
                statusBanner = "Microphone permission required. Enable it in System Settings."
                if mode == .globalDictation {
                    hudController.show(position: settings.hudPosition)
                    scheduleHUDDismiss(after: 2.2)
                }
                return
            }
        }

        guard let (pack, langCode) = resolveStartPackAndLanguage() else {
            dictationPhase = .error("No installed language pack")
            statusBanner = "Install a language pack in Models first."
            return
        }

        if mode == .globalDictation {
            let frontApp = TextInjectionService.frontmostAppInfo()
            targetAppName = (frontApp.bundleID == Bundle.main.bundleIdentifier) ? nil : frontApp.name
            hudController.show(position: settings.hudPosition)
        } else {
            targetAppName = nil
        }

        activeCaptureMode = mode
        dictationPhase = .preparing
        committedWords = []
        openWords = []
        tailWords = []
        lidPredictions = []
        lidSpeechSeconds = 0
        sessionElapsedSeconds = 0
        accumulatedSampleCount = 0
        lidStepIndex = 0
        lidBusy = false
        captureRouter = nil
        activeLanguageCode = langCode
        statusBanner = nil

        do {
            let loadedPack = try await loadModelPack(pack)
            guard captureToken == token else { return }
            let session = try await asrEngine.startLiveSession(
                pack: loadedPack,
                languageCode: langCode,
                beam: UInt32(max(1, min(8, settings.beamWidth))),
                lowCPU: settings.lowCPUMode
            )
            guard captureToken == token else {
                session.close()
                return
            }
            applyContextBias(to: session)
            activeSession = session
            let router = LiveAudioRouter(session: session, keepsAudio: settings.isAutoDetect)
            captureRouter = router

            audioCapture.onLevelUpdate = { [weak self] level in
                Task { @MainActor in
                    self?.audioLevel = level
                }
            }
            audioCapture.onError = { [weak self] error in
                Task { @MainActor in
                    self?.handleCaptureError(error)
                }
            }
            bindAudioChunkCallback(to: router)

            try audioCapture.start(deviceUID: settings.selectedAudioDeviceUID)
            dictationPhase = .listening
            sessionStartTime = Date()
            startElapsedTimer()
            playFeedbackSound(named: "Tink")

            if settings.isAutoDetect {
                await preloadLIDIfAvailable()
            }
        } catch {
            guard captureToken == token else { return }
            activeCaptureMode = nil
            activeSession?.close()
            activeSession = nil
            audioCapture.stop()
            dictationPhase = .error(error.localizedDescription)
            statusBanner = error.localizedDescription
            if mode == .globalDictation {
                scheduleHUDDismiss(after: 2.5)
            }
        }
    }

    public func stopRecording() async {
        guard let mode = activeCaptureMode, dictationPhase != .finishing else { return }
        captureToken = UUID()
        dictationPhase = .finishing
        stopElapsedTimer()
        audioCapture.onPCMChunk = nil
        audioCapture.onLevelUpdate = nil
        audioCapture.stop()
        audioLevel = 0
        playFeedbackSound(named: "Pop")

        let sessionToFinish = activeSession
        activeSession = nil

        if let sessionToFinish {
            let router = captureRouter
            let events = await Task.detached(priority: .userInitiated) {
                router?.drain()
                let ev = sessionToFinish.finish()
                sessionToFinish.close()
                return ev
            }.value
            apply(events: events)
        }

        let duration = sessionStartTime.map { Date().timeIntervalSince($0) } ?? sessionElapsedSeconds
        sessionStartTime = nil

        let finalWords = committedWords + openWords + tailWords
        openWords = []
        tailWords = []
        let finalText = WordJoiner.join(finalWords).trimmingCharacters(in: .whitespacesAndNewlines)

        activeCaptureMode = nil

        if !finalText.isEmpty {
            let recordTitle: String
            if mode == .globalDictation, let app = targetAppName {
                recordTitle = "Dictation in \(app)"
            } else if mode == .globalDictation {
                recordTitle = "Quick Dictation"
            } else {
                recordTitle = String(finalText.prefix(48))
            }

            let record = TranscriptRecord(
                title: recordTitle,
                source: mode == .globalDictation ? .dictation : .liveStudio,
                languageCode: activeLanguageCode,
                durationSeconds: duration,
                words: finalWords,
                plainText: finalText,
                sourceAppName: targetAppName
            )
            let saved = historyStore.add(record)

            if mode == .globalDictation {
                let outcome = await TextInjectionService.pasteText(
                    finalText,
                    restoreClipboard: settings.restoreClipboard,
                    autoPaste: settings.autoPasteEnabled
                )
                // A new recording may have started while pasting; its phase and HUD win.
                guard activeCaptureMode == nil else { return }
                switch outcome {
                case .pasted:
                    dictationPhase = .completed("Pasted ✓")
                case .copiedAccessibilityMissing:
                    dictationPhase = .completed("Copied ✓ (enable Accessibility to auto-paste)")
                case .copiedOnly:
                    dictationPhase = .completed("Copied ✓")
                }
                scheduleHUDDismiss(after: 1.2)
            } else {
                dictationPhase = .idle
                statusBanner = saved ? "Saved to History (\(record.wordCount) words)." : historyStore.lastError
            }
        } else {
            dictationPhase = .idle
            if mode == .globalDictation {
                hudController.hide()
            }
        }
    }

    public func cancelRecording() {
        captureToken = UUID()
        guard let mode = activeCaptureMode else {
            hudController.hide()
            return
        }
        stopElapsedTimer()
        audioCapture.onPCMChunk = nil
        audioCapture.onLevelUpdate = nil
        audioCapture.stop()
        audioLevel = 0
        activeSession?.close()
        activeSession = nil
        activeCaptureMode = nil
        sessionStartTime = nil
        committedWords = []
        openWords = []
        tailWords = []
        dictationPhase = .idle
        if mode == .globalDictation {
            hudController.hide()
        }
    }

    private func bindAudioChunkCallback(to router: LiveAudioRouter<LiveRecognitionSession>) {
        audioCapture.onPCMChunk = { [weak self] chunk in
            router.receive(chunk) { session in
                let events = session.push(samples: chunk)
                Task { @MainActor [weak self] in
                    guard let self, self.activeCaptureMode != nil, self.captureRouter === router else { return }
                    // After a language switch, the replay already covers what the old session heard.
                    if router.session === session {
                        self.apply(events: events)
                    }
                    self.recordChunkForLID(sampleCount: chunk.count, router: router)
                }
            }
        }
    }

    private func recordChunkForLID(sampleCount: Int, router: LiveAudioRouter<LiveRecognitionSession>) {
        accumulatedSampleCount += sampleCount
        guard !lidBusy else { return }
        // Detection hears the first 25 seconds at most. Once it can no longer switch the language,
        // the replay audio is released, and detection stays off because that audio is gone.
        guard settings.isAutoDetect,
              lidStepIndex < lidSchedule.count,
              lidEngine.isLoaded || accumulatedSampleCount < maxLIDSamples else {
            lidStepIndex = lidSchedule.count
            router.stopKeepingAudio()
            return
        }
        guard lidEngine.isLoaded else { return }
        let step = lidSchedule[lidStepIndex]
        let minRawSamples = Int(step.speechSec * 16_000)
        guard accumulatedSampleCount >= minRawSamples else { return }

        lidBusy = true
        let snapshot = Array(router.keptChunks.flatMap { $0 }.prefix(maxLIDSamples))
        let candidates = ModelCatalog.detectionCandidates(
            installedCodes: modelManager.installedLanguageCodes(),
            preferredVariants: settings.preferredVariants
        )

        Task { [weak self] in
            guard let self else { return }
            let topResult = await self.lidEngine.predictTop(pcm16k: snapshot, topK: 5)
            guard self.captureRouter === router else { return }
            guard topResult.speechSeconds >= step.speechSec else {
                if snapshot.count >= self.maxLIDSamples {
                    self.lidStepIndex = self.lidSchedule.count
                }
                self.lidBusy = false
                return
            }

            self.lidSpeechSeconds = topResult.speechSeconds
            self.lidPredictions = topResult.predictions
            self.lidStepIndex += 1

            let candidate = await self.lidEngine.detect(pcm16k: snapshot, candidates: candidates)
            guard self.captureRouter === router else { return }
            if let candidate,
               candidate.probability >= step.minProb,
               let resolved = ModelCatalog.resolvePack(
                   forLanguageCode: candidate.code,
                   installedPackIDs: self.modelManager.installedPacks,
                   preferredVariants: self.settings.preferredVariants
               ),
               self.modelManager.isInstalled(resolved.pack),
               resolved.languageCode.lowercased() != self.activeLanguageCode.lowercased(),
               self.activeCaptureMode != nil {
                await self.switchLiveSession(to: resolved.pack, languageCode: resolved.languageCode, router: router)
                guard self.captureRouter === router else { return }
            }
            self.lidBusy = false
        }
    }

    private func switchLiveSession(
        to pack: LanguagePack,
        languageCode: String,
        router: LiveAudioRouter<LiveRecognitionSession>
    ) async {
        // Stop, cancel and a new recording all replace the active session, which makes this switch stale.
        guard let previous = activeSession else { return }
        do {
            let loadedPack = try await loadModelPack(pack)
            let newSession = try await asrEngine.startLiveSession(
                pack: loadedPack,
                languageCode: languageCode,
                beam: UInt32(max(1, min(8, settings.beamWidth))),
                lowCPU: settings.lowCPUMode
            )
            applyContextBias(to: newSession)

            var replayedEvents: [TranscriptEvent] = []
            var replayedCount = 0
            while true {
                guard activeSession === previous else {
                    newSession.close()
                    return
                }
                let pending = router.handOff(to: newSession, after: replayedCount)
                if pending.isEmpty { break }
                replayedEvents += await Task.detached(priority: .userInitiated) {
                    pending.flatMap { newSession.push(samples: $0) }
                }.value
                replayedCount += pending.count
            }

            activeSession = newSession
            previous.close()

            activeLanguageCode = languageCode
            settings.lastDetectedLanguage = languageCode
            committedWords = []
            openWords = []
            tailWords = []
            apply(events: replayedEvents)
        } catch {
            // The existing session keeps running.
            if activeSession === previous {
                statusBanner = "Could not switch to \(LanguageDisplayInfo.englishName(for: languageCode)). \(error.localizedDescription)"
            }
        }
    }

    private func apply(events: [TranscriptEvent]) {
        for event in events {
            switch event {
            case .commit(let words):
                committedWords.append(contentsOf: words)
                openWords = []
                tailWords = []
            case .replace(let words):
                committedWords = words
                openWords = []
                tailWords = []
            case .partial(let open, let tail):
                openWords = open
                tailWords = tail
            case .eou:
                break
            }
        }
    }

    private func applyContextBias(to session: LiveRecognitionSession) {
        let title = settings.biasWithActiveApp ? targetAppName : nil
        let vocab = settings.customVocabulary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (title?.isEmpty == false) || !vocab.isEmpty else { return }
        session.setContext(title: title, description: vocab.isEmpty ? nil : vocab, caption: nil, score: 1.5)
    }

    private func resolveStartPackAndLanguage() -> (LanguagePack, String)? {
        let installed = modelManager.installedPacks
        if settings.isAutoDetect {
            if let resolved = ModelCatalog.resolvePack(
                forLanguageCode: settings.lastDetectedLanguage,
                installedPackIDs: installed,
                preferredVariants: settings.preferredVariants
            ), installed.contains(resolved.pack.id) {
                return resolved
            }
        } else {
            if let resolved = ModelCatalog.resolvePack(
                forLanguageCode: settings.selectedLanguageMode,
                installedPackIDs: installed
            ), installed.contains(resolved.pack.id) {
                return resolved
            }
        }
        // Fallback to first installed pack & its first language.
        if let firstPack = ModelCatalog.allPacks.first(where: { installed.contains($0.id) }),
           let firstLang = firstPack.languages.first {
            return (firstPack, firstLang)
        }
        return nil
    }

    private func loadModelPack(_ pack: LanguagePack) async throws -> LoadedModelPack {
        let modelURL = modelManager.localURL(forPack: pack)
        let vadURL = modelManager.coreAssetURL(.sileroVAD)
        let paraURL: URL? = (settings.autoParagraphs && modelManager.isInstalled(.tinyPar))
            ? modelManager.coreAssetURL(.tinyPar)
            : nil
        let threads = UInt32(max(0, settings.threadCount))
        let loaded = try await asrEngine.loadPack(
            packID: pack.id,
            modelURL: modelURL,
            vadURL: vadURL,
            paraURL: paraURL,
            threads: threads
        )
        loadedPackIDs = asrEngine.loadedPackIDs()
        if let reason = loaded.paragraphModelError {
            statusBanner = "Automatic paragraphs are unavailable. \(reason)"
        }
        return loaded
    }

    // MARK: - File Transcription Queue

    public func enqueueFiles(_ urls: [URL]) {
        selectedTab = .fileTranscriber
        Task {
            for url in urls {
                guard let info = try? await MediaFileLoader.inspect(url: url) else { continue }
                if fileQueue.contains(where: { $0.info.url == url }) { continue }
                let item = FileTranscriptionItem(info: info)
                fileQueue.append(item)
                if selectedFileID == nil {
                    selectedFileID = item.id
                }
            }
            if !isTranscribingFile {
                await processNextQueuedFile()
            }
        }
    }

    public func retryFile(id: UUID) {
        guard let idx = fileQueue.firstIndex(where: { $0.id == id }) else { return }
        fileQueue[idx].status = .queued
        fileQueue[idx].errorMessage = nil
        fileQueue[idx].missingPack = nil
        fileQueue[idx].words = []
        fileQueue[idx].progress = 0
        if !isTranscribingFile {
            Task { await processNextQueuedFile() }
        }
    }

    public func removeFile(id: UUID) {
        if id == transcribingFileID {
            fileTask?.cancel()
        }
        fileQueue.removeAll { $0.id == id }
        if selectedFileID == id {
            selectedFileID = fileQueue.first?.id
        }
    }

    public func downloadMissingPackAndRetry(itemID: UUID, pack: LanguagePack) {
        Task {
            do {
                try await modelManager.downloadPack(pack)
                retryFile(id: itemID)
            } catch let error as URLError where error.code == .cancelled {
                // Cancelled in Models: the item keeps offering the download.
            } catch {
                updateFile(id: itemID) {
                    $0.status = .failed
                    $0.errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func processNextQueuedFile() async {
        // Two retries can arrive together when they waited for the same download.
        guard !isTranscribingFile else { return }
        guard let idx = fileQueue.firstIndex(where: { $0.status == .queued }) else {
            isTranscribingFile = false
            return
        }
        isTranscribingFile = true
        let itemID = fileQueue[idx].id
        transcribingFileID = itemID
        let itemURL = fileQueue[idx].info.url
        let fileName = fileQueue[idx].info.fileName
        let expectedDuration = fileQueue[idx].info.durationSeconds

        fileTask = Task { [weak self] in
            guard let self else { return }
            defer {
                Task { @MainActor [weak self] in
                    self?.isTranscribingFile = false
                    await self?.processNextQueuedFile()
                }
            }

            do {
                if !self.modelManager.coreAssetsReady {
                    try await self.modelManager.ensureCoreAssetsDownloaded()
                }

                var targetPackAndLang: (LanguagePack, String)?
                if self.settings.isAutoDetect {
                    self.updateFile(id: itemID) { $0.status = .detectingLanguage }
                    await self.preloadLIDIfAvailable()
                    if self.lidEngine.isLoaded {
                        let sample = try await MediaFileLoader.extractSampleForLID(url: itemURL, maxSeconds: 60.0)
                        let top = await self.lidEngine.predictTop(pcm16k: sample, topK: 5)
                        self.updateFile(id: itemID) { $0.detectedPredictions = top.predictions }

                        if let best = top.predictions.first(where: { $0.code != "other" && $0.probability >= 0.40 }),
                           let resolved = ModelCatalog.resolvePack(
                               forLanguageCode: best.code,
                               installedPackIDs: self.modelManager.installedPacks,
                               preferredVariants: self.settings.preferredVariants
                           ) {
                            if !self.modelManager.isInstalled(resolved.pack) {
                                self.updateFile(id: itemID) {
                                    $0.status = .needsModelPack
                                    $0.languageCode = resolved.languageCode
                                    $0.missingPack = resolved.pack
                                }
                                return
                            }
                            targetPackAndLang = resolved
                        }
                    }
                }

                if targetPackAndLang == nil {
                    targetPackAndLang = self.resolveStartPackAndLanguage()
                }

                guard let (pack, langCode) = targetPackAndLang else {
                    throw TinyASRError.unsupportedLanguage(self.settings.selectedLanguageMode)
                }

                self.updateFile(id: itemID) {
                    $0.status = .transcribing
                    $0.languageCode = langCode
                    $0.words = []
                    $0.progress = 0
                }

                let loadedPack = try await self.loadModelPack(pack)
                let job = try await self.asrEngine.startFileJob(
                    pack: loadedPack,
                    languageCode: langCode,
                    beam: UInt32(max(1, min(8, self.settings.beamWidth)))
                )
                let wallStart = Date()
                let titleForContext = fileName
                let vocabForContext = self.settings.customVocabulary.trimmingCharacters(in: .whitespacesAndNewlines)
                job.setContext(title: titleForContext, description: vocabForContext.isEmpty ? nil : vocabForContext, caption: nil, score: 1.5)

                let decoding = Task.detached(priority: .userInitiated) { [weak self] () -> ([TimedWord], Double, Double?) in
                    defer { job.close() }
                    var totalPushedSamples = 0
                    var words: [TimedWord] = []

                    try await MediaFileLoader.streamPCM16k(url: itemURL) { chunk in
                        if Task.isCancelled { return false }
                        job.push(samples: chunk)
                        totalPushedSamples += chunk.count
                        let batches = job.drainNext()
                        let decodedPos = Double(job.position())
                        let totalEst = max(expectedDuration, Double(totalPushedSamples) / 16_000.0)
                        let progress = totalEst > 0 ? min(1.0, decodedPos / totalEst) : 0

                        if !batches.isEmpty {
                            for b in batches { words.append(contentsOf: b) }
                        }
                        let snapshotWords = words
                        Task { @MainActor [weak self] in
                            self?.updateFile(id: itemID) {
                                $0.words = snapshotWords
                                $0.decodedSeconds = decodedPos
                                $0.progress = progress
                            }
                        }
                        return true
                    }

                    try Task.checkCancellation()
                    let tailBatches = job.finishAndDrain()
                    for b in tailBatches { words.append(contentsOf: b) }
                    let wallElapsed = max(0.001, Date().timeIntervalSince(wallStart))
                    let duration = max(expectedDuration, Double(totalPushedSamples) / 16_000.0)
                    let factor: Double? = duration > 0 ? duration / wallElapsed : nil
                    return (words, duration, factor)
                }
                let (collectedWords, audioDuration, rtf) = try await withTaskCancellationHandler {
                    try await decoding.value
                } onCancel: {
                    decoding.cancel()
                }

                self.updateFile(id: itemID) {
                    $0.status = .completed
                    $0.progress = 1.0
                    $0.decodedSeconds = audioDuration
                    $0.realtimeFactor = rtf
                    $0.words = collectedWords
                }

                if let completedItem = self.fileQueue.first(where: { $0.id == itemID }), !collectedWords.isEmpty {
                    self.historyStore.add(completedItem.toRecord())
                }
            } catch is CancellationError {
                self.updateFile(id: itemID) {
                    $0.status = .failed
                    $0.errorMessage = "Cancelled"
                }
            } catch {
                self.updateFile(id: itemID) {
                    $0.status = .failed
                    $0.errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func updateFile(id: UUID, mutate: (inout FileTranscriptionItem) -> Void) {
        if let idx = fileQueue.firstIndex(where: { $0.id == id }) {
            mutate(&fileQueue[idx])
        }
    }

    // MARK: - Helpers

    private func startElapsedTimer() {
        elapsedTimer?.invalidate()
        elapsedTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let start = self.sessionStartTime else { return }
                self.sessionElapsedSeconds = Date().timeIntervalSince(start)
            }
        }
    }

    private func stopElapsedTimer() {
        elapsedTimer?.invalidate()
        elapsedTimer = nil
    }

    private func scheduleHUDDismiss(after seconds: Double) {
        dismissHUDTask?.cancel()
        dismissHUDTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.hudController.hide()
            if case .completed = self?.dictationPhase {
                self?.dictationPhase = .idle
            } else if case .error = self?.dictationPhase {
                self?.dictationPhase = .idle
            }
        }
    }

    private func handleCaptureError(_ error: Error) {
        statusBanner = error.localizedDescription
        dictationPhase = .error(error.localizedDescription)
    }

    private func playFeedbackSound(named name: String) {
        guard settings.soundFeedback else { return }
        NSSound(named: NSSound.Name(name))?.play()
    }
}
