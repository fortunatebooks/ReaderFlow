import SwiftData
import SwiftUI

struct StoryshiftView: View {
    var discoveryEnabled = true
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var library = StoryLibraryState()
    @State private var audio = StoryAudioPlayer()
    @State private var stories: [CatalogStory] = []
    @State private var selection: AppTab = .discover
    @State private var route: Route?
    @State private var showingRoute = false
    @State private var catalogError: String?
    @State private var actionError: String?
    @State private var loading = true
    @State private var isFetching = false
    @State private var importing = false
    @State private var downloads = StoryDownloads()
    @State private var pendingDownloads: [StoryKey: Double] = [:]
    @State private var downloadTasks: [StoryKey: Task<Void, Never>] = [:]
    @State private var downloaded: Set<StoryKey> = []
    @State private var librarySearch = ""
    @State private var catalogSearch = ""
    @AppStorage("storyshift.feedLanguage") private var language = ""

    private enum AppTab { case discover, library, profile }

    private struct Route {
        enum Destination {
            case imports(URL?)
            case browse
            case story(CatalogStory, StoryManifest.Handoff?)
            case reader(BookEntity, CatalogStory, StoryManifest.Handoff?)
            case audio
            case episode(CatalogStory, StoryManifest.Clip, Double)
        }

        let id = UUID()
        let destination: Destination
    }

