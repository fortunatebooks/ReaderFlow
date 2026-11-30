import Foundation

extension ReaderNavigationRequest {
    init(id: UUID, position: ReaderInitialPosition, highlightId: UUID? = nil) {
        self.init(
            id: id,
            href: position.href,
            chapterProgression: position.chapterProgression,
            fallbackProgress: position.progress,
            scrollY: position.scrollY,
            documentHeight: position.documentHeight,
            highlightId: highlightId,
            anchorId: position.anchorId
        )
    }
}

extension ReaderProgressMessage {
    var boundedTotalProgression: Double {
        bounded(totalProgression)
    }

    func readingProgressUpdate(bookId: UUID, bookFingerprint: String, openedAt: Date = .now) -> ReadingProgressUpdate {
        ReadingProgressUpdate(
            bookId: bookId,
            bookFingerprint: bookFingerprint,
            readingProgress: boundedTotalProgression,
            locatorJSON: encodedLocator(bookId: bookId, bookFingerprint: bookFingerprint, createdAt: openedAt),
            openedAt: openedAt
        )
    }

    func encodedLocator(bookId: UUID, bookFingerprint: String) -> Data? {
        encodedLocator(bookId: bookId, bookFingerprint: bookFingerprint, createdAt: .now)
    }

    private func encodedLocator(bookId: UUID, bookFingerprint: String, createdAt: Date) -> Data? {
        let locator = ReaderLocator(
            bookId: bookId,
            bookFingerprint: bookFingerprint,
            spineIndex: max(0, spineIndex ?? 0),
            href: href ?? "",
            chapterTitle: chapterTitle,
            chapterProgression: bounded(chapterProgression ?? totalProgression),
            totalProgression: bounded(totalProgression),
            scrollY: max(0, scrollY),
            documentHeight: max(1, documentHeight),
            textQuote: nil,
            domTextPath: nil,
            contentHash: nil,
            readiumLocatorJSON: nil,
            createdAt: createdAt,
            anchorId: anchorId
        )
        return try? JSONEncoder().encode(locator)
    }

    private func bounded(_ value: Double) -> Double {
        min(1, max(0, value))
    }
}
