import ImageIO
import SwiftUI
import UIKit

struct BookRow: View {
    let book: BookEntity
    let excerptCount: Int

    var body: some View {
        HStack(spacing: 12) {
            BookCoverThumbnail(book: book)
            BookSummary(book: book, excerptCount: excerptCount, compactProgress: true)
        }
        .padding(.vertical, 4)
    }
}

struct BookGridCard: View {
    let book: BookEntity
    let excerptCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            BookCoverThumbnail(book: book, width: 124, height: 176)
                .frame(maxWidth: .infinity)
            BookSummary(book: book, excerptCount: excerptCount, compactProgress: false)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 296, alignment: .topLeading)
        .background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(.primary.opacity(0.06), lineWidth: 0.5)
        }
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens this book")
    }
}

private struct BookSummary: View {
    let book: BookEntity
    let excerptCount: Int
    let compactProgress: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(book.title)
                .font(.headline)
                .lineLimit(2)
            Text(book.authorDisplay)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            ProgressView(value: book.readingProgress)
                .frame(maxWidth: compactProgress ? 180 : nil)
                .padding(.top, compactProgress ? 0 : 4)
            Text(detailText)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var detailText: String {
        let percent = Int(min(1, max(0, book.readingProgress)) * 100)
        guard excerptCount > 0 else { return "\(percent)% read" }
        return "\(percent)% read · \(excerptCount) excerpt\(excerptCount == 1 ? "" : "s")"
    }
}

struct BookCoverThumbnail: View {
    let book: BookEntity
    var width: CGFloat = 48
    var height: CGFloat = 68

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(.tint.opacity(0.18))

            if let coverImage {
                Image(uiImage: coverImage)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "book.closed")
                    .foregroundStyle(.tint)
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private var coverImage: UIImage? {
        guard let coverURL else { return nil }
        return BookCoverImageCache.shared.image(at: coverURL, maximumPixelSize: Int(max(width, height) * 3))
    }

    private var coverURL: URL? {
        guard let coverFileName = book.coverFileName,
              let store = try? AppFileStore()
        else {
            return nil
        }

        let rootURL = store.booksURL
            .appending(path: book.id.uuidString, directoryHint: .isDirectory)
            .appending(path: book.expandedDirectoryName ?? "expanded", directoryHint: .isDirectory)
        guard let candidate = EPUBResourceResolver.fileURL(
            forNormalizedResourcePath: coverFileName,
            rootURL: rootURL
        ), FileManager.default.fileExists(atPath: candidate.path)
        else {
            return nil
        }
        return candidate
    }
}

private final class BookCoverImageCache: @unchecked Sendable {
    static let shared = BookCoverImageCache()
    private let cache = NSCache<NSString, UIImage>()

    func image(at url: URL, maximumPixelSize: Int) -> UIImage? {
        let key = "\(url.standardizedFileURL.path)|\(maximumPixelSize)" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard let fileSize = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              fileSize <= 32 * 1024 * 1024,
              let source = CGImageSourceCreateWithURL(url as CFURL, [
                  kCGImageSourceShouldCache: false,
              ] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: max(64, maximumPixelSize),
                  kCGImageSourceShouldCacheImmediately: true,
              ] as CFDictionary)
        else { return nil }
        let result = UIImage(cgImage: image)
        cache.setObject(result, forKey: key)
        return result
    }
}
