#!/usr/bin/env python3
"""Write the build-info.json pengvin expects for the bundled RADV from mesa.rs and mesa.patch."""
import hashlib
import json
import re
import sys

mesa_path, patch_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
mesa = open(mesa_path).read()
tag = re.search(r'pub const TAG: &str = "([^"]+)"', mesa).group(1)
commit = re.search(r'pub const COMMIT: &str = "([^"]+)"', mesa).group(1)

flags = re.search(r"fn flags\(self\) -> \[&'static str; 22\] \{(.*?)\n    \}", mesa, re.S).group(1)
vulkan, llvm, spirv = re.search(
    r'Self::Radv => \("([^"]+)", "([^"]+)", "([^"]+)"\)', flags
).groups()
array = re.search(r"\[(.*?)\]", flags, re.S).group(1)
values = []
for token in re.findall(r'"[^"]*"|\b[a-z]+\b', array):
    if token.startswith('"'):
        values.append(token[1:-1])
    else:
        values.append({"vulkan": vulkan, "llvm": llvm, "spirv": spirv}[token])
options = " ".join(values)

patch = open(patch_path, "rb").read()
foreign = ("src/nouveau/", "include/drm-uapi/nouveau_drm.h", "src/intel/")
keep = True
part = bytearray()
prefix = b"diff --git a/"
for line in patch.splitlines(keepends=True):
    if line.startswith(prefix):
        rest = line[len(prefix):].decode("utf-8", "replace")
        if " b/" in rest:
            old, new = rest.split(" b/", 1)
            keep = not (
                any(old.startswith(path) for path in foreign)
                and any(new.startswith(path) for path in foreign)
            )
        else:
            keep = True
    if keep:
        part.extend(line)

pin = f"{commit} {hashlib.sha256(part).hexdigest()}"
info = {"tag": tag, "commit": commit, "pin": pin, "options": options}
json.dump(info, open(out_path, "w"))
print(info)
