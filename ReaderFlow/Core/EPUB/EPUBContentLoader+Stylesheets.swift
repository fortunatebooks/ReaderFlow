import Foundation
import SwiftSoup

extension EPUBContentLoader {
    func stylesheetCSS(
        href: String,
        baseHref: String,
        expandedRootURL: URL,
        resolver: EPUBResourceResolver,
        bookId: UUID
    ) -> String? {
        var importStack: Set<String> = []
        return stylesheetCSS(
            href: href,
            baseHref: baseHref,
            expandedRootURL: expandedRootURL,
            resolver: resolver,
            bookId: bookId,
            importStack: &importStack,
            depth: 0
        )
    }

    func stylesheetCSS(
        href: String,
        baseHref: String,
        expandedRootURL: URL,
        resolver: EPUBResourceResolver,
        bookId: UUID,
        importStack: inout Set<String>,
        depth: Int
    ) -> String? {
        guard depth <= maximumStylesheetImportDepth,
              let normalizedPath = resolver.normalizedResourcePath(href, relativeTo: baseHref)
        else {
            return nil
        }

        let resourcePath = resourcePath(from: normalizedPath)
        guard !importStack.contains(resourcePath),
              let fileURL = EPUBResourceResolver.fileURL(forNormalizedResourcePath: resourcePath, rootURL: expandedRootURL),
              fileManager.fileExists(atPath: fileURL.path),
              let css = readStylesheet(at: fileURL)
        else {
            return nil
        }
        importStack.insert(resourcePath)
        defer {
            importStack.remove(resourcePath)
        }

        let inlinedImports = inlineCSSImports(
            css,
            baseHref: normalizedPath,
            expandedRootURL: expandedRootURL,
            resolver: resolver,
            bookId: bookId,
            importStack: &importStack,
            depth: depth
        )
        return rewriteCSSURLs(inlinedImports, baseHref: normalizedPath, resolver: resolver, bookId: bookId)
    }

