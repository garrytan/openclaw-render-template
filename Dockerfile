# Image build pipeline (keep this diagram in sync with the stages below; see
# CLAUDE.md "Baked tools"):
#
#  baked-tools.env (repo; the single pin source: versions, checksums, MONOLITH_REV, PG_MAJOR, KICAD_MAJOR, CAD*, BLENDER*, UV_VERSION, ATOPILE_VERSION, SCIKIT_RF_VERSION)
#       │ COPY                                   │ COPY
#       ▼                                        ▼
#  ┌─ stage pins (node:<pinned digest>) ─┐  ┌─ stage tools (node:<pinned digest>) ──────────────┐
#  │ /monolith.env = MONOLITH_* lines     │  │ apt: ca-certificates curl unzip (build-only)      │
#  │ /pg.env       = PG_MAJOR line        │  │ . baked-tools.env → arch case → dl() + sha*sum -c │
#  │ /kicad.env    = KICAD_MAJOR line     │  │  → /out/usr/local/bin/{caddy,tailscale,tailscaled,│
#  │ /cad.env      = CADQUERY/TRIMESH/    │  │     bun,bunx→bun,ngrok,gh} ;                      │
#  │                 NUMPY_VERSION lines  │  │     /out/etc/baked-tools.env,                     │
#  │ /blender.env  = BLENDER_* lines      │  │     /out/etc/tailscale/syspolicy.json             │
#  │ /hw-sim.env   = UV/ATOPILE/SCIKIT_RF │  └─────────────────────────┬─────────────────────────┘
#  │ (each file changes only when its own │                            │
#  │  pins change, so downstream caches   │                            │
#  │  survive unrelated pin bumps)        │                            │
#  └──────┬─────────────┬───────────┬─────┴───────┬─────────────┐      │
#         │/monolith.env│/pg,/kicad │ /cad.env    │ /blender.env│/hw-sim.env
#         ▼             │           ▼             ▼             ▼      │
#  ┌─ stage rust-toolchain (rust:<pinned digest>) ──┐  ┌─ stage cad-venv (node:<pinned digest>) ──┐
#  │ minimal profile + aarch64-unknown-linux-gnu    │  │ apt: python3 python3-venv (build-only)   │
#  │ /usr/local/{rustup,cargo} (chmod -R go-w)      │  │ pip --only-binary=:all: --require-hashes │
#  └──────┬─────────────────────────────────────────┘  │   --no-deps -r cad-requirements.txt      │
#         │ FROM rust-toolchain                        │   + pip check → /usr/local/cad-venv(go-w)│
#         ▼                                            └──────────────────────────┬───────────────┘
#  ┌─ stage monolith-build (FROM rust-toolchain) ────┐  ┌─ stage blender (node:<pinned digest>) ──┐
#  │ apt: perl make ; cargo install --git Y2Z/monolith│  │ apt: ca-certificates curl xz-utils      │
#  │   --rev $MONOLITH_REV --locked → /opt/monolith  │  │ amd64: dl + sha256sum -c → /out/opt/    │
#  └──────┬──────────────────────────────────────────┘  │   blender (go-w; GPU-only Cycles blobs  │
#         │                                             │   pruned) + /out/usr/local/bin/blender; │
#         │  ┌─ stage uv-bin (ghcr.io/astral-sh/uv:<pinned digest>) ──┐                           │
#         │  │ build-only multi-arch uv binary (never copied to final)│                           │
#         │  └─────────────────────────┬──────────────────────────────┘                           │
#         │                            ▼                                                          │
#         │  ┌─ stage hw-sim (node:<pinned digest>) ──────────────────────────────────────────┐   │
#         │  │ uv tool install --python 3.12 atopile==$ATOPILE_VERSION → /opt/uv-{python,tools}│  │
#         │  │   + /out/usr/local/bin/ato; uv pip --only-binary :all: --require-hashes --no-deps│ │
#         │  │   -r sim-requirements.txt → /opt/ghw-venv-sim (7-pkg scikit-rf closure, a+rX,go-w)││
#         │  └──────────────────────────────────────────────┬─────────────────────────────────┘   │
#         │                 │                               │                     │
#  ┌─ final (node:<pinned digest>) ──┼─ layer order is load-bearing ──────────────┼──┐
#  │ 1 apt line (git curl … tmux)                UNCHANGED                        │  │
#  │ 2 NEW apt/PGDG/backports RUN (reads /pg.env, /kicad.env):                    │  │
#  │   ca-certificates openssl gpg jq git-lfs psmisc util-linux; PGDG key         │  │
#  │   fingerprint check;                                                         │  │
#  │   poppler-utils fontconfig fonts-noto-cjk (PDF text/render, CJK fonts);      │  │
#  │   tesseract-ocr tesseract-ocr-eng (offline English OCR for scanned PDFs);    │  │
#  │   ffmpeg (ffmpeg, ffprobe: audio and video jobs);                            │  │
#  │   zstd unzip zip xz-utils sqlite3 ripgrep imagemagick (archive,              │  │
#  │   search, database and image tools for the agent);                           │  │
#  │   libatk1.0-0 libatk-bridge2.0-0 libcups2 libxcomposite1                     │  │
#  │   libxdamage1 libatspi2.0-0 libnss3 libnspr4 libgbm1                         │  │
#  │   libxkbcommon0 libxrandr2 libasound2 libpango-1.0-0 libcairo2               │  │
#  │   (runtime libraries for a Chrome kept on /data);                            │  │
#  │   pkg-config libudev-dev libusb-1.0-0-dev cmake clang libclang-dev           │  │
#  │   (Rust hardware/USB/FFI/bindgen/ONNX native build dependencies);            │  │
#  │   gcc-aarch64-linux-gnu libc6-dev-arm64-cross (non-arm64 hosts only:         │  │
#  │   ARM64 cross-compiler and sysroot for aarch64-unknown-linux-gnu);           │  │
#  │   libgl1 libglu1-mesa libxrender1 dbus-x11 libegl1 libglib2.0-0              │  │
#  │   libx11-6 libxi6 libxxf86vm1 libxfixes3 libsm6 libice6 libxext6             │  │
#  │   (headless GL/EGL/X11/GLib libs for cad-venv, Blender, and atopile;         │  │
#  │   dbus-x11 satisfies KiCad's session-bus dep without pulling systemd);       │  │
#  │   ngspice gmsh calculix-ccx atlc verilator yosys librsvg2-bin                │  │
#  │   (Tier-2 SPICE, 3D tetrahedral mesh/FEA, 2D EM, RTL lint/synth, SVG);       │  │
#  │   xvfb xauth x11-utils x11-xkb-utils xfonts-utils (a virtual                 │  │
#  │   X display for the agent's headed browser; every binary                     │  │
#  │   checked with command -v, xvfb-run smoke);                                  │  │
#  │   postgresql-client-$PG_MAJOR (client only);                                 │  │
#  │   kicad/bookworm-backports ($KICAD_MAJOR headless kicad-cli, no libraries/   │  │
#  │   3D packages/docs);                                                         │  │
#  │   purge gpg; git lfs install --system; smoke   (ABOVE npm layers:            │  │
#  │   alphaclaw pin bumps never re-fetch apt or move the PG/KiCad minor)         │  │
#  │ 3 npm -g claude-code@pin; npm -g @circleback/cli@pin                         │  │
#  │ 3b COPY --from=rust-toolchain /usr/local/{rustup,cargo} +                    │  │
#  │    ENV RUSTUP_HOME/CARGO_HOME/PATH + /etc/profile.d/rust.sh +                │  │
#  │    /usr/local/cargo/bin/rustc fallback wrapper (non-arm64 aarch64 linker)    │  │
#  │ 3c COPY --from=cad-venv /usr/local/cad-venv /usr/local/cad-venv  ◄───────────┘  │
#  │ 3d COPY --from=blender /out/opt/ /opt/ + /out/usr/local/bin/ /usr/local/bin/    │
#  │ 3e COPY --from=hw-sim /opt/{uv-python,uv-tools,ghw-venv-sim} +                  │
#  │       /out/usr/local/bin/ (ato)                                                 │
#  │    (3b + 3c + 3d + 3e sit ABOVE package.json so alphaclaw bumps reuse all four) │
#  │ 4 COPY package.json; npm install            UNCHANGED                           │
#  │ 5 shims (/usr/bin/{openclaw,alphaclaw,claude,rustc,cargo,cad-python},           │
#  │    /usr/local/bin/cad-python wrapper, /usr/local/bin/{openclaw,alphaclaw})      │
#  │ 6 NEW COPY --from=tools bins + /etc/baked-tools.env +                           │
#  │       /etc/tailscale/syspolicy.json                  ◄──────────────────────────┘
#  │       COPY --from=monolith-build monolith            ◄──────────────────────────┘
#  │   RUN . /etc/baked-tools.env; every tool --version == pin +                     │
#  │       rustc host + aarch64 cross-compile ELF smoke + cad-python STEP/STL/       │
#  │       SVG/DXF + trimesh smoke + kicad-cli ERC/STEP + blender Cycles CPU/OIDN    │
#  │       PNG render + Tier-2 solvers (ngspice, gmsh, ccx, atlc, verilator, yosys,  │
#  │       rsvg-convert) + ato + /opt/ghw-venv-sim (skrf) smokes (fails the build)   │
#  │ 6b apt: djvulibre-bin (ddjvu, djvused, djvutxt: DjVu books to PDF; its own      │
#  │    small layer, so the big ones above stay cached)                              │
#  │ 7 COPY start.sh, failure-server.js; ENV PATH/TMPDIR…; mkdir /data/tmp;
#  │   EXPOSE 3000; ENTRYPOINT tini -g; CMD /start.sh   UNCHANGED
#  └─────────────────────────────────────────────────────────────────────────────────┘
#  Nothing in the image or start.sh launches tailscaled/caddy; no new ports or cron.
#  ENV adds GH_CONFIG_DIR=/data/.config/gh (gh's login survives redeploys),
#  RUSTUP_HOME=/usr/local/rustup, CARGO_HOME=/usr/local/cargo (container-scoped
#  Rust toolchain, never under /data), /usr/local/cargo/bin on PATH, and
#  ALPHACLAW_GATEWAY_ENV_PASSTHROUGH=GH_CONFIG_DIR,RUSTUP_HOME,CARGO_HOME.
#  Pins are a plain file, never ARG: Render turns every service env var into a
#  --build-arg, so an ARG default would be a dashboard-overridable pin.

