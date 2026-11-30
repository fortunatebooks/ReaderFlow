import Foundation
import ReadiumZIPFoundation

struct EPUBArchiveExpander {
    private let fileManager: FileManager
    private let maximumEntryCount = 10000
    private let maximumSingleEntryBytes: Int64 = 64 * 1024 * 1024

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    func expandArchive(at sourceURL: URL, to destinationURL: URL) async throws -> ExpandedEPUBArchive {
        try await validateArchiveEntries(at: sourceURL)

        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.createDirectory(at: destinationURL, withIntermediateDirectories: true)

        try await fileManager.unzipItem(
            at: sourceURL.absoluteURL,
            to: destinationURL.absoluteURL,
            skipCRC32: false,
            allowUncontainedSymlinks: false
        )
        try removeIgnoredMetadata(from: destinationURL)

        return ExpandedEPUBArchive(rootURL: destinationURL)
    }

    func preflightArchive(at sourceURL: URL) async throws -> EPUBPreflightResult {
        let archive = try await Archive(url: sourceURL.absoluteURL, accessMode: .read)
        var expandedSizeBytes: Int64 = 0
        var xhtmlSizeBytes: Int64 = 0
        var xhtmlEntryCount = 0
        var imageCount = 0
        var estimatedDomNodeCount = 0
        var hasRightsManagementFile = false

        let entries = try await archive.entries()
        guard entries.count <= maximumEntryCount else {
            throw EPUBArchiveExpansionError.tooManyEntries
        }
        var normalizedPaths: Set<String> = []
        for entry in entries {
            guard let canonicalPath = Self.canonicalArchivePathKey(entry.path) else {
                throw EPUBArchiveExpansionError.unsafeEntryPath(entry.path)
            }
            guard normalizedPaths.insert(canonicalPath).inserted else {
                throw EPUBArchiveExpansionError.duplicateEntryPath(entry.path)
            }

            let path = entry.path.lowercased()
            if Self.isRightsManagementPath(path) {
                hasRightsManagementFile = true
            }
            let uncompressedSize = Int64(clamping: entry.uncompressedSize)
            guard uncompressedSize <= maximumSingleEntryBytes else {
                throw EPUBArchiveExpansionError.entryTooLarge(entry.path)
            }
            expandedSizeBytes = saturatingAdd(expandedSizeBytes, max(0, uncompressedSize))

            if path.hasSuffix(".xhtml") || path.hasSuffix(".html") || path.hasSuffix(".htm") {
                xhtmlSizeBytes = saturatingAdd(xhtmlSizeBytes, max(0, uncompressedSize))
                xhtmlEntryCount += 1
                // Short markup can create a node with only a handful of bytes; use a conservative
                // divisor so pathological, tag-dense books are rejected before building one DOM.
                estimatedDomNodeCount = estimatedDomNodeCount.saturatingAdd(max(1, Int(clamping: uncompressedSize / 16)))
            }

            if path.hasSuffix(".jpg") || path.hasSuffix(".jpeg") || path.hasSuffix(".png") ||
                path.hasSuffix(".gif") || path.hasSuffix(".webp") || path.hasSuffix(".svg")
            {
                imageCount += 1
            }
        }

        let compressedSize = (try? sourceURL.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        return EPUBPreflightResult(
            compressedSizeBytes: compressedSize,
            expandedSizeBytes: expandedSizeBytes,
            xhtmlSizeBytes: xhtmlSizeBytes,
            spineItemCount: xhtmlEntryCount,
            estimatedDomNodeCount: estimatedDomNodeCount,
            imageCount: imageCount,
            hasRightsManagementFile: hasRightsManagementFile
        )
    }

    func validateArchiveEntries(at sourceURL: URL) async throws {
        let archive = try await Archive(url: sourceURL.absoluteURL, accessMode: .read)
        let entries = try await archive.entries()
        guard entries.count <= maximumEntryCount else {
            throw EPUBArchiveExpansionError.tooManyEntries
        }
        var normalizedPaths: Set<String> = []
        for entry in entries {
            guard let canonicalPath = Self.canonicalArchivePathKey(entry.path) else {
                throw EPUBArchiveExpansionError.unsafeEntryPath(entry.path)
            }
            guard normalizedPaths.insert(canonicalPath).inserted else {
                throw EPUBArchiveExpansionError.duplicateEntryPath(entry.path)
            }
            guard Int64(clamping: entry.uncompressedSize) <= maximumSingleEntryBytes else {
                throw EPUBArchiveExpansionError.entryTooLarge(entry.path)
            }
        }
    }

    static func isSafeArchivePath(_ path: String) -> Bool {
        decodedArchivePathComponents(path) != nil
    }

    static func canonicalArchivePathKey(_ path: String) -> String? {
        guard let components = decodedArchivePathComponents(path) else {
            return nil
        }

        let locale = Locale(identifier: "en_US_POSIX")
        return components
            .map {
                $0.precomposedStringWithCanonicalMapping
                    .folding(options: [.caseInsensitive], locale: locale)
            }
            .joined(separator: "/")
    }

    static func isRightsManagementPath(_ path: String) -> Bool {
        let normalized = path
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return normalized == "meta-inf/rights.xml" ||
            normalized == "meta-inf/license.lcpl" ||
            normalized == "meta-inf/license.status"
    }

    private static func decodedArchivePathComponents(_ path: String) -> [String]? {
        guard !path.isEmpty,
              !path.hasPrefix("/"),
              !path.contains("\\"),
              !path.contains("\u{0}")
        else {
            return nil
        }

        var encodedComponents = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        if encodedComponents.last?.isEmpty == true {
            // A single trailing slash is the conventional spelling for an explicit ZIP directory.
            encodedComponents.removeLast()
        }
        guard !encodedComponents.isEmpty,
              !encodedComponents.contains(where: \.isEmpty)
        else {
            return nil
        }

        var decodedComponents: [String] = []
        decodedComponents.reserveCapacity(encodedComponents.count)
        for encodedComponent in encodedComponents {
            guard let component = encodedComponent.removingPercentEncoding,
                  !component.isEmpty,
                  component != ".",
                  component != "..",
                  !component.contains("/"),
                  !component.contains("\\"),
                  !component.contains("\u{0}")
            else {
                return nil
            }
            decodedComponents.append(component)
        }
        return decodedComponents
    }

    private func removeIgnoredMetadata(from rootURL: URL) throws {
        let macOSMetadata = rootURL.appending(path: "__MACOSX", directoryHint: .isDirectory)
        if fileManager.fileExists(atPath: macOSMetadata.path) {
            try fileManager.removeItem(at: macOSMetadata)
        }

        let enumerator = fileManager.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: []
        )
        while let url = enumerator?.nextObject() as? URL {
            if url.lastPathComponent == ".DS_Store" {
                try? fileManager.removeItem(at: url)
            }
        }
    }

