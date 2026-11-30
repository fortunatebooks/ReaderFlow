import Foundation
@testable import ReaderFlow
import ReadiumZIPFoundation
import Testing

struct DocumentConversionTests {
    @Test func markdownCreatesChaptersAndPreservesStructuralBlocks() throws {
        let document = try PlainDocumentParser().parse(
            text: "# Chapter One\n\nFirst paragraph.\n\n***\n\n# Chapter Two\n\n> A quotation\n\n- An item",
            type: .markdown,
            fallbackTitle: "Manuscript"
        )

        #expect(document.chapters.count == 2)
        #expect(document.chapters[0].title == "Chapter One")
        #expect(document.chapters[0].blocks.contains(.sceneBreak))
        #expect(document.chapters[1].blocks.contains(.blockquote("A quotation")))
        #expect(document.chapters[1].blocks.contains(.listItem("An item")))
    }

    @Test func htmlDropsExecutableContent() throws {
        let document = try PlainDocumentParser().parse(
            text: "<html><head><title>Safe Book</title><script>alert(1)</script></head><body><h1>Start</h1><p>Hello</p><iframe src='bad'></iframe></body></html>",
            type: .html,
            fallbackTitle: "Fallback"
        )

        let blocks = document.chapters.flatMap(\.blocks)
        #expect(blocks.contains(.heading(level: 1, text: "Safe Book")))
        #expect(blocks.contains(.paragraph("Hello")))
        #expect(!String(describing: blocks).contains("alert"))
    }

    @Test func generatedEPUBHasRequiredContainerAndReadingOrder() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let output = root.appending(path: "book.epub")
        let document = ImportedDocument(
            title: "Test & Book",
            author: "A <Writer>",
            language: "en",
            chapters: [.init(title: "One", blocks: [.heading(level: 1, text: "One"), .paragraph("Read me")])]
        )

        try await GeneratedEPUBBuilder().build(document, at: output, workingDirectory: root.appending(path: "source"))
        let archive = try await Archive(url: output, accessMode: .read)
        let entries = try await archive.entries()
        let paths = Set(entries.map(\.path))

