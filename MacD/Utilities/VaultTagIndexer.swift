import Foundation

/// Builds a vault-wide tag index in the background so the sidebar can show
/// every tag at startup without opening (or fully reading) each note.
///
/// Only a capped head of each file is read, and iCloud files that have not been
/// downloaded yet are skipped so indexing never triggers a download storm.
enum VaultTagIndexer {
    struct Result: Sendable {
        let url: URL
        let tags: [String]
        let modifiedAt: Date?
    }

    struct Batch: Sendable {
        let results: [Result]
    }

    /// Frontmatter and inline tags almost always live near the top of a note,
    /// so reading a bounded head keeps indexing a large vault cheap.
    static let headLimit = 128 * 1024
    static let batchSize = 64

    /// Streams tag batches off the main thread. Cancelling the consuming task
    /// terminates the producer.
    nonisolated static func stream(snapshots: [NoteSnapshot]) -> AsyncStream<Batch> {
        AsyncStream { continuation in
            let task = Task.detached(priority: .utility) {
                var batch: [Result] = []
                batch.reserveCapacity(batchSize)

                for snapshot in snapshots {
                    if Task.isCancelled { break }
                    if let tags = tags(at: snapshot.url) {
                        batch.append(Result(
                            url: snapshot.url,
                            tags: tags,
                            modifiedAt: snapshot.modifiedAt
                        ))
                    }
                    if batch.count >= batchSize {
                        continuation.yield(Batch(results: batch))
                        batch.removeAll(keepingCapacity: true)
                    }
                }
                if !batch.isEmpty { continuation.yield(Batch(results: batch)) }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Returns `nil` when the file cannot be read (or is an iCloud file that
    /// isn't downloaded) so callers keep any previously indexed value.
    nonisolated static func tags(at url: URL) -> [String]? {
        let values = try? url.resourceValues(forKeys: [
            .isUbiquitousItemKey,
            .ubiquitousItemDownloadingStatusKey,
        ])
        if values?.isUbiquitousItem == true,
           values?.ubiquitousItemDownloadingStatus == .notDownloaded {
            return nil
        }

        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: headLimit) else { return nil }
        guard !data.isEmpty else { return [] }

        var text = String(decoding: data, as: UTF8.self)
        // A capped read can end mid-line; drop the partial line so a truncated
        // `#tag` isn't indexed as a different tag.
        if data.count == headLimit, let lastNewline = text.lastIndex(of: "\n") {
            text = String(text[..<lastNewline])
        }
        let parsed = Note.parse(text)
        return Note.computeTags(frontmatter: parsed.frontmatter, body: parsed.body)
    }
}
