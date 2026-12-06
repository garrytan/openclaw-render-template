#!/usr/bin/env bats
#
# Behavioral harness for start.sh's supervise loop — runs the REAL start.sh on
# the host (no Docker) via its env overrides, with a stub alphaclaw driven by a
# scenario file (one "exitcode sleep" line per invocation) and a stub failure
# server that exits shortly after starting.
#
# Safety: ORPHAN_SWEEP_PATTERN is always overridden with a unique per-test tag
# so the sweep can never touch real host processes, and LOGFILE points into the
# test tmpdir so nothing writes to /data.

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  TAG="supervise-test-$$-${BATS_TEST_NUMBER}-tag"

  # Stub alphaclaw: consumes one scenario line per invocation. The sleep runs
  # backgrounded with a TERM-forwarding trap — a foreground sleep would make
  # bash defer TERM until the sleep finished, orphaning an untagged child
  # that outlives teardown's pkill by up to 300s.
  cat >"$T/stub-alphaclaw" <<'STUB'
#!/bin/bash
n=$(cat "$STUB_DIR/count" 2>/dev/null || echo 0); n=$((n+1)); echo "$n" >"$STUB_DIR/count"
line=$(sed -n "${n}p" "$STUB_DIR/scenario")
[ -z "$line" ] && line="0 300"
code=${line%% *}; slp=${line##* }
sleep "$slp" &
trap 'kill "$!" 2>/dev/null; exit 143' TERM INT
wait "$!"
exit "$code"
STUB
  chmod +x "$T/stub-alphaclaw"

  # Stub failure server: logs its env anchor (flush-confirmed), exits after ~300ms.
  cat >"$T/stub-failure-server.js" <<'STUB'
process.stdout.write("[stub-failure-server] up FAILURE_EPOCH=" + (process.env.FAILURE_EPOCH || "") + "\n", () => {
  setTimeout(() => process.exit(0), 300);
});
STUB

  export STUB_DIR="$T"
  : >"$T/scenario"
  rm -f "$T/count"
}

# Launch the real start.sh with harness-safe env. Extra VAR=val pairs pass
# through. NODE_BIN is absolute because start.sh exports the container PATH,
# which doesn't contain the host's node. fd3 is closed so backgrounded
# descendants can't make bats wait on it.
run_supervisor() {
  env STUB_DIR="$T" \
    ALPHACLAW_BIN="$T/stub-alphaclaw" \
    FAILURE_SERVER="$T/stub-failure-server.js" \
    NODE_BIN="$(command -v node)" \
    LOGFILE="$T/start.log" \
    ETC_ENVIRONMENT="$T/etc-environment" \
    ORPHAN_SWEEP_PATTERN="$TAG" \
    BACKOFF_STEP_SECS=0 SPIN_BRAKE_SECS=0 \
    "$@" \
    bash "$REPO/start.sh" >"$T/stdout.log" 2>&1 3>&- &
  SUP_PID=$!
}

teardown() {
  [ -n "${SUP_PID:-}" ] && kill "$SUP_PID" 2>/dev/null || true
  pkill -f "$T/stub-alphaclaw" 2>/dev/null || true
  pkill -f "$T/stub-failure-server.js" 2>/dev/null || true
  pkill -f "$TAG" 2>/dev/null || true
  # The rescue-survival test leaves a daemonized tmux server behind; its argv
  # contains neither $TAG nor a stub path, so it needs its own kill.
  command -v tmux >/dev/null && tmux -S "$T/rescue.sock" kill-server 2>/dev/null || true
  wait 2>/dev/null || true
}

wait_for_count() { # target timeout_halfsecs
  local target=$1 tries=${2:-20}
  for _ in $(seq 1 "$tries"); do
    [ "$(cat "$T/count" 2>/dev/null || echo 0)" -ge "$target" ] && return 0
    sleep 0.5
  done
  echo "count never reached $target; log follows:" >&2
  cat "$T/start.log" >&2 || true
  return 1
}

wait_for_log() { # pattern timeout_halfsecs
  local pat=$1 tries=${2:-20}
  for _ in $(seq 1 "$tries"); do
    grep -q "$pat" "$T/start.log" 2>/dev/null && return 0
    sleep 0.5
  done
  echo "log never matched: $pat" >&2
  cat "$T/start.log" >&2 || true
  return 1
}

