import SwiftUI

extension LibraryView {
    var emptyState: some View {
        ContentUnavailableView {
            Label(onClose == nil ? "ReaderFlow" : "Imported Books", systemImage: "book")
        } description: {
            Text("Import an EPUB, Word document, text file, Markdown, or HTML to begin.")
        } actions: {
            Button {
                showingImporter = true
            } label: {
                Label("Import Book or Document", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
        }
    }

    var noMatchesState: some View {
        ContentUnavailableView {
            Label("No Matches", systemImage: "magnifyingglass")
        } description: {
            Text("No books match your search.")
        }
    }

    var bookList: some View {
        List {
            Section(sectionTitle) {
                ForEach(visibleBooks) { book in
                    bookRow(for: book)
                }
            }
        }
    }

    var bookGrid: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 210, maximum: 300), spacing: 20)],
                alignment: .leading,
                spacing: 20
            ) {
                ForEach(visibleBooks) { book in
                    gridBookLink(for: book)
                }
            }
            .padding(20)
        }
        .accessibilityLabel(sectionTitle)
    }

    func gridBookLink(for book: BookEntity) -> some View {
        let bookExcerpts = excerpts(for: book)
        return ZStack(alignment: .topTrailing) {
            NavigationLink(value: LibraryDestination.reader(book.id)) {
                BookGridCard(book: book, excerptCount: bookExcerpts.count)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("book-\(book.id.uuidString)")

            bookActionsMenu(for: book, excerpts: bookExcerpts)
                .padding(6)
        }
    }

    var sectionTitle: String {
        if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Search Results"
        }
        switch sortMode {
        case .recent:
            return "Recent Books"
        case .title, .author, .imported:
            return "All Books"
        }
    }

    func bookRow(for book: BookEntity) -> some View {
        let bookExcerpts = excerpts(for: book)
        return HStack(spacing: 8) {
            NavigationLink(value: LibraryDestination.reader(book.id)) {
                BookRow(book: book, excerptCount: bookExcerpts.count)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("book-\(book.id.uuidString)")

            bookActionsMenu(for: book, excerpts: bookExcerpts)
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                confirmArchive(book)
            } label: {
                Label("Delete Local Copy", systemImage: "trash")
            }
        }
    }

    func bookActionsMenu(for book: BookEntity, excerpts: [ExcerptEntity]) -> some View {
        Menu {
            ShareLink(
                item: ExcerptTextExportFile.book(
                    bookTitle: book.title,
                    author: book.authorDisplay,
                    excerpts: excerpts
                ),
                preview: SharePreview(ExcerptTextExporter().bookExportFilename(bookTitle: book.title))
            ) {
                Label("Export Excerpts", systemImage: "square.and.arrow.up")
            }
            .disabled(excerpts.isEmpty)

            Button(role: .destructive) {
                confirmArchive(book)
            } label: {
                Label("Delete Local Copy", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis")
                .frame(width: 44, height: 44)
                .background(.regularMaterial, in: Circle())
        }
        .accessibilityLabel("Book Actions")
    }
}
