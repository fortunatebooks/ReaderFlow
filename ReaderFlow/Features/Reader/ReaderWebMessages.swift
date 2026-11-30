import Foundation

struct ReaderProgressMessage: Decodable, Hashable {
    var scrollY: Double
    var documentHeight: Double
    var viewportHeight: Double
    var totalProgression: Double
    var spineIndex: Int?
    var href: String?
    var chapterTitle: String?
    var chapterProgression: Double?
    var anchorId: String? = nil
}

struct ReaderSpeedAdjustmentMessage: Decodable, Hashable {
    var delta: Double
}

struct ReaderScrollStateMessage: Decodable, Hashable {
    var running: Bool
    var reason: String?
}

struct ReaderNavigationRequest: Hashable {
    var id: UUID
    var href: String?
    var chapterProgression: Double?
    var fallbackProgress: Double?
    var scrollY: Double?
    var documentHeight: Double?
    var highlightId: UUID?
    var anchorId: String?

    init(
        id: UUID,
        href: String?,
        chapterProgression: Double? = nil,
        fallbackProgress: Double? = nil,
        scrollY: Double? = nil,
        documentHeight: Double? = nil,
        highlightId: UUID? = nil,
        anchorId: String? = nil
    ) {
        self.id = id
        self.href = href
        self.chapterProgression = chapterProgression
        self.fallbackProgress = fallbackProgress
        self.scrollY = scrollY
        self.documentHeight = documentHeight
        self.highlightId = highlightId
        self.anchorId = anchorId
    }
}
