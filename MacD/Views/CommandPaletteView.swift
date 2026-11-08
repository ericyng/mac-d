import SwiftUI

struct CommandPaletteView: View {
    @ObservedObject var store: VaultStore
    @Binding var isPresented: Bool
    @StateObject private var settings = AppSettings.shared
    @Environment(\.openSettings) private var openSettings
    @State private var query = ""

    private var filteredNotes: [Note] {
        if query.isEmpty { return Array(store.notes.prefix(20)) }
        return store.notes.filter { $0.title.localizedCaseInsensitiveContains(query) }
    }

    private var commands: [(String, () -> Void)] {
        [
            ("New Note", {
                store.createNote(inFolder: store.selectedFolder ?? settings.newNoteFolder)
            }),
            ("Open Vault…", { store.openVault() }),
            ("Reload Vault", { store.loadNotes() }),
            ("Settings…", { openSettings() }),
        ]
    }

    private var filteredCommands: [(String, () -> Void)] {
        if query.isEmpty { return commands }
        return commands.filter { $0.0.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Search notes and commands…", text: $query)
                .textFieldStyle(.roundedBorder)
                .padding()
            Divider()
            List {
                if !filteredCommands.isEmpty {
                    Section("Commands") {
                        ForEach(filteredCommands, id: \.0) { cmd in
                            Button(cmd.0) {
                                cmd.1()
                                isPresented = false
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if !filteredNotes.isEmpty {
                    Section("Notes") {
                        ForEach(filteredNotes) { note in
                            Button(note.title) {
                                store.selectedNoteID = note.url
                                isPresented = false
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .listStyle(.plain)
        }
        .frame(width: 420, height: 360)
    }
}
