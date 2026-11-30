import SwiftData
import SwiftUI
import UIKit

struct ExcerptBookGroupKey: Hashable {
    var bookId: UUID
    var title: String
    var author: String

    init(_ excerpt: ExcerptEntity) {
        bookId = excerpt.bookId
        title = excerpt.bookTitleSnapshot
        author = excerpt.authorDisplaySnapshot
    }
}

func sortBookGroups(
    _ lhs: (key: ExcerptBookGroupKey, excerpts: [ExcerptEntity]),
    _ rhs: (key: ExcerptBookGroupKey, excerpts: [ExcerptEntity])
) -> Bool {
    let titleComparison = lhs.key.title.localizedStandardCompare(rhs.key.title)
    if titleComparison != .orderedSame {
        return titleComparison == .orderedAscending
    }
    let authorComparison = lhs.key.author.localizedStandardCompare(rhs.key.author)
    if authorComparison != .orderedSame {
        return authorComparison == .orderedAscending
    }
    return lhs.key.bookId.uuidString < rhs.key.bookId.uuidString
}

struct ArchivedBookExcerptsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ExcerptEntity.sortProgress) private var storedExcerpts: [ExcerptEntity]
    @State private var deletionError: String?
    let group: ExcerptBookGroupKey

    init(group: ExcerptBookGroupKey) {
        self.group = group
    }

    private var excerpts: [ExcerptEntity] {
        storedExcerpts.filter { $0.bookId == group.bookId && !$0.sourceBookAvailable }
    }

    var body: some View {
        List {
            if excerpts.isEmpty {
                ContentUnavailableView(
                    "No Excerpts",
                    systemImage: "text.quote",
                    description: Text("No saved passages remain for this book.")
                )
            } else {
                ForEach(excerpts) { excerpt in
                    ExcerptRow(excerpt: excerpt)
                        .swipeActions {
                            Button(role: .destructive) {
                                deleteExcerpt(excerpt)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                }
            }
        }
        .navigationTitle(group.title)
        .alert("Excerpt Could Not Be Deleted", isPresented: deletionErrorPresentation) {
            Button("OK") { deletionError = nil }
        } message: {
            Text(deletionError ?? "")
        }
        .toolbar {
            ShareLink(
                item: ExcerptTextExportFile.book(
                    bookTitle: group.title,
                    author: group.author,
                    excerpts: excerpts
                ),
                preview: SharePreview(ExcerptTextExporter().bookExportFilename(bookTitle: group.title))
            ) {
                Label("Export", systemImage: "square.and.arrow.up")
            }
            .disabled(excerpts.isEmpty)
        }
    }

    private func deleteExcerpt(_ excerpt: ExcerptEntity) {
        do {
            try ExcerptDeletionService.delete(
                excerpt,
                purgeArchivedBook: excerpts.count == 1,
                from: modelContext
            )
        } catch {
            deletionError = error.localizedDescription
        }
    }

    private var deletionErrorPresentation: Binding<Bool> {
        Binding(
            get: { deletionError != nil },
            set: { if !$0 { deletionError = nil } }
        )
    }
}

@MainActor
enum ExcerptDeletionService {
    static func delete(
        _ excerpt: ExcerptEntity,
        purgeArchivedBook: Bool,
        from modelContext: ModelContext
    ) throws {
        let bookID = excerpt.bookId
        modelContext.delete(excerpt)

        if purgeArchivedBook {
            var descriptor = FetchDescriptor<BookEntity>(
                predicate: #Predicate { book in
                    book.id == bookID && book.isArchived
                }
            )
            descriptor.fetchLimit = 1
            if let archivedBook = try modelContext.fetch(descriptor).first {
                modelContext.delete(archivedBook)
            }
        }

        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            throw error
        }
    }
}

struct ExcerptRow: View {
    let excerpt: ExcerptEntity

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(excerpt.selectedText)
                .font(.body)
                .lineLimit(5)
            HStack(spacing: 8) {
                Text(excerpt.chapterTitle ?? "Unknown chapter")
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text("\(Int(excerpt.sortProgress * 100))%")
                Text("·")
                Text(excerpt.createdAt, style: .date)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button {
                UIPasteboard.general.string = ExcerptTextExporter().export(excerpt: excerpt)
            } label: {
                Label("Copy Excerpt", systemImage: "doc.on.doc")
            }
            ShareLink(
                item: ExcerptTextExportFile.singleExcerpt(excerpt),
                preview: SharePreview(ExcerptTextExporter().singleExcerptExportFilename(bookTitle: excerpt.bookTitleSnapshot))
            ) {
                Label("Share Excerpt", systemImage: "square.and.arrow.up")
            }
        }
        .accessibilityHint(excerpt.sourceBookAvailable ? "Opens this passage in the book" : "Saved from a deleted local book")
    }
}
