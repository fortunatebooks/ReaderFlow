import SwiftData
import SwiftUI

struct AppRootView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var books: [BookEntity]
    @AppStorage("hasCompletedWelcome") private var hasCompletedWelcome = false
    @State private var fixtureIsReady = false

    var body: some View {
        Group {
            if requiresUITestFixture, !fixtureIsReady {
                ProgressView("Preparing test library…")
                    .task {
                        prepareUITestFixture()
                    }
            } else {
                Group {
                    if requiresUITestFixture {
                        LibraryView()
                    } else {
                        StoryshiftView(discoveryEnabled: hasCompletedWelcome)
                    }
                }
                .task {
                    performLaunchMaintenance()
                }
            }
        }
        .sheet(isPresented: welcomePresentation) {
            WelcomeView {
                hasCompletedWelcome = true
            }
            .interactiveDismissDisabled()
        }
    }

    private func performLaunchMaintenance() {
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

    private var requiresUITestFixture: Bool {
        #if DEBUG
            ProcessInfo.processInfo.arguments.contains("--readerflow-ui-test-seed")
        #else
            false
        #endif
    }

    private func prepareUITestFixture() {
        #if DEBUG
            do {
                try UITestFixtureSeeder(modelContext: modelContext).seed()
            } catch {
                assertionFailure("Unable to prepare UI-test fixture: \(error)")
            }
        #endif
        fixtureIsReady = true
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
