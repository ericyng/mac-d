import AppKit
import Foundation
import SwiftUI
import os

@MainActor
final class VaultStore: ObservableObject {
    static let shared = VaultStore()
    private let log = Logger(subsystem: "com.ericng.macd", category: "vault")

    @Published private(set) var vaultURL: URL?
    @Published private(set) var notes: [Note] = []
    @Published private(set) var folders: [String] = []
    /// Notes matching the current folder/tag selection. Stored rather than
    /// computed so views don't re-filter the whole vault on every render.
    @Published private(set) var displayedNotes: [Note] = []
    @Published private(set) var allTags: [String] = []
    @Published var selectedFolder: String? = nil {
        didSet { if oldValue != selectedFolder { refreshDerived() } }
    }
    @Published var selectedTag: String? = nil {
        didSet { if oldValue != selectedTag { refreshDerived() } }
    }
    @Published var selectedNoteID: URL? = nil
    @Published var showCommandPalette: Bool = false
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    private var noteIndex: [URL: Note] = [:]
    private var backlinkIndex: [String: Set<URL>] = [:]
    private var noteBacklinkTargets: [URL: Set<String>] = [:]
    /// Sorted backlink results per lowercased target title. Cleared whenever the
    /// link graph changes, so repeated view renders are O(1).
    private var backlinkCache: [String: [Note]] = [:]

    private var watcher: VaultWatcher?
    private var securityScopedURL: URL?
    private var scanTask: Task<Void, Never>?
    private var tagIndexTask: Task<Void, Never>?
    private var scanGeneration = 0
    /// Writes we make ourselves still produce FSEvents. Ignore those for a
    /// moment so autosave doesn't cause a full vault rescan every 1.5 s.
    private var suppressWatcherUntil: Date = .distantPast

    var selectedNote: Note? {
        guard let id = selectedNoteID else { return nil }
        return noteIndex[id]
    }

    private var bookmarkData: Data? {
        get { UserDefaults.standard.data(forKey: "vaultBookmark") }
        set {
            if let v = newValue { UserDefaults.standard.set(v, forKey: "vaultBookmark") }
            else { UserDefaults.standard.removeObject(forKey: "vaultBookmark") }
        }
    }

    init() {
        // An explicit --vault / MACD_VAULT wins over the persisted bookmark so
        // dev runs always open the vault you asked for.
        if let path = Self.cliVaultPath() {
            setVault(URL(fileURLWithPath: path), persist: false)
        } else {
            restoreVault()
        }
    }

