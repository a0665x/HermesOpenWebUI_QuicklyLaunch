#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-up}"
if [[ "$MODE" == "--command" || "$MODE" == "--commend" ]]; then
  shift || true
  MODE="${1:-up}"
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if (( $# )); then shift; fi
GUIDED=0
if [[ $MODE == up && -t 0 && $# == 0 ]]; then GUIDED=1; fi
while (( $# )); do
  case "$1" in
    --native) HERMES_UI=native ;;
    --conduit) HERMES_UI=openwebui ;;
    --local) TS_ENABLED=0 ;;
    --tailscale) TS_ENABLED=1 ;;
    --wizard|--batch)
      [[ $MODE == up ]] || exit 2
      if [[ $1 == --wizard ]]; then GUIDED=1; else GUIDED=0; fi ;;
    --) shift; break ;;
    *) break ;;
  esac
  shift
done
case $MODE in
  cli|model|api|chat|check) ;;
  *) if (( $# )); then echo "Unknown argument: $1" >&2; exit 2; fi ;;
esac
source "$SCRIPT_DIR/wizard.sh"
source "$SCRIPT_DIR/settings.sh"
umask 077
HERMES_REPO_URL="${HERMES_REPO_URL:-https://github.com/NousResearch/hermes-agent.git}"
HERMES_ENV="$HERMES_HOME/.env"
OPENWEBUI_IMAGE="${OPENWEBUI_IMAGE:-ghcr.io/open-webui/open-webui:v0.14.3-slim}"
OPENWEBUI_VOLUME="${OPENWEBUI_VOLUME:-open-webui}"
OPENWEBUI_CONTAINER_PORT="${OPENWEBUI_CONTAINER_PORT:-8080}"
HERMES_API_BASE_URL="http://host.docker.internal:8642/v1"
TS_HOSTNAME="${TS_HOSTNAME:-hermes}"
TS_STATE_DIR="$TS_ROOT/state"
TS_STATE="$TS_STATE_DIR/tailscaled.state"
TS_LOG="$TS_ROOT/tailscaled.log"
TS_PID_FILE="$TS_ROOT/tailscaled.pid"
NGROK_PORT="$OPENWEBUI_HOST_PORT"

AUTOSTART_DIR="$HOME_DIR/.config/autostart"
AUTOSTART_FILE="$AUTOSTART_DIR/hermes-openwebui-tailscale.desktop"
USER_BIN_DIR="$HOME_DIR/.local/bin"
HERMES_CLI_WRAPPER="$USER_BIN_DIR/hermes"

log_line() {
  local message=$3
  if [[ $GUIDED == 1 && $WIZ_LANG == zh && -n ${4:-} ]]; then message=$4; fi
  printf '%s[%s]%s %s\n' "$1" "$2" "$NC" "$message"
}
step() { log_line "$BLUE" STEP "$@"; }
ok() { log_line "$GREEN" ' OK ' "$@"; }
warn() { log_line "$YELLOW" WARN "$@"; }
fail() { log_line "$RED" FAIL "$@"; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }
require_command() { have "$1" || fail "$1 not found in PATH"; }

json_field() {
  local path="$1"
  python3 -c 'import json,sys
parts=[p for p in sys.argv[1].split(".") if p]
obj=json.load(sys.stdin)
for p in parts:
    obj=obj.get(p) if isinstance(obj,dict) else None
print("" if obj is None else obj)' "$path"
}


cli() {
  [[ -x "$HERMES_CLI" ]] || fail "Hermes missing. Run: $0 install"
  "$HERMES_CLI" "$@"
}

install_hermes_repo() {
  require_command git
  require_command uv
  step "Installing Hermes $HERMES_REF" "安裝 Hermes $HERMES_REF"
  if [[ ! -e "$HERMES_REPO/.git" ]]; then
    git clone --depth 1 --branch "$HERMES_REF" "$HERMES_REPO_URL" "$HERMES_REPO"
  fi
  (
    cd "$HERMES_REPO"
    [[ -z "$(git status --porcelain --untracked-files=no)" ]] || fail "Hermes has local changes; save them before updating"
    [[ "$(git remote get-url origin)" == "$HERMES_REPO_URL" ]] || fail "Check HERMES_REPO_URL against the existing origin"
    git fetch --depth 1 origin "$HERMES_REF"
    revision="$(git rev-parse 'FETCH_HEAD^{commit}')"
    if [[ "$HERMES_REF" == v1.0.8 && "$revision" != a6a705983d77be85fa50121eb5f7768f4f6c321d ]]; then
      fail "Unexpected commit for v1.0.8"
    fi
    if [[ $HERMES_REF == v0.23.6 && $revision != a6d60eda2aa6d0bf59189a79647ca8e35600a141 ]]; then
      fail "Unexpected commit for v0.23.6"
    fi
    git checkout --detach "$revision"
    # PM provisions the locked runtime, Node tools and checkout launcher.
    boot="$(uv python find --system --no-project 3.14 2>/dev/null || true)"
    if [[ -z "$boot" ]]; then
      uv python install --no-bin 3.14
      boot="$(uv python find --system --no-project 3.14)"
    fi
    "$boot" -m pm.cli install --without agent-browser --without cua-driver
  )
  cli --version
  if [[ "$HERMES_UI" == native ]]; then cli webapp --build-only; fi
}

install_tailscale_static() {
  if [[ -n "${TS_BIN:-}" && -x "${TS_BIN:-}" && -n "${TSD_BIN:-}" && -x "${TSD_BIN:-}" ]]; then
    ok "Tailscale binaries already present: $TS_BIN"
    return 0
  fi
  step "Installing user-space Tailscale binaries" "安裝專案專用 Tailscale"
  require_command curl
  require_command tar
  mkdir -p "$TS_ROOT"
  local machine arch url tmp
  machine="$(uname -m)"
  case "$machine" in
    aarch64|arm64) arch="arm64" ;;
    x86_64|amd64) arch="amd64" ;;
    armv7l) arch="arm" ;;
    *) fail "Unsupported architecture for static Tailscale install: $machine" ;;
  esac
  url="${TAILSCALE_TGZ_URL:-https://pkgs.tailscale.com/stable/tailscale_latest_${arch}.tgz}"
  tmp="$(mktemp -d)"
  curl -fsSL "$url" -o "$tmp/tailscale.tgz"
  tar -xzf "$tmp/tailscale.tgz" -C "$TS_ROOT"
  rm -f "$tmp/tailscale.tgz"
  rmdir "$tmp"
  TS_DIR="$(find "$TS_ROOT" -maxdepth 1 -type d -name 'tailscale_*' | sort -V | tail -n 1)"
  TS_BIN="$TS_DIR/tailscale"
  TSD_BIN="$TS_DIR/tailscaled"
  [[ -x "$TS_BIN" && -x "$TSD_BIN" ]] || fail "Tailscale install did not produce tailscale/tailscaled"
  ok "Installed Tailscale: $TS_BIN" "已安裝 Tailscale $TS_BIN"
}