# Create an executable script at $T/<name>. The bash wrapper keeps <name> —
# and thus the sweep tag — in its argv (what pgrep/pkill -f match), and
# forwards TERM to its sleep child so nothing outlives the sweep. (A bare
# foreground `sleep` would be orphaned untagged when the wrapper dies, and
# `exec -a` can't carry the tag either: multi-call coreutils builds rewrite
# argv on exec, erasing it.)
make_tagged_sleeper() { # <name>
  cat >"$T/$1" <<'SLEEPER'
#!/bin/bash
sleep 300 &
trap 'kill "$!" 2>/dev/null; exit 143' TERM INT
wait
SLEEPER
  chmod +x "$T/$1"
}

@test "exit 75 relaunches immediately and never counts as a failure" {
  printf '75 0\n75 0\n0 300\n' >"$T/scenario"
  run_supervisor
  wait_for_count 3 20
  grep -c "intentional restart" "$T/start.log" | grep -q "^2$"
  # run + status: a bare non-final `! grep` is exempt from bats errexit and
  # would assert nothing.
  run grep -q "rapid failure" "$T/start.log"
  [ "$status" -ne 0 ]
  run grep -q "failure-status server" "$T/start.log"
  [ "$status" -ne 0 ]
}

@test "10 consecutive sub-5s exit-75 runs log a possible-loop WARNING" {
  for _ in $(seq 1 11); do printf '75 0\n'; done >"$T/scenario"
  printf '0 300\n' >>"$T/scenario"
  run_supervisor
  wait_for_log "possible exit-75 loop" 30
  ! grep -q "rapid failure" "$T/start.log"
}

@test "a run longer than the rapid window resets the counter (old-alphaclaw restarts)" {
  printf '1 2\n1 2\n1 2\n0 300\n' >"$T/scenario"
  run_supervisor RAPID_WINDOW_SECS=1
  wait_for_count 4 40
  grep -c "counter reset" "$T/start.log" | grep -q "^3$"
  # 3 consecutive non-zero long-run exits → visibility warning, but no failure server
  wait_for_log "consecutive non-zero long-run exits" 10
  ! grep -q "failure-status server" "$T/start.log"
}

@test "5 rapid failures reach the failure server; its exit resets the counter" {
  printf '1 0\n1 0\n1 0\n1 0\n1 0\n0 300\n' >"$T/scenario"
  run_supervisor RAPID_WINDOW_SECS=5
  wait_for_count 6 30
  grep -q "rapid failure 1/5" "$T/start.log"
  grep -q "rapid failure 4/5" "$T/start.log"
  grep -q "threshold reached" "$T/start.log"
  grep -q "\[stub-failure-server\] up FAILURE_EPOCH=" "$T/start.log"
  # env anchor was non-empty when the server ran (run + status: a bare
  # non-final `! grep` is exempt from bats errexit and would assert nothing)
  run grep -q "up FAILURE_EPOCH=$" "$T/start.log"
  [ "$status" -ne 0 ]
  grep -q "failure server exited" "$T/start.log"
}

@test "FAILURE_EPOCH persists across failure-server cycles, clears after a healthy run" {
  {
    for _ in $(seq 1 5); do printf '1 0\n'; done
    for _ in $(seq 1 5); do printf '1 0\n'; done
    printf '0 3\n'
    for _ in $(seq 1 5); do printf '1 0\n'; done
    printf '0 300\n'
  } >"$T/scenario"
  run_supervisor RAPID_WINDOW_SECS=1
  wait_for_count 17 60
  # three threshold entries logged with their epoch
  [ "$(grep -c 'threshold reached' "$T/start.log")" -eq 3 ]
  e1=$(grep "threshold reached" "$T/start.log" | sed -n '1s/.*FAILURE_EPOCH=\([0-9]*\).*/\1/p')
  e2=$(grep "threshold reached" "$T/start.log" | sed -n '2s/.*FAILURE_EPOCH=\([0-9]*\).*/\1/p')
  e3=$(grep "threshold reached" "$T/start.log" | sed -n '3s/.*FAILURE_EPOCH=\([0-9]*\).*/\1/p')
  [ -n "$e1" ] && [ "$e1" = "$e2" ]
  [ "$e3" != "$e1" ]
}

@test "cumulative backoff is capped so the failure page stays reachable" {
  printf '1 0\n1 0\n1 0\n1 0\n1 0\n0 300\n' >"$T/scenario"
  run_supervisor RAPID_WINDOW_SECS=5 BACKOFF_STEP_SECS=1 CUM_BACKOFF_CAP_SECS=2
  wait_for_log "threshold reached" 40
  grep -q "cap 2s" "$T/start.log"
  # backoffs requested 1,2,3,4 but cap 2 → total slept <= 2
  total=$(grep -o "backing off [0-9]*s" "$T/start.log" | grep -o "[0-9]*" | awk '{s+=$1} END {print s+0}')
  [ "${total:-0}" -le 2 ]
}