    private static func cliVaultPath() -> String? {
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "--vault"), idx + 1 < args.count {
            return args[idx + 1]
        }
        if let env = ProcessInfo.processInfo.environment["MACD_VAULT"], !env.isEmpty {
            return env
        }
        return nil
    }

    // MARK: - Vault lifecycle

    func restoreVault() {
        guard let data = bookmarkData else { return }
        var stale = false
        do {
            let url = try URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale)
            if stale { saveBookmark(url) }
            setVault(url, persist: false)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func saveBookmark(_ url: URL) {
        do {
            let data = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
            bookmarkData = data
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func openVault() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Choose an Obsidian vault folder"
        if panel.runModal() == .OK, let url = panel.url {
            saveBookmark(url)
            setVault(url, persist: true)
        }
    }

    func setVault(_ url: URL, persist: Bool = true) {
        if vaultURL != url {
            teardownVaultState()
        }
        vaultURL = url
        if persist { saveBookmark(url) }
        startAccess(url)
        startWatching(url)
        loadNotes()
    }

    func closeVault() {
        stopWatching()
        stopAccess()
        scanTask?.cancel()
        scanGeneration += 1
        vaultURL = nil
        bookmarkData = nil
        teardownVaultState()
    }

    private func teardownVaultState() {
        scanTask?.cancel()
        tagIndexTask?.cancel()
        tagIndexTask = nil
        scanGeneration += 1
        notes = []
        folders = []
        displayedNotes = []
        allTags = []
        noteIndex = [:]
        backlinkIndex = [:]
        noteBacklinkTargets = [:]
        backlinkCache = [:]
        selectedNoteID = nil
        selectedFolder = nil
        selectedTag = nil
    }

    /// Keeps the security-scoped access token for the lifetime of the vault so
    /// background reads and the file watcher stay valid.
    private func startAccess(_ url: URL) {
        guard securityScopedURL == nil else { return }
        if url.startAccessingSecurityScopedResource() {
            securityScopedURL = url
        }
    }

    private func stopAccess() {
        securityScopedURL?.stopAccessingSecurityScopedResource()
        securityScopedURL = nil
    }

    // MARK: - Scanning

    /// Re-scans the vault off the main thread, then merges the result into the
    /// existing note objects so loaded content and selection survive.
    func loadNotes() {
        guard let root = vaultURL else { return }
        scanGeneration += 1
        let generation = scanGeneration
        scanTask?.cancel()
        isLoading = true
        scanTask = Task { [weak self] in
            let snapshots = await Task.detached(priority: .userInitiated) {
                VaultScanner.scan(root: root)
            }.value
            guard let self, !Task.isCancelled, generation == self.scanGeneration else { return }
            // Publish on the next run-loop turn so AppKit has finished its
            // current layout pass before the table/sidebar change size.
            await Self.yieldToRunLoop()
            guard !Task.isCancelled, generation == self.scanGeneration else { return }
            self.apply(snapshots)
            self.isLoading = false
            self.startTagIndexing(snapshots)
        }
    }

    private static func yieldToRunLoop() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { continuation.resume() }
        }
    }

    private func apply(_ snapshots: [NoteSnapshot]) {
        var merged: [Note] = []
        merged.reserveCapacity(snapshots.count)
        var index: [URL: Note] = [:]
        index.reserveCapacity(snapshots.count)
        var folderSet = Set<String>()

        for snapshot in snapshots {
            let note = noteIndex[snapshot.url] ?? Note(url: snapshot.url, folder: snapshot.folder)
            note.folder = snapshot.folder
            merged.append(note)
            index[snapshot.url] = note
            if !snapshot.folder.isEmpty { folderSet.insert(snapshot.folder) }
        }

        notes = merged
        noteIndex = index
        folders = folderSet.sorted()
        if let selected = selectedNoteID, index[selected] == nil {
            selectedNoteID = nil
        }
        rebuildBacklinks()
        refreshDerived()
        reloadSelectedIfChangedOnDisk()
        log.debug("vault scan applied: \(snapshots.count) notes, \(folderSet.count) folders")
    }

    private func refreshDerived() {
        var result = notes
        if let folder = selectedFolder, !folder.isEmpty {
            result = result.filter { $0.folder == folder || $0.folder.hasPrefix(folder + "/") }
        }
        if let tag = selectedTag, !tag.isEmpty {
            result = result.filter { $0.tags.contains(tag) }
        }
        if displayedNotes != result { displayedNotes = result }
        let tags = Array(Set(notes.flatMap { $0.tags })).sorted()
        if allTags != tags { allTags = tags }
    }

    /// Lighter refresh used after a note's content changes: tags may have
    /// changed, but the note list only needs re-filtering when a tag is active.
    private func refreshTags() {
        let tags = Array(Set(notes.flatMap { $0.tags })).sorted()
        if allTags != tags { allTags = tags }
        if let tag = selectedTag, !tag.isEmpty {
            refreshDerived()
        }
    }

    // MARK: - Tag indexing

    /// Indexes tags for notes that haven't been loaded yet. Runs off the main
    /// thread and applies results in small batches so the sidebar fills in
    /// progressively without blocking the UI.
    private func startTagIndexing(_ snapshots: [NoteSnapshot]) {
        tagIndexTask?.cancel()
        let generation = scanGeneration

        // Skip notes that are already loaded (their tags come from content) and
        // notes whose indexed tags are still current for this file version.
        let pending = snapshots.filter { snapshot in
            guard let note = noteIndex[snapshot.url] else { return true }
            if note.isLoaded { return false }
            return note.indexedTags == nil || note.indexedModifiedAt != snapshot.modifiedAt
        }
        guard !pending.isEmpty else { return }

        tagIndexTask = Task { [weak self] in
            for await batch in VaultTagIndexer.stream(snapshots: pending) {
                guard let self, !Task.isCancelled, generation == self.scanGeneration else { return }
                self.applyIndexedTags(batch.results)
            }
            guard let self, !Task.isCancelled, generation == self.scanGeneration else { return }
            self.log.debug("tag index complete: \(self.allTags.count) tags")
        }
    }

    private func applyIndexedTags(_ results: [VaultTagIndexer.Result]) {
        var changed = false
        for result in results {
            guard let note = noteIndex[result.url], !note.isLoaded else { continue }
            note.indexedModifiedAt = result.modifiedAt
            if note.indexedTags != result.tags {
                note.indexedTags = result.tags
                changed = true
            }
        }
        if changed { refreshTags() }
    }

    func note(with url: URL) -> Note? {
        noteIndex[url]
    }

    // MARK: - Content

    /// Loads a note's text off the main thread. The note object is updated on
    /// the main actor once the read completes.
    func loadContent(_ note: Note) {
        guard !note.isLoaded, !note.isLoading else { return }
        note.isLoading = true
        let url = note.url
        let started = Date()
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) { () -> (text: String?, modified: Date?) in
                let text = try? String(contentsOf: url, encoding: .utf8)
                let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                return (text, modified)
            }.value

            guard let self else { return }
            note.isLoading = false
            if let text = result.text {
                let parsed = Note.parse(text)
                note.frontmatter = parsed.frontmatter
                note.body = parsed.body
                note.isLoaded = true
                note.isDirty = false
                note.modifiedAt = result.modified
                self.indexBacklinks(for: note)
                self.refreshTags()
                self.log.debug("loaded \(url.lastPathComponent, privacy: .public) in \(Int(Date().timeIntervalSince(started) * 1000)) ms")
            } else {
                note.frontmatter = []
                note.body = ""
                note.isLoaded = true
                note.isDirty = false
                note.modifiedAt = result.modified
                self.errorMessage = "Could not read \(url.lastPathComponent)"
            }
        }
    }

    private func reloadContent(_ note: Note) {
        note.isLoaded = false
        loadContent(note)
    }

    func save(_ note: Note) {
        let url = note.url
        let content = note.content
        suppressWatcherBriefly()
        Task { [weak self] in
            let succeeded = await Task.detached(priority: .utility) { () -> Bool in
                do {
                    try content.write(to: url, atomically: true, encoding: .utf8)
                    return true
                } catch {
                    return false
                }
            }.value

            guard let self else { return }
            if succeeded {
                // Record the new mtime so our own write doesn't look like an
                // external edit to the watcher.
                note.modifiedAt = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                if note.content == content { note.isDirty = false }
                self.indexBacklinks(for: note)
                self.refreshTags()
            } else {
                self.errorMessage = "Could not save \(url.lastPathComponent)"
            }
        }
    }

    // MARK: - Mutations

    func createNote(inFolder folder: String = "") {
        guard let root = vaultURL else { return }
        suppressWatcherBriefly()
        let dir = folder.isEmpty ? root : root.appendingPathComponent(folder)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let base = "Untitled \(Date().formatted(date: .abbreviated, time: .shortened))"
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        var url = dir.appendingPathComponent(base + ".md")
        var suffix = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = dir.appendingPathComponent("\(base) \(suffix).md")
            suffix += 1
        }

        do {
            try "".write(to: url, atomically: true, encoding: .utf8)
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        let note = Note(url: url, folder: folder)
        note.isLoaded = true
        note.modifiedAt = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        noteIndex[url] = note
        notes.append(note)
        sortNotes()
        if !folder.isEmpty, !folders.contains(folder) {
            folders.append(folder)
            folders.sort()
        }
        selectedNoteID = url
        refreshDerived()
    }

    func delete(_ note: Note) {
        suppressWatcherBriefly()
        do {
            try FileManager.default.removeItem(at: note.url)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        notes.removeAll { $0.url == note.url }
        noteIndex.removeValue(forKey: note.url)
        noteBacklinkTargets.removeValue(forKey: note.url)
        if selectedNoteID == note.url { selectedNoteID = nil }
        folders = Array(Set(notes.map(\.folder).filter { !$0.isEmpty })).sorted()
        rebuildBacklinks()
        refreshDerived()
    }

    func rename(_ note: Note, to newTitle: String) {
        let trimmed = newTitle.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        let newURL = note.url.deletingLastPathComponent().appendingPathComponent(trimmed + ".md")
        guard newURL != note.url else { return }
        suppressWatcherBriefly()
        do {
            try FileManager.default.moveItem(at: note.url, to: newURL)
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        // Note URLs are immutable, so swap in a replacement that carries the
        // already-loaded content across.
        let replacement = Note(url: newURL, folder: note.folder)
        replacement.frontmatter = note.frontmatter
        replacement.body = note.body
        replacement.isLoaded = note.isLoaded
        replacement.modifiedAt = note.modifiedAt

        if let index = notes.firstIndex(where: { $0.url == note.url }) {
            notes[index] = replacement
        }
        noteIndex.removeValue(forKey: note.url)
        noteIndex[newURL] = replacement
        noteBacklinkTargets.removeValue(forKey: note.url)
        sortNotes()
        selectedNoteID = newURL
        rebuildBacklinks()
        refreshDerived()
    }

    private func sortNotes() {
        notes.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    // MARK: - Backlinks

    func backlinks(to note: Note) -> [Note] {
        let key = note.title.lowercased()
        guard !key.isEmpty else { return [] }
        if let cached = backlinkCache[key] {
            // Only a note that links to its own title needs the self-filter.
            if note.wikilinkTargets.contains(key) {
                return cached.filter { $0.url != note.url }
            }
            return cached
        }
        guard let urls = backlinkIndex[key], !urls.isEmpty else {
            backlinkCache[key] = []
            return []
        }
        var result: [Note] = []
        result.reserveCapacity(urls.count)
        for url in urls where url != note.url {
            if let source = noteIndex[url] { result.append(source) }
        }
        result.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        backlinkCache[key] = result
        return result
    }

    private func rebuildBacklinks() {
        backlinkIndex = [:]
        noteBacklinkTargets = [:]
        backlinkCache = [:]
        for note in notes where note.isLoaded {
            indexBacklinks(for: note)
        }
    }

    private func indexBacklinks(for note: Note) {
        let targets = note.wikilinkTargets
        // Most edits don't change the note's outgoing links; skip the graph
        // churn (and cache invalidation) when nothing changed.
        if noteBacklinkTargets[note.url] == targets { return }
        if let previous = noteBacklinkTargets[note.url] {
            for target in previous { backlinkIndex[target]?.remove(note.url) }
        }
        noteBacklinkTargets[note.url] = targets
        for target in targets {
            backlinkIndex[target, default: []].insert(note.url)
        }
        backlinkCache = [:]
    }

    // MARK: - File watching

    private func startWatching(_ url: URL) {
        stopWatching()
        // A weak box keeps the watcher's @Sendable callback decoupled from the
        // store instance without capturing the non-Sendable store directly.
        let box = WeakStoreBox(self)
        let watcher = VaultWatcher {
            Task { @MainActor in
                box.store?.vaultDidChange()
            }
        }
        watcher.start(watching: url)
        self.watcher = watcher
    }

    private func stopWatching() {
        watcher?.stop()
        watcher = nil
    }

    private func vaultDidChange() {
        if Date() < suppressWatcherUntil {
            log.debug("ignoring file system change caused by our own write")
            return
        }
        log.debug("file system change detected; rescanning vault")
        loadNotes()
    }

    private func suppressWatcherBriefly() {
        suppressWatcherUntil = Date().addingTimeInterval(1.0)
    }

    /// If the selected note changed on disk (Obsidian, another editor, iCloud
    /// sync) and has no unsaved edits, reload it.
    private func reloadSelectedIfChangedOnDisk() {
        guard let note = selectedNote, note.isLoaded, !note.isDirty, !note.isLoading else { return }
        let url = note.url
        Task { [weak self] in
            let modified = await Task.detached(priority: .utility) { () -> Date? in
                (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            }.value
            guard let self, let modified, note.modifiedAt != modified, !note.isDirty else { return }
            self.reloadContent(note)
        }
    }
}

/// Weak, sendable handle used by the FSEvents callback.
private final class WeakStoreBox: @unchecked Sendable {
    weak var store: VaultStore?

    init(_ store: VaultStore) {
        self.store = store
    }
}
