#!/bin/zsh
# Build the mac-d icon set from mac-d.svg.
# Requires: node, Google Chrome (headless rasterizer), macOS sips + iconutil.
set -euo pipefail
cd "$(dirname "$0")"

CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

node make-icon.mjs

"$CHROME" --headless=new --disable-gpu --hide-scrollbars \
  --force-device-scale-factor=1 --default-background-color=00000000 \
  --window-size=1024,1024 --screenshot=icon-1024.png "file://$PWD/render.html" 2>/dev/null

rm -rf mac-d.iconset
mkdir -p mac-d.iconset
emit() { sips -z "$1" "$1" icon-1024.png --out "mac-d.iconset/$2" >/dev/null; }
emit 16   icon_16x16.png
emit 32   icon_16x16@2x.png
emit 32   icon_32x32.png
emit 64   icon_32x32@2x.png
emit 128  icon_128x128.png
emit 256  icon_128x128@2x.png
emit 256  icon_256x256.png
emit 512  icon_256x256@2x.png
emit 512  icon_512x512.png
cp       icon-1024.png mac-d.iconset/icon_512x512@2x.png

iconutil -c icns mac-d.iconset -o mac-d.icns

for s in 512 256 128 64 32 16; do
  sips -z $s $s icon-1024.png --out "mac-d-${s}.png" >/dev/null
done

echo "built: mac-d.icns + pngs"
