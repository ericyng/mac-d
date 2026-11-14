import Foundation
import SwiftUI

struct FrontmatterEntry: Identifiable, Equatable {
    let id: UUID
    var key: String
    var value: String

    init(id: UUID = UUID(), key: String, value: String) {
        self.id = id
        self.key = key
        self.value = value
    }
}

final class Note: ObservableObject, Identifiable, Hashable {
    enum ICloudState: Equatable {
        case local
        case downloaded
        case notDownloaded
        case downloading
    }

    let id: URL
    let url: URL
    @Published var title: String
    @Published var frontmatter: [FrontmatterEntry] = [] {
        didSet { invalidateDerivedCache() }
    }
    @Published var body: String = "" {
        didSet { invalidateDerivedCache() }
    }
    @Published var isLoaded: Bool = false
    @Published var isLoading: Bool = false
    @Published var isDirty: Bool = false
    var folder: String
    /// Modification date at the time the note was last read from disk. Used to
    /// detect external edits without re-reading the file.
    var modifiedAt: Date?
    /// Tags discovered by the background indexer from a capped read of the
    /// file head. Used for notes whose full content has not been loaded yet so
    /// the sidebar is populated at startup.
    var indexedTags: [String]?
    /// Modification date the indexed tags were read at, so rescans can skip
    /// files that haven't changed.
    var indexedModifiedAt: Date?

    var iCloudState: ICloudState {
        let values = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey])
        guard values?.isUbiquitousItem == true else { return .local }
        switch values?.ubiquitousItemDownloadingStatus {
        case .current, .downloaded:
            return .downloaded
        case .notDownloaded:
            return .notDownloaded
        default:
            // .downloading or unknown while ubiquitous
            if values?.ubiquitousItemDownloadingStatus != nil { return .downloading }
            return .downloaded
        }
    }

    private var cachedTags: [String]?
    private var cachedWikilinkTargets: Set<String>?

    // NSRegularExpression is immutable and thread-safe once built, so share one
    // instance instead of compiling a pattern for every note on every render.
    private static let tagRegex =
        try! NSRegularExpression(pattern: "#([A-Za-z0-9_/-]+)")
    private static let wikilinkRegex =
        try! NSRegularExpression(pattern: "\\[\\[([^\\]\\|#\\n]+)")

    init(url: URL, folder: String) {
        self.id = url
        self.url = url
        self.title = url.deletingPathExtension().lastPathComponent
        self.folder = folder
    }

    private func invalidateDerivedCache() {
        cachedTags = nil
        cachedWikilinkTargets = nil
    }

    /// Full file content (frontmatter + body).
    var content: String {
        if frontmatter.isEmpty { return body }
        let fm = frontmatter.map { "\($0.key): \($0.value)" }.joined(separator: "\n")
        return "---\n\(fm)\n---\n\n\(body)"
    }

    /// Parse a raw file into frontmatter entries + body.
    static func parse(_ text: String) -> (frontmatter: [FrontmatterEntry], body: String) {
        let lines = text.components(separatedBy: "\n")
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else {
            return ([], text)
        }
        var i = 1
        var fmLines: [String] = []
        while i < lines.count {
            if lines[i].trimmingCharacters(in: .whitespaces) == "---" { break }
            fmLines.append(lines[i])
            i += 1
        }
        guard i < lines.count else { return ([], text) } // no closing delimiter
        let bodyLines = Array(lines[(i + 1)...])
        var body = bodyLines.joined(separator: "\n")
        // strip a single leading blank line
        if body.hasPrefix("\n") { body = String(body.dropFirst()) }

        var entries: [FrontmatterEntry] = []
        var k = 0
        while k < fmLines.count {
            let line = fmLines[k]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { k += 1; continue }
            if let colon = trimmed.firstIndex(of: ":") {
                let key = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces)
                var value = String(trimmed[trimmed.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                if !key.isEmpty && value.isEmpty {
                    // Collect an indented block value (YAML list/map) that spans
                    // the following lines, so multi-line properties such as
                    // `reminders:` survive a round trip.
                    var block: [String] = []
                    var j = k + 1
                    while j < fmLines.count {
                        let next = fmLines[j]
                        if next.trimmingCharacters(in: .whitespaces).isEmpty { j += 1; continue }
                        if !next.hasPrefix(" ") && !next.hasPrefix("\t") { break }
                        block.append(next)
                        j += 1
                    }
                    if !block.isEmpty {
                        value = block.joined(separator: "\n")
                        k = j - 1
                    }
                }
                if value.hasPrefix("\"") && value.hasSuffix("\"") && value.count >= 2 {
                    value = String(value.dropFirst().dropLast())
                }
                if !key.isEmpty {
                    entries.append(FrontmatterEntry(key: key, value: value))
                }
            }
            k += 1
        }
        return (entries, body)
    }

    /// Tags from frontmatter plus inline `#tags`. Cached until the note changes.
    var tags: [String] {
        if let cachedTags { return cachedTags }
        // Until the note is loaded, fall back to the background indexer's
        // result instead of caching an empty value computed from no content.
        if !isLoaded { return indexedTags ?? [] }
        let result = Self.computeTags(frontmatter: frontmatter, body: body)
        cachedTags = result
        return result
    }

    nonisolated static func computeTags(frontmatter: [FrontmatterEntry], body: String) -> [String] {
        guard !frontmatter.isEmpty || !body.isEmpty else { return [] }
        var result = Set<String>()
        for entry in frontmatter where entry.key.lowercased() == "tags" {
            let cleaned = entry.value
                .trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
            for part in cleaned.split(whereSeparator: { $0 == "," || $0 == " " }) {
                let t = part.trimmingCharacters(in: .whitespaces)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
                if !t.isEmpty { result.insert(t) }
            }
        }
        if !body.isEmpty, body.contains("#") {
            let ns = body as NSString
            for match in tagRegex.matches(in: body, range: NSRange(location: 0, length: ns.length))
            where match.numberOfRanges > 1 {
                result.insert(ns.substring(with: match.range(at: 1)))
            }
        }
        return result.sorted()
    }

    /// Lowercased `[[wikilink]]` targets referenced by this note.
    var wikilinkTargets: Set<String> {
        if let cachedWikilinkTargets { return cachedWikilinkTargets }
        let result = Self.wikilinkTargets(in: body)
        cachedWikilinkTargets = result
        return result
    }

    static func wikilinkTargets(in body: String) -> Set<String> {
        guard !body.isEmpty, body.contains("[[") else { return [] }
        var result = Set<String>()
        let ns = body as NSString
        for match in wikilinkRegex.matches(in: body, range: NSRange(location: 0, length: ns.length))
        where match.numberOfRanges > 1 {
            let raw = ns.substring(with: match.range(at: 1))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !raw.isEmpty { result.insert(raw.lowercased()) }
        }
        return result
    }

    static func == (lhs: Note, rhs: Note) -> Bool { lhs.url == rhs.url }
    func hash(into hasher: inout Hasher) { hasher.combine(url) }
}