@test "oversized LOGFILE rotates to .1 at loop top" {
  printf '0 300\n' >"$T/scenario"
  head -c 2048 /dev/zero >"$T/start.log"
  run_supervisor MAX_LOG_BYTES=1000
  wait_for_log "rotated oversized log" 20
  [ -f "$T/start.log.1" ]
}

@test "orphan sweep TERMs stragglers matching ORPHAN_SWEEP_PATTERN" {
  # Dedicated stub: first run spawns a tagged orphan, then exits 1. The stub
  # must not exit until the orphan is visible to pgrep -f: between fork and
  # exec the child still carries the stub's own argv (no tag), and on a slow
  # CI runner the supervisor's sweep pgrep can land in that window, find
  # nothing, and never log "orphan sweep complete".
  make_tagged_sleeper "$TAG-orphan.sh"
  cat >"$T/stub-alphaclaw" <<STUB
#!/bin/bash
n=\$(cat "\$STUB_DIR/count" 2>/dev/null || echo 0); n=\$((n+1)); echo "\$n" >"\$STUB_DIR/count"
if [ "\$n" -eq 1 ]; then
  nohup bash "$T/$TAG-orphan.sh" >/dev/null 2>&1 &
  for _ in \$(seq 1 40); do pgrep -f "$TAG-orphan.sh" >/dev/null 2>&1 && break; sleep 0.1; done
  exit 1
fi
sleep 300 &
trap 'kill "\$!" 2>/dev/null; exit 143' TERM INT
wait "\$!"
STUB
  chmod +x "$T/stub-alphaclaw"
  printf '' >"$T/scenario"
  run_supervisor
  wait_for_log "orphan sweep complete" 20
  sleep 0.5
  ! pgrep -f "$TAG-orphan.sh" >/dev/null
}

@test "tmux-hosted rescue sessions survive an exit-75 restart and the orphan sweep" {
  # Two-tag design: a sweep-tagged decoy MUST die (proves the sweep actually
  # ran) while the tmux session — whose argv matches neither $TAG nor the
  # production default pattern — MUST survive the supervisor's exit-75
  # relaunch path with the SAME pane payload. This is the property alphaclaw's
  # rescue sessions depend on; re-adoption itself is alphaclaw behavior,
  # verified post-deploy, not here.
  command -v tmux >/dev/null || skip "tmux not installed on host"
  # The stub runs INSIDE the supervisor, which exports the container PATH —
  # a Homebrew tmux (/opt/homebrew/bin) isn't on it and would fail silently
  # (the >/dev/null redirect eats "command not found"), so bake the absolute
  # path in at stub-generation time. Same pattern as NODE_BIN.
  TMUX_BIN="$(command -v tmux)"
  SOCK="$T/rescue.sock"
  make_tagged_sleeper "$TAG-decoy.sh"
  cat >"$T/stub-alphaclaw" <<STUB
#!/bin/bash
n=\$(cat "\$STUB_DIR/count" 2>/dev/null || echo 0); n=\$((n+1)); echo "\$n" >"\$STUB_DIR/count"
if [ "\$n" -eq 1 ]; then
  nohup bash "$T/$TAG-decoy.sh" >/dev/null 2>&1 &
  # tmux daemonizes: detach it from bats' fds or the file hangs on fd3/stdout.
  "$TMUX_BIN" -S "$SOCK" new-session -d -s alphaclaw-rescue 'exec sleep 300' </dev/null >/dev/null 2>&1 3>&-
  "$TMUX_BIN" -S "$SOCK" list-panes -t alphaclaw-rescue -F '#{pane_pid}' >"\$STUB_DIR/pane-pid"
  exit 75
fi
sleep 300 &
trap 'kill "\$!" 2>/dev/null; exit 143' TERM INT
wait "\$!"
STUB
  chmod +x "$T/stub-alphaclaw"
  printf '' >"$T/scenario"
  run_supervisor
  wait_for_count 2 20
  wait_for_log "orphan sweep complete" 20
  sleep 0.5
  # the sweep-tagged decoy died... (run + status: a bare non-final `! pgrep`
  # is exempt from bats errexit and would assert nothing)
  run pgrep -f "$TAG-decoy.sh"
  [ "$status" -ne 0 ]
  # ...but the tmux session survived, hosting the same pane process
  tmux -S "$SOCK" has-session -t alphaclaw-rescue
  pane_before=$(cat "$T/pane-pid")
  pane_after=$(tmux -S "$SOCK" list-panes -t alphaclaw-rescue -F '#{pane_pid}')
  [ -n "$pane_before" ]
  [ "$pane_before" = "$pane_after" ]
  kill -0 "$pane_after"
}

