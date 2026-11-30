import SwiftData
import SwiftUI

struct LibraryView: View {
    @Environment(\.modelContext) var modelContext
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Query(sort: \BookEntity.titleSortKey) var books: [BookEntity]
    @Query(sort: \ExcerptEntity.createdAt, order: .reverse) var excerpts: [ExcerptEntity]
    @State var showingImporter = false
    @State var importError: String?
    @State var archiveError: String?
    @State var searchText = ""
    @State var sortMode: LibrarySortMode = .recent
    @State var pendingArchiveBook: BookEntity?
    @State var isImporting = false
    @State var navigationPath: [LibraryDestination] = []
    let importPipeline = LibraryImportPipeline()
    var incomingURL: URL? = nil
    var onClose: (() -> Void)? = nil

    var activeBooks: [BookEntity] {
        books.filter { !$0.isArchived }
    }

    var visibleBooks: [BookEntity] {
        LibraryBookListFilter.visibleBooks(
            from: activeBooks,
            searchText: searchText,
            sortMode: sortMode
        )
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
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
            .navigationTitle(onClose == nil ? "ReaderFlow" : "Imported Books")
            .searchable(text: $searchText, prompt: "Search books or authors")
            .toolbar {
                if let onClose {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", action: onClose)
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        navigationPath.append(.excerpts)
                    } label: {
                        Label("Excerpts", systemImage: "text.quote")
                    }

                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showingImporter = true
                    } label: {
                        Label("Import", systemImage: "plus")
                    }
                    .disabled(isImporting)

                    Menu {
                        Picker("Sort", selection: $sortMode) {
                            ForEach(LibrarySortMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }

                        Divider()

                        Button {
                            navigationPath.append(.archivedExcerpts)
                        } label: {
                            Label("Archived Excerpts", systemImage: "archivebox")
                        }

                        Button {
                            navigationPath.append(.settings)
                        } label: {
                            Label("Settings", systemImage: "gearshape")
                        }
                    } label: {
                        Label("More", systemImage: "ellipsis.circle")
                    }
                }
            }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: ImportDocumentType.allowedContentTypes,
                allowsMultipleSelection: false,
                onCompletion: handleImportResult
            )
            .navigationDestination(for: LibraryDestination.self) { destination in
                switch destination {
                case let .reader(bookID):
                    if let book = books.first(where: { $0.id == bookID }) {
                        ReaderView(book: book)
                    } else {
                        ContentUnavailableView("Book Unavailable", systemImage: "book.closed")
                    }
                case .excerpts:
                    AllExcerptsView()
                case .archivedExcerpts:
                    ArchivedExcerptsView()
                case .settings:
                    SettingsView()
                }
            }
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
                if onClose == nil { importDocument(from: url) }
            }
            .task(id: incomingURL) {
                if let incomingURL { importDocument(from: incomingURL) }
            }
            .overlay {
                if isImporting {
                    ImportProgressView()
                }
            }
        }
    }
}

enum LibraryDestination: Hashable {
    case reader(UUID)
    case excerpts
    case archivedExcerpts
    case settings
}
