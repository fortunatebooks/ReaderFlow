import CryptoKit
import Foundation
import ReadiumZIPFoundation

struct GeneratedEPUBBuilder {
    func build(_ document: ImportedDocument, at outputURL: URL, workingDirectory: URL) async throws {
        let fileManager = FileManager.default
        let assets = try validatedAssets(document.assets)
        try? fileManager.removeItem(at: workingDirectory)
        try fileManager.createDirectory(at: workingDirectory, withIntermediateDirectories: true)
        let meta = workingDirectory.appending(path: "META-INF", directoryHint: .isDirectory)
        let epub = workingDirectory.appending(path: "EPUB", directoryHint: .isDirectory)
        let text = epub.appending(path: "Text", directoryHint: .isDirectory)
        let images = epub.appending(path: "Images", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: meta, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: text, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: images, withIntermediateDirectories: true)

        try Data("application/epub+zip".utf8).write(to: workingDirectory.appending(path: "mimetype"))
        try Data(containerXML.utf8).write(to: meta.appending(path: "container.xml"))
        try Data(stylesheet.utf8).write(to: epub.appending(path: "styles.css"))

        let chapters = document.chapters.isEmpty
            ? [ImportedDocumentChapter(title: document.title, blocks: [.paragraph(document.title)])]
            : document.chapters
        for (index, chapter) in chapters.enumerated() {
            let html = chapterXHTML(chapter, language: document.language, assets: assets)
            try Data(html.utf8).write(to: text.appending(path: chapterFileName(index)))
        }
        for asset in assets {
            try asset.data.write(to: images.appending(path: asset.fileName))
        }
        try Data(packageOPF(document: document, chapterCount: chapters.count, assets: assets).utf8)
            .write(to: epub.appending(path: "package.opf"))
        try Data(navigationXHTML(document: document, chapters: chapters).utf8)
            .write(to: epub.appending(path: "nav.xhtml"))
        try normalizeFileDates(in: workingDirectory)

        try? fileManager.removeItem(at: outputURL)
        let archive = try await Archive(url: outputURL, accessMode: .create)
        try await archive.addEntry(with: "mimetype", relativeTo: workingDirectory, compressionMethod: .none)
        let contentPaths = ["META-INF/container.xml", "EPUB/package.opf", "EPUB/nav.xhtml", "EPUB/styles.css"]
            + chapters.indices.map { "EPUB/Text/\(chapterFileName($0))" }
            + assets.map { "EPUB/Images/\($0.fileName)" }
        for path in contentPaths {
            try await archive.addEntry(with: path, relativeTo: workingDirectory, compressionMethod: .deflate)
        }
    }

    private func chapterXHTML(_ chapter: ImportedDocumentChapter, language: String, assets: [ImportedDocumentAsset]) -> String {
        let assetNames = Dictionary(uniqueKeysWithValues: assets.map { ($0.id, $0.fileName) })
        let body = chapter.blocks.map { render($0, assetNames: assetNames) }.joined(separator: "\n")
        return """
        <?xml version="1.0" encoding="utf-8"?>
        <!DOCTYPE html>
        <html xmlns="http://www.w3.org/1999/xhtml" lang="\(language.xmlEscaped)" xml:lang="\(language.xmlEscaped)" dir="auto">
        <head><meta charset="utf-8"/><title>\(chapter.title.xmlEscaped)</title><link rel="stylesheet" href="../styles.css"/></head>
        <body><main>\(body)</main></body>
        </html>
        """
    }

    private func render(_ block: ImportedDocumentBlock, assetNames: [String: String]) -> String {
        switch block {
        case let .heading(level, text): "<h\(min(6, max(1, level)))>\(text.xmlEscaped)</h\(min(6, max(1, level)))>"
        case let .paragraph(text): "<p>\(text.xmlEscaped)</p>"
        case let .blockquote(text): "<blockquote><p>\(text.xmlEscaped)</p></blockquote>"
        case let .listItem(text): "<p class=\"list-item\">• \(text.xmlEscaped)</p>"
        case let .image(assetID, altText):
            if let fileName = assetNames[assetID] {
                "<figure><img src=\"../Images/\(fileName.xmlEscaped)\" alt=\"\((altText ?? "").xmlEscaped)\"/></figure>"
            } else {
                ""
            }
        case .sceneBreak: "<p class=\"scene-break\" aria-label=\"Scene break\">* * *</p>"
        }
    }

