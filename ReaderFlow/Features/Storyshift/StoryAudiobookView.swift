import SwiftUI

struct StoryAudiobookView: View {
    let audio: StoryAudioPlayer
    let onRead: (CatalogStory, StoryManifest.Handoff?) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("storyshift.audioDisplay") private var display: Display = .cover
    @State private var scrub: Double?
    @State private var showingChapters = false

    private enum Display: String, CaseIterable {
        case cover = "Cover"
        case visual = "Visual"
        case minimal = "Minimal"
    }

    var body: some View {
        if let story = audio.story, let chapter = audio.chapter {
            ScrollView {
                VStack(spacing: 20) {
                    if display != .minimal, scenePhase == .active {
                        let path = artwork(story, chapter: chapter)
                        StoryArtwork(story: story, path: path, fallback: "headphones")
                            .id(path)
                            .transition(.opacity)
                            .animation(scenePhase == .active && !reduceMotion ? .easeInOut(duration: 0.6) : nil, value: path)
                            .frame(maxWidth: 290, idealHeight: 280)
                            .frame(height: 280)
                            .clipShape(.rect(cornerRadius: 14))
                    }
                    VStack(spacing: 6) {
                        Text(story.manifest.title).font(.system(.title, design: .serif, weight: .semibold))
                        Text(chapter.title).foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)
                    Slider(
                        value: Binding(get: { scrub ?? audio.position }, set: { scrub = $0 }),
                        in: 0...max(chapter.durationSec, 0.01)
                    ) { editing in
                        if !editing, let scrub {
                            audio.seek(to: scrub)
                            self.scrub = nil
                        }
                    }
                    .accessibilityLabel("Audiobook Position")
                    HStack {
                        Text(clock(scrub ?? audio.position))
                        Spacer()
                        Text("-" + clock(chapter.durationSec - (scrub ?? audio.position)))
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)

                    HStack(spacing: 30) {
                        Button { audio.skip(-15) } label: { Image(systemName: "gobackward.15") }
                            .accessibilityLabel("Back 15 Seconds")
                        Button { audio.toggle() } label: {
                            Image(systemName: audio.playing ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 57))
                        }
                        .accessibilityLabel(audio.playing ? "Pause Audiobook" : "Play Audiobook")
                        Button { audio.skip(15) } label: { Image(systemName: "goforward.15") }
                            .accessibilityLabel("Forward 15 Seconds")
                    }
                    .font(.title2)
                    .buttonStyle(.borderless)

                    HStack(spacing: 20) {
                        Menu {
                            ForEach([Float(0.75), 1, 1.25, 1.5, 1.75, 2, 2.5], id: \.self) { speed in
                                Button(speed.formatted() + "×") { audio.setSpeed(speed) }
                            }
                        } label: {
                            Text(audio.speed.formatted() + "×")
                        }
                        .accessibilityLabel("Playback Speed")
                        Menu("Sleep Timer", systemImage: "moon") {
                            Button("Off") { audio.setSleepTimer(minutes: nil) }
                            Button("End of Chapter") { audio.setSleepTimer(minutes: nil, endOfChapter: true) }
                            ForEach([15, 30, 60], id: \.self) { minutes in
                                Button("\(minutes) Minutes") { audio.setSleepTimer(minutes: minutes) }
                            }
                        }
                        Button("Chapters", systemImage: "list.bullet") { showingChapters = true }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.bordered)

                    if story.manifest.ebook?.access.permitsPreview == true {
                        Button("Read Ebook", systemImage: "book") {
                            let anchor = story.manifest.anchor(audioItemId: chapter.id, seconds: audio.position)
                            let href = anchor?.epubHref ?? chapter.epubHref
                            let handoff = href.map {
                                StoryManifest.Handoff(epubHref: $0, anchorId: anchor?.anchorId, audioItemId: nil,
                                                      audioStartSec: nil, label: nil)
                            }
                            onRead(story, handoff)
                        }
                        .buttonStyle(.bordered)
                    }
                    if let error = audio.error {
                        Text(error).font(.callout).foregroundStyle(.secondary)
                        Button("Retry") { audio.start(story, chapter: chapter, at: audio.position) }
                    }
                }
                .padding(22)
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Now Playing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Menu("Display", systemImage: "ellipsis.circle") {
                    Picker("Display", selection: $display) {
                        ForEach(Display.allCases, id: \.self) { option in Text(option.rawValue).tag(option) }
                    }
                }
            }
            .sheet(isPresented: $showingChapters) {
                NavigationStack {
                    List(story.chapters) { item in
                        Button {
                            audio.start(story, chapter: item)
                            showingChapters = false
                        } label: {
                            LabeledContent(item.title, value: story.canPlay(item) ? clock(item.durationSec) : "Unavailable")
                        }
                        .disabled(!story.canPlay(item))
                    }
                    .navigationTitle("Chapters")
                    .toolbar { Button("Done") { showingChapters = false } }
                }
            }
        }
    }

    private func artwork(_ story: CatalogStory, chapter: StoryManifest.Chapter) -> String? {
        guard scenePhase == .active, display == .visual else { return story.manifest.coverPath }
        return chapter.visualCues?.first { $0.startSec <= audio.position && audio.position < $0.endSec }?.imagePath
            ?? story.manifest.coverPath
    }
}
