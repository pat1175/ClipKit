import AppKit
import ServiceManagement

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings()
    private let updater = Updater()
    private var store: ClipStore!
    private var watcher: PasteboardWatcher!
    private var menuController: MenuController!
    private var hotKey: GlobalHotKey!
    private var settingsWindow: SettingsWindowController?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let blobs = try BlobStore()
            store = try ClipStore(databaseURL: BlobStore.applicationSupport.appendingPathComponent("history.sqlite"), blobs: blobs)
        } catch {
            NSApp.activate()
            let alert = NSAlert()
            alert.messageText = "ClipKit cannot open its history"
            alert.informativeText = "\(error)"
            alert.runModal()
            NSApp.terminate(nil)
            return
        }

        let capture = ClipCapture(store: store, settings: settings)
        watcher = PasteboardWatcher { capture.capture($0) }
        let images = ClipImages(blobs: store.blobs)
        menuController = MenuController(
            store: store, settings: settings, images: images,
            restorer: Restorer(store: store, watcher: watcher),
            updater: updater,
            openSettings: { [unowned self] tab in self.showSettings(tab, images: images) })
        hotKey = GlobalHotKey { [unowned self] in self.menuController.open() }

        settings.onLimitsChanged = { [unowned self] in store.purge(limits: settings.limits) }
        settings.onHotKeyChanged = { [unowned self] in registerHotKey() }
        registerHotKey()
        store.purge(limits: settings.limits)

        NSApp.mainMenu = Self.makeMainMenu()
        enableLaunchAtLoginOnFirstRun()
        watcher.start()
        updater.start()
    }

    private func registerHotKey() {
        hotKey.register(settings.hotKeyEnabled ? settings.hotKey : nil)
    }

    private func showSettings(_ tab: SettingsWindowController.Tab?, images: ClipImages) {
        if settingsWindow == nil {
            settingsWindow = SettingsWindowController(store: store, settings: settings, images: images, updater: updater)
        }
        settingsWindow?.show(tab)
    }

    /// Launch at login is on by default; afterwards the user's choice in Settings is left alone.
    private func enableLaunchAtLoginOnFirstRun() {
        guard !settings.loginItemConfigured else { return }
        settings.loginItemConfigured = true
        do {
            try SMAppService.mainApp.register()
        } catch {
            NSLog("ClipKit: could not register login item: \(error)")
        }
    }

    /// Menu-bar-only apps show no main menu, but its key equivalents still drive
    /// copy/paste in text fields and ⌘W in the Settings window.
    private static func makeMainMenu() -> NSMenu {
        let main = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit ClipKit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(withTitle: "ClipKit", action: nil, keyEquivalent: "").submenu = appMenu

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        main.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit

        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        main.addItem(withTitle: "Window", action: nil, keyEquivalent: "").submenu = window

        return main
    }
}
