import SwiftUI

struct StoryDiscoverView: View {
    struct FeedItem: Identifiable {
        struct ID: Hashable {
            let story: StoryKey
            let clip: String
        }
        let story: CatalogStory
        let clip: StoryManifest.Clip
        var id: ID { ID(story: story.id, clip: clip.id) }
    }

    let stories: [CatalogStory]
    let library: StoryLibraryState
    let audio: StoryAudioPlayer
    let active: Bool
    let onStory: (CatalogStory, StoryManifest.Handoff?) -> Void
    let onEpisode: (CatalogStory, StoryManifest.Clip) -> Void
    let onRead: (CatalogStory, StoryManifest.Handoff?) -> Void
    let onListen: (CatalogStory, StoryManifest.Handoff?) -> Void

    @State private var current: FeedItem.ID?

    private var items: [FeedItem] {
        let trailers = stories.compactMap { story in
            story.trailers.first(where: story.canPlay).map { FeedItem(story: story, clip: $0) }
        }
        return trailers + stories.compactMap { story in
            story.episodes.first(where: story.canPlay).map { FeedItem(story: story, clip: $0) }
        }
    }

    var body: some View {
        if items.isEmpty {
            ContentUnavailableView("No Videos to Discover", systemImage: "film",
                                   description: Text("Try another language or review your hidden stories and muted tags in Profile."))
        } else {
            let feed = items
            let selected = current ?? feed.first?.id
            let index = feed.firstIndex { $0.id == selected }
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    ForEach(Array(feed.enumerated()), id: \.element.id) { offset, item in
                        StoryVideoView(
                            story: item.story, clip: item.clip, active: active && item.id == selected,
                            preload: active && index.map { offset == $0 + 1 } == true,
                            episodeMode: false, startAt: 0, audio: audio
                        ) {
                            actions(item)
                        }
                        .containerRelativeFrame([.horizontal, .vertical])
                        .id(item.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $current)
            .background(.black)
            .onChange(of: feed.map(\.id), initial: true) { _, ids in
                if !ids.contains(where: { $0 == current }) { current = ids.first }
            }
        }
    }

    private func actions(_ item: FeedItem) -> some View {
        let story = item.story
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { formatActions(item) }
            VStack(alignment: .leading, spacing: 8) { formatActions(item) }
        }
        .overlay(alignment: .topTrailing) {
            Menu {
                Button("Hide Story", systemImage: "eye.slash") { library.hide(story.id) }
                if let tags = story.manifest.tags?.values, !tags.isEmpty {
                    Menu("Mute Tag") {
                        ForEach(Array(Set(tags)).sorted(), id: \.self) { tag in
                            Button(tag.replacingOccurrences(of: "_", with: " ").capitalized) { library.mute(tag) }
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis").padding(8)
            }
            .accessibilityLabel("Discovery Options")
            .offset(y: -44)
        }
    }

    @ViewBuilder
    private func formatActions(_ item: FeedItem) -> some View {
        let story = item.story
        if story.manifest.ebook?.access.permitsPreview == true {
            Button("Read") { onRead(story, item.clip.handoff) }
        }
        if story.chapters.contains(where: story.canPlay) {
            Button("Listen") { onListen(story, item.clip.handoff) }
                .accessibilityIdentifier("feed-listen-\(story.id.editionId)")
        }
        if story.episodes.contains(item.clip) {
            Button("Watch") { onEpisode(story, item.clip) }
        }
        Button("Story") { onStory(story, item.clip.handoff) }
        Button {
            library.toggleSave(story.id)
        } label: {
            Image(systemName: library.isSaved(story.id) ? "bookmark.fill" : "bookmark")
        }
        .accessibilityLabel(library.isSaved(story.id) ? "Remove Saved Story" : "Save Story")
    }
}
