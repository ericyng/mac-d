import SwiftUI

struct SidebarView: View {
    @ObservedObject var store: VaultStore
    @ObservedObject var settings: AppSettings
    @Environment(\.openSettings) private var openSettings
    @State private var folderToRename: String?
    @State private var renameText = ""
    @State private var folderToTrash: String?

    var body: some View {
        List {
            Button {
                store.selectedFolder = nil
                store.selectedTag = nil
            } label: {
                Label("All Notes", systemImage: "tray.full")
            }
            .buttonStyle(.plain)
            .listRowBackground(store.selectedFolder == nil && store.selectedTag == nil ? settings.tint.opacity(0.2) : Color.clear)

            if settings.showFoldersSection && !store.folders.isEmpty {
                Section("Folders") {
                    ForEach(store.folders, id: \.self) { folder in
                        Button {
                            store.selectedFolder = folder
                            store.selectedTag = nil
                        } label: {
                            Label(folder, systemImage: "folder")
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(store.selectedFolder == folder ? settings.tint.opacity(0.2) : Color.clear)
                        .contextMenu {
                            Button("Rename…") {
                                folderToRename = folder
                                renameText = (folder as NSString).lastPathComponent
                            }
                            Menu("Move to") {
                                Button("Vault Root") {
                                    store.moveFolder(folder, to: nil)
                                }
                                .disabled(!(folder.contains("/")))
                                let destinations = store.folders.filter { dest in
                                    dest != folder && !dest.hasPrefix(folder + "/")
                                }
                                if !destinations.isEmpty {
                                    Divider()
                                    ForEach(destinations, id: \.self) { dest in
                                        Button(dest) {
                                            store.moveFolder(folder, to: dest)
                                        }
                                        .disabled((folder as NSString).deletingLastPathComponent == dest)
                                    }
                                }
                            }
                            Divider()
                            Button("Reveal in Finder") {
                                store.revealFolderInFinder(folder)
                            }
                            Divider()
                            Button("Move to Trash", role: .destructive) {
                                folderToTrash = folder
                            }
                        }
                    }
                }
            }

            if settings.showTagsSection && !store.allTags.isEmpty {
                Section("Tags") {
                    ForEach(store.allTags, id: \.self) { tag in
                        Button {
                            store.selectedTag = tag
                            store.selectedFolder = nil
                        } label: {
                            Label("#\(tag)", systemImage: "tag")
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(store.selectedTag == tag ? settings.tint.opacity(0.2) : Color.clear)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle(store.vaultURL?.lastPathComponent ?? "Vault")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Open Vault…") { store.openVault() }
                    Divider()
                    Button("Reload") { store.loadNotes() }
                    Button("Close Vault", role: .destructive) { store.closeVault() }
                    Divider()
                    Button("Settings…") { openSettings() }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .alert("Rename Folder", isPresented: Binding(
            get: { folderToRename != nil },
            set: { if !$0 { folderToRename = nil } }
        )) {
            TextField("Folder name", text: $renameText)
            Button("Cancel", role: .cancel) { folderToRename = nil }
            Button("Rename") {
                if let folder = folderToRename {
                    store.renameFolder(folder, to: renameText)
                }
                folderToRename = nil
            }
        } message: {
            if let folder = folderToRename {
                Text("Enter a new name for \"\(folder)\".")
            }
        }
        .alert("Move Folder to Trash?", isPresented: Binding(
            get: { folderToTrash != nil },
            set: { if !$0 { folderToTrash = nil } }
        )) {
            Button("Cancel", role: .cancel) { folderToTrash = nil }
            Button("Move to Trash", role: .destructive) {
                if let folder = folderToTrash {
                    store.trashFolder(folder)
                }
                folderToTrash = nil
            }
        } message: {
            if let folder = folderToTrash {
                Text("\"\(folder)\" and all notes inside it will be moved to the Trash.")
            }
        }
    }
}
