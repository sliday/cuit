#!/usr/bin/env bash
set -euo pipefail

# Build cuit.app — a properly bundled, code-signed (ad-hoc) macOS app from
# the Swift Package Manager output. Output goes to dist/cuit.app.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

APP_NAME="cuit"
BUNDLE_ID="app.cuit"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist 2>/dev/null || echo 0.1.0)"
DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"

echo "→ swift build (release)"
swift build -c release

BIN="$(swift build -c release --show-bin-path)/$APP_NAME"
if [[ ! -x "$BIN" ]]; then
    echo "binary not found at $BIN" >&2
    exit 1
fi

echo "→ assembling bundle at $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"

# Asset catalog → compiled .icns + Assets.car. Falls back to copying PNGs
# if actool isn't available on the system.
if command -v actool >/dev/null 2>&1; then
    echo "→ compiling assets with actool"
    actool \
        --compile "$APP/Contents/Resources" \
        --platform macosx \
        --minimum-deployment-target 13.0 \
        --app-icon AppIcon \
        --output-partial-info-plist /tmp/cuit_actool.plist \
        --output-format human-readable-text \
        "$ROOT/Sources/Cuit/Resources/Assets.xcassets" >/dev/null 2>&1 || \
        echo "    actool unavailable, falling back to iconutil"
fi

# Always include the master 1024 PNG as a fallback icon resource.
if [[ ! -f "$APP/Contents/Resources/AppIcon.icns" ]]; then
    echo "→ generating AppIcon.icns from PNG set"
    ICONSET="/tmp/cuit_$$.iconset"
    rm -rf "$ICONSET" && mkdir -p "$ICONSET"
    cp "$ROOT/Resources/icon-out/icon_16.png"   "$ICONSET/icon_16x16.png"
    cp "$ROOT/Resources/icon-out/icon_32.png"   "$ICONSET/icon_16x16@2x.png"
    cp "$ROOT/Resources/icon-out/icon_32.png"   "$ICONSET/icon_32x32.png"
    cp "$ROOT/Resources/icon-out/icon_64.png"   "$ICONSET/icon_32x32@2x.png"
    cp "$ROOT/Resources/icon-out/icon_128.png"  "$ICONSET/icon_128x128.png"
    cp "$ROOT/Resources/icon-out/icon_256.png"  "$ICONSET/icon_128x128@2x.png"
    cp "$ROOT/Resources/icon-out/icon_256.png"  "$ICONSET/icon_256x256.png"
    cp "$ROOT/Resources/icon-out/icon_512.png"  "$ICONSET/icon_256x256@2x.png"
    cp "$ROOT/Resources/icon-out/icon_512.png"  "$ICONSET/icon_512x512.png"
    cp "$ROOT/Resources/icon-out/icon_1024.png" "$ICONSET/icon_512x512@2x.png"
    iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
    rm -rf "$ICONSET"
fi

echo "→ ad-hoc signing"
codesign --force --deep --sign - "$APP" 2>&1 | sed 's/^/    /'

echo "→ done: $APP ($VERSION)"
echo
echo "Run with: open $APP"
