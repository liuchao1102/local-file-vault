#!/usr/bin/env bash
set -euo pipefail

CERT_NAME="Vault Bar Local Dev"

if security find-identity -v -p codesigning | grep -q "\"$CERT_NAME\""; then
  echo "✓ 代码签名证书「$CERT_NAME」已存在且可用："
  security find-identity -v -p codesigning | grep "$CERT_NAME"
  exit 0
fi

TMP_DIR="$(mktemp -d /tmp/vaultbar-cert-XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

cat > "$TMP_DIR/cert.cnf" << 'EOF'
[ req ]
default_bits       = 2048
distinguished_name = dn
x509_extensions    = v3_code_sign
prompt             = no

[ dn ]
CN = Vault Bar Local Dev
O  = Vault Bar Local

[ v3_code_sign ]
basicConstraints       = critical,CA:FALSE
keyUsage               = critical,digitalSignature
extendedKeyUsage       = critical,codeSigning
subjectKeyIdentifier   = hash
EOF

echo "1/3 生成 10 年期自签名代码签名证书（$CERT_NAME）..."
openssl req -x509 -newkey rsa:2048 -nodes \
  -keyout "$TMP_DIR/key.pem" \
  -out "$TMP_DIR/cert.pem" \
  -days 3650 \
  -config "$TMP_DIR/cert.cnf" >/dev/null 2>&1

openssl pkcs12 -export \
  -inkey "$TMP_DIR/key.pem" \
  -in "$TMP_DIR/cert.pem" \
  -passout pass:vaultbar-local \
  -name "$CERT_NAME" \
  -out "$TMP_DIR/cert.p12"

echo "2/3 导入到当前用户登录钥匙串..."
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
security import "$TMP_DIR/cert.p12" -k "$KEYCHAIN" -P "vaultbar-local" -T /usr/bin/codesign -T /usr/bin/security

echo "3/3 设置为代码签名受信任证书..."
# 仅在用户本机信任此自签名代码签名证书，避免每次升级重设屏幕录制与辅助功能权限
security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$TMP_DIR/cert.pem" || true

echo "✓ 当前可用代码签名证书："
security find-identity -v -p codesigning
