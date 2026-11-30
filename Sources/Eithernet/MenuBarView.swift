import AppKit
import SwiftUI

struct MenuBarView: View {
    @ObservedObject var networkManager: NetworkInterfaceManager
    @ObservedObject var wifiManager: WiFiManager
    @ObservedObject var panelState: MenuBarPanelState
    @ObservedObject var launchState: SettingsLaunchState
    @ObservedObject var updater: AppUpdater

    private let panelWidth: CGFloat = 320
    private let networkListHeight: CGFloat = 200

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    sectionLabel("Wired")
                    interfaceList(networkManager.wiredInterfaces)
                }
            }

            if panelState.networkDetailSSID != nil {
                networkDetailBackButton
            }

            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        sectionLabel("Wireless")
                        Spacer()
                        if let wifi = networkManager.wirelessInterfaces.first {
                            Toggle(
                                "Wi‑Fi",
                                isOn: Binding(
                                    get: {
                                        networkManager.interfaces
                                            .first(where: { $0.id == wifi.id })?
                                            .isEnabled ?? wifi.isEnabled
                                    },
                                    set: { enabled in
                                        networkManager.setInterfaceEnabled(wifi, enabled: enabled)
                                        wifiManager.scheduleDeferredPanelRefreshIfVisible(
                                            panelState.isMenuPanelVisible
                                        )
                                    }
                                )
                            )
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                            .help("Turn Wi‑Fi radio on/off")
                        }
                    }

                    if wifiManager.locationDenied {
                        Text("Allow Location access to list nearby networks.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("Open System Settings") {
                            if let url = URL(
                                string:
                                    "x-apple.systempreferences:com.apple.preference.security?Privacy_Location"
                            ) {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else if let ssid = wifiManager.pendingPasswordSSID {
                        passwordPanel(for: ssid)
                    } else if let ssid = panelState.networkDetailSSID {
                        networkDetailPanel(for: ssid)
                    } else {
                        networksList
                    }
                }
            }

            if let message = networkManager.statusMessage ?? wifiManager.statusMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .textSelection(.enabled)
            }

            if let version = updater.pendingUpdateVersion {
                Button {
                    updater.checkForUpdates()
                } label: {
                    updateAvailableCell(version: version)
                }
                .buttonStyle(.plain)
                .help("Show what’s new in Eithernet \(version) and install it")
            }

            HStack(spacing: 8) {
                Button(action: openWiFiSettings) {
                    settingsCell(title: "Wi‑Fi Settings…", systemImage: "wifi")
                }
                .buttonStyle(.plain)

                Button(action: openEithernetSettings) {
                    settingsCell(title: "Eithernet Settings…", systemImage: "gearshape")
                }
                .buttonStyle(.plain)
                .keyboardShortcut(",")
                .help("Eithernet Settings")
            }

            HStack(spacing: 8) {
                Button {
                    Task { await refreshInterfacesAndPanelNetworks() }
                } label: {
                    footerLabel(
                        title: "Refresh",
                        systemImage: "arrow.clockwise",
                        shortcut: "⌘R"
                    )
                }
                .buttonStyle(PanelFooterButtonStyle())
                .keyboardShortcut("r")
                .help("Rescan networks and interfaces")

                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    footerLabel(title: "Quit", systemImage: "power", shortcut: "⌘Q")
                }
                .buttonStyle(PanelFooterButtonStyle(hoverTint: Color(nsColor: .systemRed)))
                .keyboardShortcut("q")
                .help("Quit Eithernet")
            }
        }
        .padding(14)
        .frame(width: panelWidth)
        .fixedSize(horizontal: false, vertical: true)
        .background(GlassBackdrop())
        .compositingGroup()
        .clipShape(RoundedRectangle(cornerRadius: MenuBarPanelMetrics.cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MenuBarPanelMetrics.cornerRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.20), lineWidth: 0.8)
        )
        .background(MenuBarPanelWindowRounding(layoutGeneration: panelChromeLayoutToken))
        .background(PanelOpenObserver { panelOpened() })
        .onChange(of: wifiManager.currentSSID) { _, newSSID in
            guard let detail = panelState.networkDetailSSID else { return }
            if detail != newSSID {
                panelState.ssidPendingForget = nil
                panelState.networkDetailSSID = nil
            }
        }
        .onChange(of: panelState.networkDetailSSID) { _, newDetail in
            if newDetail != panelState.ssidPendingForget {
                panelState.ssidPendingForget = nil
            }
        }
        .onChange(of: wifiManager.isUpdatingAutoJoin) { _, updating in
            if !updating {
                panelState.syncDetailAutoJoin(from: wifiManager)
            }
        }
        .onChange(of: wifiManager.currentAutoJoinEnabled) { _, _ in
            if panelState.networkDetailSSID != nil {
                panelState.syncDetailAutoJoin(from: wifiManager)
            }
        }
        .onAppear {
            // MenuBarExtra windows dismiss easily if the app isn’t active.
            NSApp.activate(ignoringOtherApps: true)
            panelState.isMenuPanelVisible = true
            panelOpened()
        }
        .onDisappear {
            panelState.isMenuPanelVisible = false
            panelState.ssidPendingForget = nil
        }
    }

    /// Refreshes wired interfaces and rescans Wi‑Fi each time the panel opens (like the system Wi‑Fi
    /// menu). Both `onAppear` and the window-key observer call this, so collapse near-duplicates, and
    /// leave an in-progress join alone so its status isn't overwritten.
    private func panelOpened() {
        panelState.isMenuPanelVisible = true
        let now = Date()
        if let last = panelState.lastOpenRefresh, now.timeIntervalSince(last) < 1 { return }
        guard !wifiManager.isConnecting else { return }
        panelState.lastOpenRefresh = now
        Task { await refreshInterfacesAndPanelNetworks() }
    }

    private func refreshInterfacesAndPanelNetworks() async {
        await networkManager.refresh()
        await wifiManager.refreshNetworksForPanel(wifiRadioOn: WiFiManager.wiFiRadioOn())
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: networkManager.menuBarIcon.nsImage)
                .renderingMode(.template)
                .foregroundStyle(.primary)
                .frame(
                    width: networkManager.menuBarIcon.traySize.width,
                    height: networkManager.menuBarIcon.traySize.height
                )

            VStack(alignment: .leading, spacing: 1) {
                Text("Eithernet")
                    .font(.system(.headline, design: .rounded))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if wifiManager.isScanning || wifiManager.isConnecting || wifiManager.isForgetting
                || wifiManager.isUpdatingAutoJoin || networkManager.isBusy
            {
                ProgressView()
                    .controlSize(.small)
            }
        }
    }

    /// Changes when panel height / mode changes so AppKit window rounding re-syncs with SwiftUI clip.
    private var panelChromeLayoutToken: Int {
        var hasher = Hasher()
        hasher.combine(panelState.networkDetailSSID)
        hasher.combine(panelState.ssidPendingForget)
        hasher.combine(wifiManager.pendingPasswordSSID)
        hasher.combine(wifiManager.networks.count)
        hasher.combine(wifiManager.locationDenied)
        hasher.combine(wifiManager.isScanning)
        hasher.combine(networkManager.statusMessage)
        hasher.combine(wifiManager.statusMessage)
        hasher.combine(updater.pendingUpdateVersion)
        return hasher.finalize()
    }

    private var subtitle: String {
        if let ssid = wifiManager.pendingPasswordSSID {
            return "Password for \(ssid)"
        }
        if let ssid = panelState.networkDetailSSID {
            return "Details for \(ssid)"
        }
        if let ssid = wifiManager.currentSSID, !ssid.isEmpty {
            if let ip = wifiManager.currentIPv4 {
                return "Connected to \(ssid) · \(ip)"
            }
            return "Connected to \(ssid)"
        }
        if networkManager.wiredInterfaces.contains(where: \.isEnabled) {
            if let ip = networkManager.primaryWiredIPv4 {
                return "Wired · \(ip)"
            }
            return "Wired active"
        }
        return "Choose a network"
    }

    @ViewBuilder
    private var networksList: some View {
        if !WiFiManager.wiFiRadioOn() {
            Text("Turn Wi‑Fi on to see networks.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, minHeight: networkListHeight, alignment: .topLeading)
        } else if wifiManager.networks.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                if wifiManager.isScanning {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Scanning for networks…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else if !wifiManager.canScanForNetworks {
                    Text("Waiting for Location permission to scan…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("No networks found")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, minHeight: networkListHeight, alignment: .topLeading)
        } else {
            // Fixed height is required — ScrollView collapses inside VStack/MenuBarExtra otherwise.
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(wifiManager.networks.prefix(16)) { network in
                        networkListRow(network)
                    }
                }
                .padding(.trailing, 2)
            }
            .scrollIndicators(.visible)
            .frame(height: networkListHeight)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private var networkRowInteractionDisabled: Bool {
        wifiManager.isConnecting || wifiManager.isForgetting || wifiManager.isUpdatingAutoJoin
    }

    /// `.destructive` + plain often renders as primary text on the glass panel.
    private var forgetNetworkLabelColor: Color {
        networkRowInteractionDisabled
            ? Color(nsColor: .systemRed).opacity(0.45)
            : Color(nsColor: .systemRed)
    }

    @ViewBuilder
    private func networkListRow(_ network: WiFiNetwork) -> some View {
        HStack(spacing: 4) {
            Button {
                wifiManager.connect(to: network)
            } label: {
                networkRow(network)
            }
            .buttonStyle(.plain)
            // Don't `.disabled` the current row: SwiftUI dims disabled content, making the active network look inactive.
            .allowsHitTesting(!network.isCurrent)
            .disabled(networkRowInteractionDisabled)

            if network.isCurrent {
                Button {
                    panelState.openNetworkDetail(ssid: network.ssid, wifi: wifiManager)
                } label: {
                    Image(systemName: "info.circle")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Network details")
                .disabled(networkRowInteractionDisabled)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(network.isCurrent ? Color.accentColor.opacity(0.14) : .clear)
        )
    }

    private var networkDetailBackButton: some View {
        Button {
            panelState.ssidPendingForget = nil
            panelState.networkDetailSSID = nil
        } label: {
            HStack(spacing: 2) {
                Image(systemName: "chevron.left")
                    .font(.subheadline.weight(.semibold))
                Text("Back")
                    .font(.subheadline)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color(nsColor: .linkColor))
        .keyboardShortcut(.cancelAction)
        .padding(.leading, 2)
    }

    private func networkDetailPanel(for ssid: String) -> some View {
        let isSaved = wifiManager.currentAutoJoinEnabled != nil

        return VStack(alignment: .leading, spacing: 10) {
            Text("“\(ssid)”")
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)

            if isSaved {
                Toggle(isOn: detailAutoJoinBinding(for: ssid)) {
                    Text("Automatically join this network")
                        .font(.callout)
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(networkRowInteractionDisabled)

                Divider()
                    .padding(.vertical, 2)

                if panelState.ssidPendingForget == ssid {
                    forgetNetworkConfirmation(for: ssid)
                } else {
                    Button(role: .destructive) {
                        panelState.ssidPendingForget = ssid
                    } label: {
                        Text("Forget This Network")
                            .font(.callout)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 7)
                            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(forgetNetworkLabelColor)
                    .disabled(networkRowInteractionDisabled)
                    .accessibilityHint(
                        "Removes this network from saved networks and deletes the stored password"
                    )
                }
            } else {
                Text("This network isn’t saved on your Mac. Joining with a password will add it to saved networks.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: networkListHeight, alignment: .topLeading)
        .onAppear {
            panelState.syncDetailAutoJoin(from: wifiManager)
        }
    }

    private func detailAutoJoinBinding(for ssid: String) -> Binding<Bool> {
        Binding(
            get: { panelState.detailAutoJoinEnabled },
            set: { newValue in
                guard newValue != panelState.detailAutoJoinEnabled else { return }
                panelState.detailAutoJoinEnabled = newValue
                wifiManager.setAutoJoin(newValue, for: ssid)
            }
        )
    }

    private func passwordPanel(for ssid: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Join “\(ssid)”")
                .font(.subheadline.weight(.semibold))
            SecureField("Password", text: $panelState.password)
                .textFieldStyle(.roundedBorder)
                .onSubmit(submitPassword)
            HStack {
                Button("Cancel") {
                    wifiManager.cancelPasswordPrompt()
                    panelState.password = ""
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Button("Join") {
                    submitPassword()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(panelState.password.isEmpty || wifiManager.isConnecting)
                .keyboardShortcut(.defaultAction)
            }
        }
        .frame(maxWidth: .infinity, minHeight: networkListHeight, alignment: .topLeading)
    }

    private func networkRow(_ network: WiFiNetwork) -> some View {
        HStack(spacing: 8) {
            Image(systemName: network.isCurrent ? "checkmark.circle.fill" : "wifi")
                .foregroundStyle(network.isCurrent ? Color.accentColor : .secondary)
                .frame(width: 16)

            Text(network.ssid)
                .lineLimit(1)
                .fontWeight(network.isCurrent ? .semibold : .regular)
                .foregroundStyle(.primary)

            Spacer(minLength: 4)

            if network.isSecure {
                Image(systemName: "lock.fill")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            signalIcon(bars: network.signalBars)
                .foregroundStyle(.secondary)
        }
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func signalIcon(bars: Int) -> some View {
        Image(systemName: {
            switch bars {
            case 3: return "wifi"
            case 2: return "wifi"
            case 1: return "wifi.exclamationmark"
            default: return "wifi.slash"
            }
        }())
        .font(.caption)
        .opacity(bars == 0 ? 0.45 : bars == 1 ? 0.65 : 1)
    }

    @ViewBuilder
    private func sectionLabel(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .tracking(0.4)
    }

    @ViewBuilder
    private func interfaceList(_ items: [NetworkInterface]) -> some View {
        if items.isEmpty {
            Text("None found")
                .font(.callout)
                .foregroundStyle(.tertiary)
        } else {
            ForEach(items) { interface in
                Toggle(
                    interface.name,
                    isOn: Binding(
                        get: {
                            networkManager.interfaces.first(where: { $0.id == interface.id })?.isEnabled
                                ?? interface.isEnabled
                        },
                        set: { networkManager.setInterfaceEnabled(interface, enabled: $0) }
                    )
                )
                .toggleStyle(.switch)
                .controlSize(.small)
            }
        }
    }

    private func submitPassword() {
        let value = panelState.password
        panelState.password = ""
        wifiManager.connectWithPassword(value)
    }

    private func forgetNetworkConfirmation(for ssid: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Forget this network?")
                .font(.callout.weight(.semibold))
            Text(
                "Removes “\(ssid)” from saved networks and deletes the stored password. You’ll need to enter the password again to rejoin."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button("Cancel") {
                    panelState.ssidPendingForget = nil
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Forget “\(ssid)”") {
                    let device = networkManager.wirelessInterfaces.first?.device
                    wifiManager.forgetNetwork(ssid, device: device)
                    panelState.ssidPendingForget = nil
                    panelState.networkDetailSSID = nil
                }
                .buttonStyle(.borderedProminent)
                .tint(forgetNetworkLabelColor)
                .disabled(networkRowInteractionDisabled)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
    }

    private func openEithernetSettings() {
        SettingsWindowController.shared.show(
            networkManager: networkManager,
            launchState: launchState,
            updater: updater
        )
    }

    private func openWiFiSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.Network-Settings.extension?Wi-Fi",
            "x-apple.systempreferences:com.apple.wifi-settings-extension",
            "x-apple.systempreferences:com.apple.preference.network?Wi-Fi",
        ]
        for candidate in candidates {
            if let url = URL(string: candidate), NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    private func footerLabel(
        title: String,
        systemImage: String,
        shortcut: String
    ) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.caption.weight(.semibold))
                .frame(width: 14)
            Text(title)
                .font(.caption)
            Spacer(minLength: 0)
            Text(shortcut)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    /// Shown when a background check found an update; tinted like the connected-network row.
    private func updateAvailableCell(version: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.caption)
                .foregroundStyle(Color.accentColor)
                .frame(width: 14)
            Text("Eithernet \(version) is available")
                .font(.caption)
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text("Install…")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.accentColor)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.accentColor.opacity(0.14))
        )
    }

    private func settingsCell(title: String, systemImage: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 14)
            Text(title)
                .font(.caption)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 0)
            Image(systemName: "arrow.up.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(0.06))
        )
    }
}

/// Glass pill for the panel footer: matches the settings cells, brightens on hover/press.
private struct PanelFooterButtonStyle: ButtonStyle {
    var hoverTint: Color? = nil

    func makeBody(configuration: Configuration) -> some View {
        FooterButton(configuration: configuration, hoverTint: hoverTint)
    }

    private struct FooterButton: View {
        let configuration: ButtonStyleConfiguration
        let hoverTint: Color?
        // `@State` needs the SwiftUI macro plugin, which the CommandLineTools toolchain lacks; `@StateObject` doesn't.
        @StateObject private var hover = HoverState()
        private var isHovering: Bool { hover.isHovering }
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let tint = isHovering ? hoverTint : nil
            configuration.label
                .foregroundStyle(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.primary))
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 30)
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill((tint ?? .white).opacity(fillOpacity))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(.white.opacity(isHovering ? 0.14 : 0.06), lineWidth: 0.5)
                )
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .opacity(isEnabled ? 1 : 0.45)
                .animation(.easeOut(duration: 0.12), value: isHovering)
                .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
                .onHover { hover.isHovering = $0 }
        }

        private var fillOpacity: Double {
            if configuration.isPressed { return 0.16 }
            return isHovering ? 0.11 : 0.06
        }
    }
}

@MainActor
private final class HoverState: ObservableObject {
    @Published var isHovering = false
}
