import Foundation

struct ReaderDocumentLoader {
    func load(
        bookId: UUID,
        title: String,
        contentFingerprint: String,
        languageCode: String?,
        expandedRootURL: URL,
        settings: ReaderDocumentSettings,
        bridgeToken: String
    ) async throws -> String {
        let loadTask = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            let package = try EPUBPackageParser().parseExpandedEPUB(at: expandedRootURL)
            try Task.checkCancellation()
            let chapters = try EPUBContentLoader().loadChapters(
                expandedRootURL: expandedRootURL,
                package: package,
                bookId: bookId
            )
            try Task.checkCancellation()
            guard !chapters.isEmpty else {
                throw ReaderDocumentLoadError.emptyReadingOrder
            }

            let document = ContinuousDocumentBuilder(
                sanitizer: EPUBContentSanitizer(),
                resolver: package.resourceResolver
            ).buildDocument(
                title: title,
                chapters: chapters,
                settings: settings,
                bridgeToken: bridgeToken,
                bookId: bookId,
                bookFingerprint: contentFingerprint,
                languageCode: languageCode
            )
            try Task.checkCancellation()
            return document
        }
        return try await withTaskCancellationHandler(
            operation: { try await loadTask.value },
            onCancel: { loadTask.cancel() }
        )
    }
}

enum ReaderDocumentLoadError: LocalizedError {
    case missingExpandedDirectory
    case emptyReadingOrder

    var errorDescription: String? {
        switch self {
        case .missingExpandedDirectory:
            "ReaderFlow could not find this book's extracted EPUB files."
        case .emptyReadingOrder:
            "ReaderFlow could not find readable chapters in this EPUB."
        }
    }
}
