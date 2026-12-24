#!/usr/bin/env bats
#
# Contract tests for the baked tools (Caddy, Tailscale, Bun, monolith, the
# PostgreSQL client, git-lfs, jq + support packages). Static assertions that
# lock in the pin manifest (baked-tools.env), the Dockerfile stage layout and
# layer order, the "verify every download / never ARG / never start a daemon"
# rules, the allowlist .dockerignore, and the doc invariants CLAUDE.md
# documents under "Baked tools". Runs in `npm test` (no Docker); the
# behavioral counterpart is tests/e2e/tools.bats.
#
# Negative checks use `run` + status: a bare non-final `! cmd` is exempt from
# bats errexit and asserts nothing.
#
# shellcheck disable=SC2016,SC1003  # single-quoted Dockerfile/grep literals (incl. trailing backslashes) are intentional

# Command-position launch of a daemon or tailnet: line start (with optional
# RUN), after ; & | ( {, or after exec/nohup/setsid/then/do/else/timeout N,
# optionally via a full path. Argument positions such as
# `install -m 0755 tailscaled …` or `test -x …/tailscaled` do not match.
# The static guard catches straightforward additions; the runtime property is
# proven by the e2e process checks.
DAEMON_ERE='(^[[:space:]]*(RUN[[:space:]]+)?|[;&|({][[:space:]]*|(exec|nohup|setsid|then|do|else|timeout[[:space:]]+[0-9smh.]+)[[:space:]]+)(/[^[:space:]]*/)?(tailscaled|tailscale[[:space:]]+(up|serve|funnel|set|login)|caddy[[:space:]]+(run|start|reverse-proxy|file-server))([[:space:];&|)]|$)'
# Command-position curl (a flagless `curl URL` counts; `apt-get install … curl` does not).
CURL_CMD_ERE='(^[[:space:]]*(RUN[[:space:]]+)?|[;&|({][[:space:]]*|(exec|nohup|then|do|else)[[:space:]]+)curl([[:space:]]|$)'

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  DF="$REPO/Dockerfile"
  ENVF="$REPO/baked-tools.env"
  IGN="$REPO/.dockerignore"
  DF_CODE="$(grep -vE '^[[:space:]]*#' "$DF")"
}

# Text of a named stage: from its `FROM … AS <name>` line up to the next FROM.
stage_text() {
  awk -v name="$1" '/^FROM /{ inst = ($0 ~ (" AS " name "$")) } inst' "$DF"
}
# Text of the final (unnamed) stage.
final_text() {
  awk '/^FROM /{ inst = ($0 !~ / AS /) } inst' "$DF"
}
# Line number of the first Dockerfile line matching an ERE.
line_of() {
  grep -nE -- "$1" "$DF" | head -1 | cut -d: -f1
}
env_value() { sed -nE "s/^$1=(.*)$/\1/p" "$ENVF"; }

# --- baked-tools.env: the pin manifest ----------------------------------------

@test "baked-tools.env: only comments, blank lines, and KEY=value lines" {
  run grep -vE '^(#|$|[A-Z][A-Z0-9_]*=[^[:space:]]+$)' "$ENVF"
  [ "$status" -ne 0 ]
}

