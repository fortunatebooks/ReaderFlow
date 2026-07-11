import Foundation

struct DocumentConversionService {
    private let maximumInputBytes: Int64 = 100 * 1024 * 1024
    private let maximumTextInputBytes: Int64 = 8 * 1024 * 1024

    func prepareEPUB(from sourceURL: URL, in outputDirectory: URL) async throws -> URL {
        guard let type = ImportDocumentType(url: sourceURL) else { throw DocumentConversionError.unsupportedFormat }
        guard type.needsConversion else { return sourceURL }
        let didAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }
        let size = try Int64(sourceURL.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
        guard size <= maximumInputBytes else { throw DocumentConversionError.tooLarge }
        if type != .docx, size > maximumTextInputBytes {
            throw DocumentConversionError.tooLarge
        }

        let fileManager = FileManager.default
        try fileManager.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let title = sourceURL.deletingPathExtension().lastPathComponent
        let document: ImportedDocument
        if type == .docx {
            let extracted = outputDirectory.appending(path: "docx", directoryHint: .isDirectory)
            try await DOCXArchiveExpander(fileManager: fileManager).expandArchive(at: sourceURL, to: extracted)
            document = try DOCXDocumentParser().parse(extractedRoot: extracted, fallbackTitle: title)
        } else {
            let text = try decodeTextDocument(at: sourceURL)
            document = try PlainDocumentParser().parse(text: text, type: type, fallbackTitle: title)
        }

        let outputURL = outputDirectory.appending(path: "\(safeFileName(title)).epub")
        try await GeneratedEPUBBuilder().build(
            document,
            at: outputURL,
            workingDirectory: outputDirectory.appending(path: "epub", directoryHint: .isDirectory)
        )
        return outputURL
    }

    private func safeFileName(_ name: String) -> String {
        let clean = name.replacingOccurrences(of: "[^A-Za-z0-9._ -]", with: "_", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? "Imported Document" : clean
    }

    private func decodeTextDocument(at url: URL) throws -> String {
        let data: Data
        do {
            data = try Data(contentsOf: url, options: [.mappedIfSafe])
        } catch {
            throw DocumentConversionError.unreadableDocument
        }
        if let text = String(data: data, encoding: .utf8) {
            return text
        }
        if data.starts(with: [0xFF, 0xFE]), let text = String(data: data, encoding: .utf16LittleEndian) {
            return text
        }
        if data.starts(with: [0xFE, 0xFF]), let text = String(data: data, encoding: .utf16BigEndian) {
            return text
        }
        let nullByteCount = data.reduce(into: 0) { count, byte in
            if byte == 0 {
                count += 1
            }
        }
        if nullByteCount >= max(1, data.count / 4) {
            for encoding in [String.Encoding.utf16LittleEndian, .utf16BigEndian] {
                if let text = String(data: data, encoding: encoding) {
                    return text
                }
            }
        }
        for encoding in [String.Encoding.windowsCP1252, .isoLatin1] {
            if let text = String(data: data, encoding: encoding) {
                return text
            }
        }
        throw DocumentConversionError.unreadableDocument
    }
}
