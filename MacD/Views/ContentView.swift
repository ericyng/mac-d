import SwiftUI

struct ContentView: View {
    @StateObject private var store = VaultStore.shared
    @StateObject private var settings = AppSettings.shared
    @State private var columnVisibility = NavigationSplitViewVisibility.all
    @State private var showCommandPalette = false
    @State private var focusMode = false

    var body: some View {
        Group {
            if store.vaultURL == nil {
                WelcomeView(store: store)
            } else if store.isLoading && store.notes.isEmpty {
                // Show progress until the first scan lands so the split view
                // isn't created empty and then populated in one big batch.
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Loading \(store.vaultURL?.lastPathComponent ?? "vault")…")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                NavigationSplitView(columnVisibility: $columnVisibility) {
                    SidebarView(store: store, settings: settings)
                        .navigationSplitViewColumnWidth(
                            min: 180,
                            ideal: settings.sidebarWidth,
                            max: 340
                        )
                } content: {
                    NoteListView(store: store, settings: settings)
                        .navigationSplitViewColumnWidth(
                            min: 220,
                            ideal: settings.noteListWidth,
                            max: 440
                        )
                } detail: {
                    if let note = store.selectedNote {
                        EditorView(note: note, store: store, settings: settings, focusMode: $focusMode)
                    } else {
                        VStack {
                            Image(systemName: "doc.text")
                                .font(.system(size: 48))
                                .foregroundStyle(.tertiary)
                            Text("Select a note")
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .tint(settings.tint)
        .overlay(alignment: .topLeading) {
            Button("") { showCommandPalette = true }
                .keyboardShortcut("k", modifiers: .command)
                .opacity(0)
                .frame(width: 0, height: 0)
        }
        .sheet(isPresented: $showCommandPalette) {
            CommandPaletteView(store: store, isPresented: $showCommandPalette)
        }
        .onReceive(NotificationCenter.default.publisher(for: .toggleCommandPalette)) { _ in
            showCommandPalette = true
        }
        .onChange(of: focusMode) { _, enabled in
            columnVisibility = enabled ? .detailOnly : .all
        }
        .alert("Error", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("OK") { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "")
        }
    }
}

extension Notification.Name {
    static let toggleCommandPalette = Notification.Name("toggleCommandPalette")
}