        #expect(paths.contains("mimetype"))
        #expect(paths.contains("META-INF/container.xml"))
        #expect(paths.contains("EPUB/package.opf"))
        #expect(paths.contains("EPUB/nav.xhtml"))
        #expect(paths.contains("EPUB/Text/chapter-001.xhtml"))
    }

    @Test func generatedEPUBIsByteForByteReproducibleForDeduplication() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let document = ImportedDocument(
            title: "Repeatable",
            author: "Writer",
            language: "en",
            chapters: [.init(title: "One", blocks: [.paragraph("Identical source content.")])]
        )
        let first = root.appending(path: "first.epub")
        let second = root.appending(path: "second.epub")

        try await GeneratedEPUBBuilder().build(document, at: first, workingDirectory: root.appending(path: "work-1"))
        try await GeneratedEPUBBuilder().build(document, at: second, workingDirectory: root.appending(path: "work-2"))

        #expect(try Data(contentsOf: first) == Data(contentsOf: second))
    }

    @Test func docxParserPreservesEmbeddedImagesAndRejectsUnsafeRelationships() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let word = root.appending(path: "word", directoryHint: .isDirectory)
        let relationships = word.appending(path: "_rels", directoryHint: .isDirectory)
        let media = word.appending(path: "media", directoryHint: .isDirectory)
        let properties = root.appending(path: "docProps", directoryHint: .isDirectory)
        for directory in [word, relationships, media, properties] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let documentXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <w:document xmlns:w="word" xmlns:r="relationships" xmlns:a="drawing" xmlns:wp="drawing-properties">
          <w:body>
            <w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>Illustrated Chapter</w:t></w:r></w:p>
            <w:p><w:r><w:t>Before the picture.</w:t></w:r><w:r><w:drawing><wp:docPr descr="A moonlit house"/><a:blip r:embed="rId5"/></w:drawing></w:r></w:p>
            <w:p><w:r><w:drawing><a:blip r:embed="rIdUnsafe"/></w:drawing></w:r></w:p>
          </w:body>
        </w:document>
        """
        let relationshipsXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <Relationships xmlns="relationships">
          <Relationship Id="rId5" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/cover.png"/>
          <Relationship Id="rIdUnsafe" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../outside.png"/>
          <Relationship Id="rIdExternal" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="https://example.com/tracker.png" TargetMode="External"/>
        </Relationships>
        """
        try Data(documentXML.utf8).write(to: word.appending(path: "document.xml"))
        try Data(relationshipsXML.utf8).write(to: relationships.appending(path: "document.xml.rels"))
        let onePixelPNG = try #require(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="))
        try onePixelPNG.write(to: media.appending(path: "cover.png"))

        let document = try DOCXDocumentParser().parse(extractedRoot: root, fallbackTitle: "Fallback")

        #expect(document.assets.count == 1)
        #expect(document.assets.first?.id == "rId5")
        #expect(document.assets.first?.mediaType == "image/png")
        #expect(document.chapters.flatMap(\.blocks).contains(.image(assetID: "rId5", altText: "A moonlit house")))
        #expect(!document.chapters.flatMap(\.blocks).contains { block in
            if case let .image(assetID, _) = block {
                assetID == "rIdUnsafe"
            } else {
                false
            }
        })
    }

    @Test func generatedEPUBIncludesReferencedDocumentAssets() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let output = root.appending(path: "illustrated.epub")
        let document = ImportedDocument(
            title: "Illustrated",
            author: "Writer",
            language: "en",
            chapters: [.init(title: "One", blocks: [.image(assetID: "image1", altText: "Cover art")])],
            assets: [.init(id: "image1", fileName: "image1.png", mediaType: "image/png", data: Data([0x89, 0x50, 0x4E, 0x47]))]
        )

        try await GeneratedEPUBBuilder().build(document, at: output, workingDirectory: root.appending(path: "source"))
        let archive = try await Archive(url: output, accessMode: .read)
        let entries = try await archive.entries()
        #expect(entries.contains { $0.path == "EPUB/Images/image1.png" })
    }

    @Test func unsupportedAndEmptyInputsFailClearly() {
        #expect(throws: DocumentConversionError.emptyDocument) {
            try PlainDocumentParser().parse(text: "   ", type: .text, fallbackTitle: "Empty")
        }
        #expect(throws: DocumentConversionError.emptyDocument) {
            try PlainDocumentParser().parse(text: "***", type: .text, fallbackTitle: "Only a divider")
        }
        #expect(throws: DocumentConversionError.emptyDocument) {
            try PlainDocumentParser().parse(text: "---", type: .markdown, fallbackTitle: "Only a divider")
        }
        #expect(throws: DocumentConversionError.emptyDocument) {
            try PlainDocumentParser().parse(
                text: "<html><head><title>Metadata only</title></head><body><script>ignored()</script></body></html>",
                type: .html,
                fallbackTitle: "Empty HTML"
            )
        }
        #expect(ImportDocumentType(url: URL(fileURLWithPath: "/tmp/book.pdf")) == nil)
    }

    @Test func htmlDoesNotDuplicateNestedListOrQuotationParagraphs() throws {
        let document = try PlainDocumentParser().parse(
            text: "<html><head><title>One</title></head><body><h1>One</h1><blockquote><p>Quoted once</p></blockquote><ul><li><p>Listed once</p></li></ul></body></html>",
            type: .html,
            fallbackTitle: "Fallback"
        )
        let blocks = document.chapters.flatMap(\.blocks)

        #expect(blocks.filter { $0 == .heading(level: 1, text: "One") }.count == 1)
        #expect(blocks.filter { $0 == .blockquote("Quoted once") }.count == 1)
        #expect(blocks.filter { $0 == .listItem("Listed once") }.count == 1)
        #expect(!blocks.contains(.paragraph("Quoted once")))
        #expect(!blocks.contains(.paragraph("Listed once")))
    }

    @Test func generatedEPUBRejectsDuplicateAssetsWithoutTrapping() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let document = ImportedDocument(
            title: "Unsafe",
            author: "Author",
            language: "en",
            chapters: [.init(title: "One", blocks: [])],
            assets: [
                .init(id: "same", fileName: "one.png", mediaType: "image/png", data: Data([1])),
                .init(id: "same", fileName: "two.png", mediaType: "image/png", data: Data([2])),
            ]
        )

        await #expect(throws: DocumentConversionError.invalidEmbeddedMedia) {
            try await GeneratedEPUBBuilder().build(
                document,
                at: root.appending(path: "bad.epub"),
                workingDirectory: root.appending(path: "work", directoryHint: .isDirectory)
            )
        }
    }

    @Test func docxArchiveValidationRejectsTraversalAndExpansionBombs() throws {
        let validator = DOCXArchiveExpander()

        #expect(throws: DocumentConversionError.invalidDOCX) {
            try validator.validate([.init(path: "../outside.xml", uncompressedSize: 12)])
        }
        #expect(throws: DocumentConversionError.invalidDOCX) {
            try validator.validate([.init(path: "..\\outside.xml", uncompressedSize: 12)])
        }
        #expect(throws: DocumentConversionError.invalidDOCX) {
            try validator.validate([
                .init(path: "word/document.xml", uncompressedSize: 12),
                .init(path: "WORD/DOCUMENT.XML", uncompressedSize: 12),
            ])
        }
        #expect(throws: DocumentConversionError.tooLarge) {
            try validator.validate([.init(path: "word/document.xml", uncompressedSize: 51 * 1024 * 1024)])
        }
        try validator.validate([
            .init(path: "[Content_Types].xml", uncompressedSize: 1024),
            .init(path: "word/document.xml", uncompressedSize: 4096),
        ])
    }

    @Test func windowsTextEncodingConvertsWithoutMojibake() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appending(path: "Café.txt")
        let windowsText = Data([0x43, 0x61, 0x66, 0xE9, 0x20, 0x97, 0x20, 0x72, 0xE9, 0x73, 0x75, 0x6D, 0xE9])
        try windowsText.write(to: source)

        let outputDirectory = root.appending(path: "output", directoryHint: .isDirectory)
        let epub = try await DocumentConversionService().prepareEPUB(from: source, in: outputDirectory)
        let expanded = root.appending(path: "expanded", directoryHint: .isDirectory)
        try await FileManager.default.unzipItem(at: epub, to: expanded)
        let chapter = try String(contentsOf: expanded.appending(path: "EPUB/Text/chapter-001.xhtml"), encoding: .utf8)

        #expect(chapter.contains("Café — résumé"))
    }
}
