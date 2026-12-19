import SwiftUI

struct AboutView: View {
    static let repositoryURL = URL(string: "https://github.com/pat1175/ClipKit")!

    @Bindable var updater: Updater

    private var version: String {
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "Version \(Updater.currentVersion) (\(build))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 24) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 128, height: 128)
                VStack(alignment: .leading, spacing: 6) {
                    Text("ClipKit")
                        .font(.largeTitle.bold())
                    Text(version)
                        .foregroundStyle(.secondary)
                    Text("A lightweight, native macOS clipboard manager for text, images and files.")
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                    Text("Open source under the MIT License. No accounts, no telemetry.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Link("github.com/pat1175/ClipKit", destination: Self.repositoryURL)
                        .padding(.top, 4)
                }
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        updateStatus
                        Spacer()
                        updateButton
                    }
                    Toggle("Check for updates automatically", isOn: $updater.automaticChecks)
                }
                .padding(6)
            }
        }
        .padding(28)
        .frame(width: 480)
    }

    @ViewBuilder
    private var updateStatus: some View {
        switch updater.status {
        case .idle:
            Text("Check GitHub for a newer version.")
                .foregroundStyle(.secondary)
        case .checking:
            ProgressView().controlSize(.small)
            Text("Checking for updates…")
        case .upToDate:
            Label("ClipKit is up to date.", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.secondary)
        case .available(let release):
            Label("New version \(release.version) available", systemImage: "arrow.down.circle.fill")
                .foregroundStyle(.tint)
            Link("What's new", destination: release.pageURL)
                .font(.footnote)
        case .installing(let release):
            ProgressView().controlSize(.small)
            Text("Installing \(release.version)…")
        case .failed(let message, _):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var updateButton: some View {
        switch updater.status {
        case .available:
            Button("Update") { Task { await updater.install() } }
                .buttonStyle(.borderedProminent)
        case .failed(_, let release?):
            Button("Download…") { NSWorkspace.shared.open(release.pageURL) }
        case .checking, .installing:
            EmptyView()
        default:
            Button("Check for Updates") { Task { await updater.check(userInitiated: true) } }
        }
    }
}
