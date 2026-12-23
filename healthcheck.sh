#!/usr/bin/env bash
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/settings.sh"
FIX_DNS="0"

for arg in "$@"; do
  case "$arg" in
    --fix-dns) FIX_DNS="1" ;;
    -h|--help)
      cat <<EOF
Usage: $0 [--fix-dns]

Checks the native Webapp by default. Use TS_ENABLED=0 for local-only
checks, HERMES_UI=openwebui for Docker and the optional API.

Options:
  --fix-dns    If MagicDNS lookup fails, also try: tailscale set --accept-dns=true
EOF
      exit 0
      ;;
    *) echo "Unknown argument: $arg" >&2; exit 2 ;;
  esac
done

GREEN=$'\033[32m'; YELLOW=$'\033[33m'; RED=$'\033[31m'; BLUE=$'\033[34m'; NC=$'\033[0m'
PASS=0; WARN=0; FAIL=0

section() { printf '\n%s%s%s\n' "$BLUE" "$1" "$NC"; }
ok() { PASS=$((PASS+1)); printf '%b[ OK ]%b %s\n' "$GREEN" "$NC" "$1"; }
warn() { WARN=$((WARN+1)); printf '%b[WARN]%b %s\n' "$YELLOW" "$NC" "$1"; }
fail() { FAIL=$((FAIL+1)); printf '%b[FAIL]%b %s\n' "$RED" "$NC" "$1"; }
info() { printf '       %s\n' "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }

curl_code() {
  local url="$1"
  # Check this service, not the external identity provider behind a redirect.
  local code
  if code=$(curl -q --noproxy '*' --connect-timeout 4 --max-time 10 -sS -o "$tmp/body" -w '%{http_code}' "$url" 2>"$tmp/err"); then
    printf '%s' "$code"
  else
    printf '000'
  fi
}

page_title() {
  python3 - "$1" <<'PY' 2>/dev/null || true
from pathlib import Path
from html.parser import HTMLParser
import sys
class P(HTMLParser):
    def __init__(self):
        super().__init__(); self.in_title=False; self.parts=[]
    def handle_starttag(self, tag, attrs):
        if tag.lower() == 'title': self.in_title=True
    def handle_endtag(self, tag):
        if tag.lower() == 'title': self.in_title=False
    def handle_data(self, data):
        if self.in_title: self.parts.append(data.strip())
p=P()
p.feed(Path(sys.argv[1]).read_text(errors='ignore'))
print(' '.join([x for x in p.parts if x])[:120])
PY
}

json_field() {
  local path="$1"
  python3 -c '
import json, sys
parts=[p for p in sys.argv[1].split(".") if p]
try:
    obj=json.load(sys.stdin)
except Exception:
    sys.exit(1)
for part in parts:
    if isinstance(obj, dict): obj=obj.get(part)
    else: obj=None; break
if obj is None: print("")
elif isinstance(obj, bool): print("true" if obj else "false")
else: print(obj)
' "$path"
}

resolve_host() {
  local host="$1"
  if have resolvectl; then
    resolvectl query "$host" 2>/dev/null | sed -nE 's/^.*: ([0-9a-fA-F:.]+)[[:space:]].*$/\1/p' | head -n 5
  elif have getent; then
    getent ahosts "$host" | awk '{print $1}' | sort -u | head -n 5
  else
    python3 - "$host" <<'PY' 2>/dev/null || true
import socket, sys
for item in socket.getaddrinfo(sys.argv[1], None):
    print(item[4][0])
PY
  fi
}

check_prereqs() {
  section "Prerequisites"
  have curl && ok "curl is available" || fail "curl not found"
  have python3 && ok "python3 is available" || fail "python3 not found"
  if [[ "$HERMES_UI" == openwebui ]]; then
    have docker && ok "docker available" || fail "docker missing"
  fi
  if [[ "$TS_ENABLED" == 1 ]]; then
    [[ -x "$TS_BIN" ]] && ok "Tailscale CLI: $TS_BIN" || fail "Tailscale CLI missing"
    [[ -S "$TS_SOCKET" ]] || warn "Tailscale socket missing: $TS_SOCKET"
  fi
}

check_webapp() {
  section "Hermes Webapp"
  if [[ -x "$HERMES_CLI" ]] && "$HERMES_CLI" webapp --status; then
    ok "Webapp CLI status"
  else
    fail "Check the project installation and gateway"
  fi
  if webapp_ready local && [[ $(curl_code "$WEBAPP_URL/") =~ ^(200|302|303|307|308)$ ]]; then
    ok "Gateway and Webapp respond on $WEBAPP_URL"
  else
    fail "Webapp offline or unexpected listener"
  fi
}

check_openwebui() {
  section "Open WebUI"
  local running policy code title
  if have docker; then
    running="$(docker container inspect -f '{{.State.Running}}' "$OPENWEBUI_CONTAINER" 2>/dev/null || true)"
    policy="$(docker container inspect -f '{{.HostConfig.RestartPolicy.Name}}' "$OPENWEBUI_CONTAINER" 2>/dev/null || true)"
    [[ -n "$running" ]] && ok "container '$OPENWEBUI_CONTAINER' exists" || fail "container '$OPENWEBUI_CONTAINER' not found"
    [[ "$running" == "true" ]] && ok "container is running" || fail "container is not running"
    [[ "$policy" == "always" ]] && ok "restart policy is always" || warn "restart policy is '${policy:-unknown}'"
  fi
  code="$(curl_code "$OPENWEBUI_LOCAL_URL")"
  if [[ "$code" =~ ^[23] ]]; then
    ok "local URL responds: $OPENWEBUI_LOCAL_URL ($code)"
    title="$(page_title "$tmp/body")"
    [[ -n "$title" ]] && info "title: $title"
  else
    fail "local URL failed: $OPENWEBUI_LOCAL_URL (http=${code:-none}, err=$(tr '\n' ' ' <"$tmp/err" 2>/dev/null))"
  fi
}

check_hermes() {
  section "Hermes API"
  local host
  host="$(docker_api_host)" || { fail "Cannot inspect Docker bridge"; return; }
  if [[ "$(curl_code "${HERMES_API_HEALTH_URL:-http://$host:8642/health}")" == 200 ]]; then
    ok "Hermes API healthy"
  else
    fail "Hermes API unavailable"
  fi
  if container_models; then
    ok "Container can authenticate to the model endpoint"
  else
    fail "Check container URL and API key"
  fi
}

check_tailscale() {
  section "Tailscale"
  local status_json backend dns_name ips serve_proxy host url code title resolved
  if [[ ! -x "${TS_BIN:-}" ]]; then
    fail "skip Tailscale checks: TS_BIN missing"
    return
  fi

  if have timeout; then
    status_json="$(timeout "$TS_STATUS_TIMEOUT" "$TS_BIN" --socket="$TS_SOCKET" status --json 2>/dev/null || true)"
  else
    status_json="$($TS_BIN --socket="$TS_SOCKET" status --json 2>/dev/null || true)"
  fi

  if [[ -z "$status_json" ]] || ! printf '%s' "$status_json" | python3 -m json.tool >/dev/null 2>&1; then
    fail "tailscale status --json failed via socket $TS_SOCKET"
    return
  fi

  backend="$(printf '%s' "$status_json" | json_field BackendState || true)"
  dns_name="$(printf '%s' "$status_json" | json_field Self.DNSName | sed 's/\.$//' || true)"
  ips="$(printf '%s' "$status_json" | json_field TailscaleIPs || true)"
  [[ "$backend" == "Running" ]] && ok "backend is Running" || fail "backend is '${backend:-unknown}'"
  [[ -n "$dns_name" ]] && ok "MagicDNS name: $dns_name" || fail "Self.DNSName missing"
  [[ -n "$ips" ]] && info "Tailscale IPs: $ips"

  if serve_proxy="$(serve_target "$dns_name")" && [[ "$serve_proxy" == "$EXPECTED_PROXY" ]]; then
    ok "HTTPS root proxies to $serve_proxy"
  else
    fail "Expected HTTPS root proxy $EXPECTED_PROXY, found ${serve_proxy:-none}"
  fi

  if [[ -n "$dns_name" ]]; then
    host="$dns_name"
    resolved="$(resolve_host "$host" | tr '\n' ' ' | sed 's/ *$//')"
    if [[ -n "$resolved" ]]; then
      ok "local DNS resolves $host"
      info "resolved IPs: $resolved"
    else
      fail "local DNS cannot resolve $host"
      info "Likely fix: tailscale set --accept-dns=true"
      if [[ "$FIX_DNS" == "1" ]]; then
        if "$TS_BIN" --socket="$TS_SOCKET" set --accept-dns=true >/dev/null 2>&1; then
          ok "ran: $TS_BIN --socket=$TS_SOCKET set --accept-dns=true"
        else
          warn "--fix-dns was requested but accept-dns command failed"
        fi
      fi
    fi

    url="https://$host/"
    if [[ "$HERMES_UI" == native ]]; then
      if webapp_ready remote && webapp_ready public "https://$host" &&
         [[ "$("$HERMES_CLI" config get webapp.public_url)" == "https://$host" ]]; then
        ok "Webapp requires sign-in at https://$host"
      else
        fail "Check Webapp sign-in, public URL and TLS"
      fi
    fi
    if [[ $HERMES_UI == openwebui ]] && ! openwebui_protected; then
      fail 'Check Open WebUI authentication and local administrator setup'
    fi
    code="$(curl_code "$url")"
    if [[ "$code" =~ ^[23] ]]; then
      ok "Project HTTPS responds from this machine: $url ($code)"
      title="$(page_title "$tmp/body")"
      [[ -n "$title" ]] && info "title: $title"
    else
      fail "Project HTTPS failed from this machine: $url (http=${code:-none}, err=$(tr '\n' ' ' <"$tmp/err" 2>/dev/null))"
    fi
  fi
}

main() {
  tmp="$(mktemp -d)" || exit 1
  trap 'rm -f "$tmp/body" "$tmp/err"; rmdir "$tmp"' EXIT
  printf 'Hermes health check (%s)\n' "$HERMES_UI"
  check_prereqs
  if [[ "$HERMES_UI" == native ]]; then
    check_webapp
  else
    check_openwebui
    check_hermes
  fi
  if [[ "$TS_ENABLED" == 1 ]]; then check_tailscale; fi

  section "Summary"
  printf 'PASS=%s WARN=%s FAIL=%s\n' "$PASS" "$WARN" "$FAIL"
  if [[ "$FAIL" -gt 0 ]]; then
    printf '%bHealth check failed.%b\n' "$RED" "$NC"
    exit 1
  fi
  if [[ "$WARN" -gt 0 ]]; then
    printf '%bHealth check passed with warnings.%b\n' "$YELLOW" "$NC"
    exit 0
  fi
  printf '%bEverything looks healthy.%b\n' "$GREEN" "$NC"
}

main "$@"