source "$SCRIPT_DIR/api.sh"

# Serialize updates from different terminals; never evaluate state as shell code.
remember_port() {
  local file="$TS_ROOT/quicklaunch-$HERMES_UI.ports"
  mkdir -p "$TS_ROOT"
  python3 - "$file" "$TS_SERVE_PORT" <<'PY'
import fcntl, os, pathlib, sys, tempfile
path = pathlib.Path(sys.argv[1])
port = sys.argv[2]
with open(str(path) + '.lock', 'a') as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    old = path.read_text().splitlines() if path.exists() else []
    ports = list(dict.fromkeys([port, *old]))
    if ports != old:
        with tempfile.NamedTemporaryFile(mode='w', dir=path.parent, delete=False) as out:
            out.write(''.join(p + '\n' for p in ports))
            out.flush()
            os.fsync(out.fileno())
        os.replace(out.name, path)
PY
}

# --local skips VPN setup, but does not turn off an existing project proxy.
# Only a running container can vouch for its own data, never a replacement.
guard_openwebui_launch() {
  [[ -S $TS_SOCKET ]] || return 0
  if [[ ${1:-false} == true ]] && openwebui_protected; then return 0; fi
  local backend
  if backend=$(ts_status_json | json_field BackendState 2>/dev/null); then
    if [[ $backend == Stopped ]]; then return 0; fi
    if [[ $backend == Running ]] && openwebui_port_private; then return 0; fi
  fi
  fail "Project Serve may expose $OPENWEBUI_LOCAL_URL. Run $0 tailscale-stop, then $0 start --conduit --local. Create the administrator and enable login before $0 up --conduit --tailscale."
}

