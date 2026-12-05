#!/usr/bin/env bash
# Vercel has no Flutter preinstalled: download the stable SDK, then build the
# web app into build/web. Used by vercel.json (install + build steps).
set -euo pipefail
FLUTTER_DIR="${FLUTTER_DIR:-.flutter}"
FLUTTER="$FLUTTER_DIR/bin/flutter"

case "${1:-build}" in
  install)
    command -v unzip >/dev/null 2>&1 || dnf install -y unzip >/dev/null 2>&1 || yum install -y unzip >/dev/null 2>&1 || true
    if [ ! -x "$FLUTTER" ]; then
      git clone --depth 1 -b stable https://github.com/flutter/flutter.git "$FLUTTER_DIR"
    fi
    "$FLUTTER" config --no-analytics >/dev/null
    "$FLUTTER" --version
    "$FLUTTER" pub get
    ;;
  build)
    # Vercel serves from the domain root, so base-href is "/".
    # --no-web-resources-cdn bundles CanvasKit so the PWA works offline.
    "$FLUTTER" build web --release --no-web-resources-cdn --base-href / \
      --dart-define=SANDALI_APK_URL="${SANDALI_APK_URL:-https://github.com/Jetsyyy/Sandali/releases/latest/download/sandali.apk}"
    ;;
esac
