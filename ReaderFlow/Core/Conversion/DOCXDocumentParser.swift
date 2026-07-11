import Foundation
import ImageIO

struct DOCXDocumentParser {
    private let maximumAssetBytes = 20 * 1024 * 1024
    private let maximumTotalAssetBytes = 80 * 1024 * 1024

    func parse(extractedRoot: URL, fallbackTitle: String) throws -> ImportedDocument {
        let documentURL = extractedRoot.appending(path: "word/document.xml")
        guard let parser = XMLParser(contentsOf: documentURL) else {
            throw DocumentConversionError.invalidDOCX
        }
        let relationships = DOCXRelationshipsParser().imageRelationships(extractedRoot: extractedRoot)
        let delegate = DOCXXMLDelegate()
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse() else { throw DocumentConversionError.invalidDOCX }
        let blocks = delegate.blocks
        guard !blocks.isEmpty else { throw DocumentConversionError.emptyDocument }
        guard delegate.referencedImageIDs.count <= 1000 else { throw DocumentConversionError.tooLarge }
        let assets = loadAssets(referencedIDs: delegate.referencedImageIDs, relationships: relationships, root: extractedRoot)
        let availableAssetIDs = Set(assets.map(\.id))
        let safeBlocks = blocks.filter { block in
            guard case let .image(assetID, _) = block else { return true }
            return availableAssetIDs.contains(assetID)
        }
        let chapters = splitIntoChapters(safeBlocks, fallbackTitle: fallbackTitle)
        return ImportedDocument(
            title: metadataValue(named: "title", root: extractedRoot) ?? fallbackTitle,
            author: metadataValue(named: "creator", root: extractedRoot) ?? "Unknown Author",
            language: metadataValue(named: "language", root: extractedRoot) ?? "en",
            chapters: chapters,
            assets: assets
        )
    }

    private func loadAssets(
        referencedIDs: Set<String>,
        relationships: [String: String],
        root: URL
    ) -> [ImportedDocumentAsset] {
        var totalBytes = 0
        return referencedIDs.sorted().enumerated().compactMap { index, id in
            guard let target = relationships[id],
                  let relativePath = safeMediaPath(target),
                  let mediaType = mediaType(for: relativePath)
            else { return nil }
            let url = root.appending(path: "word").appending(path: relativePath)
            guard let fileSize = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  fileSize > 0,
                  fileSize <= maximumAssetBytes,
                  totalBytes <= maximumTotalAssetBytes - fileSize,
                  let data = try? Data(contentsOf: url, options: [.mappedIfSafe]),
                  data.count == fileSize,
                  isSafeImageData(data)
            else { return nil }
            totalBytes += fileSize
            let fileExtension = URL(fileURLWithPath: relativePath).pathExtension.lowercased()
            return ImportedDocumentAsset(
                id: id,
                fileName: String(format: "asset-%04d.%@", index + 1, fileExtension),
                mediaType: mediaType,
                data: data
            )
        }
    }

    private func safeMediaPath(_ target: String) -> String? {
        let decoded = target.removingPercentEncoding ?? target
        let normalized = decoded.replacingOccurrences(of: "\\", with: "/")
        let components = normalized.split(separator: "/", omittingEmptySubsequences: true)
        guard !normalized.hasPrefix("/"),
              !components.contains(".."),
              !components.contains("."),
              components.first == "media"
        else { return nil }
        return components.joined(separator: "/")
    }

    private func mediaType(for path: String) -> String? {
        switch URL(fileURLWithPath: path).pathExtension.lowercased() {
        case "jpg", "jpeg": "image/jpeg"
        case "png": "image/png"
        case "gif": "image/gif"
        case "webp": "image/webp"
        default: nil
        }
    }

    private func isSafeImageData(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              CGImageSourceGetCount(source) <= 500,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0
        else { return false }
        let pixels = width.multipliedReportingOverflow(by: height)
        guard !pixels.overflow, pixels.partialValue <= 40_000_000 else { return false }
        let animatedPixels = pixels.partialValue.multipliedReportingOverflow(by: CGImageSourceGetCount(source))
        return !animatedPixels.overflow && animatedPixels.partialValue <= 100_000_000
    }

