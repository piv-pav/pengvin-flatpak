#!/usr/bin/env python3
"""Add sha256 checksums to local file/archive sources in the Flatpak manifest.

Without an explicit checksum flatpak-builder's state cache treats local `path:`
sources as immutable, so changing the prebuilt deps tarballs would silently
reuse a cached module.
"""
import hashlib
import os
import re
import sys

folder = sys.argv[1]
manifest_path = os.path.join(folder, "dev.pengvin.PengVIn.yml")
lines = open(manifest_path).readlines()
out = []
kind = None
indent = ""
for line in lines:
    match = re.match(r"^(\s*)-\s+type:\s+(\w+)\s*$", line)
    if match:
        indent = match.group(1) + "  "
        kind = match.group(2)
        out.append(line)
        continue
    path_match = re.match(r"^(\s*)path:\s*(\S+)\s*$", line)
    if path_match and kind in ("file", "archive"):
        path = path_match.group(2)
        digest = hashlib.sha256(open(os.path.join(folder, path), "rb").read()).hexdigest()
        out.append(line)
        out.append(f"{path_match.group(1)}sha256: {digest}\n")
        continue
    out.append(line)
open(manifest_path, "w").writelines(out)