@test "baked-tools.env: every *_VERSION is a concrete release, never latest" {
  n=0
  while IFS='=' read -r k v; do
    [[ "$v" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "$k=$v is not a concrete x.y.z version"; false; }
    n=$((n + 1))
  done < <(grep -E '^[A-Z0-9_]+_VERSION=' "$ENVF")
  [ "$n" -ge 4 ]
  run grep -i latest "$ENVF"
  [ "$status" -ne 0 ]
}

@test "baked-tools.env: checksums, the monolith rev and PG_MAJOR have the right shape" {
  while IFS='=' read -r k v; do
    [[ "$v" =~ ^[0-9a-f]{64}$ ]] || { echo "$k is not 64 hex"; false; }
  done < <(grep -E '^[A-Z0-9_]+_SHA256_[A-Z0-9]+=' "$ENVF")
  while IFS='=' read -r k v; do
    [[ "$v" =~ ^[0-9a-f]{128}$ ]] || { echo "$k is not 128 hex"; false; }
  done < <(grep -E '^[A-Z0-9_]+_SHA512_[A-Z0-9]+=' "$ENVF")
  [ "$(grep -cE '^[A-Z0-9_]+_SHA256_' "$ENVF")" -ge 4 ]
  [ "$(grep -cE '^[A-Z0-9_]+_SHA512_' "$ENVF")" -ge 2 ]
  [[ "$(env_value MONOLITH_REV)" =~ ^[0-9a-f]{40}$ ]]
  [[ "$(env_value PG_MAJOR)" =~ ^[0-9]+$ ]]
  [[ "$(env_value KICAD_MAJOR)" =~ ^[0-9]+$ ]]
}

@test "baked-tools.env: every key is consumed by the Dockerfile (no dead configuration)" {
  while IFS='=' read -r k _; do
    grep -Eq "\\\$\{?${k}([^A-Z0-9_]|\}|$)" "$DF" || { echo "$k is defined but never used"; false; }
  done < <(grep -E '^[A-Z][A-Z0-9_]*=' "$ENVF")
}

# --- Dockerfile stages ----------------------------------------------------------

@test "Dockerfile: stages pins, tools, rust-toolchain, monolith-build + a final stage on one digest-pinned node base" {
  node_base=$(sed -nE 's/^FROM (node:[^ ]+)$/\1/p' "$DF")
  [[ "$node_base" =~ ^node:24\.[0-9]+\.[0-9]+-bookworm-slim@sha256:[0-9a-f]{64}$ ]]
  grep -qxF "FROM $node_base AS pins" "$DF"
  grep -qxF "FROM $node_base AS tools" "$DF"
  grep -qE '^FROM rust:[0-9]+\.[0-9]+\.[0-9]+-slim-bookworm@sha256:[0-9a-f]{64} AS rust-toolchain$' "$DF"
  grep -qxF 'FROM rust-toolchain AS monolith-build' "$DF"
  grep -qxF "FROM $node_base AS cad-venv" "$DF"
  grep -qxF "FROM $node_base AS blender" "$DF"
  grep -qE '^FROM ghcr.io/astral-sh/uv:[0-9]+.[0-9]+.[0-9]+@sha256:[0-9a-f]{64} AS uv-bin$' "$DF"
  grep -qxF "FROM $node_base AS hw-sim" "$DF"
  [ "$(grep -c '^FROM node:' "$DF")" -eq 6 ]
  [ "$(grep -c '^FROM ' "$DF")" -eq 9 ]
  # Node 24 is the runtime: no other base sneaks in. The patch, the Debian
  # release and the digest are pinned: a cached floating tag can hold an older
  # Node, and a move to a newer Debian would rename the t64 library packages.
  run grep -E '^FROM (node:(1[0-9]|2[0-35-9]|[3-9][0-9])|debian|ubuntu|alpine)' "$DF"
  [ "$status" -ne 0 ]
}

@test "Dockerfile: the pinned node base is not below the engines.node floor" {
  node_ver=$(sed -nE 's/^FROM node:([0-9.]+)-bookworm-slim@sha256:[0-9a-f]+$/\1/p' "$DF")
  floor=$(node -p 'require(process.argv[1]).engines.node.match(/>=(24\.\d+\.\d+) <25/)[1]' "$REPO/package.json")
  [ -n "$node_ver" ]
  [ -n "$floor" ]
  [ "$(printf '%s\n' "$floor" "$node_ver" | sort -V | head -1)" = "$floor" ]
}

@test "Dockerfile: every stage consumes the pin manifest (whole or split) instead of hardcoding versions" {
  stage_text pins | grep -qF 'COPY baked-tools.env /baked-tools.env'
  stage_text pins | grep -qF "grep '^MONOLITH_' /baked-tools.env > /monolith.env"
  stage_text pins | grep -qF "grep '^PG_MAJOR=' /baked-tools.env > /pg.env"
  stage_text pins | grep -qF "grep '^KICAD_MAJOR=' /baked-tools.env > /kicad.env"
  stage_text pins | grep -qF "grep -E '^(CADQUERY|TRIMESH|NUMPY)_VERSION=' /baked-tools.env > /cad.env"
  stage_text pins | grep -qF "grep '^BLENDER_' /baked-tools.env > /blender.env"
  stage_text pins | grep -qF "grep -E '^(UV|ATOPILE|SCIKIT_RF)_VERSION=' /baked-tools.env > /hw-sim.env"
  stage_text tools | grep -qF 'COPY baked-tools.env /opt/baked-tools.env'
  stage_text tools | grep -qF '. /opt/baked-tools.env;'
  stage_text tools | grep -qF 'install -m 0644 /opt/baked-tools.env /out/etc/baked-tools.env'
  stage_text monolith-build | grep -qF 'COPY --from=pins /monolith.env /monolith.env'
  stage_text monolith-build | grep -qF '. /monolith.env;'
  stage_text cad-venv | grep -qF 'COPY --from=pins /cad.env /cad.env'
  stage_text cad-venv | grep -qF '. /cad.env;'
  stage_text blender | grep -qF 'COPY --from=pins /blender.env /blender.env'
  stage_text blender | grep -qF '. /blender.env;'
  stage_text hw-sim | grep -qF 'COPY --from=pins /hw-sim.env /hw-sim.env'
  stage_text hw-sim | grep -qF '. /hw-sim.env;'
  final_text | grep -qF 'COPY --from=pins /pg.env /opt/pg.env'
  final_text | grep -qF '. /opt/pg.env;'
  final_text | grep -qF 'COPY --from=pins /kicad.env /opt/kicad.env'
  final_text | grep -qF '. /opt/kicad.env;'
  final_text | grep -qF '. /etc/baked-tools.env;'
}

@test "Dockerfile: monolith is built from the pinned git rev with --locked" {
  stage_text monolith-build | grep -qF 'cargo install --git https://github.com/Y2Z/monolith --rev "$MONOLITH_REV" --locked'
  stage_text monolith-build | grep -qF '= "monolith ${MONOLITH_VERSION}"'
}

@test "Dockerfile: the arch switch covers amd64 + arm64 and fails loudly otherwise" {
  stage_text tools | grep -qE '^[[:space:]]*amd64\) '
  stage_text tools | grep -qE '^[[:space:]]*arm64\) '
  stage_text tools | grep -qE '^[[:space:]]*\*\) echo "unsupported architecture: \$arch" >&2; exit 1 ;;'
}

@test "Dockerfile: every new RUN opens with set -eu (dash has no pipefail)" {
  # Join continuation lines, then: any RUN whose body relies on set -e — `;`
  # separators, pipelines, or $(…) captures — must open with set -eu. Plain
  # &&-chains (the pre-existing apt/npm/shim/chmod/mkdir RUNs) abort on their own.
  needs_set_eu() { grep -qE '[;|]|\$\(' <<<"$1"; }
  needs_set_eu 'RUN echo a; echo b'                       # controls
  needs_set_eu 'RUN x | y'
  needs_set_eu 'RUN v=$(cmd)'
  run needs_set_eu 'RUN apt-get update && apt-get install -y foo && rm -rf /var/lib/apt/lists/*'
  [ "$status" -ne 0 ]
  joined=$(sed -e ':a' -e '/\\$/N; s/\\\n//; ta' "$DF")
  n=0
  while IFS= read -r line; do
    if needs_set_eu "$line"; then
      n=$((n + 1))
      [[ "$line" == "RUN set -eu; "* ]] || { echo "RUN relies on set -e but does not open with it: ${line:0:80}"; false; }
    fi
  done < <(grep '^RUN ' <<<"$joined")
  [ "$n" -eq 10 ]
}

@test "Dockerfile: the final smoke compares every baked tool against the shipped manifest" {
  final=$(final_text)
  grep -qF '= "v${CADDY_VERSION}"' <<<"$final"
  grep -qF '= "${TAILSCALE_VERSION}"' <<<"$final"
  grep -qF 'test -x /usr/local/bin/tailscaled' <<<"$final"
  grep -qF "test \"\$(stat -c '%a' /etc/tailscale/syspolicy.json)\" = \"644\"" <<<"$final"
  grep -qF 'p.InstallUpdates !== "never"' <<<"$final"
  grep -qF 'test "$(bun --version)" = "${BUN_VERSION}"' <<<"$final"
  grep -qF 'test "$(bunx --version)" = "${BUN_VERSION}"' <<<"$final"
  grep -qF 'test "$(monolith --version)" = "monolith ${MONOLITH_VERSION}"' <<<"$final"
  grep -qF 'test "$(ngrok version)" = "ngrok version ${NGROK_VERSION}"' <<<"$final"
  grep -qF "test \"\$(gh --version | head -n1 | cut -d' ' -f3)\" = \"\${GH_VERSION}\"" <<<"$final"
  grep -qF "test \"\$(rustc --version | cut -d' ' -f2)\" = \"\${RUST_VERSION}\"" <<<"$final"
  grep -qF "test \"\$(cargo --version | cut -d' ' -f2)\" = \"\${RUST_VERSION}\"" <<<"$final"
  grep -qF 'rustc "$scratch/main.rs" -o "$scratch/hello"' <<<"$final"
  grep -qF "rustup target list --installed | grep -qx 'aarch64-unknown-linux-gnu'" <<<"$final"
  grep -qF 'cargo build --offline --quiet --target aarch64-unknown-linux-gnu' <<<"$final"
  grep -qF 'CADQUERY_VERSION="$CADQUERY_VERSION"' <<<"$final"
  grep -qF 'TRIMESH_VERSION="$TRIMESH_VERSION"' <<<"$final"
  grep -qF 'NUMPY_VERSION="$NUMPY_VERSION"' <<<"$final"
  grep -qF 'kicad-cli --version | grep -qE "^${KICAD_MAJOR}\."' <<<"$final"
  grep -qF 'Blender ${BLENDER_VERSION}' <<<"$final"
  grep -qF 'ato, version ${ATOPILE_VERSION}' <<<"$final"
  grep -qF 'SCIKIT_RF_VERSION="$SCIKIT_RF_VERSION"' <<<"$final"
}

@test "Dockerfile: the header diagram names every package the apt/PGDG RUN installs" {
  # The header comment is the documented pipeline diagram ("keep in sync").
  header=$(awk '/^FROM /{exit} {print}' "$DF" | awk '/final \(node:<pinned digest>\)/{f=1} f')
  [ -n "$header" ]
  pkgs=$(final_text | grep -oE 'apt-get install -y --no-install-recommends ca-certificates[^;&]*' | head -1 | sed 's/.*--no-install-recommends //')
  [ "$(wc -w <<<"$pkgs")" -ge 5 ]
  [ -n "$pkgs" ]
  for p in $pkgs; do
    grep -qw -- "$p" <<<"$header" || { echo "header diagram omits package $p"; false; }
  done
}

@test "Dockerfile: declares no ARG (Render turns every service env var into a --build-arg)" {
  run grep -E '^[[:space:]]*ARG[[:space:]]' "$DF"
  [ "$status" -ne 0 ]
}

@test "Dockerfile: no 'latest' anywhere outside comments" {
  run grep -i latest <<<"$DF_CODE"
  [ "$status" -ne 0 ]
}

# --- Layer order (load-bearing for cache behavior) ------------------------------

@test "Dockerfile: apt/PGDG layer sits above the npm layers; tool COPYs sit below npm and above the script COPYs" {
  apt1=$(line_of '^RUN apt-get update && apt-get install -y git curl')
  pgdg=$(line_of 'postgresql-client-\$\{PG_MAJOR\}')
  claude=$(line_of 'npm install -g @anthropic-ai/claude-code')
  cb=$(line_of 'npm install -g @circleback/cli')
  crustup=$(line_of '^COPY --from=rust-toolchain /usr/local/rustup /usr/local/rustup$')
  ccargo=$(line_of '^COPY --from=rust-toolchain /usr/local/cargo /usr/local/cargo$')
  ccad=$(line_of '^COPY --from=cad-venv /usr/local/cad-venv /usr/local/cad-venv$')
  cblender_opt=$(line_of '^COPY --from=blender /out/opt/ /opt/$')
  cblender_bin=$(line_of '^COPY --from=blender /out/usr/local/bin/ /usr/local/bin/$')
  chwsim_py=$(line_of '^COPY --from=hw-sim /opt/uv-python /opt/uv-python$')
  chwsim_tools=$(line_of '^COPY --from=hw-sim /opt/uv-tools /opt/uv-tools$')
  chwsim_venv=$(line_of '^COPY --from=hw-sim /opt/ghw-venv-sim /opt/ghw-venv-sim$')
  chwsim_bin=$(line_of '^COPY --from=hw-sim /out/usr/local/bin/ /usr/local/bin/$')
  apppkg=$(line_of '^COPY package\.json \./$')
  shim=$(line_of '/usr/bin/claude --version')
  ctools=$(line_of '^COPY --from=tools /out/usr/local/bin/ /usr/local/bin/$')
  cenv=$(line_of '^COPY --from=tools /out/etc/baked-tools.env /etc/baked-tools.env$')
  ctspolicy=$(line_of '^COPY --from=tools /out/etc/tailscale/syspolicy\.json /etc/tailscale/syspolicy\.json$')
  cmono=$(line_of '^COPY --from=monolith-build /opt/monolith/bin/monolith /usr/local/bin/monolith$')
  start=$(line_of '^COPY start.sh /start.sh$')
  tmpdir=$(line_of '^ENV TMPDIR=/data/tmp$')
  mkd=$(line_of '^RUN mkdir -p /data/tmp')
  for v in apt1 pgdg claude cb crustup ccargo ccad cblender_opt cblender_bin chwsim_py chwsim_tools chwsim_venv chwsim_bin apppkg shim ctools cenv ctspolicy cmono start tmpdir mkd; do
    [ -n "${!v}" ] || { echo "missing anchor: $v"; false; }
  done
  [ "$apt1" -lt "$pgdg" ]
  [ "$pgdg" -lt "$claude" ]
  [ "$claude" -lt "$cb" ]
  [ "$cb" -lt "$crustup" ]
  [ "$crustup" -lt "$ccargo" ]
  [ "$ccargo" -lt "$ccad" ]
  [ "$ccad" -lt "$cblender_opt" ]
  [ "$cblender_opt" -lt "$cblender_bin" ]
  [ "$cblender_bin" -lt "$chwsim_py" ]
  [ "$chwsim_py" -lt "$chwsim_tools" ]
  [ "$chwsim_tools" -lt "$chwsim_venv" ]
  [ "$chwsim_venv" -lt "$chwsim_bin" ]
  [ "$chwsim_bin" -lt "$apppkg" ]
  [ "$apppkg" -lt "$shim" ]
  [ "$shim" -lt "$ctools" ]
  [ "$shim" -lt "$ctspolicy" ]
  [ "$shim" -lt "$cmono" ]
  [ "$ctools" -lt "$start" ]
  [ "$cenv" -lt "$start" ]
  [ "$ctspolicy" -lt "$start" ]
  [ "$cmono" -lt "$start" ]
  [ "$start" -lt "$tmpdir" ]
  [ "$tmpdir" -lt "$mkd" ]
}

# --- Downloads and signatures ---------------------------------------------------

@test "Dockerfile: every artifact download in the tools stage is checksum-verified" {
  code=$(stage_text tools | grep -vE '^[[:space:]]*#')
  [ "$(grep -c 'dl "https://' <<<"$code")" -eq 5 ]
  [ "$(grep -Ec 'sha(256|512)sum -c -' <<<"$code")" -eq 5 ]
  # the only command-position curl in the stage is the dl() definition itself
  [ "$(grep -Ec "$CURL_CMD_ERE" <<<"$code")" -eq 1 ]
}

@test "Dockerfile: the final stage fetches exactly one thing over curl — the PGDG signing key" {
  code=$(final_text | grep -vE '^[[:space:]]*#')
  [ "$(grep -Ec "$CURL_CMD_ERE" <<<"$code")" -eq 1 ]
  grep -E "$CURL_CMD_ERE" <<<"$code" | grep -qF 'https://www.postgresql.org/media/keys/ACCC4CF8.asc'
}

@test "Dockerfile: every curl retries and writes to a file; nothing is piped into a shell" {
  [ "$(grep -Ec "$CURL_CMD_ERE" <<<"$DF_CODE")" -eq 3 ]
  while IFS= read -r line; do
    grep -qE -- '--retry [0-9]+' <<<"$line"
    grep -qF -- '--retry-all-errors' <<<"$line"
    grep -qE -- ' -o ' <<<"$line"
  done < <(grep -E "$CURL_CMD_ERE" <<<"$DF_CODE")
  # controls: the guard sees a flagless curl in command position, not the apt package list
  grep -qE "$CURL_CMD_ERE" <<<'    curl https://example.invalid/x.tgz; \\'
  run grep -E "$CURL_CMD_ERE" <<<'RUN apt-get update && apt-get install -y git curl procps'
  [ "$status" -ne 0 ]
  run grep -E '\|[[:space:]]*(sudo[[:space:]]+)?(ba)?sh([[:space:]]|$)' <<<"$DF_CODE"
  [ "$status" -ne 0 ]
}

@test "Dockerfile: PGDG key is pinned by fingerprint (exactly one primary key) before apt trusts it" {
  final=$(final_text | grep -vE '^[[:space:]]*#')
  grep -qF 'B97B0AFCAA1A47F044F244A07FCC7D46ACCC4CF8' <<<"$final"
  grep -qF -- '--show-keys --with-colons' <<<"$final"
  grep -qF '$1=="pub"' <<<"$final"
  grep -qF -- '-eq 1' <<<"$final"
  grep -qF '$1=="fpr"' <<<"$final"
  grep -qF 'signed-by=/usr/share/keyrings/postgresql-archive-keyring.asc' <<<"$final"
  grep -qF 'apt-get purge -y --auto-remove gpg' <<<"$final"
}

@test "Dockerfile: installs only the PostgreSQL CLIENT of the pinned major, never the server" {
  grep -qF 'apt-get install -y --no-install-recommends "postgresql-client-${PG_MAJOR}"' "$DF"
  grep -qF 'test -x "/usr/lib/postgresql/${PG_MAJOR}/bin/psql"' "$DF"
  run grep -E 'postgresql-(server|[0-9]+|\$\{?PG_MAJOR)' <<<"$DF_CODE"
  [ "$status" -ne 0 ]
  # the major lives in baked-tools.env only — never hardcoded in the Dockerfile
  run grep -E 'postgresql(-client)?-1[0-9]|/postgresql/1[0-9]/' <<<"$DF_CODE"
  [ "$status" -ne 0 ]
}

@test "Dockerfile: never weakens apt signature checking" {
  run grep -E 'trusted=yes|--allow-unauthenticated|AllowInsecureRepositories|--allow-insecure-repositories|apt-key' <<<"$DF_CODE"
  [ "$status" -ne 0 ]
}

# --- Installing must not enable services -----------------------------------------

@test "Dockerfile + start.sh: never launch tailscaled/caddy or bring a tailnet up" {
  code=$(grep -vhE '^[[:space:]]*#' "$DF" "$REPO/start.sh")
  run grep -E "$DAEMON_ERE" <<<"$code"
  [ "$status" -ne 0 ]
  # positive controls: the guard must catch the obvious ways to start something
  grep -qE "$DAEMON_ERE" <<<'nohup tailscaled &'
  grep -qE "$DAEMON_ERE" <<<'tailscale up --authkey=x'
  grep -qE "$DAEMON_ERE" <<<'RUN caddy run --config /data/Caddyfile'
  grep -qE "$DAEMON_ERE" <<<'exec caddy start'
  grep -qE "$DAEMON_ERE" <<<'    tailscaled --tun=userspace-networking --state=/data/ts.state &'
  grep -qE "$DAEMON_ERE" <<<'foo && tailscaled'
  grep -qE "$DAEMON_ERE" <<<'/usr/local/bin/tailscaled --state=/data/x &'
  grep -qE "$DAEMON_ERE" <<<'if true; then tailscaled; fi'
  grep -qE "$DAEMON_ERE" <<<'timeout 30 caddy run'
  grep -qE "$DAEMON_ERE" <<<'RUN /usr/local/bin/tailscale up --authkey=x'
  # negative controls: presence checks and argument positions are legitimate
  run grep -E "$DAEMON_ERE" <<<'    install -m 0755 tailscaled /out/usr/local/bin/tailscaled; \'
  [ "$status" -ne 0 ]
  run grep -E "$DAEMON_ERE" <<<'    test -x /usr/local/bin/tailscaled; \'
  [ "$status" -ne 0 ]
  run grep -E "$DAEMON_ERE" <<<'    test "$(tailscale version | head -n1)" = "${TAILSCALE_VERSION}"; \'
  [ "$status" -ne 0 ]
}

@test "Dockerfile: exposes only 3000, boots via tini -g + start.sh, copies only allowlisted files" {
  [ "$(grep -c '^EXPOSE ' "$DF")" -eq 1 ]
  grep -qxF 'EXPOSE 3000' "$DF"
  grep -qxF 'ENTRYPOINT ["/usr/bin/tini", "-g", "--"]' "$DF"
  grep -qxF 'CMD ["/start.sh"]' "$DF"
  run grep -E '^ADD ' "$DF"
  [ "$status" -ne 0 ]
  run grep -E '^COPY (\./?|\.\.|\*)' "$DF"
  [ "$status" -ne 0 ]
  while read -r src; do
    case "$src" in
      package.json|start.sh|failure-server.js|baked-tools.env|cad-requirements.txt|sim-requirements.txt|debug-start.sh) ;;
      *) echo "unexpected COPY source: $src"; false ;;
    esac
  done < <(grep '^COPY ' "$DF" | grep -v -- '--from=' | awk '{print $2}')
}

