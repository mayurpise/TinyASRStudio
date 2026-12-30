import Foundation
import SwiftUI

/// Dictation trigger mode for the global hotkey.
public enum DictationTriggerMode: String, CaseIterable, Identifiable, Sendable {
    case toggle
    case pushToTalk

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .toggle: return "Toggle (press to start / stop)"
        case .pushToTalk: return "Push-to-Talk (hold while speaking)"
        }
    }
}

/// Screen placement for the floating dictation HUD capsule.
public enum HUDPosition: String, CaseIterable, Identifiable, Sendable {
    case bottomCenter
    case topCenter

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .bottomCenter: return "Bottom Center"
        case .topCenter: return "Top Center"
        }
    }
}

/// Persistent user preferences backed by `UserDefaults`.
@MainActor
public final class AppSettings: ObservableObject {
    private let defaults: UserDefaults

    @Published public var hotkeyPreset: HotkeyPreset {
        didSet { defaults.set(hotkeyPreset.rawValue, forKey: Keys.hotkeyPreset) }
    }
    @Published public var triggerMode: DictationTriggerMode {
        didSet { defaults.set(triggerMode.rawValue, forKey: Keys.triggerMode) }
    }
    @Published public var rightOptionPTT: Bool {
        didSet { defaults.set(rightOptionPTT, forKey: Keys.rightOptionPTT) }
    }
    @Published public var autoPasteEnabled: Bool {
        didSet { defaults.set(autoPasteEnabled, forKey: Keys.autoPasteEnabled) }
    }
    @Published public var restoreClipboard: Bool {
        didSet { defaults.set(restoreClipboard, forKey: Keys.restoreClipboard) }
    }
    @Published public var soundFeedback: Bool {
        didSet { defaults.set(soundFeedback, forKey: Keys.soundFeedback) }
    }
    /// `"auto"` for TinyLID auto-detection, or an exact language code (e.g. `"en"`, `"zh-Hant"`).
    @Published public var selectedLanguageMode: String {
        didSet {
            defaults.set(selectedLanguageMode, forKey: Keys.selectedLanguageMode)
            if !isAutoDetect { setPreferredVariant(selectedLanguageMode) }
        }
    }
    @Published public var lastDetectedLanguage: String {
        didSet { defaults.set(lastDetectedLanguage, forKey: Keys.lastDetectedLanguage) }
    }
    @Published public var preferredVariants: [String: String] {
        didSet { defaults.set(preferredVariants, forKey: Keys.preferredVariants) }
    }
    @Published public var beamWidth: Int {
        didSet { defaults.set(beamWidth, forKey: Keys.beamWidth) }
    }
    @Published public var lowCPUMode: Bool {
        didSet { defaults.set(lowCPUMode, forKey: Keys.lowCPUMode) }
    }
    @Published public var autoParagraphs: Bool {
        didSet { defaults.set(autoParagraphs, forKey: Keys.autoParagraphs) }
    }
    /// `0` means automatic (performance cores via `sysctlbyname`).
    @Published public var threadCount: Int {
        didSet { defaults.set(threadCount, forKey: Keys.threadCount) }
    }
    @Published public var customVocabulary: String {
        didSet { defaults.set(customVocabulary, forKey: Keys.customVocabulary) }
    }
    @Published public var biasWithActiveApp: Bool {
        didSet { defaults.set(biasWithActiveApp, forKey: Keys.biasWithActiveApp) }
    }
    @Published public var selectedAudioDeviceUID: String {
        didSet { defaults.set(selectedAudioDeviceUID, forKey: Keys.selectedAudioDeviceUID) }
    }
    @Published public var hudPosition: HUDPosition {
        didSet { defaults.set(hudPosition.rawValue, forKey: Keys.hudPosition) }
    }
    @Published public var showDockIcon: Bool {
        didSet { defaults.set(showDockIcon, forKey: Keys.showDockIcon) }
    }
    @Published public var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding) }
    }

    private enum Keys {
        static let hotkeyPreset = "tinyasr.hotkeyPreset"
        static let triggerMode = "tinyasr.triggerMode"
        static let rightOptionPTT = "tinyasr.rightOptionPTT"
        static let autoPasteEnabled = "tinyasr.autoPasteEnabled"
        static let restoreClipboard = "tinyasr.restoreClipboard"
        static let soundFeedback = "tinyasr.soundFeedback"
        static let selectedLanguageMode = "tinyasr.selectedLanguageMode"
        static let lastDetectedLanguage = "tinyasr.lastDetectedLanguage"
        static let preferredVariants = "tinyasr.preferredVariants"
        static let beamWidth = "tinyasr.beamWidth"
        static let lowCPUMode = "tinyasr.lowCPUMode"
        static let autoParagraphs = "tinyasr.autoParagraphs"
        static let threadCount = "tinyasr.threadCount"
        static let customVocabulary = "tinyasr.customVocabulary"
        static let biasWithActiveApp = "tinyasr.biasWithActiveApp"
        static let selectedAudioDeviceUID = "tinyasr.selectedAudioDeviceUID"
        static let hudPosition = "tinyasr.hudPosition"
        static let showDockIcon = "tinyasr.showDockIcon"
        static let hasCompletedOnboarding = "tinyasr.hasCompletedOnboarding"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.hotkeyPreset = HotkeyPreset(rawValue: defaults.string(forKey: Keys.hotkeyPreset) ?? "") ?? .optionSpace
        self.triggerMode = DictationTriggerMode(rawValue: defaults.string(forKey: Keys.triggerMode) ?? "") ?? .toggle
        self.rightOptionPTT = defaults.object(forKey: Keys.rightOptionPTT) as? Bool ?? false
        self.autoPasteEnabled = defaults.object(forKey: Keys.autoPasteEnabled) as? Bool ?? true
        self.restoreClipboard = defaults.object(forKey: Keys.restoreClipboard) as? Bool ?? true
        self.soundFeedback = defaults.object(forKey: Keys.soundFeedback) as? Bool ?? true
        self.selectedLanguageMode = defaults.string(forKey: Keys.selectedLanguageMode) ?? "auto"
        self.lastDetectedLanguage = defaults.string(forKey: Keys.lastDetectedLanguage) ?? "en"
        self.preferredVariants = defaults.dictionary(forKey: Keys.preferredVariants) as? [String: String] ?? [:]
        let storedBeam = defaults.integer(forKey: Keys.beamWidth)
        self.beamWidth = (storedBeam >= 1 && storedBeam <= 8) ? storedBeam : 4
        self.lowCPUMode = defaults.object(forKey: Keys.lowCPUMode) as? Bool ?? false
        self.autoParagraphs = defaults.object(forKey: Keys.autoParagraphs) as? Bool ?? true
        self.threadCount = defaults.integer(forKey: Keys.threadCount)
        self.customVocabulary = defaults.string(forKey: Keys.customVocabulary) ?? ""
        self.biasWithActiveApp = defaults.object(forKey: Keys.biasWithActiveApp) as? Bool ?? true
        self.selectedAudioDeviceUID = defaults.string(forKey: Keys.selectedAudioDeviceUID) ?? ""
        self.hudPosition = HUDPosition(rawValue: defaults.string(forKey: Keys.hudPosition) ?? "") ?? .bottomCenter
        self.showDockIcon = defaults.object(forKey: Keys.showDockIcon) as? Bool ?? true
        self.hasCompletedOnboarding = defaults.object(forKey: Keys.hasCompletedOnboarding) as? Bool ?? false
    }

    public var isAutoDetect: Bool {
        selectedLanguageMode == "auto"
    }

    /// Remembers the script variant auto-detection should use; picking the bare language clears it.
    private func setPreferredVariant(_ code: String) {
        let base = ModelCatalog.baseLanguage(of: code)
        preferredVariants[base] = code.lowercased() == base ? nil : code
    }
}
