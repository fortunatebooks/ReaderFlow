import Foundation

extension EPUBContentLoader {
    func scopeAuthorCSS(_ css: String, chapterID: String) -> String {
        let withoutDocumentAtRules = css.replacingOccurrences(
            of: #"(?i)@(charset|namespace)\s+[^;]*;"#,
            with: "",
            options: .regularExpression
        )
        return scopeCSSBlock(withoutDocumentAtRules, chapterID: chapterID)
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

        let scopedSelectors = splitSelectorList(selector)
            .map { scopeSelector($0, chapterID: chapterID) }
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: ", ")

        guard !scopedSelectors.isEmpty else {
            return ""
        }
        return "\(scopedSelectors){\(body)}"
    }

    /// Splits a selector list only at top-level commas. Commas inside :is(),
    /// :not(), :where(), attribute values, and quoted strings are part of one
    /// selector and must not be treated as list separators.
    func splitSelectorList(_ selector: String) -> [String] {
        var parts: [String] = []
        var start = selector.startIndex
        var index = selector.startIndex
        var parenthesesDepth = 0
        var bracketsDepth = 0
        var stringDelimiter: Character?
        var isEscaped = false

        while index < selector.endIndex {
            let character = selector[index]
            if let delimiter = stringDelimiter {
                if isEscaped {
                    isEscaped = false
                } else if character == "\\" {
                    isEscaped = true
                } else if character == delimiter {
                    stringDelimiter = nil
                }
            } else {
                switch character {
                case "\"", "'":
                    stringDelimiter = character
                case "(":
                    parenthesesDepth += 1
                case ")":
                    parenthesesDepth = max(0, parenthesesDepth - 1)
                case "[":
                    bracketsDepth += 1
                case "]":
                    bracketsDepth = max(0, bracketsDepth - 1)
                case "," where parenthesesDepth == 0 && bracketsDepth == 0:
                    parts.append(String(selector[start ..< index]))
                    start = selector.index(after: index)
                default:
                    break
                }
            }
            index = selector.index(after: index)
        }
        parts.append(String(selector[start...]))
        return parts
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
}
