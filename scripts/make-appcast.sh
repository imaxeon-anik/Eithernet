#!/bin/zsh
# Signs dist/Eithernet-$VERSION.dmg with the Sparkle EdDSA private key and writes dist/appcast.xml.
#
# Required env:
#   VERSION              e.g. 1.4.0 or v1.4.0 (must match the DMG built by package-dmg.sh)
#   BUILD                CFBundleVersion of that build (Sparkle compares this; it must increase)
#   SPARKLE_PRIVATE_KEY  base64 private key exported with Sparkle's `generate_keys -x`
# Optional env:
#   DOWNLOAD_URL         where the DMG will be downloaded from
#                        (default: this release's asset on GitHub)
#   RELEASE_NOTES_URL    page linked from the update dialog (default: the GitHub release page)
#   GITHUB_REPOSITORY    owner/repo (default: imaxeon-anik/Eithernet)
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Eithernet"
DIST_DIR="$ROOT_DIR/dist"

: "${VERSION:?Set VERSION}"
: "${BUILD:?Set BUILD}"
: "${SPARKLE_PRIVATE_KEY:?Set SPARKLE_PRIVATE_KEY (see README → Updates)}"
VERSION="${VERSION#v}"
TAG="v$VERSION"
REPO="${GITHUB_REPOSITORY:-imaxeon-anik/Eithernet}"
DMG_NAME="${APP_NAME}-${VERSION}.dmg"
DMG_PATH="$DIST_DIR/$DMG_NAME"
DOWNLOAD_URL="${DOWNLOAD_URL:-https://github.com/$REPO/releases/download/$TAG/$DMG_NAME}"
RELEASE_NOTES_URL="${RELEASE_NOTES_URL:-https://github.com/$REPO/releases/tag/$TAG}"
APPCAST_PATH="$DIST_DIR/appcast.xml"

if [[ ! -f "$DMG_PATH" ]]; then
  echo "Missing $DMG_PATH — run scripts/package-dmg.sh first" >&2
  exit 1
fi

# Sparkle's command-line tools ship inside the Swift package artifact.
SIGN_UPDATE="$(find "$ROOT_DIR/.build/artifacts" -type f -path '*/bin/sign_update' 2>/dev/null | head -n 1)"
if [[ -z "$SIGN_UPDATE" ]]; then
  echo "Can't find Sparkle's sign_update in .build/artifacts — run swift build first" >&2
  exit 1
fi

# Prints: sparkle:edSignature="…" length="…"
SIGNATURE_ATTRS="$(printf '%s' "$SPARKLE_PRIVATE_KEY" | "$SIGN_UPDATE" --ed-key-file - "$DMG_PATH")"
if [[ "$SIGNATURE_ATTRS" != *'sparkle:edSignature="'* || "$SIGNATURE_ATTRS" != *'length="'* ]]; then
  echo "sign_update returned unexpected output: $SIGNATURE_ATTRS" >&2
  exit 1
fi

PUB_DATE="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"

cat > "$APPCAST_PATH" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" xmlns:dc="http://purl.org/dc/elements/1.1/">
  <channel>
    <title>${APP_NAME}</title>
    <link>https://github.com/${REPO}</link>
    <description>Updates for ${APP_NAME}</description>
    <language>en</language>
    <item>
      <title>${APP_NAME} ${VERSION}</title>
      <pubDate>${PUB_DATE}</pubDate>
      <sparkle:version>${BUILD}</sparkle:version>
      <sparkle:shortVersionString>${VERSION}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>${RELEASE_NOTES_URL}</sparkle:fullReleaseNotesLink>
      <description><![CDATA[<p>${APP_NAME} ${VERSION} is ready to install.</p><p><a href="${RELEASE_NOTES_URL}">Read the release notes on GitHub</a>.</p>]]></description>
      <enclosure url="${DOWNLOAD_URL}" type="application/octet-stream" ${SIGNATURE_ATTRS} />
    </item>
  </channel>
</rss>
EOF

xmllint --noout "$APPCAST_PATH"
echo "Wrote $APPCAST_PATH for $APP_NAME $VERSION (build $BUILD)"
