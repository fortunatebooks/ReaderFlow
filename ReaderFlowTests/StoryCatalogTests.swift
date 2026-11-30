import Foundation
import Testing
@testable import ReaderFlow

struct StoryCatalogTests {
    @Test func bundledCatalogSupportsPartialFormatsAndPlayableAssets() async throws {
        let stories = try await sampleStories()
        let full = try #require(stories.first { $0.id.storyId == "last-light" })
        let partial = try #require(stories.first { $0.id.storyId == "borrowed-rain" })
        #expect(full.chapters.count == 2)
        #expect(full.episodes.count == 2)
        #expect(partial.chapters.isEmpty)
        #expect(partial.episodes.isEmpty)
        #expect(partial.trailers.count == 1)

        for story in stories {
            let ebook = try #require(story.manifest.ebook)
            let epub = try story.asset(ebook.epubPath)
            #expect(FileManager.default.fileExists(atPath: epub.path))
            for item in story.episodes + story.trailers {
                let video = try story.asset(item.videoPath)
                #expect(FileManager.default.fileExists(atPath: video.path))
                let captionsPath = try #require(item.captionsPath)
                let captions = try String(contentsOf: story.asset(captionsPath), encoding: .utf8)
                #expect(!StoryCaptions(captions).text(at: 1).isEmpty)
            }
        }
    }

    @Test func unmappedAudioAndEbookPassagesDoNotInventAHandoff() async throws {
        let story = try #require(try await sampleStories().first)
        let anchors = try #require(story.manifest.syncAnchors)
        let passage = try #require(anchors.dropFirst().first)
        #expect(story.manifest.anchor(audioItemId: passage.audioItemId, seconds: passage.audioStartSec) == passage)
        #expect(story.manifest.anchor(href: passage.epubHref, anchorId: passage.anchorId) == passage)
        #expect(story.manifest.anchor(href: "front-matter.xhtml", anchorId: passage.anchorId) == nil)
        #expect(story.manifest.anchor(href: passage.epubHref, anchorId: "removed-paragraph") == nil)
        #expect(story.manifest.anchor(audioItemId: passage.audioItemId, seconds: passage.audioEndSec + 600) == nil)
    }

    @Test func audioAnchorLookupHandlesShortPausesWithoutInventingAcrossLongGaps() {
        let manifest = StoryManifest(
            schemaVersion: 1, storyId: "gap-test", editionId: "en", contentRevision: "1",
            title: "Gap Test", author: "Test", language: "en", blurb: nil, coverPath: nil,
            tags: nil, ebook: nil, audiobook: nil, video: nil,
            syncAnchors: [
                .init(anchorId: "p1", epubHref: "ch1.xhtml", audioItemId: "ch1", audioStartSec: 2, audioEndSec: 10),
                .init(anchorId: "p2", epubHref: "ch1.xhtml", audioItemId: "ch1", audioStartSec: 12.5, audioEndSec: 20),
                .init(anchorId: "p3", epubHref: "ch1.xhtml", audioItemId: "ch1", audioStartSec: 50, audioEndSec: 60),
            ]
        )
        #expect(manifest.anchor(audioItemId: "ch1", seconds: 1.0) == nil)
        #expect(manifest.anchor(audioItemId: "ch1", seconds: 11.2)?.anchorId == "p1")
        #expect(manifest.anchor(audioItemId: "ch1", seconds: 30.0) == nil)
        #expect(manifest.anchor(audioItemId: "ch1", seconds: 60.0)?.anchorId == "p3")
        #expect(manifest.anchor(audioItemId: "ch1", seconds: 61.0) == nil)
    }

    @Test @MainActor func independentBookmarksAndTasteSurviveRelaunch() async throws {
        let story = try #require(try await sampleStories().first)
        let chapter = try #require(story.chapters.first)
        let episode = try #require(story.episodes.last)
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let session = StoryLibraryState(defaults: defaults)
        session.saveAudio(chapter, in: story, at: 8)
        session.saveEpisode(episode, in: story, at: 2)
        session.hide(story.id)
        let reopened = StoryLibraryState(defaults: defaults)

        #expect(reopened.audio(for: story)?.itemId == chapter.id)
        #expect(reopened.audio(for: story)?.positionSec == 8)
        #expect(reopened.episode(for: story)?.itemId == episode.id)
        #expect(reopened.episode(for: story)?.positionSec == 2)
        #expect(!reopened.appearsInFeed(story))
        #expect(reopened.isInLibrary(story.id))
    }

    @Test func relativeAssetReferencesStayInsideTheirPackage() throws {
        let root = URL(filePath: "/tmp/test-story")
        let manifest = root.appending(path: "storypack.json")
        #expect(try StoryCatalog.resolve("media/a.mp4", relativeTo: manifest).lastPathComponent == "a.mp4")
        #expect(throws: StoryCatalog.self) {
            try StoryCatalog.resolve("%2e%2e/private.txt", relativeTo: manifest)
        }
        #expect(throws: StoryCatalog.self) {
            try StoryCatalog.resolve("file:///tmp/outside.epub", relativeTo: manifest)
        }
        #expect(throws: StoryCatalog.self) {
            try StoryCatalog.resolve("http://media.example.com/video.mp4", relativeTo: manifest)
        }
    }

    @Test func remoteIndexResolvesManifestAndMediaURLs() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [CatalogTestURLProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let url = try #require(URL(string: "https://catalog.example.test/beta/catalog.json"))

        let stories = try await ManifestStoriesClient(indexURL: url, session: session).fetchStories()
        let story = try #require(stories.first)
        let clip = try #require(story.trailers.first)
        #expect(story.id.storyId == "remote-fixture")
        #expect(story.catalogURL == url)
        #expect(try story.asset(clip.videoPath).absoluteString == "https://catalog.example.test/beta/sample/clips/intro.mp4")
        #expect(story.canPlay(clip))
        let episode = try #require(story.episodes.first)
        #expect(!story.canPlay(episode))
    }

    private func sampleStories() async throws -> [CatalogStory] {
        let index = try #require(Bundle.main.url(
            forResource: "catalog", withExtension: "json", subdirectory: "StoryCatalog"
        ))
        return try await ManifestStoriesClient(indexURL: index).fetchStories()
    }
}


private final class CatalogTestURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "catalog.example.test" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        let payload: String
        switch url.path {
        case "/beta/catalog.json":
            payload = #"{"schemaVersion":1,"manifests":["sample/storypack.json"]}"#
        case "/beta/sample/storypack.json":
            payload = """
            {
              "schemaVersion":1,
              "storyId":"remote-fixture",
              "editionId":"en",
              "contentRevision":"1",
              "title":"Remote story",
              "author":"Test",
              "language":"en",
              "video":{
                "access":"paid_sub",
                "trailers":[{"itemId":"intro","title":"Intro","videoPath":"clips/intro.mp4","durationSec":9,"access":"free_preview"}],
                "episodes":[{"itemId":"ep1","title":"Episode","videoPath":"clips/ep1.m3u8","durationSec":60}]
              }
            }
            """
        default:
            client?.urlProtocol(self, didFailWithError: URLError(.fileDoesNotExist))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(payload.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