install_openwebui_container() {
  step "Installing/creating Open WebUI container" "建立 Open WebUI 容器"
  require_command docker
  local exists
  exists="$(docker container inspect -f '{{.Name}}' "$OPENWEBUI_CONTAINER" 2>/dev/null || true)"
  if [[ -n "$exists" ]]; then
    ok "Open WebUI container already exists: $OPENWEBUI_CONTAINER"
    docker update --restart always "$OPENWEBUI_CONTAINER" >/dev/null || true
    return 0
  fi
  docker image inspect "$OPENWEBUI_IMAGE" >/dev/null 2>&1 || docker pull "$OPENWEBUI_IMAGE"
  guard_openwebui_launch
  remember_port
  docker volume create "$OPENWEBUI_VOLUME" >/dev/null
  OPENAI_API_KEY="$API_KEY_LOCAL" OPENAI_API_KEYS="$API_KEY_LOCAL" docker run -d \
    --name "$OPENWEBUI_CONTAINER" \
    --restart always \
    -p "127.0.0.1:$OPENWEBUI_HOST_PORT:$OPENWEBUI_CONTAINER_PORT" \
    --add-host=host.docker.internal:host-gateway \
    -v "$OPENWEBUI_VOLUME:/app/backend/data" \
    -e "OPENAI_API_BASE_URL=$HERMES_API_BASE_URL" \
    -e "OPENAI_API_BASE_URLS=$HERMES_API_BASE_URL" \
    -e OPENAI_API_KEY \
    -e OPENAI_API_KEYS \
    -e "ENABLE_OLLAMA_API=false" \
    "$OPENWEBUI_IMAGE" >/dev/null
  ok "Open WebUI container created: $OPENWEBUI_CONTAINER" "已建立容器 $OPENWEBUI_CONTAINER"
}

rebuild_openwebui_container() {
  step "Rebuilding Open WebUI container without deleting its Docker volume"
  require_command docker
  docker pull "$OPENWEBUI_IMAGE"
  if docker container inspect "$OPENWEBUI_CONTAINER" >/dev/null 2>&1; then
    local volume
    volume=$(docker container inspect -f '{{range .Mounts}}{{if eq .Destination "/app/backend/data"}}{{.Name}}{{end}}{{end}}' "$OPENWEBUI_CONTAINER")
    [[ -n $volume && $volume == "$OPENWEBUI_VOLUME" ]] || fail 'Volume mismatch. Inspect existing data before rebuilding.'
    guard_openwebui_launch
    docker stop "$OPENWEBUI_CONTAINER" >/dev/null
    docker rm "$OPENWEBUI_CONTAINER" >/dev/null
  fi
  install_openwebui_container
}

ensure_openwebui() {
  step "Checking Open WebUI" "檢查 Open WebUI"
  local running policy action=${1:-start}
  if ! docker container inspect "$OPENWEBUI_CONTAINER" >/dev/null 2>&1; then
    install_openwebui_container
    action=start
  fi
  docker container inspect -f '{{json .HostConfig.PortBindings}}' "$OPENWEBUI_CONTAINER" |
    python3 -c 'import json,sys
bindings=json.load(sys.stdin)
expected={sys.argv[1]+"/tcp":[{"HostIp":"127.0.0.1","HostPort":sys.argv[2]}]}
sys.exit(0 if bindings==expected else 1)' "$OPENWEBUI_CONTAINER_PORT" "$OPENWEBUI_HOST_PORT" ||
    fail "Container must publish only on loopback. Review its volume, then use $0 rebuild --conduit."
  running="$(docker container inspect -f '{{.State.Running}}' "$OPENWEBUI_CONTAINER" 2>/dev/null || true)"
  guard_openwebui_launch "$running"
  remember_port
  policy="$(docker container inspect -f '{{.HostConfig.RestartPolicy.Name}}' "$OPENWEBUI_CONTAINER" 2>/dev/null || true)"
  [[ "$policy" == "always" ]] || docker update --restart always "$OPENWEBUI_CONTAINER" >/dev/null
  if [[ $action == restart || $running != true ]]; then
    docker "$action" "$OPENWEBUI_CONTAINER" >/dev/null
  fi
  for _ in $(seq 1 45); do
    if curl -fsSL --max-time 5 "$OPENWEBUI_LOCAL_URL" >/dev/null 2>&1; then
      container_models || fail "Container cannot reach Hermes. Back up its volume, verify API settings and use $0 rebuild --conduit."
      ok "Open WebUI reachable: $OPENWEBUI_LOCAL_URL" "Open WebUI 已就緒 $OPENWEBUI_LOCAL_URL"
      return 0
    fi
    sleep 2
  done
  fail "Open WebUI did not become reachable: $OPENWEBUI_LOCAL_URL"
}

ts_status_json() {
  if have timeout; then
    timeout "$TS_STATUS_TIMEOUT" "$TS_BIN" --socket="$TS_SOCKET" status --json 2>/dev/null
  else
    "$TS_BIN" --socket="$TS_SOCKET" status --json 2>/dev/null
  fi
}

