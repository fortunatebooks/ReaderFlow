import Foundation
import SwiftData

@MainActor
struct LibraryArchiveService {
    let modelContext: ModelContext
    let fileStore: AppFileStore

    func archive(_ book: BookEntity, excerpts: [ExcerptEntity], archivedAt: Date = .now) throws {
        let operation = BookArchiveOperation(archivedAt: archivedAt)
        let snapshot = BookArchiveSnapshot(book: book, excerpts: excerpts)
        operation.markArchived(book: book, excerpts: excerpts)

        do {
            try modelContext.save()
        } catch {
            snapshot.restore()
            do {
                try modelContext.save()
            } catch let recoveryError {
                modelContext.rollback()
                throw LibraryArchiveError.restoreFailed(recoveryError.localizedDescription)
            }
            throw LibraryArchiveError.metadataUpdateFailed(error.localizedDescription)
        }

        do {
            try fileStore.removeBookFiles(bookId: book.id)
        } catch {
            throw LibraryArchiveError.fileRemovalFailed(error.localizedDescription)
        }

        operation.markFilesDeleted(book: book)
        do {
            try modelContext.save()
        } catch {
            throw LibraryArchiveError.cleanupStatusFailed(error.localizedDescription)
        }
    }
}

enum LibraryArchiveError: LocalizedError {
    case metadataUpdateFailed(String)
    case restoreFailed(String)
    case fileRemovalFailed(String)
    case cleanupStatusFailed(String)

    var errorDescription: String? {
        switch self {
        case .metadataUpdateFailed:
            "ReaderFlow could not update the library. The local EPUB was not deleted."
        case let .restoreFailed(detail):
            "ReaderFlow could not update or restore the library. Restart the app before trying again. \(detail)"
        case .fileRemovalFailed:
            "ReaderFlow archived this book, but could not remove all local files from this device."
        case .cleanupStatusFailed:
            "ReaderFlow deleted the local files, but could not update the cleanup status."
        }
    }
}
