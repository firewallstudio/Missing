#!/bin/bash
# Missing Video simgesini (Resources/VideoAppIcon.icns) yeniden üretir. Çizim: tools/make-video-icon.swift
#   tools/make-video-icon.sh [çıkış.icns]
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-Resources/VideoAppIcon.icns}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
DEV="$(xcode-select -p 2>/dev/null || true)"
if [[ -z "${SDKROOT:-}" && "$DEV" == */CommandLineTools ]]; then
  for s in MacOSX26.5 MacOSX26 MacOSX15.5 MacOSX15; do
    if [[ -d "$DEV/SDKs/$s.sdk" ]]; then export SDKROOT="$DEV/SDKs/$s.sdk"; break; fi
  done
fi
swiftc -O tools/make-video-icon.swift -o "$WORK/make-video-icon"
"$WORK/make-video-icon" Resources/Leaf@2x.png "$WORK/VideoAppIcon.iconset"
iconutil -c icns "$WORK/VideoAppIcon.iconset" -o "$OUT"
echo "✔ $OUT"
