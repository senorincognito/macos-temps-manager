#!/bin/zsh
# Renders AppIcon.icns into the project root.
set -euo pipefail
cd "$(dirname "$0")/.."
T=$(mktemp -d)
swiftc -O tools/make-icon.swift -o $T/make-icon 2>&1 | grep -v 'search path' || true
$T/make-icon $T/base.png
I=$T/AppIcon.iconset; mkdir $I
for s in 16 32 128 256 512; do
  sips -z $s $s $T/base.png --out $I/icon_${s}x${s}.png >/dev/null
  sips -z $((s*2)) $((s*2)) $T/base.png --out $I/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns $I -o AppIcon.icns
rm -rf $T
echo "Wrote AppIcon.icns"
