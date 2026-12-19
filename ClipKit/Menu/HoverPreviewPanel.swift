import AppKit

/// Borderless floating panel showing an enlarged image next to the open status menu.
@MainActor
final class HoverPreviewPanel {
    private static let maxSize = NSSize(width: 360, height: 360)
    private static let padding: CGFloat = 8
    private static let gap: CGFloat = 6

    private let panel: NSPanel
    private let imageView = NSImageView()

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false

        let background = NSVisualEffectView()
        background.material = .menu
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 10
        background.layer?.masksToBounds = true

        // Frame-based on purpose: Auto Layout would grow the panel to the image's intrinsic (full) size.
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.autoresizingMask = [.width, .height]
        background.addSubview(imageView)
        panel.contentView = background
    }

    func show(_ image: NSImage) {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main else { return }
        let visible = screen.visibleFrame

        let fitsAsIs = image.size.width <= Self.maxSize.width && image.size.height <= Self.maxSize.height
        let imageSize = fitsAsIs ? image.size : ClipImages.fit(image.size, in: Self.maxSize)
        let size = NSSize(width: imageSize.width + 2 * Self.padding, height: imageSize.height + 2 * Self.padding)

        // Beside the menu: left if it fits (status menus usually sit on the right), else right.
        let menu = Self.menuFrame(containing: mouse)
        let leftX = (menu?.minX ?? mouse.x - 16) - Self.gap - size.width
        let rightX = (menu?.maxX ?? mouse.x + 16) + Self.gap
        let x = leftX >= visible.minX ? leftX : min(rightX, visible.maxX - size.width)
        let y = (mouse.y - size.height / 2).clamped(to: visible.minY...max(visible.minY, visible.maxY - size.height))

        panel.setFrame(NSRect(origin: NSPoint(x: x, y: y), size: size), display: false)
        imageView.frame = NSRect(x: Self.padding, y: Self.padding, width: imageSize.width, height: imageSize.height)
        imageView.image = image
        panel.display()
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
        imageView.image = nil
    }

    /// AppKit exposes no frame for a status item menu; its window is the visible pop-up-level window under the mouse.
    private static func menuFrame(containing point: NSPoint) -> NSRect? {
        NSApp.windows.first {
            $0.isVisible && $0.level.rawValue >= NSWindow.Level.popUpMenu.rawValue && NSMouseInRect(point, $0.frame, false)
                && !($0 is NSPanel)
        }?.frame
    }
}
