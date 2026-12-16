#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SRC_DIR="$ROOT_DIR/macos-app"
APP_NAME="Vault 文件库.app"
APP_DIR="$ROOT_DIR/$APP_NAME"
BUILD_TMP="/tmp/vault-app-build"

rm -rf "$BUILD_TMP"
mkdir -p "$BUILD_TMP/AppIcon.iconset"

echo "1/4 Rendering 1024x1024 macOS App Icon..."
swiftc -O "$SRC_DIR/render_icon.swift" -framework Cocoa -framework CoreImage -o "$BUILD_TMP/render_icon"
"$BUILD_TMP/render_icon" "$BUILD_TMP/AppIcon_1024.png"
cp "$BUILD_TMP/AppIcon_1024.png" "$SRC_DIR/AppIcon_1024.png"

echo "2/4 Generating multi-resolution AppIcon.icns..."
for sz in 16 32 64 128 256 512 1024; do
  sips -z $sz $sz "$BUILD_TMP/AppIcon_1024.png" --out "$BUILD_TMP/icon_${sz}.png" >/dev/null
done

node -e '
const fs = require("fs");
const dir = "/tmp/vault-app-build";
const entries = [
  ["icp4", "icon_16.png"],
  ["icp5", "icon_32.png"],
  ["ic11", "icon_32.png"],
  ["icp6", "icon_64.png"],
  ["ic12", "icon_64.png"],
  ["ic07", "icon_128.png"],
  ["ic13", "icon_256.png"],
  ["ic08", "icon_256.png"],
  ["ic14", "icon_512.png"],
  ["ic09", "icon_512.png"],
  ["ic10", "icon_1024.png"],
];
const chunks = entries.map(([type, file]) => {
  const png = fs.readFileSync(dir + "/" + file);
  const hdr = Buffer.alloc(8);
  hdr.write(type, 0, 4, "ascii");
  hdr.writeUInt32BE(8 + png.length, 4);
  return Buffer.concat([hdr, png]);
});
const body = Buffer.concat(chunks);
const head = Buffer.alloc(8);
head.write("icns", 0, 4, "ascii");
head.writeUInt32BE(8 + body.length, 4);
fs.writeFileSync(dir + "/AppIcon.icns", Buffer.concat([head, body]));
'
file "$BUILD_TMP/AppIcon.icns"

echo "3/4 Compiling native macOS AppKit + WKWebView binary..."
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
swiftc -O "$SRC_DIR/VaultApp.swift" -framework Cocoa -framework WebKit -o "$APP_DIR/Contents/MacOS/VaultApp"
cp "$BUILD_TMP/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"

cat > "$APP_DIR/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>zh_CN</string>
  <key>CFBundleDisplayName</key>
  <string>Vault 文件库</string>
  <key>CFBundleExecutable</key>
  <string>VaultApp</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>com.local.vault.filemanager</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>Vault 文件库</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>2.0.0</string>
  <key>CFBundleVersion</key>
  <string>200</string>
  <key>LSMinimumSystemVersion</key>
  <string>12.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSAppTransportSecurity</key>
  <dict>
    <key>NSAllowsLocalNetworking</key>
    <true/>
  </dict>
</dict>
</plist>
PLIST

echo "4/4 Ad-hoc signing & refreshing Finder icon metadata..."
codesign --force --deep --sign - "$APP_DIR"
touch "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"
file "$APP_DIR/Contents/MacOS/VaultApp"
ls -lh "$APP_DIR/Contents/MacOS/VaultApp" "$APP_DIR/Contents/Resources/AppIcon.icns"
echo "BUILD COMPLETE: $APP_DIR"
