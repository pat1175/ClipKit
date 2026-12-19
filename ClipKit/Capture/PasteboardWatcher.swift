import AppKit

/// macOS has no pasteboard change notification, so poll `changeCount` (an integer read, no content access).
@MainActor
final class PasteboardWatcher {
    let pasteboard: NSPasteboard
    private var lastChangeCount: Int
    private var timer: Timer?
    private let onChange: (NSPasteboard) -> Void

    init(pasteboard: NSPasteboard = .general, onChange: @escaping (NSPasteboard) -> Void) {
        self.pasteboard = pasteboard
        self.lastChangeCount = pasteboard.changeCount
        self.onChange = onChange
    }

    func start() {
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer.tolerance = 0.2
        // `.common` keeps polling while the status menu is open (event tracking run loop mode).
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Call right after ClipKit itself writes to the pasteboard so the write is not captured again.
    func skipCurrentChange() {
        lastChangeCount = pasteboard.changeCount
    }

    private func poll() {
        let count = pasteboard.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count
        onChange(pasteboard)
    }
}
