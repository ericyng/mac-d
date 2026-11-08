import SwiftUI

struct SidebarView: View {
    @ObservedObject var store: VaultStore

    var body: some View {
        List {
            Button {
                store.selectedFolder = nil
                store.selectedTag = nil
            } label: {
                Label("All Notes", systemImage: "tray.full")
            }
            .buttonStyle(.plain)
            .listRowBackground(store.selectedFolder == nil && store.selectedTag == nil ? Color.accentColor.opacity(0.2) : Color.clear)

            if !store.folders.isEmpty {
                Section("Folders") {
                    ForEach(store.folders, id: \.self) { folder in
                        Button {
                            store.selectedFolder = folder
                            store.selectedTag = nil
                        } label: {
                            Label(folder, systemImage: "folder")
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(store.selectedFolder == folder ? Color.accentColor.opacity(0.2) : Color.clear)
                    }
                }
            }

            if !store.allTags.isEmpty {
                Section("Tags") {
                    ForEach(store.allTags, id: \.self) { tag in
                        Button {
                            store.selectedTag = tag
                            store.selectedFolder = nil
                        } label: {
                            Label("#\(tag)", systemImage: "tag")
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(store.selectedTag == tag ? Color.accentColor.opacity(0.2) : Color.clear)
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
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
    }
}
