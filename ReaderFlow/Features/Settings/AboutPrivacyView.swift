import SwiftUI

struct AboutPrivacyView: View {
    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    Image(systemName: "text.book.closed.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(.tint)
                    Text("ReaderFlow")
                        .font(.title.bold())
                    Text(versionDescription)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
            }

            Section("Privacy") {
                Label("Books and converted documents stay on this device.", systemImage: "book.closed")
                Label("Excerpts and reading progress stay on this device.", systemImage: "text.quote")
                Label("ReaderFlow has no account, analytics, advertising, or cloud upload service.", systemImage: "lock.shield")
                Text("Sharing or exporting a file happens only when you choose a destination in the system share sheet.")
                    .foregroundStyle(.secondary)
            }

            Section("Document conversion") {
                Text("Word, text, Markdown, and HTML files are converted locally into EPUB format. Source documents are not sent to a server.")
            }

            Section("Bundled fonts") {
                Text("Atkinson Hyperlegible is provided under the SIL Open Font License. Literata and Source Serif 4 are provided under their open font licenses. License files are included with the app distribution.")
            }
        }
        .navigationTitle("About & Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var versionDescription: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return "Version \(version) (\(build))"
    }
}