@test ".dockerignore: is an allowlist that matches the Dockerfile's COPY sources exactly" {
  first=$(grep -vE '^[[:space:]]*(#|$)' "$IGN" | head -1)
  [ "$first" = '*' ]
  expected=$( { grep '^COPY ' "$DF" | grep -v -- '--from=' | awk '{print $2}'; echo debug-start.sh; } | sort -u)
  actual=$(grep -E '^!' "$IGN" | sed 's/^!//' | sort -u)
  [ "$expected" = "$actual" ]
  # nothing but `*`, `!` exceptions, comments and blanks
  run grep -vE '^[[:space:]]*(#|$|!|\*$)' "$IGN"
  [ "$status" -ne 0 ]
}

@test "render.yaml: no dockerCommand override (the runtime contract lives in the Dockerfile)" {
  run grep -E '^[[:space:]]*dockerCommand:' "$REPO/render.yaml"
  [ "$status" -ne 0 ]
}

@test "Dockerfile: installs the git-lfs filter system-wide (recorded decision)" {
  grep -qF 'git lfs install --system --skip-repo' "$DF"
}

@test "CI workflow: every job is bounded by timeout-minutes" {
  wf="$REPO/.github/workflows/test.yml"
  jobs=$(awk '/^jobs:/{j=1; next} j && /^  [a-z0-9_-]+:$/' "$wf" | wc -l)
  [ "$jobs" -ge 2 ]
  [ "$(grep -cE '^    timeout-minutes: [0-9]+$' "$wf")" -eq "$jobs" ]
}

