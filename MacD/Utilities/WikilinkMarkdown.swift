import Foundation

/// Rewrites Obsidian `[[wikilinks]]` into ordinary Markdown links that carry a
/// custom `macd-note://` URL, so MarkdownUI renders them as clickable links and
/// the preview can intercept the click through `openURL`.
enum WikilinkMarkdown {
    static let scheme = "macd-note"
    static let host = "note"

    /// Matches `[[target]]` / `[[target|alias]]`, but not `![[embed]]`.
    private static let regex = try! NSRegularExpression(
        pattern: "(?<!!)\\[\\[([^\\]\\n]+)\\]\\]"
    )

    /// Characters left unescaped in the `target` query value.
    private static let queryValueAllowed =
        CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))

    nonisolated static func preprocess(_ body: String) -> String {
        guard body.contains("[[") else { return body }

        var output: [String] = []
        output.reserveCapacity(body.reduce(into: 1) { count, char in
            if char == "\n" { count += 1 }
        })

        var fenceMarker: String?
        for line in body.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                let marker = String(trimmed.prefix(3))
                if fenceMarker == marker {
                    fenceMarker = nil
                } else if fenceMarker == nil {
                    fenceMarker = marker
                }
                output.append(line)
                continue
            }
            if fenceMarker != nil {
                output.append(line)
            } else {
                output.append(replaceLinks(in: line))
            }
        }
        return output.joined(separator: "\n")
    }

    /// Replaces wikilinks outside inline code spans.
    private static func replaceLinks(in line: String) -> String {
        guard line.contains("[[") else { return line }
        guard line.contains("`") else { return replaceAll(in: line) }

        let parts = line.components(separatedBy: "`")
        var output: [String] = []
        output.reserveCapacity(parts.count)
        for (index, part) in parts.enumerated() {
            output.append(index.isMultiple(of: 2) ? replaceAll(in: part) : part)
        }
        return output.joined(separator: "`")
    }

    private static func replaceAll(in text: String) -> String {
        guard text.contains("[["), !text.isEmpty else { return text }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return text }

        var output = ""
        var cursor = 0
        for match in matches {
            let range = match.range
            output += ns.substring(with: NSRange(location: cursor, length: range.location - cursor))
            let inner = ns.substring(with: match.range(at: 1))
            output += replacement(for: inner) ?? ns.substring(with: range)
            cursor = range.location + range.length
        }
        output += ns.substring(from: cursor)
        return output
    }

    private static func replacement(for inner: String) -> String? {
        // Obsidian tables escape the pipe as `\|`.
        let normalized = inner.replacingOccurrences(of: "\\|", with: "|")
        let parts = normalized.split(
            separator: "|",
            maxSplits: 1,
            omittingEmptySubsequences: false
        )
        let targetPart = String(parts[0]).trimmingCharacters(in: .whitespaces)
        let alias = parts.count > 1
            ? String(parts[1]).trimmingCharacters(in: .whitespaces)
            : nil

        // Strip `#heading` / `#^block` anchors for resolution; this app
        // navigates to the note rather than to a specific heading.
        var target = targetPart
        if let hash = target.firstIndex(of: "#") {
            target = String(target[..<hash])
        }
        target = target.trimmingCharacters(in: .whitespaces)
        guard !target.isEmpty,
              let encoded = target.addingPercentEncoding(withAllowedCharacters: queryValueAllowed)
        else { return nil }

        let display = (alias?.isEmpty == false ? alias! : targetPart)
            .replacingOccurrences(of: "[", with: "\\[")
            .replacingOccurrences(of: "]", with: "\\]")
        return "[\(display)](\(scheme)://\(host)?target=\(encoded))"
    }
}
