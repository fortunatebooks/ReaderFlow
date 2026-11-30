import SwiftUI

struct WelcomeView: View {
    let onContinue: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(.tint)
                        Image(systemName: "book.pages.fill")
                            .font(.system(size: 48, weight: .medium))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 104, height: 104)
                    .shadow(color: .black.opacity(0.12), radius: 18, y: 8)
                    .accessibilityHidden(true)

                    VStack(spacing: 8) {
                        Text("Welcome to Storyshift")
                            .font(.largeTitle.bold())
                            .multilineTextAlignment(.center)
                        Text("Discover stories to read, listen to, or watch.")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    VStack(spacing: 20) {
                        WelcomeFeature(
                            icon: "playpause.fill",
                            title: "Tap to pause or continue",
                            detail: "The ebook reader scrolls at your pace. Tap the page whenever you want to stop."
                        )
                        WelcomeFeature(
                            icon: "arrow.up.and.down.and.arrow.left.and.right",
                            title: "Glide to change speed",
                            detail: "Swipe up or down along the right edge while reading to make small speed changes."
                        )
                        WelcomeFeature(
                            icon: "text.quote",
                            title: "Select text to save it",
                            detail: "Your excerpts stay attached to the book and can be exported whenever you choose."
                        )
                        WelcomeFeature(
                            icon: "lock.shield.fill",
                            title: "Local by design",
                            detail: "Your imported books, excerpts, and bookmarks stay on this device."
                        )
                    }
                }
                .padding(24)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom) {
                Button("Explore Stories", action: onContinue)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .frame(maxWidth: 620)
                    .frame(maxWidth: .infinity)
                    .accessibilityHint("Closes this introduction and opens Discover")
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
