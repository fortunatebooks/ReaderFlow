import SwiftData
import SwiftUI
import UIKit

struct BookExcerptsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ExcerptEntity.createdAt, order: .reverse) private var excerpts: [ExcerptEntity]
    @State private var deletionError: String?
    let book: BookEntity
    let onSelectExcerpt: ((ExcerptEntity) -> Void)?

    init(book: BookEntity, onSelectExcerpt: ((ExcerptEntity) -> Void)? = nil) {
        self.book = book
        self.onSelectExcerpt = onSelectExcerpt
    }

    private var bookExcerpts: [ExcerptEntity] {
        excerpts
            .filter { $0.bookId == book.id }
            .sorted { $0.sortProgress < $1.sortProgress }
    }

    var body: some View {
        List {
            if bookExcerpts.isEmpty {
                ContentUnavailableView("No Excerpts", systemImage: "text.quote", description: Text("Saved passages from this book will appear here."))
            } else {
                Section {
                    ForEach(bookExcerpts) { excerpt in
                        excerptRow(excerpt)
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    UIPasteboard.general.string = ExcerptTextExporter().export(excerpt: excerpt)
                                } label: {
                                    Label("Copy", systemImage: "doc.on.doc")
                                }
                                .tint(.blue)
                            }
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
        }
        .navigationTitle("Excerpts")
        .alert("Excerpt Could Not Be Deleted", isPresented: deletionErrorPresentation) {
            Button("OK") { deletionError = nil }
        } message: {
            Text(deletionError ?? "")
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(
                    item: ExcerptTextExportFile.book(
                        bookTitle: book.title,
                        author: book.authorDisplay,
                        excerpts: bookExcerpts
                    ),
                    preview: SharePreview(ExcerptTextExporter().bookExportFilename(bookTitle: book.title))
                ) {
                    Label("Export", systemImage: "square.and.arrow.up")
                }
                .disabled(bookExcerpts.isEmpty)
            }
        }
    }

    private func deleteExcerpt(_ excerpt: ExcerptEntity) {
        modelContext.delete(excerpt)
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            deletionError = error.localizedDescription
        }
    }

    private var deletionErrorPresentation: Binding<Bool> {
        Binding(
            get: { deletionError != nil },
            set: {
                if !$0 {
                    deletionError = nil
                }
            }
        )
    }

    @ViewBuilder
    private func excerptRow(_ excerpt: ExcerptEntity) -> some View {
        if excerpt.sourceBookAvailable, let onSelectExcerpt {
            Button {
                onSelectExcerpt(excerpt)
                dismiss()
            } label: {
                ExcerptRow(excerpt: excerpt)
            }
            .buttonStyle(.plain)
        } else if excerpt.sourceBookAvailable {
            NavigationLink {
                ReaderView(book: book, initialPosition: excerpt.readerInitialPosition, initialHighlightId: excerpt.id)
            } label: {
                ExcerptRow(excerpt: excerpt)
            }
        } else {
            ExcerptRow(excerpt: excerpt)
        }
    }
}

struct ArchivedExcerptsView: View {
    @Query(sort: \ExcerptEntity.createdAt, order: .reverse) private var excerpts: [ExcerptEntity]

    private var archivedGroups: [(key: ExcerptBookGroupKey, excerpts: [ExcerptEntity])] {
        Dictionary(grouping: excerpts.filter { !$0.sourceBookAvailable }, by: ExcerptBookGroupKey.init)
            .map { ($0.key, $0.value.sorted { $0.sortProgress < $1.sortProgress }) }
            .sorted(by: sortBookGroups)
    }

    var body: some View {
        List {
            if archivedGroups.isEmpty {
                ContentUnavailableView("No Archived Excerpts", systemImage: "archivebox", description: Text("Excerpts from deleted local books remain available here."))
            } else {
                ForEach(archivedGroups, id: \.key) { group in
                    NavigationLink {
                        ArchivedBookExcerptsView(group: group.key)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(group.key.title)
                                .font(.headline)
                            Text("\(group.key.author) · \(group.excerpts.count) excerpt\(group.excerpts.count == 1 ? "" : "s")")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Archived Excerpts")
    }
}

struct AllExcerptsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \BookEntity.titleSortKey) private var books: [BookEntity]
    @Query(sort: \ExcerptEntity.createdAt, order: .reverse) private var excerpts: [ExcerptEntity]
    @State private var deletionError: String?

    private var excerptGroups: [(key: ExcerptBookGroupKey, excerpts: [ExcerptEntity])] {
        Dictionary(grouping: excerpts, by: ExcerptBookGroupKey.init)
            .map { ($0.key, $0.value.sorted { $0.sortProgress < $1.sortProgress }) }
            .sorted(by: sortBookGroups)
    }

    private var availableBooksById: [UUID: BookEntity] {
        Dictionary(uniqueKeysWithValues: books.filter { !$0.isArchived }.map { ($0.id, $0) })
    }

    var body: some View {
        List {
            if excerptGroups.isEmpty {
                ContentUnavailableView("No Excerpts", systemImage: "text.quote", description: Text("Saved passages from your books will appear here."))
            } else {
                ForEach(excerptGroups, id: \.key) { group in
                    Section {
                        ForEach(group.excerpts) { excerpt in
                            excerptRow(excerpt)
                                .swipeActions {
                                    Button(role: .destructive) {
                                        deleteExcerpt(excerpt)
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                        }
                    } header: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(group.key.title)
                            Text(group.key.author)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Saved Excerpts")
        .alert("Excerpt Could Not Be Deleted", isPresented: deletionErrorPresentation) {
            Button("OK") { deletionError = nil }
        } message: {
            Text(deletionError ?? "")
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(
                    item: ExcerptTextExportFile.library(excerpts: excerpts),
                    preview: SharePreview(ExcerptTextExporter().libraryExportFilename())
                ) {
                    Label("Export All", systemImage: "square.and.arrow.up")
                }
                .disabled(excerpts.isEmpty)
            }
        }
    }

    private func deleteExcerpt(_ excerpt: ExcerptEntity) {
        let isLastArchivedExcerpt = !excerpt.sourceBookAvailable &&
            excerpts.lazy.filter { $0.bookId == excerpt.bookId && !$0.sourceBookAvailable }.count == 1
        do {
            try ExcerptDeletionService.delete(
                excerpt,
                purgeArchivedBook: isLastArchivedExcerpt,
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

    @ViewBuilder
    private func excerptRow(_ excerpt: ExcerptEntity) -> some View {
        if excerpt.sourceBookAvailable, let book = availableBooksById[excerpt.bookId] {
            NavigationLink {
                ReaderView(book: book, initialPosition: excerpt.readerInitialPosition, initialHighlightId: excerpt.id)
            } label: {
                ExcerptRow(excerpt: excerpt)
            }
        } else {
            ExcerptRow(excerpt: excerpt)
        }
    }
}