    var body: some View {
        TabView(selection: $selection) {
            Tab("Discover", systemImage: "play.rectangle.on.rectangle", value: AppTab.discover) {
                discovery
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .topTrailing) {
                        if !stories.isEmpty {
                            Button {
                                show(.browse)
                            } label: {
                                Label("Browse", systemImage: "magnifyingglass")
                            }
                            .font(.subheadline.weight(.semibold))
                            .buttonStyle(.bordered)
                            .tint(.white)
                            .background(.black.opacity(0.7), in: .capsule)
                            .foregroundStyle(.white)
                            .padding(16)
                        }
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) { miniPlayer }
            }
            Tab("Library", systemImage: "books.vertical", value: AppTab.library) {
                libraryTab.safeAreaInset(edge: .bottom, spacing: 0) { miniPlayer }
            }
            Tab("Profile", systemImage: "person.crop.circle", value: AppTab.profile) {
                profile.safeAreaInset(edge: .bottom, spacing: 0) { miniPlayer }
            }
        }
        .task { await load() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { audio.flush() }
        }
        .onOpenURL { url in
            guard url.isFileURL else { return }
            selection = .library
            show(.imports(url))
        }
        .sheet(isPresented: $showingRoute, onDismiss: {
            if !showingRoute { route = nil }
        }) {
            if let route {
                Group {
                    if case let .imports(url) = route.destination {
                        LibraryView(incomingURL: url, onClose: { showingRoute = false })
                    } else {
                        NavigationStack {
                            destination(route.destination)
                                .toolbar {
                                    ToolbarItem(placement: .cancellationAction) {
                                        Button("Close") { showingRoute = false }
                                    }
                                }
                        }
                    }
                }
                .id(route.id)
            }
        }
        .alert("Couldn’t Open Story", isPresented: Binding(
            get: { actionError != nil }, set: { if !$0 { actionError = nil } }
        )) {
            Button("OK") { actionError = nil }
        } message: {
            Text(actionError ?? "")
        }
    }

    @ViewBuilder
    private var miniPlayer: some View {
        if let story = audio.story, let chapter = audio.chapter {
            HStack(spacing: 16) {
                Button {
                    show(.audio)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(story.manifest.title).font(.subheadline.weight(.semibold))
                        Text(chapter.title).font(.caption).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                Button { audio.toggle() } label: {
                    Image(systemName: audio.playing ? "pause.fill" : "play.fill")
                        .frame(width: 38, height: 38)
                }
                .disabled(audio.videoOwnsAudio)
                .accessibilityLabel(audio.playing ? "Pause Audiobook" : "Resume Audiobook")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(.regularMaterial)
        }
    }

    @ViewBuilder
    private var discovery: some View {
        if loading {
            ProgressView("Loading stories")
        } else if let catalogError, stories.isEmpty {
            ContentUnavailableView {
                Label("Catalog Unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(catalogError)
            } actions: {
                Button("Try Again") { Task { await load() } }.buttonStyle(.borderedProminent)
            }
        } else {
            StoryDiscoverView(
                stories: stories.filter {
                    library.appearsInFeed($0) && (language.isEmpty || $0.manifest.language == language)
                },
                library: library,
                audio: audio,
                active: discoveryEnabled && selection == .discover && route == nil,
                onStory: { show(.story($0, $1)) },
                onEpisode: { openEpisode($0, clip: $1, resume: true) },
                onRead: { story, handoff in
                    if library.previousBookID(for: story) != nil, handoff?.epubHref != nil {
                        show(.story(story, handoff))
                    } else {
                        Task { await openBook(story, handoff: handoff) }
                    }
                },
                onListen: { story, handoff in
                    if library.audio(for: story) != nil, handoff?.audioItemId != nil {
                        show(.story(story, handoff))
                    } else {
                        openAudio(story, handoff: handoff)
                    }
                }
            )
        }
    }

    private var libraryTab: some View {
        NavigationStack {
            List {
                Section("Stories") {
                    let saved = stories.filter { story in
                        let matches = librarySearch.isEmpty || story.manifest.title.localizedCaseInsensitiveContains(librarySearch)
                            || story.manifest.author.localizedCaseInsensitiveContains(librarySearch)
                        return matches && (library.isInLibrary(story.id) || downloaded.contains(story.id))
                    }
                    if saved.isEmpty {
                        Text(librarySearch.isEmpty ? "Save a story from Discover or start reading, listening, or watching." : "No matching stories.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(saved) { story in
                        Button {
                            show(.story(story, nil))
                        } label: {
                            storyRow(story)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Section("On This Device") {
                    Button("Imported Books", systemImage: "book") { show(.imports(nil)) }
                }
            }
            .navigationTitle("Library")
            .toolbar {
                Button("Browse Catalog", systemImage: "magnifyingglass") { show(.browse) }
                    .disabled(stories.isEmpty)
            }
            .searchable(text: $librarySearch, prompt: "Find a saved story")
            .refreshable { await load() }
        }
    }

    private var profile: some View {
        NavigationStack {
            List {
                Section("Discover") {
                    Picker("Language", selection: $language) {
                        Text("All Languages").tag("")
                        ForEach(Set(stories.map(\.manifest.language)).sorted(), id: \.self) { code in
                            Text(Locale.current.localizedString(forIdentifier: code) ?? code).tag(code)
                        }
                    }
                    ForEach(library.mutedTags.sorted(), id: \.self) { tag in
                        LabeledContent(tag.replacingOccurrences(of: "_", with: " ").capitalized) {
                            Button("Unmute") { library.unmute(tag) }
                        }
                    }
                    if library.hasHiddenStories {
                        Button("Restore Hidden Stories") { library.restoreHidden() }
                    }
                }
                Section("Reading") {
                    NavigationLink("Reader Settings") { SettingsView() }
                }
            }
            .navigationTitle("Profile")
        }
    }

    private func storyRow(_ story: CatalogStory) -> some View {
        HStack(spacing: 12) {
            StoryArtwork(story: story, path: story.manifest.coverPath, fallback: "book")
                .frame(width: 42, height: 60)
                .clipShape(.rect(cornerRadius: 4))
            VStack(alignment: .leading) {
                Text(story.manifest.title).font(.headline)
                Text(story.manifest.author).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    @ViewBuilder
    private func destination(_ destination: Route.Destination) -> some View {
        switch destination {
        case .imports:
            EmptyView()
        case .browse:
            let matches = stories.filter { story in
                let manifest = story.manifest
                return catalogSearch.isEmpty || (
                    [manifest.title, manifest.author] + (manifest.tags?.values ?? [])
                ).contains { $0.localizedCaseInsensitiveContains(catalogSearch) }
            }
            List(matches) { story in
                Button { show(.story(story, nil)) } label: { storyRow(story) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("catalog-story-\(story.id.editionId)")
            }
            .overlay {
                if matches.isEmpty { ContentUnavailableView.search(text: catalogSearch) }
            }
            .searchable(text: $catalogSearch, prompt: "Titles, authors, or tags")
            .navigationTitle("Browse Catalog")
            .navigationBarTitleDisplayMode(.inline)
        case let .story(story, handoff):
            StoryDetailsView(
                story: story, library: library, handoff: handoff,
                openBook: { target in Task { await openBook(story, handoff: target) } },
                openAudio: { target in openAudio(story, handoff: target) },
                openEpisode: { openEpisode(story, clip: $0, resume: true) },
                downloaded: downloaded.contains(story.id),
                downloadProgress: pendingDownloads[story.id],
                onDownload: { startDownload(story) },
                onCancelDownload: { downloadTasks[story.id]?.cancel() },
                onRemoveDownload: { removeDownload(story) }
            )
            .overlay {
                if importing { ProgressView("Opening Ebook").padding().background(.regularMaterial, in: .capsule) }
            }
        case let .reader(book, story, handoff):
            ReaderView(
                book: book,
                initialPosition: handoff.map { ReaderInitialPosition(progress: 0, href: $0.epubHref, anchorId: $0.anchorId) },
                onListen: story.chapters.contains(where: story.canPlay) ? { position in
                    let href = position?.href
                    let chapter = story.chapters.first { $0.epubHref == href }
                    let anchor = href.flatMap { href in
                        position?.anchorId.flatMap { story.manifest.anchor(href: href, anchorId: $0) }
                    }
                    let target = StoryManifest.Handoff(
                        epubHref: nil, anchorId: anchor?.anchorId, audioItemId: anchor?.audioItemId ?? chapter?.id,
                        audioStartSec: anchor?.audioStartSec,
                        label: anchor != nil ? "Listen from This Passage" : "Listen from Chapter Start"
                    )
                    show(.story(story, target.audioItemId == nil ? nil : target))
                } : nil
            )
        case .audio:
            StoryAudiobookView(audio: audio) { story, handoff in show(.story(story, handoff)) }
        case let .episode(story, clip, position):
            StoryVideoView(
                story: story, clip: clip, active: true, preload: true, episodeMode: true,
                startAt: position, audio: audio,
                onProgress: { library.saveEpisode(clip, in: story, at: $0) },
                onFinished: { advanceEpisode(story, after: clip) }
            ) {
                Button("Story Details") { show(.story(story, clip.handoff)) }
            }
            .id(clip.id)
            .navigationTitle(clip.title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func load() async {
        guard !Task.isCancelled, !isFetching else { return }
        isFetching = true
        defer {
            loading = false
            isFetching = false
        }
        let configured = ProcessInfo.processInfo.environment["STORYSHIFT_CATALOG_URL"]
            ?? Bundle.main.object(forInfoDictionaryKey: "StoryshiftCatalogURL") as? String
        let url = configured.flatMap { $0.isEmpty ? nil : URL(string: $0) }
            ?? Bundle.main.url(forResource: "catalog", withExtension: "json", subdirectory: "StoryCatalog")
        if stories.isEmpty, let url, !url.isFileURL {
            stories = StoryDownloads.downloadedStories(catalog: url)
            updateDownloadedStories()
        }
        loading = stories.isEmpty
        do {
            guard let url, url.isFileURL || url.scheme == "https" else { throw StoryCatalog.unavailable }
            let loaded = try await ManifestStoriesClient(indexURL: url).fetchStories()
            guard !Task.isCancelled else { return }
            stories = loaded
            updateDownloadedStories()
            catalogError = nil
        } catch is CancellationError {
        } catch {
            catalogError = error.localizedDescription
        }
    }

    private func updateDownloadedStories() {
        downloaded = Set(stories.filter(StoryDownloads.isDownloaded).map(\.id))
    }

    private func startDownload(_ story: CatalogStory) {
        guard downloadTasks[story.id] == nil else { return }
        pendingDownloads[story.id] = 0
        downloadTasks[story.id] = Task {
            defer {
                pendingDownloads[story.id] = nil
                downloadTasks[story.id] = nil
            }
            do {
                try await downloads.download(story) { completed, total in
                    await MainActor.run { pendingDownloads[story.id] = Double(completed) / Double(total) }
                }
                downloaded.insert(story.id)
            } catch is CancellationError {
            } catch {
                if !Task.isCancelled { actionError = error.localizedDescription }
            }
        }
    }

    private func removeDownload(_ story: CatalogStory) {
        Task {
            do {
                try await downloads.remove(story)
                downloaded.remove(story.id)
            } catch {
                actionError = error.localizedDescription
            }
        }
    }

    private func openBook(_ story: CatalogStory, handoff: StoryManifest.Handoff?) async {
        guard !importing else { return }
        importing = true
        defer { importing = false }
        do {
            let previousID = library.previousBookID(for: story)
            let previousLocator: ReaderLocator?
            if let previousID {
                previousLocator = try modelContext.fetch(FetchDescriptor<BookEntity>(
                    predicate: #Predicate { $0.id == previousID }
                )).first?.readerLocator
            } else {
                previousLocator = nil
            }
            let book = try await CatalogBookImporter(context: modelContext, library: library).open(story)
            guard !Task.isCancelled else { return }
            var target = handoff
            if target == nil, book.id != previousID, book.readerLocator == nil, let previousLocator {
                let anchor = story.manifest.syncAnchors?.first {
                    $0.anchorId == previousLocator.anchorId && $0.epubHref == previousLocator.href
                }
                target = .init(epubHref: anchor?.epubHref ?? previousLocator.href, anchorId: anchor?.anchorId,
                               audioItemId: nil, audioStartSec: nil, label: nil)
            }
            if audio.story?.id == story.id { audio.pause() }
            show(.reader(book, story, target))
        } catch is CancellationError {
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func openAudio(_ story: CatalogStory, handoff: StoryManifest.Handoff?) {
        audio.connect(to: library)
        let bookmark = library.audio(for: story)
        if handoff == nil, audio.story?.id == story.id, audio.chapter != nil,
           audio.story?.manifest.contentRevision == story.manifest.contentRevision {
            audio.resume()
            show(.audio)
            return
        }
        let mapped = bookmark?.anchorId.flatMap { id in
            story.manifest.syncAnchors?.first { $0.anchorId == id && $0.audioItemId == bookmark?.itemId }
        }
        let targetID = handoff?.audioItemId ?? mapped?.audioItemId ?? bookmark?.itemId
        guard let chapter = story.chapters.first(where: { $0.id == targetID && story.canPlay($0) })
            ?? story.chapters.first(where: story.canPlay) else { return }
        let seconds: Double
        if let handoff {
            seconds = chapter.id == handoff.audioItemId ? handoff.audioStartSec ?? 0 : 0
        } else if bookmark?.contentRevision == story.manifest.contentRevision, bookmark?.itemId == chapter.id {
            seconds = bookmark?.positionSec ?? 0
        } else {
            seconds = mapped?.audioItemId == chapter.id ? mapped?.audioStartSec ?? 0 : 0
        }
        audio.start(story, chapter: chapter, at: seconds >= chapter.durationSec - 0.25 ? 0 : seconds)
        show(.audio)
    }

    private func openEpisode(_ story: CatalogStory, clip: StoryManifest.Clip, resume: Bool) {
        let saved = library.episode(for: story)
        let position = resume && saved?.itemId == clip.id && saved?.contentRevision == story.manifest.contentRevision
            ? saved?.positionSec ?? 0 : 0
        show(.episode(story, clip, position < clip.durationSec - 0.25 ? position : 0))
    }

    private func advanceEpisode(_ story: CatalogStory, after clip: StoryManifest.Clip) {
        guard let index = story.episodes.firstIndex(of: clip), story.episodes.indices.contains(index + 1) else { return }
        let next = story.episodes[index + 1]
        if story.canPlay(next) {
            library.saveEpisode(next, in: story, at: 0)
            openEpisode(story, clip: next, resume: false)
        }
    }

    private func show(_ destination: Route.Destination) {
        route = Route(destination: destination)
        showingRoute = true
    }
}
