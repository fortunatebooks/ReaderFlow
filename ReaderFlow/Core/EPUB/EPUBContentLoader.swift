import Foundation
import SwiftSoup

struct EPUBContentLoader {
    let fileManager: FileManager
    let sanitizer: EPUBContentSanitizer
    let maximumStylesheetBytes = 512 * 1024
    let maximumStylesheetImportDepth = 4
    let maximumRenderedContentBytes = 32 * 1024 * 1024
    let maximumChapterCount = 400

    init(
        fileManager: FileManager = .default,
        sanitizer: EPUBContentSanitizer = EPUBContentSanitizer()
    ) {
        self.fileManager = fileManager
        self.sanitizer = sanitizer
    }

    func loadChapters(
        expandedRootURL: URL,
        package: EPUBPackageDocument,
        bookId: UUID
    ) throws -> [ContinuousDocumentChapter] {
        let resolver = package.resourceResolver
        let chapterItems = package.readingOrder.filter { $0.linear && isHTML($0.mediaType) }
        guard chapterItems.count <= maximumChapterCount else {
            throw EPUBContentLoaderError.renderedContentTooLarge
        }
        let internalLinkTargets = internalLinkTargets(for: chapterItems, resolver: resolver)
        var renderedContentBytes = 0

        return try chapterItems.enumerated().map { index, item in
            let chapterID = "rf-spine-\(index)"
            let currentTarget = internalLinkTarget(for: item.href, resolver: resolver, targets: internalLinkTargets)
            let chapterURL = try chapterFileURL(
                for: item,
                expandedRootURL: expandedRootURL,
                resolver: resolver
            )
            let xhtml = try readXHTML(at: chapterURL, href: item.href)
            let document: Document
            do {
                document = try SwiftSoup.parse(xhtml)
            } catch {
                throw EPUBContentLoaderError.invalidXHTML(path: item.href, reason: error.localizedDescription)
            }

            guard let body = document.body() else {
                throw EPUBContentLoaderError.missingBody(path: item.href)
            }

            if let currentTarget {
                try namespaceElementIDs(in: body, prefix: currentTarget.fragmentPrefix)
            }
            try rewriteResourceReferences(
                in: body,
                baseHref: item.href,
                resolver: resolver,
                bookId: bookId,
                internalLinkTargets: internalLinkTargets,
                currentTarget: currentTarget,
                chapterID: chapterID
            )
            let authorStyles = authorStylesheetHTML(
                document: document,
                baseHref: item.href,
                expandedRootURL: expandedRootURL,
                resolver: resolver,
                bookId: bookId,
                chapterID: chapterID
            )
            let chapterHTML = try [authorStyles, body.html()]
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .joined(separator: "\n")

            let sanitizedHTML = sanitizer.sanitizeHTML(chapterHTML)
            let byteCount = sanitizedHTML.utf8.count
            let addition = renderedContentBytes.addingReportingOverflow(byteCount)
            guard !addition.overflow, addition.partialValue <= maximumRenderedContentBytes else {
                throw EPUBContentLoaderError.renderedContentTooLarge
            }
            renderedContentBytes = addition.partialValue

            return ContinuousDocumentChapter(
                href: item.href,
                title: chapterTitle(document: document, body: body, fallback: item.href),
                bodyHTML: sanitizedHTML
            )
        }
    }

    private func isHTML(_ mediaType: String) -> Bool {
        let lowercased = mediaType.lowercased()
        return lowercased == "application/xhtml+xml"
            || lowercased == "text/html"
            || lowercased.hasSuffix("+html")
            || lowercased.contains("html")
    }

    private func chapterFileURL(
        for item: EPUBReadingOrderItem,
        expandedRootURL: URL,
        resolver: EPUBResourceResolver
    ) throws -> URL {
        guard let normalizedPath = resolver.normalizedResourcePath(item.href),
              let fileURL = EPUBResourceResolver.fileURL(forNormalizedResourcePath: normalizedPath, rootURL: expandedRootURL)
        else {
            throw EPUBContentLoaderError.unsafeReadingOrderHref(item.href)
        }

        guard fileManager.fileExists(atPath: fileURL.path) else {
            throw EPUBContentLoaderError.missingReadingOrderFile(path: item.href)
        }
        return fileURL
    }

    private func readXHTML(at url: URL, href: String) throws -> String {
        guard let fileSize = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              fileSize <= 8 * 1024 * 1024
        else {
            throw EPUBContentLoaderError.renderedContentTooLarge
        }
        let data: Data
        do {
            data = try Data(contentsOf: url, options: [.mappedIfSafe])
        } catch {
            throw EPUBContentLoaderError.unreadableXHTML(path: href)
        }

        if let string = String(data: data, encoding: .utf8) {
            return string
        }
        if let string = String(data: data, encoding: .utf16) {
            return string
        }
        if let string = String(data: data, encoding: .isoLatin1) {
            return string
        }
        throw EPUBContentLoaderError.unreadableXHTML(path: href)
    }
}

extension String {
    var escapedForStyleElement: String {
        replacingOccurrences(of: "</", with: "<\\/")
    }
}

struct InternalLinkTarget: Hashable {
    var chapterID: String
    var fragmentPrefix: String
}

enum EPUBContentLoaderError: LocalizedError, Equatable {
    case unsafeReadingOrderHref(String)
    case missingReadingOrderFile(path: String)
    case unreadableXHTML(path: String)
    case missingBody(path: String)
    case invalidXHTML(path: String, reason: String)
    case renderedContentTooLarge

    var errorDescription: String? {
        switch self {
        case let .unsafeReadingOrderHref(href):
            "ReaderFlow rejected an unsafe EPUB reading order href: \(href)."
        case let .missingReadingOrderFile(path):
            "ReaderFlow could not find the EPUB content document at \(path)."
        case let .unreadableXHTML(path):
            "ReaderFlow could not read the EPUB content document at \(path)."
        case let .missingBody(path):
            "ReaderFlow could not find a body element in the EPUB content document at \(path)."
        case let .invalidXHTML(path, reason):
            "ReaderFlow could not parse the EPUB content document at \(path): \(reason)"
        case .renderedContentTooLarge:
            "This book expands into too much reader content to display safely."
        }
    }
}
