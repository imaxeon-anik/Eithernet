import SwiftUI

@main
struct EithernetApp: App {
    @StateObject private var networkManager = NetworkInterfaceManager()
    @StateObject private var wifiManager = WiFiManager()
    @StateObject private var panelState = MenuBarPanelState()
    @StateObject private var settingsLaunchState = SettingsLaunchState()
    @StateObject private var updater = AppUpdater()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(
                networkManager: networkManager,
                wifiManager: wifiManager,
                panelState: panelState,
                launchState: settingsLaunchState,
                updater: updater
            )
        } label: {
            MenuBarLabelView(networkManager: networkManager)
        }
        .menuBarExtraStyle(.window)
    }
}
