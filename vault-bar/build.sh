#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$ROOT_DIR/.." && pwd)"
APP_DIR="$REPO_DIR/Vault Bar.app"
DIST_DIR="$REPO_DIR/dist"
BUILD_TMP="/tmp/vault-bar-unified-build"

rm -rf "$BUILD_TMP" "$APP_DIR"
mkdir -p "$BUILD_TMP/iconset" "$DIST_DIR" \
  "$APP_DIR/Contents/MacOS" \
  "$APP_DIR/Contents/Resources/runtime" \
  "$APP_DIR/Contents/Resources/server"

# 优先复用已有内置独立 Node 二进制，其次回退系统 Node
NODE_SRC=""
for cand in \
  "$REPO_DIR/Vault 文件库.app/Contents/Resources/runtime/node" \
  "$(command -v node 2>/dev/null || true)" \
  "/opt/homebrew/bin/node" \
  "/usr/local/bin/node"; do
  if [ -n "$cand" ] && [ -x "$cand" ]; then
    NODE_SRC="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$cand")"
    break
  fi
done
if [ -z "$NODE_SRC" ]; then
  echo "ERROR: node runtime not found" >&2
  exit 1
fi

echo "1/6 Rendering 1024x1024 unified Vault Bar icon..."
swiftc -O "$ROOT_DIR/render_icon.swift" -framework Cocoa -o "$BUILD_TMP/render_icon"
"$BUILD_TMP/render_icon" "$BUILD_TMP/AppIcon_1024.png"

echo "2/6 Generating AppIcon.icns..."
for sz in 16 32 64 128 256 512 1024; do
  sips -z $sz $sz "$BUILD_TMP/AppIcon_1024.png" --out "$BUILD_TMP/icon_${sz}.png" >/dev/null
done

"$NODE_SRC" -e '
const fs = require("fs");
const dir = "/tmp/vault-bar-unified-build";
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

echo "3/6 Compiling unified native Swift (Menu Bar + Full 3D Vault Window)..."
swiftc -O -j "$(sysctl -n hw.ncpu)" -swift-version 5 \
  "$ROOT_DIR/Sources/SystemMonitor.swift" \
  "$ROOT_DIR/Sources/ClipboardManager.swift" \
  "$ROOT_DIR/Sources/SystemActions.swift" \
  "$ROOT_DIR/Sources/DiskCleanerManager.swift" \
  "$ROOT_DIR/Sources/AppUninstallerManager.swift" \
  "$ROOT_DIR/Sources/SystemDataAnalyzer.swift" \
  "$ROOT_DIR/Sources/CleanerAdvancedViews.swift" \
  "$ROOT_DIR/Sources/MusicPlayerManager.swift" \
  "$ROOT_DIR/Sources/PermissionManager.swift" \
  "$ROOT_DIR/Sources/ScrollingCaptureManager.swift" \
  "$ROOT_DIR/Sources/PinCaptureManager.swift" \
  "$ROOT_DIR/Sources/StickyNotesManager.swift" \
  "$ROOT_DIR/Sources/LANShareManager.swift" \
  "$ROOT_DIR/Sources/AudioBluetoothManager.swift" \
  "$ROOT_DIR/Sources/AppUpdaterManager.swift" \
  "$ROOT_DIR/Sources/AppLauncherManager.swift" \
  "$ROOT_DIR/Sources/VaultWindowController.swift" \
  "$ROOT_DIR/Sources/VaultBridge.swift" \
  "$ROOT_DIR/Sources/AITokenUsageManager.swift" \
  "$ROOT_DIR/Sources/AppPreferencesManager.swift" \
  "$ROOT_DIR/Sources/LiquidGlassViews.swift" \
  "$ROOT_DIR/Sources/WidgetLifestyleManager.swift" \
  "$ROOT_DIR/Sources/OpticPebbleViews.swift" \
  "$ROOT_DIR/Sources/GlobalShortcutManager.swift" \
  "$ROOT_DIR/Sources/DynamicNotchManager.swift" \
  "$ROOT_DIR/Sources/DynamicNotchView.swift" \
  "$ROOT_DIR/Sources/AppleControlCenterPanels.swift" \
  "$ROOT_DIR/Sources/DesktopWidgetManager.swift" \
  "$ROOT_DIR/Sources/DesktopWidgetViews.swift" \
  "$ROOT_DIR/Sources/PopoverView.swift" \
  "$ROOT_DIR/Sources/SettingsView.swift" \
  "$ROOT_DIR/Sources/main.swift" \
  -framework Cocoa \
  -framework Carbon \
  -framework SwiftUI \
  -framework WebKit \
  -framework Vision \
  -framework ScreenCaptureKit \
  -framework CoreImage \
  -framework CoreAudio \
  -framework CoreWLAN \
  -framework IOBluetooth \
  -framework AVFoundation \
  -framework CoreMedia \
  -framework Network \
  -framework CryptoKit \
  -framework IOKit \
  -framework ApplicationServices \
  -framework CoreLocation \
  -framework EventKit \
  -framework Accelerate \
  -framework Combine \
  -lsqlite3 \
  -o "$APP_DIR/Contents/MacOS/VaultBar"

