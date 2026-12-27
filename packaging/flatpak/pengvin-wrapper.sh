#!/bin/sh
# PengVIn expects deps and mods in $XDG_DATA_HOME/PengVIn. The Flatpak bundles
# the patched RADV and GPU components read-only under /app, and the built-in
# mods as packages, so link/copy them into place before the app starts.
set -e
data="${XDG_DATA_HOME:-}"
case $data in
  /*) ;;
  *) data="$HOME/.local/share" ;;
esac
deps="$data/PengVIn/deps"
mkdir -p "$deps"
if [ ! -e "$deps/mesa-inst" ] && [ ! -L "$deps/mesa-inst" ]; then
  ln -s /app/lib/pengvin/radv "$deps/mesa-inst"
fi
if [ -d /app/lib/pengvin/deps ]; then
  for component in /app/lib/pengvin/deps/*; do
    name=${component##*/}
    if [ ! -e "$deps/$name" ] && [ ! -L "$deps/$name" ]; then
      ln -s "$component" "$deps/$name"
    fi
  done
fi
# Keep mods in the host's ~/.local/share/PengVIn/mods (exposed by the filesystem
# permission) instead of the sandboxed app data: downloaded and built mods stay
# visible outside the Flatpak and shared with a native install.
mods="$data/PengVIn/mods"
host_mods="$HOME/.local/share/PengVIn/mods"
mkdir -p "$host_mods"
if [ "$mods" != "$host_mods" ] && [ -d "$mods" ] && [ ! -L "$mods" ]; then
  cp -an "$mods/." "$host_mods/"
  rm -rf "$mods"
fi
if [ ! -e "$mods" ] && [ ! -L "$mods" ]; then
  ln -s "$host_mods" "$mods"
fi
if [ -d /app/share/pengvin/mods ]; then
  for package in /app/share/pengvin/mods/*; do
    name=${package##*/}
    if [ ! -e "$mods/$name" ]; then
      cp -a "$package" "$mods/$name"
    fi
  done
fi
exec /app/libexec/pengvin/pengvin "$@"
