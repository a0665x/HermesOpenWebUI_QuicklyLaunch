#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUN_SH="${TARGET_RUN_SH:-$PROJECT_ROOT/run.sh}"
TMP_DIR="$(mktemp -d)"
export QUICK_STATE="$TMP_DIR/choice"
trap 'rm -rf "$TMP_DIR"' EXIT

mkdir -p "$TMP_DIR/bin" "$TMP_DIR/hermes/venv/bin" \
  "$TMP_DIR/tailscale/tailscale_9.9.9_arm64" "$TMP_DIR/tailscale/state"
: >"$TMP_DIR/hermes-env"
ln -s "$(command -v python3)" "$TMP_DIR/hermes/venv/bin/python"

cat >"$TMP_DIR/bin/docker" <<'SH'
#!/usr/bin/env bash
if [[ "$*" == *".State.Running"* ]]; then printf 'true\n'; else printf 'always\n'; fi
SH
cat >"$TMP_DIR/bin/curl" <<'SH'
#!/usr/bin/env bash
echo '{"gateway_running":true,"bound_host":"127.0.0.1"}'
SH
cat >"$TMP_DIR/bin/tailscale" <<'SH'
#!/usr/bin/env bash
if [[ " $* " == *" status --json "* ]]; then
  printf '%s\n' '{"BackendState":"Running","TailscaleIPs":["100.64.0.10"],"Self":{"HostName":"system-node","DNSName":"system-node.example.ts.net.","Online":true}}'
  exit 0
fi
exit 1
SH
cat >"$TMP_DIR/tailscale/tailscale_9.9.9_arm64/tailscale" <<'SH'
#!/usr/bin/env bash
if [[ "$*" == *'serve status --json' ]]; then
  case "$SERVE_CASE" in
    empty) echo '{}' ;;
    funnel) echo '{"AllowFunnel":{"project-node.example.ts.net:443":true}}' ;;
    error) exit 1 ;;
  esac
  exit 0
fi
if [[ " $* " == *" status --json "* ]]; then
  printf '%s\n' '{"BackendState":"Running","TailscaleIPs":["100.64.0.20"],"Self":{"HostName":"project-node","DNSName":"project-node.example.ts.net.","Online":true}}'
  exit 0
fi
exit 1
SH
cat >"$TMP_DIR/tailscale/tailscale_9.9.9_arm64/tailscaled" <<'SH'
#!/usr/bin/env bash
exit 0
SH
chmod +x "$TMP_DIR/bin/docker" "$TMP_DIR/bin/curl" "$TMP_DIR/bin/tailscale" \
  "$TMP_DIR/tailscale/tailscale_9.9.9_arm64/tailscale" \
  "$TMP_DIR/tailscale/tailscale_9.9.9_arm64/tailscaled"

read_status() {
  SERVE_CASE="$1" \
  PATH="$TMP_DIR/bin:$PATH" \
  TS_ENABLED=1 HERMES_UI=native \
  HOME="$TMP_DIR" \
  HERMES_REPO="$TMP_DIR/hermes" \
  HERMES_ENV="$TMP_DIR/hermes-env" \
  TS_ROOT="$TMP_DIR/tailscale" \
  TS_STATUS_TIMEOUT=1 \
  "$RUN_SH" status 2>&1
}
set +e
output="$(read_status empty)"
run_rc=$?
set -e
if [[ "$run_rc" -ne 0 ]]; then
  printf 'FAIL: status command exited %s before printing Tailscale nodes\n%s\n' "$run_rc" "$output" >&2
  exit 1
fi

assert_contains() {
  local expected="$1"
  if [[ "$output" != *"$expected"* ]]; then
    printf 'FAIL: missing expected status text: %s\n--- output ---\n%s\n' "$expected" "$output" >&2
    exit 1
  fi
}

assert_contains 'Tailscale system'
assert_contains 'host=system-node'
assert_contains '100.64.0.10'
assert_contains 'Tailscale project'
assert_contains 'host=project-node'
assert_contains '100.64.0.20'
assert_contains "$TMP_DIR/tailscale/tailscaled.sock"
assert_contains 'unconfigured'
[[ $output != *'[WARN]'* ]]
for reason in error funnel; do
  output="$(read_status "$reason")"
  assert_contains '[WARN]'
  assert_contains 'Serve'
  [[ $output != *unconfigured* ]]
  if [[ $reason == funnel ]]; then assert_contains 'Funnel'; fi
done

printf 'PASS: status clearly distinguishes system and project Tailscale nodes\n'