system_ts_status_json() {
  local system_ts_bin
  system_ts_bin="$(command -v tailscale 2>/dev/null || true)"
  [[ -n "$system_ts_bin" ]] || return 1
  if have timeout; then
    timeout "$TS_STATUS_TIMEOUT" "$system_ts_bin" status --json 2>/dev/null
  else
    "$system_ts_bin" status --json 2>/dev/null
  fi
}

print_tailscale_node_summary() {
  local label="$1" status_json="$2" socket_label="$3"
  local backend host dns ips online
  backend="$(printf '%s' "$status_json" | json_field BackendState)"
  host="$(printf '%s' "$status_json" | json_field Self.HostName)"
  dns="$(printf '%s' "$status_json" | json_field Self.DNSName | sed 's/\.$//')"
  ips="$(printf '%s' "$status_json" | json_field TailscaleIPs)"
  online="$(printf '%s' "$status_json" | json_field Self.Online)"
  printf '%-20s: backend=%s host=%s online=%s\n' "$label" "${backend:-unknown}" "${host:-unknown}" "${online:-unknown}"
  printf '  DNS / IPs         : %s / %s\n' "${dns:-unknown}" "${ips:-unknown}"
  printf '  Socket            : %s\n' "$socket_label"
}

get_valid_ts_status_json() {
  local attempts="${1:-8}" out
  for _ in $(seq 1 "$attempts"); do
    out="$(ts_status_json || true)"
    if [[ -n "$out" ]] && printf '%s' "$out" | python3 -m json.tool >/dev/null 2>&1; then
      printf '%s' "$out"
      return 0
    fi
    sleep 1
  done
  return 1
}

get_settled_ts_status_json() {
  local attempts="${1:-10}" out="" backend=""
  for _ in $(seq 1 "$attempts"); do
    out="$(ts_status_json || true)"
    if [[ -n "$out" ]] && printf '%s' "$out" | python3 -m json.tool >/dev/null 2>&1; then
      backend="$(printf '%s' "$out" | json_field BackendState)"
      if [[ -n "$backend" && "$backend" != "NoState" && "$backend" != "Starting" ]]; then
        printf '%s' "$out"
        return 0
      fi
    fi
    sleep 1
  done
  if [[ -n "$out" ]] && printf '%s' "$out" | python3 -m json.tool >/dev/null 2>&1; then
    printf '%s' "$out"
    return 0
  fi
  return 1
}

start_tailscaled() {
  step "Starting user-space Tailscale daemon" "啟動專案 Tailscale"
  require_command setsid
  mkdir -p "$TS_STATE_DIR"
  nohup setsid "$TSD_BIN" \
    --tun=userspace-networking \
    --socket="$TS_SOCKET" \
    --statedir="$TS_STATE_DIR" \
    --state="$TS_STATE" \
    --socks5-server=127.0.0.1:1055 \
    --outbound-http-proxy-listen=127.0.0.1:1055 \
    </dev/null >"$TS_LOG" 2>&1 &
  echo $! >"$TS_PID_FILE"
}

ensure_tailscaled() {
  step "Checking Tailscale daemon" "檢查專案 Tailscale"
  if get_valid_ts_status_json 2 >/dev/null 2>&1; then
    ok "Tailscale daemon reachable" "已連上專案 Tailscale"
    return 0
  fi
  start_tailscaled
  if get_valid_ts_status_json 20 >/dev/null 2>&1; then
    ok "Tailscale daemon started" "已啟動專案 Tailscale"
    return 0
  fi
  tail -n 40 "$TS_LOG" 2>/dev/null || true
  fail "Tailscale daemon failed to start" "專案 Tailscale 啟動失敗"
}

ensure_tailscale_login() {
  step "Checking Tailscale login state" "檢查 Tailscale 登入狀態"
  local status backend auth_url
  status="$(get_settled_ts_status_json)"
  backend="$(printf '%s' "$status" | json_field BackendState)"
  if [[ "$backend" == "Running" ]]; then
    ok "Tailscale node is logged in" "專案節點已登入"
    return 0
  fi
  "$TS_BIN" --socket="$TS_SOCKET" up --timeout=8s --hostname="$TS_HOSTNAME" >/dev/null 2>&1 || true
  sleep 2
  status="$(get_valid_ts_status_json || true)"
  backend="$(printf '%s' "$status" | json_field BackendState 2>/dev/null || true)"
  auth_url="$(printf '%s' "$status" | json_field AuthURL 2>/dev/null || true)"
  if [[ $GUIDED == 1 && $backend != Running && -n $auth_url ]]; then
    tip '請在瀏覽器核准專案節點，使用與手機相同的 tailnet。' 'Approve the project node in your browser using the same tailnet as your phone.'
    printf '%s\n' "$auth_url"
    ask "$(word '核准後按 Enter' 'Press Enter after approval')"
    status=$(get_settled_ts_status_json) || fail "$(word '無法查詢專案節點' 'Cannot query the project node')"
    backend=$(printf '%s' "$status" | json_field BackendState)
  fi
  if [[ "$backend" == "Running" ]]; then
    ok "Tailscale login completed" "Tailscale 登入完成"
  elif [[ -n "$auth_url" ]]; then
    warn "Open this URL, approve the node, then rerun: $0 up" "請開啟下方網址核准節點，再執行 $0 up"
    printf '%s\n' "$auth_url"
    exit 2
  else
    fail "Tailscale is not logged in and no auth URL was returned" "Tailscale 未登入，且未提供授權網址"
  fi
}