# --- stage pins: split the manifest so each consumer's cache key depends only on its own pins
FROM node:24.24.0-bookworm-slim@sha256:57701ab7c5e907b8a28c043c4ae5dad66156fc2016bc05602f07d688cf2c0202 AS pins
COPY baked-tools.env /baked-tools.env
RUN set -eu; \
    grep '^MONOLITH_' /baked-tools.env > /monolith.env; test -s /monolith.env; \
    grep '^PG_MAJOR=' /baked-tools.env > /pg.env; test -s /pg.env; \
    grep '^KICAD_MAJOR=' /baked-tools.env > /kicad.env; test -s /kicad.env; \
    grep -E '^(CADQUERY|TRIMESH|NUMPY)_VERSION=' /baked-tools.env > /cad.env; test -s /cad.env; \
    grep '^BLENDER_' /baked-tools.env > /blender.env; test -s /blender.env; \
    grep -E '^(UV|ATOPILE|SCIKIT_RF)_VERSION=' /baked-tools.env > /hw-sim.env; test -s /hw-sim.env

# --- stage tools: download + checksum-verify the static release binaries (build tooling stays here)
FROM node:24.24.0-bookworm-slim@sha256:57701ab7c5e907b8a28c043c4ae5dad66156fc2016bc05602f07d688cf2c0202 AS tools
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl unzip && rm -rf /var/lib/apt/lists/*
COPY baked-tools.env /opt/baked-tools.env
# dash has no pipefail: every pipeline below ends in the command whose failure
# must abort the build (the sha*sum -c), so set -e catches it.
RUN set -eu; \
    . /opt/baked-tools.env; \
    dl() { curl -fsSL --retry 5 --retry-all-errors --retry-max-time 180 --connect-timeout 20 -o "$2" "$1"; }; \
    arch="$(dpkg --print-architecture)"; \
    case "$arch" in \
      amd64) caddy_sha="$CADDY_SHA512_AMD64"; ts_sha="$TAILSCALE_SHA256_AMD64"; bun_arch=x64;     bun_sha="$BUN_SHA256_X64";     ngrok_asset="$NGROK_ASSET_AMD64"; ngrok_sha="$NGROK_SHA256_AMD64"; gh_sha="$GH_SHA256_AMD64" ;; \
      arm64) caddy_sha="$CADDY_SHA512_ARM64"; ts_sha="$TAILSCALE_SHA256_ARM64"; bun_arch=aarch64; bun_sha="$BUN_SHA256_AARCH64"; ngrok_asset="$NGROK_ASSET_ARM64"; ngrok_sha="$NGROK_SHA256_ARM64"; gh_sha="$GH_SHA256_ARM64" ;; \
      *) echo "unsupported architecture: $arch" >&2; exit 1 ;; \
    esac; \
    work="$(mktemp -d)"; cd "$work"; \
    mkdir -p /out/usr/local/bin /out/etc /out/etc/tailscale; \
    dl "https://github.com/caddyserver/caddy/releases/download/v${CADDY_VERSION}/caddy_${CADDY_VERSION}_linux_${arch}.tar.gz" caddy.tgz; \
    echo "${caddy_sha}  caddy.tgz" | sha512sum -c -; \
    tar -xzf caddy.tgz caddy; \
    install -m 0755 caddy /out/usr/local/bin/caddy; \
    dl "https://pkgs.tailscale.com/stable/tailscale_${TAILSCALE_VERSION}_${arch}.tgz" tailscale.tgz; \
    echo "${ts_sha}  tailscale.tgz" | sha256sum -c -; \
    tar -xzf tailscale.tgz --strip-components=1 "tailscale_${TAILSCALE_VERSION}_${arch}/tailscale" "tailscale_${TAILSCALE_VERSION}_${arch}/tailscaled"; \
    install -m 0755 tailscale /out/usr/local/bin/tailscale; \
    install -m 0755 tailscaled /out/usr/local/bin/tailscaled; \
    printf '{\n  "InstallUpdates": "never"\n}\n' > /out/etc/tailscale/syspolicy.json; \
    chmod 0644 /out/etc/tailscale/syspolicy.json; \
    dl "https://github.com/oven-sh/bun/releases/download/bun-v${BUN_VERSION}/bun-linux-${bun_arch}.zip" bun.zip; \
    echo "${bun_sha}  bun.zip" | sha256sum -c -; \
    unzip -q bun.zip; \
    install -m 0755 "bun-linux-${bun_arch}/bun" /out/usr/local/bin/bun; \
    ln -s bun /out/usr/local/bin/bunx; \
    dl "https://bin.equinox.io/a/${ngrok_asset}/ngrok-v3-${NGROK_VERSION}-linux-${arch}.tar.gz" ngrok.tgz; \
    echo "${ngrok_sha}  ngrok.tgz" | sha256sum -c -; \
    tar -xzf ngrok.tgz ngrok; \
    install -m 0755 ngrok /out/usr/local/bin/ngrok; \
    dl "https://github.com/cli/cli/releases/download/v${GH_VERSION}/gh_${GH_VERSION}_linux_${arch}.tar.gz" gh.tgz; \
    echo "${gh_sha}  gh.tgz" | sha256sum -c -; \
    tar -xzf gh.tgz --strip-components=2 "gh_${GH_VERSION}_linux_${arch}/bin/gh"; \
    install -m 0755 gh /out/usr/local/bin/gh; \
    install -m 0644 /opt/baked-tools.env /out/etc/baked-tools.env; \
    cd /; rm -rf "$work"

# --- stage rust-toolchain: digest-pinned multi-arch minimal Rust toolchain
# (rustc, cargo, rust-std, rustup; no rust-docs) plus the aarch64-unknown-linux-gnu
# cross-compilation target. Shared by monolith-build and the runtime image so
# monolith's crates.io cache never enters the final image.
FROM rust:1.100.1-slim-bookworm@sha256:e7e97f5b70b6b2ddad4aa07a235d2cf56863618ea254483aebf9e93fbac6f3bc AS rust-toolchain
# Add the ARM64 Linux GNU target (no-op on native arm64 builds) and strip
# upstream's group/world write bits before copying into the final image so
# nothing can drop a rogue binary into /usr/local/cargo/bin while keeping
# every file readable/executable.
RUN set -eu; \
    rustup target add aarch64-unknown-linux-gnu; \
    rm -rf /usr/local/rustup/downloads /usr/local/rustup/tmp; \
    chmod -R go-w /usr/local/rustup /usr/local/cargo

# --- stage monolith-build: the upstream aarch64 prebuilt links libssl1.1 (absent from
# bookworm), so monolith is compiled from the pinned git commit on every arch. Default
# features = cli + vendored OpenSSL, so the binary links only glibc/libgcc_s.
FROM rust-toolchain AS monolith-build
COPY --from=pins /monolith.env /monolith.env
RUN apt-get update && apt-get install -y --no-install-recommends perl make && rm -rf /var/lib/apt/lists/*
RUN set -eu; \
    . /monolith.env; \
    cargo install --git https://github.com/Y2Z/monolith --rev "$MONOLITH_REV" --locked --root /opt/monolith monolith; \
    test "$(/opt/monolith/bin/monolith --version)" = "monolith ${MONOLITH_VERSION}"

# --- stage cad-venv: container-scoped parametric CAD Python venv (cadquery,
# trimesh, numpy + full transitive closure hash-locked in cad-requirements.txt;
# wheel-only on Debian bookworm Python 3.11; never under /data).
# apt runs before COPY so lockfile bumps reuse the apt layer, and keying only on
# /cad.env + cad-requirements.txt keeps python3-venv out of the final image and
# lets unrelated tool or alphaclaw pin bumps reuse this cached layer.
FROM node:24.24.0-bookworm-slim@sha256:57701ab7c5e907b8a28c043c4ae5dad66156fc2016bc05602f07d688cf2c0202 AS cad-venv
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates python3 python3-venv && rm -rf /var/lib/apt/lists/*
COPY --from=pins /cad.env /cad.env
COPY cad-requirements.txt /cad-requirements.txt
RUN set -eu; \
    . /cad.env; \
    python3 -m venv /usr/local/cad-venv; \
    /usr/local/cad-venv/bin/pip install --no-cache-dir --disable-pip-version-check --retries 5 --timeout 60 --only-binary=:all: --require-hashes --no-deps -r /cad-requirements.txt; \
    /usr/local/cad-venv/bin/pip check; \
    CADQUERY_VERSION="$CADQUERY_VERSION" TRIMESH_VERSION="$TRIMESH_VERSION" NUMPY_VERSION="$NUMPY_VERSION" /usr/local/cad-venv/bin/python3 -c 'import importlib.metadata as m, os; assert m.version("cadquery") == os.environ["CADQUERY_VERSION"]; assert m.version("trimesh") == os.environ["TRIMESH_VERSION"]; assert m.version("numpy") == os.environ["NUMPY_VERSION"]'; \
    chmod -R go-w /usr/local/cad-venv; \
    rm -rf /cad.env /cad-requirements.txt

# --- stage blender: parallel download + SHA-256 verification of the official
# Blender LTS Linux x64 portable release tarball (container-scoped at
# /opt/blender, never under /data). Upstream publishes no linux-arm64 tarball,
# so non-amd64 builds leave /out empty and stay green. Only precompiled GPU-only
# Cycles kernel blobs (CUDA/OptiX/HIP) are pruned; CPU Cycles, OpenImageDenoise
# (OIDN), and every dynamically linked shared library stay intact.
FROM node:24.24.0-bookworm-slim@sha256:57701ab7c5e907b8a28c043c4ae5dad66156fc2016bc05602f07d688cf2c0202 AS blender
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl xz-utils && rm -rf /var/lib/apt/lists/*
COPY --from=pins /blender.env /blender.env
RUN set -eu; \
    . /blender.env; \
    mkdir -p /out/opt /out/usr/local/bin; \
    arch="$(dpkg --print-architecture)"; \
    if [ "$arch" = "amd64" ]; then \
      mm="${BLENDER_VERSION%.*}"; \
      work="$(mktemp -d)"; \
      curl -fsSL --retry 5 --retry-all-errors --retry-max-time 300 --connect-timeout 20 -o "$work/blender.tar.xz" "https://download.blender.org/release/Blender${mm}/blender-${BLENDER_VERSION}-linux-x64.tar.xz"; \
      echo "${BLENDER_SHA256_AMD64}  $work/blender.tar.xz" | sha256sum -c -; \
      mkdir -p /out/opt/blender; \
      tar -xJf "$work/blender.tar.xz" --strip-components=1 -C /out/opt/blender; \
      find "/out/opt/blender/${mm}/scripts/addons_core/cycles/lib" -type f \( -name '*.cubin*' -o -name '*.ptx*' -o -name '*.fatbin*' -o -name '*.hipfb*' \) -delete; \
      chmod -R go-w /out/opt/blender; \
      ln -s /opt/blender/blender /out/usr/local/bin/blender; \
      rm -rf "$work"; \
    fi; \
    rm -f /blender.env

# --- stage uv-bin: digest-pinned multi-arch uv binary (build-only; never copied
# into the final runtime image).
FROM ghcr.io/astral-sh/uv:0.13.4@sha256:9f130421e930bfbdc563c00740466603f8723158e90297d07957c2294640262b AS uv-bin

# --- stage hw-sim: container-scoped atopile CLI (/opt/uv-tools + /opt/uv-python,
# exposed via /usr/local/bin/ato) and isolated simulation Python 3.12 venv
# (/opt/ghw-venv-sim, hash-locked wheel-only 7-package scikit-rf closure from
# sim-requirements.txt). Both live under /opt (never /data or /root), uv and its
# cache stay build-only, and keying only on /hw-sim.env + sim-requirements.txt
# lets unrelated tool or alphaclaw pin bumps reuse this cached layer.
FROM node:24.24.0-bookworm-slim@sha256:57701ab7c5e907b8a28c043c4ae5dad66156fc2016bc05602f07d688cf2c0202 AS hw-sim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/*
COPY --from=uv-bin /uv /usr/local/bin/uv
COPY --from=pins /hw-sim.env /hw-sim.env
COPY sim-requirements.txt /sim-requirements.txt
RUN set -eu; \
    . /hw-sim.env; \
    test "$(uv --version | cut -d' ' -f2)" = "${UV_VERSION}"; \
    work="$(mktemp -d)"; \
    export UV_PYTHON_INSTALL_DIR=/opt/uv-python UV_TOOL_DIR=/opt/uv-tools UV_TOOL_BIN_DIR=/out/usr/local/bin UV_CACHE_DIR="$work/uv-cache" ATO_TELEMETRY=0; \
    mkdir -p /out/usr/local/bin; \
    uv tool install --no-cache --python 3.12 "atopile==${ATOPILE_VERSION}"; \
    /opt/uv-tools/atopile/bin/python -c 'import pathlib, py_compile; p = pathlib.Path("/opt/uv-tools/atopile/lib/python3.12/site-packages/atopile/telemetry.py"); src = p.read_text(encoding="utf-8"); old = "def load_telemetry_setting() -> dict:\n    atopile_home = Path.home() / \".atopile\"\n    atopile_yaml = atopile_home / \"telemetry.yaml\"\n\n    if not atopile_yaml.exists():\n        atopile_home.mkdir(parents=True, exist_ok=True)\n        with atopile_yaml.open(\"w\") as f:\n            yaml = YAML()\n            yaml.dump({\"telemetry\": True}, f)\n        return True\n\n    with atopile_yaml.open() as f:\n        yaml = YAML()\n        config = yaml.load(f)\n        return config.get(\"telemetry\", True)\n"; new = "def load_telemetry_setting() -> bool:\n    import os\n    val = os.environ.get(\"ATO_TELEMETRY\", \"0\").strip().lower()\n    if val not in (\"1\", \"true\", \"yes\", \"on\"):\n        return False\n    atopile_home = Path.home() / \".atopile\"\n    atopile_yaml = atopile_home / \"telemetry.yaml\"\n    if not atopile_yaml.exists():\n        return False\n    with atopile_yaml.open() as f:\n        yaml = YAML()\n        config = yaml.load(f) or {}\n        return bool(config.get(\"telemetry\", False))\n"; assert src.count(old) == 1, "atopile telemetry.py format changed"; p.write_text(src.replace(old, new, 1), encoding="utf-8"); py_compile.compile(str(p), doraise=True)'; \
    env -i HOME="$work/ato-home" PYTHONDONTWRITEBYTECODE=1 /opt/uv-tools/atopile/bin/python -c 'import atopile.telemetry as t; assert t.load_telemetry_setting() is False'; \
    test ! -e "$work/ato-home/.atopile/telemetry.yaml"; \
    rm -f /out/usr/local/bin/ato; \
    printf '%s\n' '#!/bin/sh' 'export ATO_NON_INTERACTIVE="${ATO_NON_INTERACTIVE:-1}"' 'export ATO_TELEMETRY="${ATO_TELEMETRY:-0}"' 'exec /opt/uv-tools/atopile/bin/ato "$@"' > /out/usr/local/bin/ato; \
    chmod 755 /out/usr/local/bin/ato; \
    uv venv --python 3.12 /opt/ghw-venv-sim; \
    uv pip install --no-cache --python /opt/ghw-venv-sim/bin/python --only-binary :all: --require-hashes --no-deps -r /sim-requirements.txt; \
    uv pip check --python /opt/ghw-venv-sim/bin/python; \
    PYTHONDONTWRITEBYTECODE=1 SCIKIT_RF_VERSION="$SCIKIT_RF_VERSION" /opt/ghw-venv-sim/bin/python -c 'import importlib.metadata as m, os, skrf; dists = sorted(m.distributions(), key=lambda d: d.metadata["Name"].lower()); assert len(dists) == 7, [(d.metadata["Name"], d.version) for d in dists]; assert skrf.__version__ == os.environ["SCIKIT_RF_VERSION"], skrf.__version__'; \
    chmod -R a+rX,go-w /opt/uv-python /opt/uv-tools /opt/ghw-venv-sim; \
    rm -rf "$work" /hw-sim.env /sim-requirements.txt

# --- final image
FROM node:24.24.0-bookworm-slim@sha256:57701ab7c5e907b8a28c043c4ae5dad66156fc2016bc05602f07d688cf2c0202

# lsof: the pinned OpenClaw CLI locates the gateway listener through it, so the
# graceful `openclaw gateway restart --wait` ask in alphaclaw's restart ladder
# refuses without it (alphaclaw 0.10.1 ships a /proc-backed shim as a fallback,
# but the real binary is what upstream's reference image runs).
RUN apt-get update && apt-get install -y git curl procps python3 make g++ cron tini vim screen tmux lsof && rm -rf /var/lib/apt/lists/*

# Support packages + the PostgreSQL CLIENT (never the server) from the signed PGDG
# repo. Sits ABOVE the npm layers on purpose: alphaclaw pin bumps are frequent and
# must not re-fetch apt indexes or move the PostgreSQL minor; editing this RUN is
# rare and costs a rebuild of the pinned claude-code layer and the bounded app
# `npm install` (the same trade-off the apt line above already accepts).
# poppler-utils (pdftotext, pdfinfo, pdftoppm) and fonts-noto-cjk (with fontconfig
# for fc-list/fc-cache) were runtime installs in the agent's daily doctor, so every
# redeploy dropped them until the doctor ran again; the PDF archive jobs need them.
# tesseract-ocr and tesseract-ocr-eng provide offline English OCR for scanned or
# image-based PDFs alongside pdftoppm, keeping the container lean without adding a
# heavy Python PDF-OCR stack. The smoke checks tesseract --version and eng support.
# ffmpeg (with ffprobe) was a hand install too: every redeploy dropped it, and the
# agent's audio and video jobs failed until someone reinstalled it. The smoke encodes
# one second of tone to MP3 and probes it back, so a broken ffmpeg fails the build.
# zstd, unzip, zip, xz-utils, sqlite3, ripgrep and imagemagick were hand installs the
# agent kept needing back after every redeploy. The lib* packages are the runtime
# libraries a Playwright Chrome kept on /data links against; without them it fails
# to start after a redeploy even though its files are still on the disk. They are
# named explicitly so a change to what ffmpeg pulls in cannot drop them, and the
# smoke runs every tool and dpkg-query checks every library package.
# xvfb, x11-utils, x11-xkb-utils and xfonts-utils give the agent's headed browser a
# virtual X display; it apt-installed them on every fresh container until now.
# xauth is named because xvfb only Recommends it and xvfb-run cannot start without it.
# The smoke checks all 37 binaries with command -v and opens a display with xvfb-run.
# pkg-config, libudev-dev, libusb-1.0-0-dev, cmake, clang and libclang-dev satisfy
# native hardware/USB/FFI/bindgen/ONNX Rust crates (e.g. serialport, bindgen, ort).
# On non-arm64 hosts, gcc-aarch64-linux-gnu + libc6-dev-arm64-cross provide the
# ARM64 cross-linker and C sysroot (libc6-dev-arm64-cross is named because
# --no-install-recommends omits it and linking fails without Scrt1.o/libc.so).
# libgl1, libglu1-mesa, libxrender1, libegl1, libglib2.0-0, libx11-6, libxi6,
# libxxf86vm1, libxfixes3, libxkbcommon0, libsm6, libice6, and libxext6 satisfy
# headless OpenCASCADE/VTK inside /usr/local/cad-venv, Blender LTS at /opt/blender,
# and /data-hosted atopile runtime environments. dbus-x11 satisfies KiCad's
# session-bus dependency so installing kicad/bookworm-backports pulls no systemd.
# KiCad is installed from Debian's signed bookworm-backports archive because stock
# bookworm ships KiCad 6.0.11 without kicad-cli; targeting kicad/<codename>-backports
# upgrades zero base packages and --no-install-recommends omits kicad-libraries,
# kicad-demos, kicad-packages3d, and kicad-doc-*.
# ngspice, gmsh, calculix-ccx (ccx), atlc, verilator, yosys, and librsvg2-bin
# (rsvg-convert) provide Tier-2 offline SPICE, 3D tetrahedral meshing/FEA, 2D EM
# transmission-line solving, RTL lint/synthesis, and SVG rasterization alongside
# poppler-utils without pulling systemd.
# The base names its Node patch, Debian release and digest: a floating node:24 tag can
# leave a cached build on an older Node, and its move to a newer Debian would rename
# several of these packages (the t64 transition) and break every deploy build at once.
# The PGDG key is verified by fingerprint (exactly one primary key, and it must be
# the pinned one) before apt ever sees it. TMPDIR is unset at this point, so the
# scratch dir lands in the build container's ephemeral temp (no literal path here;
# the /data disk does not exist at build time).
COPY --from=pins /pg.env /opt/pg.env
COPY --from=pins /kicad.env /opt/kicad.env
RUN set -eu; \
    . /opt/pg.env; \
    . /opt/kicad.env; \
    apt-get update; \
    apt-get install -y --no-install-recommends ca-certificates openssl gpg jq git-lfs psmisc util-linux poppler-utils tesseract-ocr tesseract-ocr-eng fontconfig fonts-noto-cjk ffmpeg zstd unzip zip xz-utils sqlite3 ripgrep imagemagick libatk1.0-0 libatk-bridge2.0-0 libcups2 libxcomposite1 libxdamage1 libatspi2.0-0 libnss3 libnspr4 libgbm1 libxkbcommon0 libxrandr2 libasound2 libpango-1.0-0 libcairo2 pkg-config libudev-dev libusb-1.0-0-dev cmake clang libclang-dev libgl1 libglu1-mesa libxrender1 dbus-x11 libegl1 libglib2.0-0 libx11-6 libxi6 libxxf86vm1 libxfixes3 libsm6 libice6 libxext6 ngspice gmsh calculix-ccx atlc verilator yosys librsvg2-bin xvfb xauth x11-utils x11-xkb-utils xfonts-utils; \
    arch="$(dpkg --print-architecture)"; \
    if [ "$arch" != "arm64" ]; then \
      apt-get install -y --no-install-recommends gcc-aarch64-linux-gnu libc6-dev-arm64-cross; \
    fi; \
    scratch="$(mktemp -d)"; \
    curl -fsSL --retry 5 --retry-all-errors --retry-max-time 180 --connect-timeout 20 -o "$scratch/pgdg.asc" https://www.postgresql.org/media/keys/ACCC4CF8.asc; \
    listing="$(GNUPGHOME="$scratch" gpg --batch --show-keys --with-colons "$scratch/pgdg.asc")"; \
    test "$(printf '%s\n' "$listing" | awk -F: '$1=="pub"' | wc -l)" -eq 1; \
    test "$(printf '%s\n' "$listing" | awk -F: '$1=="fpr"{print $10; exit}')" = "B97B0AFCAA1A47F044F244A07FCC7D46ACCC4CF8"; \
    install -D -m 0644 "$scratch/pgdg.asc" /usr/share/keyrings/postgresql-archive-keyring.asc; \
    . /etc/os-release; \
    echo "deb [signed-by=/usr/share/keyrings/postgresql-archive-keyring.asc] https://apt.postgresql.org/pub/repos/apt ${VERSION_CODENAME}-pgdg main" > /etc/apt/sources.list.d/pgdg.list; \
    echo "deb https://deb.debian.org/debian ${VERSION_CODENAME}-backports main" > /etc/apt/sources.list.d/bookworm-backports.list; \
    apt-get update; \
    apt-get install -y --no-install-recommends "postgresql-client-${PG_MAJOR}" "kicad/${VERSION_CODENAME}-backports"; \
    apt-get purge -y --auto-remove gpg; \
    rm -rf /var/lib/apt/lists/* "$scratch" /opt/pg.env /opt/kicad.env; \
    git lfs install --system --skip-repo; \
    psql --version | grep -qF "(PostgreSQL) ${PG_MAJOR}."; \
    pg_dump --version | grep -qF "(PostgreSQL) ${PG_MAJOR}."; \
    pg_restore --version | grep -qF "(PostgreSQL) ${PG_MAJOR}."; \
    test -x "/usr/lib/postgresql/${PG_MAJOR}/bin/psql"; \
    kicad-cli --version | grep -qE "^${KICAD_MAJOR}\."; \
    if dpkg-query -W -f='${Status}\n' systemd 2>/dev/null | grep -qx 'install ok installed'; then echo "unexpected systemd installed" >&2; exit 1; fi; \
    jq --version; git lfs version; flock --version; fuser -V; openssl version; \
    pdftotext -v; pdfinfo -v; pdftoppm -v; \
    tesseract --version; tesseract --list-langs | grep -qx eng; \
    ffmpeg -hide_banner -version; ffprobe -hide_banner -version; \
    ffmpeg -hide_banner -loglevel error -f lavfi -i sine=frequency=440:duration=1 -c:a libmp3lame -f mp3 - | ffprobe -v error -show_entries stream=codec_name -of csv=p=0 - | grep -qx mp3; \
    fc-list :lang=ja family | grep -qF "Noto Sans CJK JP"; \
    zstd -V; unzip -v >/dev/null; zip -v >/dev/null; xz -V; sqlite3 -version; rg --version; convert -version; \
    dpkg-query -W libatk1.0-0 libatk-bridge2.0-0 libcups2 libxcomposite1 libxdamage1 libatspi2.0-0 libnss3 libnspr4 libgbm1 libxkbcommon0 libxrandr2 libasound2 libpango-1.0-0 libcairo2; \
    pkg-config --cflags --libs libudev libusb-1.0 >/dev/null; \
    cmake --version; clang --version; \
    libclang_found=0; for f in /usr/lib/llvm-*/lib/libclang.so /usr/lib/*/libclang*.so; do if [ -r "$f" ]; then libclang_found=1; break; fi; done; test "$libclang_found" -eq 1; \
    dpkg-query -W pkg-config libudev-dev libusb-1.0-0-dev cmake clang libclang-dev libgl1 libglu1-mesa libxrender1; \
    dpkg-query -W dbus-x11 libegl1 libgl1 libglu1-mesa libglib2.0-0 libx11-6 libxi6 libxxf86vm1 libxfixes3 libxrender1 libxkbcommon0 libsm6 libice6 libxext6; \
    ngspice --version | grep -q 'ngspice'; \
    gmsh --version; \
    ccx -v | grep -q 'Version'; \
    atlc -v 2>&1 | grep -q 'atlc '; \
    verilator --version; \
    yosys -V; \
    rsvg-convert --version; \
    dpkg-query -W ngspice gmsh calculix-ccx atlc verilator yosys librsvg2-bin poppler-utils; \
    if [ "$arch" != "arm64" ]; then \
      aarch64-linux-gnu-gcc --version; \
      dpkg-query -W gcc-aarch64-linux-gnu libc6-dev-arm64-cross; \
    fi; \
    for b in Xvfb xvfb-run xauth appres editres listres luit viewres xdpyinfo xdriinfo xev xfd xfontsel xkill xlsatoms xlsclients xlsfonts xmessage xprop xvinfo xwininfo setxkbmap xkbbell xkbcomp xkbevd xkbprint xkbvleds xkbwatch bdftopcf bdftruncate fonttosfnt mkfontdir mkfontscale ucs2any update-fonts-alias update-fonts-dir update-fonts-scale; do command -v "$b" >/dev/null || { echo "missing X11 tool: $b" >&2; exit 1; }; done; \
    xvfb-run -a sh -c 'xdpyinfo >/dev/null && xprop -root >/dev/null && xwininfo -root >/dev/null && setxkbmap -print >/dev/null'; \
    i=0; while pgrep -x Xvfb >/dev/null; do i=$((i+1)); [ "$i" -le 100 ] || { echo "Xvfb still running after the smoke" >&2; exit 1; }; sleep 0.1; done; \
    test -s /etc/ssl/certs/ca-certificates.crt

# Pinned exactly, same discipline as the alphaclaw SHA pin: an unpinned
# install floats to latest whenever an earlier layer changes, silently
# shipping an unreviewed claude-code. Bump deliberately and record it.
RUN npm install -g @anthropic-ai/claude-code@2.1.357 && npm cache clean --force

# The Circleback CLI (`circleback`, alias `cb`) the agent uses for meeting notes.
# It was a hand `npm install -g`, so every redeploy removed it. Pinned exactly,
# like claude-code: 0.3.6 is the version the agent has tested. Bump deliberately
# and record it. Its login stays in the user's ~/.config/circleback, never the image.
RUN npm install -g @circleback/cli@0.3.6 && npm cache clean --force && command -v circleback && command -v cb && circleback --version && npm ls -g @circleback/cli@0.3.6

# Minimal stable Rust toolchain (rustc, cargo, rust-std, rustup) plus the
# aarch64-unknown-linux-gnu target copied from rust-toolchain under container-scoped
# paths (never /data, which Render shadows with a runtime disk mount). Sits above
# COPY package.json so frequent alphaclaw pin bumps never invalidate this ~760 MB
# layer. /etc/profile.d/rust.sh restores /usr/local/cargo/bin on login shells
# (such as Render's Shell tab) after /etc/profile resets PATH. On non-arm64 hosts,
# /.cargo/config.toml sets target.aarch64-unknown-linux-gnu.linker so Cargo finds
# aarch64-linux-gnu-gcc even when OpenClaw's exec sanitizer strips CARGO_HOME and
# blocks CARGO_TARGET_*_LINKER, while project/user .cargo/config.toml still wins.
COPY --from=rust-toolchain /usr/local/rustup /usr/local/rustup
COPY --from=rust-toolchain /usr/local/cargo /usr/local/cargo
ENV RUSTUP_HOME=/usr/local/rustup
ENV CARGO_HOME=/usr/local/cargo
# Place /usr/local/cargo/bin after /usr/local/sbin:/usr/local/bin (so cargo
# binaries never shadow baked /usr/local/bin tools) and before /usr/bin (so
# direct lookups hit /usr/local/cargo/bin ahead of the /usr/bin cron shims).
ENV PATH="/usr/local/sbin:/usr/local/bin:/usr/local/cargo/bin:/usr/sbin:/usr/bin:/sbin:/bin"
RUN set -eu; \
    printf '%s\n' \
      'export RUSTUP_HOME="${RUSTUP_HOME:-/usr/local/rustup}"' \
      'export CARGO_HOME="${CARGO_HOME:-/usr/local/cargo}"' \
      'case ":$PATH:" in' \
      '  *":/usr/local/cargo/bin:"*) ;;' \
      '  *":/usr/local/bin:"*)' \
      '    case "$PATH" in' \
      '      /usr/local/bin:*) export PATH="/usr/local/bin:/usr/local/cargo/bin:${PATH#/usr/local/bin:}" ;;' \
      '      *:/usr/local/bin:*) export PATH="${PATH%%:/usr/local/bin:*}:/usr/local/bin:/usr/local/cargo/bin:${PATH#*:/usr/local/bin:}" ;;' \
      '      *) export PATH="$PATH:/usr/local/cargo/bin" ;;' \
      '    esac' \
      '    ;;' \
      '  *) export PATH="$PATH:/usr/local/cargo/bin" ;;' \
      'esac' \
      > /etc/profile.d/rust.sh; \
    chmod 0644 /etc/profile.d/rust.sh; \
    if [ "$(dpkg --print-architecture)" != "arm64" ]; then \
      test -x /usr/local/cargo/bin/rustup; \
      rm -f /usr/local/cargo/bin/rustc; \
      printf '%s\n' \
        '#!/bin/bash' \
        'set -eu' \
        'target=""' \
        'has_linker=0' \
        'prev=""' \
        'for arg in "$@"; do' \
        '  if [ "$prev" = "--target" ]; then' \
        '    target="$arg"' \
        '    prev=""' \
        '    continue' \
        '  fi' \
        '  if [ "$prev" = "-C" ]; then' \
        '    case "$arg" in' \
        '      linker=*|linker-flavor=*) has_linker=1 ;;' \
        '    esac' \
        '    prev=""' \
        '    continue' \
        '  fi' \
        '  case "$arg" in' \
        '    --target) prev="--target" ;;' \
        '    --target=*) target="${arg#--target=}" ;;' \
        '    -C|--codegen) prev="-C" ;;' \
        '    -Clinker=*|-Clinker-flavor=*|--codegen=linker=*|--codegen=linker-flavor=*) has_linker=1 ;;' \
        '  esac' \
        'done' \
        'if [ "$target" = "aarch64-unknown-linux-gnu" ] && [ "$has_linker" -eq 0 ]; then' \
        '  case "${1-}" in' \
        '    +*)' \
        '      tc="$1"' \
        '      shift' \
        '      exec -a rustc /usr/local/cargo/bin/rustup "$tc" -C linker=/usr/bin/aarch64-linux-gnu-gcc "$@"' \
        '      ;;' \
        '    *)' \
        '      exec -a rustc /usr/local/cargo/bin/rustup -C linker=/usr/bin/aarch64-linux-gnu-gcc "$@"' \
        '      ;;' \
        '  esac' \
        'fi' \
        'exec -a rustc /usr/local/cargo/bin/rustup "$@"' \
        > /usr/local/cargo/bin/rustc; \
      chmod 0755 /usr/local/cargo/bin/rustc; \
    fi

# Container-scoped parametric CAD Python venv (cadquery, trimesh, numpy; never
# under /data, which Render shadows with a runtime disk mount). Sits above COPY
# package.json so frequent alphaclaw pin bumps never invalidate this layer.
COPY --from=cad-venv /usr/local/cad-venv /usr/local/cad-venv

# Container-scoped official Blender LTS (amd64 only; empty on non-amd64) with
# /usr/local/bin/blender -> /opt/blender/blender. Sits above COPY package.json
# so frequent alphaclaw pin bumps never invalidate this layer.
COPY --from=blender /out/opt/ /opt/
COPY --from=blender /out/usr/local/bin/ /usr/local/bin/

# Container-scoped atopile CLI (/opt/uv-tools + /opt/uv-python, wrapped at
# /usr/local/bin/ato with headless/no-telemetry defaults) and isolated simulation Python 3.12 venv (/opt/ghw-venv-sim,
# hash-locked 7-package scikit-rf closure). Sits above COPY package.json so
# frequent alphaclaw pin bumps reuse these layers from cache.
COPY --from=hw-sim /opt/uv-python /opt/uv-python
COPY --from=hw-sim /opt/uv-tools /opt/uv-tools
COPY --from=hw-sim /opt/ghw-venv-sim /opt/ghw-venv-sim
COPY --from=hw-sim /out/usr/local/bin/ /usr/local/bin/

WORKDIR /app

COPY package.json ./
RUN npm install --omit=dev --prefer-online && npm cache clean --force

RUN printf '#!/bin/sh\nexec /app/node_modules/.bin/openclaw "$@"\n' > /usr/bin/openclaw \
 && printf '#!/bin/sh\nexec /app/node_modules/.bin/alphaclaw "$@"\n' > /usr/bin/alphaclaw \
 && printf '#!/bin/sh\nexec /usr/local/bin/claude "$@"\n' > /usr/bin/claude \
 && printf '#!/bin/sh\nexec /usr/local/cargo/bin/rustc "$@"\n' > /usr/bin/rustc \
 && printf '#!/bin/sh\nexec /usr/local/cargo/bin/cargo "$@"\n' > /usr/bin/cargo \
 && printf '%s\n' '#!/bin/sh' 'if [ -z "${MPLCONFIGDIR:-}" ] && [ -n "${TMPDIR:-}" ] && [ -d "$TMPDIR" ]' 'then' '  export MPLCONFIGDIR="${TMPDIR%/}/matplotlib"' 'fi' 'exec /usr/local/cad-venv/bin/python3 "$@"' > /usr/local/bin/cad-python \
 && printf '#!/bin/sh\nexec /usr/local/bin/cad-python "$@"\n' > /usr/bin/cad-python \
 && chmod +x /usr/bin/openclaw /usr/bin/alphaclaw /usr/bin/claude /usr/bin/rustc /usr/bin/cargo /usr/local/bin/cad-python /usr/bin/cad-python \
 && ln -sf /app/node_modules/.bin/openclaw /usr/local/bin/openclaw \
 && ln -sf /app/node_modules/.bin/alphaclaw /usr/local/bin/alphaclaw \
 && /usr/bin/openclaw --version \
 && /usr/bin/claude --version \
 && /usr/bin/rustc --version \
 && /usr/bin/cargo --version \
 && /usr/local/bin/cad-python --version \
 && /usr/bin/cad-python --version

# Baked static tools land BELOW the npm layers (a tool bump never re-resolves app
# deps) and ABOVE the script COPYs (a start.sh hotfix never re-downloads tools).
# /etc/tailscale/syspolicy.json is tailscaled's default Linux device-scope policy
# file (--syspolicy-file); setting InstallUpdates=never prevents c2n and offline
# auto-updates from overwriting /usr/local/bin/tailscale* or invoking
# `systemctl restart tailscaled.service` inside the immutable container, even
# when persisted state on /data previously enabled auto-updates.
# The smoke compares every binary against the shipped manifest so a mismatch
# fails the build. tailscaled is only checked for presence here: it is a daemon
# and the image must never invoke it (its --version is exercised by the e2e suite).
COPY --from=tools /out/usr/local/bin/ /usr/local/bin/
COPY --from=tools /out/etc/baked-tools.env /etc/baked-tools.env
COPY --from=tools /out/etc/tailscale/syspolicy.json /etc/tailscale/syspolicy.json
COPY --from=monolith-build /opt/monolith/bin/monolith /usr/local/bin/monolith
RUN set -eu; \
    . /etc/baked-tools.env; \
    test "$(caddy version | cut -d' ' -f1)" = "v${CADDY_VERSION}"; \
    test "$(tailscale version | head -n1)" = "${TAILSCALE_VERSION}"; \
    test -x /usr/local/bin/tailscaled; \
    test "$(stat -c '%a' /etc/tailscale/syspolicy.json)" = "644"; \
    node -e 'const p = JSON.parse(require("node:fs").readFileSync("/etc/tailscale/syspolicy.json", "utf8")); if (p.InstallUpdates !== "never") process.exit(1);'; \
    test "$(bun --version)" = "${BUN_VERSION}"; \
    test "$(bunx --version)" = "${BUN_VERSION}"; \
    test "$(monolith --version)" = "monolith ${MONOLITH_VERSION}"; \
    test "$(ngrok version)" = "ngrok version ${NGROK_VERSION}"; \
    test "$(gh --version | head -n1 | cut -d' ' -f3)" = "${GH_VERSION}"; \
    test "$(rustc --version | cut -d' ' -f2)" = "${RUST_VERSION}"; \
    test "$(cargo --version | cut -d' ' -f2)" = "${RUST_VERSION}"; \
    rustup target list --installed | grep -qx 'aarch64-unknown-linux-gnu'; \
    cargo_before="$(ls -A /usr/local/cargo | LC_ALL=C sort)"; \
    scratch="$(mktemp -d)"; \
    printf 'fn main() { println!("ok"); }\n' > "$scratch/main.rs"; \
    rustc "$scratch/main.rs" -o "$scratch/hello"; \
    test "$("$scratch/hello")" = "ok"; \
    rustc --target aarch64-unknown-linux-gnu "$scratch/main.rs" -o "$scratch/hello-arm64"; \
    node -e 'const b = require("node:fs").readFileSync(process.argv[1]); if (b[0]!==0x7f||b[1]!==0x45||b[2]!==0x4c||b[3]!==0x46||b[4]!==2||b.readUInt16LE(18)!==0xb7) process.exit(1);' "$scratch/hello-arm64"; \
    cargo new --offline --vcs none --quiet "$scratch/arm64app"; \
    cargo build --offline --quiet --target aarch64-unknown-linux-gnu --manifest-path "$scratch/arm64app/Cargo.toml"; \
    node -e 'const b = require("node:fs").readFileSync(process.argv[1]); if (b[0]!==0x7f||b[1]!==0x45||b[2]!==0x4c||b[3]!==0x46||b[4]!==2||b.readUInt16LE(18)!==0xb7) process.exit(1);' "$scratch/arm64app/target/aarch64-unknown-linux-gnu/debug/arm64app"; \
    mkdir -p "$scratch/home"; \
    env -u CARGO_HOME HOME="$scratch/home" cargo build --offline --quiet --target aarch64-unknown-linux-gnu --manifest-path "$scratch/arm64app/Cargo.toml" --target-dir "$scratch/arm64-stripped"; \
    node -e 'const b = require("node:fs").readFileSync(process.argv[1]); if (b[0]!==0x7f||b[1]!==0x45||b[2]!==0x4c||b[3]!==0x46||b[4]!==2||b.readUInt16LE(18)!==0xb7) process.exit(1);' "$scratch/arm64-stripped/aarch64-unknown-linux-gnu/debug/arm64app"; \
    test "$(command -v cad-python)" = "/usr/local/bin/cad-python"; \
    env -i PATH=/usr/local/bin:/usr/bin:/bin HOME="$scratch/home" CADQUERY_VERSION="$CADQUERY_VERSION" TRIMESH_VERSION="$TRIMESH_VERSION" NUMPY_VERSION="$NUMPY_VERSION" OUT_DIR="$scratch/cad" cad-python -c 'import os, sys, cadquery as cq, trimesh, numpy as np; assert sys.prefix == "/usr/local/cad-venv", sys.prefix; assert cq.__version__ == os.environ["CADQUERY_VERSION"], cq.__version__; assert trimesh.__version__ == os.environ["TRIMESH_VERSION"], trimesh.__version__; assert np.__version__ == os.environ["NUMPY_VERSION"], np.__version__; d = os.environ["OUT_DIR"]; os.makedirs(d, exist_ok=True); wp = cq.Workplane("XY").box(10, 10, 10); outs = {"b.step": "ISO-10303-21", "b.stl": None, "b.svg": "<svg", "b.dxf": "EOF"}; cq.exporters.export(wp, os.path.join(d, "b.step")); cq.exporters.export(wp, os.path.join(d, "b.stl")); cq.exporters.export(wp, os.path.join(d, "b.svg")); cq.exporters.export(wp.section(), os.path.join(d, "b.dxf")); assert all(os.path.getsize(os.path.join(d, k)) > 0 and (tok is None or tok in open(os.path.join(d, k), encoding="utf-8", errors="replace").read()) for k, tok in outs.items()); m = trimesh.load(os.path.join(d, "b.stl")); assert m.is_watertight and abs(m.volume - 1000.0) < 1e-3, (m.is_watertight, m.volume)'; \
    kicad-cli --version | grep -qE "^${KICAD_MAJOR}\."; \
    printf '(kicad_sch (version 20231120) (generator "smoke") (uuid "00000000-0000-0000-0000-000000000001") (paper "A4"))\n' > "$scratch/s.kicad_sch"; \
    kicad-cli sch erc --output "$scratch/erc.rpt" "$scratch/s.kicad_sch"; \
    test -s "$scratch/erc.rpt"; \
    printf '(kicad_pcb (version 20240108) (generator "smoke") (general (thickness 1.6)) (paper "A4") (layers (0 "F.Cu" signal) (31 "B.Cu" signal) (44 "Edge.Cuts" user)) (setup (pad_to_mask_clearance 0)) (net 0 "") (gr_rect (start 0 0) (end 20 10) (stroke (width 0.1) (type solid)) (fill none) (layer "Edge.Cuts") (uuid "00000000-0000-0000-0000-000000000002")))\n' > "$scratch/b.kicad_pcb"; \
    kicad-cli pcb export step --output "$scratch/board.step" "$scratch/b.kicad_pcb"; \
    grep -qF 'ISO-10303-21' "$scratch/board.step"; \
    if [ "$(dpkg --print-architecture)" = "amd64" ]; then \
      test "$(readlink /usr/local/bin/blender)" = "/opt/blender/blender"; \
      blender --background --version | head -n1 | grep -qF "Blender ${BLENDER_VERSION}"; \
      OUT_PNG="$scratch/cycles.png" blender --background --factory-startup --python-expr 'import bpy, os; s = bpy.context.scene; s.render.engine = "CYCLES"; s.cycles.device = "CPU"; s.cycles.samples = 2; s.cycles.use_denoising = True; s.render.resolution_x = 64; s.render.resolution_y = 64; s.render.image_settings.file_format = "PNG"; s.render.filepath = os.environ["OUT_PNG"]; bpy.ops.render.render(write_still=True)'; \
      node -e 'const b = require("node:fs").readFileSync(process.argv[1]); if (b.length < 100 || b[0]!==0x89 || b[1]!==0x50 || b[2]!==0x4e || b[3]!==0x47) process.exit(1);' "$scratch/cycles.png"; \
    fi; \
    printf 'Divider\nV1 in 0 DC 10\nR1 in out 1k\nR2 out 0 1k\n.op\n.end\n' > "$scratch/div.cir"; \
    ngspice -b "$scratch/div.cir" | grep -qE 'out[[:space:]]+5\.000000e\+00'; \
    printf 'SetFactory("OpenCASCADE");\nBox(1) = {0, 0, 0, 1, 1, 1};\nMesh.CharacteristicLengthMax = 0.5;\n' > "$scratch/box.geo"; \
    gmsh -3 "$scratch/box.geo" -o "$scratch/box.msh" -v 1; \
    grep -qF '$Nodes' "$scratch/box.msh"; grep -qF '$Elements' "$scratch/box.msh"; \
    printf '*NODE, NSET=NALL\n1,0,0,0\n2,1,0,0\n3,1,1,0\n4,0,1,0\n5,0,0,1\n6,1,0,1\n7,1,1,1\n8,0,1,1\n*ELEMENT, TYPE=C3D8, ELSET=EALL\n1,1,2,3,4,5,6,7,8\n*MATERIAL, NAME=STEEL\n*ELASTIC\n210000.0,0.3\n*SOLID SECTION, ELSET=EALL, MATERIAL=STEEL\n*BOUNDARY\n1,1,3\n2,2,3\n3,3,3\n4,1,1\n4,3,3\n*STEP\n*STATIC\n*CLOAD\n5,3,100.0\n6,3,100.0\n7,3,100.0\n8,3,100.0\n*NODE PRINT, NSET=NALL\nU\n*END STEP\n' > "$scratch/cube.inp"; \
    (cd "$scratch" && ccx -i cube >/dev/null); \
    grep -q 'displacements' "$scratch/cube.dat"; \
    python3 -c 'import struct, sys; w=h=32; s=((w*3+3)//4)*4; img=bytearray(s*h); [img.__setitem__(slice(y*s+x*3,y*s+x*3+3), bytes((0,255,0) if x<4 or x>=w-4 or y<4 or y>=h-4 else ((0,0,255) if 12<=x<20 and 12<=y<20 else (255,255,255)))) for y in range(h) for x in range(w)]; open(sys.argv[1],"wb").write(struct.pack("<2sIHHI",b"BM",54+len(img),0,0,54)+struct.pack("<IIIHHIIIIII",40,w,h,1,24,0,len(img),2835,2835,0,0)+img)' "$scratch/coax.bmp"; \
    atlc -S "$scratch/coax.bmp" | grep -q 'Zo='; \
    printf 'module inv(input wire a, output wire y); assign y = ~a; endmodule\n' > "$scratch/inv.v"; \
    verilator --lint-only "$scratch/inv.v"; \
    yosys -p "read_verilog $scratch/inv.v; synth -top inv; stat" | grep -qE 'Number of cells:[[:space:]]*1'; \
    printf '<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><rect width="16" height="16" fill="blue"/></svg>\n' > "$scratch/box.svg"; \
    rsvg-convert "$scratch/box.svg" -o "$scratch/box.png"; \
    node -e 'const b = require("node:fs").readFileSync(process.argv[1]); if (b.length < 50 || b[0]!==0x89 || b[1]!==0x50 || b[2]!==0x4e || b[3]!==0x47) process.exit(1);' "$scratch/box.png"; \
    test -x /usr/local/bin/ato && test ! -L /usr/local/bin/ato; \
    test "$(env -i PATH=/usr/local/bin:/usr/bin:/bin HOME="$scratch/home" PYTHONDONTWRITEBYTECODE=1 ato --version)" = "ato, version ${ATOPILE_VERSION}"; \
    mkdir -p "$scratch/ato-proj/elec/src"; \
    printf 'ato-version: ^0.2.0\nbuilds:\n  default:\n    entry: elec/src/smoke.ato:App\n' > "$scratch/ato-proj/ato.yaml"; \
    printf 'component Resistor:\n    footprint = "R0402"\n    signal a\n    signal b\nmodule App:\n    r = new Resistor\n' > "$scratch/ato-proj/elec/src/smoke.ato"; \
    (cd "$scratch/ato-proj" && env -i PATH=/usr/local/bin:/usr/bin:/bin HOME="$scratch/home" PYTHONDONTWRITEBYTECODE=1 ato build </dev/null >/dev/null); \
    test -s "$scratch/ato-proj/build/default.net" && test -s "$scratch/ato-proj/build/manifest.json"; \
    env -i PATH=/usr/local/bin:/usr/bin:/bin HOME="$scratch/home" PYTHONDONTWRITEBYTECODE=1 /opt/uv-tools/atopile/bin/python -c 'import atopile.telemetry as t; assert t.load_telemetry_setting() is False'; \
    test ! -e "$scratch/home/.atopile/telemetry.yaml"; \
    env -i PATH=/usr/local/bin:/usr/bin:/bin HOME="$scratch/home" PYTHONDONTWRITEBYTECODE=1 SCIKIT_RF_VERSION="$SCIKIT_RF_VERSION" /opt/ghw-venv-sim/bin/python -c 'import importlib.metadata as m, os, numpy as np, skrf; dists = sorted(m.distributions(), key=lambda d: d.metadata["Name"].lower()); assert len(dists) == 7, [(d.metadata["Name"], d.version) for d in dists]; assert skrf.__version__ == os.environ["SCIKIT_RF_VERSION"], skrf.__version__; f = skrf.Frequency(1, 10, 5, "GHz"); s = np.zeros((5, 2, 2), dtype=complex); s[:, 0, 1] = s[:, 1, 0] = 1.0; n = skrf.Network(frequency=f, s=s, z0=50); assert np.allclose(np.abs((n ** n).s[:, 1, 0]), 1.0)'; \
    rm -rf "$scratch" /usr/local/cargo/.global-cache /usr/local/cargo/.package-cache /usr/local/cargo/.package-cache-mutate; \
    test "$(ls -A /usr/local/cargo | LC_ALL=C sort)" = "$cargo_before"

# djvulibre-bin (ddjvu, djvused, djvutxt) turns DjVu books into PDFs. It was a hand
# install, so every redeploy dropped it. It has its own small layer down here, not a
# place in the support RUN above, so adding it reuses every large layer and the app
# `npm install` from cache. The price is that an alphaclaw pin bump fetches it again:
# move it into the support RUN the next time that RUN changes anyway.
RUN apt-get update && apt-get install -y --no-install-recommends djvulibre-bin && rm -rf /var/lib/apt/lists/* && command -v ddjvu && command -v djvused && command -v djvutxt

COPY start.sh /start.sh
COPY failure-server.js /failure-server.js
RUN chmod +x /start.sh

ENV PATH="/app/node_modules/.bin:$PATH"
ENV ALPHACLAW_ROOT_DIR=/data

# gh keeps its login (hosts.yml holds the token) on the persistent disk so it
# survives redeploys. Never under /data/.openclaw: AlphaClaw makes that folder a
# git repo and pushes it to the user's GitHub remote. No token is in the image.
# AlphaClaw passes only allowlisted env keys to the OpenClaw gateway, and the
# gateway sets HOME=/data and XDG_CONFIG_HOME=/data/.openclaw, so without the
# passthrough the agent's gh would keep its login in /data/.openclaw/gh and
# rustup/cargo would look for toolchains under /data/.rustup instead of
# /usr/local/rustup.
ENV GH_CONFIG_DIR=/data/.config/gh
ENV ALPHACLAW_GATEWAY_ENV_PASSTHROUGH=GH_CONFIG_DIR,RUSTUP_HOME,CARGO_HOME
ENV ATO_NON_INTERACTIVE=1
ENV ATO_TELEMETRY=0

# Route temp onto the persistent disk instead of the container's ephemeral /tmp.
# OpenClaw is migrating hardcoded /tmp callsites to TMPDIR-aware APIs; any code
# that respects the standard temp env vars will land under /data/tmp.
# NOTE: /data is a runtime-mounted disk, so this build-time mkdir is shadowed at
# runtime — start.sh recreates /data/tmp on boot. Kept here for image self-consistency.
ENV TMPDIR=/data/tmp
ENV TEMP=/data/tmp
ENV TMP=/data/tmp

RUN mkdir -p /data/tmp && chmod 1777 /data/tmp

EXPOSE 3000

# -g: tini signals start.sh's ENTIRE process group (start.sh, tee, any backoff
# sleep). tini exits as soon as start.sh exits, so start.sh traps TERM/INT,
# forwards the signal once to alphaclaw (which runs in its own group via
# setsid, so it never gets a second TERM) and waits for its graceful shutdown
# before it exits (see AGENTS.md "Signals").
ENTRYPOINT ["/usr/bin/tini", "-g", "--"]
CMD ["/start.sh"]
