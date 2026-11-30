import Foundation
import SwiftData
import SwiftUI

extension LibraryView {
    var archiveConfirmationBinding: Binding<Bool> {
        Binding {
            pendingArchiveBook != nil
        } set: { isPresented in
            if !isPresented {
                pendingArchiveBook = nil
            }
        }
    }

    var archiveConfirmationMessage: String {
        guard let pendingArchiveBook else {
            return "The book file will be removed from this device. Saved excerpts will remain available in Archived Excerpts."
        }
        return "The local copy of \"\(pendingArchiveBook.title)\" will be removed from this device. Its saved excerpts will remain available in Archived Excerpts."
    }

    func confirmArchive(_ book: BookEntity) {
        pendingArchiveBook = book
    }

    func archivePendingBook() {
        guard let pendingArchiveBook else { return }
        archive(pendingArchiveBook)
        self.pendingArchiveBook = nil
    }

    func excerpts(for book: BookEntity) -> [ExcerptEntity] {
        excerpts
            .filter { $0.bookId == book.id }
            .sorted { $0.sortProgress < $1.sortProgress }
    }

    var importErrorBinding: Binding<Bool> {
        Binding {
            importError != nil
        } set: { isPresented in
            if !isPresented {
                importError = nil
            }
        }
    }

    var archiveErrorBinding: Binding<Bool> {
        Binding {
            archiveError != nil
        } set: { isPresented in
            if !isPresented {
                archiveError = nil
            }
        }
    }

    func handleImportResult(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            importDocument(from: url)
        } catch {
            importError = error.localizedDescription
        }
    }

    func importDocument(from url: URL) {
        guard !isImporting else { return }
        isImporting = true
        let knownFingerprints = Set(
            books.lazy.filter { !$0.isArchived }.map(\.contentFingerprint)
        )
        let archivedBookIDsByFingerprint = books.reduce(into: [String: UUID]()) { result, book in
            guard book.isArchived else { return }
            result[book.contentFingerprint] = book.id
        }
        Task {
            defer { isImporting = false }
            do {
                let draft = try await importPipeline.buildDraft(
                    from: url,
                    knownFingerprints: knownFingerprints,
                    archivedBookIDsByFingerprint: archivedBookIDsByFingerprint
                )
                try saveImportedBook(draft)
            } catch {
                importError = error.localizedDescription
            }
        }
    }

    func saveImportedBook(_ draft: ImportedEPUBDraft) throws {
        do {
            if draft.restoresArchivedBook {
                guard let archivedBook = books.first(where: {
                    $0.id == draft.id &&
                        $0.contentFingerprint == draft.contentFingerprint &&
                        $0.isArchived
                }) else {
                    throw LibraryImportPersistenceError.archivedBookUnavailable
                }
                importPipeline.restoreBook(
                    archivedBook,
                    from: draft,
                    excerpts: excerpts
                )
            } else {
                guard !books.contains(where: { $0.contentFingerprint == draft.contentFingerprint }) else {
                    throw EPUBImportError.duplicateImport
                }
                modelContext.insert(importPipeline.makeBook(from: draft))
            }
            try modelContext.save()
        } catch {
            let persistenceError = error
            modelContext.rollback()
            do {
                let store = try AppFileStore()
                try store.removeBookFiles(bookId: draft.id)
            } catch {
                throw LibraryImportPersistenceError.rollbackFileCleanupFailed(
                    persistenceError: persistenceError.localizedDescription,
                    cleanupError: error.localizedDescription
                )
            }
            throw persistenceError
        }
    }

    func archive(_ book: BookEntity) {
        let relatedExcerpts = excerpts.filter { $0.bookId == book.id }
        do {
            let store = try AppFileStore()
            try LibraryArchiveService(modelContext: modelContext, fileStore: store)
                .archive(book, excerpts: relatedExcerpts)
        } catch {
            archiveError = error.localizedDescription
        }
    }
}

enum LibraryImportPersistenceError: LocalizedError {
    case archivedBookUnavailable
    case rollbackFileCleanupFailed(persistenceError: String, cleanupError: String)

    var errorDescription: String? {
        switch self {
        case .archivedBookUnavailable:
            "The archived book changed while Storyshift was importing it. Please try again."
        case .rollbackFileCleanupFailed:
            "Storyshift could not finish the import or remove its incomplete local files. Please restart the app before trying again."
        }
    }
}
