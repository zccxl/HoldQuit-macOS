#!/bin/bash
# 新建本机签名证书“HoldQuit Dev”，存进登录钥匙串。只需要运行一次。
# 有了固定的签名，更新应用后不用重新授予辅助功能权限。
set -euo pipefail
NAME="HoldQuit Dev"

if security find-certificate -c "$NAME" >/dev/null 2>&1; then
  echo "证书“${NAME}”已经存在"
  exit 0
fi

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
PASS=$(/usr/bin/openssl rand -hex 16)

cat > "$TMP/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF

/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$TMP/cert.cnf" \
  -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -name "$NAME" \
  -passout "pass:$PASS" -out "$TMP/cert.p12"
security import "$TMP/cert.p12" -k "$(security default-keychain | tr -d ' "')" -P "$PASS" -T /usr/bin/codesign
echo "已新建证书“${NAME}”"
