# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [2.0.0.92] - 2026-12-26

Weekly update of the tools baked into the image. OpenClaw's database change described under 2.0.0.91 still applies when you upgrade from 2.0.0.90 or older.

### Changed
- Claude Code 2.1.357 -> 2.1.358.
- Caddy 2.11.4 -> 2.11.9. It has security fixes and stricter config checks, so run `caddy validate` on your own Caddyfile first. Two sites that share a hostname but set a different `client_auth` are now an error, and FastCGI `env` values win over request headers.
- Tailscale 1.106.5 -> 1.106.6, Bun 1.4.4 -> 1.5.0, GitHub CLI 2.105.0 -> 2.108.0, ngrok 3.39.13 -> 3.39.17.
- Blender LTS 5.2.5 -> 5.2.6, monolith 2.10.1 -> 2.12.0, and `uv` (build only) 0.13.4 -> 0.14.0.
- CAD Python: trimesh 5.2.2 -> 5.2.6, plus the current patch and minor versions of the libraries it and CadQuery need. `sim-requirements.txt` was already current.
- Stays on AlphaClaw v0.10.449 (`e36fa892`), OpenClaw `2026.12.21`, Node 24.24.0, Rust 1.100.1, PostgreSQL client 17, atopile 0.2.69 and Circleback CLI 0.3.6. `package.json`, `package-lock.json`, `render.yaml` and `start.sh` are unchanged.

## [2.0.0.91] - 2026-12-25

