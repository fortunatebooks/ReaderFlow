import CryptoKit
import Foundation

struct EPUBImportService {
    private let fileStore: AppFileStore
    private let archiveExpander: EPUBArchiveExpander
    private let packageParser: EPUBPackageParser
    private let tableOfContentsParser: EPUBTableOfContentsParser
    private let preflightLimits: EPUBPreflightLimits

    init(
        fileStore: AppFileStore,
        archiveExpander: EPUBArchiveExpander = EPUBArchiveExpander(),
        packageParser: EPUBPackageParser = EPUBPackageParser(),
        tableOfContentsParser: EPUBTableOfContentsParser = EPUBTableOfContentsParser(),
        preflightLimits: EPUBPreflightLimits = EPUBPreflightLimits()
    ) {
        self.fileStore = fileStore
        self.archiveExpander = archiveExpander
        self.packageParser = packageParser
        self.tableOfContentsParser = tableOfContentsParser
        self.preflightLimits = preflightLimits
    }

    func importEPUB(
        from sourceURL: URL,
        knownFingerprints: Set<String>,
        archivedBookIDsByFingerprint: [String: UUID] = [:],
        originalFileName: String? = nil
    ) async throws -> ImportedEPUBDraft {
        let didStartAccessing = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        let importId = UUID()
        do {
            let sourceSize = try fileSize(at: sourceURL)
            guard sourceSize <= preflightLimits.maximumCompressedSizeBytes else {
                throw EPUBImportError.tooLarge
            }

            let copiedURL = try fileStore.copyEPUBToStaging(from: sourceURL, importId: importId)
            let fingerprint = try sha256HexDigest(for: copiedURL)

            let destination = try EPUBImportLibrarySnapshot(
                activeFingerprints: knownFingerprints,
                archivedBookIDsByFingerprint: archivedBookIDsByFingerprint
            ).destination(for: fingerprint)

            let preflight = try await archiveExpander.preflightArchive(at: copiedURL)
            guard preflightLimits.allows(preflight) else {
                throw EPUBImportError.tooLarge
            }
            guard !preflight.hasRightsManagementFile else {
                throw EPUBImportError.protectedPublication
            }

            let expandedURL = try fileStore.stagedExpandedDirectory(for: importId)
            let expandedArchive = try await archiveExpander.expandArchive(at: copiedURL, to: expandedURL)
            guard !EPUBUnsupportedPublicationDetector.hasProtectedResources(in: expandedArchive.rootURL) else {
                throw EPUBImportError.protectedPublication
            }
            let package = try packageParser.parseExpandedEPUB(at: expandedArchive.rootURL)
            guard !package.hasFixedLayoutContent,
                  !EPUBUnsupportedPublicationDetector.hasAppleFixedLayoutDisplayOptions(in: expandedArchive.rootURL)
            else {
                throw EPUBImportError.fixedLayoutUnsupported
            }
            guard package.readingOrder.count <= preflightLimits.maximumSpineItemCount else {
                throw EPUBImportError.tooLarge
            }
            guard hasReadableSpineResource(in: package, expandedRootURL: expandedArchive.rootURL) else {
                throw EPUBImportReadabilityError.missingReadableContent
            }
            let tableOfContents = (try? tableOfContentsParser.parseTableOfContents(
                expandedRootURL: expandedArchive.rootURL,
                package: package
            )) ?? []

            // A previous archive attempt may have persisted the archived state but
            // failed while deleting its directory. The replacement is fully
            // validated before we remove that stale copy.
            if destination.restoresArchivedBook {
                try fileStore.removeBookFiles(bookId: destination.bookID)
            }
            _ = try fileStore.promoteStagedBook(importId: importId, bookId: destination.bookID)

            return ImportedEPUBDraft(
                id: destination.bookID,
                restoresArchivedBook: destination.restoresArchivedBook,
                title: package.metadata.title ?? sourceURL.deletingPathExtension().lastPathComponent,
                authorDisplay: package.metadata.creators.first ?? "Unknown Author",
                authors: package.metadata.creators.map { AuthorPayload(name: $0) },
                languageCode: package.metadata.language,
                coverFileName: coverFileName(in: package),
                originalFileName: originalFileName ?? sourceURL.lastPathComponent,
                epubFileName: "source.epub",
                expandedDirectoryName: "expanded",
                fileSizeBytes: sourceSize,
                preflight: preflight,
                package: package,
                tableOfContents: tableOfContents,
                contentFingerprint: fingerprint
            )
        } catch {
            try? fileStore.removeStagedImport(importId: importId)
            throw error
        }
    }