@test "invalid numeric env values fall back to defaults with a WARNING" {
  printf '0 300\n' >"$T/scenario"
  run_supervisor RAPID_WINDOW_SECS=bogus
  wait_for_log "invalid RAPID_WINDOW_SECS" 20
  grep -q "using default 60" "$T/start.log"
}

# Graceful stop: tini exits as soon as start.sh exits, so start.sh must wait
# for alphaclaw's own shutdown and keep its last lines in the log.
make_graceful_stub() { # <exit code after TERM> [linger: leave a child holding stdout]
  cat >"$T/graceful-alphaclaw" <<STUB
#!/bin/bash
n=\$(cat "$T/count" 2>/dev/null || echo 0); echo \$((n+1)) >"$T/count"
on_term() { echo "stub: got TERM, shutting down"; [ "$2" = linger ] || kill "\$!"; sleep 1; echo "stub: final line"; exit $1; }
trap on_term TERM
echo "stub: up"
sleep 300 &
wait
STUB
  chmod +x "$T/graceful-alphaclaw"
}

@test "TERM is forwarded to alphaclaw, start.sh waits for its shutdown and exits with its code" {
  make_graceful_stub 0
  run_supervisor ALPHACLAW_BIN="$T/graceful-alphaclaw"
  wait_for_log "stub: up" 20
  kill -TERM "$SUP_PID"
  EC=0; wait "$SUP_PID" || EC=$?
  SUP_PID=""
  [ "$EC" -eq 0 ]
  grep -q "stub: got TERM, shutting down" "$T/start.log"
  grep -q "stub: final line" "$T/start.log"
  grep -q "received SIGTERM; supervisor exiting with code 0" "$T/start.log"
  [ "$(cat "$T/count")" -eq 1 ]
}

@test "a TERM to the whole group (tini -g) reaches alphaclaw exactly once" {
  # Node, like alphaclaw: every delivery runs the handler (bash would coalesce).
  cat >"$T/count-term-alphaclaw" <<STUB
#!$(command -v node)
const fs = require("fs");
process.on("SIGTERM", () => {
  fs.appendFileSync("$T/terms", "TERM\n");
  setTimeout(() => { console.log("stub: final line"); process.exit(0); }, 1000);
});
console.log("stub: up");
setInterval(() => {}, 1000);
STUB
  chmod +x "$T/count-term-alphaclaw"
  env STUB_DIR="$T" ALPHACLAW_BIN="$T/count-term-alphaclaw" \
    FAILURE_SERVER="$T/stub-failure-server.js" NODE_BIN="$(command -v node)" \
    LOGFILE="$T/start.log" ORPHAN_SWEEP_PATTERN="$TAG" \
    BACKOFF_STEP_SECS=0 SPIN_BRAKE_SECS=0 \
    setsid bash "$REPO/start.sh" >"$T/stdout.log" 2>&1 3>&- &
  SUP_PID=$!
  wait_for_log "stub: up" 20
  [ "$(ps -o pgid= -p "$SUP_PID" | tr -d ' ')" = "$SUP_PID" ]
  kill -TERM -- "-$SUP_PID"
  EC=0; wait "$SUP_PID" || EC=$?
  SUP_PID=""
  [ "$EC" -eq 0 ]
  grep -q "stub: final line" "$T/start.log"
  [ "$(wc -l <"$T/terms")" -eq 1 ]
}

@test "start.sh exits with alphaclaw's own code after TERM" {
  make_graceful_stub 3
  run_supervisor ALPHACLAW_BIN="$T/graceful-alphaclaw"
  wait_for_log "stub: up" 20
  kill -TERM "$SUP_PID"
  EC=0; wait "$SUP_PID" || EC=$?
  SUP_PID=""
  [ "$EC" -eq 3 ]
  grep -q "stub: final line" "$T/start.log"
  [ "$(cat "$T/count")" -eq 1 ]
}

@test "TERM during a backoff exits at once without relaunching" {
  printf '1 0\n0 300\n' >"$T/scenario"
  run_supervisor BACKOFF_STEP_SECS=30
  wait_for_log "backing off" 20
  START=$(date +%s)
  kill -TERM "$SUP_PID"
  EC=0; wait "$SUP_PID" || EC=$?
  SUP_PID=""
  [ "$EC" -eq 0 ]
  [ $(( $(date +%s) - START )) -lt 5 ]
  [ "$(cat "$T/count")" -eq 1 ]
}


