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
    let id: URL
    let url: URL
    @Published var title: String
    @Published var frontmatter: [FrontmatterEntry] = []
    @Published var body: String = ""
    @Published var isLoaded: Bool = false
    @Published var isDirty: Bool = false
    var folder: String

    init(url: URL, folder: String) {
        self.id = url
        self.url = url
        self.title = url.deletingPathExtension().lastPathComponent
        self.folder = folder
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
        for line in fmLines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if let colon = trimmed.firstIndex(of: ":") {
                let key = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces)
                var value = String(trimmed[trimmed.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                if value.hasPrefix("\"") && value.hasSuffix("\"") && value.count >= 2 {
                    value = String(value.dropFirst().dropLast())
                }
                if !key.isEmpty {
                    entries.append(FrontmatterEntry(key: key, value: value))
                }
            }
        }
        return (entries, body)
    }

    var tags: [String] {
        var result = Set<String>()
        for entry in frontmatter where entry.key.lowercased() == "tags" {
            let cleaned = entry.value
                .trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
            for part in cleaned.split(separator: ",") {
                let t = part.trimmingCharacters(in: .whitespaces)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
                if !t.isEmpty { result.insert(t) }
            }
            if !cleaned.contains(",") && cleaned.contains(" ") {
                for part in cleaned.split(separator: " ") {
                    let t = part.trimmingCharacters(in: .whitespaces)
                        .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
                    if !t.isEmpty { result.insert(t) }
                }
            }
        }
        if let regex = try? NSRegularExpression(pattern: "#([A-Za-z0-9_/-]+)") {
            let matches = regex.matches(in: body, range: NSRange(body.startIndex..., in: body))
            for m in matches {
                if let r = Range(m.range(at: 1), in: body) {
                    result.insert(String(body[r]))
                }
            }
        }
        return result.sorted()
    }

    static func == (lhs: Note, rhs: Note) -> Bool { lhs.url == rhs.url }
    func hash(into hasher: inout Hasher) { hasher.combine(url) }
}
