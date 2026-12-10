#!/bin/sh
# Builds the Nautilus hold shim into ~/.local/lib.
set -e
mkdir -p "$HOME/.local/lib"
cc -shared -fPIC -O2 -o "$HOME/.local/lib/nautilus-hold.so" "$(dirname "$0")/nautilus-hold.c" $(pkg-config --cflags --libs gio-2.0) -ldl
