import Foundation
@testable import ReaderFlow
import Testing

@MainActor
struct BookArchiveOperationTests {
    @Test func markArchivedHidesBookAndKeepsRelatedExcerptsInArchive() {
        let bookId = UUID()
        let unrelatedBookId = UUID()
        let archivedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let book = BookEntity(
            id: bookId,
            title: "Book",
            originalFileName: "book.epub",
            contentFingerprint: "fingerprint"
        )
        let relatedExcerpt = ExcerptEntity(
            bookId: bookId,
            bookTitleSnapshot: "Book",
            authorDisplaySnapshot: "Author",
            selectedText: "selected"
        )
        let unrelatedExcerpt = ExcerptEntity(
            bookId: unrelatedBookId,
            bookTitleSnapshot: "Other",
            authorDisplaySnapshot: "Author",
            selectedText: "other"
        )

        BookArchiveOperation(archivedAt: archivedAt).markArchived(
            book: book,
            excerpts: [relatedExcerpt, unrelatedExcerpt]
        )

        #expect(book.isArchived)
        #expect(book.archivedAt == archivedAt)
        #expect(book.deletedFileAt == nil)
        #expect(book.importStatus == BookImportStatus.archived.rawValue)
        #expect(!relatedExcerpt.sourceBookAvailable)
        #expect(unrelatedExcerpt.sourceBookAvailable)
    }

    @Test func markFilesDeletedRecordsDeletionTimestamp() {
        let archivedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let book = BookEntity(
            title: "Book",
            originalFileName: "book.epub",
            contentFingerprint: "fingerprint"
        )

        BookArchiveOperation(archivedAt: archivedAt).markFilesDeleted(book: book)

        #expect(book.deletedFileAt == archivedAt)
        #expect(book.importStatus == BookImportStatus.archived.rawValue)
    }

    @Test func snapshotRestoresPreArchiveStateAfterFailedMetadataSave() {
        let archivedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let originalArchivedAt = Date(timeIntervalSince1970: 1_600_000_000)
        let originalDeletedAt = Date(timeIntervalSince1970: 1_600_000_100)
        let book = BookEntity(
            title: "Book",
            originalFileName: "book.epub",
            archivedAt: originalArchivedAt,
            deletedFileAt: originalDeletedAt,
            importStatus: BookImportStatus.failed.rawValue,
            contentFingerprint: "fingerprint"
        )
        let excerpt = ExcerptEntity(
            bookId: book.id,
            bookTitleSnapshot: "Book",
            authorDisplaySnapshot: "Author",
            selectedText: "selected",
            sourceBookAvailable: true
        )
        let snapshot = BookArchiveSnapshot(book: book, excerpts: [excerpt])

        BookArchiveOperation(archivedAt: archivedAt).markArchived(book: book, excerpts: [excerpt])
        snapshot.restore()

        #expect(!book.isArchived)
        #expect(book.archivedAt == originalArchivedAt)
        #expect(book.deletedFileAt == originalDeletedAt)
        #expect(book.importStatus == BookImportStatus.failed.rawValue)
        #expect(excerpt.sourceBookAvailable)
    }

    @Test func importLibrarySnapshotRejectsActiveFingerprintAndReusesArchivedBookID() throws {
        let archivedBookID = UUID()
        let snapshot = EPUBImportLibrarySnapshot(
            activeFingerprints: ["active"],
            archivedBookIDsByFingerprint: ["archived": archivedBookID]
        )

        var rejectedActiveFingerprint = false
        do {
            _ = try snapshot.destination(for: "active")
        } catch EPUBImportError.duplicateImport {
            rejectedActiveFingerprint = true
        }
        #expect(rejectedActiveFingerprint)

        let restoredDestination = try snapshot.destination(for: "archived")
        #expect(restoredDestination.bookID == archivedBookID)
        #expect(restoredDestination.restoresArchivedBook)

        let newDestination = try snapshot.destination(for: "new")
        #expect(newDestination.bookID != archivedBookID)
        #expect(!newDestination.restoresArchivedBook)
    }

