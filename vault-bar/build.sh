#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$ROOT_DIR/Vault Bar.app"
DIST_DIR="$ROOT_DIR/dist"
BUILD_TMP="/tmp/vault-bar-build"

rm -rf "$BUILD_TMP" "$APP_DIR"
mkdir -p "$BUILD_TMP/iconset" "$DIST_DIR" "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

echo "1/5 Rendering 1024x1024 macOS App Icon..."
swiftc -O "$ROOT_DIR/render_icon.swift" -framework Cocoa -o "$BUILD_TMP/render_icon"
"$BUILD_TMP/render_icon" "$BUILD_TMP/AppIcon_1024.png"

echo "2/5 Generating AppIcon.icns..."
for sz in 16 32 64 128 256 512 1024; do
  sips -z $sz $sz "$BUILD_TMP/AppIcon_1024.png" --out "$BUILD_TMP/icon_${sz}.png" >/dev/null
done

node -e '
const fs = require("fs");
const dir = "/tmp/vault-bar-build";
const pairs = [
  ["icp4", "icon_16.png"],
  ["icp5", "icon_32.png"],
  ["icp6", "icon_64.png"],
  ["ic07", "icon_128.png"],
  ["ic08", "icon_256.png"],
  ["ic09", "icon_512.png"],
  ["ic10", "icon_1024.png"]
];
const chunks = pairs.map(([tag, file]) => {
  const data = fs.readFileSync(dir + "/" + file);
  const hdr = Buffer.alloc(8);
  hdr.write(tag, 0, 4, "ascii");
  hdr.writeUInt32BE(8 + data.length, 4);
  return Buffer.concat([hdr, data]);
});
const body = Buffer.concat(chunks);
const head = Buffer.alloc(8);
head.write("icns", 0, 4, "ascii");
head.writeUInt32BE(8 + body.length, 4);
fs.writeFileSync(dir + "/AppIcon.icns", Buffer.concat([head, body]));
'
cp "$BUILD_TMP/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"

echo "3/5 Compiling native SwiftUI + AppKit menu bar binary..."
swiftc -O -swift-version 5 \
  "$ROOT_DIR/Sources/SystemMonitor.swift" \
  "$ROOT_DIR/Sources/ClipboardManager.swift" \
  "$ROOT_DIR/Sources/SystemActions.swift" \
  "$ROOT_DIR/Sources/VaultBridge.swift" \
  "$ROOT_DIR/Sources/AppLauncherManager.swift" \
  "$ROOT_DIR/Sources/PopoverView.swift" \
  "$ROOT_DIR/Sources/main.swift" \
  -framework Cocoa \
  -framework SwiftUI \
  -framework Vision \
  -framework CoreImage \
  -framework IOKit \
  -framework Combine \
  -o "$APP_DIR/Contents/MacOS/VaultBar"

echo "4/5 Writing Info.plist (LSUIElement menu bar app)..."
cat > "$APP_DIR/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>
  <string>Vault Bar</string>
  <key>CFBundleDisplayName</key>
  <string>Vault Bar</string>
  <key>CFBundleIdentifier</key>
  <string>com.vault.bar</string>
  <key>CFBundleVersion</key>
  <string>1.0.0</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0.0</string>
  <key>CFBundleExecutable</key>
  <string>VaultBar</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
EOF

echo "5/5 Code-signing Vault Bar.app..."
codesign --force --deep --sign - "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"
rm -rf "$BUILD_TMP"
ls -lh "$APP_DIR/Contents/MacOS/VaultBar"
echo "DONE: $APP_DIR"
