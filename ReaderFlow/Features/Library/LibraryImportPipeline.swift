import Foundation

struct LibraryImportPipeline: Sendable {
    func buildDraft(
        from sourceURL: URL,
        knownFingerprints: Set<String>,
        archivedBookIDsByFingerprint: [String: UUID] = [:]
    ) async throws -> ImportedEPUBDraft {
        try await Task.detached(priority: .userInitiated) {
            let conversionDirectory = FileManager.default.temporaryDirectory
                .appending(path: "ReaderFlow-Import-\(UUID().uuidString)", directoryHint: .isDirectory)
            defer { try? FileManager.default.removeItem(at: conversionDirectory) }
            let epubURL = try await DocumentConversionService().prepareEPUB(
                from: sourceURL,
                in: conversionDirectory
            )
            let store = try AppFileStore()
            return try await EPUBImportService(fileStore: store).importEPUB(
                from: epubURL,
                knownFingerprints: knownFingerprints,
                archivedBookIDsByFingerprint: archivedBookIDsByFingerprint,
                originalFileName: sourceURL.lastPathComponent
            )
        }.value
    }

    @MainActor
    func makeBook(from draft: ImportedEPUBDraft) -> BookEntity {
        BookEntity(
            id: draft.id,
            title: draft.title,
            authorDisplay: draft.authorDisplay,
            authorsJSON: draft.encodedAuthors(),
            languageCode: draft.languageCode,
            originalFileName: draft.originalFileName,
            epubFileName: draft.epubFileName,
            expandedDirectoryName: draft.expandedDirectoryName,
            coverFileName: draft.coverFileName,
            tableOfContentsJSON: draft.encodedTableOfContents(),
            fileSizeBytes: draft.fileSizeBytes,
            expandedSizeBytes: draft.preflight.expandedSizeBytes,
            xhtmlSizeBytes: draft.preflight.xhtmlSizeBytes,
            spineItemCount: draft.package.readingOrder.count,
            estimatedDomNodeCount: draft.preflight.estimatedDomNodeCount,
            imageCount: draft.preflight.imageCount,
            contentFingerprint: draft.contentFingerprint
        )
    }

    @MainActor
    func restoreBook(
        _ book: BookEntity,
        from draft: ImportedEPUBDraft,
        excerpts: [ExcerptEntity],
        importedAt: Date = .now
    ) {
        book.reactivateAfterImport(
            title: draft.title,
            authorDisplay: draft.authorDisplay,
            authorsJSON: draft.encodedAuthors(),
            languageCode: draft.languageCode,
            originalFileName: draft.originalFileName,
            epubFileName: draft.epubFileName,
            expandedDirectoryName: draft.expandedDirectoryName,
            coverFileName: draft.coverFileName,
            importedAt: importedAt,
            tableOfContentsJSON: draft.encodedTableOfContents(),
            fileSizeBytes: draft.fileSizeBytes,
            expandedSizeBytes: draft.preflight.expandedSizeBytes,
            xhtmlSizeBytes: draft.preflight.xhtmlSizeBytes,
            spineItemCount: draft.package.readingOrder.count,
            estimatedDomNodeCount: draft.preflight.estimatedDomNodeCount,
            imageCount: draft.preflight.imageCount,
            contentFingerprint: draft.contentFingerprint
        )

        for excerpt in excerpts where excerpt.bookId == book.id {
            excerpt.sourceBookAvailable = true
        }
    }
}