guard_saved_routes() {
  # Offline state is opaque. Check every port this node has used, not merely
  # the current override. Only a live node can rule out a saved route.
  [[ -S $TS_SOCKET || -e $TS_STATE ]] || return 0
  local port backend=''
  local -A seen=()
  if [[ -S $TS_SOCKET ]]; then
    backend=$(ts_status_json | json_field BackendState 2>/dev/null) || backend=''
  fi
  for port in "$OPENWEBUI_HOST_PORT" "${classic_ports[@]}" 3000; do
    [[ -z ${seen[$port]:-} ]] || continue
    seen[$port]=1
    if [[ $HERMES_UI == openwebui && $port == "$OPENWEBUI_HOST_PORT" ]]; then continue; fi
    if [[ $backend == Running ]] && openwebui_port_private "$port" 2>/dev/null; then continue; fi
    openwebui_protected allow-closed "$port" 2>/dev/null ||
      fail "Saved Serve routes may expose Open WebUI. Stop it or finish administrator setup and enable login at http://127.0.0.1:$port before reconnecting." "既有轉發可能公開 Open WebUI。請先停止服務或在 http://127.0.0.1:$port 設定管理員並啟用登入。"
  done
}

start_node() {
  # Bringing the daemon online can restore a saved route before Serve setup.
  if [[ $HERMES_UI == openwebui ]]; then
    if ! openwebui_protected; then
      say "先在 $OPENWEBUI_LOCAL_URL 建立管理員，確認登入保護已開啟。" "Create an administrator at $OPENWEBUI_LOCAL_URL and enable sign-in before sharing."
      if [[ $GUIDED == 1 ]]; then ask "$(word '完成後按 Enter 繼續。' 'Press Enter after setup.')"; fi
      openwebui_protected || fail "$(word "尚未建立管理員或未啟用登入，請完成後重跑 $0 up。" "Set up the administrator and enable login before retrying $0 up.")"
    fi
    remember_port
  fi
  guard_saved_routes
  [[ -x "$TS_BIN" && -x "$TSD_BIN" ]] || fail "Run $0 install to install Tailscale"
  ensure_tailscaled
  ensure_tailscale_login
  TS_DNS="$(ts_status_json | json_field Self.DNSName)"
  TS_DNS="${TS_DNS%.}"
  [[ $TS_DNS =~ ^[[:alnum:]][[:alnum:].-]*\.ts\.net$ ]] || fail "Missing or invalid project MagicDNS name"
}

