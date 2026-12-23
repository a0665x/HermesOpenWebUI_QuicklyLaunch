# shellcheck shell=bash
# Read only two enum values, never evaluate a .env or a saved command.
HOME_DIR="${HOME:?HOME is required}"
TS_ROOT="${TS_ROOT:-$HOME_DIR/.local/tailscale}"
TS_SOCKET="${TS_SOCKET:-$TS_ROOT/tailscaled.sock}"
QUICK_STATE="${QUICK_STATE:-$SCRIPT_DIR/runtime/selection}"
saved_ui=native
saved_ts=0
if [[ -S $TS_SOCKET ]]; then saved_ts=1; fi
if [[ -f $QUICK_STATE ]]; then
  read -r saved_ui saved_ts <"$QUICK_STATE" || exit 2
  case "$saved_ui:$saved_ts" in
    native:[01]|openwebui:[01]) ;;
    *) echo "Invalid selection: $QUICK_STATE; move it aside and retry" >&2; exit 2 ;;
  esac
fi
HERMES_UI="${HERMES_UI:-$saved_ui}"
TS_ENABLED="${TS_ENABLED:-$saved_ts}"
case "$HERMES_UI:$TS_ENABLED" in
  native:[01]|openwebui:[01]) ;;
  *) echo 'Use HERMES_UI=native|openwebui and TS_ENABLED=1|0' >&2; exit 2 ;;
esac
# The wizard runs before deriving checkout paths and listener ports.
if [[ ${GUIDED:-0} == 1 ]] && declare -F choose_mode >/dev/null; then choose_mode; fi
if [[ $HERMES_UI == native ]]; then
  HERMES_HOME="${HERMES_HOME:-$HOME_DIR/.hermes}"
  HERMES_REPO="${HERMES_REPO:-$SCRIPT_DIR/hermes-agent}"
  HERMES_REF="${HERMES_REF:-v1.0.8}"
else
  HERMES_HOME="${CLASSIC_HOME:-$HOME_DIR/.hermes-conduit}"
  HERMES_REPO="${CLASSIC_REPO:-$SCRIPT_DIR/hermes-agent-classic}"
  HERMES_REF=v0.23.6
fi
export HERMES_HOME HERMES_UI TS_ENABLED
HERMES_CLI="${HERMES_CLI:-$HERMES_REPO/.hermes/bin/hermes}"
HERMES_LOG_DIR="${HERMES_LOG_DIR:-$HERMES_HOME/logs}"
# Port history belongs to the project VPN node, not the current terminal or UI.
# First line = preferred port; previous Conduit ports still need protection.
validate_port() {
  [[ $1 =~ ^[1-9][0-9]{0,4}$ && $1 -le 65535 ]] ||
    { echo "Invalid $2 port; expected 1–65535" >&2; exit 2; }
}
read_ports() {
  local file=$1 port
  local -n ports=$2
  ports=()
  [[ -e $file ]] || return 0
  if [[ ! -f $file || ! -s $file ]] || ! mapfile -t ports <"$file"; then
    echo "Unreadable port history: $file" >&2; exit 2
  fi
  for port in "${ports[@]}"; do validate_port "$port" "$file"; done
}
read_ports "$TS_ROOT/quicklaunch-native.ports" native_ports
read_ports "$TS_ROOT/quicklaunch-openwebui.ports" classic_ports
WEBAPP_PORT="${WEBAPP_PORT:-${native_ports[0]:-9120}}"
OPENWEBUI_HOST_PORT="${OPENWEBUI_HOST_PORT:-${classic_ports[0]:-3000}}"
validate_port "$WEBAPP_PORT" WEBAPP_PORT
validate_port "$OPENWEBUI_HOST_PORT" OPENWEBUI_HOST_PORT
WEBAPP_URL="http://127.0.0.1:$WEBAPP_PORT"
OPENWEBUI_CONTAINER="${OPENWEBUI_CONTAINER:-open-webui}"
OPENWEBUI_LOCAL_URL="http://127.0.0.1:$OPENWEBUI_HOST_PORT"
TS_STATUS_TIMEOUT="${TS_STATUS_TIMEOUT:-5}"
TS_DIR="$(find "$TS_ROOT" -maxdepth 1 -type d -name 'tailscale_*' 2>/dev/null | sort -V | tail -n 1 || true)"
TS_BIN="${TS_BIN:-${TS_DIR:+$TS_DIR/tailscale}}"
TSD_BIN="${TSD_BIN:-${TS_DIR:+$TS_DIR/tailscaled}}"
if [[ "$HERMES_UI" == native ]]; then
  TS_SERVE_PORT="$WEBAPP_PORT"
