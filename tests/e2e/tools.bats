#!/usr/bin/env bats
#
# End-to-end tests for the baked tools: build the real image and prove, with
# the network DISABLED, that every pinned binary is present, runs, matches the
# pin manifest (baked-tools.env == /etc/baked-tools.env), resolves its shared
# libraries, and lives on the image PATH; that installing the tools enabled
# nothing (a credential-free boot reaches the setup UI with no tailscaled/
# caddy/monolith process and no tool port listening); that a reused /data
# volume is preserved (files intact, /data/tmp forced to 1777, boot log
# appended across a restart); that a corrupted checksum in baked-tools.env
# fails `docker build --target tools`; and that TERM teardown stays prompt.
#
# Overlaps docker.bats on boot/shutdown by design: those properties must hold
# against the tools-bearing image, and they are cheap.
#
# Negative checks use `run` + status: a bare non-final `! cmd` is exempt from
# bats errexit and asserts nothing.
#
# shellcheck disable=SC2016  # single-quoted Dockerfile/grep literals are intentional
#
# Slow (builds the image, boots two containers, runs one deliberately failing
# build). Run via `npm run test:e2e`. Skips cleanly when docker is unavailable.

IMAGE="openclaw-render-test:latest"
C_BOOT="openclaw-render-tools-e2e"
C_REUSE="openclaw-render-tools-reuse-e2e"
VOL_REUSE="openclaw-render-tools-reuse-data"
GATE_TAG="openclaw-render-tools-gate:tmp"
PORT_BOOT=13030
PORT_REUSE=13031

wait_health() { # port tries
  local port="$1" tries="${2:-60}"
  for _ in $(seq 1 "$tries"); do
    curl -fsS "http://127.0.0.1:${port}/health" >/dev/null 2>&1 && return 0
    sleep 2
  done
  return 1
}

# Run a shell snippet in a throwaway container with NO network (tini runs sh,
# so the exit code propagates). Proves the tools need nothing at runtime.
offline() {
  docker run --rm --network none "$IMAGE" sh -c "$1"
}

setup_file() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  export REPO IMAGE C_BOOT C_REUSE VOL_REUSE GATE_TAG PORT_BOOT PORT_REUSE

  command -v docker >/dev/null || skip "docker not installed"
  docker info >/dev/null 2>&1 || skip "docker daemon not running"

  docker build -t "$IMAGE" "$REPO" >&2
  echo "# tools e2e: image size $(docker image inspect -f '{{.Size}}' "$IMAGE") bytes" >&3

  # Pins come from the repo manifest, never hardcoded here.
  set -a
  # shellcheck disable=SC1091
  . "$REPO/baked-tools.env"
  set +a
  for k in CADDY_VERSION TAILSCALE_VERSION BUN_VERSION MONOLITH_VERSION NGROK_VERSION GH_VERSION RUST_VERSION PG_MAJOR KICAD_MAJOR BLENDER_VERSION UV_VERSION ATOPILE_VERSION SCIKIT_RF_VERSION; do
    [ -n "${!k}" ] || { echo "baked-tools.env is missing $k" >&2; return 1; }
  done
  ARCH="$(docker run --rm "$IMAGE" dpkg --print-architecture)"
  export ARCH

  docker rm -f "$C_BOOT" "$C_REUSE" >/dev/null 2>&1 || true
  docker volume rm -f "$VOL_REUSE" >/dev/null 2>&1 || true

  # --- credential-free boot: only the env vars render.yaml sets (SETUP_PASSWORD, the
  # two generated tokens, PORT), empty /data.
  docker run -d --name "$C_BOOT" \
    --tmpfs /data \
    -p "${PORT_BOOT}:3000" \
    -e PORT=3000 \
    -e SETUP_PASSWORD="tools-e2e" \
    -e OPENCLAW_GATEWAY_TOKEN="tools-e2e-token" \
    -e WEBHOOK_TOKEN="tools-e2e" \
    "$IMAGE" >&2
  wait_health "$PORT_BOOT" 60 || { echo "boot container never healthy; logs:" >&2; docker logs "$C_BOOT" >&2; return 1; }

  # --- reused /data: a named volume seeded like a disk from a previous deploy
  # (a file to keep, a non-sticky tmp dir, an existing boot log line).
  docker volume create "$VOL_REUSE" >/dev/null
  docker run --rm -v "$VOL_REUSE:/data" "$IMAGE" sh -c \
    'echo keep > /data/keep.txt && mkdir -p /data/tmp && chmod 0755 /data/tmp && echo "=== boot 1970-01-01T00:00:00Z (seeded) ===" > /data/start.log' >&2
  docker run -d --name "$C_REUSE" \
    -v "$VOL_REUSE:/data" \
    -p "${PORT_REUSE}:3000" \
    -e PORT=3000 \
    -e SETUP_PASSWORD="tools-e2e" \
    -e OPENCLAW_GATEWAY_TOKEN="tools-e2e-token" \
    -e WEBHOOK_TOKEN="tools-e2e" \
    "$IMAGE" >&2
  wait_health "$PORT_REUSE" 60 || { echo "reuse container never healthy; logs:" >&2; docker logs "$C_REUSE" >&2; return 1; }
}

teardown_file() {
  docker rm -f "$C_BOOT" "$C_REUSE" >/dev/null 2>&1 || true
  docker volume rm -f "$VOL_REUSE" >/dev/null 2>&1 || true
  docker image rm -f "$GATE_TAG" >/dev/null 2>&1 || true
}

# --- manifest ------------------------------------------------------------------

@test "manifest: /etc/baked-tools.env in the image is byte-identical to the repo's baked-tools.env" {
  run docker run --rm --network none "$IMAGE" cat /etc/baked-tools.env
  [ "$status" -eq 0 ]
  [ "$output" = "$(cat "$REPO/baked-tools.env")" ]
}

# --- each tool, offline ----------------------------------------------------------

@test "caddy: pinned version, validates a Caddyfile offline without serving anything" {
  run offline 'caddy version'
  [ "$status" -eq 0 ]
  [ "${output%% *}" = "v${CADDY_VERSION}" ]
  run offline 'printf ":8080\nrespond ok\n" > /c.caddyfile && caddy validate --adapter caddyfile --config /c.caddyfile'
  [ "$status" -eq 0 ]
  grep -q 'Valid configuration' <<<"$output"
}

@test "tailscale + tailscaled: pinned version, both on PATH" {
  run offline 'tailscale version | head -n1'
  [ "$status" -eq 0 ]
  [ "$output" = "$TAILSCALE_VERSION" ]
  run offline 'tailscaled --version 2>&1 | head -n1'
  [ "$status" -eq 0 ]
  [ "$output" = "$TAILSCALE_VERSION" ]
  run offline 'command -v tailscale && command -v tailscaled'
  [ "$status" -eq 0 ]
  [ "$output" = $'/usr/local/bin/tailscale\n/usr/local/bin/tailscaled' ]
}

@test "tailscale: /etc/tailscale/syspolicy.json enforces InstallUpdates=never offline" {
  run offline 'stat -c "%a" /etc/tailscale/syspolicy.json && jq -c . /etc/tailscale/syspolicy.json'
  [ "$status" -eq 0 ]
  [ "$output" = $'644\n{"InstallUpdates":"never"}' ]
  run offline 'set -eu
    d=$(mktemp -d)
    ts_pid=""
    cleanup() {
      if [ -n "$ts_pid" ]; then
        kill "$ts_pid" 2>/dev/null || true
        wait "$ts_pid" 2>/dev/null || true
      fi
      rm -rf "$d"
    }
    trap cleanup EXIT
    tailscaled --tun=userspace-networking --statedir="$d/state" --socket="$d/tailscaled.sock" --port=0 >"$d/tailscaled.log" 2>&1 &
    ts_pid=$!
    i=0
    while [ ! -S "$d/tailscaled.sock" ] && [ "$i" -lt 100 ]; do
      i=$((i + 1))
      sleep 0.1
    done
    test -S "$d/tailscaled.sock"
    policy_out="$(tailscale --socket="$d/tailscaled.sock" syspolicy list)"
    echo "$policy_out" | grep -Eq "^InstallUpdates[[:space:]]+JSONFile [(]Device[)][[:space:]]+never[[:space:]]*$"
    if grep -iE "syspolicy: (invalid|loading)" "$d/tailscaled.log" >&2; then exit 1; fi
    backend_state="$(tailscale --socket="$d/tailscaled.sock" status --json | jq -r ".BackendState")"
    test "$backend_state" = "NeedsLogin"
    tailscale --socket="$d/tailscaled.sock" set --auto-update=true
    apply="$(tailscale --socket="$d/tailscaled.sock" debug prefs | jq -r ".AutoUpdate.Apply")"
    test "$apply" = "false"
    echo "syspolicy-enforced"
  '
  [ "$status" -eq 0 ] || { echo "tailscale syspolicy check failed: $output"; false; }
  [ "$output" = "syspolicy-enforced" ]
}

@test "bun + bunx: pinned version, relative symlink, executes JavaScript offline" {
  run offline 'bun --version'
  [ "$status" -eq 0 ]
  [ "$output" = "$BUN_VERSION" ]
  run offline 'bunx --version'
  [ "$status" -eq 0 ]
  [ "$output" = "$BUN_VERSION" ]
  run offline 'readlink /usr/local/bin/bunx'
  [ "$output" = "bun" ]
  run offline "bun -e 'console.log(6*7)'"
  [ "$status" -eq 0 ]
  [ "$output" = "42" ]
}

@test "gh: pinned version, on PATH, runs offline, keeps its config under /data" {
  run offline 'gh --version | head -n1'
  [ "$status" -eq 0 ]
  [ "$(cut -d' ' -f3 <<<"$output")" = "$GH_VERSION" ]
  run offline 'command -v gh'
  [ "$output" = "/usr/local/bin/gh" ]
  run offline 'echo "$GH_CONFIG_DIR"'
  [ "$output" = "/data/.config/gh" ]
  run offline 'echo "$ALPHACLAW_GATEWAY_ENV_PASSTHROUGH"'
  [ "$output" = "GH_CONFIG_DIR,RUSTUP_HOME,CARGO_HOME" ]
  # no login is baked into the image
  run offline 'gh auth status >/dev/null 2>&1; echo "exit=$?"'
  [ "$output" = "exit=1" ]
  run offline 'test -e /data/.config/gh/hosts.yml'
  [ "$status" -ne 0 ]
}

