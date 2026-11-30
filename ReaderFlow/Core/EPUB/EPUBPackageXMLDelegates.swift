import Foundation

final class EPUBContainerXMLParserDelegate: NSObject, XMLParserDelegate {
    private(set) var rootfilePath: String?
    private var fallbackRootfilePath: String?

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String]
    ) {
        guard normalizedElementName(elementName, qName: qName) == "rootfile",
              let fullPath = attributeDict["full-path"],
              !fullPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            return
        }

        if fallbackRootfilePath == nil {
            fallbackRootfilePath = fullPath
        }

        if attributeDict["media-type"] == "application/oebps-package+xml" {
            rootfilePath = fullPath
        }
    }

    func parserDidEndDocument(_ parser: XMLParser) {
        if rootfilePath == nil {
            rootfilePath = fallbackRootfilePath
        }
    }
}

final class EPUBPackageXMLParserDelegate: NSObject, XMLParserDelegate {
    private enum TextTarget {
        case title
        case creator
        case language
        case identifier
        case modified
        case renditionLayout
    }

    private(set) var metadata = EPUBPackageMetadata.empty
    private(set) var manifest: [EPUBManifestItem] = []
    private(set) var spine: [EPUBSpineItem] = []

    private var isInsideMetadata = false
    private var isInsideManifest = false
    private var isInsideSpine = false
    private var uniqueIdentifierID: String?
    private var currentIdentifierID: String?
    private var currentTextTarget: TextTarget?
    private var currentText = ""

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String]
    ) {
        let name = normalizedElementName(elementName, qName: qName)

        switch name {
        case "package":
            uniqueIdentifierID = attributeDict["unique-identifier"]
        case "metadata":
            isInsideMetadata = true
        case "manifest":
            isInsideManifest = true
        case "spine":
            isInsideSpine = true
        case "item" where isInsideManifest:
            parseManifestItem(attributes: attributeDict)
        case "itemref" where isInsideSpine:
            parseSpineItem(attributes: attributeDict)
        case "title" where isInsideMetadata:
            beginText(.title)
        case "creator" where isInsideMetadata:
            beginText(.creator)
        case "language" where isInsideMetadata:
            beginText(.language)
        case "identifier" where isInsideMetadata:
            currentIdentifierID = attributeDict["id"]
            beginText(.identifier)
        case "meta" where isInsideMetadata:
            parseMetadataMeta(attributes: attributeDict)
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard currentTextTarget != nil else {
            return
        }
        currentText += string
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let name = normalizedElementName(elementName, qName: qName)

        switch name {
        case "metadata":
            isInsideMetadata = false
        case "manifest":
            isInsideManifest = false
        case "spine":
            isInsideSpine = false
        case "title", "creator", "language", "identifier", "meta":
            commitTextIfNeeded()
        default:
            break
        }
    }

    private func parseManifestItem(attributes: [String: String]) {
        guard let id = attributes["id"],
              let href = attributes["href"],
              let mediaType = attributes["media-type"],
              !id.isEmpty,
              !href.isEmpty,
              !mediaType.isEmpty
        else {
            return
        }

        manifest.append(
            EPUBManifestItem(
                id: id,
                href: href,
                mediaType: mediaType,
                properties: attributes["properties"]?.split(whereSeparator: \.isWhitespace).map(String.init) ?? []
            )
        )
    }

    private func parseSpineItem(attributes: [String: String]) {
        guard let idref = attributes["idref"], !idref.isEmpty else {
            return
        }

        spine.append(
            EPUBSpineItem(
                idref: idref,
                linear: attributes["linear"]?.lowercased() != "no",
                properties: attributes["properties"]?.split(whereSeparator: \.isWhitespace).map(String.init) ?? []
            )
        )
    }

    private func parseMetadataMeta(attributes: [String: String]) {
        if attributes["property"] == "dcterms:modified" {
            beginText(.modified)
            return
        }

        if attributes["property"] == "rendition:layout" {
            beginText(.renditionLayout)
            return
        }

        if attributes["name"]?.lowercased() == "rendition:layout",
           let layout = attributes["content"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !layout.isEmpty
        {
            metadata.renditionLayout = layout
            return
        }

        if attributes["name"]?.lowercased() == "fixed-layout",
           let fixedLayout = attributes["content"]?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           ["true", "yes", "1"].contains(fixedLayout)
        {
            metadata.renditionLayout = "fixed"
            return
        }

        guard attributes["name"]?.lowercased() == "cover",
              let coverItemID = attributes["content"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !coverItemID.isEmpty
        else {
            return
        }
        metadata.coverItemID = coverItemID
    }

    private func beginText(_ target: TextTarget) {
        currentTextTarget = target
        currentText = ""
    }

    private func commitTextIfNeeded() {
        guard let target = currentTextTarget else {
            return
        }

        let value = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.isEmpty {
            switch target {
            case .title:
                if metadata.title == nil {
                    metadata.title = value
                }
            case .creator:
                metadata.creators.append(value)
            case .language:
                if metadata.language == nil {
                    metadata.language = value
                }
            case .identifier:
                if metadata.identifier == nil || currentIdentifierID == uniqueIdentifierID {
                    metadata.identifier = value
                }
            case .modified:
                metadata.modified = value
            case .renditionLayout:
                if metadata.renditionLayout == nil {
                    metadata.renditionLayout = value
                }
            }
        }

        currentIdentifierID = nil
        currentTextTarget = nil
        currentText = ""
    }
}

func normalizedElementName(_ elementName: String, qName: String?) -> String {
    let name = qName?.isEmpty == false ? qName ?? elementName : elementName
    return name.split(separator: ":").last.map(String.init) ?? name
}