else
  TS_SERVE_PORT="$OPENWEBUI_HOST_PORT"
fi
EXPECTED_PROXY="http://127.0.0.1:$TS_SERVE_PORT"

# Bind the optional API only on Docker's default bridge, reachable by
# host.docker.internal, without opening a key-protected API on every NIC.
docker_api_host() {
  docker network inspect bridge -f '{{(index .IPAM.Config 0).Gateway}}'
}

webapp_ready() {
  local scope="$1" url="${2:-$WEBAPP_URL}"
  curl -fsS --max-time 6 "$url/api/status" | python3 -c '
import json, sys
try:
    s=json.load(sys.stdin)
    # The public status response intentionally omits the bind address.
    ready=s.get("gateway_running") is True
    if sys.argv[1]!="public":
        ready=ready and s.get("bound_host")=="127.0.0.1"
    if sys.argv[1] in ("remote", "public"):
        ready=ready and s.get("auth_required") is True and bool(s.get("auth_providers"))
    sys.exit(0 if ready else 1)
except (ValueError, AttributeError):
    sys.exit(1)' "$scope"
}

# Look only at the project hostname and HTTPS root, never the first proxy.
serve_target() {
  "$TS_BIN" --socket="$TS_SOCKET" serve status --json | python3 -c '
import json,sys
try: s=json.load(sys.stdin)
except ValueError: sys.exit("Invalid Serve response")
if s is None: s={}
if not isinstance(s,dict): sys.exit("Invalid Serve response")
host=sys.argv[1]+":443"
if (s.get("AllowFunnel") or {}).get(host):
    sys.exit("Funnel is enabled on this host. Private Serve required.")
root=(s.get("Web") or {}).get(host,{}).get("Handlers",{}).get("/")
if root is None:
    if "443" in (s.get("TCP") or {}): sys.exit("Port 443 already in use")
else:
    print(root.get("Proxy") or "occupied")' "$1"
}

# Unlike route replacement, exposure can occur on any path, host or TCP port.
openwebui_port_private() {
  "$TS_BIN" --socket="$TS_SOCKET" serve status --json | python3 -c '
import json,sys
from urllib.parse import urlsplit
port=int(sys.argv[1])
def check(node):
    if any((node.get("AllowFunnel") or {}).values()): sys.exit(1)
    for key in ("Proxy","TCPForward"):
        value=node.get(key)
        if not value: continue
        url=urlsplit(value if "://" in value else "//"+value)
        if (url.port or (443 if url.scheme=="https" else 80))==port: sys.exit(1)
    return node
try:
    config=json.load(sys.stdin,object_hook=check)
    if config is not None and not isinstance(config,dict): sys.exit(1)
except (AttributeError,TypeError,ValueError): sys.exit(1)' "${1:-$OPENWEBUI_HOST_PORT}"
}

# The first Open WebUI signup owns the instance. Never offer it to the tailnet.
openwebui_protected() {
  local config rc port=${2:-$OPENWEBUI_HOST_PORT}
  config=$(curl -q --noproxy '*' -fsS --max-time 5 "http://127.0.0.1:$port/api/config") || {
    rc=$?
    # Only a failed loopback connection is safe for native; not HTTP errors or timeouts.
    [[ ${1:-} == allow-closed && $rc == 7 ]]
    return
  }
  python3 -c '
import json,sys
s=json.load(sys.stdin)
sys.exit(0 if s.get("features",{}).get("auth") is True and not s.get("onboarding") else 1)' <<<"$config"
}

container_models() {
  docker exec "$OPENWEBUI_CONTAINER" python -c '
import os, http.client,json
if os.environ.get("OPENAI_API_BASE_URL")!="http://host.docker.internal:8642/v1": raise SystemExit(1)
conn=http.client.HTTPConnection("host.docker.internal",8642,timeout=6)
conn.request("GET","/v1/models",headers={"Authorization":"Bearer "+os.environ["OPENAI_API_KEY"]})
r=conn.getresponse()
if r.status!=200 or not isinstance(json.load(r).get("data"),list): raise SystemExit(1)' 2>/dev/null
}