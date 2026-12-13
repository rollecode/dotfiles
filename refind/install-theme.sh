#!/usr/bin/env bash
# Install the darkmini rEFInd theme with icons rendered for wide screens.
# rEFInd doubles icon sizes above 1920 px wide (HIDPI_MIN in refind/screen.c)
# and stretches the theme's PNGs, so render them from the SVGs at that size.
set -euo pipefail

REFIND_DIR="${1:-/boot/efi/EFI/refind}"
THEME_DIR="$REFIND_DIR/themes/darkmini"
THEME_REPO="https://github.com/LightAir/darkmini.git"

# big_icon_size 128 and small_icon_size 32 in refind.conf, doubled
BIG_ICON=256
SMALL_ICON=64
# Selection tiles: big * 9 / 8 and small * 4 / 3 (menu.c)
BIG_TILE=288
SMALL_TILE=85

for cmd in git rsvg-convert magick; do
  if ! command -v "$cmd" >/dev/null; then
    echo "install-theme: $cmd is missing" >&2
    exit 1
  fi
done

if ! sudo test -d "$THEME_DIR"; then
  sudo git clone --depth 1 "$THEME_REPO" "$THEME_DIR"
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
sudo cp -r "$THEME_DIR/source" "$THEME_DIR/icons" "$THEME_DIR/selection_small.png" "$work/"
sudo chown -R "$(id -u)" "$work"
mkdir -p "$work/out/icons"

for svg in "$work"/source/os_*.svg "$work"/source/vol_*.svg; do
  name="$(basename "$svg" .svg)"
  [ -e "$work/icons/$name.png" ] || continue
  rsvg-convert -w "$BIG_ICON" -h "$BIG_ICON" "$svg" -o "$work/out/icons/$name.png"
done

for svg in "$work"/source/func_*.svg; do
  name="$(basename "$svg" .svg)"
  [ -e "$work/icons/$name.png" ] || continue
  rsvg-convert -w "$SMALL_ICON" -h "$SMALL_ICON" "$svg" -o "$work/out/icons/$name.png"
done

rsvg-convert -w "$BIG_TILE" -h "$BIG_TILE" "$work/source/selection_big.svg" -o "$work/out/selection_big.png"
# No SVG for the small tile; it is a soft blob, so scaling is invisible
if [ "$(magick identify -format %w "$work/selection_small.png")" != "$SMALL_TILE" ]; then
  magick "$work/selection_small.png" -filter Lanczos -resize "${SMALL_TILE}x${SMALL_TILE}!" "$work/out/selection_small.png"
fi

sudo cp -r "$work/out/." "$THEME_DIR/"
sync
echo "install-theme: rendered icons into $THEME_DIR"
