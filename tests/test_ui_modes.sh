#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" PATH="$tmp/bin:$PATH" HERMES_HOME="$tmp/home" HERMES_CLI="$tmp/bin/hermes"
export TS_ROOT="$tmp/ts" TS_BIN="$tmp/bin/tailscale" TSD_BIN="$tmp/bin/tailscaled"
export TS_ENABLED=0 HERMES_UI=native QUICK_STATE="$tmp/choice"
mkdir -p "$tmp/bin"
cat >"$HERMES_CLI" <<'SH'
#!/usr/bin/env bash
echo "$*" >>"$HOME/commands"
case "$*" in
  "config get model.default") echo test-model ;;
  "config get model.provider") echo test-provider ;;
  "webapp register"*) touch "$HOME/registered" ;;
  "webapp --host"*) echo "private-sign-in-link" ;;
  "config get webapp.public_url") echo "https://demo.example.ts.net" ;;
esac
SH
cat >"$tmp/bin/curl" <<'SH'
#!/usr/bin/env bash
echo "$*" >>"$HOME/requests"
if [[ "$*" == *api/config* ]]; then
  if [[ -n ${UNSAFE_PORT:-} && $* == *":$UNSAFE_PORT/api/config"* ]]; then ONBOARDING=true; fi
  if [[ ${CONFIG_ERROR:-0} != 0 ]]; then exit "$CONFIG_ERROR"; fi
  printf '{"onboarding":%s,"features":{"auth":%s}}' "${ONBOARDING:-false}" "${WEBUI_AUTH:-true}"
