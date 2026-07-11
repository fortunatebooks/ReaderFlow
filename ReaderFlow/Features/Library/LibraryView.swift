import SwiftData
import SwiftUI
import UIKit

struct LibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query(sort: \BookEntity.titleSortKey) private var books: [BookEntity]
    @Query(sort: \ExcerptEntity.createdAt, order: .reverse) private var excerpts: [ExcerptEntity]
    @State private var showingImporter = false
    @State private var importError: String?
    @State private var archiveError: String?
    @State private var searchText = ""
    @State private var sortMode: LibrarySortMode = .recent
    @State private var pendingArchiveBook: BookEntity?
    @State private var isImporting = false
    private let importPipeline = LibraryImportPipeline()

    private var activeBooks: [BookEntity] {
        books.filter { !$0.isArchived }
    }

    private var visibleBooks: [BookEntity] {
        LibraryBookListFilter.visibleBooks(
            from: activeBooks,
            searchText: searchText,
            sortMode: sortMode
        )
    }

    var body: some View {
        NavigationStack {
            Group {
                if activeBooks.isEmpty {
                    emptyState
                } else if visibleBooks.isEmpty {
                    noMatchesState
                } else if horizontalSizeClass == .regular {
                    bookGrid
                } else {
                    bookList
                }
            }
            .navigationTitle("ReaderFlow")
            .searchable(text: $searchText, prompt: "Search books or authors")
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    NavigationLink {
                        AllExcerptsView()
                    } label: {
                        Label("Excerpts", systemImage: "text.quote")
                    }

                    NavigationLink {
                        ArchivedExcerptsView()
                    } label: {
                        Label("Archived", systemImage: "archivebox")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        Picker("Sort", selection: $sortMode) {
                            ForEach(LibrarySortMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                    } label: {
                        Label(sortMode.displayName, systemImage: "arrow.up.arrow.down")
                    }

                    Button {
                        showingImporter = true
                    } label: {
                        Label("Import", systemImage: "plus")
                    }
                    .disabled(isImporting)

                    NavigationLink {
                        SettingsView()
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
            }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: ImportDocumentType.allowedContentTypes,
                allowsMultipleSelection: false,
                onCompletion: handleImportResult
            )
            .alert("Import Failed", isPresented: importErrorBinding) {
                Button("OK") {
                    importError = nil
                }
            } message: {
                Text(importError ?? "")
            }
            .alert("Delete Local Copy Failed", isPresented: archiveErrorBinding) {
                Button("OK") {
                    archiveError = nil
                }
            } message: {
                Text(archiveError ?? "")
            }
            .alert("Delete Local Copy?", isPresented: archiveConfirmationBinding) {
                Button("Delete Local Copy", role: .destructive) {
                    archivePendingBook()
                }
                Button("Cancel", role: .cancel) {
                    pendingArchiveBook = nil
                }
            } message: {
                Text(archiveConfirmationMessage)
            }
            .onOpenURL { url in
                importDocument(from: url)
            }
            .overlay {
                if isImporting {
                    ImportProgressView()
                }
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("ReaderFlow", systemImage: "book")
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

    private var noMatchesState: some View {
        ContentUnavailableView {
            Label("No Matches", systemImage: "magnifyingglass")
        } description: {
            Text("No books match your search.")
        }
    }

    private var bookList: some View {
        List {
            Section(sectionTitle) {
                ForEach(visibleBooks) { book in
                    bookRow(for: book)
                }
            }
        }
    }

    private var bookGrid: some View {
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

    private func gridBookLink(for book: BookEntity) -> some View {
        let bookExcerpts = excerpts(for: book)
        return NavigationLink {
            ReaderView(book: book)
        } label: {
            BookGridCard(book: book, excerptCount: bookExcerpts.count)
        }
        .buttonStyle(.plain)
        .contextMenu {
            ShareLink(
                item: ExcerptTextExportFile.book(
                    bookTitle: book.title,
                    author: book.authorDisplay,
                    excerpts: bookExcerpts
                ),
                preview: SharePreview(ExcerptTextExporter().bookExportFilename(bookTitle: book.title))
            ) {
                Label("Export Excerpts", systemImage: "square.and.arrow.up")
            }
            .disabled(bookExcerpts.isEmpty)

            Button(role: .destructive) {
                confirmArchive(book)
            } label: {
                Label("Delete Local Copy", systemImage: "trash")
            }
        }
    }

    private var sectionTitle: String {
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

    private func bookRow(for book: BookEntity) -> some View {
        let bookExcerpts = excerpts(for: book)
        return NavigationLink {
            ReaderView(book: book)
        } label: {
            BookRow(book: book, excerptCount: bookExcerpts.count)
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                confirmArchive(book)
            } label: {
                Label("Delete Local Copy", systemImage: "trash")
            }
        }
        .contextMenu {
            ShareLink(
                item: ExcerptTextExportFile.book(
                    bookTitle: book.title,
                    author: book.authorDisplay,
                    excerpts: bookExcerpts
                ),
                preview: SharePreview(ExcerptTextExporter().bookExportFilename(bookTitle: book.title))
            ) {
                Label("Export Excerpts", systemImage: "square.and.arrow.up")
            }
            .disabled(bookExcerpts.isEmpty)

            Button(role: .destructive) {
                confirmArchive(book)
            } label: {
                Label("Delete Local Copy", systemImage: "trash")
            }
        }
    }

    private var archiveConfirmationBinding: Binding<Bool> {
        Binding {
            pendingArchiveBook != nil
        } set: { isPresented in
            if !isPresented {
                pendingArchiveBook = nil
            }
        }
    }

    private var archiveConfirmationMessage: String {
        guard let pendingArchiveBook else {
            return "The EPUB file and extracted reader files will be removed from this device. Saved excerpts will remain available under Archived."
        }
        return "The EPUB file and extracted reader files for \"\(pendingArchiveBook.title)\" will be removed from this device. Saved excerpts will remain available under Archived."
    }

    private func confirmArchive(_ book: BookEntity) {
        pendingArchiveBook = book
    }

    private func archivePendingBook() {
        guard let pendingArchiveBook else { return }
        archive(pendingArchiveBook)
        self.pendingArchiveBook = nil
    }

    private func excerpts(for book: BookEntity) -> [ExcerptEntity] {
        excerpts
            .filter { $0.bookId == book.id }
            .sorted { $0.sortProgress < $1.sortProgress }
    }

    private var importErrorBinding: Binding<Bool> {
        Binding {
            importError != nil
        } set: { isPresented in
            if !isPresented {
                importError = nil
            }
        }
    }

    private var archiveErrorBinding: Binding<Bool> {
        Binding {
            archiveError != nil
        } set: { isPresented in
            if !isPresented {
                archiveError = nil
            }
        }
    }

    private func handleImportResult(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            importDocument(from: url)
        } catch {
            importError = error.localizedDescription
        }
    }

    private func importDocument(from url: URL) {
        guard !isImporting else { return }
        isImporting = true
        let knownFingerprints = Set(books.map(\.contentFingerprint))
        Task {
            defer { isImporting = false }
            do {
                let draft = try await importPipeline.buildDraft(from: url, knownFingerprints: knownFingerprints)
                try saveImportedBook(draft)
            } catch {
                importError = error.localizedDescription
            }
        }
    }

    private func saveImportedBook(_ draft: ImportedEPUBDraft) throws {
        let book = importPipeline.makeBook(from: draft)

        do {
            modelContext.insert(book)
            try modelContext.save()
        } catch {
            if let store = try? AppFileStore() {
                try? store.removeBookFiles(bookId: draft.id)
            }
            throw error
        }
    }

    private func archive(_ book: BookEntity) {
        let relatedExcerpts = excerpts.filter { $0.bookId == book.id }
        do {
            let store = try AppFileStore()
            try LibraryArchiveService(modelContext: modelContext, fileStore: store)
                .archive(book, excerpts: relatedExcerpts)
        } catch {
            archiveError = error.localizedDescription
        }
    }
}

private struct ImportProgressView: View {
    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text("Preparing your book…")
                .font(.callout.weight(.medium))
            Text("Large Word documents may take a moment.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(22)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 12, y: 5)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Preparing your book")
    }
}
