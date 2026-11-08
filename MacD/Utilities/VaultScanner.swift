import Foundation

/// A cheap, sendable description of a note found on disk. Built off the main
/// thread so scanning a large vault never blocks the UI.
struct NoteSnapshot: Sendable {
    let url: URL
    let folder: String
    let title: String
    let modifiedAt: Date?
}

enum VaultScanner {
    /// Recursively finds `.md` files under `root`, sorted by title.
    /// Pure and nonisolated: safe to call from a background task.
    nonisolated static func scan(root: URL) -> [NoteSnapshot] {
        // Resolve symlinks once so enumerated URLs share the same prefix
        // (e.g. /tmp -> /private/tmp, /var -> /private/var).
        let rootPath = realPath(root)
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"

        guard let enumerator = FileManager.default.enumerator(
            at: URL(fileURLWithPath: rootPath),
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }

        var snapshots: [NoteSnapshot] = []
        snapshots.reserveCapacity(512)

        for case let url as URL in enumerator {
            guard url.pathExtension.lowercased() == "md" else { continue }
            let path = url.path
            let relative = path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : url.lastPathComponent
            let folder = (relative as NSString).deletingLastPathComponent
            let title = url.deletingPathExtension().lastPathComponent
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            snapshots.append(NoteSnapshot(
                url: url,
                folder: folder == "." ? "" : folder,
                title: title,
                modifiedAt: modified
            ))
        }

        snapshots.sort {
            $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }
        return snapshots
    }

    /// `URL.resolvingSymlinksInPath()` does not resolve every leading symlink
    /// (notably `/tmp`), so use `realpath(3)` for a canonical prefix.
    private static func realPath(_ url: URL) -> String {
        url.withUnsafeFileSystemRepresentation { pointer in
            guard let pointer, let resolved = realpath(pointer, nil) else {
                return url.standardizedFileURL.path
            }
            defer { free(resolved) }
            return String(cString: resolved)
        }
    }
}