ensure_tailscale_serve() {
  local previous current
  if [[ "$HERMES_UI" == native ]]; then
    webapp_ready remote || fail "Local only. Configure Webapp sign-in first: $0 connect"
    [[ "$(cli config get webapp.public_url)" == "https://$TS_DNS" ]] ||
      fail "Configure Webapp for https://$TS_DNS with $0 connect"
  fi
  if [[ $HERMES_UI == openwebui ]] && ! openwebui_protected; then
    fail "$(word "請先在 $OPENWEBUI_LOCAL_URL 建立管理員並開啟登入驗證，再執行 $0 up。" "Configure admin sign-in at $OPENWEBUI_LOCAL_URL before retrying $0 up.")"
  fi
  previous="$(serve_target "$TS_DNS")" || fail "Cannot verify existing Serve routes" "無法確認現有轉發規則"
  if [[ -n "$previous" && "$previous" != "$EXPECTED_PROXY" ]]; then
    if [[ $GUIDED == 1 && ( $previous == "$WEBAPP_URL" || $previous == "$OPENWEBUI_LOCAL_URL" ) ]]; then
      printf 'https://%s  %s → %s\n' "$TS_DNS" "$previous" "$EXPECTED_PROXY"
      confirm '取代原手機入口？' 'Replace the mobile route?' || exit 2
      TS_REPLACE_PROXY=$previous
    fi
    [[ "${TS_REPLACE_PROXY:-}" == "$previous" && $previous != occupied ]] ||
      fail "HTTPS root already proxies $previous. Review it before setting TS_REPLACE_PROXY to the previous URL." "HTTPS 已轉送到 $previous。確認可替換後，再設定 TS_REPLACE_PROXY 為原網址。"
  fi
  if [[ "$previous" != "$EXPECTED_PROXY" ]]; then
    current=$(serve_target "$TS_DNS") || fail 'Cannot recheck Serve route'
    [[ $current == "$previous" ]] || fail 'Serve changed; recheck status'
    "$TS_BIN" --socket="$TS_SOCKET" serve --bg "$TS_SERVE_PORT" || fail "$(word "依 Tailscale 提示核准 HTTPS，再執行 $0 up；不要啟用 Funnel。" "Approve HTTPS in Tailscale and retry $0 up. Leave Funnel off.")"
    [[ "$(serve_target "$TS_DNS")" == "$EXPECTED_PROXY" ]] || fail "Serve route did not apply" "轉發設定未生效"
  fi
  ok "https://$TS_DNS → $EXPECTED_PROXY"
}

start_hermes() {
  local action="${1:-start}"
  if [[ "$HERMES_UI" == native ]]; then
    if [[ $action == start ]] && webapp_ready local 2>/dev/null && cli webapp --status 2>/dev/null | grep -F "Serving at $WEBAPP_URL" >/dev/null; then
      remember_port
      ok "Webapp $WEBAPP_URL — already running" "Webapp 已在執行 $WEBAPP_URL"
      return 0
    fi
    if [[ "$action" == restart ]]; then cli gateway restart --detach; fi
    # Never copy a single-use browser credential to the service logs.
    cli webapp --host 127.0.0.1 --port "$WEBAPP_PORT" --no-open >/dev/null ||
      { cli webapp --status || true; fail "Webapp failed. Run $0 open for details"; }
    webapp_ready local || fail "Webapp unavailable at $WEBAPP_URL" "無法連線至 Webapp $WEBAPP_URL"
    remember_port
    ok "Webapp $WEBAPP_URL — use $0 open to sign in" "Webapp 已就緒 $WEBAPP_URL，執行 $0 open 登入"
  else
    start_api "$action"
  fi
}

status_summary() {
  local system_status status dns url
  printf 'Hermes UI            : %s\n' "$HERMES_UI"
  if [[ "$HERMES_UI" == native ]]; then
    if webapp_ready local 2>/dev/null; then ok "Webapp healthy: $WEBAPP_URL"; else warn "Webapp offline: $WEBAPP_URL"; fi
  else
    docker container inspect -f 'Open WebUI running={{.State.Running}}' "$OPENWEBUI_CONTAINER" || true
    if curl -fsS --max-time 3 "${HERMES_API_HEALTH_URL:-http://$(docker_api_host):8642/health}" >/dev/null; then ok "API healthy"; else warn "API offline"; fi
  fi
  if [[ $TS_ENABLED == 0 ]]; then
    [[ -S $TS_SOCKET ]] || return 0
    warn '本次已略過 VPN，但舊節點仍存在，請核對以下路由。'
  fi
  if system_status="$(system_ts_status_json)" && [[ -n "$system_status" ]] && printf '%s' "$system_status" | python3 -m json.tool >/dev/null 2>&1; then
    print_tailscale_node_summary "Tailscale system" "$system_status" "default system socket"
  else
    printf '%-20s: unavailable (plain tailscale CLI/system daemon)\n' "Tailscale system"
  fi
  if status="$(get_valid_ts_status_json 2 2>/dev/null)"; then
    dns="$(printf '%s' "$status" | json_field Self.DNSName | sed 's/\.$//')"
    print_tailscale_node_summary "Tailscale project" "$status" "$TS_SOCKET"
    if [[ -z $dns ]]; then
      warn 'Cannot inspect project Serve: missing MagicDNS name'
    elif url="$(serve_target "$dns" 2>&1)"; then
      printf 'Project HTTPS        : https://%s → %s\n' "$dns" "${url:-unconfigured}"
    else
      warn "Cannot verify project Serve for https://$dns: ${url:-inspection failed}"
    fi
  else
    printf '%-20s: unavailable\n' "Tailscale project"
    printf '  Socket            : %s\n' "$TS_SOCKET"
  fi

}