@test "monolith: pinned version, archives a local page offline" {
  run offline 'monolith --version'
  [ "$status" -eq 0 ]
  [ "$output" = "monolith ${MONOLITH_VERSION}" ]
  run offline 'printf "<html><head><title>t</title></head><body><p>hello</p></body></html>" > /x.html && monolith -I -q /x.html'
  [ "$status" -eq 0 ]
  grep -q '<html' <<<"$output"
  grep -q 'hello' <<<"$output"
}

@test "ngrok: pinned version, on PATH, runs offline" {
  run offline 'ngrok version'
  [ "$status" -eq 0 ]
  [ "$output" = "ngrok version ${NGROK_VERSION}" ]
  run offline 'command -v ngrok'
  [ "$output" = "/usr/local/bin/ngrok" ]
}

@test "node: the image runs the version its base tag names" {
  run offline 'node --version'
  [ "$status" -eq 0 ]
  [ "$output" = "v$(sed -nE 's/^FROM node:([0-9.]+)-bookworm-slim@sha256:[0-9a-f]+$/\1/p' "$REPO/Dockerfile")" ]
}

@test "rust: pinned minimal toolchain on PATH (non-login, login, and gateway env), compiles and links offline" {
  run offline 'command -v rustc && command -v cargo && printf "%s|%s\n" "$RUSTUP_HOME" "$CARGO_HOME"'
  [ "$status" -eq 0 ]
  [ "$output" = $'/usr/local/cargo/bin/rustc\n/usr/local/cargo/bin/cargo\n/usr/local/rustup|/usr/local/cargo' ]
  run offline "rustc --version | cut -d' ' -f2"
  [ "$status" -eq 0 ]
  [ "$output" = "$RUST_VERSION" ]
  run offline "cargo --version | cut -d' ' -f2"
  [ "$status" -eq 0 ]
  [ "$output" = "$RUST_VERSION" ]
  # Minimal profile: rustc, cargo, rust-std present; rust-docs absent; no monolith build cache
  run offline 'rustup component list --installed'
  [ "$status" -eq 0 ]
  grep -q '^rustc-' <<<"$output"
  grep -q '^cargo-' <<<"$output"
  grep -q '^rust-std-' <<<"$output"
  run grep -q '^rust-docs-' <<<"$output"
  [ "$status" -ne 0 ]
  run offline 'test ! -e /usr/local/cargo/registry && test ! -e /usr/local/cargo/git'
  [ "$status" -eq 0 ]
  # Toolchain trees are not group- or world-writable (upstream rust image chmods a+w)
  run offline 'find /usr/local/rustup /usr/local/cargo ! -type l -perm /0022'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "unexpected group/world-writable Rust paths: $output"; false; }
  # Shared libraries resolve for rustup and the active toolchain binaries
  run offline 'sysroot=$(rustc --print sysroot); for b in /usr/local/cargo/bin/rustup "$sysroot/bin/rustc" "$sysroot/bin/cargo"; do ldd "$b" 2>&1 | sed "s|^|$b: |"; done'
  [ "$status" -eq 0 ]
  run grep 'not found' <<<"$output"
  [ "$status" -ne 0 ] || { echo "unresolved Rust library: $output"; false; }
  # Login shells (Render Shell tab) keep Rust on PATH after /etc/profile runs
  run offline 'bash -l -c "command -v rustc && rustc --version | cut -d\" \" -f2 && cargo --version | cut -d\" \" -f2"'
  [ "$status" -eq 0 ]
  [ "$output" = $'/usr/local/cargo/bin/rustc\n'"${RUST_VERSION}"$'\n'"${RUST_VERSION}" ]
  run offline 'sh -l -c "command -v rustc && rustc --version | cut -d\" \" -f2"'
  [ "$status" -eq 0 ]
  [ "$output" = $'/usr/local/cargo/bin/rustc\n'"${RUST_VERSION}" ]
  # AlphaClaw gateway child env filter preserves GH_CONFIG_DIR, RUSTUP_HOME, CARGO_HOME
  run offline 'node -e "
    const { filterGatewayChildEnv } = require(\"/app/node_modules/alphaclaw/lib/server/gateway-env-policy\");
    const { execFileSync } = require(\"node:child_process\");
    const env = filterGatewayChildEnv({ ...process.env, HOME: \"/data\" }, { logger: {} });
    if (env.GH_CONFIG_DIR !== \"/data/.config/gh\") throw new Error(\"missing GH_CONFIG_DIR\");
    if (env.RUSTUP_HOME !== \"/usr/local/rustup\") throw new Error(\"missing RUSTUP_HOME\");
    if (env.CARGO_HOME !== \"/usr/local/cargo\") throw new Error(\"missing CARGO_HOME\");
    const r = execFileSync(\"rustc\", [\"--version\"], { env, encoding: \"utf8\" }).trim().split(\" \")[1];
    const c = execFileSync(\"cargo\", [\"--version\"], { env, encoding: \"utf8\" }).trim().split(\" \")[1];
    console.log(r + \"|\" + c);
  "'
  [ "$status" -eq 0 ] || { echo "gateway env check failed: $output"; false; }
  [ "$output" = "${RUST_VERSION}|${RUST_VERSION}" ]
  # Compile, link, and execute both raw rustc and a cargo crate offline (--network none)
  run offline 'set -eu
    d=$(mktemp -d)
    trap "rm -rf \"$d\"" EXIT
    printf "fn main() { println!(\"hello-rustc\"); }\n" > "$d/main.rs"
    rustc "$d/main.rs" -o "$d/hello"
    "$d/hello"
    cargo new --offline --vcs none --quiet "$d/app"
    cargo build --offline --quiet --manifest-path "$d/app/Cargo.toml"
    "$d/app/target/debug/app"
  '
  [ "$status" -eq 0 ] || { echo "offline compile/link smoke failed: $output"; false; }
  [ "$output" = $'hello-rustc\nHello, world!' ]
  # Verify the booted service environment (/start.sh -> alphaclaw -> gateway)
  # carries /usr/local/cargo/bin on PATH (after /app/node_modules/.bin) and
  # RUSTUP_HOME/CARGO_HOME, and compiles, links, and executes under THAT exact
  # booted env (not merely docker exec's image ENV) on the ext4 /data volume
  # ($C_BOOT uses --tmpfs /data which Docker mounts noexec; Render's /data disk is ext4 exec)
  run docker exec "$C_REUSE" node -e '
    const fs = require("node:fs");
    const path = require("node:path");
    const { execFileSync } = require("node:child_process");
    const { filterGatewayChildEnv } = require("/app/node_modules/alphaclaw/lib/server/gateway-env-policy");

    const checkPathOrder = (label, p) => {
      const parts = String(p || "").split(":");
      const appIdx = parts.indexOf("/app/node_modules/.bin");
      const localBinIdx = parts.indexOf("/usr/local/bin");
      const cargoIdx = parts.indexOf("/usr/local/cargo/bin");
      const usrBinIdx = parts.indexOf("/usr/bin");
      if (appIdx < 0 || localBinIdx < 0 || cargoIdx < 0 || usrBinIdx < 0 || !(appIdx < localBinIdx && localBinIdx < cargoIdx && cargoIdx < usrBinIdx)) {
        throw new Error(label + " unexpected PATH precedence: " + p);
      }
    };

    const logLines = fs.readFileSync("/data/start.log", "utf8").split("\n").filter((l) => l.startsWith("PATH="));
    if (!logLines.length) throw new Error("no PATH= line in /data/start.log");
    checkPathOrder("/data/start.log PATH", logLines[logLines.length - 1].slice("PATH=".length));

    // Locate the real booted alphaclaw process via /proc cmdline tokens,
    // explicitly excluding this probe and its parent so argv strings never self-match.
    const selfPids = new Set([String(process.pid), String(process.ppid)]);
    const pids = [];
    for (const name of fs.readdirSync("/proc")) {
      if (!/^\d+$/.test(name) || selfPids.has(name)) continue;
      let argv;
      try {
        argv = fs.readFileSync("/proc/" + name + "/cmdline", "utf8").split("\0").filter(Boolean);
      } catch {
        continue;
      }
      if (argv.some((arg, i) => (arg === "alphaclaw" || arg.endsWith("/alphaclaw")) && argv[i + 1] === "start")) {
        pids.push(name);
      }
    }
    if (!pids.length) throw new Error("alphaclaw start process not found");
    const allowed = new Set(["PATH", "RUSTUP_HOME", "CARGO_HOME", "GH_CONFIG_DIR", "ALPHACLAW_GATEWAY_ENV_PASSTHROUGH"]);
    const booted = {};
    for (const entry of fs.readFileSync("/proc/" + pids[0] + "/environ", "utf8").split("\0")) {
      const eq = entry.indexOf("=");
      if (eq <= 0) continue;
      const k = entry.slice(0, eq);
      if (allowed.has(k)) booted[k] = entry.slice(eq + 1);
    }

    checkPathOrder("booted alphaclaw PATH", booted.PATH);
    if (booted.RUSTUP_HOME !== "/usr/local/rustup") throw new Error("unexpected booted RUSTUP_HOME=" + booted.RUSTUP_HOME);
    if (booted.CARGO_HOME !== "/usr/local/cargo") throw new Error("unexpected booted CARGO_HOME=" + booted.CARGO_HOME);
    if (booted.GH_CONFIG_DIR !== "/data/.config/gh") throw new Error("unexpected booted GH_CONFIG_DIR=" + booted.GH_CONFIG_DIR);
    const passTokens = String(booted.ALPHACLAW_GATEWAY_ENV_PASSTHROUGH || "").split(/[\s,]+/).filter(Boolean);
    for (const k of ["GH_CONFIG_DIR", "RUSTUP_HOME", "CARGO_HOME"]) {
      if (!passTokens.includes(k)) throw new Error("booted ALPHACLAW_GATEWAY_ENV_PASSTHROUGH missing " + k);
    }

    const etcEnv = fs.readFileSync("/etc/environment", "utf8").split("\n");
    if (!etcEnv.includes("RUSTUP_HOME=/usr/local/rustup")) throw new Error("/etc/environment missing RUSTUP_HOME");
    if (!etcEnv.includes("CARGO_HOME=/usr/local/cargo")) throw new Error("/etc/environment missing CARGO_HOME");

    const childEnv = filterGatewayChildEnv(
      { ...booted, HOME: "/data", TMPDIR: "/data/tmp" },
      { logger: {}, hatch: { passthrough: booted.ALPHACLAW_GATEWAY_ENV_PASSTHROUGH, unrestricted: false } },
    );
    if (childEnv.RUSTUP_HOME !== "/usr/local/rustup") throw new Error("filtered child env missing RUSTUP_HOME");
    if (childEnv.CARGO_HOME !== "/usr/local/cargo") throw new Error("filtered child env missing CARGO_HOME");
    if (childEnv.GH_CONFIG_DIR !== "/data/.config/gh") throw new Error("filtered child env missing GH_CONFIG_DIR");

    const which = execFileSync("sh", ["-c", "command -v rustc && command -v cargo"], { env: childEnv, encoding: "utf8" }).trim();
    if (which !== "/usr/local/cargo/bin/rustc\n/usr/local/cargo/bin/cargo") throw new Error("unexpected booted binary paths: " + which);

    const etcMap = {};
    for (const line of etcEnv) {
      const eq = line.indexOf("=");
      if (eq > 0) etcMap[line.slice(0, eq)] = line.slice(eq + 1);
    }
    // Cron-equivalent minimal environment: PATH=/usr/bin:/bin + pam_env /etc/environment
    const cronEnv = {
      PATH: "/usr/bin:/bin",
      TMPDIR: etcMap.TMPDIR,
      TEMP: etcMap.TEMP,
      TMP: etcMap.TMP,
      RUSTUP_HOME: etcMap.RUSTUP_HOME,
      CARGO_HOME: etcMap.CARGO_HOME,
    };
    const cronWhich = execFileSync("sh", ["-c", "command -v rustc && command -v cargo"], { env: cronEnv, encoding: "utf8" }).trim();
    if (cronWhich !== "/usr/bin/rustc\n/usr/bin/cargo") throw new Error("unexpected cron binary paths: " + cronWhich);

    const dir = fs.mkdtempSync("/data/tmp/rust-boot-");
    try {
      const src = path.join(dir, "main.rs");
      const bin = path.join(dir, "hello");
      fs.writeFileSync(src, "fn main() { println!(\"hello-boot\"); }\n");
      execFileSync("rustc", [src, "-o", bin], { env: childEnv });
      const out = execFileSync(bin, [], { env: childEnv, encoding: "utf8" }).trim();
      const cargoVer = execFileSync("cargo", ["--version"], { env: childEnv, encoding: "utf8" }).trim().split(" ")[1];
      // Also compile, link, and execute a crate under the stripped cron PATH=/usr/bin:/bin
      const cronApp = path.join(dir, "cron-app");
      execFileSync("cargo", ["new", "--offline", "--vcs", "none", "--quiet", cronApp], { env: cronEnv });
      execFileSync("cargo", ["build", "--offline", "--quiet", "--manifest-path", path.join(cronApp, "Cargo.toml")], { env: cronEnv });
      const cronOut = execFileSync(path.join(cronApp, "target", "debug", "cron-app"), [], { env: cronEnv, encoding: "utf8" }).trim();
      // OpenClaw host-exec preserves RUSTUP_HOME=/usr/local/rustup and HOME=/data
      // while stripping CARGO_HOME: prove cargo still compiles, links, and runs.
      const hadDataCargo = fs.existsSync("/data/.cargo");
      const hostExecEnv = { ...childEnv, HOME: "/data" };
      delete hostExecEnv.CARGO_HOME;
      let agentOut;
      try {
        const agentApp = path.join(dir, "agent-app");
        execFileSync("cargo", ["new", "--offline", "--vcs", "none", "--quiet", agentApp], { env: hostExecEnv });
        execFileSync("cargo", ["build", "--offline", "--quiet", "--manifest-path", path.join(agentApp, "Cargo.toml")], { env: hostExecEnv });
        agentOut = execFileSync(path.join(agentApp, "target", "debug", "agent-app"), [], { env: hostExecEnv, encoding: "utf8" }).trim();
      } finally {
        if (!hadDataCargo) fs.rmSync("/data/.cargo", { recursive: true, force: true });
      }
      console.log(out + "\n" + cargoVer + "\n" + cronOut + "\n" + agentOut);
    } finally {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  '
  [ "$status" -eq 0 ] || { echo "booted compile/link smoke failed: $output"; false; }
  [ "$output" = $'hello-boot\n'"${RUST_VERSION}"$'\nHello, world!\nHello, world!' ]
}

@test "Rust hardware/FFI build dependencies: pkg-config (libudev, libusb-1.0), cmake, clang, and libclang-dev work offline" {
  run offline 'for p in pkg-config libudev-dev libusb-1.0-0-dev cmake clang libclang-dev; do dpkg -s "$p" 2>/dev/null | grep -qx "Status: install ok installed" || echo "missing $p"; done'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "$output"; false; }

  run offline 'pkg-config --cflags --libs libudev libusb-1.0'
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -q -- '-ludev' <<<"$output"
  grep -q -- '-lusb-1.0' <<<"$output"

  run offline 'cmake --version | head -1; clang --version | head -1'
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -q '^cmake version ' <<<"$output"
  grep -q 'clang version ' <<<"$output"

  # Compile and link a real C snippet against libudev + libusb-1.0 with clang
  run offline 'set -e; d=$(mktemp -d); cat > "$d/probe.c" <<'''EOF'''
#include <libudev.h>
#include <libusb.h>
int main(void) {
  struct udev *u = udev_new();
  if (u) udev_unref(u);
  const struct libusb_version *v = libusb_get_version();
  return v ? 0 : 1;
}
EOF
    clang "$d/probe.c" -o "$d/probe" $(pkg-config --cflags --libs libudev libusb-1.0)
    "$d/probe"
    echo ok'
  [ "$status" -eq 0 ] || { echo "clang + libudev/libusb compile/link failed: $output"; false; }
  [ "$output" = "ok" ]

  # libclang.so (used by bindgen/clang-sys) exists, is readable, and resolves all deps
  run offline 'set -e; f=$(find /usr/lib -maxdepth 3 -name "libclang.so" | head -1); test -r "$f"; ldd "$f" 2>&1'
  [ "$status" -eq 0 ] || { echo "libclang check failed: $output"; false; }
  run grep 'not found' <<<"$output"
  [ "$status" -ne 0 ] || { echo "libclang unresolved: $output"; false; }
}

@test "ARM64 cross-compile: cargo builds valid aarch64 ELF under shell, cron, and real OpenClaw sanitizeHostExecEnv" {
  run offline 'rustup target list --installed'
  [ "$status" -eq 0 ]
  grep -qx 'aarch64-unknown-linux-gnu' <<<"$output"

  if [ "$ARCH" != "arm64" ]; then
    run offline 'for p in gcc-aarch64-linux-gnu libc6-dev-arm64-cross; do dpkg -s "$p" 2>/dev/null | grep -qx "Status: install ok installed" || echo "missing $p"; done'
    [ "$status" -eq 0 ]
    [ -z "$output" ] || { echo "$output"; false; }
    run offline 'aarch64-linux-gnu-gcc --version | head -1'
    [ "$status" -eq 0 ]
    grep -q 'aarch64-linux-gnu-gcc' <<<"$output"
    # No /.cargo/config.toml (which would shadow /data/.cargo/config.toml from cwd=/app);
    # instead /usr/local/cargo/bin/rustc is a fallback wrapper (0755) while rustup remains ELF.
    run offline 'test ! -e /.cargo/config.toml && test -x /usr/local/cargo/bin/rustup && test "$(od -An -tx1 -N4 /usr/local/cargo/bin/rustup | tr -d " \n")" = "7f454c46" && stat -c "%a" /usr/local/cargo/bin/rustc'
    [ "$status" -eq 0 ] || { echo "$output"; false; }
    [ "$output" = "755" ]
  fi

  # Prove real AlphaClaw filterGatewayChildEnv -> real OpenClaw sanitizeHostExecEnv
  # (which strips CARGO_HOME and blocks CARGO_TARGET_*_LINKER) + shell + cron + direct
  # rustc all cross-compile and link a valid aarch64 ELF binary on the booted /data
  # container, AND prove both /data/.cargo/config.toml (even from cwd=/app with
  # --manifest-path) and project .cargo/config.toml override the fallback linker.
  run docker exec -e "TEST_ARCH=${ARCH}" "$C_BOOT" node -e '
    (async () => {
      const fs = require("node:fs");
      const path = require("node:path");
      const { execFileSync } = require("node:child_process");
      const { filterGatewayChildEnv } = require("/app/node_modules/alphaclaw/lib/server/gateway-env-policy");
      const childEnv = filterGatewayChildEnv(
        { ...process.env, HOME: "/data", TMPDIR: "/data/tmp" },
        { logger: {}, hatch: { passthrough: process.env.ALPHACLAW_GATEWAY_ENV_PASSTHROUGH, unrestricted: false } },
      );
      const distDir = "/app/node_modules/openclaw/dist";
      const secFile = fs.readdirSync(distDir).find((f) => /^host-env-security-.*\.mjs$/.test(f));
      if (!secFile) throw new Error("OpenClaw host-env-security module not found");
      const secMod = await import(path.join(distDir, secFile));
      const sanitize = Object.values(secMod).find((v) => typeof v === "function" && /sanitizeHostExecEnv/.test(v.name));
      if (!sanitize) throw new Error("sanitizeHostExecEnv export not found");

      const sanitized = sanitize({
        baseEnv: { ...childEnv, HOME: "/data" },
        overrides: { CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER: "should-be-blocked" },
      });
      const execEnv = sanitized && sanitized.env ? sanitized.env : sanitized;
      if (execEnv.CARGO_HOME !== undefined) throw new Error("expected CARGO_HOME stripped by OpenClaw sanitizer");
      if (execEnv.CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER !== undefined) throw new Error("expected linker env override blocked");
      if (execEnv.RUSTUP_HOME !== "/usr/local/rustup") throw new Error("expected RUSTUP_HOME preserved: " + execEnv.RUSTUP_HOME);

      const cronEnv = { PATH: "/usr/bin:/bin", HOME: "/data", RUSTUP_HOME: "/usr/local/rustup" };
      const isArm64Elf = (binPath) => {
        const b = fs.readFileSync(binPath);
        return b[0] === 0x7f && b[1] === 0x45 && b[2] === 0x4c && b[3] === 0x46 && b[4] === 2 && b[5] === 1 && b.readUInt16LE(18) === 0xb7;
      };

      const hadDataCargo = fs.existsSync("/data/.cargo");
      const dir = fs.mkdtempSync("/data/tmp/arm64-boot-");
      try {
        const appDir = path.join(dir, "app");
        execFileSync("cargo", ["new", "--offline", "--vcs", "none", "--quiet", appDir], { env: childEnv });
        const manifest = path.join(appDir, "Cargo.toml");

        for (const [label, envObj] of [["sanitized", execEnv], ["shell", childEnv], ["cron", cronEnv]]) {
          const tdir = path.join(dir, "target-" + label);
          execFileSync("cargo", ["build", "--offline", "--quiet", "--target", "aarch64-unknown-linux-gnu", "--manifest-path", manifest, "--target-dir", tdir], { env: envObj });
          const bin = path.join(tdir, "aarch64-unknown-linux-gnu", "debug", "app");
          if (!isArm64Elf(bin)) throw new Error(label + " did not produce an aarch64 ELF64 binary");
        }

        // Direct rustc --target aarch64-unknown-linux-gnu under sanitized exec env
        const rawSrc = path.join(dir, "raw.rs");
        const rawBin = path.join(dir, "raw-arm64");
        fs.writeFileSync(rawSrc, "fn main() {}\n");
        execFileSync("rustc", ["--target", "aarch64-unknown-linux-gnu", rawSrc, "-o", rawBin], { env: execEnv });
        if (!isArm64Elf(rawBin)) throw new Error("direct rustc did not produce an aarch64 ELF64 binary");

        // On non-arm64 hosts, both /data/.cargo/config.toml (invoked from cwd=/app with
        // --manifest-path and CARGO_HOME stripped) and project .cargo/config.toml must
        // override the fallback rustc wrapper linker.
        if (process.env.TEST_ARCH !== "arm64") {
          const dataCfgDir = "/data/.cargo";
          const dataCfgPath = path.join(dataCfgDir, "config.toml");
          const prevDataCfg = fs.existsSync(dataCfgPath) ? fs.readFileSync(dataCfgPath) : null;
          try {
            fs.mkdirSync(dataCfgDir, { recursive: true });
            fs.writeFileSync(dataCfgPath, "[target.aarch64-unknown-linux-gnu]\nlinker = \"/nonexistent-data-linker\"\n");
            let dataOverrideHit = false;
            try {
              execFileSync("cargo", ["build", "--offline", "--quiet", "--target", "aarch64-unknown-linux-gnu", "--manifest-path", manifest, "--target-dir", path.join(dir, "target-data-override")], { cwd: "/app", env: execEnv, stdio: "pipe" });
            } catch (e) {
              const errText = String(e.stderr || "") + String(e.stdout || "");
              dataOverrideHit = errText.includes("/nonexistent-data-linker");
            }
            if (!dataOverrideHit) throw new Error("/data/.cargo/config.toml did not override fallback linker from cwd=/app");
          } finally {
            if (prevDataCfg === null) fs.rmSync(dataCfgPath, { force: true });
            else fs.writeFileSync(dataCfgPath, prevDataCfg);
          }

          const projCfgDir = path.join(appDir, ".cargo");
          fs.mkdirSync(projCfgDir, { recursive: true });
          fs.writeFileSync(path.join(projCfgDir, "config.toml"), "[target.aarch64-unknown-linux-gnu]\nlinker = \"/nonexistent-override-linker\"\n");
          let overrideHit = false;
          try {
            execFileSync("cargo", ["build", "--offline", "--quiet", "--target", "aarch64-unknown-linux-gnu", "--target-dir", path.join(dir, "target-override")], { cwd: appDir, env: execEnv, stdio: "pipe" });
          } catch (e) {
            const errText = String(e.stderr || "") + String(e.stdout || "");
            overrideHit = errText.includes("/nonexistent-override-linker");
          }
          if (!overrideHit) throw new Error("project .cargo/config.toml did not override fallback linker");
        }
        console.log("arm64-ok");
      } finally {
        fs.rmSync(dir, { recursive: true, force: true });
        if (!hadDataCargo) fs.rmSync("/data/.cargo", { recursive: true, force: true });
      }
    })().catch((e) => { console.error(e && e.stack ? e.stack : e); process.exit(1); });
  '
  [ "$status" -eq 0 ] || { echo "ARM64 cross-compile test failed: $output"; false; }
  [ "$output" = "arm64-ok" ]
}

@test "parametric CAD venv: cad-python matches pins, exports STEP/STL/SVG/DXF, passes trimesh + ldd + perms offline and on booted /data" {
  # Runtime GL/X11 libs present; python3-venv kept build-only; out-of-scope EDA absent
  run offline 'for p in libgl1 libglu1-mesa libxrender1; do dpkg -s "$p" 2>/dev/null | grep -qx "Status: install ok installed" || echo "missing $p"; done'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "$output"; false; }

  run offline 'for b in klayout; do command -v "$b" >/dev/null && echo "unexpected $b"; done; true'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "$output"; false; }

  # Container-scoped under /usr/local/cad-venv, root-owned, zero group/world-writable paths
  run offline 'test -d /usr/local/cad-venv && ! test -e /data/cad-venv && test "$(stat -c %u:%g /usr/local/cad-venv)" = "0:0" && find /usr/local/cad-venv ! -type l -perm /022 -print'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "group/world-writable paths under /usr/local/cad-venv: $output"; false; }

  # Zero unresolved shared libraries across OpenCASCADE (OCP + cadquery_ocp.libs) and VTK
  run offline 'sp=/usr/local/cad-venv/lib/python3.11/site-packages; find "$sp/OCP" "$sp/cadquery_ocp.libs" "$sp/vtkmodules" -type f -name "*.so*" | while read -r f; do ldd "$f" 2>&1 | grep "not found" | sed "s|^|$f: |"; done; true'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "unresolved CAD shared libraries: $output"; false; }

  # Works under clean env (no VIRTUAL_ENV, no PYTHONPATH) on both normal PATH and cron PATH=/usr/bin:/bin
  run offline 'env -i PATH=/usr/local/bin:/usr/bin:/bin HOME=/tmp cad-python -c "import sys, cadquery as cq, trimesh, numpy as np; print(sys.prefix, cq.__version__, trimesh.__version__, np.__version__)"'
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$output" = "/usr/local/cad-venv ${CADQUERY_VERSION} ${TRIMESH_VERSION} ${NUMPY_VERSION}" ]

  run offline 'env -i PATH=/usr/bin:/bin HOME=/tmp cad-python -c "import sys, cadquery as cq, trimesh, numpy as np; print(sys.prefix, cq.__version__, trimesh.__version__, np.__version__)"'
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$output" = "/usr/local/cad-venv ${CADQUERY_VERSION} ${TRIMESH_VERSION} ${NUMPY_VERSION}" ]

  # Transitive dependency consistency (installed via --require-hashes --no-deps)
  run offline '/usr/local/cad-venv/bin/pip check'
  [ "$status" -eq 0 ] || { echo "pip check failed: $output"; false; }

  # Out-of-scope gdstk must not be installed
  run offline 'cad-python -c "import gdstk"'
  [ "$status" -ne 0 ]

  # matplotlib cache defaults under TMPDIR (/data/tmp/matplotlib), never git-synced XDG_CONFIG_HOME (/data/.openclaw)
  run docker exec "$C_BOOT" sh -c '
    rm -rf /data/.openclaw/matplotlib /data/tmp/matplotlib &&
    out1="$(env -i PATH=/usr/local/bin:/usr/bin:/bin HOME=/data XDG_CONFIG_HOME=/data/.openclaw TMPDIR=/data/tmp cad-python -c "import matplotlib; print(matplotlib.get_configdir())")" &&
    out2="$(env -i PATH=/usr/bin:/bin HOME=/data XDG_CONFIG_HOME=/data/.openclaw TMPDIR=/data/tmp /usr/bin/cad-python -c "import matplotlib; print(matplotlib.get_configdir())")" &&
    out3="$(env -i PATH=/usr/local/bin:/usr/bin:/bin HOME=/data XDG_CONFIG_HOME=/data/.openclaw TMPDIR=/data/tmp MPLCONFIGDIR=/data/tmp/custom-mpl cad-python -c "import matplotlib; print(matplotlib.get_configdir())")" &&
    test "$out1" = "/data/tmp/matplotlib" &&
    test "$out2" = "/data/tmp/matplotlib" &&
    test "$out3" = "/data/tmp/custom-mpl" &&
    test ! -e /data/.openclaw/matplotlib &&
    rm -rf /data/tmp/matplotlib /data/tmp/custom-mpl &&
    echo "mpl-ok"
  '
  [ "$status" -eq 0 ] || { echo "MPLCONFIGDIR check failed: $output"; false; }
  [ "$output" = "mpl-ok" ]

  # Real parametric CAD export (STEP, STL, SVG, DXF) + trimesh validation on booted /data container
  run docker exec "$C_BOOT" env -i PATH=/usr/local/bin:/usr/bin:/bin HOME=/data TMPDIR=/data/tmp cad-python -c '
import os, shutil, tempfile, cadquery as cq, trimesh, numpy as np
d = tempfile.mkdtemp(prefix="cad-e2e-", dir="/data/tmp")
try:
    part = cq.Workplane("XY").box(20, 10, 6).faces(">Z").workplane().hole(4.0)
    step_p = os.path.join(d, "part.step")
    stl_p = os.path.join(d, "part.stl")
    svg_p = os.path.join(d, "part.svg")
    dxf_p = os.path.join(d, "part.dxf")
    cq.exporters.export(part, step_p)
    cq.exporters.export(part, stl_p)
    cq.exporters.export(part, svg_p)
    cq.exporters.export(part.section(), dxf_p)
    for p in (step_p, stl_p, svg_p, dxf_p):
        assert os.path.getsize(p) > 0, f"empty output: {p}"
    with open(step_p, "r", encoding="utf-8", errors="replace") as f:
        assert "ISO-10303-21" in f.read(256)
    mesh = trimesh.load(stl_p)
    expected_vol = 20 * 10 * 6 - np.pi * (2.0 ** 2) * 6
    assert mesh.is_watertight, "mesh not watertight"
    assert abs(mesh.volume - expected_vol) < 2.0, f"unexpected volume {mesh.volume} vs {expected_vol}"
    print("cad-boot-ok")
finally:
    shutil.rmtree(d, ignore_errors=True)
'
  [ "$status" -eq 0 ] || { echo "booted CAD export test failed: $output"; false; }
  [ "$output" = "cad-boot-ok" ]
}

@test "X11 tools: all 37 binaries resolve and Xvfb serves a display the utilities can query, offline" {
  run offline 'for b in Xvfb xvfb-run xauth appres editres listres luit viewres xdpyinfo xdriinfo xev xfd xfontsel xkill xlsatoms xlsclients xlsfonts xmessage xprop xvinfo xwininfo setxkbmap xkbbell xkbcomp xkbevd xkbprint xkbvleds xkbwatch bdftopcf bdftruncate fonttosfnt mkfontdir mkfontscale ucs2any update-fonts-alias update-fonts-dir update-fonts-scale; do command -v "$b" >/dev/null || echo "missing $b"; done'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "$output"; false; }
  run offline "xvfb-run -a -s '-screen 0 1280x800x24' sh -c 'xdpyinfo | grep \"dimensions:\"; xprop -root >/dev/null && xwininfo -root >/dev/null && setxkbmap -print >/dev/null && echo ok'"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -q '1280x800 pixels' <<<"$output"
  [ "${output##*$'\n'}" = "ok" ]
  run offline 'ls -A /tmp/.X11-unix 2>/dev/null; ls -d /tmp/.X*-lock 2>/dev/null; true'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "build smoke left X state in the image: $output"; false; }
}

@test "PostgreSQL client: psql/pg_dump/pg_restore are major \$PG_MAJOR in the Debian layout, no server" {
  for b in psql pg_dump pg_restore; do
    run offline "$b --version"
    [ "$status" -eq 0 ]
    grep -qF "(PostgreSQL) ${PG_MAJOR}." <<<"$output"
    run offline "test -x /usr/lib/postgresql/${PG_MAJOR}/bin/$b"
    [ "$status" -eq 0 ]
  done
  run offline 'command -v psql'
  [ "$output" = "/usr/bin/psql" ]
  # dpkg -s (not dpkg-query -W): -W exits 0 for any name the database has
  # heard of, and postgresql-client-N *Suggests* the server package.
  run offline "dpkg -s postgresql-client-${PG_MAJOR}"
  [ "$status" -eq 0 ]
  run offline "test -e /usr/lib/postgresql/${PG_MAJOR}/bin/postgres"
  [ "$status" -ne 0 ]
  run offline "dpkg -s postgresql-${PG_MAJOR}"
  [ "$status" -ne 0 ]
}

@test "git-lfs: installed system-wide and functional (a tracked file lands in .git/lfs/objects)" {
  run offline 'git lfs version'
  [ "$status" -eq 0 ]
  grep -q 'git-lfs/' <<<"$output"
  run offline 'git config --system filter.lfs.process'
  [ "$output" = "git-lfs filter-process" ]
  run offline 'set -e; mkdir /r; cd /r; { git init -q; git lfs track "*.bin"; head -c 64 /dev/urandom > a.bin; git add .; git -c user.email=t@e -c user.name=t commit -qm x; } >/dev/null 2>&1; find .git/lfs/objects -type f | wc -l'
  [ "$status" -eq 0 ]
  [ "$output" = "1" ]
}

@test "support tools: jq, openssl, ca-certificates, flock (util-linux), fuser (psmisc) work offline" {
  run offline "echo '{\"a\":1}' | jq -e .a"
  [ "$status" -eq 0 ]
  [ "$output" = "1" ]
  run offline 'openssl rand -hex 4'
  [ "$status" -eq 0 ]
  [[ "$output" =~ ^[0-9a-f]{8}$ ]]
  run offline 'openssl version'
  [ "$status" -eq 0 ]
  grep -q '^OpenSSL 3' <<<"$output"
  run offline 'test -s /etc/ssl/certs/ca-certificates.crt'
  [ "$status" -eq 0 ]
  run offline 'flock -n /e2e.lock true && flock --version'
  [ "$status" -eq 0 ]
  grep -q 'util-linux' <<<"$output"
  run offline 'fuser -V 2>&1'
  [ "$status" -eq 0 ]
  grep -qi 'psmisc' <<<"$output"
}

@test "PDF tools and CJK fonts: pdftotext, pdfinfo and Noto Sans CJK work offline" {
  run offline 'pdftotext -v 2>&1 && pdfinfo -v 2>&1'
  [ "$status" -eq 0 ]
  grep -q 'pdftotext version' <<<"$output"
  grep -q 'pdfinfo version' <<<"$output"
  run offline 'fc-list :lang=ja family'
  [ "$status" -eq 0 ]
  grep -qF 'Noto Sans CJK JP' <<<"$output"
}

@test "OCR tools: pdftoppm and tesseract with English traineddata work offline" {
  run offline 'pdftoppm -v 2>&1'
  [ "$status" -eq 0 ]
  grep -q 'pdftoppm version' <<<"$output"
  run offline 'tesseract --version 2>&1'
  [ "$status" -eq 0 ]
  grep -q '^tesseract ' <<<"$output"
  run offline 'tesseract --list-langs 2>&1'
  [ "$status" -eq 0 ]
  grep -qx 'eng' <<<"$output"
  run offline 'set -e; d=$(mktemp -d); font=$(fc-match -f "%{file}" sans); convert -size 260x80 xc:white -font "$font" -pointsize 44 -fill black -gravity center -annotate +0+0 "HELLO" "$d/ocr.png"; tesseract "$d/ocr.png" stdout -l eng --psm 7 2>/dev/null | tr -d "[:space:]"'
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$output" = "HELLO" ] || { echo "unexpected OCR output: $output"; false; }
}

@test "DjVu tools: ddjvu, djvused and djvutxt work offline and a DjVu file converts to a PDF that opens" {
  run offline 'for b in ddjvu djvused djvutxt; do command -v "$b" >/dev/null || echo "missing $b"; done'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "$output"; false; }
  # A 64x64 black square on a 128x128 page: bitmap -> DjVu -> PDF -> page image.
  run offline 'set -e; d=$(mktemp -d); cd "$d"
    convert -size 128x128 xc:white -fill black -draw "rectangle 32,32 95,95" page.pbm
    cjb2 -dpi 100 page.pbm page.djvu
    printf "(page 0 0 128 128 \"hello djvu\")\n" > page.txt
    djvused page.djvu -e "select 1; set-txt page.txt; save"
    echo "pages=$(djvused page.djvu -e n) text=$(djvutxt page.djvu | tr -d "\f\n")"
    ddjvu -format=pdf page.djvu page.pdf
    pdfinfo page.pdf | grep "^Pages:"
    pdftoppm -r 100 -png -singlefile page.pdf out
    convert out.png -format "size=%wx%h center=%[fx:p{64,64}.r] corner=%[fx:p{4,4}.r]\n" info:'
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -qx 'pages=1 text=hello djvu' <<<"$output" || { echo "$output"; false; }
  grep -qE '^Pages: +1$' <<<"$output" || { echo "$output"; false; }
  grep -qx 'size=128x128 center=0 corner=1' <<<"$output" || { echo "$output"; false; }
}

@test "ffmpeg and ffprobe encode and probe audio offline" {
  run offline 'ffmpeg -hide_banner -version | head -1; ffprobe -hide_banner -version | head -1'
  [ "$status" -eq 0 ]
  grep -q '^ffmpeg version ' <<<"$output"
  grep -q '^ffprobe version ' <<<"$output"
  for pair in libmp3lame:mp3 libopus:opus aac:aac; do
    enc="${pair%%:*}" want="${pair##*:}"
    run offline "d=\$(mktemp -d) && ffmpeg -hide_banner -loglevel error -f lavfi -i sine=frequency=440:duration=1 -c:a $enc \$d/a.mka && ffprobe -v error -show_entries stream=codec_name -of csv=p=0 \$d/a.mka"
    [ "$status" -eq 0 ] || { echo "$enc encode failed: $output"; false; }
    [ "$output" = "$want" ] || { echo "$enc probed as: $output"; false; }
  done
}

@test "archive, search and database tools work offline" {
  run offline 'set -e; d=$(mktemp -d); cd "$d"; printf "hello baked tools\n" > a.txt
    zstd -q a.txt -o a.zst && zstd -dqc a.zst | grep -qx "hello baked tools"
    xz -kc a.txt > a.xz && xz -dc a.xz | grep -qx "hello baked tools"
    zip -q a.zip a.txt && mkdir x && unzip -q a.zip -d x && cmp a.txt x/a.txt
    rg -q "baked" a.txt
    sqlite3 db.sqlite "create table t(v); insert into t values (40),(2); select sum(v) from t;"'
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$output" = "42" ]
}

@test "imagemagick converts PNG to JPEG offline and its policy still refuses PDF" {
  run offline 'set -e; d=$(mktemp -d); convert -size 8x8 xc:red "$d/a.png" && convert "$d/a.png" "$d/a.jpg" && identify -format "%m" "$d/a.jpg"'
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$output" = "JPEG" ]
  # Debian's policy.xml forbids the PDF/PS coders (Ghostscript attack surface); keep it.
  run offline 'd=$(mktemp -d); printf "%%PDF-1.4\n" > "$d/a.pdf"; convert "$d/a.pdf" "$d/a.png"'
  [ "$status" -ne 0 ]
  grep -qF 'not allowed by the security policy `PDF'"'" <<<"$output" || { echo "$output"; false; }
}

@test "Chrome's runtime libraries are installed and every shared object they ship resolves" {
  run offline 'for p in libatk1.0-0 libatk-bridge2.0-0 libcups2 libxcomposite1 libxdamage1 libatspi2.0-0 libnss3 libnspr4 libgbm1 libxkbcommon0 libxrandr2 libasound2 libpango-1.0-0 libcairo2; do dpkg -s "$p" 2>/dev/null | grep -qx "Status: install ok installed" || echo "missing $p"; done'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "$output"; false; }
  run offline 'for p in libatk1.0-0 libatk-bridge2.0-0 libcups2 libxcomposite1 libxdamage1 libatspi2.0-0 libnss3 libnspr4 libgbm1 libxkbcommon0 libxrandr2 libasound2 libpango-1.0-0 libcairo2; do dpkg -L "$p" | grep -E "[.]so([.][0-9]+)*$" | while read -r f; do [ -f "$f" ] && [ ! -L "$f" ] && ldd "$f" 2>&1 | sed "s|^|$f: |"; done; done; true'
  [ "$status" -eq 0 ]
  [ "$(grep -c '=>' <<<"$output")" -gt 0 ] || { echo "no libraries checked: $output"; false; }
  run grep 'not found' <<<"$output"
  [ "$status" -ne 0 ] || { echo "unresolved: $output"; false; }
}

@test "retained utilities: the original toolset is still present and tmux runs" {
  run offline 'for b in git curl python3 make g++ cron vim screen node npm claude openclaw alphaclaw; do command -v "$b" >/dev/null || { echo "missing $b"; exit 1; }; done; tmux -V'
  [ "$status" -eq 0 ]
  grep -q '^tmux ' <<<"$output"
}

@test "build tooling and service scaffolding never reach the runtime image" {
  # gpg is purged after importing the PGDG key; rustc/cargo are intentionally baked.
  for p in gpg; do
    run offline "command -v $p"
    [ "$status" -ne 0 ]
  done
  for f in /root/.gnupg /etc/systemd/system/tailscaled.service /lib/systemd/system/tailscaled.service \
           /etc/default/tailscaled /etc/caddy /var/lib/tailscale /opt/pg.env /opt/kicad.env /opt/baked-tools.env /cad.env /blender.env /hw-sim.env /sim-requirements.txt /root/.atopile /out; do
    run offline "test -e $f"
    [ "$status" -ne 0 ]
  done
  run offline "dpkg -s python3-venv"
  [ "$status" -ne 0 ]
  run offline "dpkg -s systemd"
  [ "$status" -ne 0 ]
  run offline "command -v uv"
  [ "$status" -ne 0 ]
}

@test "kicad-cli: pinned major from bookworm-backports, runs headless ERC/DRC/BOM/Gerber/STEP/GLB offline with clean ldd" {
  run offline 'command -v kicad-cli'
  [ "$status" -eq 0 ]
  [ "$output" = "/usr/bin/kicad-cli" ]

  run offline 'kicad-cli --version'
  [ "$status" -eq 0 ]
  grep -qE "^${KICAD_MAJOR}\." <<<"$output"

  # Heavy optional library/3D/doc packages and systemd must stay out
  for p in kicad-libraries kicad-footprints kicad-symbols kicad-packages3d kicad-demos systemd systemd-sysv; do
    run offline "dpkg -s $p"
    [ "$status" -ne 0 ]
  done

  # Zero unresolved shared libraries on kicad-cli and kiface modules
  run offline 'for f in /usr/bin/kicad-cli /usr/bin/_*.kiface; do [ -f "$f" ] || continue; ldd "$f" 2>&1 | sed "s|^|$f: |"; done'
  [ "$status" -eq 0 ]
  run grep 'not found' <<<"$output"
  [ "$status" -ne 0 ] || { echo "kicad unresolved libs: $output"; false; }

  # Real offline headless ERC, BOM, DRC, Gerber, STEP, and GLB exports
  run offline 'set -eu
    d="$(mktemp -d)"
    cat > "$d/test.kicad_sch" <<"EOF"
(kicad_sch
  (version 20231120)
  (generator "e2e")
  (uuid "00000000-0000-0000-0000-000000000001")
  (paper "A4")
)
EOF
    cat > "$d/test.kicad_pcb" <<"EOF"
(kicad_pcb
  (version 20240108)
  (generator "e2e")
  (general (thickness 1.6))
  (paper "A4")
  (layers
    (0 "F.Cu" signal)
    (31 "B.Cu" signal)
    (44 "Edge.Cuts" user)
  )
  (setup (pad_to_mask_clearance 0))
  (net 0 "")
  (gr_rect (start 0 0) (end 20 10) (stroke (width 0.1) (type solid)) (fill none) (layer "Edge.Cuts") (uuid "00000000-0000-0000-0000-000000000002"))
)
EOF
    kicad-cli sch erc --output "$d/erc.rpt" "$d/test.kicad_sch"
    kicad-cli sch export bom --output "$d/bom.csv" "$d/test.kicad_sch"
    kicad-cli pcb drc --output "$d/drc.rpt" "$d/test.kicad_pcb"
    mkdir -p "$d/gerbers"
    kicad-cli pcb export gerbers --output "$d/gerbers" "$d/test.kicad_pcb"
    kicad-cli pcb export step --output "$d/board.step" "$d/test.kicad_pcb"
    kicad-cli pcb export glb --output "$d/board.glb" "$d/test.kicad_pcb"
    test -s "$d/erc.rpt" && test -s "$d/bom.csv" && test -s "$d/drc.rpt"
    test -s "$d/board.step" && grep -qF "ISO-10303-21" "$d/board.step"
    test -s "$d/board.glb"
    test "$(find "$d/gerbers" -type f | wc -l)" -ge 3
    echo "kicad-offline-ok"
  '
  [ "$status" -eq 0 ] || { echo "kicad-cli offline smoke failed: $output"; false; }
  [ "$output" = "kicad-offline-ok" ] || grep -q 'kicad-offline-ok' <<<"$output"
}

@test "blender: pinned LTS on amd64, container-scoped at /opt/blender, clean ldd, headless Cycles CPU + OIDN render offline" {
  if [ "$ARCH" != "amd64" ]; then
    run offline 'test ! -e /opt/blender && test ! -e /usr/local/bin/blender'
    [ "$status" -eq 0 ]
    return 0
  fi

  run offline 'command -v blender && readlink /usr/local/bin/blender'
  [ "$status" -eq 0 ]
  [ "$output" = $'/usr/local/bin/blender\n/opt/blender/blender' ]

  run offline 'blender --background --version | head -n1'
  [ "$status" -eq 0 ]
  grep -qF "Blender ${BLENDER_VERSION}" <<<"$output"

  # Container-scoped, root-owned, zero group/world-writable paths, GPU-only Cycles blobs pruned
  run offline 'test -d /opt/blender && ! test -e /data/blender && test "$(stat -c %u:%g /opt/blender)" = "0:0" && find /opt/blender ! -type l -perm /022 -print'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "group/world-writable paths under /opt/blender: $output"; false; }

  run offline "find /opt/blender/${BLENDER_VERSION%.*}/scripts/addons_core/cycles/lib -type f \( -name '*.cubin*' -o -name '*.ptx*' -o -name '*.fatbin*' -o -name '*.hipfb*' \) -print"
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "unexpected GPU-only Cycles blobs remained: $output"; false; }

  # Zero unresolved shared libraries on /opt/blender/blender
  run offline 'ldd /opt/blender/blender 2>&1'
  [ "$status" -eq 0 ]
  run grep 'not found' <<<"$output"
  [ "$status" -ne 0 ] || { echo "blender unresolved libs: $output"; false; }

  # Real offline headless Cycles CPU + OIDN PNG render smoke (importing an STL exported by cad-python)
  run offline 'set -eu
    d="$(mktemp -d)"
    OUT_STL="$d/cube.stl" cad-python - <<"PY"
import os, cadquery as cq
cq.exporters.export(cq.Workplane("XY").box(10, 10, 10), os.environ["OUT_STL"])
PY
    cat > "$d/render.py" <<"PY"
import bpy, os, sys
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.wm.stl_import(filepath=sys.argv[-2])
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
bpy.context.collection.objects.link(cam)
cam.location = (25, -25, 20)
cam.rotation_euler = (1.0, 0.0, 0.78)
bpy.context.scene.camera = cam
light = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", type="SUN"))
bpy.context.collection.objects.link(light)
s = bpy.context.scene
s.render.engine = "CYCLES"
s.cycles.device = "CPU"
s.cycles.samples = 4
s.cycles.use_denoising = True
s.render.resolution_x = 96
s.render.resolution_y = 96
s.render.image_settings.file_format = "PNG"
s.render.filepath = sys.argv[-1]
bpy.ops.render.render(write_still=True)
assert len(bpy.data.meshes) >= 1
with open(sys.argv[-1], "rb") as f:
    sig = f.read(8)
assert sig == b"\x89PNG\r\n\x1a\n" and os.path.getsize(sys.argv[-1]) > 100
print("blender-cycles-ok")
PY
    blender --background --factory-startup --python "$d/render.py" -- "$d/cube.stl" "$d/out.png"
  '
  [ "$status" -eq 0 ] || { echo "blender Cycles CPU render smoke failed: $output"; false; }
  grep -q 'blender-cycles-ok' <<<"$output"
}

@test "hardware runtime shared libraries (atopile + Blender): libegl1 and GL/X11/GLib packages are installed and resolve offline" {
  run offline 'for p in dbus-x11 libegl1 libgl1 libglu1-mesa libglib2.0-0 libx11-6 libxi6 libxxf86vm1 libxfixes3 libxrender1 libxkbcommon0 libsm6 libice6 libxext6; do dpkg -s "$p" 2>/dev/null | grep -qx "Status: install ok installed" || echo "missing $p"; done'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "$output"; false; }
  run offline 'for p in dbus-x11 libegl1 libgl1 libglu1-mesa libglib2.0-0 libx11-6 libxi6 libxxf86vm1 libxfixes3 libxrender1 libxkbcommon0 libsm6 libice6 libxext6; do dpkg -L "$p" | grep -E "[.]so([.][0-9]+)*$" | while read -r f; do [ -f "$f" ] && [ ! -L "$f" ] && ldd "$f" 2>&1 | sed "s|^|$f: |"; done; done; true'
  [ "$status" -eq 0 ]
  [ "$(grep -c '=>' <<<"$output")" -gt 0 ] || { echo "no libraries checked: $output"; false; }
  run grep 'not found' <<<"$output"
  [ "$status" -ne 0 ] || { echo "unresolved hardware runtime libs: $output"; false; }
}

@test "Tier-2 hardware/physics apt solvers: ngspice, gmsh, ccx, atlc, verilator, yosys, rsvg-convert run real headless workloads offline" {
  run offline 'for p in ngspice gmsh calculix-ccx atlc verilator yosys librsvg2-bin poppler-utils; do dpkg -s "$p" 2>/dev/null | grep -qx "Status: install ok installed" || echo "missing $p"; done'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "$output"; false; }

  run offline 'set -eu
    d="$(mktemp -d)"
    trap "rm -rf \"$d\"" EXIT

    # 1. ngspice DC operating-point + RC transient simulation
    cat > "$d/rc.cir" <<"EOF"
RC step and divider
V1 in 0 PULSE(0 10 0 1n 1n 10m 20m)
R1 in mid 1k
R2 mid 0 1k
C1 mid 0 1u
.tran 0.5m 5m
.op
.end
EOF
    ngspice -b "$d/rc.cir" | grep -q "No. of Data Rows"

    # 2. gmsh 3D tetrahedral mesh generation
    cat > "$d/box.geo" <<"EOF"
SetFactory("OpenCASCADE");
Box(1) = {0, 0, 0, 1, 1, 1};
Mesh.CharacteristicLengthMax = 0.5;
EOF
    gmsh -3 "$d/box.geo" -o "$d/box.msh" -v 1
    grep -qF "\$Nodes" "$d/box.msh" && grep -qF "\$Elements" "$d/box.msh"

    # 3. CalculiX ccx 3D linear static FEA
    cat > "$d/cube.inp" <<"EOF"
*NODE, NSET=NALL
1, 0.0, 0.0, 0.0
2, 1.0, 0.0, 0.0
3, 1.0, 1.0, 0.0
4, 0.0, 1.0, 0.0
5, 0.0, 0.0, 1.0
6, 1.0, 0.0, 1.0
7, 1.0, 1.0, 1.0
8, 0.0, 1.0, 1.0
*ELEMENT, TYPE=C3D8, ELSET=EALL
1, 1, 2, 3, 4, 5, 6, 7, 8
*MATERIAL, NAME=STEEL
*ELASTIC
210000.0, 0.3
*SOLID SECTION, ELSET=EALL, MATERIAL=STEEL
*BOUNDARY
1, 1, 3
2, 2, 3
3, 3, 3
4, 1, 1
4, 3, 3
*STEP
*STATIC
*CLOAD
5, 3, 100.0
6, 3, 100.0
7, 3, 100.0
8, 3, 100.0
*NODE PRINT, NSET=NALL
U
*END STEP
EOF
    (cd "$d" && ccx -i cube >/dev/null)
    grep -q "displacements" "$d/cube.dat"

    # 4. atlc 2D transmission-line impedance solver
    python3 - "$d/coax.bmp" <<"PYBMP"
import struct, sys
w, h = 40, 40
stride = ((w * 3 + 3) // 4) * 4
img = bytearray(stride * h)
for y in range(h):
    for x in range(w):
        if x < 4 or x >= w - 4 or y < 4 or y >= h - 4:
            bgr = (0, 255, 0)
        elif 16 <= x < 24 and 16 <= y < 24:
            bgr = (0, 0, 255)
        else:
            bgr = (255, 255, 255)
        img[y * stride + x * 3 : y * stride + x * 3 + 3] = bytes(bgr)
hdr = struct.pack("<2sIHHI", b"BM", 54 + len(img), 0, 0, 54)
dib = struct.pack("<IIIHHIIIIII", 40, w, h, 1, 24, 0, len(img), 2835, 2835, 0, 0)
with open(sys.argv[1], "wb") as f:
    f.write(hdr + dib + img)
PYBMP
    atlc -S "$d/coax.bmp" | grep -q "Zo="

    # 5. verilator RTL lint
    cat > "$d/inv.v" <<"EOF"
module inv(input wire a, output wire y);
  assign y = ~a;
endmodule
EOF
    verilator --version | grep -q "^Verilator "
    verilator --lint-only "$d/inv.v"

    # 6. yosys RTL synthesis
    yosys -V | grep -q "^Yosys "
    yosys -p "read_verilog $d/inv.v; synth -top inv; stat" | grep -qE "Number of cells:[[:space:]]*1"

    # 7. rsvg-convert SVG -> PNG rasterization
    printf "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"16\" height=\"16\"><rect width=\"16\" height=\"16\" fill=\"blue\"/></svg>\n" > "$d/box.svg"
    rsvg-convert "$d/box.svg" -o "$d/box.png"
    node -e "const b = require(\"node:fs\").readFileSync(process.argv[1]); if (b.length < 50 || b[0]!==0x89 || b[1]!==0x50 || b[2]!==0x4e || b[3]!==0x47) process.exit(1);" "$d/box.png"

    echo "tier2-apt-ok"
  '
  [ "$status" -eq 0 ] || { echo "Tier-2 apt solver smoke failed: $output"; false; }
  [ "$output" = "tier2-apt-ok" ] || grep -q 'tier2-apt-ok' <<<"$output"
}

@test "atopile CLI and /opt/ghw-venv-sim (scikit-rf): pinned versions, container-scoped, clean ldd, 7-pkg closure, offline smoke" {
  # Container-scoped under /opt (never /data), root-owned, zero group/world-writable paths
  run offline 'for d in /opt/uv-python /opt/uv-tools /opt/ghw-venv-sim; do test -d "$d" || { echo "missing $d"; exit 1; }; test "$(stat -c %u:%g "$d")" = "0:0" || { echo "owner $d"; exit 1; }; find "$d" ! -type l -perm /022 -print; done'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "unexpected permissions under /opt/{uv-python,uv-tools,ghw-venv-sim}: $output"; false; }

  # ato on system PATH via POSIX wrapper (non-interactive + telemetry off by default)
  run offline 'command -v ato && test -x /usr/local/bin/ato && test ! -L /usr/local/bin/ato && printf "%s %s\n" "$ATO_NON_INTERACTIVE" "$ATO_TELEMETRY"'
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$output" = $'/usr/local/bin/ato\n1 0' ]

  # Works offline under stripped env (no ATO_* passed) with closed stdin: no KiCAD prompt and no telemetry.yaml created
  run offline 'd=$(mktemp -d); trap "rm -rf \"$d\"" EXIT; env -i PATH=/usr/local/bin:/usr/bin:/bin HOME="$d/home" PYTHONDONTWRITEBYTECODE=1 ato --version'
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$output" = "ato, version ${ATOPILE_VERSION}" ]

  run offline '
    set -eu
    d=$(mktemp -d); trap "rm -rf \"$d\"" EXIT
    mkdir -p "$d/proj/elec/src" "$d/home"
    cat > "$d/proj/ato.yaml" <<"EOF"
ato-version: ^0.2.0
builds:
  default:
    entry: elec/src/smoke.ato:App
EOF
    cat > "$d/proj/elec/src/smoke.ato" <<"EOF"
component Resistor:
    footprint = "R0402"
    signal a
    signal b
module App:
    r = new Resistor
EOF
    (cd "$d/proj" && env -i PATH=/usr/local/bin:/usr/bin:/bin HOME="$d/home" PYTHONDONTWRITEBYTECODE=1 ato build </dev/null >/dev/null)
    test -s "$d/proj/build/default.net"
    test -s "$d/proj/build/manifest.json"
    test ! -e "$d/home/.atopile/telemetry.yaml"
    env -i PATH=/usr/local/bin:/usr/bin:/bin HOME="$d/home" PYTHONDONTWRITEBYTECODE=1 /opt/uv-tools/atopile/bin/python -c "import atopile.telemetry as t; assert t.load_telemetry_setting() is False"
    test ! -e "$d/home/.atopile/telemetry.yaml"
    echo "ato-headless-ok"
  '
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$output" = "ato-headless-ok" ]

  # /opt/ghw-venv-sim: exact 7-package scikit-rf wheel closure, offline RF S-parameter smoke
  run offline 'env -i PATH=/usr/local/bin:/usr/bin:/bin HOME=/tmp /opt/ghw-venv-sim/bin/python -c "
import importlib.metadata as m, numpy as np, skrf
dists = sorted((d.metadata[\"Name\"].lower(), d.version) for d in m.distributions())
expected = [\"numpy\", \"pandas\", \"python-dateutil\", \"scikit-rf\", \"scipy\", \"typing-extensions\", \"tzdata\"]
names = [n.replace(\"_\", \"-\") for n, _ in dists]
assert names == expected, f\"unexpected closure: {dists}\"
f = skrf.Frequency(1, 10, 10, \"GHz\")
s = np.zeros((10, 2, 2), dtype=complex)
s[:, 0, 1] = s[:, 1, 0] = 1.0
n = skrf.Network(frequency=f, s=s, z0=50)
casc = n ** n
assert np.allclose(np.abs(casc.s[:, 1, 0]), 1.0)
print(skrf.__version__, len(dists))
"'
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$output" = "${SCIKIT_RF_VERSION} 7" ]

  # Zero unresolved shared libraries in /opt/ghw-venv-sim (direct ldd) and /opt/uv-tools/atopile (including auditwheel .libs siblings)
  run offline 'find /opt/ghw-venv-sim -type f -name "*.so*" | while read -r f; do ldd "$f" 2>&1 | grep "not found" | sed "s|^|$f: |"; done; true'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "unresolved /opt/ghw-venv-sim shared libraries: $output"; false; }

  run offline 'find /opt/uv-tools/atopile -type f -name "*.so*" | while read -r f; do LD_LIBRARY_PATH="$(dirname "$f")${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ldd "$f" 2>&1 | grep "not found" | sed "s|^|$f: |"; done; true'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "unresolved /opt/uv-tools/atopile shared libraries: $output"; false; }

  run offline 'd=$(mktemp -d); trap "rm -rf \"$d\"" EXIT; env -i PATH=/usr/local/bin:/usr/bin:/bin HOME="$d" PYTHONDONTWRITEBYTECODE=1 ATO_TELEMETRY=0 /opt/uv-tools/atopile/bin/python -c "import atopile, igraph; print(\"atopile-import-ok\")"'
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$output" = "atopile-import-ok" ]

  # Verify alphaclaw, openclaw, root express 4.x, and tar inside the built image
  run offline 'node -e "
const ac = require(\"/app/node_modules/alphaclaw/package.json\").version;
const oc = require(\"/app/node_modules/openclaw/package.json\").version;
const ex = require(\"/app/node_modules/express/package.json\").version;
const tar = require(\"/app/node_modules/tar/package.json\").version;
if (!/^4\./.test(ex)) throw new Error(\"expected express 4.x, got \" + ex);
console.log(ac, oc, ex, tar);
"'
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -qE '^[0-9]+\.[0-9]+\.[0-9]+ [0-9]+\.[0-9]+\.[0-9]+ 4\.[0-9]+\.[0-9]+ [0-9]+\.[0-9]+\.[0-9]+$' <<<"$output"
}

# --- architecture + shared libraries -------------------------------------------------

@test "architecture is consistent and every baked binary's shared libraries resolve" {
  [[ "$ARCH" =~ ^(amd64|arm64)$ ]]
  run offline 'uname -m'
  case "$ARCH:$output" in
    amd64:x86_64|arm64:aarch64) ;;
    *) echo "arch mismatch: dpkg=$ARCH uname=$output"; false ;;
  esac
  for bin in /usr/local/bin/bun /usr/local/bin/monolith /usr/local/bin/caddy /usr/local/bin/tailscale \
             /usr/local/bin/tailscaled "/usr/lib/postgresql/${PG_MAJOR}/bin/psql" \
             "/usr/lib/postgresql/${PG_MAJOR}/bin/pg_dump" "/usr/lib/postgresql/${PG_MAJOR}/bin/pg_restore" \
             /usr/bin/git-lfs /usr/bin/jq /usr/bin/ffmpeg /usr/bin/ffprobe /usr/bin/zstd /usr/bin/unzip \
             /usr/bin/zip /usr/bin/xz /usr/bin/sqlite3 /usr/bin/rg /usr/bin/convert /usr/local/bin/ngrok /usr/local/bin/gh \
             /usr/bin/Xvfb /usr/bin/xauth /usr/bin/xdpyinfo /usr/bin/xkbcomp /usr/bin/mkfontscale \
             /usr/bin/pdftoppm /usr/bin/tesseract /usr/bin/pkg-config /usr/bin/cmake /usr/bin/clang /usr/bin/kicad-cli \
             /usr/bin/ngspice /usr/bin/gmsh /usr/bin/ccx /usr/bin/atlc /usr/bin/verilator /usr/bin/yosys /usr/bin/rsvg-convert; do
    run offline "test -x $bin"
    [ "$status" -eq 0 ] || { echo "$bin is missing or not executable"; false; }
    run offline "ldd $bin 2>&1; true"
    out="$output"
    if grep -q 'not a dynamic executable' <<<"$out"; then
      continue   # static Go binary — nothing to resolve
    fi
    run grep 'not found' <<<"$out"
    [ "$status" -ne 0 ] || { echo "$bin has unresolved libraries: $out"; false; }
  done
}

@test "PATH and shims: the app bin dir still wins and the belt-and-suspenders shims are intact" {
  run offline 'command -v openclaw'
  [ "$output" = "/app/node_modules/.bin/openclaw" ]
  run offline 'readlink /usr/local/bin/openclaw'
  [ "$output" = "/app/node_modules/.bin/openclaw" ]
  run offline 'readlink /usr/local/bin/alphaclaw'
  [ "$output" = "/app/node_modules/.bin/alphaclaw" ]
  run offline 'test -x /usr/bin/openclaw && test -x /usr/bin/alphaclaw && test -x /usr/bin/claude && test -x /usr/bin/rustc && test -x /usr/bin/cargo && test -x /usr/local/bin/cad-python && test ! -L /usr/local/bin/cad-python && test -x /usr/bin/cad-python && test ! -L /usr/bin/cad-python'
  [ "$status" -eq 0 ]
  run offline 'command -v cad-python'
  [ "$output" = "/usr/local/bin/cad-python" ]
  run offline 'echo "$PATH"'
  [ "$output" = "/app/node_modules/.bin:/usr/local/sbin:/usr/local/bin:/usr/local/cargo/bin:/usr/sbin:/usr/bin:/sbin:/bin" ]
}

# --- the checksum gate really fails the build --------------------------------------

@test "checksum gate: a corrupted pin in baked-tools.env fails docker build --target tools" {
  ctx="$BATS_TEST_TMPDIR/gate-ctx"
  mkdir -p "$ctx"
  cp "$REPO/Dockerfile" "$REPO/.dockerignore" "$ctx/"
  # Flip the last hex digit of BOTH arch checksums so the gate trips on any
  # build host. No `sed -i`: GNU takes an optional suffix but BSD/macOS sed
  # consumes the next arg (-E) as the suffix and falls back to BRE, silently
  # corrupting nothing — write the mutated copy to the context instead.
  sed -E \
    -e 's/^(CADDY_SHA512_(AMD64|ARM64)=[0-9a-f]{127})0$/\1__Z__/' \
    -e 's/^(CADDY_SHA512_(AMD64|ARM64)=[0-9a-f]{127})[1-9a-f]$/\10/' \
    -e 's/__Z__$/1/' "$REPO/baked-tools.env" >"$ctx/baked-tools.env"
  run cmp -s "$REPO/baked-tools.env" "$ctx/baked-tools.env"
  [ "$status" -ne 0 ]
  run docker build --progress=plain --target tools -t "$GATE_TAG" "$ctx"
  [ "$status" -ne 0 ]
  # The specific verifier line, not just "sha512sum" (which BuildKit echoes
  # from the RUN text on ANY failure of that step).
  grep -qF 'caddy.tgz: FAILED' <<<"$output"
  run grep -q 'curl: (' <<<"$output"                 # …and not a download error in disguise
  [ "$status" -ne 0 ]
}

@test "checksum gate: a corrupted BLENDER_SHA256_AMD64 fails docker build --target blender" {
  [ "$ARCH" = "amd64" ] || skip "Blender portable tarball is amd64-only"
  ctx="$BATS_TEST_TMPDIR/blender-gate-ctx"
  mkdir -p "$ctx"
  cp "$REPO/Dockerfile" "$REPO/.dockerignore" "$ctx/"
  sed -E \
    -e 's/^(BLENDER_SHA256_AMD64=[0-9a-f]{63})0$/\1__Z__/' \
    -e 's/^(BLENDER_SHA256_AMD64=[0-9a-f]{63})[1-9a-f]$/\10/' \
    -e 's/__Z__$/1/' "$REPO/baked-tools.env" >"$ctx/baked-tools.env"
  run cmp -s "$REPO/baked-tools.env" "$ctx/baked-tools.env"
  [ "$status" -ne 0 ]
  run docker build --progress=plain --target blender -t "$GATE_TAG" "$ctx"
  [ "$status" -ne 0 ]
  grep -qF 'blender.tar.xz: FAILED' <<<"$output"
  run grep -q 'curl: (' <<<"$output"
  [ "$status" -ne 0 ]
}

# --- credential-free boot: installing enabled nothing -----------------------------

@test "credential-free boot: /health 200, setup UI settles to 200, no Tailscale/Caddy env" {
  run curl -fsS "http://127.0.0.1:${PORT_BOOT}/health"
  [ "$status" -eq 0 ]
  CODE=000
  for _ in $(seq 1 30); do
    CODE=$(curl -sSL -o /dev/null -w "%{http_code}" "http://127.0.0.1:${PORT_BOOT}/" || echo 000)
    [ "$CODE" = "200" ] && break
    sleep 2
  done
  [ "$CODE" = "200" ]
  run docker exec "$C_BOOT" printenv
  [ "$status" -eq 0 ]
  ENV_OUT="$output"
  run grep -E '^(TS_AUTHKEY|TAILSCALE_AUTHKEY|TS_[A-Z_]+|CADDY_[A-Z_]*)=' <<<"$ENV_OUT"
  [ "$status" -ne 0 ]
}

@test "no tool daemon runs and no tool port listens after boot" {
  run docker exec "$C_BOOT" pgrep -x tini        # positive control: pgrep sees PID 1
  [ "$status" -eq 0 ]
  for p in tailscaled caddy monolith ngrok Xvfb; do
    run docker exec "$C_BOOT" pgrep -x "$p"
    [ "$status" -ne 0 ]
  done
  # Listening sockets (state 0A) from both stacks, hex ports decoded here.
  run docker exec "$C_BOOT" awk '$4=="0A"{split($2,a,":"); print a[2]}' /proc/net/tcp /proc/net/tcp6
  [ "$status" -eq 0 ]
  ports=""
  for h in $output; do ports="$ports $((16#$h))"; done
  echo "listening ports:$ports" >&2
  grep -qw 3000 <<<"$ports"                       # positive control: the parse works
  for p in 80 443 2019 41641 5432; do              # tool ports must be silent
    run grep -qw "$p" <<<"$ports"
    [ "$status" -ne 0 ]
  done
}

@test "no duplicate services: exactly one supervisor and at most one alphaclaw" {
  run docker exec "$C_BOOT" pgrep -fc '^/bin/bash /start.sh$'
  [ "$output" = "1" ]
  count=$(docker exec "$C_BOOT" pgrep -fc 'alphaclaw start' || true)
  [ "${count:-0}" -le 1 ]
}

@test "cron: alphaclaw's own cron is untouched and references none of the baked tools" {
  # alphaclaw installs /etc/cron.d/openclaw-hourly-sync itself and starts cron —
  # expected. What must not exist is any schedule for the tools we baked.
  run docker exec "$C_BOOT" sh -c 'cat /etc/crontab /etc/cron.d/* 2>/dev/null; crontab -l 2>/dev/null; true'
  [ "$status" -eq 0 ]
  CRON="$output"
  run grep -Ew 'caddy|tailscale|tailscaled|monolith|bun|bunx|psql|pg_dump|pg_restore|ngrok|Xvfb|xvfb-run|rustc|cargo|rustup|cad-python|kicad-cli|blender|ngspice|gmsh|ccx|atlc|verilator|yosys|rsvg-convert|ato' <<<"$CRON"
  [ "$status" -ne 0 ]
}

# --- reused /data ------------------------------------------------------------------

@test "reused /data: existing files survive, /data/tmp is forced to 1777, the boot log is appended" {
  run docker exec "$C_REUSE" cat /data/keep.txt
  [ "$output" = "keep" ]
  run docker exec "$C_REUSE" stat -c '%a' /data/tmp
  [ "$output" = "1777" ]
  run docker exec "$C_REUSE" grep -c '=== boot' /data/start.log
  [ "$output" -ge 2 ]
  run docker exec "$C_REUSE" grep -c '(seeded)' /data/start.log
  [ "$output" = "1" ]
}

@test "reused /data: a restart appends another boot and keeps the state" {
  before=$(docker exec "$C_REUSE" grep -c '=== boot' /data/start.log)
  docker restart "$C_REUSE" >/dev/null
  wait_health "$PORT_REUSE" 60
  run docker exec "$C_REUSE" grep -c '=== boot' /data/start.log
  [ "$output" -gt "$before" ]
  run docker exec "$C_REUSE" cat /data/keep.txt
  [ "$output" = "keep" ]
  run docker exec "$C_REUSE" stat -c '%a' /data/tmp
  [ "$output" = "1777" ]
}

# Keep this LAST: it stops the boot container.
@test "TERM stops the tools-bearing container promptly (tini -g reaches every process)" {
  START=$(date +%s)
  docker stop -t 15 "$C_BOOT"
  DUR=$(( $(date +%s) - START ))
  [ "$DUR" -lt 14 ]
  EC=$(docker inspect -f '{{.State.ExitCode}}' "$C_BOOT")
  [ "$EC" != "137" ]
}
