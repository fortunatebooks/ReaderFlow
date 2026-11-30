import CryptoKit
import Foundation

actor StoryDownloads {
    enum Failure: LocalizedError {
        case empty
        case integrity

        var errorDescription: String? {
            switch self {
            case .empty: "This story has no downloadable media."
            case .integrity: "A downloaded file did not match the story package."
            }
        }
    }

    struct Asset {
        let reference: String
        var sizeBytes: Int64?
        var sha256: String?
    }

    func download(_ story: CatalogStory, progress: @escaping @Sendable (Int, Int) async -> Void) async throws {
        let files = FileManager.default
        let assets = try candidates(story)
        guard Self.offersDownloads(story), !assets.isEmpty else { throw Failure.empty }
        let destination = try Self.revisionDirectory(story)
        if Self.isDownloaded(story) { return }
        let parent = destination.deletingLastPathComponent()
        try files.createDirectory(at: parent, withIntermediateDirectories: true)
        let staging = parent.appendingPathComponent(".download-" + UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: staging) }
        await progress(0, assets.count)
        for (index, asset) in assets.enumerated() {
            try Task.checkCancellation()
            let source = try StoryCatalog.resolve(asset.reference, relativeTo: story.manifestURL)
            let (temporary, response) = try await URLSession.shared.download(from: source)
            defer { try? files.removeItem(at: temporary) }
            try StoryCatalog.check(response)
            try verify(temporary, against: asset)
            let target = Self.assetPath(source, in: staging)
            try files.moveItem(at: temporary, to: target)
            await progress(index + 1, assets.count)
        }
        let snapshot = try JSONEncoder().encode(story)
        try snapshot.write(to: staging.appendingPathComponent("story.json"), options: .atomic)
        try Task.checkCancellation()
        if !Self.isDownloaded(story) { try files.moveItem(at: staging, to: destination) }
        var excluded = destination
        var attributes = URLResourceValues()
        attributes.isExcludedFromBackup = true
        try? excluded.setResourceValues(attributes)
    }

    func remove(_ story: CatalogStory) throws {
        let revision = try Self.revisionDirectory(story)
        let parent = revision.deletingLastPathComponent()
        if FileManager.default.fileExists(atPath: parent.path) {
            try FileManager.default.removeItem(at: parent)
        }
    }

    static func offersDownloads(_ story: CatalogStory) -> Bool {
        guard !story.manifestURL.isFileURL else { return false }
        if story.manifest.ebook?.access.permitsPreview == true || story.chapters.contains(where: story.canPlay) {
            return true
        }
        return (story.trailers + story.episodes).contains { clip in
            guard story.canPlay(clip),
                  let url = try? StoryCatalog.resolve(clip.videoPath, relativeTo: story.manifestURL) else { return false }
            return url.pathExtension.lowercased() != "m3u8"
        }
    }

    static func isDownloaded(_ story: CatalogStory) -> Bool {
        guard let directory = try? revisionDirectory(story) else { return false }
        return FileManager.default.fileExists(atPath: directory.appendingPathComponent("story.json").path)
    }

    static func cachedAsset(_ remote: URL, in story: CatalogStory) -> URL? {
        guard !remote.isFileURL, let directory = try? revisionDirectory(story) else { return nil }
        let file = assetPath(remote, in: directory)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    static func downloadedStories(catalog indexURL: URL) -> [CatalogStory] {
        let files = FileManager.default
        guard let root = try? baseDirectory(),
              let directories = try? files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        else { return [] }
        var stories: [StoryKey: (CatalogStory, Date)] = [:]
        for directory in directories {
            let revisions = (try? files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            for revision in revisions {
                let file = revision.appendingPathComponent("story.json")
                guard let data = try? Data(contentsOf: file),
                      let story = try? JSONDecoder().decode(CatalogStory.self, from: data),
                      story.catalogURL == indexURL
                else { continue }
                let date = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                if stories[story.id].map({ $0.1 >= date }) != true { stories[story.id] = (story, date) }
            }
        }
        return stories.values.map(\.0).sorted { $0.manifest.title < $1.manifest.title }
    }

    private func candidates(_ story: CatalogStory) throws -> [Asset] {
        var references: [Asset] = []
        if let path = story.manifest.coverPath { references.append(Asset(reference: path)) }
        if let ebook = story.manifest.ebook, ebook.access.permitsPreview {
            references.append(Asset(reference: ebook.epubPath, sizeBytes: ebook.sizeBytes, sha256: ebook.sha256))
        }
        for chapter in story.chapters where story.canPlay(chapter) {
            references.append(Asset(reference: chapter.audioPath, sizeBytes: chapter.sizeBytes, sha256: chapter.sha256))
            references += (chapter.visualCues ?? []).map { Asset(reference: $0.imagePath) }
        }
        for clip in (story.trailers + story.episodes) where story.canPlay(clip) {
            let url = try StoryCatalog.resolve(clip.videoPath, relativeTo: story.manifestURL)
            guard url.pathExtension.lowercased() != "m3u8" else { continue }
            references.append(Asset(reference: clip.videoPath, sizeBytes: clip.sizeBytes, sha256: clip.sha256))
            if let path = clip.posterPath { references.append(Asset(reference: path)) }
            if let path = clip.captionsPath { references.append(Asset(reference: path)) }
        }
        var seen: Set<URL> = []
        return try references.filter {
            let url = try StoryCatalog.resolve($0.reference, relativeTo: story.manifestURL)
            var key = URLComponents(url: url, resolvingAgainstBaseURL: false)
            key?.query = nil
            key?.fragment = nil
            return !url.isFileURL && seen.insert(key?.url ?? url).inserted
        }
    }

    private func verify(_ file: URL, against asset: Asset) throws {
        if let count = asset.sizeBytes {
            let actual = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize
            guard let actual, Int64(actual) == count else { throw Failure.integrity }
        }
        if let expected = asset.sha256 {
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            var hash = SHA256()
            while let data = try handle.read(upToCount: 1_048_576), !data.isEmpty {
                try Task.checkCancellation()
                hash.update(data: data)
            }
            let actual = hash.finalize().map { String(format: "%02x", $0) }.joined()
            guard actual == expected.lowercased() else { throw Failure.integrity }
        }
    }

    private static func baseDirectory() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
            .appendingPathComponent("StoryshiftDownloads", isDirectory: true)
    }

    private static func revisionDirectory(_ story: CatalogStory) throws -> URL {
        let origin = story.catalogURL?.absoluteString ?? story.manifestURL.absoluteString
        let key = [origin, story.id.storyId, story.id.editionId].map(digest)
        return try baseDirectory()
            .appendingPathComponent(key.joined(separator: "-"), isDirectory: true)
            .appendingPathComponent(digest(story.manifest.contentRevision), isDirectory: true)
    }

    private static func assetPath(_ url: URL, in directory: URL) -> URL {
        var reference = URLComponents(url: url, resolvingAgainstBaseURL: false)
        reference?.query = nil
        reference?.fragment = nil
        let basename = digest(reference?.string ?? url.absoluteString)
        return directory.appendingPathComponent(basename).appendingPathExtension(url.pathExtension)
    }

    private static func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