start_stack() {
  start_hermes "${1:-start}"
  if [[ "$HERMES_UI" == openwebui ]]; then
    ensure_openwebui "${1:-start}"
  fi
  if [[ "$TS_ENABLED" == 1 ]]; then
    start_node
    if [[ $GUIDED == 1 && $HERMES_UI == native ]]; then configure_mobile; fi
    ensure_tailscale_serve
  fi
  next_steps
}

stop_node() {
  local pid
  if [[ -S $TS_SOCKET && -x $TS_BIN ]] && ts_status_json >/dev/null; then
    "$TS_BIN" --socket="$TS_SOCKET" down
  fi
  if [[ -f "$TS_PID_FILE" ]]; then
    pid="$(cat "$TS_PID_FILE")"
    if [[ "$pid" =~ ^[1-9][0-9]*$ ]] && grep -Fzxq -- "--socket=$TS_SOCKET" "/proc/$pid/cmdline" 2>/dev/null; then
      kill "$pid"
    fi
    rm -f "$TS_PID_FILE"
  fi
}

install_cli_wrapper() {
  mkdir -p "$USER_BIN_DIR"
  if [[ -e "$HERMES_CLI_WRAPPER" || -L "$HERMES_CLI_WRAPPER" ]]; then
    [[ "$HERMES_CLI_WRAPPER" -ef "$HERMES_CLI" ]] || grep -Fq "$HERMES_CLI" "$HERMES_CLI_WRAPPER" || warn "Existing hermes command preserved. Use $0 cli instead."
  else
    ln -s "$HERMES_CLI" "$HERMES_CLI_WRAPPER"
  fi
}

install_all() {
  mkdir -p "$HERMES_HOME" "$HERMES_LOG_DIR"
  install_hermes_repo
  if [[ $HERMES_UI == native ]]; then install_cli_wrapper; fi
  if [[ "$TS_ENABLED" == 1 ]]; then install_tailscale_static; fi
  if [[ "$HERMES_UI" == openwebui ]]; then prepare_api; install_openwebui_container; fi
  ok "Installed. Configure your provider with $0 cli setup, then run $0 up"
}

install_autostart() {
  mkdir -p "$AUTOSTART_DIR"
  cat >"$AUTOSTART_FILE" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Hermes QuicklyLaunch
Exec=env HERMES_UI=$HERMES_UI TS_ENABLED=$TS_ENABLED "$SCRIPT_DIR/run.sh" up --batch
Terminal=true
X-GNOME-Autostart-enabled=true
DESKTOP
  ok "Autostart file written: $AUTOSTART_FILE"
}

doctor() {
  printf 'Project: %s\nUI: %s\nHermes: %s (%s)\nHome: %s\n' "$SCRIPT_DIR" "$HERMES_UI" "$HERMES_REPO" "$HERMES_REF" "$HERMES_HOME"
  local tool
  for tool in curl python3 git uv; do have "$tool" && ok "$tool available" || warn "$tool missing"; done
  if [[ -x "$HERMES_CLI" ]]; then cli --version; else warn "Run $0 install"; fi
  if [[ "$TS_ENABLED" == 1 ]]; then
    [[ -x "$TS_BIN" && -x "$TSD_BIN" ]] && ok "Tailscale: $TS_BIN" || warn "Project Tailscale missing"
  fi
  if [[ "$HERMES_UI" == openwebui ]]; then have docker && ok "docker available" || warn "Docker missing"; fi
}

usage() {
  cat <<HELP
Usage: $0 <command> [--native|--conduit] [--local|--tailscale] [arguments]

啟動與診斷
  up                         互動精靈；--wizard 強制問答，--batch 沿用已選模式
  plan                       唯讀預覽版本、設定位置、服務、網路
  install / doctor           安裝選定版本 / 檢查依賴
  start / local / restart    直接啟動 / 略過 VPN / 重啟選定服務
  open / status / check      本機登入或網址 / 節點與轉發 / 健康檢查
  logs / stop                最近紀錄（勿公開） / 停止此組服務
  update / rebuild           同步固定版本 / 額外重建舊版容器（先備份）

模型、API 與登入
  model [--refresh]          供應商登入及預設模型；已啟動請再 restart
  chat [-m MODEL]            前景對話；-m 僅指定本次模型
  api [start|restart|status] 啟用或驗證 /v1/models；API 與 Gateway 共用程序
  login / connect            原生：Nous 授權 / 註冊並啟用專案 HTTPS
  cli [args...]              呼叫選定的 Hermes，如 cli setup、cli auth add PROVIDER

進階與開發
  test                       語法檢查與隔離回歸測試
  install-autostart / install-cli / install-openwebui
  hermes-{start,stop,restart}  tailscale-{start,stop,status}
  docker-{start,stop,restart,logs}  up-ngrok（舊版，公開網址，前景執行）
目前：HERMES_UI=$HERMES_UI TS_ENABLED=$TS_ENABLED HERMES_REF=$HERMES_REF
詳見 README.zh-TW.md 及 spec/RUNTIME.md。
HELP
}

