import Foundation

extension EPUBContentLoader {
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

