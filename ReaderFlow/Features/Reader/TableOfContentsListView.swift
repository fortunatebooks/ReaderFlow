import SwiftUI

struct TableOfContentsListView: View {
    let entries: [TableOfContentsEntry]
    let onSelect: (TableOfContentsEntry) -> Void

    private var flattenedEntries: [FlattenedTableOfContentsEntry] {
        FlattenedTableOfContentsEntry.flatten(entries)
    }

    var body: some View {
        List(flattenedEntries) { item in
            Button {
                onSelect(item.entry)
            } label: {
                HStack(spacing: 10) {
                    Color.clear
                        .frame(width: CGFloat(item.level * 14), height: 1)
                    Text(item.entry.title)
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityLabel(item.entry.title)
            .accessibilityValue(item.level == 0 ? "Top level" : "Level \(item.level + 1)")
            .accessibilityHint("Moves to this section")
        }
        .navigationTitle("Contents")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct FlattenedTableOfContentsEntry: Identifiable {
    var id: String
    var entry: TableOfContentsEntry
    var level: Int

    static func flatten(_ entries: [TableOfContentsEntry]) -> [FlattenedTableOfContentsEntry] {
        flatten(entries, level: 0, path: "")
    }

    private static func flatten(
        _ entries: [TableOfContentsEntry],
        level: Int,
        path: String
    ) -> [FlattenedTableOfContentsEntry] {
        entries.enumerated().flatMap { index, entry in
            let entryPath = path.isEmpty ? "\(index)" : "\(path).\(index)"
            return [
                FlattenedTableOfContentsEntry(id: entryPath + entry.id, entry: entry, level: level),
            ] + flatten(entry.children, level: level + 1, path: entryPath)
        }
    }
}
