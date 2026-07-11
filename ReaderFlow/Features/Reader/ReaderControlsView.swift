import SwiftUI

struct ReaderControlsView: View {
    let isScrolling: Bool
    @Binding var speed: Double
    let onTogglePlayback: () -> Void
    let onShowSettings: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button(action: onTogglePlayback) {
                    Label(
                        isScrolling ? "Pause" : "Start",
                        systemImage: isScrolling ? "pause.fill" : "play.fill"
                    )
                }
                .buttonStyle(.borderedProminent)
                .frame(minWidth: 76, minHeight: 44)
                .accessibilityIdentifier("reader-playback-toggle")
                .accessibilityHint(isScrolling ? "Stops automatic scrolling" : "Starts automatic scrolling")

                Slider(value: $speed, in: 5 ... 120) {
                    Text("Autoscroll speed")
                }
                .accessibilityValue("\(Int(speed)) out of 120")
                .accessibilityHint("Swipe up or down to adjust the automatic scrolling speed")

                Text("\(Int(speed))")
                    .font(.caption.monospacedDigit())
                    .frame(width: 34, alignment: .trailing)
                    .accessibilityHidden(true)
            }

            Button(action: onShowSettings) {
                Label("Reader Settings", systemImage: "textformat.size")
                    .font(.callout)
            }
            .frame(minHeight: 44)
            .accessibilityHint("Opens font, color, spacing, and excerpt settings")
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }
}
