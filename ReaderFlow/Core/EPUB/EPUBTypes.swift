import Foundation
import UniformTypeIdentifiers

extension UTType {
    static var readerFlowEPUB: UTType {
        UTType("org.idpf.epub-container") ?? UTType(filenameExtension: "epub") ?? .data
    }
}
enum EPUBImportError: LocalizedError {
    case securityScopeUnavailable
    case copyFailed
    case unsupported
    case duplicateImport
    case tooLarge
    case fixedLayoutUnsupported
    case protectedPublication

    var errorDescription: String? {
        switch self {
        case .securityScopeUnavailable:
            "Storyshift could not access this file."
        case .copyFailed:
            "Storyshift could not copy this EPUB."
        case .unsupported:
            "This file is not a supported EPUB."
        case .duplicateImport:
            "This EPUB is already in your library."
        case .tooLarge:
            "This EPUB is too large for this version of Storyshift."
        case .fixedLayoutUnsupported:
            "Fixed-layout EPUBs are not supported in this version of Storyshift."
        case .protectedPublication:
            "Storyshift can import DRM-free EPUBs only."
        }
    }
}

enum EPUBParserError: LocalizedError {
    case missingContainer
    case unreadableContainer
    case unreadablePackage(path: String)
    case invalidXML(String)
    case missingRootfile
    case unsafeRootfilePath(String)
    case metadataTooLarge(String)

    var errorDescription: String? {
        switch self {
        case .missingContainer:
            "Storyshift could not find META-INF/container.xml."
        case .unreadableContainer:
            "Storyshift could not read META-INF/container.xml."
        case let .unreadablePackage(path):
            "Storyshift could not read the EPUB package document at \(path)."
        case let .invalidXML(detail):
            "Storyshift could not parse EPUB XML: \(detail)"
        case .missingRootfile:
            "Storyshift could not find an OPF rootfile in the EPUB container."
        case let .unsafeRootfilePath(path):
            "Storyshift rejected an unsafe OPF rootfile path: \(path)."
        case let .metadataTooLarge(path):
            "Storyshift rejected oversized EPUB metadata at \(path)."
        }
    }
}

struct EPUBContainerDocument: Hashable {
    var rootfilePath: String
}

struct EPUBPackageDocument: Hashable {
    var opfPath: String
    var packageRoot: String
    var metadata: EPUBPackageMetadata
    var manifest: [EPUBManifestItem]
    var spine: [EPUBSpineItem]

    var resourceResolver: EPUBResourceResolver {
        EPUBResourceResolver(packageRoot: packageRoot)
    }

    var readingOrder: [EPUBReadingOrderItem] {
        spine.enumerated().compactMap { index, spineItem in
            guard let manifestItem = manifestItem(id: spineItem.idref) else {
                return nil
            }

            return EPUBReadingOrderItem(
                spineIndex: index,
                id: manifestItem.id,
                href: manifestItem.href,
                mediaType: manifestItem.mediaType,
                linear: spineItem.linear
            )
        }
    }

    func manifestItem(id: String) -> EPUBManifestItem? {
        manifest.first { $0.id == id }
    }

    var hasFixedLayoutContent: Bool {
        metadata.isFixedLayout || spine.contains(where: \.hasFixedLayoutProperty)
    }
}

struct EPUBPackageMetadata: Hashable {
    var title: String?
    var creators: [String]
    var language: String?
    var identifier: String?
    var modified: String?
    var coverItemID: String?
    var renditionLayout: String?

    static let empty = EPUBPackageMetadata(
        title: nil,
        creators: [],
        language: nil,
        identifier: nil,
        modified: nil,
        coverItemID: nil,
        renditionLayout: nil
    )

    var isFixedLayout: Bool {
        guard let renditionLayout else {
            return false
        }
        let normalized = renditionLayout
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return normalized == "pre-paginated" || normalized == "fixed"
    }
}

struct EPUBManifestItem: Hashable, Identifiable {
    var id: String
    var href: String
    var mediaType: String
    var properties: [String]
}

struct EPUBSpineItem: Hashable {
    var idref: String
    var linear: Bool
    var properties: [String] = []

    var hasFixedLayoutProperty: Bool {
        properties.contains { property in
            let normalized = property.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return normalized == "rendition:layout-pre-paginated" ||
                normalized == "rendition:layout-fixed"
        }
    }
}

struct EPUBReadingOrderItem: Hashable {
    var spineIndex: Int
    var id: String
    var href: String
    var mediaType: String
    var linear: Bool
}
