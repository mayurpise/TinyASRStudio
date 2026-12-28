import AppKit
import ApplicationServices
import Foundation

/// Outcome of attempting to insert transcribed text into the focused macOS application.
public enum PasteOutcome: Equatable, Sendable {
    case pasted
    case copiedAccessibilityMissing
    case copiedOnly
}

/// Copies dictated text to the pasteboard, optionally simulates `⌘V` into the frontmost
/// application when Accessibility permission is granted, and restores prior clipboard items.
public enum TextInjectionService {
    public static func frontmostAppInfo() -> (name: String?, bundleID: String?) {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            return (nil, nil)
        }
        return (app.localizedName, app.bundleIdentifier)
    }

    @MainActor
    public static func pasteText(
        _ text: String,
        restoreClipboard: Bool,
        autoPaste: Bool
    ) async -> PasteOutcome {
        guard !text.isEmpty else { return .copiedOnly }

        let pasteboard = NSPasteboard.general
        let savedItems: [[(NSPasteboard.PasteboardType, Data)]] = restoreClipboard
            ? snapshot(pasteboard: pasteboard)
            : []

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        let ourChangeCount = pasteboard.changeCount

        guard autoPaste else {
            return .copiedOnly
        }

        guard AXIsProcessTrusted() else {
            return .copiedAccessibilityMissing
        }

        sendCommandV()

        if restoreClipboard {
            try? await Task.sleep(nanoseconds: 220_000_000)
            if pasteboard.changeCount == ourChangeCount {
                restore(items: savedItems, to: pasteboard)
            }
        }
        return .pasted
    }

    public static func copyToClipboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private static func snapshot(pasteboard: NSPasteboard) -> [[(NSPasteboard.PasteboardType, Data)]] {
        guard let items = pasteboard.pasteboardItems else { return [] }
        return items.map { item in
            item.types.compactMap { type in
                guard let data = item.data(forType: type) else { return nil }
                return (type, data)
            }
        }
    }

    private static func restore(items: [[(NSPasteboard.PasteboardType, Data)]], to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        guard !items.isEmpty else { return }
        let restored: [NSPasteboardItem] = items.map { pairs in
            let item = NSPasteboardItem()
            for (type, data) in pairs {
                item.setData(data, forType: type)
            }
            return item
        }
        pasteboard.writeObjects(restored)
    }

    private static func sendCommandV() {
        let source = CGEventSource(stateID: .hidSystemState)
        let keyV: CGKeyCode = 9 // 'v' on ANSI layout
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: false) else {
            return
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}