    @Test func restoreReactivatesExistingBookAndItsRelatedExcerpts() throws {
        let bookID = UUID()
        let importedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let lastOpenedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let locator = Data("saved locator".utf8)
        let book = BookEntity(
            id: bookID,
            title: "Old title",
            authorDisplay: "Old author",
            authorsJSON: Data("old authors".utf8),
            originalFileName: "old.epub",
            importedAt: Date(timeIntervalSince1970: 1_600_000_000),
            lastOpenedAt: lastOpenedAt,
            readingProgress: 0.42,
            lastLocatorJSON: locator,
            isArchived: true,
            archivedAt: Date(timeIntervalSince1970: 1_750_000_000),
            deletedFileAt: Date(timeIntervalSince1970: 1_750_000_100),
            importStatus: BookImportStatus.archived.rawValue,
            contentFingerprint: "same fingerprint"
        )
        let relatedExcerpt = ExcerptEntity(
            bookId: bookID,
            bookTitleSnapshot: "Old title",
            authorDisplaySnapshot: "Old author",
            selectedText: "related",
            sourceBookAvailable: false
        )
        let unrelatedExcerpt = ExcerptEntity(
            bookId: UUID(),
            bookTitleSnapshot: "Other",
            authorDisplaySnapshot: "Other author",
            selectedText: "unrelated",
            sourceBookAvailable: false
        )
        let package = EPUBPackageDocument(
            opfPath: "OPS/package.opf",
            packageRoot: "OPS",
            metadata: .empty,
            manifest: [
                EPUBManifestItem(
                    id: "chapter",
                    href: "chapter.xhtml",
                    mediaType: "application/xhtml+xml",
                    properties: []
                ),
            ],
            spine: [EPUBSpineItem(idref: "chapter", linear: true)]
        )
        let preflight = EPUBPreflightResult(
            compressedSizeBytes: 100,
            expandedSizeBytes: 200,
            xhtmlSizeBytes: 80,
            spineItemCount: 1,
            estimatedDomNodeCount: 12,
            imageCount: 2,
            hasRightsManagementFile: false
        )
        let draft = ImportedEPUBDraft(
            id: bookID,
            restoresArchivedBook: true,
            title: "New title",
            authorDisplay: "New author",
            authors: [AuthorPayload(name: "New author")],
            languageCode: "en",
            coverFileName: "cover.jpg",
            originalFileName: "new.epub",
            epubFileName: "source.epub",
            expandedDirectoryName: "expanded",
            fileSizeBytes: 100,
            preflight: preflight,
            package: package,
            tableOfContents: [
                TableOfContentsEntry(title: "Chapter", href: "OPS/chapter.xhtml", children: []),
            ],
            contentFingerprint: "same fingerprint"
        )

        LibraryImportPipeline().restoreBook(
            book,
            from: draft,
            excerpts: [relatedExcerpt, unrelatedExcerpt],
            importedAt: importedAt
        )

        #expect(book.id == bookID)
        #expect(book.title == "New title")
        #expect(book.authorDisplay == "New author")
        #expect(book.originalFileName == "new.epub")
        #expect(book.importedAt == importedAt)
        #expect(!book.isArchived)
        #expect(book.archivedAt == nil)
        #expect(book.deletedFileAt == nil)
        #expect(book.importStatus == BookImportStatus.imported.rawValue)
        #expect(book.readingProgress == 0.42)
        #expect(book.lastOpenedAt == lastOpenedAt)
        #expect(book.lastLocatorJSON == locator)
        #expect(book.fileSizeBytes == 100)
        #expect(book.expandedSizeBytes == 200)
        #expect(book.xhtmlSizeBytes == 80)
        #expect(book.spineItemCount == 1)
        #expect(book.estimatedDomNodeCount == 12)
        #expect(book.imageCount == 2)
        #expect(relatedExcerpt.bookId == bookID)
        #expect(relatedExcerpt.sourceBookAvailable)
        #expect(!unrelatedExcerpt.sourceBookAvailable)
    }
}