@test "docs: AGENTS.md and CLAUDE.md are identical" {
  cmp -s "$REPO/AGENTS.md" "$REPO/CLAUDE.md"
}

@test "Dockerfile: tesseract-ocr and tesseract-ocr-eng are baked with poppler-utils and smoked at build" {
  final=$(final_text)
  pkgs=$(grep -oE 'apt-get install -y --no-install-recommends ca-certificates[^;&]*' <<<"$final" | head -1)
  for p in poppler-utils tesseract-ocr tesseract-ocr-eng; do
    grep -qw -- "$p" <<<"$pkgs" || { echo "support apt RUN omits $p"; false; }
  done
  grep -qF 'pdftotext -v; pdfinfo -v; pdftoppm -v; \' <<<"$final"
  grep -qF 'tesseract --version; tesseract --list-langs | grep -qx eng; \' <<<"$final"
  [ "$(line_of 'poppler-utils tesseract-ocr tesseract-ocr-eng ')" -lt "$(line_of '^RUN npm install -g @anthropic-ai/claude-code@')" ]
}

@test "Dockerfile: djvulibre-bin is baked in its own layer below the large layers and checked at build" {
  # A hand install vanished on every redeploy, and the DjVu-to-PDF job needs ddjvu.
  djvu=$(line_of '^RUN apt-get update && apt-get install -y --no-install-recommends djvulibre-bin && ')
  [ -n "$djvu" ]
  for b in ddjvu djvused djvutxt; do
    sed -n "${djvu}p" "$DF" | grep -qE "&& command -v $b( |$)" || { echo "build check omits $b"; false; }
  done
  [ "$(line_of '^COPY --from=monolith-build ')" -lt "$djvu" ]
  [ "$djvu" -lt "$(line_of '^COPY start.sh /start.sh$')" ]
}

@test "Dockerfile: ffmpeg is baked in the support apt RUN and smoked at build" {
  # Wintermute's audio and video jobs shell out to ffmpeg/ffprobe; a hand install
  # vanished on every redeploy (2026-11-09: the outdoor audio pull failed for hours).
  final=$(final_text)
  grep -qE '^[[:space:]]*apt-get install -y --no-install-recommends ca-certificates openssl gpg .* ffmpeg( [^;]*)?; \\$' <<<"$final"
  grep -qF 'ffmpeg -hide_banner -version; ffprobe -hide_banner -version;' <<<"$final"
  grep -qF '| grep -qx mp3;' <<<"$final"
  # above the npm layers, like the rest of the support packages
  [ "$(line_of 'fonts-noto-cjk ffmpeg ')" -lt "$(line_of '^RUN npm install -g @anthropic-ai/claude-code@')" ]
}

