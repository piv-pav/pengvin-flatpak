#!/bin/sh
# flatpak-builder calls `flatpak build-export`, whose icon validator sandbox
# does not survive inside an unprivileged podman build; validate on the host.
if [ "$1" = "build-export" ]; then
  shift
  exec /usr/bin/flatpak.real build-export --disable-sandbox "$@"
fi
exec /usr/bin/flatpak.real "$@"
