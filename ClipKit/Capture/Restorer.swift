import AppKit

/// Puts a clip back on the general pasteboard as plain text, an image, or file references.
@MainActor
final class Restorer {
    private let store: ClipStore
    private let watcher: PasteboardWatcher

    init(store: ClipStore, watcher: PasteboardWatcher) {
        self.store = store
        self.watcher = watcher
    }

    func restore(_ clip: Clip) {
        let pasteboard = watcher.pasteboard
        switch clip.kind {
        case .text, .url:
            guard let text = store.text(for: clip) else { return fail(clip) }
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)

        case .image:
            guard let name = clip.blob, let png = try? Data(contentsOf: store.blobs.url(for: name)) else {
                return fail(clip)
            }
            let item = NSPasteboardItem()
            item.setData(png, forType: .png)
            // Many apps only read TIFF.
            if let tiff = NSImage(data: png)?.tiffRepresentation {
                item.setData(tiff, forType: .tiff)
            }
            pasteboard.clearContents()
            pasteboard.writeObjects([item])

        case .file, .files:
            let urls = store.bookmarks(for: clip).compactMap(Self.resolve)
            guard !urls.isEmpty, urls.count == clip.filePaths.count else { return fail(clip) }
            pasteboard.clearContents()
            pasteboard.writeObjects(urls as [NSURL])
        }
        watcher.skipCurrentChange()
        store.markUsed(clip)
    }

    private static func resolve(_ bookmark: Data) -> URL? {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting],
                                 relativeTo: nil, bookmarkDataIsStale: &stale),
              FileManager.default.fileExists(atPath: url.path)
        else { return nil }
        return url
    }

    /// The original file (or stored image) is gone: offer to drop the clip.
    private func fail(_ clip: Clip) {
        NSSound.beep()
        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = switch clip.kind {
        case .file: "This file can no longer be found"
        case .files: "Some of these files can no longer be found"
        default: "This clip can no longer be restored"
        }
        alert.informativeText = clip.kind == .file || clip.kind == .files
            ? "The original file was moved to another volume or deleted.\n\n\(clip.filePaths.joined(separator: "\n"))"
            : "Its stored data is missing."
        alert.addButton(withTitle: "Remove from History")
        alert.addButton(withTitle: "Keep")
        if alert.runModal() == .alertFirstButtonReturn {
            store.delete(ids: [clip.id])
        }
    }
}
