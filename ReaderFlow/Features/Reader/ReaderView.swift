import SwiftData
import SwiftUI
import UIKit

struct ReaderView: View {
    @Environment(\.modelContext) var modelContext
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) var voiceOverEnabled
    @Query var settings: [ReaderSettingsEntity]
    @Query(sort: \ExcerptEntity.sortProgress) var excerpts: [ExcerptEntity]
    let book: BookEntity
    let initialPosition: ReaderInitialPosition?
    let initialHighlightId: UUID?
    let initialProgressValue: Double
    let onListen: ((ReaderProgressMessage?) -> Void)?
    let routineProgressSaveInterval: TimeInterval = 1

    @State var pendingInitialNavigationRequest: ReaderNavigationRequest?
    init(
        book: BookEntity, initialPosition: ReaderInitialPosition? = nil,
        initialHighlightId: UUID? = nil, onListen: ((ReaderProgressMessage?) -> Void)? = nil
    ) {
        self.book = book
        self.onListen = onListen
        self.initialPosition = initialPosition
        self.initialHighlightId = initialHighlightId
        let restorePosition = initialPosition ?? book.readerInitialPosition
        _pendingInitialNavigationRequest = State(initialValue: restorePosition.map {
            ReaderNavigationRequest(id: UUID(), position: $0, highlightId: initialHighlightId)
        })
        initialProgressValue = restorePosition?.progress ?? book.readingProgress
    }

    @State var isScrolling = false
    @State var speed = ReaderSpeedScale.defaultSpeed
    @State var showControls = true
    @State var confirmationText: String?
    @State var readerHTML: String?
    @State var readerIsReady = false
    @State var readerLoadError: String?
    @State var persistenceError: String?
    @State var showingTableOfContents = false
    @State var showingSettings = false
    @State var navigationRequest: ReaderNavigationRequest?
    @State var progressRequestID: UUID?
    @State var lastProgressMessage: ReaderProgressMessage?
    @State var lastProgressSaveAt: Date?
    @State var trailingProgressSaveTask: Task<Void, Never>?
    @State var shouldPersistNextProgressImmediately = false
    @State var readingProgressStore: ReadingProgressStore?
    @State var bridgeToken = UUID().uuidString
    @State var hasCompletedInitialAppear = false

    var activeSettings: ReaderSettingsEntity {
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
            .accessibilityAction(named: Text(isScrolling ? "Pause Automatic Scrolling" : "Start Automatic Scrolling")) {
                toggleReaderPlayback()
            }

            if showControls {
                ReaderControlsView(
                    isReady: readerIsReady,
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
                    .padding(.bottom, 132)
            }

            if let readerLoadError {
                ReaderLoadErrorView(message: readerLoadError) {
                    Task { await loadReaderHTML() }
                }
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
                if let onListen {
                    Button {
                        pauseReaderAndFlushProgress()
                        onListen(lastProgressMessage)
                    } label: {
                        Label("Listen", systemImage: "headphones")
                    }
                }

                Button {
                    pauseReaderAndFlushProgress()
                    showingTableOfContents = true
                } label: {
                    Label("Contents", systemImage: "list.bullet")
                }
                .disabled(tableOfContentsEntries.isEmpty)

                Button {
                    pauseReaderAndFlushProgress()
                    showingSettings = true
                } label: {
                    Label("Appearance", systemImage: "textformat.size")
                }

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
            saveModelContext(failureMessage: "Storyshift could not record that this book was opened.")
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
            saveModelContext(failureMessage: "Storyshift could not save the new reading speed.")
        }
        .onChange(of: activeSettings.autoscrollSpeed) { _, savedSpeed in
            if speed != savedSpeed {
                speed = savedSpeed
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active {
                pauseReaderAndFlushProgress(animated: false)
            }
        }
        .onChange(of: voiceOverEnabled) { _, isEnabled in
            if isEnabled {
                showControls = true
            }
        }
        .sheet(isPresented: $showingTableOfContents) {
            NavigationStack {
                TableOfContentsListView(entries: tableOfContentsEntries) { entry in
                    navigateToTableOfContentsEntry(entry)
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") {
                            showingTableOfContents = false
                        }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .navigationDestination(isPresented: $showingSettings) {
            SettingsView()
        }
    }
}
