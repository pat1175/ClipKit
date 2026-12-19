import AppKit

/// The paperclip in the menu bar and its native drop-down menu, rebuilt each time it opens.
@MainActor
final class MenuController: NSObject, NSMenuDelegate {
    private static let maxTitleLength = 50

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let store: ClipStore
    private let settings: AppSettings
    private let images: ClipImages
    private let restorer: Restorer
    private let preview = HoverPreviewPanel()
    private let updater: Updater
    private let openSettings: (SettingsWindowController.Tab?) -> Void
    private var clipsByID: [Int64: Clip] = [:]

    init(store: ClipStore, settings: AppSettings, images: ClipImages, restorer: Restorer, updater: Updater,
         openSettings: @escaping (SettingsWindowController.Tab?) -> Void) {
        self.store = store
        self.settings = settings
        self.images = images
        self.restorer = restorer
        self.updater = updater
        self.openSettings = openSettings
        super.init()

        let icon = NSImage(systemSymbolName: "paperclip", accessibilityDescription: "ClipKit")
        icon?.isTemplate = true
        statusItem.button?.image = icon
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
    }

    /// Opens the menu as if the paperclip was clicked (global shortcut).
    func open() {
        statusItem.button?.performClick(nil)
    }

    // MARK: NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        clipsByID.removeAll(keepingCapacity: true)

        addStatusItems()

        let pinned = store.clips.filter(\.pinned)
        let history = Array(store.clips.lazy.filter { !$0.pinned }.prefix(settings.displayCount))
        // A text-only history looks exactly like CopyClip; once a thumbnail or icon shows, text rows get a blank slot to align.
        let alignTitles = (pinned + history).contains { $0.kind != .text && $0.kind != .url }
        var shortcut = 0
        for clip in pinned {
            menu.addItem(item(for: clip, shortcut: &shortcut, alignTitles: alignTitles))
        }
        if !pinned.isEmpty, !history.isEmpty {
            menu.addItem(.separator())
        }
        for clip in history {
            menu.addItem(item(for: clip, shortcut: &shortcut, alignTitles: alignTitles))
        }
        if store.clips.isEmpty {
            menu.addItem(disabled("No clippings yet"))
        }

        menu.addItem(.separator())
        let deleteAll = action("Delete All History", #selector(deleteAllHistory))
        deleteAll.isEnabled = store.clips.contains { !$0.pinned }
        menu.addItem(deleteAll)
        menu.addItem(.separator())
        menu.addItem(action("Settings…", #selector(showSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(action("Quit ClipKit", #selector(quit), key: "q"))
    }

    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        guard let id = item?.representedObject as? Int64,
              let clip = clipsByID[id],
              let image = images.preview(for: clip)
        else { return preview.hide() }
        preview.show(image)
    }

    func menuDidClose(_ menu: NSMenu) {
        preview.hide()
    }

    // MARK: Items

    private func addStatusItems() {
        if let release = updater.availableRelease {
            menu.addItem(action("New version \(release.version) available…", #selector(showUpdate)))
            menu.addItem(.separator())
        }
        let access = NSPasteboard.general.accessBehavior
        if access == .alwaysDeny || access == .ask {
            menu.addItem(disabled(access == .alwaysDeny ? "Clipboard access is denied" : "Clipboard access requires approval"))
            menu.addItem(action("Allow in System Settings…", #selector(openPrivacySettings)))
            menu.addItem(.separator())
        }
        if !settings.recordHistory {
            menu.addItem(disabled("History recording is off"))
            menu.addItem(.separator())
        }
    }

    private func item(for clip: Clip, shortcut: inout Int, alignTitles: Bool) -> NSMenuItem {
        clipsByID[clip.id] = clip
        let title = Self.truncate(clip.displayTitle)
        let item = NSMenuItem(title: title, action: #selector(selectClip(_:)), keyEquivalent: shortcut < 10 ? "\(shortcut)" : "")
        item.target = self
        item.representedObject = clip.id
        // Shown as ⌘0–⌘9 like CopyClip, not remapped to the physical key on AZERTY and other layouts.
        item.allowsAutomaticKeyEquivalentLocalization = false
        item.image = images.icon(for: clip) ?? (alignTitles ? ClipImages.spacer : nil)
        // macOS 27 hides menu item images by default; thumbnails and file icons are the point here.
        item.preferredImageVisibility = .visible
        if clip.kind == .file || clip.kind == .files {
            item.toolTip = clip.filePaths.joined(separator: "\n")
        }
        shortcut += 1
        return item
    }

    private func action(_ title: String, _ selector: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        item.target = self
        return item
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private static func truncate(_ title: String) -> String {
        title.count > maxTitleLength ? title.prefix(maxTitleLength - 1) + "…" : title
    }

    // MARK: Actions

    @objc private func selectClip(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? Int64, let clip = clipsByID[id] else { return }
        restorer.restore(clip)
    }

    @objc private func deleteAllHistory() {
        if settings.confirmBeforeDeleting {
            NSApp.activate()
            let alert = NSAlert()
            alert.messageText = "Delete all clipboard history?"
            alert.informativeText = "Pinned clips are kept. This cannot be undone."
            alert.addButton(withTitle: "Delete All")
            alert.addButton(withTitle: "Cancel")
            alert.buttons[0].hasDestructiveAction = true
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        store.deleteHistory()
    }

    @objc private func showSettings() {
        openSettings(nil)
    }

    @objc private func showUpdate() {
        openSettings(.about)
    }

    @objc private func openPrivacySettings() {
        let pane = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Pasteboard")!
        let fallback = URL(string: "x-apple.systempreferences:com.apple.preference.security")!
        if !NSWorkspace.shared.open(pane) {
            NSWorkspace.shared.open(fallback)
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
