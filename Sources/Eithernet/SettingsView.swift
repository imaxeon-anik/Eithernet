import SwiftUI

struct SettingsView: View {
    @ObservedObject var networkManager: NetworkInterfaceManager
    @ObservedObject var launchState: SettingsLaunchState
    @ObservedObject var updater: AppUpdater

    static let size = CGSize(width: 400, height: 480)

    var body: some View {
        Form {
            Section("General") {
                Toggle("Launch at Login", isOn: launchAtLoginBinding)
                if LaunchAtLogin.needsApproval {
                    Text("Pending approval in System Settings → General → Login Items.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Open Login Items…") {
                        LaunchAtLogin.openLoginItemsSettings()
                    }
                }
                if let launchAtLoginMessage = launchState.launchAtLoginMessage {
                    Text(launchAtLoginMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Updates") {
                if updater.isEnabled {
                    Toggle("Check for updates automatically", isOn: automaticChecksBinding)
                    Toggle("Download and install updates automatically", isOn: automaticDownloadsBinding)
                        .disabled(!updater.automaticallyChecksForUpdates || !updater.allowsAutomaticUpdates)
                    LabeledContent("Last checked", value: lastCheckedText)
                    HStack {
                        Spacer()
                        Button("Check for Updates…") {
                            updater.checkForUpdates()
                        }
                        .disabled(!updater.canCheckForUpdates)
                    }
                } else {
                    Text("Automatic updates are turned off in this build. Release builds from GitHub include them.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Wired") {
                if networkManager.wiredInterfaces.isEmpty {
                    Text("None found")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(networkManager.wiredInterfaces) { interface in
                        LabeledContent(interface.name, value: statusText(for: interface))
                    }
                }
            }

            Section("Wireless") {
                if networkManager.wirelessInterfaces.isEmpty {
                    Text("None found")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(networkManager.wirelessInterfaces) { interface in
                        LabeledContent(interface.name, value: statusText(for: interface))
                    }
                }
            }

            Section("About") {
                LabeledContent("App", value: "Eithernet")
                LabeledContent("Version", value: AppUpdater.versionDescription)
                Text("Toggle interfaces and join Wi‑Fi networks from the menu bar. Location access is required to list nearby networks.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: Self.size.width, height: Self.size.height)
        .onAppear {
            launchState.syncFromSystem()
            networkManager.refresh()
        }
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { launchState.launchAtLogin },
            set: { newValue in
                do {
                    try LaunchAtLogin.setEnabled(newValue)
                    launchState.launchAtLogin = LaunchAtLogin.isEnabled
                    launchState.launchAtLoginMessage = LaunchAtLogin.needsApproval
                        ? "Turned on — approve Eithernet under Login Items if prompted."
                        : nil
                } catch {
                    launchState.launchAtLogin = LaunchAtLogin.isEnabled
                    launchState.launchAtLoginMessage = error.localizedDescription
                }
            }
        )
    }

    private var automaticChecksBinding: Binding<Bool> {
        Binding(
            get: { updater.automaticallyChecksForUpdates },
            set: { updater.setAutomaticallyChecksForUpdates($0) }
        )
    }

    private var automaticDownloadsBinding: Binding<Bool> {
        Binding(
            get: { updater.automaticallyChecksForUpdates && updater.automaticallyDownloadsUpdates },
            set: { updater.setAutomaticallyDownloadsUpdates($0) }
        )
    }

    private var lastCheckedText: String {
        guard let date = updater.lastUpdateCheckDate else { return "Never" }
        return date.formatted(.relative(presentation: .named))
    }

    private func statusText(for interface: NetworkInterface) -> String {
        let power = interface.isEnabled ? "On" : "Off"
        return "\(power) · \(interface.device)"
    }
}
