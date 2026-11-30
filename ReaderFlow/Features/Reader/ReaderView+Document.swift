import Foundation

extension ReaderView {
    var currentReaderHTML: String {
        readerHTML ?? ReaderHTMLBuilder.placeholderHTML(
            book: book,
            settings: activeSettings,
            bridgeToken: bridgeToken
        )
    }

    var readerDocumentReloadID: String {
        [
            book.id.uuidString,
            book.expandedDirectoryName ?? "expanded",
            activeSettings.theme,
            activeSettings.fontFamily,
            String(format: "%.2f", activeSettings.textSize),
            String(format: "%.2f", activeSettings.lineHeight),
            String(format: "%.2f", activeSettings.marginScale),
        ].joined(separator: "|")
    }

    var bookResourceRootURL: URL? {
        expandedRootURL(bookId: book.id, expandedDirectoryName: book.expandedDirectoryName)
    }

    var effectiveInitialProgress: Double {
        if pendingInitialNavigationRequest != nil {
            return initialProgressValue
        }
        if let lastProgressMessage {
            return lastProgressMessage.boundedTotalProgression
        }
        return book.readerInitialPosition?.progress ?? book.readingProgress
    }

    var effectiveNavigationRequest: ReaderNavigationRequest? {
        navigationRequest
            ?? pendingInitialNavigationRequest
    }

    var tableOfContentsEntries: [TableOfContentsEntry] {
        guard let data = book.tableOfContentsJSON,
              let payload = try? JSONDecoder().decode(TableOfContentsPayload.self, from: data)
        else {
            return []
        }
        return payload.entries
    }

    var readerHighlightPayloads: [ReaderHighlightPayload] {
        excerpts.compactMap { excerpt in
            guard excerpt.bookId == book.id else {
                return nil
            }
            return excerpt.readerHighlightPayload(
                expectedBookId: book.id,
                expectedBookFingerprint: book.contentFingerprint
            )
        }
    }

    @MainActor
    func loadReaderHTML() async {
        readerIsReady = false
        readerLoadError = nil
        readerHTML = nil

        let bookId = book.id
        let expandedDirectoryName = book.expandedDirectoryName

        guard let expandedRootURL = expandedRootURL(bookId: bookId, expandedDirectoryName: expandedDirectoryName) else {
            readerLoadError = ReaderDocumentLoadError.missingExpandedDirectory.localizedDescription
            return
        }

        do {
            let html = try await ReaderDocumentLoader().load(
                bookId: bookId,
                title: book.title,
                contentFingerprint: book.contentFingerprint,
                languageCode: book.languageCode,
                expandedRootURL: expandedRootURL,
                settings: ReaderDocumentSettings(activeSettings),
                bridgeToken: bridgeToken
            )

            guard !Task.isCancelled else { return }
            readerHTML = html
        } catch {
            guard !Task.isCancelled else { return }
            setReaderScrolling(false, animated: false)
            readerLoadError = error.localizedDescription
        }
    }

    func expandedRootURL(bookId: UUID, expandedDirectoryName: String?) -> URL? {
        guard let store = try? AppFileStore() else { return nil }
        return store.booksURL
            .appending(path: bookId.uuidString, directoryHint: .isDirectory)
            .appending(path: expandedDirectoryName ?? "expanded", directoryHint: .isDirectory)
    }
}
