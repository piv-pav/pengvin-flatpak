# PengVIn Flatpak packaging

Builds `dist/PengVIn-<version>-x86_64.flatpak` (version from `pengvin --version`) from upstream repositories around the
internet with a single multi-stage `Containerfile` and podman.

I personally don't like any compilers installed on my system, hence Podman as the build environment. It's ephimeral and reproducable.

This repository contains only the Flatpak manifest, wrapper scripts and build
recipe. It does not vendor or modify PengVIn's source code: the upstream tree is
cloned at build time and pinned by commit in the `Containerfile`. Change
`PENGVIN_REPO` / `PENGVIN_COMMIT` (or pass `--build-arg`) to build another
revision or git mirror.

## The Why

1. Because PengVIn is a fairly new project that is hacky and don't have much reputation yet, I prefer additional bubblewrap between the app and my system.
2. PengVIn requires patched version of RADV/mesa, and flatpak provides necessary isolation without messing with host system.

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
- glslang 16.7.0 from its GitHub release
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
flatpak install --user dist/PengVIn-0.3.4-x86_64.flatpak
flatpak run dev.pengvin.PengVIn
```

An optional toolchain extension lets PengVIn's Mods browser fetch and build
GTAHub source mods (VISE etc.) inside the Flatpak sandbox:

```sh
flatpak install --user dist/PengVIn-Build-Tools-x86_64.flatpak
```

The `dev.pengvin.PengVIn.BuildTools` extension (display name "PengVIn Build
Tools") bundles git 2.56, Info-ZIP unzip, GCC
16.2 C/C++ + binutils, pkg-config with a minimal sysroot from the Freedesktop
SDK, and Rust/Cargo 1.100.1 (~870 MB installed). The wrapper adds it to `PATH`
(and sets `CARGO_HOME`, `GIT_EXEC_PATH`, `PKG_CONFIG_*`) only when present;
without it the app still runs and prebuilt mods install.

## Release asset

The built files are `dist/PengVIn-0.3.4-x86_64.flatpak` and
`dist/PengVIn-Build-Tools-x86_64.flatpak`. Attach both to a GitHub release if you
publish builds, for example:

```sh
gh release create v0.3.4 dist/PengVIn-0.3.4-x86_64.flatpak \
  dist/PengVIn-Build-Tools-x86_64.flatpak --title PengVIn 0.3.4
```

If `PengVIn-Build-Tools` is already installed, it may not update because the
extension is built with the same tools as before.

`dist/`, `build/` and `cache/` are gitignored.

## Contents

- `pengvin` binary + patched RADV (Mesa 26.3.1, RADV-only, AMD).
- Prebuilt components: FSR4, FSR multi-frame generation, AMD Ray Regeneration,
  XeSS, XeFG, Apex NR. `pengvin setup` sees them as `current`.
- 6 built-in mods (Cheat Menu, Villain Wear, Spotify Radio, Wasted Extender,
  Radio volume, lobo claus), copied into `~/.local/share/PengVIn/mods` on
  first launch.
  Downloaded/built mods live in that same host-visible folder (shared with a
  native install), linked into the sandbox.

## Limitations

- Not bundled: DLSS/DLSSG (needs NVIDIA/Proton GPU captures), DLSSNR-AMD
  (RDNA 4 only; add `dlssnr` to the `setup` step if wanted) and
  `pengvin-priority` (needs root).
- Not bundled in 0.3.4: patched NVK (NVIDIA) and ANV (Intel). Each is a
  separate Mesa build with extra dependencies (LLVM, Rust for NVK). NVK also
  needs the patched Nouveau kernel module, which flatpak cannot install; if you
  already have that module it could work, but we have not built or tested an
  NVK bundle yet. Intel support is still experimental upstream. This bundle is
  AMD RADV-only for now.
- The runtime has no compiler/Rust/git and only ships bsdunzip (incompatible
  with PengVIn's `unzip -Z` check); source mod builds need the optional
  `PengVIn-Build-Tools` extension above. On-demand `setup` builds still need the SDK
  and are not supported; use `flatpak update` instead of in-app updates.
- Needs AVX2 CPU and AMD RDNA 2–4 (upstream 0.3.4 also supports NVIDIA and
  experimentally Intel Arc B, but this bundle only carries AMD RADV); game
  files must be supplied by you.
- No game filesystem access is pre-configured (only `/run/udev:ro` for
  controllers and `~/.local/share/PengVIn/mods` for mods); grant your dump path
  with
  `flatpak override --user --filesystem=/path/to/dump:ro dev.pengvin.PengVIn`.
- `dev.pengvin.PengVIn` is a placeholder app id.
