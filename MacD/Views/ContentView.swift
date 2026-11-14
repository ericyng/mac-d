import SwiftUI

struct ContentView: View {
    @StateObject private var store = VaultStore.shared
    @StateObject private var settings = AppSettings.shared
    @Environment(\.openWindow) private var openWindow
    @State private var columnVisibility = NavigationSplitViewVisibility.all
    @State private var showCommandPalette = false
    @State private var focusMode = false
    @State private var openTabs: [URL] = []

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
                    VStack(spacing: 0) {
                        if !focusMode && !openTabs.isEmpty {
                            tabBar
                            Divider()
                        }
                        if let note = activeNote {
                            EditorView(note: note, store: store, settings: settings, focusMode: $focusMode)
                        } else {
                            VStack {
                                Image(systemName: "doc.text")
                                    .font(.system(size: 48))
                                    .foregroundStyle(.tertiary)
                                Text(openTabs.isEmpty ? "Select a note" : "No open note")
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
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
        .onReceive(NotificationCenter.default.publisher(for: .showReminders)) { _ in
            openWindow(id: "reminders")
        }
        .onChange(of: focusMode) { _, enabled in
            columnVisibility = enabled ? .detailOnly : .all
        }
        .onChange(of: store.selectedNoteID) { _, id in
            guard let id else { return }
            if !openTabs.contains(id) { openTabs.append(id) }
        }
        .onChange(of: store.notes) { _, notes in
            let valid = Set(notes.map(\.url))
            openTabs.removeAll { !valid.contains($0) }
            if let selected = store.selectedNoteID, !valid.contains(selected) {
                store.selectedNoteID = openTabs.last
            }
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

    private var activeNote: Note? {
        guard let id = store.selectedNoteID, openTabs.contains(id) else { return nil }
        return store.note(with: id)
    }

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(openTabs, id: \.self) { id in
                    let isActive = store.selectedNoteID == id
                    HStack(spacing: 6) {
                        Button {
                            store.selectedNoteID = id
                        } label: {
                            Text(store.note(with: id)?.title ?? id.deletingPathExtension().lastPathComponent)
                                .lineLimit(1)
                        }
                        .buttonStyle(.plain)
                        Button {
                            closeTab(id)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption2)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(isActive ? Color.accentColor.opacity(0.15) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }

    private func closeTab(_ id: URL) {
        guard let idx = openTabs.firstIndex(of: id) else { return }
        openTabs.remove(at: idx)
        if store.selectedNoteID == id {
            if openTabs.isEmpty {
                store.selectedNoteID = nil
            } else {
                let next = idx < openTabs.count ? openTabs[idx] : openTabs[openTabs.count - 1]
                store.selectedNoteID = next
            }
        }
    }
}

extension Notification.Name {
    static let toggleCommandPalette = Notification.Name("toggleCommandPalette")
    static let showReminders = Notification.Name("showReminders")
}
