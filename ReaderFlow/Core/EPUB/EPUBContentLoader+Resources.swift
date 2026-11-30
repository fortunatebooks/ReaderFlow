import Foundation
import SwiftSoup

extension EPUBContentLoader {
    func rewriteResourceReferences(
        in body: Element,
        baseHref: String,
        resolver: EPUBResourceResolver,
        bookId: UUID,
        internalLinkTargets: [String: InternalLinkTarget],
        currentTarget: InternalLinkTarget?,
        chapterID: String
    ) throws {
        try rewriteURLAttribute(
            "href",
            selector: "[href]",
            in: body,
            baseHref: baseHref,
            resolver: resolver,
            bookId: bookId,
            internalLinkTargets: internalLinkTargets,
            currentTarget: currentTarget
        )
        try rewriteURLAttribute("src", selector: "[src]", in: body, baseHref: baseHref, resolver: resolver, bookId: bookId)
        try rewriteURLAttribute("poster", selector: "[poster]", in: body, baseHref: baseHref, resolver: resolver, bookId: bookId)
        try rewriteURLAttribute(
            "xlink:href",
            selector: "[xlink\\:href]",
            in: body,
            baseHref: baseHref,
            resolver: resolver,
            bookId: bookId
        )
        try rewriteSrcsetAttributes(in: body, baseHref: baseHref, resolver: resolver, bookId: bookId)
        try rewriteInlineStyles(in: body, baseHref: baseHref, resolver: resolver, bookId: bookId)
        try rewriteStyleElements(in: body, baseHref: baseHref, resolver: resolver, bookId: bookId, chapterID: chapterID)
    }

    func authorStylesheetHTML(
        document: Document,
        baseHref: String,
        expandedRootURL: URL,
        resolver: EPUBResourceResolver,
        bookId: UUID,
        chapterID: String
    ) -> String {
        let links = (try? document.select("link[href]").array()) ?? []
        let linkedStyles = links.compactMap { element -> String? in
            guard let rel = try? element.attr("rel").lowercased(),
                  let href = try? element.attr("href")
            else {
                return nil
            }
            let relTokens = rel.split(whereSeparator: \.isWhitespace).map(String.init)
            guard relTokens.contains("stylesheet"),
                  !relTokens.contains("alternate"),
                  let css = stylesheetCSS(
                      href: href,
                      baseHref: baseHref,
                      expandedRootURL: expandedRootURL,
                      resolver: resolver,
                      bookId: bookId
                  ),
                  !css.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else {
                return nil
            }

            let media = (try? element.attr("media").trimmingCharacters(in: .whitespacesAndNewlines)) ?? ""
            let scopedCSS = wrapCSSForMediaIfNeeded(
                scopeAuthorCSS(css, chapterID: chapterID),
                media: media
            )
            return """
            <style data-readerflow-author-stylesheet="\(href.htmlEscaped)">
            \(scopedCSS.escapedForStyleElement)
            </style>
            """
        }

        let inlineStyles = ((try? document.select("head style").array()) ?? []).compactMap { element -> String? in
            guard let css = try? element.html(),
                  !css.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else {
                return nil
            }
            let rewritten = rewriteCSSURLs(
                css,
                baseHref: baseHref,
                resolver: resolver,
                bookId: bookId
            )
            let media = (try? element.attr("media").trimmingCharacters(in: .whitespacesAndNewlines)) ?? ""
            let scopedCSS = wrapCSSForMediaIfNeeded(
                scopeAuthorCSS(rewritten, chapterID: chapterID),
                media: media
            )
            guard !scopedCSS.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return nil
            }
            return """
            <style data-readerflow-author-style="inline">
            \(scopedCSS.escapedForStyleElement)
            </style>
            """
        }

        return (linkedStyles + inlineStyles).joined(separator: "\n")
    }

    func rewriteURLAttribute(
        _ attribute: String,
        selector: String,
        in body: Element,
        baseHref: String,
        resolver: EPUBResourceResolver,
        bookId: UUID,
        internalLinkTargets: [String: InternalLinkTarget] = [:],
        currentTarget: InternalLinkTarget? = nil
    ) throws {
        for element in try body.select(selector).array() {
            let value = try element.attr(attribute)
            if attribute == "href",
               shouldPreserveLocalFragment(value),
               let currentTarget
            {
                try element.attr(attribute, fragmentHref(value, target: currentTarget))
                continue
            }
            if shouldPreserveLocalFragment(value) {
                continue
            }
            if attribute == "href" {
                if let internalHref = internalDocumentHref(
                    for: value,
                    baseHref: baseHref,
                    resolver: resolver,
                    targets: internalLinkTargets
                ) {
                    try element.attr(attribute, internalHref)
                    continue
                }
                if isHTMLResourceHref(value, baseHref: baseHref, resolver: resolver) {
                    try element.removeAttr(attribute)
                    continue
                }
            }
            if let readerURL = readerURL(for: value, bookId: bookId, relativeTo: baseHref, resolver: resolver) {
                try element.attr(attribute, readerURL.absoluteString)
            } else {
                try element.removeAttr(attribute)
            }
        }
    }

    func rewriteSrcsetAttributes(
        in body: Element,
        baseHref: String,
        resolver: EPUBResourceResolver,
        bookId: UUID
    ) throws {
        for element in try body.select("[srcset]").array() {
            let rewrittenCandidates = try element.attr("srcset")
                .split(separator: ",")
                .compactMap { candidate -> String? in
                    let parts = candidate
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .split(maxSplits: 1, whereSeparator: \.isWhitespace)
                        .map(String.init)
                    guard let href = parts.first,
                          let readerURL = readerURL(for: href, bookId: bookId, relativeTo: baseHref, resolver: resolver)
                    else {
                        return nil
                    }

                    if parts.count == 2 {
                        return readerURL.absoluteString + " " + parts[1]
                    }
                    return readerURL.absoluteString
                }

            if rewrittenCandidates.isEmpty {
                try element.removeAttr("srcset")
            } else {
                try element.attr("srcset", rewrittenCandidates.joined(separator: ", "))
            }
        }
    }

    func rewriteInlineStyles(
        in body: Element,
        baseHref: String,
        resolver: EPUBResourceResolver,
        bookId: UUID
    ) throws {
        for element in try body.select("[style]").array() {
            let rewritten = try rewriteCSSURLs(
                element.attr("style"),
                baseHref: baseHref,
                resolver: resolver,
                bookId: bookId
            )
            if rewritten.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                try element.removeAttr("style")
            } else {
                try element.attr("style", rewritten)
            }
        }
    }

    func rewriteStyleElements(
        in body: Element,
        baseHref: String,
        resolver: EPUBResourceResolver,
        bookId: UUID,
        chapterID: String
    ) throws {
        for element in try body.select("style").array() {
            let rewritten = try rewriteCSSURLs(
                element.html(),
                baseHref: baseHref,
                resolver: resolver,
                bookId: bookId
            )
            try element.html(scopeAuthorCSS(rewritten, chapterID: chapterID).escapedForStyleElement)
        }
    }
}
