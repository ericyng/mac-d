import AppKit
import Foundation
import SwiftUI

@MainActor
final class VaultStore: ObservableObject {
    static let shared = VaultStore()
    @Published var vaultURL: URL?
    @Published var notes: [Note] = []
    @Published var folders: [String] = []
    @Published var selectedFolder: String? = nil
    @Published var selectedTag: String? = nil
    @Published var selectedNoteID: URL? = nil
    @Published var showCommandPalette: Bool = false
    @Published var isLoading = false

    var selectedNote: Note? { notes.first { $0.url == selectedNoteID } }
    @Published var errorMessage: String?

    private var bookmarkData: Data? {
        get { UserDefaults.standard.data(forKey: "vaultBookmark") }
        set {
            if let v = newValue { UserDefaults.standard.set(v, forKey: "vaultBookmark") }
            else { UserDefaults.standard.removeObject(forKey: "vaultBookmark") }
        }
    }

    init() {
        restoreVault()
        if vaultURL == nil {
            if let path = Self.cliVaultPath() {
                let url = URL(fileURLWithPath: path)
                setVault(url, persist: false)
            }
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
        vaultURL = url
        if persist { saveBookmark(url) }
        loadNotes()
    }

    func closeVault() {
        vaultURL = nil
        notes = []
        folders = []
        selectedNoteID = nil
        selectedFolder = nil
        selectedTag = nil
        bookmarkData = nil
    }

    func loadNotes() {
        guard let root = vaultURL else { return }
        isLoading = true
        let accessing = root.startAccessingSecurityScopedResource()
        defer { if accessing { root.stopAccessingSecurityScopedResource() } }
        var collected: [Note] = []
        var folderSet = Set<String>()
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) else {
            isLoading = false
            return
        }
        for case let fileURL as URL in enumerator {
            guard fileURL.pathExtension.lowercased() == "md" else { continue }
            if fileURL.pathComponents.contains(".obsidian") { continue }
            let rel = fileURL.path.replacingOccurrences(of: root.path + "/", with: "")
            let folder = (rel as NSString).deletingLastPathComponent
            let normalized = (folder == "." || folder.isEmpty) ? "" : folder
            if !normalized.isEmpty { folderSet.insert(normalized) }
            collected.append(Note(url: fileURL, folder: normalized))
        }
        collected.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        notes = collected
        folders = folderSet.sorted()
        isLoading = false
    }

    var displayedNotes: [Note] {
        var result = notes
        if let f = selectedFolder, !f.isEmpty {
            result = result.filter { $0.folder == f || $0.folder.hasPrefix(f + "/") }
        }
        if let t = selectedTag, !t.isEmpty {
            result = result.filter { $0.tags.contains(t) }
        }
        return result
    }

    var allTags: [String] {
        Array(Set(notes.flatMap { $0.tags })).sorted()
    }

    func backlinks(to note: Note) -> [Note] {
        notes.filter { other in
            guard other.url != note.url else { return false }
            return note.title.isEmpty == false && (
                other.body.range(of: "[[\(note.title)]]", options: .caseInsensitive) != nil ||
                other.body.range(of: "[[\(note.title)|", options: .caseInsensitive) != nil
            )
        }
    }

    func loadContent(_ note: Note) {
        guard !note.isLoaded else { return }
        guard let root = vaultURL else { return }
        let accessing = root.startAccessingSecurityScopedResource()
        defer { if accessing { root.stopAccessingSecurityScopedResource() } }
        do {
            let raw = try String(contentsOf: note.url, encoding: .utf8)
            let parsed = Note.parse(raw)
            note.frontmatter = parsed.frontmatter
            note.body = parsed.body
            note.isLoaded = true
            note.isDirty = false
        } catch {
            note.body = ""
            note.frontmatter = []
            errorMessage = error.localizedDescription
        }
    }

    func save(_ note: Note) {
        guard let root = vaultURL else { return }
        let accessing = root.startAccessingSecurityScopedResource()
        defer { if accessing { root.stopAccessingSecurityScopedResource() } }
        do {
            try note.content.write(to: note.url, atomically: true, encoding: .utf8)
            note.isDirty = false
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func createNote(inFolder folder: String = "") {
        guard let root = vaultURL else { return }
        let accessing = root.startAccessingSecurityScopedResource()
        defer { if accessing { root.stopAccessingSecurityScopedResource() } }
        let dir = folder.isEmpty ? root : root.appendingPathComponent(folder)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = "Untitled \(Date().formatted(date: .abbreviated, time: .shortened)).md"
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        let url = dir.appendingPathComponent(name)
        do {
            try "".write(to: url, atomically: true, encoding: .utf8)
            loadNotes()
            if let n = notes.first(where: { $0.url == url }) {
                selectedNoteID = n.url
                loadContent(n)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func delete(_ note: Note) {
        guard let root = vaultURL else { return }
        let accessing = root.startAccessingSecurityScopedResource()
        defer { if accessing { root.stopAccessingSecurityScopedResource() } }
        do {
            try FileManager.default.removeItem(at: note.url)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        if selectedNoteID == note.url { selectedNoteID = nil }
        loadNotes()
    }

    func rename(_ note: Note, to newTitle: String) {
        guard let root = vaultURL else { return }
        let accessing = root.startAccessingSecurityScopedResource()
        defer { if accessing { root.stopAccessingSecurityScopedResource() } }
        let newURL = note.url.deletingLastPathComponent().appendingPathComponent(newTitle + ".md")
        do {
            try FileManager.default.moveItem(at: note.url, to: newURL)
            loadNotes()
            if let n = notes.first(where: { $0.url == newURL }) {
                selectedNoteID = n.url
                loadContent(n)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
