#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$ROOT_DIR/.." && pwd)"
APP_DIR="$REPO_DIR/Vault Bar.app"
DIST_DIR="$REPO_DIR/dist"
BUILD_TMP="/tmp/vault-bar-unified-build"
TARGET_ARCH="${TARGET_ARCH:-}"
ARCH_SUFFIX="${TARGET_ARCH:-native}"
CACHE_DIR="/tmp/vault-bar-incremental-cache-${ARCH_SUFFIX}"

CLEAN_BUILD=0
for arg in "$@"; do
  case "$arg" in
    --clean|-c) CLEAN_BUILD=1 ;;
  esac
done

if [ "$CLEAN_BUILD" -eq 1 ]; then
  rm -rf "$CACHE_DIR"
fi

rm -rf "$BUILD_TMP" "$APP_DIR"
mkdir -p "$BUILD_TMP/AppIcon.iconset" "$CACHE_DIR/obj" "$CACHE_DIR/deps" "$DIST_DIR" \
  "$APP_DIR/Contents/MacOS" \
  "$APP_DIR/Contents/Resources/web"

# 1-2/6: 纯原生渲染 1024x1024 图标并用系统 iconutil 打包 .icns（带增量缓存，零 Node 构建依赖）
CACHED_ICNS="$CACHE_DIR/AppIcon.icns"
if [ ! -f "$CACHED_ICNS" ] || [ "$ROOT_DIR/render_icon.swift" -nt "$CACHED_ICNS" ]; then
  echo "1/6 Rendering 1024x1024 unified Vault Bar icon..."
  swiftc -O "$ROOT_DIR/render_icon.swift" -framework Cocoa -o "$BUILD_TMP/render_icon"
  "$BUILD_TMP/render_icon" "$BUILD_TMP/AppIcon_1024.png"

  echo "2/6 Generating AppIcon.icns via native iconutil..."
  ICONSET="$BUILD_TMP/AppIcon.iconset"
  sips -z 16   16   "$BUILD_TMP/AppIcon_1024.png" --out "$ICONSET/icon_16x16.png"      >/dev/null
  sips -z 32   32   "$BUILD_TMP/AppIcon_1024.png" --out "$ICONSET/icon_16x16@2x.png"   >/dev/null
  sips -z 32   32   "$BUILD_TMP/AppIcon_1024.png" --out "$ICONSET/icon_32x32.png"      >/dev/null
  sips -z 64   64   "$BUILD_TMP/AppIcon_1024.png" --out "$ICONSET/icon_32x32@2x.png"   >/dev/null
  sips -z 128  128  "$BUILD_TMP/AppIcon_1024.png" --out "$ICONSET/icon_128x128.png"     >/dev/null
  sips -z 256  256  "$BUILD_TMP/AppIcon_1024.png" --out "$ICONSET/icon_128x128@2x.png"  >/dev/null
  sips -z 256  256  "$BUILD_TMP/AppIcon_1024.png" --out "$ICONSET/icon_256x256.png"     >/dev/null
  sips -z 512  512  "$BUILD_TMP/AppIcon_1024.png" --out "$ICONSET/icon_256x256@2x.png"  >/dev/null
  sips -z 512  512  "$BUILD_TMP/AppIcon_1024.png" --out "$ICONSET/icon_512x512.png"     >/dev/null
  cp "$BUILD_TMP/AppIcon_1024.png" "$ICONSET/icon_512x512@2x.png"
  iconutil -c icns "$ICONSET" -o "$CACHED_ICNS"
else
  echo "1-2/6 Reusing cached AppIcon.icns..."
fi
cp "$CACHED_ICNS" "$APP_DIR/Contents/Resources/AppIcon.icns"

