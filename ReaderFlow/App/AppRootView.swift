import SwiftData
import SwiftUI

struct AppRootView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var books: [BookEntity]
    @AppStorage("hasCompletedWelcome") private var hasCompletedWelcome = false

    var body: some View {
        LibraryView()
            .task {
                performLaunchMaintenance()
            }
            .sheet(isPresented: welcomePresentation) {
                WelcomeView {
                    hasCompletedWelcome = true
                }
                .interactiveDismissDisabled()
            }
    }

    private func performLaunchMaintenance() {
        #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--readerflow-ui-test-seed") {
                try? UITestFixtureSeeder(modelContext: modelContext).seed()
            }
        #endif
        guard let store = try? AppFileStore() else {
            return
        }
        try? store.removeExportFiles(olderThan: Date.now.addingTimeInterval(-Self.exportFileRetentionInterval))
        try? store.removeAllStagedImports()

        var changedMetadata = false
        for book in books where book.isArchived && book.deletedFileAt == nil {
            do {
                try store.removeBookFiles(bookId: book.id)
                book.deletedFileAt = .now
                changedMetadata = true
            } catch {
                continue
            }
        }
        if changedMetadata {
            try? modelContext.save()
        }
    }

    private static let exportFileRetentionInterval: TimeInterval = 24 * 60 * 60

    private var welcomePresentation: Binding<Bool> {
        Binding(
            get: { !hasCompletedWelcome },
            set: { isPresented in
                if !isPresented {
                    hasCompletedWelcome = true
                }
            }
        )
    }
}
