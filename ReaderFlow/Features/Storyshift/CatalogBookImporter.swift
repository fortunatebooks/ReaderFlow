import CryptoKit
import Foundation
import SwiftData

@MainActor
struct CatalogBookImporter {
    let context: ModelContext
    let library: StoryLibraryState

    func open(_ story: CatalogStory) async throws -> BookEntity {
        guard let ebook = story.manifest.ebook, ebook.access.permitsPreview else {
            throw StoryCatalog.unavailable
        }
        if let id = library.bookID(for: story),
           let linked = try context.fetch(FetchDescriptor<BookEntity>(
               predicate: #Predicate { $0.id == id }
           )).first, !linked.isArchived {
            return linked
        }

        let source = try story.asset(ebook.epubPath)
        var downloaded: URL?
        defer {
            if let downloaded { try? FileManager.default.removeItem(at: downloaded.deletingLastPathComponent()) }
        }
        if !source.isFileURL {
            let (temporaryURL, response) = try await URLSession.shared.download(from: source)
            try StoryCatalog.check(response)
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
            let target = directory.appendingPathComponent("story.epub")
            downloaded = target
            try FileManager.default.moveItem(at: temporaryURL, to: target)
        }
        let url = downloaded ?? source
        let fingerprint = try await Task.detached(priority: .userInitiated) {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            var hasher = SHA256()
            while let data = try handle.read(upToCount: 1_048_576), !data.isEmpty {
                hasher.update(data: data)
            }
            return hasher.finalize().map { String(format: "%02x", $0) }.joined()
        }.value
        let descriptor = FetchDescriptor<BookEntity>(predicate: #Predicate {
            $0.contentFingerprint == fingerprint
        })
        let previous = try context.fetch(descriptor).first
        if let previous, !previous.isArchived {
            library.linkBook(previous.id, to: story)
            return previous
        }

        let pipeline = LibraryImportPipeline()
        let archived = previous.map { [fingerprint: $0.id] } ?? [:]
        let draft = try await pipeline.buildDraft(
            from: url, knownFingerprints: [], archivedBookIDsByFingerprint: archived
        )
        let book: BookEntity
        do {
            if let existing = try context.fetch(descriptor).first, !existing.isArchived {
                try? AppFileStore().removeBookFiles(bookId: draft.id)
                library.linkBook(existing.id, to: story)
                return existing
            }
            if let previous {
                let bookID = previous.id
                let excerpts = try context.fetch(FetchDescriptor<ExcerptEntity>(
                    predicate: #Predicate { $0.bookId == bookID }
                ))
                pipeline.restoreBook(previous, from: draft, excerpts: excerpts)
                book = previous
            } else {
                book = pipeline.makeBook(from: draft)
                context.insert(book)
            }
            try context.save()
        } catch {
            context.rollback()
            try? AppFileStore().removeBookFiles(bookId: draft.id)
            throw error
        }
        library.linkBook(book.id, to: story)
        return book
    }
}