# 3/6: 原生 Swift 增量编译（swiftc -incremental + output-file-map.json）
SOURCES=(
  "$ROOT_DIR/Sources/SystemMonitor.swift"
  "$ROOT_DIR/Sources/ClipboardManager.swift"
  "$ROOT_DIR/Sources/SystemActions.swift"
  "$ROOT_DIR/Sources/DiskCleanerManager.swift"
  "$ROOT_DIR/Sources/AppUninstallerManager.swift"
  "$ROOT_DIR/Sources/SystemDataAnalyzer.swift"
  "$ROOT_DIR/Sources/CleanerAdvancedViews.swift"
  "$ROOT_DIR/Sources/MusicPlayerManager.swift"
  "$ROOT_DIR/Sources/PermissionManager.swift"
  "$ROOT_DIR/Sources/ScrollingCaptureManager.swift"
  "$ROOT_DIR/Sources/PinCaptureManager.swift"
  "$ROOT_DIR/Sources/StickyNotesManager.swift"
  "$ROOT_DIR/Sources/LANShareManager.swift"
  "$ROOT_DIR/Sources/AudioBluetoothManager.swift"
  "$ROOT_DIR/Sources/AppUpdaterManager.swift"
  "$ROOT_DIR/Sources/AppLauncherManager.swift"
  "$ROOT_DIR/Sources/VaultWindowController.swift"
  "$ROOT_DIR/Sources/VaultBridge.swift"
  "$ROOT_DIR/Sources/VaultSecurityManager.swift"
  "$ROOT_DIR/Sources/VaultHTTPServer.swift"
  "$ROOT_DIR/Sources/VaultStoreCore.swift"
  "$ROOT_DIR/Sources/VaultMediaAndOffice.swift"
  "$ROOT_DIR/Sources/VaultAPIRouter.swift"
  "$ROOT_DIR/Sources/WelcomeOnboardingView.swift"
  "$ROOT_DIR/Sources/AITokenUsageManager.swift"
  "$ROOT_DIR/Sources/AppPreferencesManager.swift"
  "$ROOT_DIR/Sources/LiquidGlassViews.swift"
  "$ROOT_DIR/Sources/WidgetLifestyleManager.swift"
  "$ROOT_DIR/Sources/OpticPebbleViews.swift"
  "$ROOT_DIR/Sources/GlobalShortcutManager.swift"
  "$ROOT_DIR/Sources/DynamicNotchManager.swift"
  "$ROOT_DIR/Sources/DynamicNotchView.swift"
  "$ROOT_DIR/Sources/AppleControlCenterPanels.swift"
  "$ROOT_DIR/Sources/DesktopWidgetManager.swift"
  "$ROOT_DIR/Sources/DesktopWidgetViews.swift"
  "$ROOT_DIR/Sources/PopoverView.swift"
  "$ROOT_DIR/Sources/PopoverModals.swift"
  "$ROOT_DIR/Sources/PopoverTabsPrimary.swift"
  "$ROOT_DIR/Sources/PopoverTabsSystem.swift"
  "$ROOT_DIR/Sources/SettingsView.swift"
  "$ROOT_DIR/Sources/main.swift"
)

FRAMEWORKS=(
  -framework Cocoa
  -framework Carbon
  -framework SwiftUI
  -framework WebKit
  -framework Vision
  -framework ScreenCaptureKit
  -framework CoreImage
  -framework CoreAudio
  -framework CoreWLAN
  -framework IOBluetooth
  -framework AVFoundation
  -framework CoreMedia
  -framework Network
  -framework CryptoKit
  -framework LocalAuthentication
  -framework IOKit
  -framework ApplicationServices
  -framework CoreLocation
  -framework MapKit
  -framework EventKit
  -framework Accelerate
  -framework Combine
  -lsqlite3
)

TARGET_FLAGS=()
if [ -n "$TARGET_ARCH" ]; then
  TARGET_FLAGS=(-target "${TARGET_ARCH}-apple-macos13.0")
fi

BUILD_SIG="$(swiftc --version | head -n 1)|${TARGET_ARCH}|${SOURCES[*]}|${FRAMEWORKS[*]}"
if [ ! -f "$CACHE_DIR/build.sig" ] || [ "$(cat "$CACHE_DIR/build.sig")" != "$BUILD_SIG" ]; then
  rm -rf "$CACHE_DIR/obj" "$CACHE_DIR/deps" "$CACHE_DIR/master.swiftdeps" "$CACHE_DIR/output-file-map.json"
  mkdir -p "$CACHE_DIR/obj" "$CACHE_DIR/deps"
  printf '%s' "$BUILD_SIG" > "$CACHE_DIR/build.sig"
fi

OFM="$CACHE_DIR/output-file-map.json"
{
  printf '{\n'
  printf '  "": {\n'
  printf '    "swift-dependencies": "%s/master.swiftdeps"\n' "$CACHE_DIR"
  printf '  }'
  for src in "${SOURCES[@]}"; do
    base="$(basename "$src" .swift)"
    printf ',\n  "%s": {\n' "$src"
    printf '    "object": "%s/obj/%s.o",\n' "$CACHE_DIR" "$base"
    printf '    "dependencies": "%s/deps/%s.d",\n' "$CACHE_DIR" "$base"
    printf '    "swift-dependencies": "%s/deps/%s.swiftdeps"\n' "$CACHE_DIR" "$base"
    printf '  }'
  done
  printf '\n}\n'
} > "$OFM"

echo "3/6 Compiling unified native Swift (incremental, ${#SOURCES[@]} files, arch=${ARCH_SUFFIX})..."
swiftc -O -incremental -module-name VaultBar \
  ${TARGET_FLAGS[@]+"${TARGET_FLAGS[@]}"} \
  -output-file-map "$OFM" \
  -j "$(sysctl -n hw.ncpu)" \
  -swift-version 5 \
  "${SOURCES[@]}" \
  "${FRAMEWORKS[@]}" \
  -o "$APP_DIR/Contents/MacOS/VaultBar"

echo "4/6 Bundling static 3D Vault Web UI assets (zero Node.js runtime, pure native Swift HTTP server)..."
for f in index.html styles.css app.js; do
  if [ -f "$REPO_DIR/$f" ]; then
    cp "$REPO_DIR/$f" "$APP_DIR/Contents/Resources/web/$f"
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
