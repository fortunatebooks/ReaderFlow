import Foundation

struct ImportedDocument: Codable, Equatable, Sendable {
    var title: String
    var author: String
    var language: String
    var chapters: [ImportedDocumentChapter]
    var assets: [ImportedDocumentAsset] = []
}

struct ImportedDocumentAsset: Codable, Equatable, Sendable {
    var id: String
    var fileName: String
    var mediaType: String
    var data: Data
}

struct ImportedDocumentChapter: Codable, Equatable, Sendable {
    var title: String
    var blocks: [ImportedDocumentBlock]
}

enum ImportedDocumentBlock: Codable, Equatable, Sendable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case blockquote(String)
    case listItem(String)
    case image(assetID: String, altText: String?)
    case sceneBreak
}