@test "Dockerfile: the agent's archive, search, database and image tools are baked and smoked" {
  # Hand installs the agent kept needing back after every redeploy (GST-2069).
  final=$(final_text)
  pkgs=$(grep -oE 'apt-get install -y --no-install-recommends ca-certificates[^;&]*' <<<"$final" | head -1)
  for p in zstd unzip zip xz-utils sqlite3 ripgrep imagemagick; do
    grep -qw -- "$p" <<<"$pkgs" || { echo "support apt RUN omits $p"; false; }
  done
  grep -qF 'zstd -V; unzip -v >/dev/null; zip -v >/dev/null; xz -V; sqlite3 -version; rg --version; convert -version; \' <<<"$final"
  [ "$(line_of 'sqlite3 ripgrep imagemagick ')" -lt "$(line_of '^RUN npm install -g @anthropic-ai/claude-code@')" ]
}

@test "Dockerfile: Chrome's runtime libraries are named explicitly and checked at build" {
  # A Playwright Chrome on /data fails ldd after a redeploy without these; naming
  # them keeps a change in what ffmpeg pulls in from dropping one.
  final=$(final_text)
  libs="libatk1.0-0 libatk-bridge2.0-0 libcups2 libxcomposite1 libxdamage1 libatspi2.0-0 libnss3 libnspr4 libgbm1 libxkbcommon0 libxrandr2 libasound2 libpango-1.0-0 libcairo2"
  pkgs=$(grep -oE 'apt-get install -y --no-install-recommends ca-certificates[^;&]*' <<<"$final" | head -1)
  for p in $libs; do
    grep -qF -- " $p" <<<"$pkgs" || { echo "support apt RUN omits $p"; false; }
  done
  grep -qF "dpkg-query -W $libs; \\" <<<"$final"
}

@test "Dockerfile: ngrok is downloaded from its versioned release and checksum-verified" {
  tools=$(stage_text tools)
  grep -qF 'dl "https://bin.equinox.io/a/${ngrok_asset}/ngrok-v3-${NGROK_VERSION}-linux-${arch}.tar.gz" ngrok.tgz;' <<<"$tools"
  grep -qF 'echo "${ngrok_sha}  ngrok.tgz" | sha256sum -c -;' <<<"$tools"
  grep -qF 'install -m 0755 ngrok /out/usr/local/bin/ngrok;' <<<"$tools"
  # the floating "stable" channel URL would break the build at every ngrok release
  run grep -E 'ngrok-v3-stable' <<<"$DF_CODE"
  [ "$status" -ne 0 ]
}