elif [[ "$*" == *api/status* ]]; then
  if [[ -e $HOME/registered ]]; then AUTH=true; fi
  if [[ "$*" == *https://* ]]; then
    printf '{"gateway_running":true,"auth_required":true,"auth_providers":["nous"]}'
    exit 0
  fi
  printf '{"gateway_running":true,"auth_required":%s,"auth_providers":["nous"],"bound_host":"127.0.0.1"}' "${AUTH:-false}"
elif [[ "$*" == */v1/models* ]]; then
  echo '{"data":[]}'
elif [[ "$*" == *http_code* ]]; then
  # An OAuth redirect is a healthy response. Do not depend on third-party pages.
  if [[ $* == *9120/* && ${AUTH:-false} == true ]]; then
    if [[ " $* " == *' -L '* ]]; then echo 000; exit 28; fi
    echo 302
  else
    echo 200
  fi
fi
SH
cat >"$tmp/bin/docker" <<'SH'
#!/usr/bin/env bash
echo "$*" >>"$HOME/docker.log"
if [[ $* == 'container inspect '* && -e $HOME/missing ]]; then exit 1; fi
case "$*" in
  "info") exit 0 ;;
  "network inspect"*) echo 172.17.0.1 ;;
  'rm '*) touch "$HOME/missing" ;;
  'run '*) rm -f "$HOME/missing" ;;
  *Mounts*) echo open-webui ;;
  *'{{.Name}}'*) echo /open-webui ;;
  *PortBindings*) printf '{"8080/tcp":[{"HostIp":"%s","HostPort":"%s"}]}' "${BIND_IP:-127.0.0.1}" "${FIXTURE_PORT:-3000}" ;;
  *State.Running*) echo "${RUNNING:-true}" ;;
  *RestartPolicy*) echo always ;;
esac
SH
cat >"$TS_BIN" <<'SH'
#!/usr/bin/env bash
echo "$*" >>"$HOME/ts.log"
case "$*" in
  *'serve status'*)
    if [[ ${SERVE_ERROR:-0} == 1 ]]; then exit 1; fi
    if [[ ! -s $HOME/proxy ]]; then echo '{}'; exit 0; fi
    if [[ "${FUNNEL:-0}" == 1 ]]; then
      echo '{"AllowFunnel":{"demo.example.ts.net:443":true}}'
      exit 0
    fi
    printf '{"Web":{"demo.example.ts.net:443":{"Handlers":{"/":{"Proxy":"%s"}}}}}' "$(cat "$HOME/proxy")" ;;
  *'serve --bg'*) echo "http://127.0.0.1:${!#}" >"$HOME/proxy" ;;
  *'status --json'*)
    if [[ -e $HOME/needslogin ]]; then
      echo '{"BackendState":"NeedsLogin","AuthURL":"https://example.org/approve"}'
      exit 0
    fi
    printf '{"BackendState":"%s","Self":{"DNSName":"demo.example.ts.net."}}' "${BACKEND:-Running}" ;;
esac
SH
printf '%s\n' '#!/bin/sh' 'echo "test: 100.64.0.1 -- link test"' >"$tmp/bin/resolvectl"
ln -s "$TS_BIN" "$TSD_BIN"
chmod +x "$tmp/bin/"*
./run.sh up --batch >"$tmp/start"
! grep -q private-sign-in-link "$tmp/start" || exit 1
./run.sh restart
grep -q '^gateway restart --detach$' "$tmp/commands"
./healthcheck.sh >"$tmp/health"
grep -q 'WARN=0 FAIL=0' "$tmp/health"
[[ ! -e "$tmp/docker.log" && ! -e "$HERMES_HOME/.env" ]]
if grep -qE '8642|3000| -k ' "$tmp/requests"; then exit 1; fi

export TS_ENABLED=1
echo http://127.0.0.1:3000 >"$tmp/proxy"
if ./run.sh tailscale-start >"$tmp/result"; then exit 1; fi
grep -q 'sign-in' "$tmp/result"
export AUTH=true
if FUNNEL=1 ./run.sh tailscale-start >"$tmp/result" 2>&1; then exit 1; fi
grep -q Funnel "$tmp/result"
if ./run.sh tailscale-start >"$tmp/result"; then exit 1; fi
grep -q 'TS_REPLACE_PROXY' "$tmp/result"
[[ "$(cat "$tmp/proxy")" == http://127.0.0.1:3000 ]]
TS_REPLACE_PROXY=http://127.0.0.1:3000 ./run.sh tailscale-start
[[ "$(cat "$tmp/proxy")" == http://127.0.0.1:9120 ]]

./healthcheck.sh >"$tmp/remote-health" || { cat "$tmp/remote-health"; exit 1; }
export CLASSIC_HOME="$HERMES_HOME" TS_ENABLED=0 HERMES_UI=openwebui
./run.sh up --batch
./healthcheck.sh >"$tmp/health"
grep -q 'WARN=0 FAIL=0' "$tmp/health"
grep -q '^API_SERVER_KEY=.' "$HERMES_HOME/.env"
grep -q '172.17.0.1:8642/health' "$tmp/requests"
grep -q 'exec open-webui' "$tmp/docker.log"
if BIND_IP=0.0.0.0 ./run.sh restart --conduit --local >"$tmp/block"; then exit 1; fi
grep -q loopback "$tmp/block"
if grep -q '^restart ' "$tmp/docker.log"; then echo 'FAIL: restarted before validating bindings'; exit 1; fi
./run.sh restart --conduit --local >"$tmp/result"
grep -qx 'restart open-webui' "$tmp/docker.log"
./run.sh model --conduit
grep -qx model "$tmp/commands"
./run.sh chat --conduit -m example
grep -qx 'chat -m example' "$tmp/commands"
./run.sh api --conduit start >"$tmp/report"
./run.sh api --conduit status >>"$tmp/report"
grep -q '172.17.0.1:8642/v1/models' "$tmp/requests"
[[ $(stat -c %a "$CLASSIC_HOME/.env") == 600 ]]
! grep -Eq '[[:xdigit:]]{64}' "$tmp/report" "$tmp/requests" "$tmp/commands" || exit 1
HERMES_HOME="$tmp/isolated" ./run.sh api --native start
grep -q '127.0.0.1:8642/v1/models' "$tmp/requests"

# Simulate an approved Tailscale node but missing Nous registration.
export HERMES_UI=native AUTH=false
: >"$tmp/proxy"
printf '1\n1\n2\ny\nn\ny\n' | ./run.sh up --wizard >"$tmp/wiz" || { cat "$tmp/wiz"; exit 1; }
grep -qx 'native 1' "$QUICK_STATE"
grep -qx 'auth add nous' "$tmp/commands"
grep -qx 'webapp register --public-url https://demo.example.ts.net' "$tmp/commands"
grep -q 'Self-Hosted' "$tmp/wiz"
grep -q '常用指令' "$tmp/wiz"
grep -q './run.sh cli auth add openai-codex' "$tmp/wiz"
[[ $(tail -1 "$tmp/wiz") == https://demo.example.ts.net ]]
[[ $(cat "$tmp/proxy") == http://127.0.0.1:9120 ]]
printf '2\n1\n2\ny\ny\n' | ./run.sh up --wizard >"$tmp/wiz" 2>&1
grep -q 'Codex Subscription' "$tmp/wiz"
grep -q 'Reusing verified' "$tmp/wiz"
grep -q 'Quick reference' "$tmp/wiz"
[[ $(tail -1 "$tmp/wiz") == https://demo.example.ts.net ]]
if tail -n +5 "$tmp/wiz" | grep -E '常用指令|目前模型|登入|private-sign-in-link'; then exit 1; fi
[[ $(grep -c '^auth add nous' "$tmp/commands") == 1 ]]
touch "$HOME/needslogin"
if ./run.sh up --native --tailscale >"$tmp/login"; then exit 1; else [[ $? == 2 ]]; fi
grep -q 'example.org/approve' "$tmp/login"
rm "$HOME/needslogin"
printf '1\n2\n1\ny\nn\n' | ./run.sh up --wizard >"$tmp/wiz"
grep -q Conduit "$tmp/wiz"
grep -q './run.sh docker-logs' "$tmp/wiz"
[[ $(tail -1 "$tmp/wiz") == http://127.0.0.1:3000 ]]
grep -qx 'openwebui 0' "$QUICK_STATE"
# A fresh Open WebUI must not grant its first visitor the administrator role.
if OPENWEBUI_HOST_PORT=3000@wrong.example ./run.sh open --conduit >"$tmp/result" 2>&1; then
  echo 'FAIL: the port redirected the loopback URL'; exit 1
fi
: >"$tmp/proxy"
: >"$tmp/ts.log"
if OPENWEBUI_HOST_PORT=3888 OPENWEBUI_LOCAL_URL=http://wrong.example ONBOARDING=true \
    ./run.sh tailscale-start --conduit >"$tmp/block"; then exit 1; fi
grep -q 'http://127.0.0.1:3888/api/config$' "$tmp/requests" || { echo 'FAIL: checked the wrong login endpoint'; exit 1; }
[[ ! -s $tmp/ts.log ]] || { echo 'FAIL: contacted project VPN before verifying onboarding'; exit 1; }
if ONBOARDING=true ./run.sh up --conduit --tailscale >"$tmp/block"; then exit 1; fi
grep -q '管理員' "$tmp/block"
[[ ! -s $tmp/proxy ]]
echo http://127.0.0.1:9120 >"$tmp/proxy"
printf '1\n2\n2\ny\nn\ny\n' | ./run.sh up --wizard >"$tmp/wiz"
[[ $(cat "$tmp/proxy") == http://127.0.0.1:3000 ]]
grep -q 'Conduit → 新增' "$tmp/wiz"
[[ $(tail -1 "$tmp/wiz") == https://demo.example.ts.net ]]
[[ $(grep -c '^auth add nous' "$tmp/commands") == 1 ]]
echo http://127.0.0.1:5660 >"$tmp/proxy"
if printf '1\n1\n2\ny\nn\ny\n' | ./run.sh up --wizard >"$tmp/block"; then exit 1; fi
[[ $(cat "$tmp/proxy") == http://127.0.0.1:5660 ]]
printf '2\n1\n1\ny\nn\n' | TS_ROOT="$tmp/custom-ts" WEBAPP_PORT=9212 ./run.sh up --wizard >"$tmp/wiz"
[[ $(tail -1 "$tmp/wiz") == http://127.0.0.1:9212 ]]
grep -q 'Open this URL' "$tmp/wiz"
! grep -q private-sign-in-link "$tmp/wiz" || exit 1
# A local decision needs an explicit way to disconnect an existing project VPN.
mkdir -p "$TS_ROOT"
python3 -c 'import socket,sys;s=socket.socket(socket.AF_UNIX);s.bind(sys.argv[1])' "$TS_ROOT/tailscaled.sock"
printf '1\n1\n1\ny\ny\nn\n' | ./run.sh up --wizard >"$tmp/wiz"
grep -q -- '--socket=.* down$' "$tmp/ts.log"
[[ $(cat "$QUICK_STATE") == 'native 0' ]]

# A previous Serve route survives --local and can expose a fresh administrator.
export CLASSIC_REPO="$tmp/classic"
mkdir -p "$CLASSIC_REPO/.git"
cat >"$tmp/bin/git" <<'SH'
#!/usr/bin/env bash
case $1 in
  remote) echo https://github.com/NousResearch/hermes-agent.git ;;
  rev-parse) echo a6d60eda2aa6d0bf59189a79647ca8e35600a141 ;;
esac
SH
printf '%s\n' '#!/bin/sh' 'echo /bin/true' >"$tmp/bin/uv"
chmod +x "$tmp/bin/git" "$tmp/bin/uv"
expect_blocked() {
  : >"$tmp/docker.log"
  if ./run.sh "$1" --conduit "$2" >"$tmp/block" 2>&1 ||
     grep -Eq '^(run|start|restart|stop|rm) ' "$tmp/docker.log" ||
     ! grep -q 'tailscale-stop' "$tmp/block" || ! grep -q -- '--local' "$tmp/block"; then
    echo "FAIL: unsafe container operation: $*"
    cat "$tmp/block" "$tmp/docker.log"
    exit 1
  fi
}
echo http://127.0.0.1:3000 >"$tmp/proxy"
touch "$tmp/missing"
expect_blocked start --local
expect_blocked install --tailscale
rm "$tmp/missing"
expect_blocked rebuild --local
RUNNING=false expect_blocked start --tailscale
ONBOARDING=true expect_blocked restart --local
WEBUI_AUTH=false expect_blocked restart --tailscale
SERVE_ERROR=1 RUNNING=false expect_blocked start --local
FUNNEL=1 RUNNING=false expect_blocked start --local
echo http://localhost:3000/ >"$tmp/proxy"
RUNNING=false expect_blocked restart --local
echo http://127.0.0.1:3000 >"$tmp/proxy"
./run.sh up --batch --conduit --tailscale >"$tmp/result"
./run.sh restart --conduit --local >"$tmp/result"
grep -qx 'restart open-webui' "$tmp/docker.log"
BACKEND=Stopped RUNNING=false ONBOARDING=true ./run.sh start --conduit --local >"$tmp/result"
grep -qx 'start open-webui' "$tmp/docker.log"

# Native shares the daemon: even before switching routes it can restore Conduit.
: >"$tmp/docker.log"
expect_no_reconnect() {
  : >"$tmp/ts.log"
  if BACKEND=Stopped ./run.sh "$1" --native --tailscale >"$tmp/block" 2>&1 ||
     grep -Eq ' up |--tun=| serve --bg ' "$tmp/ts.log" || ! grep -q 'Open WebUI' "$tmp/block"; then
    echo "FAIL: unsafe native reconnect: $1"
    cat "$tmp/block" "$tmp/ts.log"
    exit 1
  fi
}
ONBOARDING=true expect_no_reconnect tailscale-start
WEBUI_AUTH=false expect_no_reconnect connect
SERVE_ERROR=1 CONFIG_ERROR=28 expect_no_reconnect up
ONBOARDING=true ./run.sh up --native --local >"$tmp/result"
: >"$tmp/requests"
echo http://127.0.0.1:9120 >"$tmp/proxy"
ONBOARDING=true ./run.sh up --native --tailscale >"$tmp/result"
if grep -q '/api/config' "$tmp/requests"; then exit 1; fi
mkdir -p "$TS_ROOT/state"
touch "$TS_ROOT/state/tailscaled.state"
mv "$TS_ROOT/tailscaled.sock" "$tmp/offline.sock"
ONBOARDING=true expect_no_reconnect tailscale-start
[[ ! -s $tmp/ts.log ]] || { echo 'FAIL: touched offline VPN before verifying saved state'; exit 1; }
for rc in 7 0; do
  echo http://127.0.0.1:3000 >"$tmp/proxy"
  CONFIG_ERROR=$rc TS_REPLACE_PROXY=http://127.0.0.1:3000 ./run.sh tailscale-start --native >"$tmp/result"
  [[ $(cat "$tmp/proxy") == http://127.0.0.1:9120 ]]
done
[[ ! -s $tmp/docker.log ]]
mv "$tmp/offline.sock" "$TS_ROOT/tailscaled.sock"
echo http://127.0.0.1:9120 >"$tmp/proxy"
touch "$tmp/missing"
ONBOARDING=true ./run.sh start --conduit --local >"$tmp/result"
grep -q '^run ' "$tmp/docker.log"
# A custom port must survive one-command overrides and a new terminal.
echo http://127.0.0.1:3888 >"$tmp/proxy"
BACKEND=Stopped RUNNING=false ONBOARDING=true FIXTURE_PORT=3888 OPENWEBUI_HOST_PORT=3888 \
  ./run.sh start --conduit --local >"$tmp/result"
: >"$tmp/requests"
UNSAFE_PORT=3888 expect_no_reconnect tailscale-start
grep -q '127.0.0.1:3888/api/config' "$tmp/requests"
[[ $(./run.sh open --conduit) == http://127.0.0.1:3888 ]]
[[ $(OPENWEBUI_HOST_PORT=3988 ./run.sh plan --conduit) == *:3988* ]]
[[ $(./run.sh plan --conduit) == *:3888* ]]
# A later explicit choice must not hide a previous route on another port.
BACKEND=Stopped FIXTURE_PORT=3988 OPENWEBUI_HOST_PORT=3988 ./run.sh start --conduit --local >"$tmp/result"
[[ $(./run.sh open --conduit) == http://127.0.0.1:3988 ]]
UNSAFE_PORT=3888 expect_no_reconnect connect
mv "$TS_ROOT/tailscaled.sock" "$tmp/offline.sock"
UNSAFE_PORT=3888 OPENWEBUI_HOST_PORT=3000 expect_no_reconnect up
[[ ! -s $tmp/ts.log ]]
WEBAPP_PORT=9220 ./run.sh start --native --local >"$tmp/result"
[[ $(./run.sh plan --native) == *:9220* ]]
[[ $(./run.sh plan --conduit) == *:3988* ]]
if WEBAPP_PORT=0 ./run.sh plan --native >/dev/null 2>&1; then exit 1; fi
printf '%s\n' '$(touch "$HOME/injected")' >"$TS_ROOT/quicklaunch-openwebui.ports"
if ./run.sh tailscale-start --native >"$tmp/result" 2>&1; then exit 1; fi
[[ ! -e $HOME/injected && ! -s $tmp/ts.log ]]
echo 'PASS: native, protected Serve handoff, persistent ports and optional Open WebUI'
