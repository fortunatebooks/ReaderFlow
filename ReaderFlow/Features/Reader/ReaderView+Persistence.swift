import SwiftUI

extension ReaderView {
    func ensureSettings() {
        guard settings.isEmpty else { return }
        modelContext.insert(ReaderSettingsEntity())
        saveModelContext(failureMessage: "Storyshift could not create your reading settings.")
    }

    func ensureReadingProgressStore() {
        guard readingProgressStore == nil else { return }
        readingProgressStore = ReadingProgressStore(modelContainer: modelContext.container)
    }

    func saveProgress(_ progress: ReaderProgressMessage) {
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

    func persistProgress(_ progress: ReaderProgressMessage) {
        trailingProgressSaveTask?.cancel()
        trailingProgressSaveTask = nil
        lastProgressSaveAt = .now
        let update = progress.readingProgressUpdate(bookId: book.id, bookFingerprint: book.contentFingerprint)
        let progressStore = readingProgressStore ?? ReadingProgressStore(modelContainer: modelContext.container)
        Task {
            do {
                try await progressStore.save(update)
            } catch {
                persistenceError = "Storyshift could not save your latest reading position. \(error.localizedDescription)"
            }
        }
    }

    var shouldPersistRoutineProgress: Bool {
        guard let lastProgressSaveAt else {
            return true
        }
        return Date.now.timeIntervalSince(lastProgressSaveAt) >= routineProgressSaveInterval
    }

    func scheduleTrailingProgressSave() {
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

    var trailingProgressSaveDelay: TimeInterval {
        guard let lastProgressSaveAt else {
            return 0
        }
        return max(0.05, routineProgressSaveInterval - Date.now.timeIntervalSince(lastProgressSaveAt))
    }
}

