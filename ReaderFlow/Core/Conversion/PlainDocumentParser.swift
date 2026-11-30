import Foundation
import SwiftSoup

struct PlainDocumentParser {
    func parse(text: String, type: ImportDocumentType, fallbackTitle: String) throws -> ImportedDocument {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { throw DocumentConversionError.emptyDocument }

        let blocks: [ImportedDocumentBlock]
        switch type {
        case .html, .htm:
            blocks = try htmlBlocks(normalized)
        case .markdown:
            blocks = markdownBlocks(normalized)
        case .text:
            blocks = textBlocks(normalized)
        case .docx, .epub:
            throw DocumentConversionError.unsupportedFormat
        }
        guard blocks.contains(where: isReadableBlock) else {
            throw DocumentConversionError.emptyDocument
        }
        return ImportedDocument(
            title: fallbackTitle,
            author: "Unknown Author",
            language: Locale.current.language.languageCode?.identifier ?? "en",
            chapters: splitIntoChapters(blocks, fallbackTitle: fallbackTitle)
        )
    }

    private func htmlBlocks(_ html: String) throws -> [ImportedDocumentBlock] {
        let document = try SwiftSoup.parse(html)
        try document.select("script, style, iframe, object, embed, form, nav").remove()
        let title = try document.title().trimmingCharacters(in: .whitespacesAndNewlines)
        var blocks: [ImportedDocumentBlock] = []
        for element in try document.select("h1, h2, h3, h4, h5, h6, p, li, blockquote, hr") {
            let tag = element.tagName().lowercased()
            if tag == "p", hasAncestor(element, namedAnyOf: ["li", "blockquote"]) {
                continue
            }
            if tag == "hr" {
                blocks.append(.sceneBreak)
                continue
            }
            let text = try element.text().trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            if tag.hasPrefix("h"), let level = Int(tag.dropFirst()) {
                blocks.append(.heading(level: level, text: text))
            } else if tag == "li" {
                blocks.append(.listItem(text))
            } else if tag == "blockquote" {
                blocks.append(.blockquote(text))
            } else {
                blocks.append(.paragraph(text))
            }
        }
        if blocks.isEmpty, let bodyText = try document.body()?.text(), !bodyText.isEmpty {
            blocks = textBlocks(bodyText)
        }
        guard blocks.contains(where: isReadableBlock) else {
            return []
        }
        let alreadyStartsWithTitle = blocks.first.map { block in
            if case let .heading(_, heading) = block {
                return heading.compare(title, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            }
            return false
        } ?? false
        if !title.isEmpty, !alreadyStartsWithTitle {
            blocks.insert(.heading(level: 1, text: title), at: 0)
        }
        return blocks
    }

    private func hasAncestor(_ element: Element, namedAnyOf names: Set<String>) -> Bool {
        var ancestor = element.parent()
        while let current = ancestor {
            if names.contains(current.tagName().lowercased()) {
                return true
            }
            ancestor = current.parent()
        }
        return false
    }

    private func markdownBlocks(_ markdown: String) -> [ImportedDocumentBlock] {
        var blocks: [ImportedDocumentBlock] = []
        var paragraph: [String] = []
        func flush() {
            guard !paragraph.isEmpty else { return }
            blocks.append(.paragraph(paragraph.joined(separator: " ")))
            paragraph.removeAll()
        }
        for rawLine in markdown.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                flush()
                continue
            }
            if line == "***" || line == "---" || line == "___" {
                flush()
                blocks.append(.sceneBreak)
                continue
            }
            let hashes = line.prefix { $0 == "#" }.count
            if hashes > 0, hashes <= 6, line.dropFirst(hashes).first == " " {
                flush()
                blocks.append(.heading(level: hashes, text: cleanMarkdownInline(String(line.dropFirst(hashes + 1)))))
            } else if line.hasPrefix("> ") {
                flush()
                blocks.append(.blockquote(cleanMarkdownInline(String(line.dropFirst(2)))))
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("+ ") {
                flush()
                blocks.append(.listItem(cleanMarkdownInline(String(line.dropFirst(2)))))
            } else {
                paragraph.append(cleanMarkdownInline(line))
            }
        }
        flush()
        return blocks
    }

    private func textBlocks(_ text: String) -> [ImportedDocumentBlock] {
        text.components(separatedBy: "\n\n").compactMap { raw in
            let paragraph = raw.split(whereSeparator: \Character.isNewline)
                .map(String.init).joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !paragraph.isEmpty else { return nil }
            return paragraph == "***" ? .sceneBreak : .paragraph(paragraph)
        }
    }

    private func splitIntoChapters(_ blocks: [ImportedDocumentBlock], fallbackTitle: String) -> [ImportedDocumentChapter] {
        var chapters: [ImportedDocumentChapter] = []
        var title = fallbackTitle
        var current: [ImportedDocumentBlock] = []
        for block in blocks {
            if case let .heading(level, heading) = block, level == 1, !current.isEmpty {
                chapters.append(.init(title: title, blocks: current))
                title = heading
                current = [block]
            } else {
                if case let .heading(level, heading) = block, level == 1 {
                    title = heading
                }
                current.append(block)
            }
        }
        if !current.isEmpty {
            chapters.append(.init(title: title, blocks: current))
        }
        return chapters.isEmpty ? [.init(title: fallbackTitle, blocks: blocks)] : chapters
    }

    private func isReadableBlock(_ block: ImportedDocumentBlock) -> Bool {
        switch block {
        case let .heading(_, text), let .paragraph(text), let .blockquote(text), let .listItem(text):
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .image:
            true
        case .sceneBreak:
            false
        }
    }

    private func cleanMarkdownInline(_ text: String) -> String {
        text.replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "__", with: "")
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "\\*", with: "*")
    }
}
