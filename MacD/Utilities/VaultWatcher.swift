import CoreServices
import Foundation

/// Watches a vault folder recursively with FSEvents and coalesces bursts of
/// file-system activity into a single debounced callback.
final class VaultWatcher: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.ericng.macd.vault-watcher", qos: .utility)
    private let onChange: @Sendable () -> Void
    private var stream: FSEventStreamRef?
    private var pending: DispatchWorkItem?

    /// - Parameter onChange: called (not necessarily on the main thread) after a
    ///   debounced burst of changes.
    init(onChange: @escaping @Sendable () -> Void) {
        self.onChange = onChange
    }

    deinit {
        stop()
    }

    func start(watching url: URL) {
        queue.sync {
            stopLocked()

            var context = FSEventStreamContext(
                version: 0,
                info: Unmanaged.passUnretained(self).toOpaque(),
                retain: nil,
                release: nil,
                copyDescription: nil
            )
            let flags = UInt32(
                kFSEventStreamCreateFlagFileEvents |
                kFSEventStreamCreateFlagNoDefer |
                kFSEventStreamCreateFlagWatchRoot
            )
            guard let stream = FSEventStreamCreate(
                kCFAllocatorDefault,
                macdVaultWatcherCallback,
                &context,
                [url.path] as CFArray,
                FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
                0.35,
                flags
            ) else { return }

            FSEventStreamSetDispatchQueue(stream, queue)
            guard FSEventStreamStart(stream) else {
                FSEventStreamInvalidate(stream)
                FSEventStreamRelease(stream)
                return
            }
            self.stream = stream
        }
    }

    func stop() {
        queue.sync { stopLocked() }
    }

    private func stopLocked() {
        pending?.cancel()
        pending = nil
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }

    fileprivate func receivedEvents() {
        pending?.cancel()
        let work = DispatchWorkItem { [onChange] in onChange() }
        pending = work
        queue.asyncAfter(deadline: .now() + 0.35, execute: work)
    }
}

private func macdVaultWatcherCallback(
    _ stream: ConstFSEventStreamRef,
    _ info: UnsafeMutableRawPointer?,
    _ numEvents: Int,
    _ eventPaths: UnsafeMutableRawPointer,
    _ eventFlags: UnsafePointer<FSEventStreamEventFlags>,
    _ eventIds: UnsafePointer<FSEventStreamEventId>
) {
    guard let info else { return }
    Unmanaged<VaultWatcher>.fromOpaque(info).takeUnretainedValue().receivedEvents()
}
