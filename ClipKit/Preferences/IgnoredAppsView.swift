import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct InstalledApp: Identifiable, Hashable, Sendable {
    let id: String  // bundle identifier
    let name: String
    let path: String
}

enum InstalledAppScanner {
    private static let roots = [
        "/Applications",
        "/System/Applications",
        NSHomeDirectory() + "/Applications",
    ]
    private static let extras = ["/System/Library/CoreServices/Finder.app"]

    /// Real apps only (no extensions or agents), one entry per bundle identifier, sorted by name.
    static func scan(adding customPaths: [String]) -> [InstalledApp] {
        var paths = extras + customPaths
        for root in roots {
            collectApps(in: URL(fileURLWithPath: root), depth: 0, into: &paths)
        }
        var seen = Set<String>()
        let ownID = Bundle.main.bundleIdentifier
        return paths.compactMap(app(at:))
            .filter { $0.id != ownID && seen.insert($0.id).inserted }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func app(at path: String) -> InstalledApp? {
        guard let id = Bundle(path: path)?.bundleIdentifier else { return nil }
        var name = FileManager.default.displayName(atPath: path)
        if name.hasSuffix(".app") { name.removeLast(4) }
        return InstalledApp(id: id, name: name, path: path)
    }

    /// Recurses into plain folders (e.g. /Applications/Utilities) but not into app bundles.
    private static func collectApps(in directory: URL, depth: Int, into paths: inout [String]) {
        let entries = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        for entry in entries {
            if entry.pathExtension == "app" {
                paths.append(entry.path)
            } else if depth < 2, (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                collectApps(in: entry, depth: depth + 1, into: &paths)
            }
        }
    }
}

struct IgnoredAppsView: View {
    @Bindable var settings: AppSettings
    @State private var apps: [InstalledApp] = []
    @State private var filter = ""
    @State private var loading = true

    private var visibleApps: [InstalledApp] {
        filter.isEmpty ? apps : apps.filter { $0.name.localizedCaseInsensitiveContains(filter) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Clipboard changes made in checked apps are not recorded.")
                .foregroundStyle(.secondary)
            TextField("Filter", text: $filter)
                .textFieldStyle(.roundedBorder)
            // Built once the scan is done: swapping an empty table's rows mid-layout makes NSTableView warn about reentrancy.
            if loading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                appList
            }
            HStack {
                Button("Add App…", action: addApp)
                Spacer()
                Text("\(settings.ignoredBundleIDs.count) ignored")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(width: 480, height: 460)
        .task { await reload() }
    }

    private var appList: some View {
        List(visibleApps) { app in
            Toggle(isOn: ignoredBinding(app.id)) {
                HStack(spacing: 8) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                        .resizable()
                        .frame(width: 20, height: 20)
                    Text(app.name)
                }
            }
            .toggleStyle(.checkbox)
        }
        .listStyle(.bordered)
        .alternatingRowBackgrounds()
    }

    private func ignoredBinding(_ id: String) -> Binding<Bool> {
        Binding(
            get: { settings.ignoredBundleIDs.contains(id) },
            set: { ignored in
                if ignored { settings.ignoredBundleIDs.insert(id) } else { settings.ignoredBundleIDs.remove(id) }
            })
    }

    private func reload() async {
        let custom = settings.customAppPaths
        apps = await Task.detached(priority: .userInitiated) { InstalledAppScanner.scan(adding: custom) }.value
        loading = false
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Ignore"
        guard panel.runModal() == .OK, let url = panel.url, let app = InstalledAppScanner.app(at: url.path) else { return }
        if !apps.contains(where: { $0.id == app.id }) {
            settings.customAppPaths.append(app.path)
            apps.append(app)
            apps.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
        settings.ignoredBundleIDs.insert(app.id)
        filter = ""
    }
}
