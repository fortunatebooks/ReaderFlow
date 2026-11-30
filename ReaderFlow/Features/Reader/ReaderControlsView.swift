import SwiftUI
import UIKit

struct ReaderControlsView: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let isReady: Bool
    let isScrolling: Bool
    @Binding var speed: Double
    let onTogglePlayback: () -> Void
    let onShowSettings: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button(action: onTogglePlayback) {
                    Label(
                        isScrolling ? "Pause" : "Start",
                        systemImage: isScrolling ? "pause.fill" : "play.fill"
                    )
                }
                .buttonStyle(.borderedProminent)
                .disabled(!isReady)
                .frame(minWidth: 84, minHeight: 44)
                .accessibilityIdentifier("reader-playback-toggle")
                .accessibilityHint(playbackHint)

                Spacer(minLength: 4)

                Text("Speed \(speedLevel) of 10")
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)

                Button(action: onShowSettings) {
                    Image(systemName: "textformat.size")
                        .frame(width: 28, height: 28)
                }
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityLabel("Reading Appearance")
                .accessibilityHint("Opens font, color, spacing, and excerpt settings")
            }

            Slider(value: speedLevelBinding, in: 1 ... 10, step: 1) {
                Text("Autoscroll speed")
            }
            .accessibilityValue("Level \(speedLevel) of 10")
            .accessibilityHint("Swipe up or down to adjust the automatic scrolling speed")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: 520)
        .background(
            reduceTransparency
                ? AnyShapeStyle(Color(uiColor: .secondarySystemBackground))
                : AnyShapeStyle(.regularMaterial),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(.primary.opacity(0.08), lineWidth: 0.5)
        }
    }

    private var playbackHint: String {
        guard isReady else { return "Available when the book is ready" }
        return isScrolling ? "Stops automatic scrolling" : "Starts automatic scrolling"
    }

    private var speedLevel: Int {
        ReaderSpeedScale.level(for: speed)
    }

    private var speedLevelBinding: Binding<Double> {
        Binding(
            get: { Double(speedLevel) },
            set: { speed = ReaderSpeedScale.speed(for: Int($0.rounded())) }
        )
    }
}
