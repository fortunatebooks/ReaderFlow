import SwiftUI
import UIKit

extension ReaderView {
    func readerDidBecomeReady() {
        guard readerHTML != nil else { return }
        readerIsReady = true
        if isScrolling, !voiceOverEnabled {
            showControls = false
        }
    }

    func showExcerptJumpConfirmationIfNeeded() {
        guard initialPosition != nil else { return }
        showControls = true
        confirmationText = "Excerpt location"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            if confirmationText == "Excerpt location" {
                confirmationText = nil
            }
        }
    }

    func toggleReaderPlayback() {
        setReaderScrolling(!isScrolling)
    }

    func setReaderScrolling(_ isRunning: Bool, animated: Bool = true) {
        let isRunning = isRunning && readerIsReady
        let updates = {
            isScrolling = isRunning
            showControls = !isRunning || voiceOverEnabled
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

    func pauseReaderAndFlushProgress(animated: Bool = true) {
        setReaderScrolling(false, animated: animated)
    }

    func requestProgressFlush() {
        guard readerHTML != nil else { return }
        shouldPersistNextProgressImmediately = true
        progressRequestID = UUID()
        if let lastProgressMessage {
            persistProgress(lastProgressMessage)
        }
    }

    func adjustSpeed(by delta: Double) {
        let levelDelta = delta == 0 ? 0 : (delta > 0 ? 1 : -1)
        let currentLevel = ReaderSpeedScale.level(for: speed)
        let adjustedLevel = min(
            ReaderSpeedScale.levelRange.upperBound,
            max(ReaderSpeedScale.levelRange.lowerBound, currentLevel + levelDelta)
        )
        guard adjustedLevel != currentLevel else { return }
        let adjustedSpeed = ReaderSpeedScale.speed(for: adjustedLevel)
        speed = adjustedSpeed
        showTransientReaderMessage("Speed \(ReaderSpeedScale.level(for: adjustedSpeed)) of 10", duration: 1.0)
        if activeSettings.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    func readerScrollStateChanged(_ state: ReaderScrollStateMessage) {
        if isScrolling != state.running {
            isScrolling = state.running
        }

        if state.running {
            updateControlsVisibility(voiceOverEnabled)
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

    func navigateToTableOfContentsEntry(_ entry: TableOfContentsEntry) {
        navigationRequest = ReaderNavigationRequest(id: UUID(), href: entry.href)
        showingTableOfContents = false
    }

    func navigateToExcerpt(_ excerpt: ExcerptEntity) {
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

    func readerNavigationApplied(_ requestID: UUID) {
        if pendingInitialNavigationRequest?.id == requestID {
            pendingInitialNavigationRequest = nil
        }
        if navigationRequest?.id == requestID {
            navigationRequest = nil
        }
    }

    func showTransientReaderMessage(_ message: String, duration: TimeInterval = 1.2) {
        confirmationText = message
        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .announcement, argument: message)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            if confirmationText == message {
                confirmationText = nil
            }
        }
    }

    func updateControlsVisibility(_ visible: Bool) {
        if reduceMotion {
            showControls = visible
        } else {
            withAnimation(.easeOut(duration: 0.2)) {
                showControls = visible
            }
        }
    }

    func saveSelection(_ selection: ReaderSelectionPayload) {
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

    var persistenceErrorPresentation: Binding<Bool> {
        Binding(
            get: { persistenceError != nil },
            set: {
                if !$0 {
                    persistenceError = nil
                }
            }
        )
    }

    func saveModelContext(failureMessage: String) {
        do {
            try modelContext.save()
        } catch {
            persistenceError = "\(failureMessage) \(error.localizedDescription)"
        }
    }
}
