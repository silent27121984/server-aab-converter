#!/usr/bin/env bash
# Install AAB converter on Linux server (81.177.135.132 or any VPS).
# Safe alongside football server: football uses :8081; AAB uses :8082 + nginx /aab/ only.
#
# Usage (on server as root):
#   cd /path/to/server-aab-converter
#   bash deploy/install-on-server.sh
#
set -euo pipefail

if [[ "${EUID:-0}" -ne 0 ]]; then
  echo "Run as root: sudo bash deploy/install-on-server.sh"
  exit 1
fi

INSTALL_DIR="${INSTALL_DIR:-/root/server-aab-converter}"
SERVICE_PORT="${SERVICE_PORT:-8082}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "==> Installing to $INSTALL_DIR (port $SERVICE_PORT, localhost only via nginx /aab/)"

if ! command -v java >/dev/null 2>&1; then
  echo "==> Installing OpenJDK..."
  if command -v apt-get >/dev/null 2>&1; then
    apt-get update -qq
    apt-get install -y openjdk-17-jre-headless curl ca-certificates
  elif command -v dnf >/dev/null 2>&1; then
    dnf install -y java-17-openjdk-headless curl
  else
    echo "Install Java 17+ manually and re-run."
    exit 1
  fi
fi

NODE_MAJOR=0
if command -v node >/dev/null 2>&1; then
  NODE_MAJOR="$(node -p "Number(process.versions.node.split('.')[0])")"
fi
if [[ "$NODE_MAJOR" -lt 18 ]]; then
  echo "==> Installing Node.js 20..."
  if command -v apt-get >/dev/null 2>&1; then
    curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
    apt-get install -y nodejs
  else
    echo "Install Node.js 18+ manually and re-run."
    exit 1
  fi
fi

SRC_REAL="$(cd "$SRC_DIR" && pwd -P)"
INSTALL_REAL="$(mkdir -p "$INSTALL_DIR" && cd "$INSTALL_DIR" && pwd -P)"

if [[ "$SRC_REAL" != "$INSTALL_REAL" ]]; then
  if command -v rsync >/dev/null 2>&1; then
    rsync -a --delete \
      --exclude node_modules \
      --exclude work \
      --exclude .env \
      "$SRC_DIR/" "$INSTALL_DIR/"
  else
    echo "==> rsync not found, installing..."
    apt-get install -y rsync
    rsync -a --delete \
      --exclude node_modules \
      --exclude work \
      --exclude .env \
      "$SRC_DIR/" "$INSTALL_DIR/"
  fi
else
  echo "==> In-place install ($INSTALL_REAL), skipping file copy"
fi

cd "$INSTALL_DIR"

npm_install_with_retry() {
  local attempt registry_arg=""
  if [[ -n "${NPM_REGISTRY:-}" ]]; then
    registry_arg="--registry=$NPM_REGISTRY"
  fi
  npm config set fetch-timeout 600000 >/dev/null 2>&1 || true
  npm config set fetch-retries 5 >/dev/null 2>&1 || true
  for attempt in 1 2 3; do
    echo "==> npm install (attempt $attempt/3)..."
    if npm install --omit=dev $registry_arg; then
      return 0
    fi
    echo "==> npm failed, retry in 10s..."
    sleep 10
  done
  echo "==> npm install failed. Try manually:"
  echo "    NPM_REGISTRY=https://registry.npmmirror.com sudo -E bash deploy/install-on-server.sh"
  return 1
}

if [[ ! -d node_modules/express ]]; then
  npm_install_with_retry
fi

bash scripts/get-bundletool.sh 1.15.6
mkdir -p work/uploads keystore

if [[ ! -f keystore/debug.keystore ]]; then
  echo "==> Creating debug keystore for signed universal APK..."
  keytool -genkey -v -keystore keystore/debug.keystore -storepass android \
    -alias androiddebugkey -keypass android -keyalg RSA -keysize 2048 -validity 10000 \
    -dname "CN=Android Debug,O=Android,C=US"
fi

cat > .env <<EOF
PORT=$SERVICE_PORT
BUNDLETOOL_JAR=./bundletool/bundletool-all-1.15.6.jar
WORK_DIR=./work
SIGNING_ENABLED=true
KEYSTORE_PATH=./keystore/debug.keystore
KEY_ALIAS=androiddebugkey
KEYSTORE_PASSWORD=android
KEY_PASSWORD=android
EOF
chmod 600 .env

cp deploy/aab-converter.service /etc/systemd/system/aab-converter.service
sed -i "s|/root/server-aab-converter|$INSTALL_DIR|g" /etc/systemd/system/aab-converter.service

systemctl daemon-reload
systemctl enable aab-converter
systemctl restart aab-converter

sleep 2
if curl -sf "http://127.0.0.1:${SERVICE_PORT}/health" | grep -q '"ok":true'; then
  echo "==> Service OK: http://127.0.0.1:${SERVICE_PORT}/health"
else
  echo "==> WARNING: health check failed. Run: journalctl -u aab-converter -n 50 --no-pager"
  exit 1
fi

NGINX_SNIPPET="/etc/nginx/snippets/easyapktool-aab.conf"
if command -v nginx >/dev/null 2>&1; then
  cp deploy/nginx-aab-location.conf "$NGINX_SNIPPET"
  echo ""
  echo "==> Nginx snippet installed: $NGINX_SNIPPET"
  echo "    Add ONE line inside your existing server { } (football site), e.g.:"
  echo "      include $NGINX_SNIPPET;"
  echo "    Then: nginx -t && systemctl reload nginx"
  echo ""
  echo "    Public URL for the app: http://YOUR_SERVER_IP/aab/convert"
else
  echo "==> nginx not found — configure reverse proxy to 127.0.0.1:${SERVICE_PORT} manually."
fi

echo "==> Done. Football and other services were not modified."
