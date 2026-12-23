#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
export HOME="$root" HERMES_HOME="$root/current" TS_ROOT="$root/ts" QUICK_STATE="$root/selection"
unset TS_ENABLED HERMES_UI HERMES_REF HERMES_CLI HERMES_REPO
for ui in native conduit; do
  for net in local tailscale; do
    plan=$(./run.sh plan "--$ui" "--$net")
    if [[ $ui == native ]]; then
      [[ $plan == *v1.0.8* && $plan == *9120* && $plan == *"$root/current"* ]]
    else
      [[ $plan == *v0.23.6* && $plan == *3000* && $plan == *8642* && $plan == *"$root/.hermes-conduit"* ]]
    fi
    [[ $plan == *"network=$net"* ]]
  done
done
if ./run.sh up --bogus > /dev/null 2>&1; then exit 1; fi
printf 'bad\n2\n1\nn\n' | ./run.sh up --wizard >"$root/out"
grep -q 'v0.23.6' "$root/out"
[[ ! -e $QUICK_STATE && ! -e $HERMES_HOME && ! -e $TS_ROOT ]]
printf 'openwebui 0\n' >"$QUICK_STATE"
[[ $(./run.sh plan) == *v0.23.6* ]]
[[ $(./run.sh plan --native) == *v1.0.8* ]]
printf '%s\n' '$(touch "$HOME/injected")' >"$QUICK_STATE"
if ./run.sh plan 2>/dev/null; then exit 1; fi
[[ ! -e $HOME/injected ]]
rm "$QUICK_STATE"
./run.sh help >"$root/help"
for name in --wizard --conduit 'api ' model check test; do grep -q -- "$name" "$root/help"; done
[[ $(./run.sh plan --conduit --local) == *'network=local'* ]]
if ./run.sh api --native typo >/dev/null; then exit 1; fi
if ./run.sh connect --conduit >/dev/null; then exit 1; fi
if ./run.sh login --conduit >/dev/null; then exit 1; fi

echo 'PASS: four plans, cancelled wizard and inert settings'