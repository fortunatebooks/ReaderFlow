import Foundation

struct EPUBNCXParser {
    private let maximumBytes = 4 * 1024 * 1024

    func parse(
        at url: URL,
        ncxHref: String,
        resolver: EPUBResourceResolver
    ) -> [TableOfContentsEntry] {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size <= maximumBytes,
              let parser = XMLParser(contentsOf: url)
        else { return [] }
        let delegate = NCXXMLDelegate()
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse() else { return [] }
        return delegate.nodes.compactMap { entry(from: $0, ncxHref: ncxHref, resolver: resolver) }
    }

    private func entry(
        from node: NCXNode,
        ncxHref: String,
        resolver: EPUBResourceResolver
    ) -> TableOfContentsEntry? {
        let title = node.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty,
              let href = resolver.normalizedResourcePath(node.source, relativeTo: ncxHref)
        else { return nil }
        return TableOfContentsEntry(
            title: title,
            href: href,
            children: node.children.compactMap { entry(from: $0, ncxHref: ncxHref, resolver: resolver) }
        )
    }
}

private struct NCXNode {
    var title = ""
    var source = ""
    var children: [NCXNode] = []
}

private final class NCXXMLDelegate: NSObject, XMLParserDelegate {
    var nodes: [NCXNode] = []
    private var stack: [NCXNode] = []
    private var capturesLabelText = false

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        switch localName(elementName) {
        case "navPoint":
            stack.append(NCXNode())
        case "text":
            capturesLabelText = !stack.isEmpty
        case "content":
            if !stack.isEmpty {
                stack[stack.count - 1].source = attributeDict["src"] ?? ""
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if capturesLabelText, !stack.isEmpty {
            stack[stack.count - 1].title += string
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?
    ) {
        switch localName(elementName) {
        case "text":
            capturesLabelText = false
        case "navPoint":
            guard let node = stack.popLast() else { return }
            if stack.isEmpty {
                nodes.append(node)
            } else {
                stack[stack.count - 1].children.append(node)
            }
        default:
            break
        }
    }

    private func localName(_ name: String) -> String {
        name.split(separator: ":").last.map(String.init) ?? name
    }
}
