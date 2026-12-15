#!/usr/bin/env bats
#
# Contract tests for the Dockerfile + render.yaml. Static assertions that the
# image-layer invariants documented in CLAUDE.md / AGENTS.md stay in place.

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
}

# --- PATH fix (primary + belt-and-suspenders shims) ---------------------------

@test "Dockerfile: sets PATH so /app/node_modules/.bin wins" {
  grep -Eq 'ENV PATH="/app/node_modules/\.bin:\$PATH"' "$REPO/Dockerfile"
}

@test "Dockerfile: installs openclaw + alphaclaw shims into /usr/bin" {
  grep -q '/usr/bin/openclaw' "$REPO/Dockerfile"
  grep -q '/usr/bin/alphaclaw' "$REPO/Dockerfile"
}

# --- TMPDIR onto the persistent disk ------------------------------------------

@test "Dockerfile: sets TMPDIR/TEMP/TMP env to /data/tmp" {
  grep -q 'ENV TMPDIR=/data/tmp' "$REPO/Dockerfile"
  grep -q 'ENV TEMP=/data/tmp'   "$REPO/Dockerfile"
  grep -q 'ENV TMP=/data/tmp'    "$REPO/Dockerfile"
}

@test "Dockerfile: creates /data/tmp with the sticky bit" {
  grep -Eq 'mkdir -p /data/tmp && chmod 1777 /data/tmp' "$REPO/Dockerfile"
}

