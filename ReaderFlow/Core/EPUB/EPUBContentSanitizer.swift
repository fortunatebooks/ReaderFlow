import Foundation
import SwiftSoup

struct EPUBContentSanitizer {
    private let blockedElements = "script, iframe, object, embed, form, base, meta, input, button, textarea, select"
    private let blockedAttributes = Set(["srcdoc", "action", "formaction", "ping"])
    private let URLAttributes = Set(["href", "src", "poster", "xlink:href"])

    func sanitizeHTML(_ html: String) -> String {
        guard let document = try? SwiftSoup.parseBodyFragment(html),
              let body = document.body()
        else {
            return ""
        }

        _ = try? body.select(blockedElements).remove()
        let elements = (try? body.getAllElements()) ?? Elements()
        for element in elements {
            let attributeNames = element.getAttributes()?.asList().map { $0.getKey() } ?? []
            for name in attributeNames {
                let normalizedName = name.lowercased()
                if normalizedName.hasPrefix("on") || blockedAttributes.contains(normalizedName) {
                    _ = try? element.removeAttr(name)
                    continue
                }
                if URLAttributes.contains(normalizedName),
                   let value = try? element.attr(name),
                   isUnsafeURLValue(value)
                {
                    _ = try? element.removeAttr(name)
                }
            }
        }

        var sanitized = (try? body.html()) ?? ""
        sanitized = sanitized.replacingOccurrences(
            of: #"url\(\s*(['\"]?)\s*https?://[\s\S]*?\1\s*\)"#,
            with: "url()",
            options: [.regularExpression, .caseInsensitive]
        )
        sanitized = sanitized.replacingOccurrences(
            of: #"@import\s+(?:url\()?\s*(['\"]?)\s*https?://[\s\S]*?\1\s*\)?\s*;"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        return sanitized
    }

    private func isUnsafeURLValue(_ value: String) -> Bool {
        let compact = value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .unicodeScalars
            .filter { $0.value > 0x20 }
            .map(String.init)
            .joined()
            .lowercased()
        return compact.hasPrefix("javascript:")
            || compact.hasPrefix("vbscript:")
            || compact.hasPrefix("http:")
            || compact.hasPrefix("https:")
            || compact.hasPrefix("//")
    }
}
