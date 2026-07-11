import Foundation
import UniformTypeIdentifiers

enum ImportDocumentType: String, CaseIterable, Sendable {
    case epub
    case docx
    case text = "txt"
    case markdown = "md"
    case html
    case htm

    static let allowedContentTypes: [UTType] = [
        .readerFlowEPUB,
        .readerFlowDOCX,
        .plainText,
        .readerFlowMarkdown,
        .html,
    ]

    init?(url: URL) {
        self.init(rawValue: url.pathExtension.lowercased())
    }

    var needsConversion: Bool {
        self != .epub
    }
}

extension UTType {
    static var readerFlowDOCX: UTType {
        UTType(filenameExtension: "docx") ?? .data
    }

    static var readerFlowMarkdown: UTType {
        UTType(filenameExtension: "md") ?? .plainText
    }
}

enum DocumentConversionError: LocalizedError, Equatable {
    case unsupportedFormat
    case emptyDocument
    case tooLarge
    case unreadableDocument
    case invalidDOCX
    case invalidEmbeddedMedia

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat:
            "ReaderFlow supports EPUB, DOCX, plain text, Markdown, and HTML files."
        case .emptyDocument:
            "This document does not contain readable text."
        case .tooLarge:
            "This document is too large to convert safely on this device."
        case .unreadableDocument:
            "ReaderFlow could not read this document."
        case .invalidDOCX:
            "This Word document is damaged or uses an unsupported format."
        case .invalidEmbeddedMedia:
            "This document contains damaged or unsafe embedded media."
        }
    }
}
