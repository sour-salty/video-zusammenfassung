#!/bin/bash
# Erstellt die App "Vid2MD.app" im Ordner build/.
# Voraussetzung: Xcode oder die Command Line Tools (xcode-select --install).
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Vid2MD"
EXECUTABLE="Vid2MD"
BUNDLE_ID="local.Vid2MD"
VERSION="0.2.0"
ICON_SOURCE="Resources/Vid2MD.png"   # quadratisch, idealerweise 1024 x 1024 Pixel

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

# App-Icon: aus dem PNG ein .icns mit allen nötigen Grössen erzeugen.
ICON_PLIST=""
if [[ -f "$ICON_SOURCE" ]]; then
    ICONSET="$(mktemp -d)/AppIcon.iconset"
    mkdir -p "$ICONSET"
    for SIZE in 16 32 128 256 512; do
        sips -s format png -z $SIZE $SIZE "$ICON_SOURCE" --out "$ICONSET/icon_${SIZE}x${SIZE}.png" >/dev/null
        DOUBLE=$((SIZE * 2))
        sips -s format png -z $DOUBLE $DOUBLE "$ICON_SOURCE" --out "$ICONSET/icon_${SIZE}x${SIZE}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
    ICON_PLIST="<key>CFBundleIconFile</key><string>AppIcon</string>"
    echo "App-Icon erstellt aus $ICON_SOURCE"
else
    echo "Hinweis: $ICON_SOURCE fehlt, die App erhält das Standard-Icon."
fi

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
    ${ICON_PLIST}
</dict>
</plist>
PLIST

# Ad-hoc-Signatur, damit macOS die App lokal startet.
codesign --force --deep --sign - "$APP"

# Finder und Dock zeigen ein neues Icon manchmal erst nach diesem Anstoss.
touch "$APP"

echo "Fertig: $APP"
echo "Installieren: cp -R \"$APP\" /Applications/"