@test "Dockerfile: Tailscale is pinned, checksum-verified, and disables auto-updates via /etc/tailscale/syspolicy.json" {
  ts_ver=$(env_value TAILSCALE_VERSION)
  [ -n "$ts_ver" ]
  tools=$(stage_text tools)
  grep -qF 'ts_sha="$TAILSCALE_SHA256_AMD64"' <<<"$tools"
  grep -qF 'ts_sha="$TAILSCALE_SHA256_ARM64"' <<<"$tools"
  grep -qF 'dl "https://pkgs.tailscale.com/stable/tailscale_${TAILSCALE_VERSION}_${arch}.tgz" tailscale.tgz;' <<<"$tools"
  grep -qF 'echo "${ts_sha}  tailscale.tgz" | sha256sum -c -;' <<<"$tools"
  grep -qF 'install -m 0755 tailscale /out/usr/local/bin/tailscale;' <<<"$tools"
  grep -qF 'install -m 0755 tailscaled /out/usr/local/bin/tailscaled;' <<<"$tools"
  grep -qF '"InstallUpdates": "never"' <<<"$tools"
  grep -qF '> /out/etc/tailscale/syspolicy.json;' <<<"$tools"
  grep -qF 'chmod 0644 /out/etc/tailscale/syspolicy.json;' <<<"$tools"
  # the checksum runs before the tarball is unpacked
  [ "$(grep -n 'tailscale.tgz" | sha256sum -c -' <<<"$tools" | cut -d: -f1)" -lt "$(grep -n 'tar -xzf tailscale.tgz' <<<"$tools" | cut -d: -f1)" ]
  final=$(final_text)
  grep -qxF 'COPY --from=tools /out/etc/tailscale/syspolicy.json /etc/tailscale/syspolicy.json' <<<"$final"
  grep -qF "test \"\$(stat -c '%a' /etc/tailscale/syspolicy.json)\" = \"644\"" <<<"$final"
  grep -qF 'p.InstallUpdates !== "never"' <<<"$final"
}

@test "Dockerfile: gh is downloaded from its versioned cli/cli release and checksum-verified" {
  tools=$(stage_text tools)
  grep -qF 'gh_sha="$GH_SHA256_AMD64"' <<<"$tools"
  grep -qF 'gh_sha="$GH_SHA256_ARM64"' <<<"$tools"
  grep -qF 'dl "https://github.com/cli/cli/releases/download/v${GH_VERSION}/gh_${GH_VERSION}_linux_${arch}.tar.gz" gh.tgz;' <<<"$tools"
  grep -qF 'echo "${gh_sha}  gh.tgz" | sha256sum -c -;' <<<"$tools"
  grep -qF 'install -m 0755 gh /out/usr/local/bin/gh;' <<<"$tools"
  # the checksum runs before the tarball is unpacked
  [ "$(grep -n 'gh.tgz" | sha256sum -c -' <<<"$tools" | cut -d: -f1)" -lt "$(grep -n 'tar -xzf gh.tgz' <<<"$tools" | cut -d: -f1)" ]
}

@test "Dockerfile: gh keeps its login under /data, never in the git-synced /data/.openclaw" {
  grep -qxF 'ENV GH_CONFIG_DIR=/data/.config/gh' "$DF"
  # AlphaClaw withholds non-allowlisted keys from the gateway, whose HOME is /data
  # and XDG_CONFIG_HOME is /data/.openclaw; pass GH_CONFIG_DIR + Rust homes through.
  grep -qxF 'ENV ALPHACLAW_GATEWAY_ENV_PASSTHROUGH=GH_CONFIG_DIR,RUSTUP_HOME,CARGO_HOME' "$DF"
  # AlphaClaw makes /data/.openclaw a git repo and pushes it; gh's hosts.yml holds a token
  run grep -E 'GH_CONFIG_DIR=/data/\.openclaw' "$DF"
  [ "$status" -ne 0 ]
}

@test "Dockerfile: minimal Rust toolchain is digest-pinned, container-scoped, on PATH, and matches baked-tools.env" {
  rust_ver=$(env_value RUST_VERSION)
  [ -n "$rust_ver" ]
  grep -qE "^FROM rust:${rust_ver}-slim-bookworm@sha256:[0-9a-f]{64} AS rust-toolchain$" "$DF"
  stage_text rust-toolchain | grep -qF 'rustup target add aarch64-unknown-linux-gnu;'
  stage_text rust-toolchain | grep -qF 'chmod -R go-w /usr/local/rustup /usr/local/cargo'
  final=$(final_text)
  grep -qxF 'COPY --from=rust-toolchain /usr/local/rustup /usr/local/rustup' <<<"$final"
  grep -qxF 'COPY --from=rust-toolchain /usr/local/cargo /usr/local/cargo' <<<"$final"
  grep -qxF 'ENV RUSTUP_HOME=/usr/local/rustup' <<<"$final"
  grep -qxF 'ENV CARGO_HOME=/usr/local/cargo' <<<"$final"
  grep -qxF 'ENV PATH="/usr/local/sbin:/usr/local/bin:/usr/local/cargo/bin:/usr/sbin:/usr/bin:/sbin:/bin"' <<<"$final"
  grep -qF '> /etc/profile.d/rust.sh;' <<<"$final"
  grep -qF '> /usr/bin/rustc' <<<"$final"
  grep -qF '> /usr/bin/cargo' <<<"$final"
  # Rust stays container-scoped, never under the /data disk mount
  run grep -E '(RUSTUP_HOME|CARGO_HOME)=/data' <<<"$DF_CODE"
  [ "$status" -ne 0 ]
  # /app/node_modules/.bin PATH prepend must come after /usr/local/cargo/bin so app bins still win
  cargo_path=$(line_of '^ENV PATH="/usr/local/sbin:/usr/local/bin:/usr/local/cargo/bin:/usr/sbin:/usr/bin:/sbin:/bin"$')
  app_path=$(line_of '^ENV PATH="/app/node_modules/\.bin:\$PATH"$')
  [ -n "$cargo_path" ] && [ -n "$app_path" ]
  [ "$cargo_path" -lt "$app_path" ]
}

@test "Dockerfile: the headed browser's X11 tools are baked and every binary is checked at build" {
  # The agent's headed browser apt-installed these on every fresh container (GST-2685).
  final=$(final_text)
  pkgs=$(grep -oE 'apt-get install -y --no-install-recommends ca-certificates[^;&]*' <<<"$final" | head -1)
  for p in xvfb xauth x11-utils x11-xkb-utils xfonts-utils; do
    grep -qw -- "$p" <<<"$pkgs" || { echo "support apt RUN omits $p"; false; }
  done
  loop=$(grep -E '^[[:space:]]*for b in Xvfb ' <<<"$final")
  names=$(sed -E 's/.*for b in (.*); do command -v .*/\1/' <<<"$loop")
  [ "$(wc -w <<<"$names")" -eq 37 ]
  for b in Xvfb xvfb-run xauth xdpyinfo xprop xwininfo xkbcomp setxkbmap mkfontscale mkfontdir; do
    grep -qw -- "$b" <<<"$names" || { echo "X11 smoke omits $b"; false; }
  done
  grep -qF "xvfb-run -a sh -c 'xdpyinfo >/dev/null" <<<"$final"
  [ "$(line_of 'x11-xkb-utils xfonts-utils; ')" -lt "$(line_of '^RUN npm install -g @anthropic-ai/claude-code@')" ]
}

@test "Dockerfile: Rust hardware/FFI build dependencies are baked and smoked" {
  final=$(final_text)
  pkgs=$(grep -oE 'apt-get install -y --no-install-recommends ca-certificates[^;&]*' <<<"$final" | head -1)
  for p in pkg-config libudev-dev libusb-1.0-0-dev cmake clang libclang-dev; do
    grep -qw -- "$p" <<<"$pkgs" || { echo "support apt RUN omits $p"; false; }
  done
  grep -qF 'pkg-config --cflags --libs libudev libusb-1.0 >/dev/null;' <<<"$final"
  grep -qF 'cmake --version; clang --version;' <<<"$final"
  grep -qF 'libclang.so' <<<"$final"
  grep -qF 'dpkg-query -W pkg-config libudev-dev libusb-1.0-0-dev cmake clang libclang-dev libgl1 libglu1-mesa libxrender1;' <<<"$final"
  [ "$(line_of 'pkg-config libudev-dev libusb-1.0-0-dev cmake clang libclang-dev ')" -lt "$(line_of '^RUN npm install -g @anthropic-ai/claude-code@')" ]
}

@test "Dockerfile: ARM64 cross-compile toolchain is arch-guarded and configured to survive sanitized exec env" {
  stage_text rust-toolchain | grep -qF 'rustup target add aarch64-unknown-linux-gnu;'
  final=$(final_text)
  grep -qF 'if [ "$arch" != "arm64" ]; then' <<<"$final"
  grep -qF 'apt-get install -y --no-install-recommends gcc-aarch64-linux-gnu libc6-dev-arm64-cross;' <<<"$final"
  grep -qF 'dpkg-query -W gcc-aarch64-linux-gnu libc6-dev-arm64-cross;' <<<"$final"
  # Non-arm64 fallback linker lives in a /usr/local/cargo/bin/rustc wrapper
  # (never CARGO_TARGET_*_LINKER, which OpenClaw's host exec sanitizer blocks,
  # and never /.cargo/config.toml, which Cargo reads ahead of /data/.cargo/config.toml
  # whenever cwd is /app with --manifest-path). Must rm -f first so writing the
  # script never truncates the hardlinked /usr/local/cargo/bin/rustup binary.
  run grep -F '/.cargo/config.toml' <<<"$DF_CODE"
  [ "$status" -ne 0 ]
  grep -qF 'test -x /usr/local/cargo/bin/rustup;' <<<"$final"
  grep -qF 'rm -f /usr/local/cargo/bin/rustc;' <<<"$final"
  grep -qF 'exec -a rustc /usr/local/cargo/bin/rustup' <<<"$final"
  grep -qF -- '-C linker=/usr/bin/aarch64-linux-gnu-gcc' <<<"$final"
  grep -qF 'chmod 0755 /usr/local/cargo/bin/rustc;' <<<"$final"
  grep -qF 'rustc --target aarch64-unknown-linux-gnu' <<<"$final"
  grep -qF 'env -u CARGO_HOME' <<<"$final"
  run grep -E 'CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER' <<<"$DF_CODE"
  [ "$status" -ne 0 ]
  # Header diagram names the arch-guarded cross packages too
  header=$(awk '/^FROM /{exit} {print}' "$DF" | awk '/final \(node:<pinned digest>\)/{f=1} f')
  grep -qw 'gcc-aarch64-linux-gnu' <<<"$header"
  grep -qw 'libc6-dev-arm64-cross' <<<"$header"
}

@test "Dockerfile: parametric CAD venv is hash-locked, wheel-only, container-scoped, pinned, and wrapped on PATH" {
  cad_ver=$(env_value CADQUERY_VERSION)
  tri_ver=$(env_value TRIMESH_VERSION)
  np_ver=$(env_value NUMPY_VERSION)
  [ -n "$cad_ver" ] && [ -n "$tri_ver" ] && [ -n "$np_ver" ]
  req="$REPO/cad-requirements.txt"
  [ -s "$req" ]
  # Lockfile pins must match baked-tools.env and every package must be == pinned with sha256 hashes
  grep -qE "^cadquery==${cad_ver} " "$req"
  grep -qE "^trimesh==${tri_ver} " "$req"
  grep -qE "^numpy==${np_ver} " "$req"
  run grep -i latest "$req"
  [ "$status" -ne 0 ]
  # Every non-comment, non-blank line in cad-requirements.txt is either a pinned pkg==ver or a --hash=sha256 line
  python3 - "$req" <<'PY'
import re, sys
pkg_re = re.compile(r'^[A-Za-z0-9][A-Za-z0-9._-]*==[A-Za-z0-9._+!-]+( ; .+)? \\$')
hash_re = re.compile(r'^    --hash=sha256:[0-9a-f]{64}( \\)?$')
lines = [l.rstrip('\r\n') for l in open(sys.argv[1], encoding='utf-8')]
pkgs = 0
in_pkg = False
has_hash = False
for idx, line in enumerate(lines, 1):
    if not line.strip() or line.lstrip().startswith('#'):
        continue
    if pkg_re.match(line):
        if in_pkg and not has_hash:
            raise SystemExit(f"package before line {idx} has no sha256 hash")
        pkgs += 1
        in_pkg = True
        has_hash = False
    elif hash_re.match(line):
        if not in_pkg:
            raise SystemExit(f"orphan hash on line {idx}")
        has_hash = True
        if not line.endswith('\\'):
            in_pkg = False
    else:
        raise SystemExit(f"unexpected lockfile line {idx}: {line}")
if in_pkg and not has_hash:
    raise SystemExit("final package has no sha256 hash")
assert pkgs >= 3, f"expected >=3 packages, got {pkgs}"
PY
  cad_stage=$(stage_text cad-venv)
  # apt runs before COPY so lockfile bumps reuse the apt layer
  apt_line=$(grep -n 'apt-get install.*python3-venv' <<<"$cad_stage" | head -1 | cut -d: -f1)
  copy_req_line=$(grep -n '^COPY cad-requirements.txt /cad-requirements.txt$' <<<"$cad_stage" | head -1 | cut -d: -f1)
  [ -n "$apt_line" ] && [ -n "$copy_req_line" ] && [ "$apt_line" -lt "$copy_req_line" ]
  grep -qF 'python3 -m venv /usr/local/cad-venv;' <<<"$cad_stage"
  grep -qF -- '--no-cache-dir' <<<"$cad_stage"
  grep -qF -- '--only-binary=:all:' <<<"$cad_stage"
  grep -qF -- '--require-hashes' <<<"$cad_stage"
  grep -qF -- '--no-deps' <<<"$cad_stage"
  grep -qF -- '-r /cad-requirements.txt;' <<<"$cad_stage"
  grep -qF '/usr/local/cad-venv/bin/pip check;' <<<"$cad_stage"
  grep -qF 'CADQUERY_VERSION="$CADQUERY_VERSION"' <<<"$cad_stage"
  grep -qF 'TRIMESH_VERSION="$TRIMESH_VERSION"' <<<"$cad_stage"
  grep -qF 'NUMPY_VERSION="$NUMPY_VERSION"' <<<"$cad_stage"
  grep -qF 'chmod -R go-w /usr/local/cad-venv;' <<<"$cad_stage"
  final=$(final_text)
  final_code=$(grep -vE '^[[:space:]]*#' <<<"$final")
  pkgs=$(grep -oE 'apt-get install -y --no-install-recommends ca-certificates[^;&]*' <<<"$final" | head -1)
  for p in libgl1 libglu1-mesa libxrender1; do
    grep -qw -- "$p" <<<"$pkgs" || { echo "support apt RUN omits $p"; false; }
  done
  # python3-venv stays build-only in cad-venv stage, never installed into final
  run grep -E 'python3-venv' <<<"$final_code"
  [ "$status" -ne 0 ]
  # Wrappers (not symlinks, so PEP 405 pyvenv.cfg resolves reliably) on both PATH and cron PATH,
  # routing matplotlib cache under TMPDIR when MPLCONFIGDIR is unset
  grep -qF 'export MPLCONFIGDIR="${TMPDIR%/}/matplotlib"' <<<"$final_code"
  grep -qF 'exec /usr/local/cad-venv/bin/python3 "$@"' <<<"$final_code"
  grep -qF '> /usr/local/bin/cad-python' <<<"$final_code"
  grep -qF 'exec /usr/local/bin/cad-python "$@"' <<<"$final_code"
  grep -qF '> /usr/bin/cad-python' <<<"$final_code"
  run grep -E 'ln -s.*/cad-python' <<<"$final_code"
  [ "$status" -ne 0 ]
  # CAD venv never lives under /data; out-of-scope EDA packages stay out (ngspice is baked in Tier-2 solvers)
  run grep -E '/data/cad-venv|cad-venv.*=/data' <<<"$DF_CODE"
  [ "$status" -ne 0 ]
  run grep -iE '(klayout|gdstk)' <<<"$DF_CODE"
  [ "$status" -ne 0 ]
}

@test "Dockerfile: KiCad 9 (kicad-cli) is installed from bookworm-backports with dbus-x11 (no systemd), pinned by KICAD_MAJOR, and smoked" {
  kicad_major=$(env_value KICAD_MAJOR)
  [ -n "$kicad_major" ]
  final=$(final_text)
  final_code=$(grep -vE '^[[:space:]]*#' <<<"$final")
  grep -qF 'https://deb.debian.org/debian ${VERSION_CODENAME}-backports main' <<<"$final_code"
  grep -qF '"kicad/${VERSION_CODENAME}-backports"' <<<"$final_code"
  # Never pass -t bookworm-backports (which raises backports pin priority globally and upgrades base packages)
  run grep -E 'apt-get install[^;]*-t[[:space:]]+[^;]*backports' <<<"$final_code"
  [ "$status" -ne 0 ]
  # Never pull recommended/suggested library/3D/doc bundles
  run grep -E 'kicad-(libraries|footprints|symbols|packages3d|demos|doc)' <<<"$final_code"
  [ "$status" -ne 0 ]
  # dbus-x11 avoids systemd/systemd-sysv; build smoke verifies kicad-cli major, ERC/STEP export, and no systemd
  pkgs=$(grep -oE 'apt-get install -y --no-install-recommends ca-certificates[^;&]*' <<<"$final" | head -1)
  grep -qw -- 'dbus-x11' <<<"$pkgs"
  grep -qF 'kicad-cli --version | grep -qE "^${KICAD_MAJOR}\."' <<<"$final_code"
  grep -qF 'kicad-cli sch erc' <<<"$final_code"
  grep -qF 'kicad-cli pcb export step' <<<"$final_code"
  grep -qF 'unexpected systemd installed' <<<"$final_code"
}

@test "Dockerfile: Blender LTS is SHA-256 verified in a parallel stage, container-scoped at /opt/blender, and smoked with Cycles CPU + OIDN" {
  b_stage=$(stage_text blender)
  b_code=$(grep -vE '^[[:space:]]*#' <<<"$b_stage")
  [ "$(grep -Ec "$CURL_CMD_ERE" <<<"$b_code")" -eq 1 ]
  grep -qF 'https://download.blender.org/release/Blender${mm}/blender-${BLENDER_VERSION}-linux-x64.tar.xz' <<<"$b_code"
  grep -qF 'echo "${BLENDER_SHA256_AMD64}  $work/blender.tar.xz" | sha256sum -c -;' <<<"$b_code"
  grep -qF 'chmod -R go-w /out/opt/blender;' <<<"$b_code"
  grep -qF 'ln -s /opt/blender/blender /out/usr/local/bin/blender;' <<<"$b_code"
  grep -qF 'if [ "$arch" = "amd64" ]; then' <<<"$b_code"
  # GPU-only Cycles kernel prune targets only precompiled GPU blobs, never CPU/OIDN libs
  grep -qF "scripts/addons_core/cycles/lib" <<<"$b_code"
  run grep -iE 'rm .*OpenImageDenoise|rm .*/opt/blender/lib' <<<"$b_code"
  [ "$status" -ne 0 ]
  # Container-scoped at /opt/blender (never /data) and smoked with Cycles CPU + OIDN in final stage
  run grep -E '/data/blender' <<<"$DF_CODE"
  [ "$status" -ne 0 ]
  final_code=$(final_text | grep -vE '^[[:space:]]*#')
  grep -qF 'test "$(readlink /usr/local/bin/blender)" = "/opt/blender/blender";' <<<"$final_code"
  grep -qF 's.render.engine = "CYCLES"' <<<"$final_code"
  grep -qF 's.cycles.device = "CPU"' <<<"$final_code"
  grep -qF 's.cycles.use_denoising = True' <<<"$final_code"
}

@test "Dockerfile: atopile and Blender runtime shared libraries (including libegl1) are explicitly installed and checked at build" {
  final=$(final_text)
  libs="libgl1 libglu1-mesa libxrender1 dbus-x11 libegl1 libglib2.0-0 libx11-6 libxi6 libxxf86vm1 libxfixes3 libsm6 libice6 libxext6"
  pkgs=$(grep -oE 'apt-get install -y --no-install-recommends ca-certificates[^;&]*' <<<"$final" | head -1)
  for p in $libs; do
    grep -qw -- "$p" <<<"$pkgs" || { echo "support apt RUN omits $p"; false; }
  done
  grep -qF "dpkg-query -W dbus-x11 libegl1 libgl1 libglu1-mesa libglib2.0-0 libx11-6 libxi6 libxxf86vm1 libxfixes3 libxrender1 libxkbcommon0 libsm6 libice6 libxext6;" <<<"$final"
}

@test "Dockerfile: Tier-2 hardware/physics apt solvers are baked above npm and smoked at build" {
  final=$(final_text)
  final_code=$(grep -vE '^[[:space:]]*#' <<<"$final")
  pkgs=$(grep -oE 'apt-get install -y --no-install-recommends ca-certificates[^;&]*' <<<"$final" | head -1)
  for p in ngspice gmsh calculix-ccx atlc verilator yosys librsvg2-bin poppler-utils; do
    grep -qw -- "$p" <<<"$pkgs" || { echo "support apt RUN omits $p"; false; }
  done
  grep -qF 'dpkg-query -W ngspice gmsh calculix-ccx atlc verilator yosys librsvg2-bin poppler-utils;' <<<"$final_code"
  grep -qF "ngspice --version | grep -q 'ngspice';" <<<"$final_code"
  grep -qF "ccx -v | grep -q 'Version';" <<<"$final_code"
  grep -qF 'ngspice -b "$scratch/div.cir"' <<<"$final_code"
  grep -qF 'gmsh -3 "$scratch/box.geo"' <<<"$final_code"
  grep -qF 'ccx -i cube' <<<"$final_code"
  grep -qF 'atlc -S "$scratch/coax.bmp"' <<<"$final_code"
  grep -qF 'verilator --lint-only "$scratch/inv.v"' <<<"$final_code"
  grep -qF 'yosys -p "read_verilog $scratch/inv.v; synth -top inv; stat"' <<<"$final_code"
  grep -qF 'rsvg-convert "$scratch/box.svg" -o "$scratch/box.png"' <<<"$final_code"
  [ "$(line_of 'ngspice gmsh calculix-ccx atlc verilator yosys librsvg2-bin ')" -lt "$(line_of '^RUN npm install -g @anthropic-ai/claude-code@')" ]
}

@test "Dockerfile: uv-bin is digest-pinned build-only, atopile is container-scoped, and /opt/ghw-venv-sim is hash-locked 7-package scikit-rf closure" {
  uv_ver=$(env_value UV_VERSION)
  ato_ver=$(env_value ATOPILE_VERSION)
  skrf_ver=$(env_value SCIKIT_RF_VERSION)
  [ -n "$uv_ver" ] && [ -n "$ato_ver" ] && [ -n "$skrf_ver" ]
  grep -qE "^FROM ghcr\.io/astral-sh/uv:${uv_ver}@sha256:[0-9a-f]{64} AS uv-bin$" "$DF"

  req="$REPO/sim-requirements.txt"
  [ -s "$req" ]
  grep -qE "^scikit-rf==${skrf_ver} " "$req"
  run grep -i latest "$req"
  [ "$status" -ne 0 ]
  python3 - "$req" <<'PYLOCK'
import re, sys
pkg_re = re.compile(r'^[A-Za-z0-9][A-Za-z0-9._-]*==[A-Za-z0-9._+!-]+( ; .+)? \\$')
hash_re = re.compile(r'^    --hash=sha256:[0-9a-f]{64}( \\)?$')
lines = [l.rstrip('\r\n') for l in open(sys.argv[1], encoding='utf-8')]
pkgs = 0
in_pkg = False
has_hash = False
for idx, line in enumerate(lines, 1):
    if not line.strip() or line.lstrip().startswith('#'):
        continue
    if pkg_re.match(line):
        if in_pkg and not has_hash:
            raise SystemExit(f"package before line {idx} has no sha256 hash")
        pkgs += 1
        in_pkg = True
        has_hash = False
    elif hash_re.match(line):
        if not in_pkg:
            raise SystemExit(f"orphan hash on line {idx}")
        has_hash = True
        if not line.endswith('\\'):
            in_pkg = False
    else:
        raise SystemExit(f"unexpected lockfile line {idx}: {line}")
if in_pkg and not has_hash:
    raise SystemExit("final package has no sha256 hash")
assert pkgs == 7, f"expected exactly 7 packages in sim-requirements.txt, got {pkgs}"
PYLOCK

  hw_stage=$(stage_text hw-sim)
  apt_line=$(grep -n 'apt-get install.*ca-certificates' <<<"$hw_stage" | head -1 | cut -d: -f1)
  copy_req_line=$(grep -n '^COPY sim-requirements.txt /sim-requirements.txt$' <<<"$hw_stage" | head -1 | cut -d: -f1)
  [ -n "$apt_line" ] && [ -n "$copy_req_line" ] && [ "$apt_line" -lt "$copy_req_line" ]
  grep -qF 'COPY --from=uv-bin /uv /usr/local/bin/uv' <<<"$hw_stage"
  grep -qF 'UV_PYTHON_INSTALL_DIR=/opt/uv-python' <<<"$hw_stage"
  grep -qF 'UV_TOOL_DIR=/opt/uv-tools' <<<"$hw_stage"
  grep -qF 'UV_TOOL_BIN_DIR=/out/usr/local/bin' <<<"$hw_stage"
  grep -qF 'ATO_TELEMETRY=0' <<<"$hw_stage"
  grep -qF 'uv tool install --no-cache --python 3.12 "atopile==${ATOPILE_VERSION}"' <<<"$hw_stage"
  grep -qF 'atopile/telemetry.py' <<<"$hw_stage"
  grep -qF 'ATO_NON_INTERACTIVE="${ATO_NON_INTERACTIVE:-1}"' <<<"$hw_stage"
  grep -qF 'ATO_TELEMETRY="${ATO_TELEMETRY:-0}"' <<<"$hw_stage"
  grep -qF 'exec /opt/uv-tools/atopile/bin/ato "$@"' <<<"$hw_stage"
  grep -qF 'uv venv --python 3.12 /opt/ghw-venv-sim;' <<<"$hw_stage"
  grep -qF -- '--only-binary :all:' <<<"$hw_stage"
  grep -qF -- '--require-hashes' <<<"$hw_stage"
  grep -qF -- '--no-deps' <<<"$hw_stage"
  grep -qF -- '-r /sim-requirements.txt;' <<<"$hw_stage"
  grep -qF 'uv pip check --python /opt/ghw-venv-sim/bin/python;' <<<"$hw_stage"
  grep -qF 'chmod -R a+rX,go-w /opt/uv-python /opt/uv-tools /opt/ghw-venv-sim;' <<<"$hw_stage"

  final_code=$(final_text | grep -vE '^[[:space:]]*#')
  # uv binary stays build-only, never copied into final
  run grep -E 'COPY --from=uv-bin' <<<"$final_code"
  [ "$status" -ne 0 ]
  # Container-scoped under /opt (never /data)
  run grep -E '/data/(ghw-venv-sim|uv-tools|uv-python)' <<<"$DF_CODE"
  [ "$status" -ne 0 ]
  grep -qF 'test -x /usr/local/bin/ato && test ! -L /usr/local/bin/ato;' <<<"$final_code"
  grep -qF 'ato, version ${ATOPILE_VERSION}' <<<"$final_code"
  grep -qF 'ato build </dev/null' <<<"$final_code"
  grep -qF 'assert t.load_telemetry_setting() is False' <<<"$final_code"
  grep -qF 'test ! -e "$scratch/home/.atopile/telemetry.yaml";' <<<"$final_code"
  grep -qF '/opt/ghw-venv-sim/bin/python' <<<"$final_code"
  grep -qxF 'ENV ATO_NON_INTERACTIVE=1' "$DF"
  grep -qxF 'ENV ATO_TELEMETRY=0' "$DF"
}