    private func saturatingAdd(_ lhs: Int64, _ rhs: Int64) -> Int64 {
        let result = lhs.addingReportingOverflow(rhs)
        return result.overflow ? Int64.max : result.partialValue
    }
}

private extension Int {
    func saturatingAdd(_ rhs: Int) -> Int {
        let result = addingReportingOverflow(rhs)
        return result.overflow ? Int.max : result.partialValue
    }
}

struct ExpandedEPUBArchive: Hashable {
    var rootURL: URL

    var containerURL: URL {
        rootURL
            .appending(path: "META-INF", directoryHint: .isDirectory)
            .appending(path: "container.xml")
    }
}

enum EPUBArchiveExpansionError: LocalizedError, Equatable {
    case unsafeEntryPath(String)
    case duplicateEntryPath(String)
    case entryTooLarge(String)
    case tooManyEntries

    var errorDescription: String? {
        switch self {
        case let .unsafeEntryPath(path):
            "EPUB archive contains an unsafe path: \(path)"
        case let .duplicateEntryPath(path):
            "EPUB archive contains a duplicate path: \(path)"
        case let .entryTooLarge(path):
            "EPUB archive contains an oversized file: \(path)"
        case .tooManyEntries:
            "EPUB archive contains too many files."
        }
    }
}
