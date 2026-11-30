import SwiftUI

struct ImportProgressView: View {
    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text("Preparing your book…")
                .font(.callout.weight(.medium))
            Text("Large documents may take a moment.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(22)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 12, y: 5)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Preparing your book")
        .accessibilityHint("Import continues automatically")
    }
}
