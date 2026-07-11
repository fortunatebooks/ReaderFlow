import Foundation
import SwiftData

@MainActor
struct ReaderExcerptSaver {
    let modelContext: ModelContext

    func save(
        selection: ReaderSelectionPayload,
        book: BookEntity,
        copiedToClipboard: Bool
    ) throws {
        try validate(selection, for: book)
        let locatorData = try JSONEncoder().encode(selection.locator)
        let excerpt = ExcerptEntity(
            id: selection.highlightId,
            bookId: book.id,
            bookTitleSnapshot: book.title,
            authorDisplaySnapshot: book.authorDisplay,
            chapterTitle: selection.locator.chapterTitle,
            selectedText: selection.selectedText,
            contextBefore: selection.contextBefore,
            contextAfter: selection.contextAfter,
            locatorJSON: locatorData,
            copiedToClipboard: copiedToClipboard,
            sortProgress: selection.locator.totalProgression
        )
        modelContext.insert(excerpt)
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    private func validate(_ selection: ReaderSelectionPayload, for book: BookEntity) throws {
        let locator = selection.locator
        guard !selection.selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              selection.selectedText.count <= 100_000,
              selection.contextBefore.count <= 2000,
              selection.contextAfter.count <= 2000,
              locator.bookId == book.id,
              locator.bookFingerprint == book.contentFingerprint,
              locator.spineIndex >= 0,
              locator.href.count <= 4096,
              locator.chapterProgression.isFinite,
              (0 ... 1).contains(locator.chapterProgression),
              locator.totalProgression.isFinite,
              (0 ... 1).contains(locator.totalProgression),
              locator.scrollY.isFinite,
              locator.scrollY >= 0,
              locator.documentHeight.isFinite,
              locator.documentHeight >= 1
        else {
            throw ReaderExcerptSaveError.invalidSelection
        }
    }
}

enum ReaderExcerptSaveError: LocalizedError {
    case invalidSelection

    var errorDescription: String? {
        "The selected passage or its location was invalid. Please select the text again."
    }
}
