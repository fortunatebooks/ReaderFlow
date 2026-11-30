import Foundation

extension EPUBContentLoader {
    func stylesheetCSS(
        href: String,
        baseHref: String,
        expandedRootURL: URL,
        resolver: EPUBResourceResolver,
        bookId: UUID
    ) -> String? {
        var importStack: Set<String> = []
        var remainingByteBudget = maximumCumulativeStylesheetBytes
        return stylesheetCSS(
            href: href,
            baseHref: baseHref,
            expandedRootURL: expandedRootURL,
            resolver: resolver,
            bookId: bookId,
            importStack: &importStack,
            remainingByteBudget: &remainingByteBudget,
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
        remainingByteBudget: inout Int,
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
              let css = readStylesheet(at: fileURL, remainingByteBudget: &remainingByteBudget)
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
            remainingByteBudget: &remainingByteBudget,
            depth: depth
        )
        return rewriteCSSURLs(inlinedImports, baseHref: normalizedPath, resolver: resolver, bookId: bookId)
    }

    func readStylesheet(at url: URL, remainingByteBudget: inout Int) -> String? {
        guard let fileSize = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              fileSize >= 0,
              fileSize <= maximumStylesheetBytes,
              fileSize <= remainingByteBudget,
              let data = try? Data(contentsOf: url, options: [.mappedIfSafe]),
              data.count <= maximumStylesheetBytes,
              data.count <= remainingByteBudget
        else {
            return nil
        }
        remainingByteBudget -= data.count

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
        remainingByteBudget: inout Int,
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
                remainingByteBudget: &remainingByteBudget,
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
        remainingByteBudget: inout Int,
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
                remainingByteBudget: &remainingByteBudget,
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

    private var maximumCumulativeStylesheetBytes: Int {
        2 * 1024 * 1024
    }
}
