# shellcheck shell=bash
# Two adapters, one protocol: private localhost or the Docker bridge, never wildcard.
api_address() {
  API_HOST=127.0.0.1
  if [[ $HERMES_UI == openwebui ]]; then
    require_command docker
    API_HOST=$(docker_api_host) || fail 'Docker bridge unavailable; check docker info'
    python3 -c 'import ipaddress,sys
ip=ipaddress.IPv4Address(sys.argv[1]); sys.exit(0 if ip.is_private and not ip.is_unspecified and not ip.is_loopback else 1)' "$API_HOST" || fail 'Expected private Docker IPv4 bridge'
  fi
  API_URL="http://$API_HOST:8642"
}

# A generated secret travels only over a pipe, never in argv or the printed plan.
load_api_key() {
  API_KEY_LOCAL=$(python3 - "$HERMES_ENV" "$1" <<'PY'
import fcntl, pathlib, re, secrets, sys
path = pathlib.Path(sys.argv[1])
create = sys.argv[2] == 'create'
if not create and not path.is_file():
    sys.exit('API not configured')
with path.open('a+' if create else 'r') as f:
    fcntl.flock(f, fcntl.LOCK_EX if create else fcntl.LOCK_SH)
    f.seek(0)
    values = re.findall(r'^[ \t]*(?:export[ \t]+)?API_SERVER_KEY[ \t]*=(.*)$', f.read(), re.M)
    if not values and create:
        key = secrets.token_hex(32)
        f.write('\nAPI_SERVER_KEY=' + key + '\n')
    elif len(values) == 1:
        key = values[0].strip().strip('"').strip("'")
    else:
        sys.exit('Missing or duplicate API_SERVER_KEY')
    if not re.fullmatch(r'[a-zA-Z0-9._~+/=-]{16,}', key):
        sys.exit('Invalid API_SERVER_KEY. Check the selected Hermes .env locally.')
    print(key)
PY
  ) || fail "Check $HERMES_ENV (never paste keys into chat)."
}

prepare_api() {
  api_address
  mkdir -p "$HERMES_HOME"
  # Persist the nonsecret bind settings through Hermes, including service restarts.
  cli config set API_SERVER_HOST "$API_HOST" >/dev/null
  cli config set API_SERVER_PORT 8642 >/dev/null
  load_api_key create
}

api_ready() {
  curl -q --noproxy '*' -fsS --max-time 3 "$API_URL/health" >/dev/null 2>&1 &&
    printf 'Authorization: Bearer %s\n' "$API_KEY_LOCAL" |
      curl -q --noproxy '*' -fsS --max-time 4 -H @- "$API_URL/v1/models" 2>/dev/null |
      python3 -c 'import sys,json
try: sys.exit(0 if isinstance(json.load(sys.stdin).get("data"),list) else 1)
except (ValueError, AttributeError): sys.exit(1)'
}
start_api() {
  prepare_api
  if [[ ${1:-start} == restart ]] || ! api_ready; then
    step 'Reloading the selected Gateway (shared by its UI and API)' "重新載入介面與 API 共用的 Gateway"
    cli gateway restart --detach
    for _ in {1..30}; do
      if api_ready; then break; fi
      sleep 2
    done
  fi
  api_ready || fail "API authentication failed: $API_URL/v1/models. Check $0 logs and port 8642."
  ok "Hermes API: $API_URL/v1 (authenticated /models)" "Hermes API 已通過驗證 $API_URL/v1"
}
api_command() {
  case ${1:-status} in
    start|restart) start_api "$1" ;;
    status)
      api_address
      load_api_key read
      api_ready || fail "API unavailable: $API_URL/v1; run $0 api start"
      ok "Authenticated: $API_URL/v1/models" ;;
    *) fail 'api [start|restart|status] — the listener shares the selected Gateway' ;;
  esac
}
