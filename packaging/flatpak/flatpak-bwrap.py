#!/usr/bin/env python3
# Installed as /usr/bin/bwrap with the real binary at /usr/bin/bwrap.orig.
# flatpak-builder/flatpak run their sandboxes through bubblewrap. Inside an
# unprivileged container build (podman build) bwrap cannot create/own the
# pid/userns or mount a fresh proc/devpts, so rewrite those args to bind the
# container's own /proc and /dev and skip the extra namespace unshares.
import os
import sys

REAL = "/usr/bin/bwrap.orig" if os.path.exists("/usr/bin/bwrap.orig") else "/usr/bin/bwrap"


def rewrite(tokens):
    out = []
    i = 0
    while i < len(tokens):
        token = tokens[i]
        if token == "--proc" and i + 1 < len(tokens) and tokens[i + 1] == "/proc":
            out += ["--ro-bind", "/proc", "/proc"]
            i += 2
        elif token == "--dev" and i + 1 < len(tokens) and tokens[i + 1] == "/dev":
            out += ["--dev-bind", "/dev", "/dev"]
            i += 2
        elif token in ("--unshare-pid", "--unshare-user", "--disable-userns"):
            i += 1
        else:
            out.append(token)
            i += 1
    return out


args = sys.argv[1:]
if len(args) >= 2 and args[0] == "--args":
    fd = int(args[1])
    rest = args[2:]
    buf = b""
    while True:
        chunk = os.read(fd, 65536)
        if not chunk:
            break
        buf += chunk
    parts = buf.split(b"\0")
    if parts and parts[-1] == b"":
        parts.pop()
    tokens = [part.decode() for part in parts]
    args = rewrite(tokens) + rest
else:
    args = rewrite(args)

os.execv(REAL, ["bwrap"] + args)