    private func packageOPF(document: ImportedDocument, chapterCount: Int, assets: [ImportedDocumentAsset]) -> String {
        let identifier = "urn:sha256:\(documentDigest(document))"
        let chapterManifest = (0 ..< chapterCount).map { "<item id=\"chapter-\($0)\" href=\"Text/\(chapterFileName($0))\" media-type=\"application/xhtml+xml\"/>" }.joined(separator: "\n")
        let assetManifest = assets.enumerated().map { index, asset in
            "<item id=\"asset-\(index)\" href=\"Images/\(asset.fileName.xmlEscaped)\" media-type=\"\(asset.mediaType.xmlEscaped)\"/>"
        }.joined(separator: "\n")
        let spine = (0 ..< chapterCount).map { "<itemref idref=\"chapter-\($0)\"/>" }.joined(separator: "\n")
        return """
        <?xml version="1.0" encoding="utf-8"?>
        <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="book-id" xml:lang="\(document.language.xmlEscaped)">
        <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
          <dc:identifier id="book-id">\(identifier)</dc:identifier>
          <dc:title>\(document.title.xmlEscaped)</dc:title>
          <dc:creator>\(document.author.xmlEscaped)</dc:creator>
          <dc:language>\(document.language.xmlEscaped)</dc:language>
          <meta property="dcterms:modified">2000-01-01T00:00:00Z</meta>
        </metadata>
        <manifest><item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/><item id="css" href="styles.css" media-type="text/css"/>\(chapterManifest)\(assetManifest)</manifest>
        <spine>\(spine)</spine>
        </package>
        """
    }

    private func navigationXHTML(document: ImportedDocument, chapters: [ImportedDocumentChapter]) -> String {
        let links = chapters.enumerated().map { "<li><a href=\"Text/\(chapterFileName($0.offset))\">\($0.element.title.xmlEscaped)</a></li>" }.joined()
        return """
        <?xml version="1.0" encoding="utf-8"?>
        <!DOCTYPE html><html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" lang="\(document.language.xmlEscaped)"><head><title>Contents</title></head><body><nav epub:type="toc" id="toc"><h1>Contents</h1><ol>\(links)</ol></nav></body></html>
        """
    }

    private func chapterFileName(_ index: Int) -> String {
        String(format: "chapter-%03d.xhtml", index + 1)
    }

    private func validatedAssets(_ assets: [ImportedDocumentAsset]) throws -> [ImportedDocumentAsset] {
        guard assets.count <= 1000 else { throw DocumentConversionError.tooLarge }
        var ids: Set<String> = []
        var fileNames: Set<String> = []
        var totalBytes = 0
        let expectedExtensions = [
            "image/jpeg": Set(["jpg", "jpeg"]),
            "image/png": Set(["png"]),
            "image/gif": Set(["gif"]),
            "image/webp": Set(["webp"]),
        ]
        for asset in assets {
            let name = asset.fileName
            let fileExtension = URL(fileURLWithPath: name).pathExtension.lowercased()
            guard !asset.id.isEmpty,
                  ids.insert(asset.id).inserted,
                  !name.isEmpty,
                  name == URL(fileURLWithPath: name).lastPathComponent,
                  !name.contains("/"), !name.contains("\\"), !name.contains("\u{0}"),
                  fileNames.insert(name.lowercased()).inserted,
                  expectedExtensions[asset.mediaType]?.contains(fileExtension) == true,
                  !asset.data.isEmpty,
                  asset.data.count <= 20 * 1024 * 1024,
                  totalBytes <= 80 * 1024 * 1024 - asset.data.count
            else {
                throw DocumentConversionError.invalidEmbeddedMedia
            }
            totalBytes += asset.data.count
        }
        return assets
    }

    private func documentDigest(_ document: ImportedDocument) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = (try? encoder.encode(document)) ?? Data()
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func normalizeFileDates(in root: URL) throws {
        let fixedDate = Date(timeIntervalSince1970: 946_684_800)
        let fileManager = FileManager.default
        let urls = [root] + (fileManager.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
        for url in urls.reversed() {
            try fileManager.setAttributes([.modificationDate: fixedDate], ofItemAtPath: url.path)
        }
    }

    private let containerXML = """
    <?xml version="1.0" encoding="UTF-8"?>
    <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="EPUB/package.opf" media-type="application/oebps-package+xml"/></rootfiles></container>
    """

    private let stylesheet = """
    body { font-family: serif; line-height: 1.5; } p { margin: 0 0 1em; } blockquote { margin-inline: 1.5em; } .list-item { margin-inline-start: 1em; } .scene-break { text-align: center; letter-spacing: .5em; margin: 2em 0; } figure { margin: 1.5em auto; text-align: center; } img { max-width: 100%; height: auto; }
    """
}

private extension String {
    var xmlEscaped: String {
        replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}
