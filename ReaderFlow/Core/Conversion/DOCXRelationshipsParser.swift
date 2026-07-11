import Foundation

struct DOCXRelationshipsParser {
    func imageRelationships(extractedRoot: URL) -> [String: String] {
        let url = extractedRoot.appending(path: "word/_rels/document.xml.rels")
        guard let parser = XMLParser(contentsOf: url) else { return [:] }
        parser.shouldResolveExternalEntities = false
        let delegate = DOCXRelationshipsXMLDelegate()
        parser.delegate = delegate
        guard parser.parse() else { return [:] }
        return delegate.relationships
    }
}

private final class DOCXRelationshipsXMLDelegate: NSObject, XMLParserDelegate {
    var relationships: [String: String] = [:]

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        guard elementName.split(separator: ":").last == "Relationship" else { return }
        var attributes: [String: String] = [:]
        for (key, value) in attributeDict {
            let localName = key.split(separator: ":").last.map(String.init) ?? key
            guard attributes[localName] == nil else { return }
            attributes[localName] = value
        }
        guard let id = attributes["Id"],
              let target = attributes["Target"],
              attributes["Type"]?.hasSuffix("/image") == true,
              attributes["TargetMode"]?.lowercased() != "external"
        else { return }
        relationships[id] = target
    }
}
