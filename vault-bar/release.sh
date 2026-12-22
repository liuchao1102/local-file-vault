#!/usr/bin/env bash
# Vault Bar 公开发布打包脚本（支持 Apple Developer ID 签名、Hardened Runtime、公证 Notarization 与 DMG 生成）
#
# 用法示例：
#   1) 本地测试打包 DMG（使用本地证书）：
#        bash vault-bar/release.sh
#   2) 正式公开发布（签名 + Apple 公证 + 装订）：
#        DEVELOPER_ID_APP="Developer ID Application: Your Name (TEAMID)" \
#        NOTARY_PROFILE="vaultbar-notary" \
#        bash vault-bar/release.sh
#      （首次配置公证凭证：xcrun notarytool store-credentials "vaultbar-notary" --apple-id ... --team-id ... --password ...）
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$ROOT_DIR/.." && pwd)"
APP_DIR="$REPO_DIR/Vault Bar.app"
DIST_DIR="$REPO_DIR/dist"
ENTITLEMENTS="$ROOT_DIR/VaultBar.entitlements"

SKIP_BUILD=0
UNIVERSAL=0
for arg in "$@"; do
  case "$arg" in
    --skip-build) SKIP_BUILD=1 ;;
    --universal)  UNIVERSAL=1 ;;
  esac
done

if [ "$SKIP_BUILD" -eq 1 ] && [ -d "$APP_DIR" ]; then
  echo "==> [1/5] Reusing existing Vault Bar.app (--skip-build)..."
elif [ "$UNIVERSAL" -eq 1 ]; then
  echo "==> [1/5] Building Universal Binary (arm64 + x86_64) Vault Bar.app..."
  TMP_BIN_DIR="/tmp/vault-bar-universal-$$"
  rm -rf "$TMP_BIN_DIR" && mkdir -p "$TMP_BIN_DIR"
  TARGET_ARCH=arm64 bash "$ROOT_DIR/build.sh" --clean
  cp "$APP_DIR/Contents/MacOS/VaultBar" "$TMP_BIN_DIR/VaultBar-arm64"
  TARGET_ARCH=x86_64 bash "$ROOT_DIR/build.sh" --clean
  cp "$APP_DIR/Contents/MacOS/VaultBar" "$TMP_BIN_DIR/VaultBar-x86_64"
  lipo -create "$TMP_BIN_DIR/VaultBar-arm64" "$TMP_BIN_DIR/VaultBar-x86_64" -output "$APP_DIR/Contents/MacOS/VaultBar"
  rm -rf "$TMP_BIN_DIR"
  file "$APP_DIR/Contents/MacOS/VaultBar"
else
  echo "==> [1/5] Clean-building pure native Swift Vault Bar.app (zero Node.js runtime)..."
  bash "$ROOT_DIR/build.sh" --clean
fi

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP_DIR/Contents/Info.plist")"
BUILD_NUM="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$APP_DIR/Contents/Info.plist")"
DMG_NAME="VaultBar-${VERSION}-macOS.dmg"
DMG_PATH="$DIST_DIR/$DMG_NAME"
STAGE_DIR="/tmp/vault-bar-dmg-stage-$$"

echo "==> [2/5] Code-signing Vault Bar.app (v${VERSION} build ${BUILD_NUM})..."
if [ -n "${DEVELOPER_ID_APP:-}" ]; then
  echo "Signing with Developer ID + Hardened Runtime: $DEVELOPER_ID_APP"
  codesign --force --deep --options runtime --timestamp \
    --entitlements "$ENTITLEMENTS" \
    --sign "$DEVELOPER_ID_APP" \
    "$APP_DIR"
  codesign --verify --deep --strict --verbose=2 "$APP_DIR"
  spctl --assess --type execute --verbose=2 "$APP_DIR" || true
else
  echo "Notice: DEVELOPER_ID_APP not set; keeping local build signature (suitable for internal testing)."
fi

echo "==> [3/5] Packaging drag-to-Applications DMG..."
rm -rf "$STAGE_DIR" "$DMG_PATH"
mkdir -p "$STAGE_DIR" "$DIST_DIR"
ditto "$APP_DIR" "$STAGE_DIR/Vault Bar.app"
ln -s /Applications "$STAGE_DIR/Applications"

hdiutil create \
  -volname "Vault Bar ${VERSION}" \
  -srcfolder "$STAGE_DIR" \
  -ov -format UDZO \
  -imagekey zlib-level=9 \
  "$DMG_PATH" >/dev/null
rm -rf "$STAGE_DIR"

if [ -n "${DEVELOPER_ID_APP:-}" ]; then
  codesign --force --timestamp --sign "$DEVELOPER_ID_APP" "$DMG_PATH"
fi

echo "==> [4/5] Apple Notarization & Stapling..."
if [ -n "${NOTARY_PROFILE:-}" ] && [ -n "${DEVELOPER_ID_APP:-}" ]; then
  xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG_PATH"
  xcrun stapler validate "$DMG_PATH"
  echo "Notarized & stapled successfully!"
else
  echo "Skipped Apple Notarization (set both DEVELOPER_ID_APP and NOTARY_PROFILE to notarize for public release)."
fi

echo "==> [5/5] Writing release manifest & SHA-256..."
SHA256="$(shasum -a 256 "$DMG_PATH" | awk '{print $1}')"
SIZE_BYTES="$(stat -f "%z" "$DMG_PATH")"
cat > "$DIST_DIR/release-manifest.json" << EOF
{
  "name": "Vault Bar",
  "version": "${VERSION}",
  "build": "${BUILD_NUM}",
  "dmg": "${DMG_NAME}",
  "sizeBytes": ${SIZE_BYTES},
  "sha256": "${SHA256}",
  "notarized": $( [ -n "${NOTARY_PROFILE:-}" ] && [ -n "${DEVELOPER_ID_APP:-}" ] && echo "true" || echo "false" ),
  "minMacOS": "13.0"
}
EOF

ls -lh "$DMG_PATH"
cat "$DIST_DIR/release-manifest.json"
echo "RELEASE DONE: $DMG_PATH"
