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
printf 'q\n' | ./run.sh up --wizard >"$root/out" 2>&1
grep -q '語言 / Language' "$root/out"
[[ ! -e $QUICK_STATE ]]
printf '2\n1\n1\ninvalid\nn\n' | FORCE_COLOR=1 ./run.sh up --wizard >"$root/out" 2>&1
grep -Fq $'\033[36m' "$root/out"
grep -q 'Interface' "$root/out"
grep -q 'Invalid choice' "$root/out"
printf '\n1\n1\nn\n' | NO_COLOR=1 FORCE_COLOR=1 ./run.sh up --wizard >"$root/out" 2>&1
! grep -Fq $'\033' "$root/out" || exit 1
grep -q '初次使用' "$root/out"
printf 'bad\n1\n2\n1\nn\n' | ./run.sh up --wizard >"$root/out"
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

# Exercise actual terminal input (including application cursor mode) without
# starting a service. Every arrow must redraw before Enter is sent.
NO_COLOR=1 python3 - <<'PY'
import os
import pty
import select
import subprocess
import time

master, slave = pty.openpty()
env = dict(os.environ, QUICK_STATE=os.path.join(os.environ["HOME"], "pty-choice"))
proc = subprocess.Popen(["./run.sh", "up"], env=env, stdin=slave, stdout=slave, stderr=slave)

def expect(label):
    data = b""
    deadline = time.monotonic() + 4
    while label.encode() not in data:
        remaining = deadline - time.monotonic()
        assert remaining > 0 and select.select([master], [], [], remaining)[0], (label, data)
        data += os.read(master, 8192)
    assert b"[1]" not in data and b"[y/N]" not in data and b"\x1b" not in data

try:
    expect("[ 繁體中文 ]")
    for keys, label in [
        (b"\x1b[C", "[ English ]"),
        (b"\r", "[ Hermes Webapp ]"),
        (b"\x1bOC", "[ Open WebUI ]"),
        (b"\x1bOD", "[ Hermes Webapp ]"),
        (b"\r", "[ Local ]"),
        (b"\x1b[C", "[ Remote ]"),
        (b"\r", "[ Cancel ]"),
        (b"\x1b[C", "[ Save and continue ]"),
        (b"\x1b[D", "[ Cancel ]"),
    ]:
        os.write(master, keys)
        expect(label)
    os.write(master, b"\r")
    assert proc.wait(timeout=4) == 0
    assert not os.path.exists(env["QUICK_STATE"])
finally:
    if proc.poll() is None:
        proc.kill()
        proc.wait()
    os.close(master)
    os.close(slave)
print("PASS: interactive left/right selection, Enter and safe cancellation")
PY
