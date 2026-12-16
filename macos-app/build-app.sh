#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SRC_DIR="$ROOT_DIR/macos-app"
DIST_DIR="$ROOT_DIR/dist"
APP_NAME="Vault 文件库.app"
APP_DIR="$ROOT_DIR/$APP_NAME"
VERSION="2.0.0"
ARCH="$(uname -m)"
DMG_NAME="Vault-${VERSION}-macOS-${ARCH}.dmg"
DMG_PATH="$DIST_DIR/$DMG_NAME"
BUILD_TMP="/tmp/vault-app-build"
DMG_STAGE="/tmp/vault-dmg-stage"

NODE_BIN="$(command -v node || true)"
if [ -z "$NODE_BIN" ]; then
  echo "Error: node not found in PATH. Please install Node.js first." >&2
  exit 1
fi
NODE_REAL="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$NODE_BIN")"

rm -rf "$BUILD_TMP" "$DMG_STAGE"
mkdir -p "$BUILD_TMP/AppIcon.iconset" "$DIST_DIR"

echo "1/6 Rendering 1024x1024 macOS App Icon..."
swiftc -O "$SRC_DIR/render_icon.swift" -framework Cocoa -framework CoreImage -o "$BUILD_TMP/render_icon"
"$BUILD_TMP/render_icon" "$BUILD_TMP/AppIcon_1024.png"
cp "$BUILD_TMP/AppIcon_1024.png" "$SRC_DIR/AppIcon_1024.png"

echo "2/6 Generating multi-resolution AppIcon.icns..."
for sz in 16 32 64 128 256 512 1024; do
  sips -z $sz $sz "$BUILD_TMP/AppIcon_1024.png" --out "$BUILD_TMP/icon_${sz}.png" >/dev/null
done

"$NODE_REAL" -e '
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

echo "3/6 Compiling native macOS AppKit + WKWebView binary..."
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources/runtime" "$APP_DIR/Contents/Resources/server"
swiftc -O "$SRC_DIR/VaultApp.swift" -framework Cocoa -framework WebKit -o "$APP_DIR/Contents/MacOS/VaultApp"
cp "$BUILD_TMP/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"

echo "4/6 Bundling self-contained Node.js runtime & web server assets..."
cp "$NODE_REAL" "$APP_DIR/Contents/Resources/runtime/node"
chmod +x "$APP_DIR/Contents/Resources/runtime/node"
for f in server.js index.html styles.css app.js vault-import.js package.json; do
  cp "$ROOT_DIR/$f" "$APP_DIR/Contents/Resources/server/$f"
done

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

echo "5/6 Ad-hoc signing standalone app bundle..."
codesign --force --sign - "$APP_DIR/Contents/Resources/runtime/node"
codesign --force --deep --sign - "$APP_DIR"
touch "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"

echo "6/6 Packaging distributable DMG installer..."
mkdir -p "$DMG_STAGE"
cp -R "$APP_DIR" "$DMG_STAGE/$APP_NAME"
ln -s /Applications "$DMG_STAGE/Applications"
cat > "$DMG_STAGE/首次打开说明.txt" << 'TXT'
Vault 文件库 · macOS 独立安装版（零依赖，无需安装 Node.js）

1. 将「Vault 文件库.app」拖入右侧「Applications（应用程序）」文件夹即可安装。
2. 双击即可直接打开使用，拖入任意文件夹或文件自动归类。
3. 所有本地数据默认安全保存在：
   ~/Library/Application Support/Vault 文件库/vault-store
4. 开源自签名软件首次打开若 macOS 提示“无法验证开发者”：
   - 右键点击「Vault 文件库.app」→ 选择「打开」→ 点击「仍要打开」；
   - 或在「系统设置 → 隐私与安全性」中点击「仍要打开」。
TXT

rm -f "$DMG_PATH"
hdiutil create \
  -volname "Vault 文件库" \
  -srcfolder "$DMG_STAGE" \
  -ov \
  -format UDZO \
  -imagekey zlib-level=9 \
  "$DMG_PATH"

rm -rf "$DMG_STAGE"
ls -lh "$APP_DIR/Contents/MacOS/VaultApp" "$APP_DIR/Contents/Resources/runtime/node" "$DMG_PATH"
echo "BUILD COMPLETE: $DMG_PATH"
