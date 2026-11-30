# Eithernet

macOS menu bar app to toggle **Ethernet / Wi‑Fi**, join networks, and see your current SSID + IP — from the tray.

<p align="center">
  <img src="docs/screenshots/menu-both-on.png" alt="Eithernet menu bar panel — wired and wireless controls" width="360" />
</p>

<p align="center">
  <img src="docs/screenshots/tray-states.png" alt="Menu bar icon states: wired, wireless, both, and off" width="480" />
</p>

<p align="center"><sub>Tray icon states — Wired · Wireless · Both · Off</sub></p>

## Install

Eithernet is free and open source (MIT). Releases are **unsigned** and **not notarized** — macOS Gatekeeper will warn on first open. That is expected for now.

### From GitHub Releases

1. Download `Eithernet-*.dmg` from [Releases](https://github.com/imaxeon-anik/Eithernet/releases).
2. Open the DMG and drag **Eithernet** into **Applications**.
3. First launch: right-click the app → **Open** → **Open**.  
   Or: System Settings → Privacy & Security → **Open Anyway**.
4. If macOS still blocks it:

```bash
xattr -cr /Applications/Eithernet.app
```

Then open the app again (right-click → Open if needed).

### Homebrew

```bash
brew tap imaxeon-anik/eithernet
brew install --cask eithernet
```

Tap: [imaxeon-anik/homebrew-eithernet](https://github.com/imaxeon-anik/homebrew-eithernet). Gatekeeper steps above still apply — Homebrew does not notarize the app.

Eithernet updates itself (see [Updates](#updates)), so `brew upgrade` skips it by default. Use `brew upgrade --greedy` if you'd rather Homebrew handle upgrades.

### Updates

Eithernet uses [Sparkle](https://sparkle-project.org) to update itself. On the second launch it asks whether to check for updates automatically. When a new version is found in the background, the menu bar panel shows **Eithernet x.y is available** — click it to see what's new and install. You can also use **Eithernet Settings… → Check for Updates…**, and turn automatic checks or automatic installs on or off there.

Every update is signed, and the app refuses any download whose signature doesn't match. Versions before Sparkle support (1.3.0 and earlier) need one manual download to get it.

### Privacy

- No telemetry or analytics.
- Update checks download a small file (`appcast.xml`) from GitHub Releases; no information about your Mac is sent. Turn them off in **Eithernet Settings…**.
- Runs entirely on your Mac.
- **Location** is requested only so macOS allows nearby Wi‑Fi scans (Apple’s privacy rule) — the app does not track you.

## Requirements

- macOS 14+
- Permission to change network settings (macOS may prompt; some actions need admin)
- **Location** permission to list nearby Wi‑Fi networks
- Xcode / Swift 6 toolchain (only if building from source)

## Build & run

```bash
cd ~/Documents/GitHub/Eithernet
swift build
swift run
```

## Package as a menu-bar `.app`

```bash
./scripts/package-app.sh
open dist/Eithernet.app
```

Icons are generated (SF Symbols–like menu-bar templates + app icon):

```bash
./scripts/generate-icons.swift
```

Outputs: `Sources/Eithernet/Resources/menubar-*.png` and `Resources/AppIcon.icns`.

## Package a `.dmg`

```bash
VERSION=1.0.0 ./scripts/package-dmg.sh
open dist/Eithernet-1.0.0.dmg
```

Optional overrides:

```bash
VERSION=1.0.0 BUILD=12 ./scripts/package-dmg.sh
```

`LSUIElement` is set so the app stays in the menu bar (no Dock icon).

## Release (GitHub Actions)

Push a version tag to build a DMG on `macos-15` and attach it to a GitHub Release:

```bash
git tag v1.0.0
git push origin v1.0.0
```

The workflow lives at `.github/workflows/release.yml`. Builds are unsigned; see [Install](#install) for Gatekeeper steps.

The workflow also signs the DMG for Sparkle and uploads `appcast.xml` next to it. Installed apps read the feed from `https://github.com/imaxeon-anik/Eithernet/releases/latest/download/appcast.xml`, so publish releases as normal (not draft or pre-release) releases.

### Sparkle signing key (one-time setup)

Updates are signed with an EdDSA key pair. The public key is built into the app; the private key signs each release.

1. Build once (`swift build`) so Sparkle's tools are downloaded, then generate a key. The private key is saved in your login Keychain and the public key is printed:

   ```bash
   "$(find .build/artifacts -type f -path '*/bin/generate_keys' | head -n 1)"
   ```

2. Save the printed public key to `Resources/sparkle-public-ed-key.txt` and commit it.
3. Export the private key and add the file's contents as the repository secret `SPARKLE_PRIVATE_KEY` (Settings → Secrets and variables → Actions), then delete the exported file:

   ```bash
   "$(find .build/artifacts -type f -path '*/bin/generate_keys' | head -n 1)" -x sparkle-private-key.txt
   ```

Back up the private key somewhere safe. If it's lost, installed copies can't receive updates. The release workflow fails if the secret or public key file is missing.

`CFBundleVersion` is the workflow run number. Sparkle compares it to decide what's newer, so always release from this workflow.

## Usage

1. Click the Eithernet icon in the menu bar (tray icon: wired, wireless, both, or off).
2. Under **Wired**, toggle any Ethernet / LAN adapters.
3. Under **Wireless**, toggle Wi‑Fi power and tap a network name to join it.
4. On the **connected** network row, tap **ⓘ** for details: **auto‑join** and **Forget This Network**.
5. Check the header for connected SSID and IPv4.
6. Use **Wi‑Fi Settings…** or **Eithernet Settings…** for system Wi‑Fi prefs and app options (including Launch at Login).
7. Use **Refresh** (↻) to rescan interfaces and nearby SSIDs.
8. When an update is available, click **Eithernet x.y is available** in the panel to install it.

## Launch at Login

From the menu bar panel: **Eithernet Settings…** → enable **Launch at Login**.

Or manually: System Settings → General → Login Items → add `Eithernet.app`.

macOS may ask you to approve the item under Login Items the first time.

## Notes

- Interface power uses `/usr/sbin/networksetup`; Wi‑Fi join uses CoreWLAN.
- Listing nearby networks requires **Location** permission (macOS privacy rule for Wi‑Fi scans).
- Wired detection looks for hardware ports named like Ethernet / LAN.
- Disabling a service may require elevated privileges depending on your Mac’s configuration.
- Launch at Login uses `SMAppService` and works from the packaged `.app` (not `swift run` debug builds).

## License

MIT — see [LICENSE](LICENSE).
