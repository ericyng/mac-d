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
    @Published var recentlyDeleted: (note: Note, originalURL: URL, trashURL: URL)?

    private var noteIndex: [URL: Note] = [:]
    private var backlinkIndex: [String: Set<URL>] = [:]
    private var noteBacklinkTargets: [URL: Set<String>] = [:]
    /// Sorted backlink results per lowercased target title. Cleared whenever the
    /// link graph changes, so repeated view renders are O(1).
    private var backlinkCache: [String: [Note]] = [:]
    /// Lowercased note title -> notes, used to resolve `[[wikilinks]]` without
    /// scanning the whole vault on every click.
    private var titleIndex: [String: [Note]] = [:]

    private var watcher: VaultWatcher?
    private var securityScopedURL: URL?
    private var scanTask: Task<Void, Never>?
    private var tagIndexTask: Task<Void, Never>?
    /// Last queued write per note. Each write waits for the previous one, so two
    /// quick saves cannot land on disk out of order.
    private var saveChains: [URL: (token: UUID, task: Task<Void, Never>)] = [:]
    private var scanGeneration = 0
    /// Writes we make ourselves still produce FSEvents. Ignore those for a
    /// moment so autosave doesn't cause a full vault rescan every 1.5 s.
    private var suppressWatcherUntil: Date = .distantPast

    var selectedNote: Note? {
        guard let id = selectedNoteID else { return nil }
        return noteIndex[id]
    }

    /// Canonical on-disk root. The scanner uses `realpath`, so note URLs are
    /// canonical even when the vault was opened through a symlink (`/tmp`).
    private var vaultRoot: URL? {
        vaultURL.map { URL(fileURLWithPath: VaultScanner.realPath($0)) }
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
            // The old vault's security-scoped token must not block the new one:
            // startAccess returns early while a token is held.
            stopAccess()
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
        titleIndex = [:]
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
        rebuildTitleIndex()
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

    // MARK: - Reminders

    /// Resolves the configured reminders file to a note (creating it on disk if
    /// missing). Returns nil if no vault is open.
    @discardableResult
    func ensureRemindersNote() -> Note? {
        guard let root = vaultRoot else { return nil }
        let rel = AppSettings.shared.effectiveRemindersFile(for: vaultURL)
        let url = root.appendingPathComponent(rel)
        if let existing = noteIndex[url] { return existing }
        if FileManager.default.fileExists(atPath: url.path) {
            // The file exists but is not indexed yet (first launch, or a scan
            // still running). Read it now: returning nil here would make the
            // reminders list look empty and drop anything the user adds.
            guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                errorMessage = "Could not read \(url.lastPathComponent)"
                return nil
            }
            let folder = (rel as NSString).deletingLastPathComponent
            let note = Note(url: url, folder: folder == "." ? "" : folder)
            let parsed = Note.parse(text)
            note.frontmatter = parsed.frontmatter
            note.body = parsed.body
            note.isLoaded = true
            note.modifiedAt = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            register(note, select: false)
            return note
        }
        // create file with a starter front matter
        suppressWatcherBriefly()
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let starter = "---\nreminders: []\n---\n\n# Reminders\n"
        do {
            try starter.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
        let folder = (rel as NSString).deletingLastPathComponent
        let note = Note(url: url, folder: folder == "." ? "" : folder)
        note.frontmatter = Note.parse(starter).frontmatter
        note.body = Note.parse(starter).body
        note.isLoaded = true
        note.modifiedAt = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        register(note)
        return note
    }

    func remindersNote() -> Note? {
        guard let root = vaultRoot else { return nil }
        let rel = AppSettings.shared.effectiveRemindersFile(for: vaultURL)
        return noteIndex[root.appendingPathComponent(rel)]
    }

    /// Reads the reminders list from the configured file.
    func loadReminders() -> [Reminder] {
        guard let note = remindersNote() ?? ensureRemindersNote() else { return [] }
        if !note.isLoaded { loadContent(note) }
        // loadContent is async; if not loaded yet, parse from disk synchronously
        let text: String
        if note.isLoaded {
            text = note.content
        } else {
            text = (try? String(contentsOf: note.url, encoding: .utf8)) ?? ""
        }
        let parsed = Note.parse(text)
        let entry = parsed.frontmatter.first { $0.key.lowercased() == "reminders" }
        guard let block = entry?.value, !block.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }
        // block may be "[]" (empty inline)
        let trimmed = block.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "[]" || trimmed == "null" { return [] }
        return Reminder.parse(block)
    }

    /// Writes the reminders list back to the configured file.
    func saveReminders(_ reminders: [Reminder]) {
        guard let note = remindersNote() ?? ensureRemindersNote() else { return }
        if !note.isLoaded {
            // load synchronously
            if let text = try? String(contentsOf: note.url, encoding: .utf8) {
                let p = Note.parse(text)
                note.frontmatter = p.frontmatter
                note.body = p.body
                note.isLoaded = true
            }
        }
        // update or insert the reminders entry
        var fm = note.frontmatter
        let block = Reminder.serialize(reminders)
        if let idx = fm.firstIndex(where: { $0.key.lowercased() == "reminders" }) {
            fm[idx].value = block.isEmpty ? "[]" : block
        } else {
            fm.append(FrontmatterEntry(key: "reminders", value: block.isEmpty ? "[]" : block))
        }
        note.frontmatter = fm
        save(note)
    }

    // MARK: - Wikilinks

    /// Resolves an Obsidian `[[wikilink]]` target to a note. Supports titles,
    /// vault-relative paths (`Folder/Note`), and `#heading` anchors.
    func note(matchingWikilink rawTarget: String, from source: Note? = nil) -> Note? {
        var target = rawTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        if let hash = target.firstIndex(of: "#") {
            target = String(target[..<hash])
        }
        target = target.trimmingCharacters(in: .whitespaces)
        if target.lowercased().hasSuffix(".md") {
            target = String(target.dropLast(3))
        }
        guard !target.isEmpty else { return nil }

        if target.contains("/") {
            let key = target.lowercased()
            if let exact = notes.first(where: { relativePath(for: $0).lowercased() == key }) {
                return exact
            }
            let name = (target as NSString).lastPathComponent.lowercased()
            return bestTitleMatch(name, from: source)
        }
        return bestTitleMatch(target.lowercased(), from: source)
    }

    /// Prefers a note in the source note's folder, then the shallowest path, so
    /// duplicate titles resolve predictably.
    private func bestTitleMatch(_ key: String, from source: Note?) -> Note? {
        guard let candidates = titleIndex[key], !candidates.isEmpty else { return nil }
        if let source,
           let sameFolder = candidates.first(where: { $0.folder == source.folder }) {
            return sameFolder
        }
        return candidates.min {
            $0.url.path.localizedCaseInsensitiveCompare($1.url.path) == .orderedAscending
        }
    }

    private func relativePath(for note: Note) -> String {
        note.folder.isEmpty ? note.title : note.folder + "/" + note.title
    }

    private func rebuildTitleIndex() {
        var index: [String: [Note]] = [:]
        index.reserveCapacity(notes.count)
        for note in notes {
            index[note.title.lowercased(), default: []].append(note)
        }
        titleIndex = index
    }

    // MARK: - Content

    /// Loads a note's text off the main thread. The note object is updated on
    /// the main actor once the read completes.
    func loadContent(_ note: Note) {
        guard !note.isLoaded, !note.isLoading else { return }
        note.isLoading = true
        let url = note.url
        let t0 = CFAbsoluteTimeGetCurrent()
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) { () -> (text: String?, modified: Date?, readMs: Int) in
                let r0 = CFAbsoluteTimeGetCurrent()
                let text = try? String(contentsOf: url, encoding: .utf8)
                let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                let readMs = Int((CFAbsoluteTimeGetCurrent() - r0) * 1000)
                return (text, modified, readMs)
            }.value

            guard let self else { return }
            let t1 = CFAbsoluteTimeGetCurrent()
            note.isLoading = false
            if let text = result.text {
                let p0 = CFAbsoluteTimeGetCurrent()
                let parsed = Note.parse(text)
                let parseMs = Int((CFAbsoluteTimeGetCurrent() - p0) * 1000)

                let oldTags = Set(note.tags) // effective tags before full load (indexed or empty)

                let a0 = CFAbsoluteTimeGetCurrent()
                note.frontmatter = parsed.frontmatter
                note.body = parsed.body
                note.isLoaded = true
                note.isDirty = false
                note.modifiedAt = result.modified
                let setMs = Int((CFAbsoluteTimeGetCurrent() - a0) * 1000)

                let b0 = CFAbsoluteTimeGetCurrent()
                self.indexBacklinks(for: note)
                let backlinksMs = Int((CFAbsoluteTimeGetCurrent() - b0) * 1000)

                let tTags0 = CFAbsoluteTimeGetCurrent()
                let newTags = Set(note.tags)
                if oldTags != newTags {
                    var merged = Set(self.allTags)
                    merged.subtract(oldTags)
                    merged.formUnion(newTags)
                    let sorted = merged.sorted()
                    if self.allTags != sorted { self.allTags = sorted }
                    if let tag = self.selectedTag, !tag.isEmpty {
                        self.refreshDerived()
                    }
                } else if let tag = self.selectedTag, !tag.isEmpty, note.tags.contains(tag) {
                    // no tag-set change; tag filter unaffected
                }
                let tagsMs = Int((CFAbsoluteTimeGetCurrent() - tTags0) * 1000)

                let totalMs = Int((CFAbsoluteTimeGetCurrent() - t0) * 1000)
                let bytes = text.utf8.count
                self.log.info("[perf][load] \(url.lastPathComponent, privacy: .public) bytes=\(bytes) read=\(result.readMs)ms parse=\(parseMs)ms set=\(setMs)ms backlinks=\(backlinksMs)ms tags=\(tagsMs)ms total=\(totalMs)ms")
            } else {
                note.frontmatter = []
                note.body = ""
                note.isLoaded = true
                note.isDirty = false
                note.modifiedAt = result.modified
                let totalMs = Int((CFAbsoluteTimeGetCurrent() - t0) * 1000)
                self.log.error("[perf][load] \(url.lastPathComponent, privacy: .public) FAILED read=\(result.readMs)ms total=\(totalMs)ms")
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
        // Chain this write after the note's previous one: detached writes finish
        // in no guaranteed order, and an older write landing last would revert
        // the file while the UI shows the newer text.
        let previous = saveChains[url]?.task
        let token = UUID()
        let task = Task { [weak self] in
            _ = await previous?.value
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
            if self.saveChains[url]?.token == token { self.saveChains[url] = nil }
        }
        saveChains[url] = (token: token, task: task)
    }

    // MARK: - Mutations

    func createNote(inFolder folder: String = "") {
        guard let root = vaultRoot else { return }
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
        register(note)
    }

    /// Creates a note for a missing `[[wikilink]]` target, Obsidian-style. If a
    /// file with that name already exists it is returned instead of overwritten.
    @discardableResult
    func createNote(named rawTitle: String, inFolder folder: String = "") -> Note? {
        guard let root = vaultRoot else { return nil }

        var title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if let hash = title.firstIndex(of: "#") {
            title = String(title[..<hash])
        }
        if title.lowercased().hasSuffix(".md") {
            title = String(title.dropLast(3))
        }
        let components = title.split(separator: "/")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard var name = components.last else { return nil }
        name = name.replacingOccurrences(of: ":", with: "-")
        guard !name.isEmpty else { return nil }

        let folderPath = ([folder] + components.dropLast())
            .filter { !$0.isEmpty }
            .joined(separator: "/")
        let dir = folderPath.isEmpty ? root : root.appendingPathComponent(folderPath)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let url = dir.appendingPathComponent(name + ".md")
        if let existing = noteIndex[url] { return existing }
        if FileManager.default.fileExists(atPath: url.path) {
            let note = Note(url: url, folder: folderPath)
            note.modifiedAt = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            register(note)
            return note
        }

        suppressWatcherBriefly()
        do {
            try "".write(to: url, atomically: true, encoding: .utf8)
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }

        let note = Note(url: url, folder: folderPath)
        note.isLoaded = true
        note.modifiedAt = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        register(note)
        return note
    }

    /// Adds a newly created or discovered note to the in-memory indexes.
    private func register(_ note: Note, select: Bool = true) {
        noteIndex[note.url] = note
        notes.append(note)
        sortNotes()
        if !note.folder.isEmpty, !folders.contains(note.folder) {
            folders.append(note.folder)
            folders.sort()
        }
        rebuildTitleIndex()
        if select { selectedNoteID = note.url }
        refreshDerived()
    }

    func delete(_ note: Note) {
        suppressWatcherBriefly()
        var resultingURL: NSURL?
        do {
            try FileManager.default.trashItem(at: note.url, resultingItemURL: &resultingURL)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        guard let trashURL = resultingURL as URL? else { return }
        notes.removeAll { $0.url == note.url }
        noteIndex.removeValue(forKey: note.url)
        noteBacklinkTargets.removeValue(forKey: note.url)
        if selectedNoteID == note.url { selectedNoteID = nil }
        folders = Array(Set(notes.map(\.folder).filter { !$0.isEmpty })).sorted()
        rebuildTitleIndex()
        rebuildBacklinks()
        refreshDerived()
        recentlyDeleted = (note: note, originalURL: note.url, trashURL: trashURL)
    }

    func undoDelete() {
        guard let info = recentlyDeleted else { return }
        suppressWatcherBriefly()
        do {
            try FileManager.default.moveItem(at: info.trashURL, to: info.originalURL)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        recentlyDeleted = nil
        let note = info.note
        // Re-register the restored note at its original URL/indexes.
        if noteIndex[note.url] == nil {
            noteIndex[note.url] = note
            notes.append(note)
            sortNotes()
        }
        if !note.folder.isEmpty, !folders.contains(note.folder) {
            folders.append(note.folder)
            folders.sort()
        }
        selectedNoteID = note.url
        rebuildTitleIndex()
        rebuildBacklinks()
        refreshDerived()
    }

    func downloadFromICloud(_ note: Note) {
        do {
            try FileManager.default.startDownloadingUbiquitousItem(at: note.url)
        } catch {
            errorMessage = error.localizedDescription
        }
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
        replacement.indexedTags = note.indexedTags
        replacement.indexedModifiedAt = note.indexedModifiedAt

        if let index = notes.firstIndex(where: { $0.url == note.url }) {
            notes[index] = replacement
        }
        noteIndex.removeValue(forKey: note.url)
        noteIndex[newURL] = replacement
        noteBacklinkTargets.removeValue(forKey: note.url)
        sortNotes()
        selectedNoteID = newURL
        rebuildTitleIndex()
        rebuildBacklinks()
        refreshDerived()
    }

    // MARK: - Folder mutations

    func renameFolder(_ folder: String, to newName: String) {
        guard let root = vaultRoot else { return }
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("/") else {
            errorMessage = "Folder name cannot be empty or contain /"
            return
        }
        let oldURL = root.appendingPathComponent(folder)
        let parent = oldURL.deletingLastPathComponent()
        let newURL = parent.appendingPathComponent(trimmed)
        guard newURL != oldURL else { return }
        if FileManager.default.fileExists(atPath: newURL.path) {
            errorMessage = "A folder named \"\(trimmed)\" already exists there"
            return
        }
        suppressWatcherBriefly()
        do {
            try FileManager.default.moveItem(at: oldURL, to: newURL)
            let parentRel = folder.contains("/") ? (folder as NSString).deletingLastPathComponent : ""
            let newFolderPath = parentRel.isEmpty ? trimmed : (parentRel as NSString).appendingPathComponent(trimmed)
            updateSelectionAfterFolderMove(from: folder, to: newFolderPath)
            loadNotes()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func moveFolder(_ folder: String, to destinationParent: String?) {
        guard let root = vaultRoot else { return }
        let dest = (destinationParent ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !dest.isEmpty && (dest == folder || dest.hasPrefix(folder + "/")) {
            errorMessage = "Cannot move a folder into itself"
            return
        }
        let oldURL = root.appendingPathComponent(folder)
        let folderName = (folder as NSString).lastPathComponent
        let destDir = dest.isEmpty ? root : root.appendingPathComponent(dest)
        let newURL = destDir.appendingPathComponent(folderName)
        guard newURL != oldURL else { return }
        if FileManager.default.fileExists(atPath: newURL.path) {
            errorMessage = "A folder named \"\(folderName)\" already exists in that location"
            return
        }
        suppressWatcherBriefly()
        do {
            if !dest.isEmpty {
                try FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
            }
            try FileManager.default.moveItem(at: oldURL, to: newURL)
            let newFolderPath = dest.isEmpty ? folderName : (dest as NSString).appendingPathComponent(folderName)
            updateSelectionAfterFolderMove(from: folder, to: newFolderPath)
            loadNotes()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func trashFolder(_ folder: String) {
        guard let root = vaultRoot else { return }
        let url = root.appendingPathComponent(folder)
        suppressWatcherBriefly()
        var resultingURL: NSURL?
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: &resultingURL)
            if selectedFolder == folder || (selectedFolder?.hasPrefix(folder + "/") ?? false) {
                selectedFolder = nil
            }
            if let selected = selectedNoteID, let note = noteIndex[selected],
               note.folder == folder || note.folder.hasPrefix(folder + "/") {
                selectedNoteID = nil
            }
            recentlyDeleted = nil
            loadNotes()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func revealFolderInFinder(_ folder: String) {
        guard let root = vaultRoot else { return }
        let url = root.appendingPathComponent(folder)
        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: url.path)
    }

    private func updateSelectionAfterFolderMove(from oldFolder: String, to newFolder: String) {
        if selectedFolder == oldFolder {
            selectedFolder = newFolder
        } else if let sel = selectedFolder, sel.hasPrefix(oldFolder + "/") {
            selectedFolder = newFolder + String(sel.dropFirst(oldFolder.count))
        }
        if let selected = selectedNoteID, let note = noteIndex[selected] {
            if note.folder == oldFolder || note.folder.hasPrefix(oldFolder + "/") {
                selectedNoteID = nil
            }
        }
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
