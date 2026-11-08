import SwiftUI

struct NoteListView: View {
    @ObservedObject var store: VaultStore
    @State private var searchText = ""

    private var filtered: [Note] {
        let base = store.displayedNotes
        if searchText.isEmpty { return base }
        return base.filter { $0.title.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        Group {
            if store.isLoading && store.notes.isEmpty {
                // Fallback while the first scan is in flight (ContentView
                // normally shows this state before the split view appears).
                ProgressView("Loading vault…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(selection: $store.selectedNoteID) {
                    ForEach(filtered) { note in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(note.title)
                                .font(.headline)
                                .lineLimit(1)
                            if !note.folder.isEmpty {
                                Text(note.folder)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .tag(note.id)
                        .contextMenu {
                            Button("Rename…") { /* placeholder */ }
                            Divider()
                            Button("Delete", role: .destructive) { store.delete(note) }
                        }
                    }
                }
                .overlay {
                    if filtered.isEmpty {
                        ContentUnavailableView("No Notes", systemImage: "doc.text", description: Text("Create a note with +"))
                    }
                }
            }
        }
        .searchable(text: $searchText, prompt: "Search notes")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    store.createNote(inFolder: store.selectedFolder ?? "")
                } label: {
                    Image(systemName: "plus")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                if let note = store.selectedNote {
                    Button(role: .destructive) { store.delete(note) } label: {
                        Image(systemName: "trash")
                    }
                }
            }
        }
        .onChange(of: store.selectedNoteID) { _, id in
            guard let id, let note = store.note(with: id) else { return }
            store.loadContent(note)
        }
    }
}
