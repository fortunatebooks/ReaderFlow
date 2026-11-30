import SwiftUI

struct StoryDetailsView: View {
    let story: CatalogStory
    let library: StoryLibraryState
    let handoff: StoryManifest.Handoff?
    let openBook: (StoryManifest.Handoff?) -> Void
    let openAudio: (StoryManifest.Handoff?) -> Void
    let openEpisode: (StoryManifest.Clip) -> Void
    let downloaded: Bool
    let downloadProgress: Double?
    let onDownload: () -> Void
    let onCancelDownload: () -> Void
    let onRemoveDownload: () -> Void

    var body: some View {
        List {
            Section {
                HStack(alignment: .top, spacing: 16) {
                    StoryArtwork(story: story, path: story.manifest.coverPath, fallback: "book")
                        .frame(width: 92, height: 138)
                        .clipShape(.rect(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 8) {
                        Text(story.manifest.title)
                            .font(.system(.title2, design: .serif, weight: .semibold))
                        Text(story.manifest.author).foregroundStyle(.secondary)
                        if let blurb = story.manifest.blurb {
                            Text(blurb).font(.subheadline)
                        }
                    }
                }
                Button(
                    library.isSaved(story.id) ? "Unsave Story" : "Save Story",
                    systemImage: library.isSaved(story.id) ? "bookmark.fill" : "bookmark"
                ) {
                    library.toggleSave(story.id)
                }
            }

            if StoryDownloads.offersDownloads(story) {
                Section("Offline") {
                    if let downloadProgress {
                        ProgressView("Downloading", value: downloadProgress)
                        Button("Cancel Download", action: onCancelDownload)
                    } else if downloaded {
                        Button("Remove Download", systemImage: "trash", role: .destructive, action: onRemoveDownload)
                    } else {
                        Button("Download Available Media", systemImage: "arrow.down.circle", action: onDownload)
                    }
                }
            }

            if let ebook = story.manifest.ebook {
                Section("Ebook") {
                    if ebook.access.permitsPreview {
                        Button(library.previousBookID(for: story) != nil ? "Resume Reading" : "Read Ebook", systemImage: "book") {
                            openBook(nil)
                        }
                        if let handoff, handoff.epubHref != nil {
                            let label = handoff.label?.isEmpty == false ? handoff.label!
                                : (handoff.anchorId == nil ? "Read from Chapter Start" : "Read from This Passage")
                            Button(label, systemImage: "arrow.turn.down.right") {
                                openBook(handoff)
                            }
                        }
                    } else {
                        Text("Ebook unavailable").foregroundStyle(.secondary)
                    }
                }
            }

            if !story.chapters.isEmpty {
                Section("Audiobook") {
                    if story.manifest.audiobook?.aiGenerated == true {
                        Label("AI-generated narration", systemImage: "waveform").foregroundStyle(.secondary)
                    }
                    if story.chapters.contains(where: story.canPlay) {
                        Button(library.audio(for: story) != nil ? "Resume Listening" : "Play Audiobook",
                               systemImage: "headphones") {
                            openAudio(nil)
                        }
                    }
                    if let handoff,
                       story.chapters.contains(where: { $0.id == handoff.audioItemId && story.canPlay($0) }) {
                        let label = handoff.label?.isEmpty == false ? handoff.label!
                            : (handoff.anchorId == nil ? "Listen from Chapter Start" : "Listen from This Passage")
                        Button(label, systemImage: "arrow.turn.down.right") {
                            openAudio(handoff)
                        }
                    }
                    ForEach(story.chapters) { chapter in
                        Button {
                            openAudio(.init(epubHref: chapter.epubHref, anchorId: nil, audioItemId: chapter.id,
                                            audioStartSec: 0, label: nil))
                        } label: {
                            LabeledContent(chapter.title, value: story.canPlay(chapter) ? clock(chapter.durationSec) : "Unavailable")
                        }
                        .disabled(!story.canPlay(chapter))
                    }
                }
            }

            if !story.episodes.isEmpty {
                Section("Episodes") {
                    if story.manifest.video?.aiGenerated == true {
                        Label("AI-generated video", systemImage: "film").foregroundStyle(.secondary)
                    }
                    if let bookmark = library.episode(for: story),
                       let episode = story.episodes.first(where: { $0.id == bookmark.itemId && story.canPlay($0) }) {
                        Button("Continue Watching", systemImage: "play.rectangle") { openEpisode(episode) }
                    }
                    ForEach(story.episodes) { episode in
                        Button {
                            openEpisode(episode)
                        } label: {
                            LabeledContent(
                                episode.episodeNumber.map { "\($0). \(episode.title)" } ?? episode.title,
                                value: story.canPlay(episode) ? clock(episode.durationSec) : "Unavailable"
                            )
                        }
                        .disabled(!story.canPlay(episode))
                    }
                }
            }
        }
        .navigationTitle("Story")
        .navigationBarTitleDisplayMode(.inline)
    }
}

func clock(_ seconds: Double) -> String {
    let whole = Int(max(0, seconds.isFinite ? min(seconds, 359_999) : 0))
    if whole >= 3600 {
        return String(format: "%d:%02d:%02d", whole / 3600, (whole % 3600) / 60, whole % 60)
    }
    return String(format: "%d:%02d", whole / 60, whole % 60)
}
