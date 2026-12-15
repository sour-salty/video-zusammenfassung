#!/bin/bash
# Erstellt die App "Video-Zusammenfassung.app" im Ordner build/.
# Voraussetzung: Xcode oder die Command Line Tools (xcode-select --install).
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Video-Zusammenfassung"
EXECUTABLE="VideoSummary"
BUNDLE_ID="local.VideoSummary"
VERSION="0.1.0"

# Neuere macOS-SDKs deklarieren @State als Makro (SwiftUIMacros). Das Plugin
# dazu liefert nur Xcode, nicht die Command Line Tools. Fehlt es, wählt das
# Skript das neueste installierte SDK ohne dieses Makro.
DEV_DIR="$(xcode-select -p)"
if [[ -z "${SDKROOT:-}" ]] && ! find "$DEV_DIR" -path '*host/plugins*' -iname '*SwiftUIMacros*' 2>/dev/null | grep -q .; then
    for SDK in $(ls -d "$DEV_DIR"/SDKs/MacOSX[0-9]*.sdk 2>/dev/null | sort -rV); do
        IFACE="$SDK/System/Library/Frameworks/SwiftUICore.framework/Versions/A/Modules/SwiftUICore.swiftmodule/arm64e-apple-macos.swiftinterface"
        if [[ -f "$IFACE" ]] && ! grep -q 'macro State(' "$IFACE"; then
            export SDKROOT="$SDK"
            echo "SwiftUIMacros-Plugin fehlt, verwende SDK: $SDKROOT"
            break
        fi
    done
fi

swift build -c release
BIN_PATH="$(swift build -c release --show-bin-path)"

APP="build/${APP_NAME}.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_PATH/$EXECUTABLE" "$APP/Contents/MacOS/$EXECUTABLE"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key><string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
    <key>CFBundleExecutable</key><string>${EXECUTABLE}</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleDevelopmentRegion</key><string>de</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Ad-hoc-Signatur, damit macOS die App lokal startet.
codesign --force --deep --sign - "$APP"

echo "Fertig: $APP"
echo "Installieren: cp -R \"$APP\" /Applications/"
