import AppKit

/// Cached small images for menu rows and list rows: image thumbnails from disk and native file icons.
/// Originals are never loaded here.
@MainActor
final class ClipImages {
    private let blobs: BlobStore
    private let cache = NSCache<NSString, NSImage>()

    /// Every row image is drawn into this slot so titles line up; it also keeps menu rows one line tall.
    static let slot = NSSize(width: 30, height: 20)
    static let iconSize = NSSize(width: 16, height: 16)
    /// Blank slot for text rows when other visible rows have images.
    static let spacer = NSImage(size: slot)

    init(blobs: BlobStore) {
        self.blobs = blobs
        cache.countLimit = 500
    }

    func icon(for clip: Clip) -> NSImage? {
        switch clip.kind {
        case .text, .url:
            return nil
        case .image:
            guard let thumb = clip.thumb else { return nil }
            return cached("thumb:\(thumb)") {
                NSImage(contentsOf: blobs.url(for: thumb)).map { Self.inSlot($0, size: Self.fit($0.size, in: Self.slot)) }
            }
        case .file, .files:
            guard let path = clip.filePaths.first else { return nil }
            return cached("icon:\(path)") {
                Self.inSlot(NSWorkspace.shared.icon(forFile: path), size: Self.iconSize)
            }
        }
    }

    /// Larger image for the hover preview (pre-rendered at capture time, ~800 px).
    func preview(for clip: Clip) -> NSImage? {
        guard clip.kind == .image, let preview = clip.preview else { return nil }
        return cached("preview:\(preview)") { NSImage(contentsOf: blobs.url(for: preview)) }
    }

    private func cached(_ key: String, load: () -> NSImage?) -> NSImage? {
        if let image = cache.object(forKey: key as NSString) { return image }
        guard let image = load() else { return nil }
        cache.setObject(image, forKey: key as NSString)
        return image
    }

    /// Draws `image` at `size`, centered in the fixed row slot.
    private static func inSlot(_ image: NSImage, size: NSSize) -> NSImage {
        NSImage(size: slot, flipped: false) { bounds in
            image.draw(in: NSRect(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2,
                                  width: size.width, height: size.height))
            return true
        }
    }

    static func fit(_ size: NSSize, in box: NSSize) -> NSSize {
        guard size.width > 0, size.height > 0 else { return box }
        let scale = min(box.width / size.width, box.height / size.height)
        return NSSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }
}