case "$MODE" in
  install|setup|bootstrap) install_all ;;
  plan) show_plan ;;
  test)
    cd "$SCRIPT_DIR"
    for f in ./*.sh tests/*.sh; do bash -n "$f"; done
    mkdir -p "${TMPDIR:-$HOME_DIR/.cache}"
    for f in tests/test_*.sh; do
      env -i HOME="$HOME_DIR" PATH="$PATH" TMPDIR="${TMPDIR:-$HOME_DIR/.cache}" bash "$f" </dev/null
    done ;;
  model) cli model "$@"; echo "新對話使用新模型；若服務已在執行，請執行 $0 restart。" ;;
  chat) cli chat "$@" ;;
  api) api_command "$@" ;;
  check) exec "$SCRIPT_DIR/healthcheck.sh" "$@" ;;
  up|start)
    START_ACTION=start
    if [[ $GUIDED == 1 ]]; then wizard_prepare; fi
    if [[ $GUIDED == 1 ]]; then start_stack "$START_ACTION"; else start_stack "$START_ACTION" </dev/null; fi ;;
  local) TS_ENABLED=0; start_stack ;;
  open)
    if [[ $HERMES_UI == native ]]; then cli webapp --host 127.0.0.1 --port "$WEBAPP_PORT"
    else echo "$OPENWEBUI_LOCAL_URL"; fi ;;
  login)
    [[ $HERMES_UI == native ]] || fail 'Conduit 使用 Open WebUI 帳號。原生版請用 login --native。'
    cli auth add nous ;;
  cli) cli "$@" ;;
  connect)
    [[ "$HERMES_UI" == native && "$TS_ENABLED" == 1 ]] || fail "Requires native mode and Tailscale"
    start_node
    configure_mobile
    ensure_tailscale_serve
    next_steps ;;
  restart) start_stack restart ;;
  update|rebuild)
    install_hermes_repo
    if [[ "$HERMES_UI" == openwebui && "$MODE" == rebuild ]]; then
      prepare_api
      rebuild_openwebui_container
    fi
    start_stack restart ;;
  status) status_summary ;;
  doctor) doctor ;;
  logs)
    if [[ "$HERMES_UI" == openwebui ]]; then docker logs --tail 80 "$OPENWEBUI_CONTAINER" || true; fi
    tail -n 80 "$HERMES_LOG_DIR/gateway.log" "$HERMES_LOG_DIR/agent.log" "$TS_LOG" 2>/dev/null || true ;;
  stop|down)
    if [[ "$TS_ENABLED" == 1 ]]; then stop_node; fi
    if [[ $HERMES_UI == openwebui ]] && docker container inspect "$OPENWEBUI_CONTAINER" >/dev/null 2>&1; then docker stop "$OPENWEBUI_CONTAINER"; fi
    cli gateway stop ;;
  install-cli) [[ $HERMES_UI == native ]] || fail 'Use cli --conduit instead'; install_cli_wrapper ;;
  install-autostart) install_autostart ;;
  hermes-start) start_hermes ;;
  hermes-stop) cli gateway stop ;;
  hermes-restart) start_hermes restart ;;
  tailscale-start) start_node; ensure_tailscale_serve ;;
  tailscale-stop) stop_node ;;
  tailscale-status) TS_ENABLED=1; status_summary ;;
  install-openwebui) exec "$SCRIPT_DIR/run.sh" install --conduit ;;
  docker-start) exec "$SCRIPT_DIR/run.sh" start --conduit --local ;;
  docker-stop) docker stop "$OPENWEBUI_CONTAINER" ;;
  docker-restart) exec "$SCRIPT_DIR/run.sh" restart --conduit --local ;;
  docker-logs) docker logs --tail 100 "$OPENWEBUI_CONTAINER" ;;
  up-ngrok|start-ngrok)
    [[ "$HERMES_UI" == openwebui ]] || fail "ngrok is only available for Open WebUI"
    require_command ngrok
    TS_ENABLED=0
    start_stack
    openwebui_protected || fail 'Create an administrator locally and enable authentication first.'
    exec ngrok http "$NGROK_PORT" ;;
  help|-h|--help) usage ;;
  *) usage; exit 1 ;;
esac