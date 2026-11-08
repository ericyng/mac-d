# mac-d — app icon

Icon for **mac-d**, an md notes app: a folded paper note on a graphite squircle
with an amber markdown mark (arrow + rule).

![preview](preview.png)

## Files

| File | Use |
| --- | --- |
| `mac-d.svg` | Source of truth. 1024 canvas, 824 content square, superellipse n=5, flat vector, no embedded raster |
| `mac-d.icns` | Ready-to-use macOS icon (16 → 1024 @2x) |
| `mac-d.iconset/` | Same sizes as PNG, for Xcode / `iconutil` |
| `icon-1024.png`, `mac-d-512/256/128/64/32/16.png` | Master PNG plus pre-scaled exports |
| `preview.html`, `preview.png` | Size ramp and in-Dock mock |
| `make-icon.mjs` | Generates `mac-d.svg` (geometry, gradients, squircle path) |
| `build.sh` | Regenerates SVG → PNG → `.iconset` → `.icns` |
| `variants/` | Three explored alternates, kept in case you want to swap |

## Rebuild

```sh
./build.sh            # needs node + Google Chrome + macOS sips/iconutil
```

Edit `make-icon.mjs` (colors, mark size, sheet geometry) and re-run.

## Use it

SwiftUI / Xcode — drag `mac-d.iconset` onto the app icon well in
*Assets.xcassets › AppIcon*, or point `CFBundleIconFile` at `mac-d.icns`:

```xml
<key>CFBundleIconFile</key>
<string>mac-d</string>
```

Copy it into a bundle:

```sh
cp mac-d.icns MyApp.app/Contents/Resources/
```

Dock / Finder / `open` will pick it up once the bundle is rebuilt and
LaunchServices has re-read it (`touch MyApp.app`).

macOS also rounds and shadows this asset itself, so the squircle is already
inset on Apple's 824/1024 grid — don't add your own mask or padding.

## Palette

| Role | Value |
| --- | --- |
| Squircle | `#2C2F37` → `#171A1F` → `#0A0B0E` |
| Paper | `#FFFFFF` → `#EFEBE0` |
| Mark | `#FFC95F` → `#F08A12` |
| Note lines | `#1A1C21` at 26 / 21 / 15 % |

## Alternates

`variants/A.svg` restrained arrow · `variants/B.svg` markdown badge ·
`variants/C.svg` md monogram · `variants/D.svg` large md monogram.
See `variants/compare.png`. To promote one, copy its body into
`make-icon.mjs` and rebuild.
