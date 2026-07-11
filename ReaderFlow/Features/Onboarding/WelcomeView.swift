import SwiftUI

struct WelcomeView: View {
    let onContinue: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    Image(systemName: "text.book.closed.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)

                    VStack(spacing: 8) {
                        Text("Welcome to ReaderFlow")
                            .font(.largeTitle.bold())
                            .multilineTextAlignment(.center)
                        Text("A calm, private reader that keeps your books and reading history on this device.")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    VStack(spacing: 20) {
                        WelcomeFeature(
                            icon: "playpause.fill",
                            title: "Tap to pause or continue",
                            detail: "ReaderFlow scrolls at your pace. Tap the page whenever you want to stop."
                        )
                        WelcomeFeature(
                            icon: "arrow.up.and.down.and.arrow.left.and.right",
                            title: "Swipe at the right edge for speed",
                            detail: "Move up or down near the right edge while reading to make small speed changes."
                        )
                        WelcomeFeature(
                            icon: "text.quote",
                            title: "Select text to save it",
                            detail: "Your excerpts stay attached to the book and can be exported whenever you choose."
                        )
                        WelcomeFeature(
                            icon: "lock.shield.fill",
                            title: "Local by design",
                            detail: "ReaderFlow does not upload your books, excerpts, or reading activity."
                        )
                    }
                }
                .padding(24)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom) {
                Button("Start Reading", action: onContinue)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .frame(maxWidth: 620)
                    .frame(maxWidth: .infinity)
                    .accessibilityHint("Closes this introduction and opens your library")
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(.bar)
            }
        }
    }
}

private struct WelcomeFeature: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}
