import AppKit
import ApplicationServices
import AVFoundation
import Foundation

/// Monitors and requests macOS Microphone and Accessibility permissions.
@MainActor
public final class PermissionsService: ObservableObject {
    @Published public private(set) var microphoneStatus: AVAuthorizationStatus = .notDetermined
    @Published public private(set) var accessibilityTrusted: Bool = false

    public init() {
        refresh()
    }

    public var microphoneGranted: Bool {
        microphoneStatus == .authorized
    }

    public func refresh() {
        microphoneStatus = AVCaptureDevice.authorizationStatus(for: .audio)
        accessibilityTrusted = AXIsProcessTrusted()
    }

    public func requestMicrophoneAccess() async -> Bool {
        let granted = await AVCaptureDevice.requestAccess(for: .audio)
        refresh()
        return granted
    }

    public func promptAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options: NSDictionary = [key: true]
        _ = AXIsProcessTrustedWithOptions(options)
        refresh()
    }

    public func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    public func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
