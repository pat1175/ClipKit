import ServiceManagement
import SwiftUI

struct GeneralView: View {
    @Bindable var settings: AppSettings
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var loginError: String?

    var body: some View {
        Form {
            Section("Clippings") {
                numberRow("Remember", value: $settings.rememberCount, range: AppSettings.rememberRange, unit: "clippings")
                numberRow("Display", value: $settings.displayCount, range: AppSettings.displayRange, unit: "clippings")
                numberRow("Storage limit", value: $settings.storageLimitGB, range: AppSettings.storageRange, unit: "GB")
            }

            Section {
                Toggle("Record clipboard history", isOn: $settings.recordHistory)
                Toggle("Text and links", isOn: $settings.saveText)
                    .disabled(!settings.recordHistory)
                Toggle("Images and screenshots", isOn: $settings.saveImages)
                    .disabled(!settings.recordHistory)
                Toggle("Files and documents", isOn: $settings.saveFiles)
                    .disabled(!settings.recordHistory)
            } header: {
                Text("Recording")
            } footer: {
                Text("Content marked as confidential by password managers is never recorded.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Options") {
                Toggle("Start ClipKit at login", isOn: Binding(get: { loginStatus == .enabled }, set: setLaunchAtLogin))
                if loginStatus == .requiresApproval {
                    HStack {
                        Text("Approve ClipKit in Login Items to finish.")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                    }
                }
                if let loginError {
                    Text(loginError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                Toggle("Open the menu with a keyboard shortcut", isOn: $settings.hotKeyEnabled)
                Picker("Shortcut", selection: $settings.hotKey) {
                    ForEach(HotKeyChoice.allCases) { Text($0.label).tag($0) }
                }
                .disabled(!settings.hotKeyEnabled)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { loginStatus = SMAppService.mainApp.status }
    }

    private func numberRow(_ label: String, value: Binding<Int>, range: ClosedRange<Int>, unit: String) -> some View {
        LabeledContent(label) {
            HStack(spacing: 6) {
                TextField(label, value: Binding(get: { value.wrappedValue }, set: { value.wrappedValue = $0.clamped(to: range) }),
                          format: .number.grouping(.never))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 64)
                Text(unit)
                    .foregroundStyle(.secondary)
                    .frame(width: 64, alignment: .leading)
            }
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        loginStatus = SMAppService.mainApp.status
    }
}
