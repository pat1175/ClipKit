import SwiftUI

struct AboutView: View {
    static let repositoryURL = URL(string: "https://github.com/pat1175/ClipKit")!

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Version \(short) (\(build))"
    }

    var body: some View {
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
        .padding(28)
        .frame(width: 480)
    }
}
