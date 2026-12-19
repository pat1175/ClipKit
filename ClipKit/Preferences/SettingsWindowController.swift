import AppKit
import SwiftUI

/// Classic toolbar-tabbed settings window (General, Ignored Apps, Clips Management, About), each tab a SwiftUI view.
@MainActor
final class SettingsWindowController: NSWindowController {
    enum Tab: Int {
        case general, ignoredApps, clipsManagement, about
    }

    private let tabs: NSTabViewController

    init(store: ClipStore, settings: AppSettings, images: ClipImages, updater: Updater) {
        let tabs = NSTabViewController()
        self.tabs = tabs
        tabs.tabStyle = .toolbar
        tabs.canPropagateSelectedChildViewControllerTitle = false
        Self.addTab(to: tabs, "General", symbol: "gearshape", GeneralView(settings: settings))
        Self.addTab(to: tabs, "Ignored Apps", symbol: "eye.slash", IgnoredAppsView(settings: settings))
        Self.addTab(to: tabs, "Clips Management", symbol: "list.clipboard",
                    ClipsManagementView(store: store, settings: settings, images: images))
        Self.addTab(to: tabs, "About", symbol: "info.circle", AboutView(updater: updater))

        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.title = "ClipKit Settings"
        window.isReleasedWhenClosed = false
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(_ tab: Tab? = nil) {
        guard let window else { return }
        if let tab {
            tabs.selectedTabViewItemIndex = tab.rawValue
        }
        if !window.isVisible { window.center() }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // Activation is cooperative since macOS 14 and may be declined; the window must still come forward.
        window.orderFrontRegardless()
    }

    private static func addTab(to tabs: NSTabViewController, _ label: String, symbol: String, _ view: some View) {
        let host = NSHostingController(rootView: view)
        host.sizingOptions = .preferredContentSize
        let item = NSTabViewItem(viewController: host)
        item.label = label
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        tabs.addTabViewItem(item)
    }
}
