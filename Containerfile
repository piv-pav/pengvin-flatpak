# Multi-stage build for the PengVIn Flatpak.
#
#   podman build --security-opt seccomp=unconfined \
#     --cap-add SYS_ADMIN --cap-add NET_ADMIN \
#     -o type=local,dest=dist .
#
# The caps are only for bubblewrap, which flatpak-builder uses inside the
# build container (see packaging/flatpak/flatpak-bwrap.py).

# --- pengvin binary + built-in mods -----------------------------------------
FROM docker.io/library/debian:trixie AS rust-build

ARG PENGVIN_REPO=https://oak.radicle.garden/z2K8fticzSEZb5PF9YDFk2GHY3V3b.git
ARG PENGVIN_COMMIT=149cd17dafac8f2fd6c04a66b6559f3195464c99

ENV RUSTUP_HOME=/opt/rustup \
    CARGO_HOME=/opt/cargo \
    PATH=/opt/cargo/bin:$PATH

RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      build-essential git pkg-config curl xz-utils ca-certificates cmake \
      libvulkan-dev libasound2-dev \
      libx11-dev libxcursor-dev libxi-dev libxrandr-dev libxss-dev \
      libxshmfence-dev libxcb1-dev libwayland-dev libxkbcommon-dev libxkbcommon-x11-dev \
      libfontconfig-dev libpulse-dev libpipewire-0.3-dev \
      libdbus-1-dev libcurl4-openssl-dev libssl-dev \
 && rm -rf /var/lib/apt/lists/*

# Upstream 0.3.4 shaders need glslang 16; Debian trixie packages 15.1.
RUN mkdir -p /tmp/glslang \
 && curl -sSfL -o /tmp/glslang.tar.gz \
      https://github.com/KhronosGroup/glslang/releases/download/16.7.0/glslang-16.7.0-linux-x86_64-release.tar.gz \
 && echo "d0b5b4e5c49555481787cbe609dc1852e5b3c2c077d2ff2c1c1286f2d8697b9c  /tmp/glslang.tar.gz" | sha256sum -c - \
 && tar xzf /tmp/glslang.tar.gz -C /tmp/glslang \
 && install -m755 /tmp/glslang/bin/glslang /usr/local/bin/glslang \
 && ln -s glslang /usr/local/bin/glslangValidator \
 && rm -rf /tmp/glslang /tmp/glslang.tar.gz

RUN curl -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path --profile minimal \
      --default-toolchain 1.100.1 --component rustfmt,clippy

# Upstream source is fetched at build time; this repository only holds the
# Flatpak recipe and packaging files.
RUN git -c advice.detachedHead=false clone "$PENGVIN_REPO" /src \
 && git -C /src checkout "$PENGVIN_COMMIT"
WORKDIR /src
ENV RUSTFLAGS="-C target-cpu=x86-64-v3" \
    CARGO_TARGET_DIR=/build/target
SHELL ["/bin/bash", "-c"]

RUN cargo build --release --locked -p pengvin --no-default-features --features launcher \
 && /build/target/release/pengvin --version \
 && cargo build --release --locked \
      -p cheat-menu -p villain-wear -p spotify-radio -p wasted-extender -p radio-volume -p lobo-claus \
 && mkdir -p /out/mods \
 && stage() { \
      id=$1; artifact=$2; library=$3; folder=$4; shift 4; \
      dest="/out/mods/$id"; mkdir -p "$dest"; : > "$dest/.pengvin-build"; \
      install -m755 "/build/target/release/$artifact" "$dest/$library"; \
      for extra in "$@"; do install -m644 "/src/$folder/$extra" "$dest/$extra"; done; \
    } \
 && stage cheat-menu libcheat_menu.so libcheat_menu.so mods/cheat-menu mod.toml icon.svg \
 && stage villain-wear libvillain_wear.so libvillain_wear.so mods/villain-wear mod.toml icon.svg release-render.txt \
 && stage spotify-radio libspotify_radio.so spotify-radio.so mods/spotify-radio mod.toml icon.svg \
 && stage wasted-extender libwasted_extender.so libwasted_extender.so mods/wasted-extender mod.toml icon.svg \
 && stage radio-volume libradio_volume.so libradio_volume.so mods/radio-volume mod.toml icon.svg \
 && stage lobo-claus liblobo_claus.so liblobo_claus.so mods/lobo-claus mod.toml icon.png

RUN /build/target/release/pengvin --version | cut -d' ' -f2 > /out/version

# Slim Rust toolchain for building GTAHub source mods inside the Flatpak.
RUN tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner \
      -C /opt/rustup/toolchains/1.100.1-x86_64-unknown-linux-gnu \
      --exclude='./bin/clippy-driver' --exclude='./bin/cargo-clippy' \
      --exclude='./bin/rustfmt' --exclude='./bin/cargo-fmt' --exclude='./bin/rustdoc' \
      --exclude='./bin/rust-gdb' --exclude='./bin/rust-gdbgui' --exclude='./bin/rust-lldb' \
      --exclude='./share' \
      -czf /out/rust-toolchain.tar.gz .

# --- prebuilt GPU components (FSR4, MFG, RR, XeSS, XeFG, Apex NR) ------------
# Fedora 45 for glslang 16 (GL_EXT_float_e4m3) needed by Ray Regeneration 0.3.2.
FROM registry.fedoraproject.org/fedora:45 AS components

RUN dnf install -y --setopt=install_weak_deps=False \
      curl unzip patch tar xz which python3 \
      gcc gcc-c++ cmake ninja-build glslang vulkan-loader-devel vulkan-headers \
      spirv-tools mingw64-gcc \
 && dnf clean all

COPY --from=rust-build /build/target/release/pengvin /usr/local/bin/pengvin
ENV HOME=/tmp/home \
    XDG_DATA_HOME=/tmp/home/.local/share \
    XDG_CONFIG_HOME=/tmp/home/.config \
    XDG_CACHE_HOME=/tmp/home/.cache \
    XDG_STATE_HOME=/tmp/home/.local/state

RUN mkdir -p "$HOME" \
 && pengvin setup fsr4 fsr-mfg ray-regeneration xess xefg apex-nr \
 && mkdir -p /out/deps \
 && cp -a "$XDG_DATA_HOME/PengVIn/deps/fsr4" \
          "$XDG_DATA_HOME/PengVIn/deps/xess" \
          "$XDG_DATA_HOME/PengVIn/deps/xefg" \
          "$XDG_DATA_HOME/PengVIn/deps/rr" \
          "$XDG_DATA_HOME/PengVIn/deps/apex-nr" \
          /out/deps/

# Info-ZIP unzip: the Freedesktop runtime ships bsdunzip, whose `-Z` zipinfo mode
# PengVIn's mod browser relies on rejects `-Z` without extra options.
FROM docker.io/library/debian:trixie AS unzip
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends unzip \
 && rm -rf /var/lib/apt/lists/*

# --- Flatpak: patched RADV + bundled artifacts -------------------------------
FROM registry.fedoraproject.org/fedora:45 AS flatpak-build

RUN dnf install -y --setopt=install_weak_deps=False \
      flatpak flatpak-builder bubblewrap git patch xz tar python3 \
 && dnf clean all

RUN flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo \
 && flatpak install --system -y --noninteractive flathub \
      org.freedesktop.Platform//26.08 org.freedesktop.Sdk//26.08

COPY packaging/flatpak/flatpak-bwrap.py /usr/local/bin/flatpak-bwrap.py
COPY packaging/flatpak/flatpak-cli.sh /usr/local/bin/flatpak-cli.sh
RUN chmod 755 /usr/local/bin/flatpak-bwrap.py /usr/local/bin/flatpak-cli.sh \
 && mv /usr/bin/bwrap /usr/bin/bwrap.orig \
 && ln -s /usr/local/bin/flatpak-bwrap.py /usr/bin/bwrap \
 && mv /usr/bin/flatpak /usr/bin/flatpak.real \
 && cp /usr/local/bin/flatpak-cli.sh /usr/bin/flatpak

WORKDIR /build/context
COPY packaging/flatpak/dev.pengvin.PengVIn.yml \
     packaging/flatpak/stamp-checksums.py \
     packaging/flatpak/pengvin-wrapper.sh \
     packaging/flatpak/dev.pengvin.PengVIn.desktop \
     packaging/flatpak/dev.pengvin.PengVIn-title.desktop \
     packaging/flatpak/dev.pengvin.PengVIn.BuildTools.metainfo.xml ./
COPY --from=rust-build /src/patches/mesa.patch /src/LICENSE /src/README.md \
     /src/THIRD-PARTY.md /src/config.example.toml ./
COPY --from=rust-build /src/crates/pengvin-gui/assets/icon-256.png \
     /src/crates/pengvin-gui/assets/icon-512.png ./
COPY --from=rust-build /build/target/release/pengvin ./pengvin
COPY --from=rust-build /out/mods ./pengvin-mods
COPY --from=rust-build /out/version ./version
COPY --from=rust-build /out/rust-toolchain.tar.gz ./pengvin-rust-toolchain.tar.gz
COPY --from=components /out/deps ./pengvin-deps
COPY --from=rust-build /src/crates/pengvin-core/src/mesa.rs /build/mesa.rs
COPY packaging/flatpak/build-info.py /build/build-info.py
COPY --from=unzip /usr/bin/unzip ./unzip

RUN python3 /build/build-info.py /build/mesa.rs /build/context/mesa.patch /build/context/build-info.json \
 && tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -czf pengvin-deps.tar.gz pengvin-deps \
 && tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -czf pengvin-mods.tar.gz pengvin-mods \
 && python3 /build/context/stamp-checksums.py /build/context

RUN --mount=type=cache,target=/build/cache \
    flatpak-builder --force-clean --disable-rofiles-fuse \
      --repo=/build/repo --state-dir=/build/cache/state \
      /build/cache/out /build/context/dev.pengvin.PengVIn.yml \
 && mkdir -p /out \
 && flatpak build-bundle /build/repo "/out/PengVIn-$(cat version)-x86_64.flatpak" dev.pengvin.PengVIn \
 && flatpak build-bundle --runtime /build/repo /out/PengVIn-Build-Tools-x86_64.flatpak dev.pengvin.PengVIn.BuildTools stable

FROM scratch AS bundle
COPY --from=flatpak-build /out/ /