    private func metadataValue(named name: String, root: URL) -> String? {
        let url = root.appending(path: "docProps/core.xml")
        guard let parser = XMLParser(contentsOf: url) else { return nil }
        parser.shouldResolveExternalEntities = false
        let delegate = DOCXMetadataDelegate(targetName: name)
        parser.delegate = delegate
        guard parser.parse() else { return nil }
        return delegate.value?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
    }

    private func splitIntoChapters(_ blocks: [ImportedDocumentBlock], fallbackTitle: String) -> [ImportedDocumentChapter] {
        var result: [ImportedDocumentChapter] = []
        var title = fallbackTitle
        var chapter: [ImportedDocumentBlock] = []
        for block in blocks {
            if case let .heading(level, heading) = block, level == 1, !chapter.isEmpty {
                result.append(.init(title: title, blocks: chapter))
                title = heading
                chapter = [block]
            } else {
                if case let .heading(level, heading) = block, level == 1 {
                    title = heading
                }
                chapter.append(block)
            }
        }
        if !chapter.isEmpty {
            result.append(.init(title: title, blocks: chapter))
        }
        return result
    }
}

private final class DOCXXMLDelegate: NSObject, XMLParserDelegate {
    var blocks: [ImportedDocumentBlock] = []
    var referencedImageIDs: Set<String> = []
    private var paragraphText = ""
    private var style = ""
    private var listParagraph = false
    private var inParagraph = false
    private var paragraphImages: [(id: String, altText: String?)] = []
    private var currentImageAltText: String?

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?, attributes attributeDict: [String: String] = [:]) {
        let name = elementName.split(separator: ":").last.map(String.init) ?? elementName
        if name == "p" {
            inParagraph = true
            paragraphText = ""
            style = ""
            listParagraph = false
            paragraphImages = []
            currentImageAltText = nil
        } else if inParagraph, name == "pStyle" {
            style = attributeDict.first { $0.key.split(separator: ":").last == "val" }?.value ?? ""
        } else if inParagraph, name == "numPr" {
            listParagraph = true
        } else if inParagraph, name == "tab" {
            paragraphText.append("\t")
        } else if inParagraph, name == "br" {
            paragraphText.append("\n")
        } else if inParagraph, name == "docPr" {
            currentImageAltText = attributeDict["descr"] ?? attributeDict["title"]
        } else if inParagraph, name == "blip",
                  let relationshipID = attributeDict.first(where: { $0.key.split(separator: ":").last == "embed" })?.value
        {
            paragraphImages.append((relationshipID, currentImageAltText))
            referencedImageIDs.insert(relationshipID)
            currentImageAltText = nil
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard inParagraph else { return }
        paragraphText.append(string)
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        let name = elementName.split(separator: ":").last.map(String.init) ?? elementName
        guard name == "p" else { return }
        inParagraph = false
        let text = paragraphText.replacingOccurrences(of: "\u{00A0}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            let lowerStyle = style.lowercased()
            if lowerStyle.contains("heading") || lowerStyle.contains("title") {
                let digits = lowerStyle.compactMap(\.wholeNumberValue)
                blocks.append(.heading(level: min(6, max(1, digits.first ?? 1)), text: text))
            } else if listParagraph {
                blocks.append(.listItem(text))
            } else if ["***", "• • •", "・・・"].contains(text) {
                blocks.append(.sceneBreak)
            } else {
                blocks.append(.paragraph(text))
            }
        }
        for image in paragraphImages {
            blocks.append(.image(assetID: image.id, altText: image.altText))
        }
    }
}

private final class DOCXMetadataDelegate: NSObject, XMLParserDelegate {
    let targetName: String
    var value: String?
    private var isTarget = false

    init(targetName: String) {
        self.targetName = targetName
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?, attributes attributeDict: [String: String] = [:]) {
        isTarget = elementName.split(separator: ":").last.map(String.init) == targetName
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if isTarget {
            value = (value ?? "") + string
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        if elementName.split(separator: ":").last.map(String.init) == targetName {
            isTarget = false
        }
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