    private func fileSize(at url: URL) throws -> Int64 {
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        return Int64(values.fileSize ?? 0)
    }

    private func hasReadableSpineResource(
        in package: EPUBPackageDocument,
        expandedRootURL: URL
    ) -> Bool {
        for item in package.readingOrder where item.linear && isHTML(item.mediaType) {
            guard let normalizedPath = package.resourceResolver.normalizedResourcePath(item.href),
                  let resourceURL = EPUBResourceResolver.fileURL(
                      forNormalizedResourcePath: normalizedPath,
                      rootURL: expandedRootURL
                  ),
                  let values = try? resourceURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true,
                  let fileSize = values.fileSize,
                  fileSize > 0
            else {
                continue
            }
            return true
        }
        return false
    }

    private func sha256HexDigest(for url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer {
            try? handle.close()
        }

        var hasher = SHA256()
        while true {
            let data = try handle.read(upToCount: 1024 * 1024) ?? Data()
            if data.isEmpty {
                break
            }
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func coverFileName(in package: EPUBPackageDocument) -> String? {
        guard let coverItem = coverManifestItem(in: package) else {
            return nil
        }
        return package.resourceResolver.normalizedResourcePath(coverItem.href)
    }

    private func coverManifestItem(in package: EPUBPackageDocument) -> EPUBManifestItem? {
        if let coverItemID = package.metadata.coverItemID,
           let coverItem = package.manifestItem(id: coverItemID),
           isImage(coverItem.mediaType)
        {
            return coverItem
        }

        if let coverItem = package.manifest.first(where: { $0.properties.contains("cover-image") && isImage($0.mediaType) }) {
            return coverItem
        }

        return package.manifest.first { item in
            isImage(item.mediaType) && item.id.localizedCaseInsensitiveContains("cover")
        }
    }

    private func isImage(_ mediaType: String) -> Bool {
        let lowercased = mediaType.lowercased()
        return lowercased.hasPrefix("image/") && lowercased != "image/svg+xml"
    }

    private func isHTML(_ mediaType: String) -> Bool {
        let lowercased = mediaType.lowercased()
        return lowercased == "application/xhtml+xml" || lowercased == "text/html"
    }
}

struct EPUBImportLibrarySnapshot: Sendable {
    var activeFingerprints: Set<String>
    var archivedBookIDsByFingerprint: [String: UUID]

    func destination(for fingerprint: String) throws -> EPUBImportDestination {
        guard !activeFingerprints.contains(fingerprint) else {
            throw EPUBImportError.duplicateImport
        }
        if let archivedBookID = archivedBookIDsByFingerprint[fingerprint] {
            return EPUBImportDestination(bookID: archivedBookID, restoresArchivedBook: true)
        }
        return EPUBImportDestination(bookID: UUID(), restoresArchivedBook: false)
    }
}

struct EPUBImportDestination: Equatable, Sendable {
    var bookID: UUID
    var restoresArchivedBook: Bool
}

enum EPUBImportReadabilityError: LocalizedError {
    case missingReadableContent

    var errorDescription: String? {
        "ReaderFlow could not find a readable chapter in this EPUB."
    }
}

/// The draft is assembled off the main actor and transferred once into SwiftData.
/// Its members are value snapshots or immutable parser results during that transfer.
struct ImportedEPUBDraft: @unchecked Sendable {
    var id: UUID
    var restoresArchivedBook: Bool
    var title: String
    var authorDisplay: String
    var authors: [AuthorPayload]
    var languageCode: String?
    var coverFileName: String?
    var originalFileName: String
    var epubFileName: String
    var expandedDirectoryName: String
    var fileSizeBytes: Int64
    var preflight: EPUBPreflightResult
    var package: EPUBPackageDocument
    var tableOfContents: [TableOfContentsEntry]
    var contentFingerprint: String

    func encodedAuthors() -> Data {
        (try? JSONEncoder().encode(authors)) ?? Data()
    }

    func encodedTableOfContents() -> Data {
        let entries = tableOfContents.isEmpty
            ? package.readingOrder.compactMap { item in
                package.resourceResolver.normalizedResourcePath(item.href).map {
                    TableOfContentsEntry(title: item.href, href: $0, children: [])
                }
            }
            : tableOfContents
        return (try? JSONEncoder().encode(TableOfContentsPayload(entries: entries))) ?? Data()
    }
}
