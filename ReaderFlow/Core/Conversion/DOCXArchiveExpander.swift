import Foundation
import ReadiumZIPFoundation

struct DOCXArchiveExpander {
    private let maximumEntryCount = 10000
    private let maximumExpandedBytes: Int64 = 200 * 1024 * 1024
    private let maximumSingleEntryBytes: Int64 = 50 * 1024 * 1024
    private let fileManager: FileManager

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    func expandArchive(at sourceURL: URL, to destinationURL: URL) async throws {
        let archive: Archive
        do {
            archive = try await Archive(url: sourceURL.absoluteURL, accessMode: .read)
        } catch {
            throw DocumentConversionError.invalidDOCX
        }

        let archiveEntries: [Entry]
        do {
            archiveEntries = try await archive.entries()
        } catch {
            throw DocumentConversionError.invalidDOCX
        }
        let entries = archiveEntries.map {
            DOCXArchiveEntry(path: $0.path, uncompressedSize: Int64(clamping: $0.uncompressedSize))
        }
        try validate(entries)

        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.createDirectory(at: destinationURL, withIntermediateDirectories: true)
        do {
            try await fileManager.unzipItem(
                at: sourceURL.absoluteURL,
                to: destinationURL.absoluteURL,
                skipCRC32: false,
                allowUncontainedSymlinks: false
            )
        } catch {
            throw DocumentConversionError.invalidDOCX
        }
    }

    func validate(_ entries: [DOCXArchiveEntry]) throws {
        guard entries.count <= maximumEntryCount else {
            throw DocumentConversionError.tooLarge
        }

        var expandedBytes: Int64 = 0
        var normalizedPaths: Set<String> = []
        for entry in entries {
            guard EPUBArchiveExpander.isSafeArchivePath(entry.path) else {
                throw DocumentConversionError.invalidDOCX
            }
            guard normalizedPaths.insert(entry.path.lowercased()).inserted else {
                throw DocumentConversionError.invalidDOCX
            }
            guard entry.uncompressedSize >= 0,
                  entry.uncompressedSize <= maximumSingleEntryBytes
            else {
                throw DocumentConversionError.tooLarge
            }
            let path = entry.path.lowercased()
            if path == "word/document.xml", entry.uncompressedSize > 16 * 1024 * 1024 {
                throw DocumentConversionError.tooLarge
            }
            if path.hasSuffix(".xml") || path.hasSuffix(".rels"),
               path != "word/document.xml",
               entry.uncompressedSize > 4 * 1024 * 1024
            {
                throw DocumentConversionError.tooLarge
            }
            let addition = expandedBytes.addingReportingOverflow(entry.uncompressedSize)
            guard !addition.overflow, addition.partialValue <= maximumExpandedBytes else {
                throw DocumentConversionError.tooLarge
            }
            expandedBytes = addition.partialValue
        }
    }
}

struct DOCXArchiveEntry: Equatable, Sendable {
    var path: String
    var uncompressedSize: Int64
}
