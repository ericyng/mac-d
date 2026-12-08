import MarkdownUI
import SwiftUI

struct EditorView: View {
    @ObservedObject var note: Note
    @ObservedObject var store: VaultStore
    @ObservedObject var settings: AppSettings
    @Binding var focusMode: Bool
    @State private var renameText = ""
    @State private var showRename = false
    @State private var showProperties = true
    @State private var didApplyDefaults = false
    @State private var autoSaveTask: Task<Void, Never>?
    @State private var autoSaveNoteURL: URL?

    private var editorMode: EditorMode { settings.editorMode }

    var body: some View {
        VStack(spacing: 0) {
            if !focusMode {
                HStack {
                    Picker("", selection: $settings.editorMode) {
                        ForEach(EditorMode.allCases) { mode in
                            Label(mode.label, systemImage: mode.symbol).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 320)
                    Spacer()
                    if note.isDirty {
                        Text("Unsaved")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(8)

                Divider()
            }

            if !note.isLoaded {
                VStack(spacing: 10) {
                    ProgressView()
                    Text("Loading \(note.title)…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if editorMode == .reading {
                ScrollView {
                    Markdown(WikilinkMarkdown.preprocess(note.body))
                        .markdownTheme(settings.previewTheme.theme)
                        .markdownTextStyle { FontSize(settings.previewFontSize) }
                        .textSelection(.enabled)
                        .frame(maxWidth: settings.previewLineWidth, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding()
                }
                .environment(\.openURL, OpenURLAction { url in
                    openWikilink(url)
                })
            } else {
                VStack(spacing: 0) {
                    if showProperties && !focusMode && editorMode == .source {
                        PropertiesEditor(note: note, markDirty: markDirty)
                        Divider()
                    }
                    MarkdownTextEditor(
                        text: $note.body,
                        fontSize: editorMode == .livePreview ? settings.previewFontSize : settings.editorFontSize,
                        monospaced: settings.editorMonospaced,
                        renderStyle: editorMode == .livePreview ? .livePreview : .source,
                        onTextChange: markDirty
                    )

                    if !focusMode {
                        let backs = store.backlinks(to: note)
                        if !backs.isEmpty {
                            Divider()
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Backlinks")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 8)
                                ForEach(backs.prefix(20)) { back in
                                    Button(back.title) {
                                        store.selectedNoteID = back.url
                                    }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(.blue)
                                    .padding(.horizontal, 8)
                                }
                                if backs.count > 20 {
                                    Text("+ \(backs.count - 20) more")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 8)
                                }
                            }
                            .padding(.vertical, 6)
                        }
                    }
                }
            }
        }
        .navigationTitle(note.title)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    focusMode.toggle()
                } label: {
                    Image(systemName: focusMode ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                }
                .help(focusMode ? "Exit Focus Mode" : "Focus Mode")
            }
            if !focusMode {
                if settings.editorMode == .source {
                    ToolbarItem(placement: .primaryAction) {
                        Button(showProperties ? "Hide Properties" : "Show Properties") {
                            showProperties.toggle()
                        }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Rename") {
                        renameText = note.title
                        showRename = true
                    }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Save") { store.save(note) }
                    .keyboardShortcut("s", modifiers: .command)
                    .disabled(!note.isDirty)
            }
        }
        .onAppear {
            note.isDirty = false
            if !didApplyDefaults {
                showProperties = settings.effectiveShowProperties(for: store.vaultURL)
                didApplyDefaults = true
            }
        }
        .onChange(of: note.frontmatter) { _, _ in markDirty() }
        .onDisappear {
            autoSaveTask?.cancel()
            if note.isDirty { store.save(note) }
        }
        .alert("Rename note", isPresented: $showRename) {
            TextField("Title", text: $renameText)
            Button("Cancel", role: .cancel) { }
            Button("Rename") {
                let trimmed = renameText.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty { store.rename(note, to: trimmed) }
            }
        }
    }

    private func markDirty() {
        if !note.isDirty { note.isDirty = true }
        // The view is reused when the selection changes, so a pending task may
        // belong to the note we just left. Cancel it only for the same note:
        // cancelling another note's save would lose its edits.
        if autoSaveNoteURL == note.url {
            autoSaveTask?.cancel()
        }
        autoSaveNoteURL = note.url
        guard settings.autoSaveEnabled else { return }
        let delay = UInt64(settings.autoSaveDelay * 1_000_000_000)
        autoSaveTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: delay)
            if !Task.isCancelled && note.isDirty {
                store.save(note)
            }
        }
    }

    /// Handles clicks on `[[wikilinks]]` rewritten by `WikilinkMarkdown`.
    /// Missing targets are created in the source note's folder, like Obsidian.
    private func openWikilink(_ url: URL) -> OpenURLAction.Result {
        guard url.scheme == WikilinkMarkdown.scheme,
              url.host == WikilinkMarkdown.host else {
            return .systemAction
        }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        guard let target = components?.queryItems?
            .first(where: { $0.name == "target" })?.value,
            !target.isEmpty else {
            return .handled
        }

        if let destination = store.note(matchingWikilink: target, from: note) {
            store.selectedNoteID = destination.url
            store.loadContent(destination)
        } else if let created = store.createNote(named: target, inFolder: note.folder) {
            store.selectedNoteID = created.url
            store.loadContent(created)
        }
        return .handled
    }
}

extension PreviewThemeChoice {
    var theme: Theme {
        switch self {
        case .basic: .basic
        case .gitHub: .gitHub
        case .docC: .docC
        }
    }
}

struct PropertiesEditor: View {
    @ObservedObject var note: Note
    var markDirty: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Properties")
                    .font(.headline)
                Spacer()
                Button {
                    note.frontmatter.append(FrontmatterEntry(key: "property", value: ""))
                    markDirty()
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 8)
            .padding(.top, 6)

            ForEach($note.frontmatter) { $entry in
                HStack(spacing: 8) {
                    TextField("key", text: $entry.key)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 140)
                    TextField("value", text: $entry.value)
                        .textFieldStyle(.roundedBorder)
                    Button(role: .destructive) {
                        note.frontmatter.removeAll { $0.id == entry.id }
                        markDirty()
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                }
                .padding(.horizontal, 8)
            }
        }
        .padding(.bottom, 6)
        .background(.bar)
    }
}