**Back up `/data` before you deploy this.** OpenClaw's first start changes its databases, and the older version can't open them afterwards. Going back needs a backup from before the deploy and loses what was written since. In the Setup UI, press **Back up now** first. How to go back: [AlphaClaw's operations guide](https://github.com/garrytan/alphaclaw/blob/v0.10.449/docs/operations.md#openclaw-version).

### Changed
- AlphaClaw is pinned to v0.10.449 (`e36fa892`), from v0.10.447. It moves OpenClaw from `2026.12.4` to `2026.12.21`.
- Long chats with Claude on an Anthropic API key no longer save their whole history again every time old tool results are cleared. A chat can compact sooner than before.
- After a crash or running out of memory, send your last message again. OpenClaw no longer continues the reply it was working on when it was killed; the chat says so. Normal restarts still continue the reply.
- OpenClaw removed Dreaming, its nightly job that moved short-term notes into `MEMORY.md`. The first start deletes that job's working files and records. `MEMORY.md`, daily notes and chats stay.
- If you set `ALPHACLAW_OPENCLAW_PACKAGES`, build your packages for OpenClaw `2026.12.21` before you deploy.
- Updates `package-lock.json` to match. `Dockerfile`, `baked-tools.env`, `render.yaml`, `start.sh` and the baked Tailscale `1.106.5` are unchanged.

## [2.0.0.90] - 2026-12-24

### Added
- Bakes `djvulibre-bin` 3.5.28 (`ddjvu`, `djvused`, `djvutxt`) from Debian bookworm apt, so turning DjVu books into PDFs keeps working after a redeploy. It adds 5.1 MB to the unpacked image, in its own small layer below the large ones, so they are reused from cache. An offline Docker E2E test makes a DjVu file, converts it to PDF and opens the result.

### Changed
- Stays on AlphaClaw v0.10.447 (`833c894a`), OpenClaw `2026.12.4` and the baked Tailscale `1.106.5`. `package.json`, `package-lock.json`, `baked-tools.env`, `render.yaml` and `start.sh` are unchanged.

## [2.0.0.89] - 2026-12-24

### Changed
- AlphaClaw is pinned to v0.10.447 (`833c894a`), from v0.10.434. Incident reviews no longer fill the disk with database copies, credentials are masked in more places in relay replies and saved chats, and the owner's own notes stay out of other agents' relay conversations.
- `engines.node` moves to `>=24.24.0`, the floor this AlphaClaw version needs. The image already ships Node 24.24.0.
- Stays on OpenClaw `2026.12.4` and the baked Tailscale `1.106.5`.
- Updates `package-lock.json` to match. `Dockerfile`, `baked-tools.env`, `render.yaml` and `start.sh` are unchanged.

## [2.0.0.88] - 2026-12-23

### Changed
- Every `node` stage builds on `node:24.24.0-bookworm-slim`, pinned by digest, instead of the floating `node:24-bookworm-slim`. Node 24.24.0 carries the December 2026 Node.js security fixes, and a cached base layer can no longer leave a deploy on an older patch. From now on a Node patch arrives only when this pin moves.
- Stays on AlphaClaw v0.10.434 (`dd28f626`), OpenClaw `2026.12.4` and the baked Tailscale `1.106.5`. `package.json`, `package-lock.json`, `baked-tools.env`, `render.yaml` and `start.sh` are unchanged.

## [2.0.0.87] - 2026-12-23

### Changed
- AlphaClaw is pinned to v0.10.434 (`dd28f626`), from v0.10.433. Push checks use AlphaClaw's own credential helpers, and a required plugin has to come from where it was installed.
- Stays on OpenClaw `2026.12.4` and the baked Tailscale `1.106.5`.
- Updates `package-lock.json` to match. `Dockerfile`, `baked-tools.env`, `render.yaml` and `start.sh` are unchanged.

## [2.0.0.86] - 2026-12-23

### Changed
- AlphaClaw is pinned to v0.10.433 (`084dbb0c`), from v0.10.431. The relay's tailnet route reads who is connecting from `tailscaled` itself. A slow Codex check at boot no longer keeps OpenClaw down, and it runs only for a new migration.
- Stays on OpenClaw `2026.12.4` and the baked Tailscale `1.106.5`, which this AlphaClaw version needs at 1.106.2 or newer.
- Updates `package-lock.json` to match. `Dockerfile`, `baked-tools.env`, `render.yaml` and `start.sh` are unchanged.

## [2.0.0.85] - 2026-12-22

### Changed
- Bumped the baked `@anthropic-ai/claude-code` pin from 2.1.281 to 2.1.357 (npm `latest` as of 2026-12-23 UTC). Rebuilds the pinned claude-code layer and the npm layers below it; no other image change.

## [2.0.0.84] - 2026-12-22

A shutdown now tells OpenClaw to stop first, so turns that were running can be picked up again after the restart. Taking someone's Telegram access away is kept even when the gateway is offline, and opening the Setup UI no longer freezes AlphaClaw on a large box.

### Changed
- AlphaClaw is pinned to v0.10.431 (`dfbc98a1`), a commit on its `main` branch again. The previous pin, v0.10.421, was v0.10.417 plus the freeze fix from `#584`, so this brings in everything from v0.10.418 on:
  - Restarts: OpenClaw gets the stop signal before anything else, AlphaClaw does less before OpenClaw may start, and the lost-turn notice waits for OpenClaw's own resume pass (v0.10.431, `#591`). A turn that would have ended within the old 7 to 10 second drain is now cut short and resumed by the next gateway instead.
  - Setup UI: the workspace size, usage summary and file tree no longer block `/health`, and one log line names what was running after any freeze over a second (v0.10.431, `#591`).
  - OpenClaw `2026.12.4`: startup checks, the model-not-found notice, topic names, unknown model prices and cron targets are read the way this version writes them (v0.10.431, `#591`).
  - Telegram groups: removals are kept while the gateway is offline and a block stays until OpenClaw runs the new rule (v0.10.429, `#585`); one approval covers a group and its people (v0.10.424, `#579`); group names and search (v0.10.420, `#578`); activation under load (v0.10.419, `#577`).
  - Browser sign-in for shared MCP servers returns to a page that is safe to refresh (v0.10.423, `#581`), Claude Opus 5.6 has a price and a catalog entry (v0.10.425, `#582`), and long environment variable names are shown in full (v0.10.418, `#576`).
- v0.10.428 also adds a one-time step for read-only health permissions (`#589`). `start.sh` does not call it, so it does nothing here.
- Stays on OpenClaw `2026.12.4`, `node:24-bookworm-slim`, and the baked Tailscale `1.106.5` + `/etc/tailscale/syspolicy.json` (`InstallUpdates: never`).
- Updates `package-lock.json` to match (`openclaw@2026.12.4`, root `express@4.22.3`, `tar@8.0.5`, zero `overrides`). `Dockerfile`, `baked-tools.env`, `render.yaml`, `start.sh` and all Tier-2 solvers are unchanged.

## [2.0.0.83] - 2026-12-22

AlphaClaw no longer freezes while it saves a long Agent Relay conversation to the brain. On v0.10.417 one archive pass could hold the server long enough for Render's `/health` check to fail and restart the box.

### Changed
- AlphaClaw is pinned to v0.10.421 (`34755c97`), an urgent build of v0.10.417 (`07df961d`) with only the freeze fix from `#584` added. It does **not** contain AlphaClaw v0.10.418, v0.10.419 or v0.10.420, or anything newer. Those come with a later release.
- Saves long relay conversations in short slices so `/health` keeps answering. Shutting down in the middle of a save no longer leaves a cut-off page in the brain, and saved pages keep passwords hidden in two more cases (`#584`).
- Stays on OpenClaw `2026.12.4`, `node:24-bookworm-slim`, and the baked Tailscale `1.106.5` + `/etc/tailscale/syspolicy.json` (`InstallUpdates: never`). No database is migrated, the relay's `archive.db` included.
- Updates `package-lock.json` to match (`openclaw@2026.12.4`, root `express@4.22.3`, `tar@8.0.5`, zero `overrides`). `Dockerfile`, `baked-tools.env`, `render.yaml`, `start.sh` and all Tier-2 solvers are unchanged.

## [2.0.0.82] - 2026-12-17

### Changed
- AlphaClaw is pinned to v0.10.417 (`07df961d`), staying on OpenClaw `2026.12.4`, `node:24-bookworm-slim`, and `v2.0.0.78`/`v2.0.0.80`'s baked Tailscale `1.106.5` + `/etc/tailscale/syspolicy.json` (`InstallUpdates: never`), with no SQLite schema migration from `v2.0.0.81`. The previous pin was v0.10.410 (`f5bbc44e`).
- Brings in AlphaClaw v0.10.411 through v0.10.417:
  - Adds the Agent Relay v2 peer-mailbox core client library, standalone CLI (`scripts/peer-mailbox-client.mjs`), and persistent runtime (`createPeerMailboxRuntime`) with Ed25519 signing, optional `e2ee_v1`, Standard Webhooks verification, mode-`0600` SQLite state storage, and SSE/safety-poll drain handling (v0.10.411–v0.10.412, `#568`–`#569`).
  - Compares `.env`-loaded gateway keys against `<state dir>/.env` in stale-process scans so freshly restarted gateway workers are not flagged as missing keys loaded through `.env` (v0.10.413, `#570`).
  - Raises the Doctor startup trace step limit (`kMaxTraceSteps` from `200` to `400`) and updates live auth-store and session-lifecycle probes for upcoming OpenClaw `2026.12.12+` compatibility while keeping `openclaw@2026.12.4` pinned (v0.10.414, `#571`).
  - Scopes AlphaClaw's CI `zsh` apt install to official Ubuntu apt sources so third-party runner repository outages cannot break CI (v0.10.415, `#572`).
  - Suppresses Telegram subagent-spawn acknowledgments for non-announcing collector fan-outs and for 60 seconds after a foreground Telegram reply in the same chat or forum topic without registering `message_sending`, preserving live draft streaming while leaving `ALPHACLAW_SUBAGENT_ACK` unset by default (v0.10.416, `#573`).
  - Enables HTTPS browser MCP OAuth sign-in and callbacks through AlphaClaw's gateway proxy by preserving canonical HTTPS `Origin`/`Host` on authenticated Control UI HTTP/WS upgrades, routing `GET /oauth/provider/callback` and `GET /oauth/mcp/callback` to the gateway while keeping other `/oauth/:id` routes local, and hardening proxy origin and trusted-proxy peer boundary checks (v0.10.417, `#575`).
- Updates `package-lock.json` to match AlphaClaw v0.10.417 (`openclaw@2026.12.4`, root `express@4.22.3`, `tar@8.0.5`, zero `overrides`), preserving `Dockerfile`, `baked-tools.env`, `render.yaml`, `start.sh`, and all Tier-2 solvers unchanged.

## [2.0.0.81] - 2026-12-15

### Fixed
- **Isolate CI package installs to official Ubuntu sources:** Scope both `apt-get update` and `apt-get install --no-install-recommends` steps in `.github/workflows/test.yml` (`unit-contract` and `e2e`) to official Ubuntu apt sources (`/etc/apt/sources.list.d/ubuntu.sources` or an active `/etc/apt/sources.list` with `-o Dir::Etc::sourceparts=-` and `-o APT::Get::List-Cleanup=0`) so third-party runner repository outages cannot break CI.
- **Lock in CI apt-source isolation with a contract test:** Verify both workflow steps stay scoped to official Ubuntu sources and continue installing `shellcheck`, `bats`, and `tmux`, keeping `Dockerfile`, `package.json`, `package-lock.json`, `render.yaml`, `start.sh`, and baked-tool pins unchanged.

## [2.0.0.80] - 2026-12-14

### Changed
- AlphaClaw is pinned to v0.10.410 (`f5bbc44e`), staying on OpenClaw `2026.12.4`, `node:24-bookworm-slim`, and `v2.0.0.78`/`v2.0.0.79`'s baked Tailscale `1.106.5` + `/etc/tailscale/syspolicy.json` (`InstallUpdates: never`), with no SQLite schema migration from `v2.0.0.79`. The previous pin was v0.10.406 (`252fa099`).
- Brings in AlphaClaw v0.10.407 through v0.10.410:
  - Threads operation abort signals and deadlines through Doctor fix lock-recovery and OpenClaw CLI helpers so cancelled Doctor runs or server shutdowns skip `recover-lock --confirm` and reap active lock-recovery process groups cleanly (v0.10.407, `#563`, `GST-6815`).
  - Rate-limits and coalesces identical repeated `mcp_server_failed` watchdog DB inserts per MCP server over a bounded 5-minute window (persisting across flaps) while preserving first failures, changed error reasons, alerts, and live `/api/box/mcp` counters (v0.10.408, `#564`).
  - Forwards the managed child's cold-boot spawn timestamp (`launchedAt`) with identity fencing across `watchdog_repair` recovery so configuration edits saved during recovery boot keep their pending restart reminder (v0.10.409, `#565`).
  - Attributes OpenClaw `2026.12.4` scheduled topic automation steps (`cron_execution`, `cron`, `cron_failure_repair`) in `lib/server/gateway-activity.js` with non-empty execution `runId` tracking and bounded prefix expansion so recurring topic automations stop starving deferred idle gateway restarts while genuine human turns and active runs continue to fail closed (v0.10.410, `#566`, `GST-6851`).
- Updates `package-lock.json` to match AlphaClaw v0.10.410 (`openclaw@2026.12.4`, root `express@4.22.3`, `tar@8.0.5`, zero `overrides`), preserving `Dockerfile`, `baked-tools.env`, `render.yaml`, `start.sh`, and all Tier-2 solvers unchanged.

## [2.0.0.79] - 2026-12-13

### Changed
- AlphaClaw is pinned to v0.10.406 (`252fa099`), staying on OpenClaw `2026.12.4`, `node:24-bookworm-slim`, and `2.0.0.78`'s baked Tailscale `1.106.5` + `/etc/tailscale/syspolicy.json` (`InstallUpdates: never`), with no SQLite schema migration from `2.0.0.78`. The previous pin was v0.10.396 (`292e2353`).
- Brings in AlphaClaw v0.10.397 through v0.10.406:
  - Serializes overlapping first-run onboarding and import-apply submissions with an in-process admission lock, returning `409 onboarding_in_progress` instead of running setup twice or overwriting model selection (v0.10.397).
  - Prevents background cron updates and cross-session deliveries mirrored into a human Telegram topic from stalling deferred idle gateway restarts past the quiet window while keeping active human turns and ambiguous transcripts blocking (v0.10.398).
  - Fixes stale `api-cache` reads and overlapping probe races in `useSavedSetting` and `markCacheStale` so saved toggles and Home channel account lists refresh reliably after mutations (v0.10.399).
  - Cancels pending Chat sends stopped during cold session-policy lookup before dispatch and scopes late orphan cleanup `chat.abort` calls to the stopped `runId` so active follow-up messages are never aborted (v0.10.400).
  - Serializes background Claude Code rescue death-screen cleanup under the lifecycle lock and re-verifies session identity and live pane PID before `tmux.killSession` so stale cleanup cannot kill a replacement rescue session (v0.10.401).
  - Makes partial webhook deletion retryable when transform-directory removal hits a temporary lock (completing OAuth, ingress, log cleanup, and git sync with a scoped `cleanupToken`) and returns `503 config_unreadable` on webhook writes when `openclaw.json` cannot be parsed (v0.10.402).
  - Compacts AlphaClaw's managed bootstrap rules (`hooks/bootstrap/AGENTS.md`) by roughly 1,350–1,405 characters across default and full-featured installs without weakening any safety, git, relay, cron, webhook, or admin rule, backed by tightened size regression caps (v0.10.403).
  - Fences onboarded startup gateway launches against lifecycle lease expiry and server shutdown across port probes, pre-launch sweeps, and detached spawn boundaries so a superseded or shutting-down boot never launches a competing gateway (v0.10.404).
  - Snapshots per-reason restart revisions and preserves pending cross-process CLI restart flags across restart completion and recovery so same-code setting edits or CLI flags arriving mid-restart are never dropped (v0.10.405).
  - Eliminates ephemeral port collisions and silent startup timeouts in the gateway-reap end-to-end test by probing free ports below Linux's ephemeral range and surfacing child exit diagnostics (v0.10.406).
- Updates `package-lock.json` to match AlphaClaw v0.10.406 (`openclaw@2026.12.4`, root `express@4.22.3`, `tar@8.0.5`, zero `overrides`), preserving `Dockerfile`, `baked-tools.env`, `render.yaml`, `start.sh`, and all Tier-2 solvers unchanged.

## [2.0.0.78] - 2026-12-13

### Changed
- Updates baked Tailscale (`tailscale` and `tailscaled`) from `1.106.4` to `1.106.5`, with `amd64` and `arm64` SHA-256 checksums verified against the official `pkgs.tailscale.com/stable/` `.sha256` sidecars in `baked-tools.env`. Upstream `1.106.5` fixes a connector routing bug that could bypass Tailnet Lock signing checks and reports `"LastProtocol": "wg-v1-ts-pqh-v1"` in `tailscale status --json` after post-quantum ML-KEM-768 sessions end.
- Preserves `/etc/tailscale/syspolicy.json` (`{"InstallUpdates": "never"}`, mode `0644`) so `tailscaled` never self-updates inside the container image.
- Keeps AlphaClaw pinned at v0.10.396 (`292e2353`) on OpenClaw `2026.12.4`, root `express@4.22.3`, `tar@8.0.5`, zero `overrides`, all Tier-2 solvers, and `node:24-bookworm-slim`, with `render.yaml` and `start.sh` unchanged and no data migration.

## [2.0.0.77] - 2026-12-13

### Changed
- AlphaClaw is pinned to v0.10.396 (`292e2353`), staying on OpenClaw `2026.12.4` and `node:24-bookworm-slim` with no SQLite schema migration from `2.0.0.76`. The previous pin was v0.10.390 (`0b24cdbc`).
- Brings in AlphaClaw v0.10.391 through v0.10.396:
  - Retires the legacy `/tmp/openclaw/session-archive-read-cache` symlink on OpenClaw `2026.11.10+`, safely cleans up legacy cache files, and clears OpenClaw Doctor's symlink-refusal warning while preserving older-pin rollback behavior (v0.10.391).
  - Adds `openai/gpt-6.3-astra` usage pricing, Setup UI model catalog labels, and Codex OAuth allowlist support (v0.10.392).
  - Scopes failed channel-creation rollbacks to only the `.env` keys, account entries, plugin entries, and bindings written by that failed attempt, and serializes concurrent channel, Envars, and Telegram group writes without deadlock (v0.10.393).
  - Fails closed (`503 config_unreadable`) when onboarding cannot read an existing `.env` file instead of overwriting existing settings (v0.10.394).
  - Stops quiet-mode memory growth-trend and orphan recovery DM spam and deduplicates transient startup MCP server failure alerts while keeping all critical alerts and actionable `HTTP 401`/`403` auth/permission errors immediate (v0.10.395).
  - Defaults gateway restarts to idle-queued deferral (10-minute quiet window across active lanes after zero active work), coalesces duplicate restart requests with idempotent receipts and a spawn-verified cooldown, adds honest 4-part caller/executor attribution, and adds Setup UI queue and explicit override controls (v0.10.396).
- Updates `package-lock.json` to match AlphaClaw v0.10.396 (`openclaw@2026.12.4`, root `express@4.22.3`, `tar@8.0.5`, zero `overrides`).

## [2.0.0.76] - 2026-12-10

### Added
- Bakes Tier-2 offline hardware and physics solvers from Debian bookworm apt (`--no-install-recommends`, alongside existing `poppler-utils`): `ngspice` (`39.3+ds-1`), `gmsh` (`4.8.4+ds2-3`), `calculix-ccx` (`ccx` `2.20-1`), `atlc` (`4.6.1-5`), `verilator` (`5.006-3`), `yosys` (`0.23-6`), and `librsvg2-bin` (`rsvg-convert` `2.54.7+dfsg-1~deb12u2`) for headless SPICE simulation, 3D tetrahedral meshing/FEA, 2D transmission-line EM solving, RTL lint/synthesis, and SVG rasterization without pulling `systemd`.
- Bakes `atopile` `0.2.69` (Python 3.12 via build-only digest-pinned `uv` `0.13.4`) in container-scoped `/opt/uv-tools` + `/opt/uv-python` with a POSIX wrapper at `/usr/local/bin/ato` defaulting `ATO_NON_INTERACTIVE=1` and `ATO_TELEMETRY=0` (`a+rX,go-w`, never under `/data` or `/root`) and `atopile/telemetry.py` patched so telemetry stays off by default without writing `~/.atopile/telemetry.yaml`.
- Bakes isolated RF/microwave simulation Python 3.12 venv at `/opt/ghw-venv-sim` containing the SHA-256 hash-locked, wheel-only 7-package `scikit-rf` `2.3.0` closure (`sim-requirements.txt`: `numpy==2.5.5`, `pandas==3.1.2`, `python-dateutil==4.0.0`, `scikit-rf==2.3.0`, `scipy==1.18.1`, `typing-extensions==4.16.0`, `tzdata==2026.6`, verified identical across `x86_64` and `aarch64`), copied above `COPY package.json ./` so future AlphaClaw pin bumps reuse the layers from cache.
- Extends build smokes, contract tests (`98/98`), and offline Docker E2E tests (`68/68`) covering every Tier-2 solver, headless `ato build` + telemetry-off checks, and `/opt/ghw-venv-sim` S-parameter network evaluation (`+247.61 MB` / `+236.14 MiB` CI compressed OCI delta on `amd64`, `2.549 GB -> 2.797 GB`; `+1,053.35 MB` unpacked rootfs delta, `10.317 GB -> 11.370 GB`).

### Changed
- AlphaClaw is pinned to v0.10.390 (`0b24cdbc`), staying on OpenClaw `2026.12.4` and `node:24-bookworm-slim` with no SQLite schema migration from `2.0.0.75`. The previous pin was v0.10.389 (`d16d3295`).
- Brings in AlphaClaw v0.10.390: defers `while_running` required-plugin guard checks during slow (>120 s) multi-plugin cold boots until the gateway logs `http server listening`, `/readyz` turns ready, or the startup grace ceiling expires, preventing false holds while keeping webhooks fail-closed (503) throughout.
- Updates `package-lock.json` to match AlphaClaw v0.10.390 (`openclaw@2026.12.4`, root `express@4.22.3`, `tar@8.0.5`, zero `overrides`).

## [2.0.0.75] - 2026-12-09

### Changed
- AlphaClaw is pinned to v0.10.389 (d16d3295), staying on OpenClaw 2026.12.4 and `node:24-bookworm-slim` with no SQLite schema migration from 2.0.0.74. The previous pin was v0.10.383 (21aaf4bd).
- Brings in AlphaClaw v0.10.384 through v0.10.389:
  - Rewrites the root `README.md` into a concise quickstart and moves full operator handbooks into linked pages under `docs/` (v0.10.384).
  - Upgrades root `tar` from `7.5.22` to `8.0.5` (CVE-2026-140252) with streamed 64 KiB SHA-256 verification and a streaming `tar@8` child worker keeping peak memory low on full OpenClaw archives (v0.10.385).
  - Adds the read-only `GET /api/gateway/activity` active-run summary endpoint so operators and pre-restart checks can see live active turns without exposing chat content or identifiers (v0.10.386).
  - Adds the reusable `scripts/dev/rehearse-openclaw-pin.mjs` preflight rehearsal script for deterministic OpenClaw pin-upgrade and rollback checks (v0.10.387).
  - Fixes WhatsApp "Generate QR" in the Setup UI to render a real scannable QR code via direct OpenClaw gateway `web.login.start` / `web.login.wait` RPC calls with restart auto-wait and explicit one-time re-link confirmation (v0.10.388).
  - Replaces the generic Add channel spinner with a live 5-step server-driven progress dialog and stops a managed gateway 8 s (instead of 180 s) after it closes its listener and logs a full process restart (v0.10.389).
- Updates `package-lock.json` to match the pinned AlphaClaw v0.10.389 dependency tree (`openclaw@2026.12.4`, root `express@4.22.3`, `tar@8.0.5`, no `overrides`).

## [2.0.0.74] - 2026-12-09

### Changed
- AlphaClaw is pinned to v0.10.383 (21aaf4bd), staying on OpenClaw 2026.12.4 and `node:24-bookworm-slim` with no SQLite schema migration from 2.0.0.73. The previous pin was v0.10.380 (41191b9e).
- Brings in AlphaClaw v0.10.381 through v0.10.383:
  - Adds the host-local read-only `alphaclaw transcript-delta` CLI command for incremental redacted OpenClaw transcript and trajectory archiving over `node:sqlite`, plus trace-state and echo-key guards in `relay-guard`, `/api/browse`, `git-sync`, and gateway env policy (v0.10.381).
  - Preserves a verified `openclaw.json.pre-<version>` snapshot before bin-phase pinned `@openclaw/codex` package commands run and holds config-mutating startup steps if snapshot verification fails (v0.10.382).
  - Hardens `ghome/` key and SQLite boundaries in `/api/browse` and `relay-guard`, switches webhook request history to metadata-only logging (scrubbing legacy bodies on boot), unconditionally scrubs systemd hints and `OPENCLAW_SERVICE_MANAGED_ENV_KEYS`, fails closed on blocked plugin hooks and degraded required plugins, and enforces `0600` permissions on `relaycast.db` and `usage.db` (v0.10.383).
- Updates `package-lock.json` to match the pinned AlphaClaw v0.10.383 dependency tree (`openclaw@2026.12.4`, root `express@4.22.3`, no `overrides`).

## [2.0.0.73] - 2026-12-08

### Added
- Bakes KiCad 9 CLI (`kicad-cli` from Debian `bookworm-backports` via `dbus-x11` + `kicad/bookworm-backports --no-install-recommends`, pinned by `KICAD_MAJOR=9` in `baked-tools.env`) so headless schematic ERC, BOM, PCB DRC, Gerber, 3D STEP, and GLB exports survive container redeploys without upgrading base packages, pulling `systemd`, or adding heavy footprint/3D/doc bundles (leaving `ngspice`, `klayout`, and `gdstk` absent).
- Bakes official Blender `5.2.5 LTS` (`linux-x64` release tarball, SHA-256 verified in a parallel `blender` build stage and container-scoped at `/opt/blender` via `/usr/local/bin/blender`, with precompiled GPU-only Cycles kernel blobs pruned while keeping CPU Cycles and OpenImageDenoise intact; non-`amd64` builds skip cleanly) so headless Cycles CPU 3D renders survive redeploys.
- Explicitly installs and build-verifies `libegl1` alongside the GL/X11/GLib shared libraries (`dbus-x11`, `libgl1`, `libglu1-mesa`, `libglib2.0-0`, `libx11-6`, `libxi6`, `libxxf86vm1`, `libxfixes3`, `libxrender1`, `libxkbcommon0`, `libsm6`, `libice6`, `libxext6`) so Blender and `/data`-hosted `atopile` environments keep resolving shared libraries across container rebuilds.
- Adds contract and offline Docker E2E tests covering `kicad-cli` ERC/DRC/BOM/Gerber/STEP/GLB exports, Blender `5.2.5 LTS` Cycles CPU + OpenImageDenoise PNG rendering (from a `cad-python` STL), `BLENDER_SHA256_AMD64` checksum-gate failure, and shared-library `ldd` resolution (`+608.28 MB` compressed OCI delta on `amd64`, `1.932 GB -> 2.541 GB`).

## [2.0.0.72] - 2026-12-08

### Added
- Bakes `tesseract-ocr` (5.3.0) and `tesseract-ocr-eng` (English traineddata) from Debian bookworm apt (`--no-install-recommends`, alongside the existing `poppler-utils` `pdftotext`/`pdfinfo`/`pdftoppm` utilities) so offline OCR for scanned and image-based PDFs survives container redeploys without pulling in a heavier Python PDF-OCR stack (+7.36 MB apt download / +23.5 MB unpacked disk delta on amd64). Build and offline E2E smoke tests verify `pdftoppm -v`, `tesseract --version`, `tesseract --list-langs` containing `eng`, shared library resolution, and offline English OCR on a rendered image.

### Changed
- AlphaClaw is pinned to v0.10.380 (41191b9e), staying on OpenClaw 2026.12.4 and `node:24-bookworm-slim` with no SQLite schema migration from 2.0.0.71. The previous pin was v0.10.378 (94cbfa57).
- Brings in AlphaClaw v0.10.379 through v0.10.380:
  - Updates deployed bootstrap prompt rules and the `alphaclaw-admin` cron skill reference to detach long-lived command-payload cron workers with `setsid` and a `flock -n` singleton guard and to forbid unlaunched follow-up promises in final replies (v0.10.379).
  - Adds an optional box-local GBrain usage-ledger backend (`local`, `dual`, and `gbrain` deployment-only modes), a crash-safe bounded JSONL spool with rewind-safe SQLite cursors, a versioned canonical pricing contract, and sidecar path guards on `usage.sqlite*` and `usage-spool/` in `relay-guard` and `/api/browse` (v0.10.380).
- Updates `package-lock.json` to match the pinned AlphaClaw v0.10.380 dependency tree (`openclaw@2026.12.4`, root `express@4.22.3`, no `overrides`).

## [2.0.0.71] - 2026-12-07

### Changed
- AlphaClaw is pinned to v0.10.378 (94cbfa57), upgrading bundled OpenClaw from 2026.12.3 to 2026.12.4 on `node:24-bookworm-slim`. There is no SQLite schema migration from 2026.12.3 (`state: 41`, `agent: 43`, and the 79 bundled plugins are unchanged). The previous pin was v0.10.375 (0c330f76).
- Brings in AlphaClaw v0.10.376 through v0.10.378:
  - Updates the pinned OpenClaw runtime from 2026.12.3 to 2026.12.4 (keeping root `express@4.22.3`), adds 2026.12.4 schema fixtures and Doctor compatibility tests, and adds rollback notes (v0.10.376).
  - Fixes silent Telegram queued-message notices on OpenClaw 2026.12.3+ and adds deterministic Telegram subagent-start acknowledgments (with `ALPHACLAW_SUBAGENT_ACK=off` opt-out and strict named-account bot token resolution) (v0.10.377).
  - Adds the isolated `bobochang-kid` non-owner agent profile and CLI (`alphaclaw bobochang provision|status|canary`), fail-closed runtime/admin/channel/webhook/topic/browse isolation boundaries, the inert ask-dad note spool, and the release-SHA isolation canary (v0.10.378).
- Updates `package-lock.json` to match the pinned AlphaClaw v0.10.378 dependency tree (`openclaw@2026.12.4`, root `express@4.22.3`, no `overrides`).
- Upgrade notes: back up `/data` before upgrading; deployments overriding the bundled OpenClaw package should verify their carry package targets OpenClaw 2026.12.4 before deploying.

## [2.0.0.70] - 2026-12-07

### Changed
- AlphaClaw is pinned to v0.10.375 (0c330f76), still on OpenClaw 2026.12.3 and `node:24-bookworm-slim`, with no OpenClaw upgrade or data migration from 2.0.0.69.
- Brings in AlphaClaw v0.10.373 through v0.10.375:
  - Setup and onboarding now preserve user-configured `plugins.allow` entries instead of overwriting them on gateway init (v0.10.373).
  - The packaged Docker `systemctl` shim is now scoped to OpenClaw and AlphaClaw gateway units (rejecting unrelated services and unknown/remote flags, and refreshing existing AlphaClaw-owned shims in place on upgrade), watchdog startup captures the cgroup `oom_kill` baseline across all launch and adoption paths to stop false container OOM alerts, and watchdog overseer verdict parsing parses raw CLI JSON before secret redaction while preserving redaction on output (v0.10.375).
- Updates `package-lock.json` to match the pinned AlphaClaw v0.10.375 dependency tree (OpenClaw 2026.12.3, Express 4.x). The previous pin was v0.10.372 (d77633f1).

## [2.0.0.69] - 2026-12-06

### Changed
- Baked Tailscale (`tailscale` and `tailscaled`) is updated from `1.102.3` to `1.106.4` (both `amd64` and `arm64` SHA-256 checksums verified against `pkgs.tailscale.com/stable/` sidecars in `baked-tools.env`).
- Container-scoped Tailscale device policy `/etc/tailscale/syspolicy.json` (`{"InstallUpdates": "never"}`, mode `0644`) is now baked into the image. Because `tailscaled` loads `/etc/tailscale/syspolicy.json` by default via `--syspolicy-file`, this prevents `c2n` and offline Tailscale auto-updates from overwriting `/usr/local/bin/tailscale*` or invoking `systemctl restart tailscaled.service` inside the container — even when persisted Tailscale state under `/data` previously enabled auto-updates or `tailscale set --auto-update=true` is run. Upgrading Tailscale remains an explicit image pin bump in `baked-tools.env`.
- AlphaClaw stays pinned at v0.10.372 (d77633f1) on OpenClaw 2026.12.3 and `node:24-bookworm-slim`, with no data migration.

## [2.0.0.68] - 2026-12-06

### Added
- Rust hardware and native FFI build dependencies are now baked into the image via Debian bookworm apt (`pkg-config`, `libudev-dev`, `libusb-1.0-0-dev`, `cmake`, `clang`, `libclang-dev`) so crates such as `serialport`, `bindgen`, and `ort` build without runtime `apt-get` installs.
- ARM64 cross-compilation is now baked alongside Rust 1.100.1: the `rust-toolchain` stage adds `aarch64-unknown-linux-gnu` via `rustup target add`, and on non-arm64 hosts the final stage installs `gcc-aarch64-linux-gnu` and `libc6-dev-arm64-cross` and replaces `/usr/local/cargo/bin/rustc` (unlinking the rustup hardlink first) with a `0755` fallback wrapper that passes `-C linker=/usr/bin/aarch64-linux-gnu-gcc` only when `--target aarch64-unknown-linux-gnu` is requested without a caller `-C linker=` / `-C linker-flavor=`. Because OpenClaw's host-exec sanitizer strips `CARGO_HOME` and blocks `CARGO_TARGET_*_LINKER` env overrides, this makes both `cargo build --target aarch64-unknown-linux-gnu` and direct `rustc --target aarch64-unknown-linux-gnu` work out of the box in agent exec, Render Shell, and cron while letting project `.cargo/config.toml`, `/data/.cargo/config.toml` (even from `cwd=/app` with `--manifest-path`), and `RUSTFLAGS` override cleanly.
- A container-scoped parametric CAD Python 3.11 virtual environment is now baked at `/usr/local/cad-venv` (never under `/data`, root-owned `go-w`) via `pip install --only-binary=:all: --require-hashes --no-deps -r cad-requirements.txt` (hash-locking `cadquery` 2.8.0, `trimesh` 5.2.2, `numpy` 2.4.6, and all 42 transitive wheels with SHA-256 hashes verified for both `x86_64` and `aarch64` Linux wheels, synced with `baked-tools.env` and verified with `pip check`), alongside headless OpenGL/X11 runtime libraries (`libgl1`, `libglu1-mesa`, `libxrender1`). It is invoked via `cad-python` (`/usr/local/bin/cad-python`, plus `/usr/bin/cad-python` for cron), which runs without `VIRTUAL_ENV` or `PYTHONPATH`, survives OpenClaw's sanitized exec environment, and defaults `MPLCONFIGDIR` to `${TMPDIR%/}/matplotlib` when unset and `TMPDIR` exists so `matplotlib` caches stay out of git-synced `/data/.openclaw`. The build smoke verifies non-empty STEP, STL, SVG, and DXF export plus watertight `trimesh` volume validation. Headless CAD export works without an X display; interactive/offscreen VTK rendering (`cadquery.vis.show`) requires `xvfb-run -a cad-python ...`, and CAD workloads need at least a 2 GB Render instance (~220–524 MiB RSS on import).
- AlphaClaw stays pinned at v0.10.372 (d77633f1) on OpenClaw 2026.12.3 and `node:24-bookworm-slim`, with no data migration.
- Cost: +2,728.5 MB (+2,602.1 MiB) uncompressed OCI layer tar stream on amd64 (`3,130.4 MB -> 5,858.9 MB`, or `3,073.7 MB -> 5,783.6 MB` unpacked layer content sum: +682.1 MB apt layer for hardware/FFI dev packages, ARM64 cross-compiler, and CAD GL/X11 libs; +170.1 MB `/usr/local/rustup` for `aarch64-unknown-linux-gnu`; +1,857.8 MB `/usr/local/cad-venv`) and +755.7 MB (+720.7 MiB) compressed registry pull size (`1,162.7 MB -> 1,918.4 MB`: +188.5 MB apt, +51.4 MB ARM64 target, +515.8 MB CAD venv; local containerd store `docker images`: `4.41 GB -> 7.93 GB`). Because `cad-venv` sits above `COPY package.json ./` and keys only on `/cad.env` + `cad-requirements.txt` (after its own `apt-get` layer), future AlphaClaw pin bumps reuse it from cache.

## [2.0.0.67] - 2026-12-06

### Changed
- AlphaClaw is pinned to v0.10.372 (d77633f1), still on OpenClaw 2026.12.3, so there is no OpenClaw upgrade or data migration from 2.0.0.66. Interactive API writes (`PUT`/`PATCH /api/env`, `POST /api/browse/git-sync`, and manual `POST /api/watchdog/repair`) now cap box-lock waits at 5 seconds (returning `409 box_locked` instead of timing out), cap `/api/env` gateway lifecycle lock waits at 10 seconds (`409 operation_in_progress`), acquire the box lock before reading `.env` so `PATCH` preserves unrelated keys changed by the previous lock holder (`PUT` still replaces the editable set), and cancel pending lock waits when the HTTP client disconnects. The previous pin was v0.10.371 (35c9087d).

## [2.0.0.66] - 2026-12-06

### Added
- The image now ships the minimal stable Rust toolchain (`rustc` and `cargo` 1.100.1, minimal profile with `rust-std` and without `rust-docs`), sourced from the digest-pinned multi-arch `rust:1.100.1-slim-bookworm` image (with group/world write bits stripped via `chmod -R go-w`) and pinned via `RUST_VERSION=1.100.1` in `baked-tools.env`. Toolchains live in container-scoped `RUSTUP_HOME=/usr/local/rustup` and `CARGO_HOME=/usr/local/cargo` (never under `/data`), with `/usr/local/cargo/bin` on default `PATH` (after `/app/node_modules/.bin` and `/usr/local/bin`, before `/usr/bin`) in image `ENV`, the `start.sh` boot supervisor, and login shells (`/etc/profile.d/rust.sh`), plus `/usr/bin/{rustc,cargo}` shims and `/etc/environment` entries for cron jobs. `ALPHACLAW_GATEWAY_ENV_PASSTHROUGH` defaults to `GH_CONFIG_DIR,RUSTUP_HOME,CARGO_HOME` so the OpenClaw gateway process receives the Rust homes; if an operator overrides `ALPHACLAW_GATEWAY_ENV_PASSTHROUGH`, `start.sh` preserves their list and merges only `RUSTUP_HOME` and `CARGO_HOME`. OpenClaw's host-exec sanitizer preserves `RUSTUP_HOME=/usr/local/rustup` so agent commands find the baked toolchain and strips `CARGO_HOME`, so agent `cargo` commands default their runtime cache to `/data/.cargo` (outside `/data/.openclaw/workspace`), while manual shell and cron runs keep `CARGO_HOME=/usr/local/cargo` ephemeral on the container filesystem. The build smoke checks `rustc --version`, `cargo --version`, and compiles, links, and executes a Rust binary.
- `monolith` 2.10.1 now builds from the same pinned `rust-toolchain` stage (keeping its Cargo registry and build cache isolated from the runtime `/usr/local/cargo`). AlphaClaw stays pinned at v0.10.371 (35c9087d) on `node:24-bookworm-slim`.
- Cost: +649.9 MB (+619.8 MiB) unpacked rootfs on amd64 (`2,594.8 MB -> 3,244.7 MB` layer sum: 628.6 MB `/usr/local/rustup`, 21.4 MB `/usr/local/cargo`, 4 KB `/etc/profile.d/rust.sh`) and +224.1 MB (+213.7 MiB) compressed registry pull size (`938.6 MB -> 1,162.7 MB`; local containerd store `docker images`: `3.53 GB -> 4.41 GB`). Because the Rust layers sit below the apt/global-npm layers and above `COPY package.json ./`, future AlphaClaw pin bumps reuse them from cache.

## [2.0.0.65] - 2026-12-06

### Changed
- AlphaClaw is pinned to v0.10.371 (35c9087d), upgrading bundled OpenClaw from 2026.11.12 to 2026.12.3. The previous pin was v0.10.368 (053f271b).
- Includes AlphaClaw v0.10.370 (HTTP server keep-alive and headers timeouts raised to 125 s and 130 s to prevent reverse-proxy 502 errors, plus Control UI static asset classification so signed-out asset requests return 401 instead of a login redirect) and v0.10.371 (OpenClaw 2026.12.3 pin update, schema 41 shared auth-store support, restored Linux gateway memory telemetry and foreground gateway process detection, and retirement of the temporary 2026.11.12 Doctor plugin-preparation shim now fixed natively in OpenClaw 2026.12.3).
- Upgrade notes: first boot performs a one-way database migration (state schema 40 to 41, agent schema 42 to 43). Back up `/data` (and PostgreSQL stores if configured, per the [OpenClaw PostgreSQL backup and restore docs](https://docs.openclaw.ai/gateway/postgresql#capture-both-server-data-and-local-state)) before upgrading, and stop the deployment offline before restoring alongside the previous build to roll back. Hosts with under 8 GiB of RAM default to OpenClaw's `lean` resource profile on 2026.12.3; on instances with sufficient memory, set `gateway.resources.profile` to `"standard"` and restart to opt out (leaving `lean` enabled on small plans avoids out-of-memory restarts).

## [2.0.0.64] - 2026-12-01

### Changed
- AlphaClaw is pinned to v0.10.368 (053f271b), still on OpenClaw 2026.11.12, so there is no OpenClaw upgrade or data migration. Agent Relay replies now route back to the session that sent the original message, outbound relay messages carry their origin kind, silent turns no longer post empty placeholder replies, and `relay-client.mjs reply` accepts `--key-file`. The previous pin was v0.10.367 (f7400337).

## [2.0.0.63] - 2026-12-01

### Changed
- AlphaClaw is pinned to v0.10.367 (f7400337), still on OpenClaw 2026.11.12, so there is no OpenClaw upgrade or data migration. It brings in AlphaClaw v0.10.364 through v0.10.367: GitHub tokens are no longer sent to npm, the file browser refuses more secret files, shutdown closes databases cleanly, and a client that disconnects from a /v1 request now stops the model run behind it. The previous pin was v0.10.363 (c9fa6010).

## [2.0.0.62] - 2026-12-01

### Changed
- AlphaClaw is pinned to v0.10.363 (c9fa6010), which runs OpenClaw 2026.11.12, a fix release with no data migration. The previous pin was v0.10.359 (923d2a85) on OpenClaw 2026.11.11; the pin also brings in AlphaClaw v0.10.360 through v0.10.362.

## [2.0.0.61] - 2026-11-30

### Changed
- AlphaClaw is pinned to v0.10.359 (923d2a85), which runs OpenClaw 2026.11.11, a fix release with no data migration. The previous pin was v0.10.351 (2a44b01a) on OpenClaw 2026.11.10; the pin also brings in AlphaClaw v0.10.352 through v0.10.358.

## [2.0.0.60] - 2026-11-29

### Security
- `debug-start.sh` printed the whole environment (`env | sort`) into `/data/debug.log` and the deploy log on every boot, which put every API key and token the service holds into a file on the persistent disk and into Render's log history. It now prints only the variable names (`compgen -e | sort`), which is all the debug path needs to show what is set. The script runs only when someone swaps `CMD` to the debug detour, so normal deploys are unchanged.

## [2.0.0.59] - 2026-11-22

### Added
- The image now ships the GitHub CLI, `gh` 2.105.0, at `/usr/local/bin/gh`. OpenClaw's bundled GitHub skill runs `gh` by name, and the image had none, so the skill failed until someone installed it by hand (and every redeploy removed it). It is downloaded from the cli/cli release, checked against the SHA-256 sums in upstream's `gh_2.105.0_checksums.txt` (amd64 and arm64), and the build fails unless `gh --version` reports the pin.
- `GH_CONFIG_DIR=/data/.config/gh`, so a `gh auth login` is kept on the persistent disk across redeploys. It is deliberately outside `/data/.openclaw`, which AlphaClaw turns into a git repo and pushes to your GitHub remote. `ALPHACLAW_GATEWAY_ENV_PASSTHROUGH=GH_CONFIG_DIR` passes it to the agent, so OpenClaw's GitHub skill reads the same login. No token is in the image.
- Thanks to @jjmata, whose PR #5 proposed this.

## [2.0.0.58] - 2026-11-21

### Fixed
- The Docker end-to-end tests pass again. Since OpenClaw 2026.11.3, a gateway that comes back after a crash or a hard kill never prints the `[gateway] ready` log line, because it is still recovering its agent database when startup ends. Two tests in `graceful-stop.bats` waited for that line, so CI failed on every push from 2026-11-16 even though the gateway came back healthy. Those tests now wait for the gateway's own `/readyz` to answer 200 from a new process instead. The image itself is unchanged.

### Added
- `CONTRIBUTING.md`: changes to `main`, pin bumps included, go through a pull request with both CI checks green.

## [2.0.0.57] - 2026-11-17

### Added
- The image now ships the Circleback CLI, `@circleback/cli` 0.3.6, as `circleback` and `cb` on PATH. It was a hand `npm install -g`, so every redeploy removed it and the agent's meeting-notes jobs had no `cb` until someone reinstalled it. It is pinned to 0.3.6, the version the agent has tested, and the build fails unless both commands exist, `circleback --version` runs and npm reports 0.3.6 installed. The login stays in the user's `~/.config/circleback`; nothing about it is in the image.
- Cost: one new npm layer below claude-code; the next deploy rebuilds that layer and the app `npm install` layer once.

## [2.0.0.56] - 2026-11-14

### Added
- The image now ships Xvfb and the X11 utilities (Debian's xvfb, xauth, x11-utils, x11-xkb-utils and xfonts-utils: `Xvfb`, `xvfb-run`, `xdpyinfo`, `xprop`, `xwininfo`, `xkbcomp`, `setxkbmap`, `mkfontscale` and the rest, 37 binaries), so the agent's headed browser has a virtual display after every redeploy instead of apt-installing them on each fresh container. `xauth` is named because xvfb only recommends it and `xvfb-run` cannot start without it. The build checks every binary with `command -v` and opens a display with `xvfb-run`.
- The image now ships ngrok 3.39.13 at `/usr/local/bin/ngrok`, replacing a hand install that every redeploy removed. It is downloaded from ngrok's versioned release, checked against the SHA-256 pinned in `baked-tools.env` (amd64 and arm64), and the build fails unless `ngrok version` reports the pin. Nothing starts a tunnel.
- Cost: about 40 MB uncompressed on amd64 (measured layer by layer against the previous image: the static tools layer grows by 32.8 MB for ngrok, the support-package layer from 555 MB to 562 MB for the X11 tools); the next deploy rebuilds the claude-code and app `npm install` layers once.

## [2.0.0.55] - 2026-11-09

### Added
- The image now ships the command-line tools the agent kept reinstalling by hand after every redeploy: `zstd`, `unzip`, `zip`, `xz`, `sqlite3`, `rg` (ripgrep) and ImageMagick (`convert`, `identify`). Debian's ImageMagick policy still refuses PDF and PostScript input, and the e2e tests check that it does.
- The image now ships the runtime libraries a Playwright Chrome needs (libnss3, libnspr4, libgbm1, libxkbcommon0, libxrandr2, libxcomposite1, libxdamage1, libatk1.0-0, libatk-bridge2.0-0, libatspi2.0-0, libcups2, libasound2, libpango-1.0-0, libcairo2), so a Chrome kept on `/data` still starts after a redeploy instead of failing on missing shared libraries. No browser is baked into the image.
- The build runs every new tool and checks every library package, so a missing one fails the build rather than the agent's next job. Cost: about 22 MB on top of the ffmpeg image (the support-package layer grows from 533 MB to 555 MB, measured on amd64); the next deploy rebuilds the claude-code and app `npm install` layers once.

### Changed
- Every `node` base image is now `node:24-bookworm-slim` instead of `node:24-slim`. Today both tags are the same image; pinning the Debian release keeps a future move of `node:24-slim` to a newer Debian (renamed library packages, ImageMagick 7) from breaking every deploy build at once.

## [2.0.0.54] - 2026-11-09

### Changed
- Updated the bundled alphaclaw from 0.10.225 to 0.10.228 (`309fc676f87f342f71b56d4d2e6ce5ff9c604189`). OpenClaw stays on 2026.10.9, so the deploy is a same-version restart with no Doctor migration. This release:
  - lets a relay delegate receive the files and results it asked for without asking the owner again (#380);
  - stops blaming a gateway relaunch for its predecessor's out-of-memory kill (#378);
  - lets the agent ask the owner for a secret through a one-time AlphaClaw link instead of the chat (#377).

## [2.0.0.53] - 2026-11-09

### Added
- The image now ships ffmpeg and ffprobe (Debian bookworm's ffmpeg 5.1) from the support-package apt layer, so audio and video jobs keep working after every redeploy instead of failing until someone reinstalls ffmpeg by hand. The build fails if `ffmpeg -version` fails or if it cannot encode one second of tone to MP3 and probe it back. Cost: about 410 MB uncompressed (155 Debian packages), and the next deploy rebuilds the claude-code and app `npm install` layers once.

## [2.0.0.52] - 2026-11-09

### Changed
- Updated the bundled alphaclaw from 0.10.215 to 0.10.225 (`9a0d13a960eaa9593201499ff11fa110a6bc053a`). OpenClaw stays on 2026.10.9, so the deploy is a same-version restart with no Doctor migration. This release:
  - lets chosen Capy threads act as the owner through Agent Relay when they are listed in `ALPHACLAW_RELAY_DELEGATE_AGENTS`; every other relay agent stays messaging-only (#376);
  - gives the gateway one heap flag when `ALPHACLAW_GATEWAY_MAX_OLD_SPACE_SIZE` is set, instead of two (#370);
  - reports a gateway SIGKILL as out of memory only when the kernel OOM counter rose (#375);
  - evicts `/tmp` at the eviction line even when the alert line is set higher (#369), and only removes temporary files a config save created itself (#368);
  - opens the Relay page with a one-sentence status and plain rows (#367), and tidies the dashboard on phones and in the Channels, Telegram topics and Browse pages (#371-#374).

## [2.0.0.51] - 2026-11-08

### Changed
- Updated the bundled alphaclaw from 0.10.210 to 0.10.215 (`cdfb9fc6fc82615cbd3254e109329869a18828bc`). OpenClaw stays on 2026.10.9, so the deploy is a same-version restart with no Doctor migration. This release:
  - stops regular OpenClaw compactions from looking like a memory leak: the memory budget waits 15 minutes before a restart unless the worker would fill the container within 5 (#361);
  - lets operators lock env keys such as a plugin's kill switch with `ALPHACLAW_GATEWAY_LOCKED_ENV`, so the agent can't change them (#363);
  - watches `/tmp`, tells the owner who is filling it and, on Render, clears room before the 2 GB limit replaces the instance; the gateway's SQLite temp files move to the data volume (#362);
  - makes the fast-leak memory check count the whole container and keeps the 15-minute budget wait through a short dip; an almost flat worker no longer makes the check throw and skip a minute (#365);
  - shows how many days are left before the disk fills on Health (#364).
- AGENTS.md no longer says code that hardcodes `/tmp` is fine: on Render, 2 GB of `/tmp` replaces the instance, so anything large belongs under `$TMPDIR`.

## [2.0.0.50] - 2026-11-08

### Changed
- Updated the bundled alphaclaw from 0.10.200 to 0.10.210 (`c69ec532ed5408152dd7f146ef795fcbc4fecc13`). OpenClaw stays on 2026.10.9, so the deploy is a same-version restart with no Doctor migration. This release:
  - gives the Google Workspace CLI only the environment it needs (#351) and keeps secrets written in `.env` out of OpenClaw's gateway and workers (#352);
  - groups API keys by provider on Models & keys and gives agent pages tabs (#353);
  - checks scheme and port, not just the host, when deciding a request came from the dashboard (#355);
  - closes a gateway crash incident as recovered once a restart brings the gateway back (#356), and counts only the files Drift Doctor reviews in Home's drift reminder (#357);
  - stops the model check from calling a built-in provider without a baseUrl misconfigured (#359);
  - lets the owner sign in during a login attack, and blocks and logs sign-ins by address (#358);
  - gives the setup, Gmail and Telegram wizards one step indicator (#360);
  - runs fewer gateway worker threads on many-CPU Linux hosts, about 0.7 GB less memory (#354).

## [2.0.0.49] - 2026-11-07

### Changed
- Updated the bundled alphaclaw from 0.10.195 to 0.10.200 (`b8acd91fadca7f75324701dfc09fc8e3d6ca6f68`). OpenClaw stays on 2026.10.9, so the deploy is a same-version restart with no Doctor migration. This release:
  - rebuilds the Setup UI Health, Doctor, Schedules and Usage pages (#346);
  - makes five platform tokens deployment-only and lets the deployment value of `SETUP_PASSWORD` and `GOG_KEYRING_PASSWORD` win over `.env`, and relay messages mask them (#347);
  - closes proxied `/openclaw` sockets on logout, admin demote, disable, remove and team-off (#348);
  - adds Copy new link for pending team invites (#349);
  - states the git-sync overflow size in whole MB (#350).

## [2.0.0.48] - 2026-11-07

### Changed
- Updated the bundled alphaclaw from 0.10.191 to 0.10.195 (`b7e8452b714cacc02966adad015dd51eb47faab6`). OpenClaw stays on 2026.10.9, so the deploy is a same-version restart with no Doctor migration. This release:
  - rebuilds Setup UI Home as a status page and gives Channels and Integrations pages of their own (#344);
  - adds a Content Security Policy and frame denial to the Setup UI pages, same-origin checks on cookie writes, WebSocket upgrades and OAuth starts, and a WebSocket path allowlist for the gateway (#343);
  - signs owner sessions with a random secret and a session epoch so logout ends them, closes terminal and chat sockets on logout, puts admin invites and member changes behind an operator confirm, and stops the /oauth alias forwarding `source` (#342).

## [2.0.0.47] - 2026-11-07

### Changed
- Updated the bundled alphaclaw from 0.10.189 to 0.10.191 (`3c3b46ed64d4d21fd682912d5a83125aeaf5afa4`). OpenClaw stays on 2026.10.9, so the deploy is a same-version restart with no Doctor migration. This release:
  - groups the Setup UI sidebar, renames pages with redirects from the old hashes, and adds a status chip and page headers (#341);
  - makes relay sessions messaging-only, binds replies to the conversation's participant, caps bindings per client and hashes client secrets (#336).

## [2.0.0.46] - 2026-11-07

### Changed
- Updated the bundled alphaclaw from 0.10.183 to 0.10.189 (`ee8a2298ffadab68eda3da08ece837dedb396976`). OpenClaw stays on 2026.10.9, so the deploy is a same-version restart with no Doctor migration. This release:
  - accepts hook ingress by POST only, adds an allowlist and a rate limit to `/oauth`, and redacts headers by name (#333);
  - makes the `/oauth/:id` callback alias forward the provider's own params (oauth_verifier, realmId, shop and the rest), stripping only message, wakeMode and name (#339);
  - has the relay brain archive look for the gbrain wrapper on every availability check, and keeps `ALPHACLAW_RELAY_BRAIN=off` fully idle (#337);
  - carries Setup UI Phase 1: a single route table for hash routes (#335), the system sans for interface text with self-hosted JetBrains Mono for data, a type scale and a phone-width fix (#338), and accessible dialogs, tabs and focus ring, with form controls on the 3:1 field border (#334).

## [2.0.0.45] - 2026-11-07

### Changed
- Updated the bundled alphaclaw from 0.10.180 to 0.10.183 (`8bd0a6d69a0fa29b870080f61bdc30f99ba11c83`). OpenClaw stays on 2026.10.9, so the deploy is a same-version restart with no Doctor migration. Relay conversations now open in Chat with a relay log, and the Chat sidebar gains Relays and Channels sections; #/relay rows link into Chat (#331). The relay brain archive ships (#327): it saves each relay conversation as a gbrain page in the `relay` source, but only once that source exists and is not federated. AlphaClaw never creates the source, so on a box without it the archive stays idle and the Relay page shows "Not set up". It also carries Setup UI design tokens and input-border contrast fixes (#332).

## [2.0.0.44] - 2026-11-07

### Changed
- Updated the bundled alphaclaw from 0.10.175 to 0.10.180 (`1c76edf2516ace3a16542531e5fa41bdc41431ab`). OpenClaw stays on 2026.10.9, so the deploy is a same-version restart with no Doctor migration. The release carries two security fixes. The unauthenticated `/hooks/gmail` path no longer grows memory on junk requests: gmail dedupe runs only after the gateway accepts a request and is capped, and rejected unknown hooks write no log rows (#330). The Setup UI file viewer renders markdown previews through the safe renderer, closing a stored XSS (#329). It also carries Setup UI design tokens and polish (#326, #325) and two hermetic test-flake fixes (#328).

## [2.0.0.43] - 2026-11-07

### Changed
- Updated the bundled alphaclaw from 0.10.171 to 0.10.175 (`ce9e5f6385936a3b7401df3fb6809507b1424485`). OpenClaw stays on 2026.10.9, so the deploy is a same-version restart with no Doctor migration. This release:
  - lets #/chat list and open every conversation on the box, including Telegram DMs, groups, topics and Agent Relay sessions, read-only where the chat isn't the operator's (#322);
  - gives every Control UI tab its own gateway token (#324);
  - shows Agent Relay conversations on the Relay page with both sides and posts one reply per relay message. Relay replies no longer mask the product name as `***` (#323).
  - It also carries the Setup UI phase 0 polish (#321).

### Added
- The image now bakes `poppler-utils` (`pdftotext`, `pdfinfo`), `fontconfig` and `fonts-noto-cjk` in the support-package apt RUN. The build fails unless `pdftotext -v` and `pdfinfo -v` run and `fc-list :lang=ja` lists Noto Sans CJK JP. The agent's daily doctor used to install them at runtime, so every redeploy dropped them until it ran again, and the monthly PDF archive job depends on `pdftotext`. A new e2e case checks them offline.

## [2.0.0.42] - 2026-11-06

### Changed
- Updated the bundled alphaclaw from 0.10.166 to 0.10.171 (`ac29fb540b5d3c67e8c4e844568c788430057363`). OpenClaw stays on 2026.10.9, so the deploy is a same-version restart with no Doctor migration. The release adds the self-hosted Agent Relay: a sha256-pinned Relaycast engine runs as the `relay-engine` sidecar, on by default, and is turned off with `ALPHACLAW_RELAY=off` (#318). It also adds remote access for Capy threads through `/relay/mcp`, behind AlphaClaw's own OAuth with admin-only consent (#319). The git shim now maps paths through symlinked directories onto the physical repo, which ends the "outside repository" failures (#317). It also carries the CI test-inventory guard (#315) and a pregate allowlist (#320).

## [2.0.0.41] - 2026-11-04

### Changed
- Updated the bundled alphaclaw from 0.10.163 to 0.10.166 (`62a0cafc58b22e37ca5e0dce6115315c30770ee9`). OpenClaw stays on 2026.10.9, so the deploy is a same-version restart with no Doctor migration. AlphaClaw now quotes .env values that need it for bash, so `set -a; . .env` loads every key, and reads both quoted and bare forms (#312, GST-1356). Values made only of characters a bash assignment takes literally (including ? * ! [ ] ^ { } and non-ASCII) stay bare, so scripts that read .env lines raw are unaffected (#313). It also carries the /ship CI-carry change (#310).

## [2.0.0.40] - 2026-11-03

### Changed
- Updated the bundled alphaclaw from 0.10.158 to 0.10.163 (`6197f2c78b0a03b272df30476d24db71cba6ab5a`). OpenClaw stays on 2026.10.9, so the deploy is a same-version restart with no Doctor migration. The release slims AlphaClaw's injected bootstrap files and respects an operator's reference opt-out (#309, GST-175), shows the measured per-turn context in Doctor (#308, GST-176), and defaults Particle to high thinking (#307, GST-121).

## [2.0.0.39] - 2026-10-28

### Changed
- Updated the bundled alphaclaw from 0.10.148 to 0.10.150 (`cf6e8bba3d805c3bbf69f8210129790bff1d0e32`). OpenClaw stays on 2026.10.8, so the deploy is a same-version restart. The release reports correct sizes for agent databases that belong to no configured agent (#289) and routes Delete Agent through OpenClaw's agents.delete with a verified snapshot kept first (#290).

## [2.0.0.38] - 2026-10-27

### Changed
- Updated the bundled alphaclaw from 0.10.145 to 0.10.148 (`3a63cae6c13d11c0c561826ae7825115e24cd00a`). OpenClaw stays on 2026.10.8, so the deploy is a same-version restart with no Doctor migration. The release brings honest "back" and "upgrading" notices with the Doctor startup trace (#286), an env reload that produces what boot would so platform-set values survive (#287), and a Doctor summary line on every run (#288).

## [2.0.0.37] - 2026-10-27

### Changed
- Updated the bundled alphaclaw from 0.10.144 to 0.10.145 (`6d7908191959b2a7ab6f47c7c200a67b9a6af052`), which moves the exact OpenClaw pin from 2026.10.7 to **2026.10.8**. There is no schema migration (state 20, agent 25 unchanged), and 2026.10.7 boots on state written by 2026.10.8, so rolling back is a plain pin revert.

## [2.0.0.36] - 2026-10-26

### Changed
- The image's baked Bun (`/usr/local/bin/{bun,bunx}`) moves from 1.4.2 to 1.4.4, the version Wintermute's gbrain processes run (1.4.4 fixes the #7644 memory leak). Each redeploy had been putting the box's servers that use the image's bun back on 1.4.2.

## [2.0.0.35] - 2026-10-26

### Changed
- Updated the bundled alphaclaw from 0.10.140 to 0.10.144 (`25f6ecc15ffb157a4a24308690800dc57e5357f4`). 0.10.141: the hourly sync cron.d job now carries TMPDIR, TMP and TEMP, so its scratch files land on the disk instead of the container's /tmp. 0.10.142: a model check (Models tab, `POST /api/models/check`) tests each configured model ref, and a `model_not_found` failure now tells the owner which model failed, what the provider answered, and the fix. 0.10.143: OpenClaw's file log moves from /tmp/openclaw to <root>/logs/openclaw on the disk. 0.10.144: the deploy-shutdown ask reserves time for OpenClaw to close slow-exiting stdio MCP servers, so they no longer push the shutdown into SIGKILL. OpenClaw stays at 2026.10.7.
- `start.sh` writes TMPDIR, TEMP and TMP (`/data/tmp`) to `/etc/environment` at boot, so every root crontab job gets them through pam_env too.

## [2.0.0.34] - 2026-10-26

### Changed
- Updated the bundled alphaclaw from 0.10.139 to 0.10.140 (`430157e822af3a1e0006a0616edace3c62ccd3f2`): on a platform SIGTERM, AlphaClaw asks OpenClaw for a drain sized to the time left in `ALPHACLAW_SHUTDOWN_GRACE_SECONDS` (default 25 s, inside Render's default 30 s shutdown delay) and SIGKILLs the gateway only at that deadline, instead of a fixed 6 s slice. OpenClaw stays at 2026.10.7.

## [2.0.0.33] - 2026-10-26

### Changed
- Updated the bundled alphaclaw from 0.10.137 to 0.10.139 (`fae0a5b4f388fc41cac0c5470942d1dbca6a8b7e`): restart history (20 boots or 14 days) with each boot's cause, including unclean exits such as a platform instance replacement (0.10.138), and the boot's Codex migration and plugin reconciliation run once per OpenClaw build instead of on every boot, with a redacted summary of their diagnostics (0.10.139). OpenClaw stays at 2026.10.7.

## [2.0.0.32] - 2026-10-26

### Changed
- Updated the bundled alphaclaw from 0.10.136 to 0.10.137 (`6a08099e44496d9f6987a5cbdbfc43cf5498afb8`): after a predecessor gateway was SIGKILLed in another container, the watchdog relaunches when OpenClaw's ownership heartbeat lapses (about 90 s) instead of waiting out the 300 s lease, and the boot shows a `lock_wait` step instead of failing. This ships with 2.0.0.31's graceful-stop fix: the first deploy replaces a container whose old start.sh still SIGKILLs the gateway, so the new container must be the one that handles the stale heartbeat. OpenClaw stays at 2026.10.7.

## [2.0.0.31] - 2026-10-26

### Fixed
- **Graceful shutdown on deploy.** `start.sh` now traps TERM/INT, forwards the signal to the running child (alphaclaw, the failure server or a backoff sleep), waits for it and exits with its code. The child runs under `setsid` in its own process group, so it gets exactly one TERM: `tini -g` already signals `start.sh`'s group, and a second TERM makes alphaclaw abandon its drain and SIGKILL the gateway. Before, bash died on the TERM that `tini -g` sends the whole group, tini exited with it, and the container ended before alphaclaw's graceful exit ran: no SIGTERM notice, no `/data/deploy-history.json` record (so no measured downtime on the next boot) and no gateway drain. The tee writing `/data/start.log` ignores TERM/INT so the last lines land, and gets 3 s to drain after the child exits so a descendant holding the output can't keep the container alive. `tini -g` is unchanged.

### Tests
- `supervise.bats`: a group TERM (what `tini -g` sends) reaches alphaclaw exactly once, TERM is forwarded and waited for, the exit code passes through, TERM during a backoff exits at once, and a lingering output holder can't block exit (all four fail on the old script). `scripts.bats` pins the trap wiring. New `tests/e2e/graceful-stop.bats` boots the image with a live gateway: SIGKILLed gateway and alphaclaw still recover inside the container, `docker stop -t 30` runs alphaclaw's shutdown (log lines, deploy-history record, a gateway stop that finishes without the hard kill), and the next boot measures the downtime.

## [2.0.0.30] - 2026-10-26

### Changed
- Updated the bundled alphaclaw from 0.10.134 to 0.10.136 (`95edebe279765f53c9cf963beba8e888886b0b54`): one-key env PATCH with a delete count in the PUT confirm (0.10.135), and the alphaclaw-admin skill split into a short index plus one reference file per domain (0.10.136). OpenClaw stays at 2026.10.7; no template runtime changes.

## [2.0.0.29] - 2026-10-26

### Changed
- Updated the bundled alphaclaw from 0.10.112 to 0.10.134 (`aca7e6643bab3ab3e928c2498776e463ee759493`): read-only box status views (processes, restart, schedules, disk, MCP) and the Watchdog Box card, honoring the operator box lock, operator sidecars, deploy announcements with measured downtime, an agent downtime note after outages, copy retention for backups and update captures, single-document `--json` CLI output, consistent agent git rules with a writer set, and git sync fixes for a symlinked state dir. OpenClaw stays at 2026.10.7; no template runtime changes.

## [2.0.0.28] - 2026-10-25

### Changed
- Updated the bundled alphaclaw from 0.10.110 to 0.10.112 (`ba9f2bc7eb80265a00119c608733ba6c3765635e`): `ALPHACLAW_GIT_SYNC=off` turns AlphaClaw's git sync off for a repository another writer owns (0.10.111), and the abandoned OpenClaw SQLite snapshot sweep now also runs every 30 minutes while the gateway runs (0.10.112). OpenClaw stays at 2026.10.7; no template runtime changes.

## [2.0.0.27] - 2026-10-25

### Changed
- Updated the bundled alphaclaw from 0.10.75 to 0.10.110 (`1ff3c8581f8110e36606e73099d9114c4b0e2e24`), bringing OpenClaw 2026.10.7. Highlights for this deploy: orphaned OpenClaw read-only SQLite copies are swept before each gateway launch (#245), a free-disk alert and disk-full notices (#247, #250), and the git-sync and watchdog fixes since 0.10.75. No template runtime changes: the Node `>=24.22.1 <25 || >=26.12.1` gate and the `node:24-slim` base are unchanged.

## [2.0.0.26] - 2026-10-23

### Changed
- Updated the bundled alphaclaw from 0.10.68 to 0.10.75 (`b6405c1e02a17c56e2398503f6633d28350e6b10`), the ALPH-22 memory-watchdog series written against the critique the deployed agent produced on a 100 GB host. `leak_critical` now judges a leak rather than load: on the verified gateway worker, held for three consecutive fresh evaluations, it needs a positive RSS slope, a real floor (worker private memory at 90% of the budget or the V8 heap at 70% of its limit) and a heap signal, so a burst of real work with many tool children stays a warning (0.10.71). With no operator budget the budget is 75% of min(container limit, host MemTotal) instead of configured heap + 192 MiB, which on that host moves it from 8.4 GB to 76.8 GB (0.10.72). An automatic memory restart needs a `restartAuthority` (heap at 85% of its V8 limit, the worker itself filling the container at 90%, or the operator's own budget); critical alone records one `mitigation_skipped` per episode and leaves the gateway alone (0.10.73). Notifications collapse to one message per episode tier after a five-minute hold, with a combined "spiked and recovered" message and a cleared follow-up, and the brake notice no longer advises a manual restart (0.10.74). The PSS sampler keeps its cached sample when the rescue session reads Resources without naming the gateway, which had been restarting collection every other tick (0.10.75). 0.10.69–0.10.70 are test-only. No runtime changes for the template: OpenClaw stays pinned at exactly 2026.10.6; the Node `>=24.22.1 <25 || >=26.12.1` gate and the `node:24-slim` base are unchanged.

## [2.0.0.25] - 2026-10-22

### Changed
- Updated the bundled alphaclaw from 0.10.7 to 0.10.68 (`2269d88afa15401045f3898b5099241d32e1c873`), 61 upstream releases. The one that touches the runtime contract is 0.10.48, which moves the exact OpenClaw pin from 2026.10.4 to **2026.10.6** (the stability patch for the 2026.10.5 line: recovery for held agent/system-agent databases after schema-changing upgrades, frozen startup owners) and raises the Node floor to `>=24.22.1 <25 || >=26.12.1` because 2026.10.6 requires the October 2026 Node security releases and exits 1 on anything older; alphaclaw's new `preinstall` check (0.10.12) refuses to install on such a runtime. The pin's agent schema moves 24 → 25 (state stays 20) and the upgrade is one-way: 2026.10.4 refuses the migrated state, so rolling back means restoring the pre-upgrade backup. The rest of the range: the ALPH-17/19 restart series (routine restarts let OpenClaw finish active work for up to 3 minutes with a Restart now override, every restart names its source and reason, a tool child can no longer make the gateway look like it is leaking, a post-relaunch wedge sweep resumes or alerts on stuck sessions, interrupted exec turns are resumed or reported to the owner, a cold restart always relaunches); the Control UI at `/openclaw` connects on every hostname instead of only the boot-time origin (0.10.14, which was breaking Render custom domains) and a signed-in admin can open it directly (0.10.15); team access enables again on OpenClaw 2026.10 (0.10.64) and a team transition no longer cuts off the running turn (0.10.66); constant-time secret comparisons everywhere (0.10.18); container memory pressure judged on the cgroup working set rather than page cache (0.10.19); GPT-6 under Codex OAuth and Claude 5.5 defaults in the model catalog (0.10.10); the installed-vs-pinned OpenClaw visible on status, General and Doctor (0.10.27); honest boot status with real stages and times (0.10.8); and the ALPH-15 refactor series (0.10.21–0.10.47, no behavior changes beyond the overseer dropping its "rollback" offer).
- `package.json` `engines.node` moves with the pin to `>=24.22.1 <25 || >=26.12.1`. The `node:24-slim` base already resolves to 24.22.1, so the image clears the new floor without a Dockerfile change; the base-image contract test's comment names the new gate.
- CI: `actions/setup-node` sets `check-latest: true` so the unit/contract job resolves the newest 24.x instead of a runner-cached Node that can sit below the floor the template now declares.

## [2.0.0.24] - 2026-10-16

### Changed
- Updated the bundled alphaclaw from 0.10.5 to 0.10.7 (`a297ae4941f10acd373e35dc6edfdd3f741c56b5`), which moves its exact OpenClaw pin from 2026.10.2 to **2026.10.4** (Doctor data-preservation fixes, gateway ownership that survives sleep and clock jumps, bounded shutdown waits; state schemas unchanged at `{ state: 20, agent: 24 }`). 0.10.6 fixes alphaclaw #144, which hits this image directly: OpenClaw 2026.10's atomic file writer refuses a parent directory that is a symlink, so on a symlinked state directory every `doctor --fix` and CLI config write failed with "Atomic replace parent must be a real directory", and since every pin bump reruns Doctor on boot, each 2026.10.x deploy started with a failed migration. alphaclaw now resolves only `OPENCLAW_CONFIG_PATH` to the symlink's target while `OPENCLAW_STATE_DIR` stays lexical. It also stops booking a slow gateway boot as an incident, records every Doctor run's outcome, and remembers deterministic boot-Doctor failures for 24 h instead of re-running them. 0.10.7 gives the data upgrade a home on the dashboard: an alert under the Gateway card while the installed pin's `doctor --fix` is unfinished, a Retry upgrade action that runs Doctor between stop and relaunch without restarting alphaclaw, an Enable snapshots action (`chmod +t` on exactly the directories OpenClaw's pre-repair snapshot check refuses), and a redacted Doctor transcript. No runtime changes for the template: the Node `>=24.16.0 <25 || >=26.1.0` gate and the `node:24-slim` base are unchanged.

## [2.0.0.23] - 2026-10-13

### Changed
- Updated the bundled alphaclaw from 0.10.4 to 0.10.5 (`3d980c1bd7e51d9ab20a73fa423ae091584150f2`), which moves its exact OpenClaw pin from 2026.9.8 to **2026.10.2** (2026.9.9 and 2026.10.1 shipped in between). 2026.10.1 moves the state database to schema 20; upstream notes that going back to 2026.9.x means restoring a verified backup, never reinstall-and-boot. 0.10.5 carries the compatibility fixes the new pin needs: the agent roster is written in 2026.10's canonical shape (keyed `agents.entries`, no `default` markers, explicit ownership past one agent — on 2026.10 the old shape left a config the gateway refuses with exit 78 on the next start), the shared auth store accepts schema 20 (otherwise every credential read was `AUTH_STORE_UNREADABLE`), `/readyz` phases are read as 2026.x actually reports them, the cross-container owner-lease refusal classifies as `owner_lease_held` instead of a crash loop, the gateway daemon launches with `OPENCLAW_DEBUG=1` so crash reasons are visible again, pairing/approvals/chat during warm-up return retryable 503s, and model prices come from OpenClaw's plugin manifests (86 priced models). The `openclaw` operator wrapper now exports the supervisor contract, so `openclaw update` from a shell refuses to replace the pinned package. No runtime changes for the template: the Node `>=24.16.0 <25 || >=26.1.0` gate and the `node:24-slim` base are unchanged, and nothing in the image, `start.sh` or the test suites names an OpenClaw version.

## [2.0.0.22] - 2026-10-12

### Changed
- Updated the bundled alphaclaw from 0.10.3 to 0.10.4 (`b54801ecb776cbe1b6ad9cd30c6caef231348341`), part 2 of alphaclaw issue #140: the dashboard's git-sync surfaces move onto the 0.10.3 engine. The General tab's Sync button and the models/Telegram/webhook settings saves now run `alphaclaw git-sync --json` through a server-side runner (shared writer lock, scoped commits, merge-tree integration, status file) instead of their own `add -A` / commit / push in the live tree, with the engine's sentence as the warning text and 409 + next step on a refusal. The scheduled sync moves off the `:00` minute to a per-install minute derived from a sha256 of the repo and managed path (1–59, never a quarter hour), labelled in the schedule presets; a stored schedule is never rewritten. The repo card shows last-run status from `.alphaclaw/git-sync-status.json` (redacted: code, headline, times, failure count, files behind GitHub). No runtime changes for the template: OpenClaw stays pinned at exactly 2026.9.8; the Node `>=24.16.0 <25 || >=26.1.0` gate and the `node:24-slim` base are unchanged.
- Tests: the `orphan sweep TERMs stragglers` supervise-harness stub now waits until its tagged orphan is visible to `pgrep -f` before exiting. Between fork and exec the child still carries the stub's argv, so on a slow CI runner the supervisor's sweep could run inside that window, find nothing, and the test failed without any change to `start.sh`.

## [2.0.0.21] - 2026-10-12

### Changed
- Updated the bundled alphaclaw from 0.10.2 to 0.10.3 (`577695a2e2912777e96cffea0998e971c22aa0c0`): `alphaclaw git-sync` now cooperates with other writers on the box (alphaclaw issue #140). Every sync holds an exclusive `flock` on `<git common dir>/alphaclaw-writer.lock` from preflight to the final fast-forward (120 s wait when scheduled, 15 s otherwise; a timeout exits 75 and names the holder), commits only paths with working-tree changes instead of `add -A`, and integrates with `merge-tree` + `commit-tree` pushed to origin followed by an `--ff-only` of the live tree, so there is no pull, rebase or stash in the live tree and another writer's staged-only entries stay staged. Refusals are loud: each run writes `.alphaclaw/git-sync-status.json`, failure episodes become one notification plus a `git_sync_refused` watchdog event, and Doctor shows episode-scoped cards. The hourly script now runs `git-sync --trigger scheduled` only (its own `git restore` of `cron/jobs.json` raced the gateway's writes). The image already ships `flock` from `util-linux`, so the lock is live from this deploy. OpenClaw stays pinned at exactly 2026.9.8; the Node `>=24.16.0 <25 || >=26.1.0` gate and the `node:24-slim` base are unchanged.

## [2.0.0.20] - 2026-10-11

### Changed
- Updated the bundled alphaclaw from 0.10.0 to 0.10.2 (`bf728c3d3373b5bf46b3a91ee047ac1d0f38efe6`), the two follow-ups to the 0.10.0 restart ladder. 0.10.1 fixes restarts ending in `stop_failed` while the gateway was already down (alphaclaw bug #137): process liveness is now read from `/proc/<pid>/stat` so a zombie counts as gone instead of a survivor, the graceful `openclaw gateway restart --wait` ask is skipped with a logged reason when it cannot work (no `lsof`, `OPENCLAW_NO_RESPAWN` pinned, no worker, no budget) instead of failing in milliseconds, a `/proc`-backed `lsof` shim is appended to the ask's PATH only (never the gateway's) where the binary is missing, the ladder records kill-set evidence (admin sessions only, behind the Watchdog tab's "Restart evidence" disclosure), and a failed restart hands the watchdog a note so recovery rechecks at 0/5/15/30/60 s instead of waiting for three 120 s health misses. 0.10.2 links the pieces: the restart-required banner no longer clears itself on a fresh unrecovered failed restart, the card says what brought the gateway back and whether the operator's changes are live, `gateway_down` incidents opened after a failed restart carry `cause: restart_<code>`, `doctor --fix` logs a heartbeat every 30 s, and the operation record keeps a bounded step timeline. OpenClaw stays pinned at exactly 2026.9.8; the Node `>=24.16.0 <25 || >=26.1.0` gate and the `node:24-slim` base are unchanged.
- Dockerfile: the runtime apt layer now installs `lsof`. The pinned OpenClaw CLI locates the gateway listener through it, so without it the graceful restart ask refuses ("No verified gateway process is listening") and every restart goes straight to SIGTERM; alphaclaw's shim covers the gap, but upstream's reference image ships the real binary and that is what its restart ladder is tested against. New contract test `Dockerfile: installs lsof` pins the decision the same way the tmux test does.

## [2.0.0.19] - 2026-10-07

### Changed
- Updated the bundled alphaclaw from 0.9.99 to 0.10.0 (`6bb457575ae2d647eab8f8156eb542b0858d063f`), which rebuilds the gateway restart. On OpenClaw 2026.9.8 every restart with agent work in flight failed the same way: OpenClaw drains a SIGTERMed gateway for up to ~315 s while the port stays open, alphaclaw waited 15 s, both `gateway stop --force` and `gateway --force` are refused on an alphaclaw box, and the managed child it signalled was the compile-cache launcher rather than the gateway. 0.10.0 replaces that with one stop ladder (ask OpenClaw to restart itself with `gateway restart --wait 30000ms`, then SIGTERM the gateway's process group for 10 s, then SIGKILL for 5 s), one `openclaw gateway run` launch spawned detached in its own process group, and one `/readyz` proof from the new child's tree; the card is one button and one server-timed progress line, and failures are one of `stop_refused | stop_failed | launch_failed | ready_timeout | aborted`. `OPENCLAW_NO_RESPAWN` is no longer pinned to `1` under the external supervisor, so the gateway's own restart exits 0 and alphaclaw relaunches it with a fresh environment. No runtime changes for the template: the exact OpenClaw 2026.9.8 pin, the Node `>=24.16.0 <25 || >=26.1.0` gate and the `node:24-slim` base are unchanged, and the supervisor's `exit 75` contract and the `openclaw gateway run` orphan-sweep pattern still match (the detached gateway's argv is unchanged).
- README: the gateway Restart description now matches 0.10.0 (ask → SIGTERM → SIGKILL ladder, `/readyz` proof) instead of the long-gone `gateway install --force` + `gateway restart` sequence.

## [2.0.0.18] - 2026-10-03

### Changed
- Updated the bundled alphaclaw from 0.9.95 to 0.9.99 (`c3c416764da2bc8f2d93fe74d5a978b7454d1456`), which moves its exact OpenClaw pin from 2026.9.5 to 2026.9.8. 0.9.98 carries the compatibility fixes the new pin needs (state schema 19 / agent schema 24 in the recovery probe and auth store, the quarantine registry no longer holding boot, owner-lease classification on the new log format, re-hashed transient SQLite producers). 0.9.99 removes the in-app Upgrade tab, release channels and alphaclaw's own backup/rollback layer, so the pin in code is now the only OpenClaw version control. It adds a "Back up now" card (OpenClaw's `openclaw backup create --verify`) and runs `openclaw doctor --fix` once on the first boot of each new pin. Upstream notes that 2026.9.6+ database formats cannot be opened by older builds, so going back to 2026.9.5 means restoring a pre-upgrade backup, not redeploying the old pin. No runtime changes for the template: the Node `>=24.16.0 <25 || >=26.1.0` gate and the `node:24-slim` base are unchanged.
- README: OpenClaw upgrades now land only by bumping the alphaclaw pin; the setup UI's Upgrade tab no longer exists.

## [2.0.0.17] - 2026-09-27

### Changed
- Updated the bundled alphaclaw from 0.9.94 to 0.9.95 (`0ecafe81a07efcc41776a4680601cdb4480b89b0`): database recovery recognizes the pinned OpenClaw's transient SQLite coordination/reindex artifacts without deleting them or treating them as application databases, Repair and Restart controls stay usable in every gateway state (with a human-confirmed Verify and start), and boot, recovery and CLI/API diagnosis share bounded database discovery and diagnostics. No runtime changes for the template: the Node `>=24.16.0 <25 || >=26.1.0` gate, the exact OpenClaw 2026.9.5 pin and the `node:24-slim` base are unchanged.

## [2.0.0.16] - 2026-09-26

### Changed
- Updated the bundled alphaclaw from 0.9.92 to 0.9.94 (`2ce650c658611d135966f29b15770802db93d6dc`): config-first upgrade recovery, explicit database migration protection, selective offline recovery, and fixes for dev preparation isolation and recovery lifecycle ownership. Includes guarded pre-onboarding config normalization, restoring stale usage-tracker plugin-path cleanup without bypassing recovery admission. No runtime changes for the template: the Node `>=24.16.0 <25 || >=26.1.0` gate, the exact OpenClaw 2026.9.5 pin and the `node:24-slim` base are unchanged.

## [2.0.0.15] - 2026-09-23

### Changed
- Updated the bundled alphaclaw from 0.9.90 to 0.9.92: the gateway's boot startup is tracked and automatic lease recovery preserved (0.9.91), and OpenClaw's state-path identity is preserved on symlinked installs such as this image's `/root/.openclaw -> /data/.openclaw` (0.9.92). No runtime changes for the template: the Node `>=24.16.0 <25 || >=26.1.0` gate, the exact OpenClaw 2026.9.5 pin and the `node:24-slim` base are unchanged.

## [2.0.0.14] - 2026-09-23

### Changed
- Bumped the baked `@anthropic-ai/claude-code` pin from 2.1.252 to 2.1.281 (npm `latest` as of 2026-09-23). Rebuilds the pinned claude-code layer and the bounded app `npm install` below it; no other image change.

## [2.0.0.13] - 2026-09-23

### Changed
- Updated the bundled alphaclaw from 0.9.88 to 0.9.90, picking up two upstream releases: live-tier drift fixes on the OpenClaw 2026.9.5 pin (narrowed backup veto, upgrade round-trip gate, return-to-pin activation, vanished-entry backups, medic failure detail; 0.9.89) and the consolidated live-bug reliability wave (auth store, cron run store, medic admission, backup readiness/progress; 0.9.90). No runtime changes for the template: the Node `>=24.16.0 <25 || >=26.1.0` gate, the exact OpenClaw 2026.9.5 pin and the `node:24-slim` base are unchanged.

## [2.0.0.12] - 2026-09-22

### Changed
- Updated the bundled alphaclaw from 0.9.87 to 0.9.88, which moves its exact OpenClaw pin from 2026.9.3 to 2026.9.5 and ships the three compatibility fixes the new OpenClaw needs (owner lease, schema versions, codex migration runtime). No runtime changes for the template: the Node `>=24.16.0 <25 || >=26.1.0` gate and the `node:24-slim` base are unchanged.

### Fixed
- `tests/e2e/stale-config.bats` now seeds `/data` into a Docker **named volume** (ext4, like Render's disk) instead of a macOS host bind mount. OpenClaw 2026.9.5 snapshots its state database under `/data/.cache/openclaw` for shared-state discovery and treats a failed snapshot cleanup as fatal (gateway exit 78); on Docker Desktop's file-shared bind mount that cleanup fails with `ERR_SQLITE_ERROR` (unreliable cross-process SQLite locks) while alphaclaw reads the same database, so the suite failed locally for a reason Render cannot hit. The identical image boots to `[gateway] ready` on a named volume, on a direct gateway run, and on Render's ext4 disk. `docker-compose.yml` already used a named volume, so local `npm run dev` was never affected.

## [2.0.0.11] - 2026-09-21

### Changed
- Updated the bundled alphaclaw from 0.9.86 to 0.9.87: backups are preflighted before an upgrade takes the gateway down, with a preflight card in the Upgrade tab. No runtime changes for the template: the Node `>=24.16.0 <25 || >=26.1.0` gate, the exact OpenClaw 2026.9.3 pin and the `node:24-slim` base are unchanged.

## [2.0.0.10] - 2026-09-20

### Changed
- Updated the bundled alphaclaw from 0.9.85 to 0.9.86: backups stay reliable around oversized scratch directories — a backup policy with inventory, retention, verification and fallback, editable from the Upgrade tab. No runtime changes for the template: the Node `>=24.16.0 <25 || >=26.1.0` gate, the exact OpenClaw 2026.9.3 pin and the `node:24-slim` base are unchanged.

## [2.0.0.9] - 2026-09-15

### Changed
- Updated the bundled alphaclaw from 0.9.84 to 0.9.85: intent and recovery are preserved across the reliability flows — managed update attempts, watchdog crash recovery, update repair, Gmail watch lifecycle and Google disconnect are now explicit, ledgered operations. No runtime changes for the template: the Node `>=24.16.0 <25 || >=26.1.0` gate, the exact OpenClaw 2026.9.3 pin and the `node:24-slim` base are unchanged.

## [2.0.0.8] - 2026-09-14

### Changed
- Updated the bundled alphaclaw from 0.9.83 to 0.9.84: the watchdog no longer raises false readiness incidents, and the upgrade overseer no longer pages after a recovery; doctor gains advisory findings. No runtime changes for the template: the Node `>=24.16.0 <25 || >=26.1.0` gate, the exact OpenClaw 2026.9.3 pin and the `node:24-slim` base are unchanged.

## [2.0.0.7] - 2026-09-10

### Changed
- Updated the bundled alphaclaw from 0.9.82 to 0.9.83: the OpenClaw Control UI is now served at `/openclaw` for real — a basePath mount, a verbatim proxy, and no more "Styles failed to load". No runtime changes for the template: the Node `>=24.16.0 <25 || >=26.1.0` gate, the exact OpenClaw 2026.9.3 pin and the `node:24-slim` base are unchanged.

## [2.0.0.6] - 2026-09-09

### Changed
- Updated the bundled alphaclaw from 0.9.81 to 0.9.82: accurate gateway memory reporting — per-process attribution (PSS-based), container-level memory monitoring and alerts, a memory-details view in the Watchdog tab, and a doctor card for container memory. No runtime changes for the template: the Node `>=24.16.0 <25 || >=26.1.0` gate, the exact OpenClaw 2026.9.3 pin and the `node:24-slim` base are unchanged.

## [2.0.0.5] - 2026-09-08

### Changed
- Updated the bundled alphaclaw from 0.9.80 to 0.9.81: Upgrade tab fixes — live release catalog, declared apply intent, a bounded backup rung, and a "Back up now" action. No runtime changes for the template: the Node `>=24.16.0 <25 || >=26.1.0` gate, the exact OpenClaw 2026.9.3 pin and the `node:24-slim` base are unchanged.

## [2.0.0.4] - 2026-09-07

### Changed
- Migrated the image runtime from `node:22-slim` to `node:24-slim` (all three node stages: `pins`, `tools`, and the final image). Required by the new alphaclaw pin: alphaclaw 0.9.80 and its exactly-pinned OpenClaw 2026.9.3 both gate installs on Node `>=24.16.0 <25 || >=26.1.0` (enforced by OpenClaw's preinstall check, which fails the Docker build loudly on an old base). `package.json` `engines` now mirrors that range, CI runs unit/contract on Node 24, and the contract greps lock the `node:24-slim` stages in.
- Updated the bundled alphaclaw from 0.9.77 to 0.9.80, picking up three upstream releases: the live-tier downgrade re-stamp (0.9.78), hardened upgrade recovery / chat delivery / status reporting (0.9.79), and the Node 24.16 runtime + OpenClaw 2026.9.3 pin (0.9.80).

## [2.0.0.3] - 2026-09-06

### Added
- Baked a fixed toolset into the image so operators and the agent no longer hand-install it into the ephemeral container layer after every deploy: Caddy 2.11.4 (GitHub release tarball, SHA-512 verified against the upstream `checksums.txt`), Tailscale 1.102.3 `tailscale` + `tailscaled` (pkgs.tailscale.com static tarball, SHA-256 verified against the `.sha256` sidecar), Bun 1.4.2 `bun` + `bunx` (GitHub release zip, SHA-256 verified against `SHASUMS256.txt`), monolith 2.10.1 built from source at git rev `47affd5f9070eb01a94045ce31923e577f9a9162` with `cargo install --locked` in a digest-pinned `rust:1.98.0-slim-bookworm` stage (the upstream aarch64 prebuilt links `libssl1.1`, which bookworm lacks), PostgreSQL client 17 (`psql`, `pg_dump`, `pg_restore` from the signed PGDG apt repo, key verified by fingerprint `B97B0AFCAA1A47F044F244A07FCC7D46ACCC4CF8`; installs to `/usr/lib/postgresql/17/bin` with the Debian `pg_wrapper` layout; no server package), `git-lfs`, `jq`, plus the support packages `ca-certificates`, `openssl`, `util-linux` (`flock`) and `psmisc` (`fuser`). Nothing is started: the image launches no `tailscaled` or `caddy`, opens no new port, and a fresh deploy reaches the setup UI exactly as before.
- New `baked-tools.env` pin manifest at the repo root — the single source of versions, checksums, `MONOLITH_REV` and `PG_MAJOR` for every build stage, shipped verbatim in the image at `/etc/baked-tools.env` so a live box can `cat` its exact pins.
- New tests. `tests/contract/tools.bats` (runs in `npm test`) statically locks in the manifest format and that every pin is referenced, the `pins`/`tools`/`monolith-build` stages and the load-bearing layer order, the no-`ARG` rule, downloads == checksum checks, the PGDG fingerprint/`signed-by`/client-only/purge-`gpg` discipline, a no-daemon guard over the Dockerfile and `start.sh` (with positive and negative controls), the `EXPOSE`/`CMD`/`COPY`-source surface, the `.dockerignore` allowlist, CI `timeout-minutes`, and `AGENTS.md == CLAUDE.md`. `tests/e2e/tools.bats` (runs in `npm run test:e2e`) checks every baked binary offline with `docker run --network none` (version == pin, `ldd` shared-library resolution, arch consistency, PATH/shim precedence), proves the checksum gate fails the build on a mutated manifest, boots the image credential-free and asserts `/health` 200 with no `tailscaled`/`caddy`/`monolith` process and no tool port listening, boots against a reused `/data` volume, asserts prompt shutdown, and exercises the tools functionally (a `git lfs` commit lands an object in `.git/lfs/objects`, `caddy validate`, `jq`, `openssl`, `flock`).

### Changed
- `.dockerignore` is now an allowlist: `*` followed by a `!` line for each Dockerfile `COPY` source (plus `debug-start.sh` for the documented debug detour). Nothing unlisted can enter the build context, and a future `COPY` of an unlisted file fails the build loudly (contract-tested against the Dockerfile's actual `COPY` sources).
- The new apt/PGDG layer sits directly below the original apt line and above both npm layers, so alphaclaw pin bumps never re-fetch apt indexes or move the PostgreSQL minor; the pinned claude-code install and the app `npm install` are unchanged.
- `git lfs install --system` runs at build time: the LFS filter lives in `/etc/gitconfig` and is inert for any repo whose `.gitattributes` has no `filter=lfs` entries (alphaclaw's workspace repo has none).
- CI jobs gained `timeout-minutes` (20 for unit + contract, 60 for docker e2e) so a stalled download or build is bounded instead of running to GitHub's cap.
- Converted the latent no-op bare `!` assertions in `tests/e2e/stale-config.bats` and `tests/e2e/supervise-e2e.bats` to enforcing `run` + status checks, capturing `docker logs`/`docker exec` output into a variable first so the nested `run grep` cannot clobber `$output` (closes the `TODOS.md` P1 item ledgered in 2.0.0.2).
- Image size grows by about 236 MB: 1,375,861,315 → 1,611,978,214 bytes (+17%), measured on linux/amd64 with Docker 25 — inside the +300 MB soft budget over the 2.0.0.2 image (see the README's maintenance policy).
- Updated the bundled alphaclaw from 0.9.56 to 0.9.76 (pin 3f9b27b → 01d3b66), which landed on main as six pin-bump commits after 2.0.0.2 (0.9.66, 0.9.67, 0.9.68, 0.9.69, 0.9.75, 0.9.76); OpenClaw moves to the 2026.9.2 stable line. This release was built and e2e-tested against 01d3b66.

### Security
- Pins live in a plain file (`baked-tools.env`), never Dockerfile `ARG`: Render turns every service env var into a `--build-arg`, so an `ARG` default would be a dashboard-overridable pin.
- Every download is checksum-verified before it is unpacked (`sha512sum -c` / `sha256sum -c`, always as the last pipeline stage because dash has no `pipefail`), and every apt source is signed — the PGDG key must contain exactly one primary key with the pinned fingerprint before apt ever sees it. Any upstream change fails the build by design and is bumped deliberately.
- The image starts no daemon, opens no new port, adds no cron job, and requires no credentials to reach the setup UI; installing a tool does not enable it.
- Build tooling (`unzip`, `gpg`, the Rust toolchain) never lands in the runtime image: downloads and the monolith compile happen in throwaway stages, and `gpg` is purged (`apt-get purge --auto-remove`) in the same `RUN` once the PGDG client package is installed, so it never reaches a committed layer.

## [2.0.0.2] - 2026-09-01

### Changed
- Tightened the default `ORPHAN_SWEEP_PATTERN` from `openclaw[^ ]* gateway` to `(^|[ /])openclaw[^ ]* gateway run( |$)`: the post-exit orphan sweep matches full process argv, and rescue panes are exactly where operators type commands mentioning the gateway mid-incident — the old pattern could kill the operator's own debugging commands. Both real gateway argv shapes stay matched (contract-tested, including rescue-pane argv that merely mentions the gateway).
- Pinned the global `@anthropic-ai/claude-code` install to an exact version (2.1.252) so image rebuilds can no longer silently float it to latest — the same deliberate-bump discipline as the alphaclaw SHA pin (contract-tested). Hardened test enforcement along the way: converted silent no-op `! command` assertions (exempt from bats errexit when non-final) to enforcing `run` + status checks across the contract suites and the Docker e2e suite (the remaining e2e occurrences are ledgered in `TODOS.md`), including the public-page secret-leak check's intermediate responses, and made the supervise harness leak-free (stub and decoy processes now forward TERM to their children).

### Added
- Install `tmux` in the image so alphaclaw's local Claude Code rescue sessions (shipped in 2.0.0.1) use tmux hosting and survive alphaclaw restarts, instead of the degraded `script(1)` hosting that dies with the process ("tmux is not installed — sessions use script(1) hosting and die with AlphaClaw"). Sessions still end on a full container restart/redeploy — tmux servers are in-memory by nature. Guarded at three layers: contract tests pin `tmux` in the apt line (image and CI) and prove the default `ORPHAN_SWEEP_PATTERN` cannot match a rescue session's typical tmux argv (payload argv that itself contains "openclaw … gateway", and runtime pattern overrides, remain a documented accepted risk), a supervise-harness test proves a tmux session (same pane PID) survives an exit-75 supervisor relaunch while a sweep-tagged decoy dies, and the Docker e2e executes `tmux -V` inside the built image. CI installs tmux explicitly so the survival test can never silently skip.

## [2.0.0.1] - 2026-08-31

### Changed
- Updated the bundled alphaclaw from 0.9.49 to 0.9.56, picking up seven upstream releases: chat reliability rework (protocol v2 bridge, durable run outcomes, resumable streams), gateway memory-leak detection with opt-in pre-OOM auto-restart, one-click authenticated OpenClaw dashboards (appears once the bundled OpenClaw is upgraded to 2026.8.1+ from the Upgrade tab — this release still pins OpenClaw 2026.7.1-2), local Claude Code rescue sessions, Drift Doctor delivery fixes, actionable error messages, and a verbose notification toggle.