echo "4/6 Bundling self-contained Node.js runtime & full Vault server assets..."
cp "$NODE_SRC" "$APP_DIR/Contents/Resources/runtime/node"
chmod +x "$APP_DIR/Contents/Resources/runtime/node"
for f in server.js index.html styles.css app.js vault-import.js package.json README.md; do
  if [ -f "$REPO_DIR/$f" ]; then
    cp "$REPO_DIR/$f" "$APP_DIR/Contents/Resources/server/$f"
  fi
done

echo "5/6 Writing Info.plist (Menu Bar + On-Demand Vault Main Window)..."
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
  <string>210</string>
  <key>CFBundleShortVersionString</key>
  <string>2.1.0</string>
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
  <key>NSAppleEventsUsageDescription</key>
  <string>Vault Bar 需要自动化权限，用于控制深色外观、系统静音、窗口分屏以及 Apple Music / Spotify 音乐播放与歌词同步。</string>
  <key>NSDesktopFolderUsageDescription</key>
  <string>Vault Bar 需要访问桌面文件夹，用于大文件空间分析与一键导入文件至 Vault 文件库。</string>
  <key>NSDownloadsFolderUsageDescription</key>
  <string>Vault Bar 需要访问下载文件夹，用于扫描大文件排行、清理残留安装包（DMG/PKG）与冗余缓存。</string>
  <key>NSDocumentsFolderUsageDescription</key>
  <string>Vault Bar 需要访问文稿文件夹，用于大文件空间占用排行分析。</string>
  <key>NSLocalNetworkUsageDescription</key>
  <string>Vault Bar 需要访问本地局域网，以发现同一 Wi-Fi 下的其他 Vault Bar 用户并支持手机扫码与设备间高速互传文件。</string>
  <key>NSBluetoothAlwaysUsageDescription</key>
  <string>Vault Bar 需要访问蓝牙状态，用于在控制中心一键开关蓝牙及展示 AirPods 等蓝牙设备电量。</string>
  <key>NSLocationUsageDescription</key>
  <string>Vault Bar 需要获取当前地理位置，用于在「实时天气」桌面小组件中精准展示你所在城市的实时天气与预报（不受代理 IP 影响）。</string>
  <key>NSLocationWhenInUseUsageDescription</key>
  <string>Vault Bar 需要获取当前地理位置，用于在「实时天气」桌面小组件中精准展示你所在城市的实时天气与预报（不受代理 IP 影响）。</string>
  <key>NSBonjourServices</key>
  <array>
    <string>_vaultbar._tcp</string>
  </array>
</dict>
</plist>
EOF

echo "6/6 Code-signing unified Vault Bar.app..."
SIGN_ID="-"
if security find-identity -v -p codesigning | grep -q "\"Vault Bar Local Dev\""; then
  SIGN_ID="Vault Bar Local Dev"
  echo "Using persistent local certificate: $SIGN_ID (preserves macOS TCC permissions across upgrades)"
else
  echo "Using ad-hoc signature (run bash vault-bar/setup_signing_cert.sh once to preserve permissions across upgrades)"
fi
codesign --force --deep --sign "$SIGN_ID" "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"
rm -rf "$BUILD_TMP"
ls -lh "$APP_DIR/Contents/MacOS/VaultBar"
echo "DONE: $APP_DIR"