@test "a descendant still holding alphaclaw's output does not keep start.sh alive" {
  make_graceful_stub 0 linger
  run_supervisor ALPHACLAW_BIN="$T/graceful-alphaclaw"
  wait_for_log "stub: up" 20
  START=$(date +%s)
  kill -TERM "$SUP_PID"
  EC=0; wait "$SUP_PID" || EC=$?
  SUP_PID=""
  [ "$EC" -eq 0 ]
  [ $(( $(date +%s) - START )) -lt 8 ]
  grep -q "stub: final line" "$T/start.log"
}

@test "start.sh exports unified PATH, preserves operator passthrough choices, and writes ETC_ENVIRONMENT safely" {
  cat >"$T/stub-alphaclaw-env" <<'STUB'
#!/bin/bash
printf 'PATH=%s\nRUSTUP_HOME=%s\nCARGO_HOME=%s\nPASS=%s\n' \
  "$PATH" "$RUSTUP_HOME" "$CARGO_HOME" "$ALPHACLAW_GATEWAY_ENV_PASSTHROUGH" >"$CAPTURED_ENV"
echo "env-stub: captured"
sleep 30 &
trap 'kill "$!" 2>/dev/null; exit 143' TERM INT
wait "$!"
STUB
  chmod +x "$T/stub-alphaclaw-env"

  # 1. Operator override omits GH_CONFIG_DIR: start.sh merges only RUSTUP_HOME/CARGO_HOME
  # and updates ETC_ENVIRONMENT in place without dropping unrelated keys.
  printf 'KEEP_ME=1\nRUSTUP_HOME=/stale/rustup\n' >"$T/etc-environment"
  run_supervisor \
    ALPHACLAW_BIN="$T/stub-alphaclaw-env" \
    CAPTURED_ENV="$T/captured-env" \
    ALPHACLAW_GATEWAY_ENV_PASSTHROUGH="CUSTOM_KEY RUSTUP_HOME" \
    RUSTUP_HOME="" \
    CARGO_HOME=""
  wait_for_log "env-stub: captured" 20
  kill -TERM "$SUP_PID"
  wait "$SUP_PID" || true
  SUP_PID=""
  grep -qxF 'PATH=/app/node_modules/.bin:/usr/local/sbin:/usr/local/bin:/usr/local/cargo/bin:/usr/sbin:/usr/bin:/sbin:/bin' "$T/captured-env"
  grep -qxF 'RUSTUP_HOME=/usr/local/rustup' "$T/captured-env"
  grep -qxF 'CARGO_HOME=/usr/local/cargo' "$T/captured-env"
  grep -qxF 'PASS=CUSTOM_KEY RUSTUP_HOME,CARGO_HOME' "$T/captured-env"
  grep -qxF 'KEEP_ME=1' "$T/etc-environment"
  grep -qxF 'RUSTUP_HOME=/usr/local/rustup' "$T/etc-environment"
  grep -qxF 'CARGO_HOME=/usr/local/cargo' "$T/etc-environment"
  grep -qxF 'TMPDIR=/data/tmp' "$T/etc-environment"
  run grep -qF '/stale/rustup' "$T/etc-environment"
  [ "$status" -ne 0 ]

  # 2. Unset ALPHACLAW_GATEWAY_ENV_PASSTHROUGH restores the image default (all three keys).
  rm -f "$T/start.log" "$T/captured-env"
  unset ALPHACLAW_GATEWAY_ENV_PASSTHROUGH
  run_supervisor \
    ALPHACLAW_BIN="$T/stub-alphaclaw-env" \
    CAPTURED_ENV="$T/captured-env"
  wait_for_log "env-stub: captured" 20
  kill -TERM "$SUP_PID"
  wait "$SUP_PID" || true
  SUP_PID=""
  grep -qxF 'PASS=GH_CONFIG_DIR,RUSTUP_HOME,CARGO_HOME' "$T/captured-env"

  # 3. Explicitly empty ALPHACLAW_GATEWAY_ENV_PASSTHROUGH drops GH_CONFIG_DIR while keeping Rust homes.
  rm -f "$T/start.log" "$T/captured-env"
  run_supervisor \
    ALPHACLAW_BIN="$T/stub-alphaclaw-env" \
    CAPTURED_ENV="$T/captured-env" \
    ALPHACLAW_GATEWAY_ENV_PASSTHROUGH=""
  wait_for_log "env-stub: captured" 20
  kill -TERM "$SUP_PID"
  wait "$SUP_PID" || true
  SUP_PID=""
  grep -qxF 'PASS=RUSTUP_HOME,CARGO_HOME' "$T/captured-env"
}
