#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Eithernet"
DIST_DIR="$ROOT_DIR/dist"
APP_DIR="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

# Optional overrides for CI / releases (e.g. VERSION=1.0.0 BUILD=42)
VERSION="${VERSION:-1.0.0}"
VERSION="${VERSION#v}"
BUILD="${BUILD:-1}"

# Sparkle auto-updates. The public EdDSA key comes from $SPARKLE_PUBLIC_ED_KEY or, if unset, from
# Resources/sparkle-public-ed-key.txt (see README → Updates). Without a key, the app is built with
# updates turned off. Set REQUIRE_SPARKLE_KEY=1 (CI releases) to fail instead.
SPARKLE_FEED_URL="${SPARKLE_FEED_URL:-https://github.com/imaxeon-anik/Eithernet/releases/latest/download/appcast.xml}"
SPARKLE_KEY_FILE="$ROOT_DIR/Resources/sparkle-public-ed-key.txt"
if [[ -z "${SPARKLE_PUBLIC_ED_KEY:-}" && -f "$SPARKLE_KEY_FILE" ]]; then
  SPARKLE_PUBLIC_ED_KEY="$(tr -d '[:space:]' < "$SPARKLE_KEY_FILE")"
fi
SPARKLE_PUBLIC_ED_KEY="${SPARKLE_PUBLIC_ED_KEY:-}"
if [[ -z "$SPARKLE_PUBLIC_ED_KEY" ]]; then
  if [[ "${REQUIRE_SPARKLE_KEY:-0}" == "1" ]]; then
    echo "Missing Sparkle public key: set SPARKLE_PUBLIC_ED_KEY or create $SPARKLE_KEY_FILE" >&2
    exit 1
  fi
  echo "warning: no Sparkle public key; building with automatic updates turned off" >&2
fi

cd "$ROOT_DIR"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/$APP_NAME"

ICON_SRC="$ROOT_DIR/Resources/AppIcon.icns"
if [[ ! -f "$ICON_SRC" ]]; then
  echo "Missing app icon: $ICON_SRC" >&2
  exit 1
fi

BIN_DIR="$(dirname "$BIN_PATH")"
RESOURCE_BUNDLE="$BIN_DIR/Eithernet_Eithernet.bundle"
SPARKLE_FRAMEWORK="$BIN_DIR/Sparkle.framework"
FRAMEWORKS_DIR="$CONTENTS_DIR/Frameworks"

if [[ ! -d "$SPARKLE_FRAMEWORK" ]]; then
  echo "Missing $SPARKLE_FRAMEWORK (did swift build resolve the Sparkle package?)" >&2
  exit 1
fi

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR" "$FRAMEWORKS_DIR"
cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"

# Sparkle ships as a framework; `ditto` keeps its symlinks and code signature intact.
ditto "$SPARKLE_FRAMEWORK" "$FRAMEWORKS_DIR/Sparkle.framework"
if ! otool -l "$MACOS_DIR/$APP_NAME" | grep -q "@executable_path/../Frameworks"; then
  install_name_tool -add_rpath "@executable_path/../Frameworks" "$MACOS_DIR/$APP_NAME"
fi
cp "$ICON_SRC" "$RESOURCES_DIR/AppIcon.icns"

# SPM puts the menu-bar icon PNGs in a resource bundle. The app draws its icons in code and never
# loads this bundle, but keep it in Contents/Resources: a bundle inside Contents/MacOS can't be
# code-signed.
if [[ -d "$RESOURCE_BUNDLE" ]]; then
  cp -R "$RESOURCE_BUNDLE" "$RESOURCES_DIR/"
fi

cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleExecutable</key>
	<string>Eithernet</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundleIdentifier</key>
	<string>com.eithernet.app</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>Eithernet</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>${VERSION}</string>
	<key>CFBundleVersion</key>
	<string>${BUILD}</string>
	<key>LSMinimumSystemVersion</key>
	<string>14.0</string>
	<key>LSUIElement</key>
	<true/>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSLocationWhenInUseUsageDescription</key>
	<string>Eithernet needs Location access to scan and list nearby Wi‑Fi networks.</string>
	<key>NSLocationUsageDescription</key>
	<string>Eithernet needs Location access to scan and list nearby Wi‑Fi networks.</string>
EOF

if [[ -n "$SPARKLE_PUBLIC_ED_KEY" ]]; then
  cat >> "$CONTENTS_DIR/Info.plist" <<EOF
	<key>SUFeedURL</key>
	<string>${SPARKLE_FEED_URL}</string>
	<key>SUPublicEDKey</key>
	<string>${SPARKLE_PUBLIC_ED_KEY}</string>
	<key>SUVerifyUpdateBeforeExtraction</key>
	<true/>
EOF
fi

cat >> "$CONTENTS_DIR/Info.plist" <<EOF
</dict>
</plist>
EOF

plutil -lint "$CONTENTS_DIR/Info.plist" >/dev/null

# install_name_tool invalidates the linker's ad-hoc signature, and Apple Silicon won't run
# unsigned code. Re-sign the app ad-hoc; the embedded Sparkle.framework keeps its own signature.
codesign --force --sign - "$APP_DIR"
codesign --verify --strict "$APP_DIR"

echo "Built $APP_DIR (version $VERSION, build $BUILD)"
echo "Open with: open \"$APP_DIR\""
