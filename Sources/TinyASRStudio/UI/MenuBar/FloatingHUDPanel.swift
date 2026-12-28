import AppKit
import SwiftUI

/// Manages a non-activating floating glassmorphic `NSPanel` for live dictation feedback.
@MainActor
public final class FloatingHUDController {
    private let appState: AppState
    private var panel: NSPanel?

    public init(appState: AppState) {
        self.appState = appState
    }

    public func show(position: HUDPosition) {
        if panel == nil {
            createPanel()
        }
        guard let panel else { return }
        reposition(panel: panel, position: position)
        panel.orderFrontRegardless()
    }

    public func hide() {
        panel?.orderOut(nil)
    }

    private func createPanel() {
        let width: CGFloat = 520
        let height: CGFloat = 104
        let rect = NSRect(x: 0, y: 0, width: width, height: height)

        let panel = NSPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true

        let hostingView = NSHostingView(
            rootView: FloatingHUDView()
                .environmentObject(appState)
        )
        hostingView.frame = rect
        panel.contentView = hostingView
        self.panel = panel
    }

    private func reposition(panel: NSPanel, position: HUDPosition) {
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let visible = screen?.visibleFrame else { return }
        let size = panel.frame.size
        let x = visible.midX - size.width / 2
        let y: CGFloat
        switch position {
        case .bottomCenter:
            y = visible.minY + 48
        case .topCenter:
            y = visible.maxY - size.height - 28
        }
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
}

/// Compact floating HUD capsule displayed over the active macOS app during dictation.
struct FloatingHUDView: View {
    @EnvironmentObject private var appState: AppState
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 14) {
            statusIndicator

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(headerLabel)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)

                    if appState.dictationPhase == .listening || appState.dictationPhase == .finishing {
                        Text(LanguageDisplayInfo.englishName(for: appState.activeLanguageCode))
                            .font(.system(size: 10, weight: .medium))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.18), in: Capsule())
                            .foregroundStyle(Color.accentColor)
                    }

                    Spacer()

                    if isHovering && appState.isRecording {
                        Button {
                            appState.cancelRecording()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Cancel dictation")

                        Button {
                            Task { await appState.stopRecording() }
                        } label: {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        }
                        .buttonStyle(.plain)
                        .help("Finish and paste")
                    } else if appState.isRecording {
                        Text(TranscriptExporter.formatDuration(appState.sessionElapsedSeconds))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }

                previewLine
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(width: 520, height: 104)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.25), radius: 22, y: 8)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
    }

    @ViewBuilder
    private var statusIndicator: some View {
        switch appState.dictationPhase {
        case .listening:
            MiniWaveformView(level: appState.audioLevel)
                .frame(width: 68, height: 34)
        case .preparing, .finishing:
            ProgressView()
                .controlSize(.small)
                .frame(width: 68, height: 34)
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 26))
                .foregroundStyle(.green)
                .frame(width: 68, height: 34)
        case .error:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 26))
                .foregroundStyle(.orange)
                .frame(width: 68, height: 34)
        case .idle:
            Image(systemName: "waveform")
                .font(.system(size: 22))
                .foregroundStyle(.secondary)
                .frame(width: 68, height: 34)
        }
    }

    private var headerLabel: String {
        switch appState.dictationPhase {
        case .idle: return "Ready"
        case .preparing: return "Loading model…"
        case .listening: return "Listening"
        case .finishing: return "Finalizing…"
        case .completed(let msg): return msg
        case .error(let msg): return msg
        }
    }

    @ViewBuilder
    private var previewLine: some View {
        let joined = appState.liveDisplayText
        if joined.committedText.isEmpty && joined.openText.isEmpty && joined.tailText.isEmpty {
            Text(appState.settings.triggerMode == .pushToTalk
                 ? "Release \(appState.settings.hotkeyPreset.displayLabel) when finished…"
                 : "Speak now — press \(appState.settings.hotkeyPreset.displayLabel) to finish…")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .lineLimit(2)
        } else {
            (Text(joined.committedText).foregroundColor(.primary)
                + Text(joined.openText).foregroundColor(.primary)
                + Text(joined.tailText).foregroundColor(.secondary))
                .font(.system(size: 13))
                .lineLimit(2)
                .truncationMode(.head)
        }
    }
}

/// Animated 16-bar live audio level indicator used in the HUD and Live Studio.
struct MiniWaveformView: View {
    let level: Float
    var barCount: Int = 12
    var tint: Color = .accentColor

    private let weights: [Double] = [0.4, 0.7, 0.9, 1.0, 0.85, 0.95, 0.75, 1.0, 0.8, 0.65, 0.9, 0.5]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<barCount, id: \.self) { index in
                let weight = weights[index % weights.count]
                let clamped = Double(max(0.08, min(1.0, level)))
                let barHeight = max(4, 30 * clamped * weight)
                Capsule()
                    .fill(tint.gradient)
                    .frame(width: 3, height: barHeight)
                    .animation(.easeOut(duration: 0.08), value: level)
            }
        }
    }
}
