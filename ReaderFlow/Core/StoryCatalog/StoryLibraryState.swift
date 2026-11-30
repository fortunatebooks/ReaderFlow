import Foundation
import Observation

@MainActor
@Observable
final class StoryLibraryState {
    struct Bookmark: Codable, Equatable {
        let itemId: String
        let positionSec: Double
        let contentRevision: String
        let anchorId: String?
    }

    private struct Record: Codable {
        var saved = false
        var bookID: UUID?
        var bookRevision: String?
        var audio: Bookmark?
        var episode: Bookmark?
    }

    private struct Storage: Codable {
        var records: [StoryKey: Record] = [:]
        var hidden: Set<StoryKey> = []
        var muted: Set<String> = []
    }

    private var storage: Storage
    private let defaults: UserDefaults
    private let storageKey = "storyshift.library.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        storage = defaults.data(forKey: storageKey)
            .flatMap { try? JSONDecoder().decode(Storage.self, from: $0) } ?? Storage()
    }

    var mutedTags: Set<String> { storage.muted }
    var hasHiddenStories: Bool { !storage.hidden.isEmpty }

    func appearsInFeed(_ story: CatalogStory) -> Bool {
        !storage.hidden.contains(story.id)
            && storage.muted.isDisjoint(with: story.manifest.tags?.values ?? [])
    }

    func isInLibrary(_ id: StoryKey) -> Bool {
        guard let record = storage.records[id] else { return false }
        return record.saved || record.bookID != nil || record.audio != nil || record.episode != nil
    }

    func isSaved(_ id: StoryKey) -> Bool { storage.records[id]?.saved == true }

    func toggleSave(_ id: StoryKey) {
        storage.records[id, default: Record()].saved.toggle()
        persist()
    }

    func hide(_ id: StoryKey) {
        storage.hidden.insert(id)
        persist()
    }

    func restoreHidden() {
        storage.hidden.removeAll()
        persist()
    }

    func mute(_ tag: String) {
        storage.muted.insert(tag)
        persist()
    }

    func unmute(_ tag: String) {
        storage.muted.remove(tag)
        persist()
    }

    func bookID(for story: CatalogStory) -> UUID? {
        let record = storage.records[story.id]
        return record?.bookRevision == story.manifest.contentRevision ? record?.bookID : nil
    }

    func previousBookID(for story: CatalogStory) -> UUID? { storage.records[story.id]?.bookID }

    func linkBook(_ id: UUID, to story: CatalogStory) {
        storage.records[story.id, default: Record()].bookID = id
        storage.records[story.id, default: Record()].bookRevision = story.manifest.contentRevision
        persist()
    }

    func audio(for story: CatalogStory) -> Bookmark? { storage.records[story.id]?.audio }
    func episode(for story: CatalogStory) -> Bookmark? { storage.records[story.id]?.episode }

    func saveAudio(_ chapter: StoryManifest.Chapter, in story: CatalogStory, at seconds: Double) {
        guard seconds.isFinite, seconds >= 0 else { return }
        let bookmark = Bookmark(
            itemId: chapter.id, positionSec: seconds, contentRevision: story.manifest.contentRevision,
            anchorId: story.manifest.anchor(audioItemId: chapter.id, seconds: seconds)?.anchorId
        )
        guard storage.records[story.id]?.audio != bookmark else { return }
        storage.records[story.id, default: Record()].audio = bookmark
        persist()
    }

    func saveEpisode(_ episode: StoryManifest.Clip, in story: CatalogStory, at seconds: Double) {
        guard seconds.isFinite, seconds >= 0 else { return }
        let bookmark = Bookmark(
            itemId: episode.id, positionSec: seconds,
            contentRevision: story.manifest.contentRevision, anchorId: nil
        )
        guard storage.records[story.id]?.episode != bookmark else { return }
        storage.records[story.id, default: Record()].episode = bookmark
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(storage) {
            defaults.set(data, forKey: storageKey)
        }
    }
}
