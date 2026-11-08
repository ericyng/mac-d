import SwiftUI

struct NoteListView: View {
    @ObservedObject var store: VaultStore
    @ObservedObject var settings: AppSettings
    @State private var searchText = ""
    @State private var pendingDelete: Note?

    private var filtered: [Note] {
        let base = store.displayedNotes
        if searchText.isEmpty { return base }
        return base.filter { $0.title.localizedCaseInsensitiveContains(searchText) }
    }

    private var newNoteFolder: String {
        store.selectedFolder ?? settings.newNoteFolder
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
                        VStack(alignment: .leading, spacing: settings.compactRows ? 0 : 2) {
                            Text(note.title)
                                .font(settings.compactRows ? .subheadline : .headline)
                                .lineLimit(1)
                            if settings.showFolderInList && !note.folder.isEmpty {
                                Text(note.folder)
                                    .font(settings.compactRows ? .caption2 : .caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .tag(note.id)
                        .contextMenu {
                            Button("Rename…") { /* placeholder */ }
                            Divider()
                            Button("Delete", role: .destructive) { requestDelete(note) }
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
                    store.createNote(inFolder: newNoteFolder)
                } label: {
                    Image(systemName: "plus")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                if let note = store.selectedNote {
                    Button(role: .destructive) { requestDelete(note) } label: {
                        Image(systemName: "trash")
                    }
                }
            }
        }
        .onChange(of: store.selectedNoteID) { _, id in
            guard let id, let note = store.note(with: id) else { return }
            store.loadContent(note)
        }
        .alert(
            "Delete “\(pendingDelete?.title ?? "")”?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            presenting: pendingDelete
        ) { note in
            Button("Cancel", role: .cancel) { pendingDelete = nil }
            Button("Delete", role: .destructive) {
                store.delete(note)
                pendingDelete = nil
            }
        } message: { _ in
            Text("This removes the file from your vault and cannot be undone.")
        }
    }

    private func requestDelete(_ note: Note) {
        if settings.confirmBeforeDelete {
            pendingDelete = note
        } else {
            store.delete(note)
        }
    }
}