@test "Dockerfile: never redirects bare /tmp (mentions only in comments)" {
  # Only /data/tmp is added; bare /tmp must never be a build instruction target.
  while IFS= read -r line; do
    [[ "$line" =~ ^[0-9]+:[[:space:]]*# ]] || { echo "non-comment /tmp use: $line"; false; }
  done < <(grep -nw '/tmp' "$REPO/Dockerfile")
}

# --- tmux (rescue-session hosting) ---------------------------------------------

@test "Dockerfile: installs tmux (rescue-session hosting)" {
  # alphaclaw's local Claude Code rescue sessions probe for tmux (`tmux -V`);
  # without it they degrade to script(1) hosting and die with every alphaclaw
  # restart. Portable delimiters, no \b — BSD grep doesn't reliably support it.
  grep -Eq 'apt-get install[^&]* tmux( |$)' "$REPO/Dockerfile"
}

# --- lsof (graceful gateway restart ask) ---------------------------------------

@test "Dockerfile: installs lsof (graceful gateway restart ask)" {
  # The pinned OpenClaw CLI finds the running gateway through lsof; without it
  # `openclaw gateway restart --wait` refuses ("No verified gateway process is
  # listening") and alphaclaw's restart ladder skips the graceful ask and goes
  # straight to SIGTERM. alphaclaw 0.10.1 ships a /proc shim as a fallback, but
  # the real binary is what upstream's reference image runs.
  grep -Eq 'apt-get install[^&]* lsof( |$)' "$REPO/Dockerfile"
}

@test "CI workflow: installs tmux so the rescue-survival test can never silently skip" {
  # supervise.bats skips its tmux-survival test when the host lacks tmux, and
  # bats reports skips as green — so CI must install tmux explicitly or the
  # survival property goes unproven while CI stays green. Same delimiter
  # rationale as above (no \b).
  grep -Eq 'apt-get install[^&]* tmux( |$)' "$REPO/.github/workflows/test.yml"
}

@test "CI workflow: scopes every apt-get update/install step to official Ubuntu sources" {
  # Third-party apt repositories preinstalled on ubuntu-latest runners (such as
  # packages.microsoft.com) can return 403 and break CI unrelated to this repo.
  # Every apt-get update/install step in .github/workflows/ must scope strictly
  # to official Ubuntu sources via Dir::Etc::sourcelist + Dir::Etc::sourceparts=-.
  local wf="$REPO/.github/workflows/test.yml"
  local code step_name expected_pkgs block line other other_code
  code=$(grep -vE '^[[:space:]]*#' "$wf")
  [ "$(grep -cE 'apt-get update( |$)' <<<"$code")" -eq 2 ]
  [ "$(grep -cE 'apt-get install( |$)' <<<"$code")" -eq 2 ]

  for step_name in "Install shellcheck + bats + tmux" "Install bats"; do
    case "$step_name" in
      "Install shellcheck + bats + tmux") expected_pkgs="shellcheck bats tmux" ;;
      "Install bats") expected_pkgs="bats" ;;
    esac
    block=$(awk -v s="- name: $step_name" '
      { trimmed = $0; sub(/^[[:space:]]+/, "", trimmed) }
      trimmed == s { in_step=1; next }
      in_step && /^[[:space:]]*- (name|uses):/ { exit }
      in_step && /^  [a-z0-9_-]+:$/ { exit }
      in_step { print }
    ' "$wf" | grep -vE '^[[:space:]]*#')
    [ -n "$block" ]
    grep -qF 'set -euo pipefail' <<<"$block"
    grep -qF 'Dir::Etc::sourcelist=/etc/apt/sources.list.d/ubuntu.sources' <<<"$block"
    grep -qF 'Dir::Etc::sourcelist=/etc/apt/sources.list ' <<<"$block"
    [ "$(grep -cF -- '-o Dir::Etc::sourceparts=-' <<<"$block")" -eq 2 ]
    grep -qF -- '-o APT::Get::List-Cleanup=0' <<<"$block"
    grep -qF -- '--no-install-recommends' <<<"$block"
    grep -qF 'apt-get update' <<<"$block"
    grep -Eq "apt-get install[^&]* ${expected_pkgs}( |$)" <<<"$block"
    while IFS= read -r line; do
      [[ "$line" == *'${apt_opts[@]+"${apt_opts[@]}"}'* ]] || { echo "unscoped apt-get line in $step_name: $line"; false; }
    done < <(grep -E 'apt-get (update|install)( |$)' <<<"$block")
  done

  for other in "$REPO"/.github/workflows/*.yml "$REPO"/.github/workflows/*.yaml; do
    [ -e "$other" ] || continue
    [ "$other" = "$wf" ] && continue
    other_code=$(grep -vE '^[[:space:]]*#' "$other")
    run grep -E 'apt-get (update|install)( |$)' <<<"$other_code"
    [ "$status" -ne 0 ]
  done
}

@test "Dockerfile: pins @anthropic-ai/claude-code to an exact version" {
  # Unpinned, this install floats to latest whenever an earlier layer changes
  # (e.g. an apt edit), silently shipping an unreviewed claude-code — the same
  # failure mode the alphaclaw SHA pin exists to prevent.
  grep -Eq 'npm install -g @anthropic-ai/claude-code@[0-9]+\.[0-9]+\.[0-9]+' "$REPO/Dockerfile"
}

@test "Dockerfile: bakes @circleback/cli at an exact version, on PATH as circleback and cb" {
  # A hand install of the Circleback CLI was lost on every redeploy (GST-2953).
  # Pinned like claude-code so an earlier layer change never floats it to latest.
  grep -Eq 'npm install -g @circleback/cli@[0-9]+\.[0-9]+\.[0-9]+ ' "$REPO/Dockerfile"
  grep -qF 'command -v circleback && command -v cb' "$REPO/Dockerfile"
  grep -Eq 'npm ls -g @circleback/cli@[0-9]+\.[0-9]+\.[0-9]+$' "$REPO/Dockerfile"
  claude=$(grep -n 'npm install -g @anthropic-ai/claude-code@' "$REPO/Dockerfile" | head -1 | cut -d: -f1)
  cb=$(grep -n 'npm install -g @circleback/cli@' "$REPO/Dockerfile" | head -1 | cut -d: -f1)
  app=$(grep -n '^COPY package.json ./$' "$REPO/Dockerfile" | head -1 | cut -d: -f1)
  [ "$claude" -lt "$cb" ]
  [ "$cb" -lt "$app" ]
}

# --- Init + entrypoint --------------------------------------------------------

@test "Dockerfile: uses tini -g as PID 1 (group signaling)" {
  # -g is load-bearing: TERM reaches alphaclaw, tee and any sleep directly
  # from the kernel; start.sh also traps TERM/INT and waits for alphaclaw's
  # graceful shutdown, because tini exits as soon as start.sh does.
  grep -Eq 'ENTRYPOINT \["/usr/bin/tini", "-g", "--"\]' "$REPO/Dockerfile"
}

@test "Dockerfile: CMD boots via start.sh" {
  grep -Eq 'CMD \["/start.sh"\]' "$REPO/Dockerfile"
}

@test "Dockerfile: exposes port 3000" {
  grep -q 'EXPOSE 3000' "$REPO/Dockerfile"
}

@test "Dockerfile: points ALPHACLAW_ROOT_DIR at the persistent disk" {
  grep -q 'ENV ALPHACLAW_ROOT_DIR=/data' "$REPO/Dockerfile"
}

# --- Render blueprint ---------------------------------------------------------

@test "render.yaml: health check is /health" {
  grep -q 'healthCheckPath: /health' "$REPO/render.yaml"
}

@test "render.yaml: mounts a persistent disk at /data" {
  grep -q 'mountPath: /data' "$REPO/render.yaml"
}
