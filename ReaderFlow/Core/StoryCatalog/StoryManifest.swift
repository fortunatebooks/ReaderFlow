import Foundation

struct StoryManifest: Codable, Hashable, Sendable {
    let schemaVersion: Int
    let storyId: String
    let editionId: String
    let contentRevision: String
    let title: String
    let author: String
    let language: String
    let blurb: String?
    let coverPath: String?
    let tags: Tags?
    let ebook: Ebook?
    let audiobook: Audiobook?
    let video: Video?
    let syncAnchors: [Anchor]?

    struct Tags: Codable, Hashable, Sendable {
        let genres: [String]?
        let tropes: [String]?
        let archetypes: [String]?
        let moods: [String]?
        let contentFlags: [String]?

        var values: [String] {
            (genres ?? []) + (tropes ?? []) + (archetypes ?? []) + (moods ?? []) + (contentFlags ?? [])
        }
    }

    enum Access: String, Codable, Sendable {
        case free, free_preview, free_ads, paid_sub, unavailable_external

        var permitsPreview: Bool {
            switch self {
            case .free, .free_preview, .free_ads: true
            case .paid_sub, .unavailable_external: false
            }
        }
    }

    struct Ebook: Codable, Hashable, Sendable {
        let aiGenerated: Bool?
        let epubPath: String
        let access: Access
        let sizeBytes: Int64?
        let sha256: String?
    }

    struct Audiobook: Codable, Hashable, Sendable {
        let aiGenerated: Bool?
        let access: Access
        let chapters: [Chapter]
    }

    struct Chapter: Codable, Hashable, Identifiable, Sendable {
        let itemId: String
        let title: String
        let epubHref: String?
        let audioPath: String
        let durationSec: Double
        let sizeBytes: Int64?
        let sha256: String?
        let access: Access?
        let visualCues: [VisualCue]?
        var id: String { itemId }
    }

    struct VisualCue: Codable, Hashable, Sendable {
        let startSec: Double
        let endSec: Double
        let imagePath: String
    }

    struct Video: Codable, Hashable, Sendable {
        let aiGenerated: Bool?
        let access: Access
        let trailers: [Clip]?
        let episodes: [Clip]?
    }

    struct Clip: Codable, Hashable, Identifiable, Sendable {
        let itemId: String
        let title: String
        let episodeNumber: Int?
        let videoPath: String
        let posterPath: String?
        let captionsPath: String?
        let durationSec: Double
        let sizeBytes: Int64?
        let sha256: String?
        let access: Access?
        let handoff: Handoff?
        var id: String { itemId }
    }

    struct Handoff: Codable, Hashable, Sendable {
        let epubHref: String?
        let anchorId: String?
        let audioItemId: String?
        let audioStartSec: Double?
        let label: String?
    }

    struct Anchor: Codable, Hashable, Sendable {
        let anchorId: String
        let epubHref: String
        let audioItemId: String
        let audioStartSec: Double
        let audioEndSec: Double
    }

    func anchor(audioItemId: String, seconds: Double, maxPauseGap: Double = 5.0) -> Anchor? {
        guard let anchors = syncAnchors?.filter({ $0.audioItemId == audioItemId }), !anchors.isEmpty else {
            return nil
        }
        if let exact = anchors.first(where: { $0.audioStartSec <= seconds && seconds < $0.audioEndSec }) {
            return exact
        }
        let sorted = anchors.sorted { $0.audioStartSec < $1.audioStartSec }
        for index in sorted.indices {
            let current = sorted[index]
            guard seconds >= current.audioEndSec else { break }
            if index + 1 < sorted.count {
                let next = sorted[index + 1]
                if seconds < next.audioStartSec, next.audioStartSec - current.audioEndSec <= maxPauseGap {
                    return current
                }
            } else if seconds == current.audioEndSec {
                return current
            }
        }
        return nil
    }

    func anchor(href: String, anchorId: String) -> Anchor? {
        syncAnchors?.first { $0.epubHref == href && $0.anchorId == anchorId }
    }
}

struct StoryKey: Codable, Hashable, Sendable {
    let storyId: String
    let editionId: String
}

struct CatalogStory: Codable, Identifiable, Hashable, Sendable {
    let manifest: StoryManifest
    let manifestURL: URL
    var catalogURL: URL? = nil

    var id: StoryKey { StoryKey(storyId: manifest.storyId, editionId: manifest.editionId) }
    var chapters: [StoryManifest.Chapter] { manifest.audiobook?.chapters ?? [] }
    var episodes: [StoryManifest.Clip] { manifest.video?.episodes ?? [] }
    var trailers: [StoryManifest.Clip] { manifest.video?.trailers ?? [] }

    func canPlay(_ chapter: StoryManifest.Chapter) -> Bool {
        (chapter.access ?? manifest.audiobook?.access)?.permitsPreview == true
    }

    func canPlay(_ clip: StoryManifest.Clip) -> Bool {
        (clip.access ?? manifest.video?.access)?.permitsPreview == true
    }

    func asset(_ reference: String) throws -> URL {
        let url = try StoryCatalog.resolve(reference, relativeTo: manifestURL)
        return StoryDownloads.cachedAsset(url, in: self) ?? url
    }
}
