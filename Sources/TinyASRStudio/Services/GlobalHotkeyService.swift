import AppKit
import Carbon
import Foundation

/// Built-in global hotkey presets that require no Input Monitoring permission.
public enum HotkeyPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case optionSpace
    case controlSpace
    case optionD
    case commandShiftD
    case optionShiftSpace

    public var id: String { rawValue }

    public var keyCode: UInt32 {
        switch self {
        case .optionSpace, .controlSpace, .optionShiftSpace:
            return UInt32(kVK_Space)
        case .optionD, .commandShiftD:
            return UInt32(kVK_ANSI_D)
        }
    }

    public var carbonModifiers: UInt32 {
        switch self {
        case .optionSpace: return UInt32(optionKey)
        case .controlSpace: return UInt32(controlKey)
        case .optionD: return UInt32(optionKey)
        case .commandShiftD: return UInt32(cmdKey | shiftKey)
        case .optionShiftSpace: return UInt32(optionKey | shiftKey)
        }
    }

    public var displayLabel: String {
        switch self {
        case .optionSpace: return "⌥ Space"
        case .controlSpace: return "⌃ Space"
        case .optionD: return "⌥ D"
        case .commandShiftD: return "⌘⇧ D"
        case .optionShiftSpace: return "⌥⇧ Space"
        }
    }
}

/// Registers a global macOS hotkey via Carbon Event Hot Keys (supporting both
/// press and release for push-to-talk or toggle dictation) plus an optional
/// Right-Option modifier-only hold monitor.
public final class GlobalHotkeyService {
    public var onPress: (() -> Void)?
    public var onRelease: (() -> Void)?
    public var onRightOptionPress: (() -> Void)?
    public var onRightOptionRelease: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var globalFlagsMonitor: Any?
    private var localFlagsMonitor: Any?
    private var rightOptionIsDown = false
    private let hotKeyID = EventHotKeyID(signature: OSType(0x5441_5352), id: 1) // 'TASR'

    public init() {}

    deinit {
        unregister()
    }

    /// Returns `false` when macOS refuses the shortcut, for example because another app owns it.
    public func register(preset: HotkeyPreset, enableRightOptionPTT: Bool) -> Bool {
        unregister()
        let registered = registerCarbonHotKey(keyCode: preset.keyCode, modifiers: preset.carbonModifiers)
        if enableRightOptionPTT {
            installRightOptionMonitors()
        }
        return registered
    }

    public func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
        if let monitor = globalFlagsMonitor {
            NSEvent.removeMonitor(monitor)
            globalFlagsMonitor = nil
        }
        if let monitor = localFlagsMonitor {
            NSEvent.removeMonitor(monitor)
            localFlagsMonitor = nil
        }
        rightOptionIsDown = false
    }

    private func registerCarbonHotKey(keyCode: UInt32, modifiers: UInt32) -> Bool {
        var eventTypes = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
        ]

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let callback: EventHandlerUPP = { _, event, userData -> OSStatus in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            let service = Unmanaged<GlobalHotkeyService>.fromOpaque(userData).takeUnretainedValue()
            let kind = GetEventKind(event)
            if kind == UInt32(kEventHotKeyPressed) {
                DispatchQueue.main.async {
                    service.onPress?()
                }
                return noErr
            } else if kind == UInt32(kEventHotKeyReleased) {
                DispatchQueue.main.async {
                    service.onRelease?()
                }
                return noErr
            }
            return OSStatus(eventNotHandledErr)
        }

        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            eventTypes.count,
            &eventTypes,
            selfPtr,
            &eventHandlerRef
        )
        guard installStatus == noErr else { return false }

        return RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        ) == noErr
    }

    private func installRightOptionMonitors() {
        let handler: (NSEvent) -> Void = { [weak self] event in
            guard let self else { return }
            // Key code 61 is Right Option on macOS keyboards.
            guard event.keyCode == 61 else { return }
            let isDown = event.modifierFlags.contains(.option)
            if isDown && !self.rightOptionIsDown {
                self.rightOptionIsDown = true
                DispatchQueue.main.async { self.onRightOptionPress?() }
            } else if !isDown && self.rightOptionIsDown {
                self.rightOptionIsDown = false
                DispatchQueue.main.async { self.onRightOptionRelease?() }
            }
        }
        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: handler)
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
            handler(event)
            return event
        }
    }
}
