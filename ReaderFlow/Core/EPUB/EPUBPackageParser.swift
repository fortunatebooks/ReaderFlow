import Foundation

struct EPUBPackageParser {
    private let maximumContainerBytes = 1024 * 1024
    private let maximumPackageBytes = 8 * 1024 * 1024

    func parseExpandedEPUB(at directoryURL: URL) throws -> EPUBPackageDocument {
        let containerURL = directoryURL
            .appendingPathComponent("META-INF")
            .appendingPathComponent("container.xml")

        guard FileManager.default.fileExists(atPath: containerURL.path) else {
            throw EPUBParserError.missingContainer
        }
        guard let containerSize = try? containerURL.resourceValues(forKeys: [.fileSizeKey]).fileSize else {
            throw EPUBParserError.unreadableContainer
        }
        guard containerSize <= maximumContainerBytes else {
            throw EPUBParserError.metadataTooLarge("META-INF/container.xml")
        }

        let containerData: Data
        do {
            containerData = try Data(contentsOf: containerURL)
        } catch {
            throw EPUBParserError.unreadableContainer
        }

        let container = try parseContainerXML(containerData)
        guard let packageURL = EPUBPath.url(forRelativePath: container.rootfilePath, relativeTo: directoryURL) else {
            throw EPUBParserError.unsafeRootfilePath(container.rootfilePath)
        }
        guard let packageSize = try? packageURL.resourceValues(forKeys: [.fileSizeKey]).fileSize else {
            throw EPUBParserError.unreadablePackage(path: container.rootfilePath)
        }
        guard packageSize <= maximumPackageBytes else {
            throw EPUBParserError.metadataTooLarge(container.rootfilePath)
        }

        let packageData: Data
        do {
            packageData = try Data(contentsOf: packageURL)
        } catch {
            throw EPUBParserError.unreadablePackage(path: container.rootfilePath)
        }

        return try parsePackageXML(packageData, packagePath: container.rootfilePath)
    }

    func parseContainerXML(_ data: Data) throws -> EPUBContainerDocument {
        let delegate = EPUBContainerXMLParserDelegate()
        try parseXML(data, delegate: delegate)

        guard let rootfilePath = delegate.rootfilePath else {
            throw EPUBParserError.missingRootfile
        }

        guard let normalizedPath = EPUBPath.normalizedRelativePath(rootfilePath) else {
            throw EPUBParserError.unsafeRootfilePath(rootfilePath)
        }

        return EPUBContainerDocument(rootfilePath: normalizedPath)
    }

    func parsePackageXML(_ data: Data, packagePath: String) throws -> EPUBPackageDocument {
        let delegate = EPUBPackageXMLParserDelegate()
        try parseXML(data, delegate: delegate)

        let normalizedPath = EPUBPath.normalizedRelativePath(packagePath) ?? packagePath
        return EPUBPackageDocument(
            opfPath: normalizedPath,
            packageRoot: EPUBPath.parentDirectory(of: normalizedPath),
            metadata: delegate.metadata,
            manifest: delegate.manifest,
            spine: delegate.spine
        )
    }

    private func parseXML(_ data: Data, delegate: XMLParserDelegate) throws {
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        parser.shouldProcessNamespaces = true

        guard parser.parse() else {
            let message = parser.parserError?.localizedDescription ?? "Unknown parser error"
            throw EPUBParserError.invalidXML(message)
        }
    }
}

enum EPUBPath {
    static func normalizedRelativePath(_ path: String) -> String? {
        let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPath.isEmpty,
              !trimmedPath.hasPrefix("/"),
              !trimmedPath.contains("\\"),
              !trimmedPath.contains("\u{0}"),
              URLComponents(string: trimmedPath)?.scheme == nil
        else {
            return nil
        }

        let decodedPath = trimmedPath.removingPercentEncoding ?? trimmedPath
        var parts: [String] = []
        for part in decodedPath.split(separator: "/", omittingEmptySubsequences: false).map(String.init) {
            switch part {
            case "", ".":
                continue
            case "..":
                return nil
            default:
                parts.append(part)
            }
        }

        guard !parts.isEmpty else {
            return nil
        }
        return parts.joined(separator: "/")
    }

    static func parentDirectory(of path: String) -> String {
        var parts = path.split(separator: "/").map(String.init)
        guard parts.count > 1 else {
            return ""
        }

        parts.removeLast()
        return parts.joined(separator: "/")
    }

    static func url(forRelativePath path: String, relativeTo rootURL: URL) -> URL? {
        guard let normalizedPath = normalizedRelativePath(path) else {
            return nil
        }

        return normalizedPath
            .split(separator: "/")
            .reduce(rootURL) { url, part in
                url.appendingPathComponent(String(part))
            }
    }
}

