import Foundation

protocol StoriesBackendClient: Sendable {
    func fetchStories() async throws -> [CatalogStory]
}

enum StoryCatalog: LocalizedError {
    case invalidReference
    case invalidManifest
    case unavailable

    var errorDescription: String? {
        switch self {
        case .invalidReference: "This story contains an invalid media location."
        case .invalidManifest: "This story package is invalid or uses an unsupported version."
        case .unavailable: "The catalog could not be loaded."
        }
    }

    static func resolve(_ reference: String, relativeTo manifest: URL) throws -> URL {
        if let absolute = URL(string: reference), absolute.scheme != nil {
            guard absolute.scheme?.lowercased() == "https", absolute.host != nil,
                  absolute.user == nil, absolute.password == nil else { throw invalidReference }
            return absolute
        }
        guard !reference.isEmpty, !reference.hasPrefix("/"),
              !reference.contains("\\"),
              let decoded = reference.removingPercentEncoding,
              !decoded.contains("\\"),
              !decoded.split(separator: "/").contains("..")
        else { throw invalidReference }
        if manifest.isFileURL {
            let root = manifest.deletingLastPathComponent().resolvingSymlinksInPath()
            let asset = root.appending(path: decoded).resolvingSymlinksInPath()
            guard asset.path.hasPrefix(root.path + "/") else { throw invalidReference }
            return asset
        }
        guard let asset = URL(string: reference, relativeTo: manifest)?.absoluteURL,
              asset.scheme == "https", asset.host == manifest.host else { throw invalidReference }
        return asset
    }

    static func load(_ url: URL, session: URLSession = .shared) async throws -> CatalogStory {
        let data = try await contents(url, session: session)
        let story = try JSONDecoder().decode(StoryManifest.self, from: data)
        guard story.schemaVersion == 1, !story.storyId.isEmpty, !story.editionId.isEmpty,
              !story.contentRevision.isEmpty, !story.title.isEmpty, !story.language.isEmpty
        else { throw invalidManifest }

        let result = CatalogStory(manifest: story, manifestURL: url)
        let videos = result.trailers + result.episodes
        guard Set(result.chapters.map(\.id)).count == result.chapters.count,
              Set(videos.map(\.id)).count == videos.count,
              result.chapters.allSatisfy({ !$0.id.isEmpty && $0.durationSec > 0 }),
              videos.allSatisfy({ !$0.id.isEmpty && $0.durationSec > 0 })
        else { throw invalidManifest }
        for anchor in story.syncAnchors ?? [] {
            guard let chapter = result.chapters.first(where: { $0.id == anchor.audioItemId }),
                  !anchor.anchorId.isEmpty, !anchor.epubHref.isEmpty,
                  anchor.audioStartSec >= 0, anchor.audioEndSec > anchor.audioStartSec,
                  anchor.audioEndSec <= chapter.durationSec
            else { throw invalidManifest }
        }
        return result
    }

    static func contents(_ url: URL, session: URLSession = .shared) async throws -> Data {
        if url.isFileURL {
            return try Data(contentsOf: url)
        }
        let request = URLRequest(url: url, timeoutInterval: 15)
        let (data, response) = try await session.data(for: request)
        try check(response)
        return data
    }

    static func check(_ response: URLResponse) throws {
        guard let response = response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode),
              response.url?.scheme == "https" else { throw unavailable }
    }
}

struct ManifestStoriesClient: StoriesBackendClient {
    let indexURL: URL
    var session: URLSession = .shared

    private struct Index: Decodable {
        let schemaVersion: Int
        let manifests: [String]
    }

    func fetchStories() async throws -> [CatalogStory] {
        let bytes = try await StoryCatalog.contents(indexURL, session: session)
        let index = try JSONDecoder().decode(Index.self, from: bytes)
        guard index.schemaVersion == 1 else { throw StoryCatalog.invalidManifest }
        var stories: [CatalogStory] = []
        var seen: Set<StoryKey> = []
        for location in index.manifests {
            let url = try StoryCatalog.resolve(location, relativeTo: indexURL)
            var story = try await StoryCatalog.load(url, session: session)
            story.catalogURL = indexURL
            guard seen.insert(story.id).inserted else { throw StoryCatalog.invalidManifest }
            stories.append(story)
        }
        return stories
    }
}
