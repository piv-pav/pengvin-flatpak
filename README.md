# PengVIn Flatpak packaging

Builds `dist/PengVIn-x86_64.flatpak` from upstream repositories around the
internet with a single multi-stage `Containerfile` and podman.

This repository contains only the Flatpak manifest, wrapper scripts and build
recipe. It does not vendor or modify PengVIn's source code: the upstream tree is
cloned at build time and pinned by commit in the `Containerfile`. Change
`PENGVIN_REPO` / `PENGVIN_COMMIT` (or pass `--build-arg`) to build another
revision or git mirror.

## Build

Requires podman, network access and roughly the usual disk space for a Mesa
build.

```sh
podman build --security-opt seccomp=unconfined \
  --cap-add SYS_ADMIN --cap-add NET_ADMIN \
  -o type=local,dest=dist .
```

The extra caps are only for bubblewrap inside the flatpak-builder sandbox
(`packaging/flatpak/flatpak-bwrap.py` rewrites its sandbox args for an
unprivileged podman build).

The build fetches:

- PengVIn source from its git mirror (pinned commit, see `Containerfile`)
- Mesa 26.3.1 from `gitlab.freedesktop.org` plus the pinned `libdrm` and
  `wayland-protocols` archives
- PyYAML from `files.pythonhosted.org`
- the GPU components PengVIn's `setup` command downloads during the build
- Rust toolchain and crates from their upstream sources

Stages:

1. `rust-build` (Debian trixie, glibc 2.41): clones PengVIn, compiles
   `pengvin` with `--no-default-features --features launcher` and
   `-C target-cpu=x86-64-v3`, plus the 5 built-in mods.
2. `components` (Fedora 45 for glslang 16): runs `pengvin setup` to fetch and
   build FSR4 + frame-gen, FSR-MFG shim, AMD Ray Regeneration, XeSS, XeFG and
   Apex NR.
3. `flatpak-build` (Fedora 45 + Freedesktop SDK 26.08): builds the patched RADV
   (Mesa 26.3.1 + the upstream `patches/mesa.patch`) inside the flatpak sandbox,
   adds the prebuilt components, icons and docs, exports and bundles.

## Install / run

```sh
flatpak install --user dist/PengVIn-x86_64.flatpak
flatpak run dev.pengvin.PengVIn
```

## Release asset

The built file is `dist/PengVIn-x86_64.flatpak`. Attach it to a GitHub release
if you publish builds, for example:

```sh
gh release create v0.3.3 dist/PengVIn-x86_64.flatpak --title PengVIn 0.3.3
```

`dist/`, `build/` and `cache/` are gitignored.

## Contents

- `pengvin` binary + patched RADV (Mesa 26.3.1, RADV-only, AMD).
- Prebuilt components: FSR4, FSR multi-frame generation, AMD Ray Regeneration,
  XeSS, XeFG, Apex NR. `pengvin setup` sees them as `current`.
- 5 built-in mods (Cheat Menu, Villain Wear, Spotify Radio, Wasted Extender,
  Radio volume), copied into `~/.local/share/PengVIn/mods` on first launch.
  Downloaded/built mods live in that same host-visible folder (shared with a
  native install), linked into the sandbox.

## Limitations

- Not bundled: DLSS/DLSSG (needs NVIDIA/Proton GPU captures), DLSSNR-AMD
  (RDNA 4 only; add `dlssnr` to the `setup` step if wanted), patched NVK
  (NVIDIA) and `pengvin-priority` (needs root).
- The Flatpak runtime has no compiler/Rust/curl/unzip/git, so on-demand setup
  builds and source mod builds don't work in the sandbox; use `flatpak update`
  instead of in-app updates.
- Needs AVX2 CPU and AMD RDNA 2–4; game files must be supplied by you.
- No game filesystem access is pre-configured (only `/run/udev:ro` for
  controllers and `~/.local/share/PengVIn/mods` for mods); grant your dump path
  with
  `flatpak override --user --filesystem=/path/to/dump:ro dev.pengvin.PengVIn`.
- `dev.pengvin.PengVIn` is a placeholder app id.
