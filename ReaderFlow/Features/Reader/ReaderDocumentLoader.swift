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
        try await Task.detached(priority: .userInitiated) {
            let package = try EPUBPackageParser().parseExpandedEPUB(at: expandedRootURL)
            let chapters = try EPUBContentLoader().loadChapters(
                expandedRootURL: expandedRootURL,
                package: package,
                bookId: bookId
            )
            guard !chapters.isEmpty else {
                throw ReaderDocumentLoadError.emptyReadingOrder
            }

            return ContinuousDocumentBuilder(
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
        }.value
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
