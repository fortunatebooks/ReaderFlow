import SwiftData
import SwiftUI
import UIKit

struct ReaderView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var settings: [ReaderSettingsEntity]
    @Query(sort: \ExcerptEntity.sortProgress) private var excerpts: [ExcerptEntity]
    let book: BookEntity
    let initialPosition: ReaderInitialPosition?
    let initialHighlightId: UUID?
    let initialProgressValue: Double
    private let routineProgressSaveInterval: TimeInterval = 1

    @State private var pendingInitialNavigationRequest: ReaderNavigationRequest?
    init(book: BookEntity, initialPosition: ReaderInitialPosition? = nil, initialHighlightId: UUID? = nil) {
        self.book = book
        self.initialPosition = initialPosition
        self.initialHighlightId = initialHighlightId
        let restorePosition = initialPosition ?? book.readerInitialPosition
        _pendingInitialNavigationRequest = State(initialValue: restorePosition.map {
            ReaderNavigationRequest(id: UUID(), position: $0, highlightId: initialHighlightId)
        })
        initialProgressValue = restorePosition?.progress ?? book.readingProgress
    }

    @State private var isScrolling = false
    @State private var speed: Double = 25
    @State private var showControls = true
    @State private var confirmationText: String?
    @State private var readerHTML: String?
    @State private var readerLoadError: String?
    @State private var persistenceError: String?
    @State private var showingTableOfContents = false
    @State private var showingSettings = false
    @State private var navigationRequest: ReaderNavigationRequest?
    @State private var progressRequestID: UUID?
    @State private var lastProgressMessage: ReaderProgressMessage?
    @State private var lastProgressSaveAt: Date?
    @State private var trailingProgressSaveTask: Task<Void, Never>?
    @State private var shouldPersistNextProgressImmediately = false
    @State private var readingProgressStore: ReadingProgressStore?
    @State private var bridgeToken = UUID().uuidString
    @State private var hasCompletedInitialAppear = false

    private var activeSettings: ReaderSettingsEntity {
        if let existing = settings.first {
            existing
        } else {
            ReaderSettingsEntity()
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ReaderWebView(
                html: currentReaderHTML,
                expectedBridgeToken: bridgeToken,
                expectedBookId: book.id,
                bookResourceRootURL: bookResourceRootURL,
                initialProgress: effectiveInitialProgress,
                navigationRequest: readerHTML == nil ? nil : effectiveNavigationRequest,
                highlights: readerHighlightPayloads,
                progressRequestID: progressRequestID,
                speed: $speed,
                isScrolling: $isScrolling,
                onProgress: saveProgress,
                onSelection: saveSelection,
                onReady: readerDidBecomeReady,
                onTap: toggleReaderPlayback,
                onSpeedAdjustment: adjustSpeed,
                onScrollStateChanged: readerScrollStateChanged,
                onNavigationApplied: readerNavigationApplied
            )
            .ignoresSafeArea()

            if showControls {
                ReaderControlsView(
                    isScrolling: isScrolling,
                    speed: $speed,
                    onTogglePlayback: { setReaderScrolling(!isScrolling) },
                    onShowSettings: {
                        pauseReaderAndFlushProgress()
                        showingSettings = true
                    }
                )
                .padding()
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }

            if let confirmationText {
                Text(confirmationText)
                    .font(.callout.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.thinMaterial, in: Capsule())
                    .padding(.bottom, 92)
            }

            if let readerLoadError {
                Text(readerLoadError)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(10)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                    .padding(.bottom, 140)
            }
        }
        .navigationTitle(book.title)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Could Not Save", isPresented: persistenceErrorPresentation) {
            Button("OK") { persistenceError = nil }
        } message: {
            Text(persistenceError ?? "")
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showingTableOfContents = true
                } label: {
                    Label("Contents", systemImage: "list.bullet")
                }
                .disabled(tableOfContentsEntries.isEmpty)

                NavigationLink {
                    BookExcerptsView(book: book) { excerpt in
                        navigateToExcerpt(excerpt)
                    }
                } label: {
                    Label("Excerpts", systemImage: "text.quote")
                }
            }
        }
        .onAppear {
            ensureSettings()
            ensureReadingProgressStore()
            speed = activeSettings.autoscrollSpeed
            guard !hasCompletedInitialAppear else { return }
            hasCompletedInitialAppear = true
            isScrolling = initialPosition == nil && book.lastOpenedAt != nil
            book.lastOpenedAt = .now
            book.lastOpenedSortKey = .now
            saveModelContext(failureMessage: "ReaderFlow could not record that this book was opened.")
            showExcerptJumpConfirmationIfNeeded()
        }
        .onDisappear {
            trailingProgressSaveTask?.cancel()
            if let lastProgressMessage {
                persistProgress(lastProgressMessage)
            }
            pauseReaderAndFlushProgress(animated: false)
        }
        .task(id: readerDocumentReloadID) {
            await loadReaderHTML()
        }
        .onChange(of: speed) { _, newSpeed in
            activeSettings.autoscrollSpeed = newSpeed
            saveModelContext(failureMessage: "ReaderFlow could not save the new reading speed.")
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active {
                pauseReaderAndFlushProgress(animated: false)
            }
        }
        .sheet(isPresented: $showingTableOfContents) {
            NavigationStack {
                TableOfContentsListView(entries: tableOfContentsEntries) { entry in
                    navigateToTableOfContentsEntry(entry)
                }
            }
        }
        .sheet(isPresented: $showingSettings) {
            NavigationStack {
                SettingsView()
            }
        }
    }

    private var currentReaderHTML: String {
        readerHTML ?? ReaderHTMLBuilder.placeholderHTML(
            book: book,
            settings: activeSettings,
            bridgeToken: bridgeToken
        )
    }

    private var readerDocumentReloadID: String {
        [
            book.id.uuidString,
            book.expandedDirectoryName ?? "expanded",
            activeSettings.theme,
            activeSettings.fontFamily,
            String(format: "%.2f", activeSettings.textSize),
            String(format: "%.2f", activeSettings.lineHeight),
            String(format: "%.2f", activeSettings.marginScale),
        ].joined(separator: "|")
    }

    private var bookResourceRootURL: URL? {
        expandedRootURL(bookId: book.id, expandedDirectoryName: book.expandedDirectoryName)
    }

    private var effectiveInitialProgress: Double {
        guard initialPosition == nil else {
            return initialProgressValue
        }
        if let lastProgressMessage {
            return lastProgressMessage.boundedTotalProgression
        }
        return book.readerInitialPosition?.progress ?? book.readingProgress
    }

    private var effectiveNavigationRequest: ReaderNavigationRequest? {
        navigationRequest
            ?? pendingInitialNavigationRequest
    }

    private var tableOfContentsEntries: [TableOfContentsEntry] {
        guard let data = book.tableOfContentsJSON,
              let payload = try? JSONDecoder().decode(TableOfContentsPayload.self, from: data)
        else {
            return []
        }
        return payload.entries
    }

    private var readerHighlightPayloads: [ReaderHighlightPayload] {
        excerpts.compactMap { excerpt in
            guard excerpt.bookId == book.id else {
                return nil
            }
            return excerpt.readerHighlightPayload(
                expectedBookId: book.id,
                expectedBookFingerprint: book.contentFingerprint
            )
        }
    }

    @MainActor
    private func loadReaderHTML() async {
        readerLoadError = nil
        readerHTML = nil

        let bookId = book.id
        let expandedDirectoryName = book.expandedDirectoryName

        guard let expandedRootURL = expandedRootURL(bookId: bookId, expandedDirectoryName: expandedDirectoryName) else {
            readerLoadError = ReaderDocumentLoadError.missingExpandedDirectory.localizedDescription
            return
        }

        do {
            let html = try await ReaderDocumentLoader().load(
                bookId: bookId,
                title: book.title,
                contentFingerprint: book.contentFingerprint,
                languageCode: book.languageCode,
                expandedRootURL: expandedRootURL,
                settings: ReaderDocumentSettings(activeSettings),
                bridgeToken: bridgeToken
            )

            guard !Task.isCancelled else { return }
            readerHTML = html
        } catch {
            guard !Task.isCancelled else { return }
            readerLoadError = error.localizedDescription
        }
    }

    private func expandedRootURL(bookId: UUID, expandedDirectoryName: String?) -> URL? {
        guard let store = try? AppFileStore() else { return nil }
        return store.booksURL
            .appending(path: bookId.uuidString, directoryHint: .isDirectory)
            .appending(path: expandedDirectoryName ?? "expanded", directoryHint: .isDirectory)
    }

    private func ensureSettings() {
        guard settings.isEmpty else { return }
        modelContext.insert(ReaderSettingsEntity())
        saveModelContext(failureMessage: "ReaderFlow could not create your reading settings.")
    }

    private func ensureReadingProgressStore() {
        guard readingProgressStore == nil else { return }
        readingProgressStore = ReadingProgressStore(modelContainer: modelContext.container)
    }

    private func saveProgress(_ progress: ReaderProgressMessage) {
        guard readerHTML != nil else { return }
        lastProgressMessage = progress
        if shouldPersistNextProgressImmediately {
            shouldPersistNextProgressImmediately = false
            persistProgress(progress)
            return
        }
        guard shouldPersistRoutineProgress else {
            scheduleTrailingProgressSave()
            return
        }
        persistProgress(progress)
    }

    private func persistProgress(_ progress: ReaderProgressMessage) {
        trailingProgressSaveTask?.cancel()
        trailingProgressSaveTask = nil
        lastProgressSaveAt = .now
        let update = progress.readingProgressUpdate(bookId: book.id, bookFingerprint: book.contentFingerprint)
        let progressStore = readingProgressStore ?? ReadingProgressStore(modelContainer: modelContext.container)
        Task {
            do {
                try await progressStore.save(update)
            } catch {
                persistenceError = "ReaderFlow could not save your latest reading position. \(error.localizedDescription)"
            }
        }
    }

    private var shouldPersistRoutineProgress: Bool {
        guard let lastProgressSaveAt else {
            return true
        }
        return Date.now.timeIntervalSince(lastProgressSaveAt) >= routineProgressSaveInterval
    }

    private func scheduleTrailingProgressSave() {
        trailingProgressSaveTask?.cancel()
        let delay = trailingProgressSaveDelay
        trailingProgressSaveTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(delay))
            } catch {
                return
            }
            guard let lastProgressMessage else { return }
            persistProgress(lastProgressMessage)
        }
    }

    private var trailingProgressSaveDelay: TimeInterval {
        guard let lastProgressSaveAt else {
            return 0
        }
        return max(0.05, routineProgressSaveInterval - Date.now.timeIntervalSince(lastProgressSaveAt))
    }

    private func readerDidBecomeReady() {
        if isScrolling {
            showControls = false
        }
    }

    private func showExcerptJumpConfirmationIfNeeded() {
        guard initialPosition != nil else { return }
        showControls = true
        confirmationText = "Excerpt location"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            if confirmationText == "Excerpt location" {
                confirmationText = nil
            }
        }
    }

    private func toggleReaderPlayback() {
        setReaderScrolling(!isScrolling)
    }

    private func setReaderScrolling(_ isRunning: Bool, animated: Bool = true) {
        let updates = {
            isScrolling = isRunning
            showControls = !isRunning
        }
        if animated, !reduceMotion {
            withAnimation(.easeOut(duration: 0.2), updates)
        } else {
            updates()
        }
        if !isRunning {
            requestProgressFlush()
        }
    }

    private func pauseReaderAndFlushProgress(animated: Bool = true) {
        setReaderScrolling(false, animated: animated)
    }

    private func requestProgressFlush() {
        guard readerHTML != nil else { return }
        shouldPersistNextProgressImmediately = true
        progressRequestID = UUID()
        if let lastProgressMessage {
            persistProgress(lastProgressMessage)
        }
    }

    private func adjustSpeed(by delta: Double) {
        let adjustedSpeed = min(120, max(5, speed + delta))
        guard adjustedSpeed != speed else { return }
        speed = adjustedSpeed
        confirmationText = "Speed \(Int(adjustedSpeed))"
        if activeSettings.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            if confirmationText?.hasPrefix("Speed ") == true {
                confirmationText = nil
            }
        }
    }

    private func readerScrollStateChanged(_ state: ReaderScrollStateMessage) {
        if isScrolling != state.running {
            isScrolling = state.running
        }

        if state.running {
            updateControlsVisibility(false)
            return
        }

        updateControlsVisibility(true)
        requestProgressFlush()
        switch state.reason {
        case "manualScroll":
            showTransientReaderMessage("Paused")
        case "end":
            showTransientReaderMessage("End of book", duration: 1.8)
        default:
            break
        }
    }

    private func navigateToTableOfContentsEntry(_ entry: TableOfContentsEntry) {
        navigationRequest = ReaderNavigationRequest(id: UUID(), href: entry.href)
        showingTableOfContents = false
    }

    private func navigateToExcerpt(_ excerpt: ExcerptEntity) {
        let position = excerpt.readerInitialPosition
        isScrolling = false
        showControls = true
        navigationRequest = ReaderNavigationRequest(
            id: UUID(),
            position: position,
            highlightId: excerpt.id
        )
        confirmationText = "Excerpt location"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            if confirmationText == "Excerpt location" {
                confirmationText = nil
            }
        }
    }

    private func readerNavigationApplied(_ requestID: UUID) {
        if pendingInitialNavigationRequest?.id == requestID {
            pendingInitialNavigationRequest = nil
        }
        if navigationRequest?.id == requestID {
            navigationRequest = nil
        }
    }

    private func showTransientReaderMessage(_ message: String, duration: TimeInterval = 1.2) {
        confirmationText = message
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            if confirmationText == message {
                confirmationText = nil
            }
        }
    }

    private func updateControlsVisibility(_ visible: Bool) {
        if reduceMotion {
            showControls = visible
        } else {
            withAnimation(.easeOut(duration: 0.2)) {
                showControls = visible
            }
        }
    }

    private func saveSelection(_ selection: ReaderSelectionPayload) {
        do {
            try ReaderExcerptSaver(modelContext: modelContext).save(
                selection: selection,
                book: book,
                copiedToClipboard: activeSettings.autoCopyHighlights
            )
        } catch {
            persistenceError = "This excerpt could not be saved. \(error.localizedDescription)"
            if activeSettings.hapticsEnabled {
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
            return
        }
        confirmationText = activeSettings.autoCopyHighlights ? "Excerpt saved and copied" : "Excerpt saved"
        if activeSettings.autoCopyHighlights {
            UIPasteboard.general.string = selection.selectedText
        }
        if activeSettings.hapticsEnabled {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            confirmationText = nil
        }
    }

    private var persistenceErrorPresentation: Binding<Bool> {
        Binding(
            get: { persistenceError != nil },
            set: {
                if !$0 {
                    persistenceError = nil
                }
            }
        )
    }

    private func saveModelContext(failureMessage: String) {
        do {
            try modelContext.save()
        } catch {
            persistenceError = "\(failureMessage) \(error.localizedDescription)"
        }
    }
}
