#if DEBUG
    import Foundation
    import SwiftData

    @MainActor
    struct UITestFixtureSeeder {
        static let bookID = UUID(uuidString: "AAAAAAAA-BBBB-4CCC-8DDD-EEEEEEEEEEEE")!
        static let excerptID = UUID(uuidString: "11111111-2222-4333-8444-555555555555")!

        let modelContext: ModelContext

        func seed() throws {
            try resetReaderSettings()

            let books = try modelContext.fetch(FetchDescriptor<BookEntity>())
            let book: BookEntity
            if let existing = books.first(where: { $0.id == Self.bookID }) {
                book = existing
                book.isArchived = false
                book.archivedAt = nil
                book.deletedFileAt = nil
                book.importStatus = BookImportStatus.imported.rawValue
                book.lastOpenedAt = nil
                book.lastOpenedSortKey = nil
                book.readingProgress = 0
                book.lastLocatorJSON = nil
            } else {
                book = try BookEntity(
                    id: Self.bookID,
                    title: "The Clockwork Garden",
                    authorDisplay: "Ada Rowan",
                    languageCode: "en",
                    originalFileName: "clockwork-garden.epub",
                    epubFileName: "source.epub",
                    expandedDirectoryName: "expanded",
                    tableOfContentsJSON: JSONEncoder().encode(
                        TableOfContentsPayload(entries: [
                            .init(title: "Chapter One", href: "OEBPS/Text/chapter.xhtml", children: []),
                        ])
                    ),
                    spineItemCount: 1,
                    estimatedDomNodeCount: 20,
                    contentFingerprint: "readerflow-ui-test-fixture"
                )
                modelContext.insert(book)
            }

            let excerpts = try modelContext.fetch(FetchDescriptor<ExcerptEntity>())
            if let excerpt = excerpts.first(where: { $0.id == Self.excerptID }) {
                excerpt.sourceBookAvailable = true
                excerpt.copiedToClipboard = false
            } else {
                modelContext.insert(ExcerptEntity(
                    id: Self.excerptID,
                    bookId: Self.bookID,
                    bookTitleSnapshot: book.title,
                    authorDisplaySnapshot: book.authorDisplay,
                    chapterTitle: "Chapter One",
                    selectedText: "The brass flowers opened with the dawn.",
                    contextBefore: "At first light",
                    contextAfter: "and the garden began to hum.",
                    sortProgress: 0.2
                ))
            }

            try writeExpandedBook()
            try modelContext.save()
        }

        private func resetReaderSettings() throws {
            let storedSettings = try modelContext.fetch(FetchDescriptor<ReaderSettingsEntity>())
            let settings: ReaderSettingsEntity
            if let existing = storedSettings.first {
                settings = existing
            } else {
                settings = ReaderSettingsEntity()
                modelContext.insert(settings)
            }

            settings.theme = ReaderTheme.system.rawValue
            settings.fontFamily = ReaderFontFamily.systemSerif.rawValue
            settings.textSize = 18
            settings.lineHeight = 1.55
            settings.marginScale = 1
            settings.autoscrollSpeed = 25
            settings.autoCopyHighlights = false
            settings.hapticsEnabled = true
            settings.exportDetailLevel = ExportDetailLevel.detailed.rawValue
            settings.schemaVersion = 1
        }

        private func writeExpandedBook() throws {
            let store = try AppFileStore()
            let bookRoot = try store.directory(for: Self.bookID)
            let expanded = bookRoot.appending(path: "expanded", directoryHint: .isDirectory)
            if FileManager.default.fileExists(atPath: expanded.path) {
                try FileManager.default.removeItem(at: expanded)
            }
            let meta = expanded.appending(path: "META-INF", directoryHint: .isDirectory)
            let text = expanded.appending(path: "OEBPS/Text", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: meta, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: text, withIntermediateDirectories: true)
            try write(containerXML, to: meta.appending(path: "container.xml"))
            try write(packageOPF, to: expanded.appending(path: "OEBPS/package.opf"))
            try write(chapterXHTML, to: text.appending(path: "chapter.xhtml"))
        }

        private func write(_ value: String, to url: URL) throws {
            try Data(value.utf8).write(to: url, options: .atomic)
        }

        private var containerXML: String {
            """
            <?xml version="1.0"?>
            <container xmlns="urn:oasis:names:tc:opendocument:xmlns:container" version="1.0"><rootfiles><rootfile full-path="OEBPS/package.opf" media-type="application/oebps-package+xml"/></rootfiles></container>
            """
        }

        private var packageOPF: String {
            """
            <?xml version="1.0" encoding="utf-8"?>
            <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="id">ui-test</dc:identifier><dc:title>The Clockwork Garden</dc:title><dc:creator>Ada Rowan</dc:creator><dc:language>en</dc:language></metadata><manifest><item id="chapter" href="Text/chapter.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="chapter"/></spine></package>
            """
        }

        private var chapterXHTML: String {
            """
            <?xml version="1.0" encoding="utf-8"?>
            <html xmlns="http://www.w3.org/1999/xhtml" lang="en"><head><title>Chapter One</title></head><body><h1>Chapter One</h1><p>The brass flowers opened with the dawn, and the garden began to hum.</p><p>Every path curved toward a quiet fountain where silver birds waited.</p></body></html>
            """
        }
    }
#endif
