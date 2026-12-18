#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="Moshi"
DISPLAY_NAME="Moshi"
BUNDLE_ID="io.github.conradzn.moshi"
VERSION="1.0.0"

BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
ASSETS_DIR="$ROOT_DIR/assets"

echo "==> Building $APP_NAME (release)..."
cd "$ROOT_DIR"
swift build -c release -j 2

BIN_PATH="$(swift build -c release --show-bin-path)/$APP_NAME"
mkdir -p "$ASSETS_DIR"
if [ -f "$ASSETS_DIR/icon-macos.png" ]; then
    TMP_ICON_WORK="$(mktemp -d)"
    PADDED_ICON="$TMP_ICON_WORK/icon-padded-1024.png"
    swift - "$ASSETS_DIR/icon-macos.png" "$PADDED_ICON" <<'SWIFT'
import AppKit
let src = CommandLine.arguments[1]
let dst = CommandLine.arguments[2]
guard let img = NSImage(contentsOfFile: src),
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0
      ) else { exit(1) }
rep.size = NSSize(width: 1024, height: 1024)
NSGraphicsContext.saveGraphicsState()
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = ctx
ctx.imageInterpolation = .high
ctx.cgContext.setShadow(offset: CGSize(width: 0, height: -12), blur: 20, color: NSColor.black.withAlphaComponent(0.30).cgColor)
img.draw(in: NSRect(x: 100, y: 100, width: 824, height: 824), from: .zero, operation: .sourceOver, fraction: 1.0)
NSGraphicsContext.restoreGraphicsState()
if let data = rep.representation(using: .png, properties: [:]) {
    try? data.write(to: URL(fileURLWithPath: dst))
}
SWIFT
    ICONSET="$TMP_ICON_WORK/AppIcon.iconset"
    mkdir -p "$ICONSET"
    for sz in 16 32 128 256 512; do
        sips -z "$sz" "$sz" "$PADDED_ICON" --out "$ICONSET/icon_${sz}x${sz}.png" >/dev/null
        dbl=$((sz * 2))
        sips -z "$dbl" "$dbl" "$PADDED_ICON" --out "$ICONSET/icon_${sz}x${sz}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o "$ASSETS_DIR/AppIcon.icns"
    rm -rf "$TMP_ICON_WORK"
elif [ ! -f "$ASSETS_DIR/AppIcon.icns" ]; then
    "$BIN_PATH" --render-icons "$ASSETS_DIR"
    iconutil -c icns "$ASSETS_DIR/AppIcon.iconset" -o "$ASSETS_DIR/AppIcon.icns"
    rm -rf "$ASSETS_DIR/AppIcon.iconset"
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ASSETS_DIR/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

cat > "$APP_BUNDLE/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>cs</string>
    </array>
    <key>CFBundleAllowMixedLocalizations</key>
    <true/>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$DISPLAY_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$DISPLAY_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSAppSleepDisabled</key>
    <true/>
    <key>NSSupportsAutomaticTermination</key>
    <false/>
    <key>NSSupportsSuddenTermination</key>
    <false/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSHumanReadableCopyright</key>
    <string>Developed by ConradZn.</string>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP_BUNDLE"

rm -f "$BUILD_DIR/Moshi-v1.0.zip" "$BUILD_DIR/Moshi-v1.0.dmg"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$BUILD_DIR/Moshi-v1.0.zip"
DMG_STAGING="/tmp/moshi_dmg_stage"
rm -rf "$DMG_STAGING"
mkdir -p "$DMG_STAGING"
cp -R "$APP_BUNDLE" "$DMG_STAGING/Moshi.app"
ln -s /Applications "$DMG_STAGING/Applications"
hdiutil create -volname "Moshi" -srcfolder "$DMG_STAGING" -ov -format UDZO "$BUILD_DIR/Moshi-v1.0.dmg" >/dev/null
rm -rf "$DMG_STAGING"

echo "==> Built successfully: $APP_BUNDLE"
