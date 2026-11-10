import SwiftUI

struct NoteListView: View {
    private enum SortMode: String, CaseIterable, Identifiable {
        case name = "Name"
        case modified = "Modified"
        case recent = "Recent"
        var id: String { rawValue }
    }

    @ObservedObject var store: VaultStore
    @ObservedObject var settings: AppSettings
    @State private var searchText = ""
    @State private var pendingDelete: Note?
    @State private var pendingRename: Note?
    @State private var renameText = ""
    @State private var sortMode: SortMode = .name
    @State private var recentIDs: [URL] = []

    private var filtered: [Note] {
        let base = sorted(store.displayedNotes)
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return base }
        return base.filter { note in
            note.title.localizedCaseInsensitiveContains(query)
                || (note.isLoaded && note.body.localizedCaseInsensitiveContains(query))
        }
    }

    private func sorted(_ notes: [Note]) -> [Note] {
        switch sortMode {
        case .name:
            return notes.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .modified:
            return notes.sorted { ($0.modifiedAt ?? .distantPast) > ($1.modifiedAt ?? .distantPast) }
        case .recent:
            let rank = Dictionary(uniqueKeysWithValues: recentIDs.enumerated().map { ($1, $0) })
            return notes.sorted { a, b in
                let ra = rank[a.url] ?? Int.max
                let rb = rank[b.url] ?? Int.max
                if ra != rb { return ra < rb }
                return (a.modifiedAt ?? .distantPast) > (b.modifiedAt ?? .distantPast)
            }
        }
    }

    private var newNoteFolder: String {
        store.selectedFolder ?? settings.effectiveNewNoteFolder(for: store.vaultURL)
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
                        HStack(spacing: 6) {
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
                            Spacer(minLength: 0)
                            if note.iCloudState == .notDownloaded {
                                Image(systemName: "icloud.and.arrow.down")
                                    .foregroundStyle(.secondary)
                                    .help("Not downloaded from iCloud")
                            } else if note.iCloudState == .downloading {
                                Image(systemName: "icloud.and.arrow.down")
                                    .foregroundStyle(.blue)
                                    .help("Downloading from iCloud")
                            }
                        }
                        .tag(note.id)
                        .contextMenu {
                            Button("Rename…") {
                                renameText = note.title
                                pendingRename = note
                            }
                            if note.iCloudState == .notDownloaded || note.iCloudState == .downloading {
                                Button("Download from iCloud") {
                                    store.downloadFromICloud(note)
                                }
                            }
                            Divider()
                            Button("Move to Trash", role: .destructive) { requestDelete(note) }
                        }
                    }
                }
                .overlay {
                    if filtered.isEmpty {
                        ContentUnavailableView("No Notes", systemImage: "doc.text", description: Text("Create a note with +"))
                    }
                }
                .overlay(alignment: .bottom) {
                    if let deleted = store.recentlyDeleted {
                        HStack {
                            Text("Moved “\(deleted.note.title)” to Trash")
                                .lineLimit(1)
                            Spacer()
                            Button("Undo") { store.undoDelete() }
                            Button("Dismiss") { store.recentlyDeleted = nil }
                                .buttonStyle(.plain)
                                .foregroundStyle(.secondary)
                        }
                        .padding(10)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                        .padding(8)
                        .task(id: deleted.originalURL) {
                            try? await Task.sleep(for: .seconds(8))
                            if store.recentlyDeleted?.originalURL == deleted.originalURL {
                                store.recentlyDeleted = nil
                            }
                        }
                    }
                }
            }
        }
        .searchable(text: $searchText, prompt: "Search title or content")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker("Sort By", selection: $sortMode) {
                        ForEach(SortMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                } label: {
                    Label("Sort", systemImage: "arrow.up.arrow.down")
                }
            }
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
                    .help("Move to Trash")
                }
            }
        }
        .onChange(of: store.selectedNoteID) { _, id in
            guard let id, let note = store.note(with: id) else { return }
            recentIDs.removeAll { $0 == id }
            recentIDs.insert(id, at: 0)
            if recentIDs.count > 50 { recentIDs.removeLast(recentIDs.count - 50) }
            store.loadContent(note)
        }
        .alert(
            "Move “\(pendingDelete?.title ?? "")” to Trash?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            presenting: pendingDelete
        ) { note in
            Button("Cancel", role: .cancel) { pendingDelete = nil }
            Button("Move to Trash", role: .destructive) {
                store.delete(note)
                pendingDelete = nil
            }
        } message: { _ in
            Text("You can undo this for a short time after deleting.")
        }
        .alert(
            "Rename note",
            isPresented: Binding(
                get: { pendingRename != nil },
                set: { if !$0 { pendingRename = nil } }
            ),
            presenting: pendingRename
        ) { note in
            TextField("Title", text: $renameText)
            Button("Cancel", role: .cancel) { pendingRename = nil }
            Button("Rename") {
                let trimmed = renameText.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty { store.rename(note, to: trimmed) }
                pendingRename = nil
            }
        }
    }

    private func requestDelete(_ note: Note) {
        if settings.effectiveConfirmBeforeDelete(for: store.vaultURL) {
            pendingDelete = note
        } else {
            store.delete(note)
        }
    }
}
