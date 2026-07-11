import Foundation
import SwiftSoup

extension EPUBContentLoader {
    func shouldPreserveLocalFragment(_ value: String) -> Bool {
        value.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("#")
    }

    func readerURL(
        for href: String,
        bookId: UUID,
        relativeTo baseHref: String,
        resolver: EPUBResourceResolver
    ) -> URL? {
        let trimmed = href.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.hasPrefix("//"),
              URLComponents(string: trimmed)?.scheme == nil
        else {
            return nil
        }
        return resolver.readerURL(for: trimmed, bookId: bookId, relativeTo: baseHref)
    }

    func internalLinkTargets(
        for items: [EPUBReadingOrderItem],
        resolver: EPUBResourceResolver
    ) -> [String: InternalLinkTarget] {
        var targets: [String: InternalLinkTarget] = [:]
        for (index, item) in items.enumerated() {
            guard let normalizedPath = resolver.normalizedResourcePath(item.href) else {
                continue
            }
            let path = resourcePath(from: normalizedPath)
            if targets[path] == nil {
                let chapterID = "rf-spine-\(index)"
                targets[path] = InternalLinkTarget(chapterID: chapterID, fragmentPrefix: chapterID)
            }
        }
        return targets
    }

    func internalLinkTarget(
        for href: String,
        resolver: EPUBResourceResolver,
        targets: [String: InternalLinkTarget]
    ) -> InternalLinkTarget? {
        guard let normalizedPath = resolver.normalizedResourcePath(href) else {
            return nil
        }
        return targets[resourcePath(from: normalizedPath)]
    }

    func internalDocumentHref(
        for href: String,
        baseHref: String,
        resolver: EPUBResourceResolver,
        targets: [String: InternalLinkTarget]
    ) -> String? {
        let trimmed = href.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.hasPrefix("//"),
              URLComponents(string: trimmed)?.scheme == nil,
              let normalizedPath = resolver.normalizedResourcePath(trimmed, relativeTo: baseHref)
        else {
            return nil
        }

        let resourcePath = resourcePath(from: normalizedPath)
        guard let targetID = targets[resourcePath] else {
            return nil
        }
        return fragmentHref(normalizedPath, target: targetID)
    }

    func isHTMLResourceHref(
        _ href: String,
        baseHref: String,
        resolver: EPUBResourceResolver
    ) -> Bool {
        let trimmed = href.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.hasPrefix("//"),
              URLComponents(string: trimmed)?.scheme == nil,
              let normalizedPath = resolver.normalizedResourcePath(trimmed, relativeTo: baseHref)
        else {
            return false
        }

        let path = resourcePath(from: normalizedPath).lowercased()
        return path.hasSuffix(".xhtml") || path.hasSuffix(".html") || path.hasSuffix(".htm")
    }

    func resourcePath(from normalizedPath: String) -> String {
        normalizedPath
            .split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
            .first
            .map(String.init) ?? normalizedPath
    }

    func namespaceElementIDs(in body: Element, prefix: String) throws {
        for element in try body.select("[id]").array() {
            let id = try element.attr("id").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty else {
                continue
            }
            try element.attr("id", namespacedFragmentID(id, prefix: prefix))
        }
    }

    func fragmentHref(_ href: String, target: InternalLinkTarget) -> String {
        guard let fragment = hrefFragment(from: href) else {
            return "#\(target.chapterID)"
        }
        return "#\(namespacedFragmentID(fragment, prefix: target.fragmentPrefix))"
    }

    func hrefFragment(from href: String) -> String? {
        let parts = href.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count > 1, !parts[1].isEmpty else {
            return nil
        }
        return String(parts[1])
    }

    func namespacedFragmentID(_ fragment: String, prefix: String) -> String {
        prefix + "-" + fragment
    }

    func chapterTitle(document: Document, body: Element, fallback: String) -> String {
        if let title = try? document.title().trimmingCharacters(in: .whitespacesAndNewlines),
           !title.isEmpty
        {
            return title
        }

        if let heading = try? body.select("h1, h2, h3, h4, h5, h6").first(),
           let headingText = try? heading.text().trimmingCharacters(in: .whitespacesAndNewlines),
           !headingText.isEmpty
        {
            return headingText
        }

        return fallback
    }
}
