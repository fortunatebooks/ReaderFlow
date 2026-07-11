import Foundation

struct LibraryImportPipeline: Sendable {
    func buildDraft(from sourceURL: URL, knownFingerprints: Set<String>) async throws -> ImportedEPUBDraft {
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
}