    func readStylesheet(at url: URL) -> String? {
        guard let data = try? Data(contentsOf: url),
              data.count <= maximumStylesheetBytes
        else {
            return nil
        }

        return String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .utf16)
            ?? String(data: data, encoding: .isoLatin1)
    }

    func inlineCSSImports(
        _ css: String,
        baseHref: String,
        expandedRootURL: URL,
        resolver: EPUBResourceResolver,
        bookId: UUID,
        importStack: inout Set<String>,
        depth: Int
    ) -> String {
        let patterns = [
            (
                pattern: #"@import\s+(?:url\(\s*)?(['"])(.*?)\1\s*\)?\s*([^;]*);"#,
                hrefGroup: 2,
                mediaGroup: 3
            ),
            (
                pattern: #"@import\s+url\(\s*([^'"\)\s][^\)]*?)\s*\)\s*([^;]*);"#,
                hrefGroup: 1,
                mediaGroup: 2
            ),
        ]
        var output = css
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern.pattern, options: [.caseInsensitive]) else {
                continue
            }
            output = replaceCSSImports(
                in: output,
                regex: regex,
                hrefGroup: pattern.hrefGroup,
                mediaGroup: pattern.mediaGroup,
                baseHref: baseHref,
                expandedRootURL: expandedRootURL,
                resolver: resolver,
                bookId: bookId,
                importStack: &importStack,
                depth: depth
            )
        }
        return output
    }

    func replaceCSSImports(
        in css: String,
        regex: NSRegularExpression,
        hrefGroup: Int,
        mediaGroup: Int,
        baseHref: String,
        expandedRootURL: URL,
        resolver: EPUBResourceResolver,
        bookId: UUID,
        importStack: inout Set<String>,
        depth: Int
    ) -> String {
        let input = css as NSString
        var output = css
        for match in regex.matches(in: css, range: NSRange(location: 0, length: input.length)).reversed() {
            guard match.numberOfRanges > max(hrefGroup, mediaGroup) else { continue }
            let hrefRange = match.range(at: hrefGroup)
            let mediaRange = match.range(at: mediaGroup)
            guard hrefRange.location != NSNotFound else { continue }
            let href = input.substring(with: hrefRange).trimmingCharacters(in: .whitespacesAndNewlines)
            let media = mediaRange.location == NSNotFound
                ? ""
                : input.substring(with: mediaRange).trimmingCharacters(in: .whitespacesAndNewlines)

            guard let importedCSS = stylesheetCSS(
                href: href,
                baseHref: baseHref,
                expandedRootURL: expandedRootURL,
                resolver: resolver,
                bookId: bookId,
                importStack: &importStack,
                depth: depth + 1
            ) else {
                output = (output as NSString).replacingCharacters(in: match.range, with: "")
                continue
            }

            let replacement: String = if media.isEmpty {
                importedCSS
            } else if let sanitizedMedia = sanitizedMediaQuery(media) {
                "@media \(sanitizedMedia) {\n\(importedCSS)\n}"
            } else {
                ""
            }
            output = (output as NSString).replacingCharacters(in: match.range, with: replacement)
        }
        return output
    }

    func wrapCSSForMediaIfNeeded(_ css: String, media: String) -> String {
        let trimmedMedia = media.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedMedia.isEmpty,
              trimmedMedia.lowercased() != "all"
        else {
            return css
        }
        guard let sanitizedMedia = sanitizedMediaQuery(trimmedMedia) else {
            return ""
        }
        return "@media \(sanitizedMedia) {\n\(css)\n}"
    }

    func sanitizedMediaQuery(_ media: String) -> String? {
        let trimmed = media.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.range(of: #"^[A-Za-z0-9_\-\s,():./]+$"#, options: .regularExpression) != nil
        else {
            return nil
        }
        return trimmed
    }

    func scopeAuthorCSS(_ css: String, chapterID: String) -> String {
        scopeCSSBlock(css, chapterID: chapterID)
    }

    func scopeCSSBlock(_ css: String, chapterID: String) -> String {
        var output = ""
        var cursor = css.startIndex

        while let openBrace = nextRuleOpenBrace(in: css, from: cursor) {
            let selectorRange = cursor ..< openBrace
            let selector = String(css[selectorRange])
            guard let closeBrace = matchingCloseBrace(in: css, openingAt: openBrace) else {
                return output
            }

            let bodyStart = css.index(after: openBrace)
            let body = String(css[bodyStart ..< closeBrace])
            output += scopedRule(selector: selector, body: body, chapterID: chapterID)
            cursor = css.index(after: closeBrace)
        }

        output += css[cursor...]
        return output
    }

    func nextRuleOpenBrace(in css: String, from startIndex: String.Index) -> String.Index? {
        var index = startIndex
        var stringDelimiter: Character?
        var isEscaped = false
        var isInComment = false

        while index < css.endIndex {
            let character = css[index]
            let nextIndex = css.index(after: index)
            let nextCharacter = nextIndex < css.endIndex ? css[nextIndex] : nil

            if isInComment {
                if character == "*", nextCharacter == "/" {
                    isInComment = false
                    index = css.index(after: nextIndex)
                    continue
                }
                index = nextIndex
                continue
            }

            if let delimiter = stringDelimiter {
                if isEscaped {
                    isEscaped = false
                } else if character == "\\" {
                    isEscaped = true
                } else if character == delimiter {
                    stringDelimiter = nil
                }
                index = nextIndex
                continue
            }

            if character == "/", nextCharacter == "*" {
                isInComment = true
                index = css.index(after: nextIndex)
                continue
            }

            if character == "\"" || character == "'" {
                stringDelimiter = character
                index = nextIndex
                continue
            }

            if character == "{" {
                return index
            }
            index = nextIndex
        }
        return nil
    }

    func scopedRule(selector: String, body: String, chapterID: String) -> String {
        let trimmedSelector = selector.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSelector.isEmpty,
              !trimmedSelector.contains("{"),
              !trimmedSelector.contains("}")
        else {
            return ""
        }

        let lowercased = trimmedSelector.lowercased()
        if lowercased.hasPrefix("@media")
            || lowercased.hasPrefix("@supports")
            || lowercased.hasPrefix("@container")
        {
            return "\(selector){\(scopeCSSBlock(body, chapterID: chapterID))}"
        }

        if lowercased.hasPrefix("@font-face")
            || lowercased.hasPrefix("@keyframes")
            || lowercased.hasPrefix("@-webkit-keyframes")
        {
            return "\(selector){\(body)}"
        }

        if lowercased.hasPrefix("@page") {
            return ""
        }

        let scopedSelectors = selector
            .split(separator: ",", omittingEmptySubsequences: false)
            .map { scopeSelector(String($0), chapterID: chapterID) }
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: ", ")

        guard !scopedSelectors.isEmpty else {
            return ""
        }
        return "\(scopedSelectors){\(body)}"
    }

    func matchingCloseBrace(in css: String, openingAt openBrace: String.Index) -> String.Index? {
        var depth = 0
        var index = openBrace
        var stringDelimiter: Character?
        var isEscaped = false
        var isInComment = false

        while index < css.endIndex {
            let character = css[index]
            let nextIndex = css.index(after: index)
            let nextCharacter = nextIndex < css.endIndex ? css[nextIndex] : nil

            if isInComment {
                if character == "*", nextCharacter == "/" {
                    isInComment = false
                    index = css.index(after: nextIndex)
                    continue
                }
                index = nextIndex
                continue
            }

            if let delimiter = stringDelimiter {
                if isEscaped {
                    isEscaped = false
                } else if character == "\\" {
                    isEscaped = true
                } else if character == delimiter {
                    stringDelimiter = nil
                }
                index = nextIndex
                continue
            }

            if character == "/", nextCharacter == "*" {
                isInComment = true
                index = css.index(after: nextIndex)
                continue
            }

            if character == "\"" || character == "'" {
                stringDelimiter = character
                index = nextIndex
                continue
            }

            switch css[index] {
            case "{":
                depth += 1
            case "}":
                depth -= 1
                if depth == 0 {
                    return index
                }
            default:
                break
            }
            index = nextIndex
        }
        return nil
    }

    func scopeSelector(_ selector: String, chapterID: String) -> String {
        let leadingWhitespace = String(selector.prefix { $0.isWhitespace })
        let trimmed = selector.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ""
        }

        let scope = "#\(chapterID)"
        let lowercased = trimmed.lowercased()
        if lowercased == "html" || lowercased == "body" || lowercased == ":root" {
            return leadingWhitespace + scope
        }

        for rootSelector in ["html", "body", ":root"] {
            if let replaced = replacingRootSelector(rootSelector, in: trimmed, scope: scope) {
                return leadingWhitespace + replaced
            }
        }

        if trimmed.hasPrefix(scope) {
            return leadingWhitespace + trimmed
        }
        return leadingWhitespace + scope + " " + trimmed
    }

    func replacingRootSelector(_ rootSelector: String, in selector: String, scope: String) -> String? {
        guard selector.lowercased().hasPrefix(rootSelector) else {
            return nil
        }

        let boundaryIndex = selector.index(selector.startIndex, offsetBy: rootSelector.count)
        guard boundaryIndex == selector.endIndex || isSelectorBoundary(selector[boundaryIndex]) else {
            return nil
        }
        return scope + String(selector[boundaryIndex...])
    }

    func isSelectorBoundary(_ character: Character) -> Bool {
        String(character).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || [">", "+", "~", ".", "#", ":", "["].contains(String(character))
    }

    func rewriteCSSURLs(
        _ css: String,
        baseHref: String,
        resolver: EPUBResourceResolver,
        bookId: UUID
    ) -> String {
        let pattern = #"url\(\s*(['"]?)(.*?)\1\s*\)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return css
        }

        let input = css as NSString
        var output = css
        for match in regex.matches(in: css, range: NSRange(location: 0, length: input.length)).reversed() {
            guard match.numberOfRanges >= 3 else { continue }
            let rawValue = input.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
            if rawValue.lowercased().hasPrefix("readerflow://") {
                continue
            }
            guard !shouldPreserveLocalFragment(rawValue),
                  let rewritten = readerURL(for: rawValue, bookId: bookId, relativeTo: baseHref, resolver: resolver)
            else {
                output = (output as NSString).replacingCharacters(in: match.range, with: "url()")
                continue
            }

            output = (output as NSString).replacingCharacters(in: match.range, with: "url('\(rewritten.absoluteString)')")
        }

        return output
    }
}
