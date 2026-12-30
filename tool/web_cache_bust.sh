#!/usr/bin/env bash
# Stamp the Flutter web build so Cloudflare/browser caches fetch the new JS.
set -euo pipefail
cd "$(dirname "$0")/.."
BUILD_WEB="${1:-build/web}"
VER="$(date +%Y%m%d%H%M%S)"
sed -i "s#flutter_bootstrap.js?v=[A-Za-z0-9._-]*#flutter_bootstrap.js?v=${VER}#g" "$BUILD_WEB/index.html"
sed -i "s#main\.dart\.js#main.dart.js?v=${VER}#g" "$BUILD_WEB/flutter_bootstrap.js"
sed -i "s#favicon\.png?v=[A-Za-z0-9._-]*#favicon.png?v=${VER}#g; s#manifest\.json?v=[A-Za-z0-9._-]*#manifest.json?v=${VER}#g; s#icons/Icon-192\.png?v=[A-Za-z0-9._-]*#icons/Icon-192.png?v=${VER}#g" "$BUILD_WEB/index.html"
echo "web cache-bust stamped: $VER"
