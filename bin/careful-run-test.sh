#!/usr/bin/env bash
# Self-check for careful-run. Needs a machine with room, since it starts small jobs.
set -uo pipefail
run="$(dirname "$(readlink -f "$0")")/careful-run"
fail=0

check() {
  local name=$1 want=$2 got=$3
  if [[ $got != "$want" ]]; then echo "FAIL $name: wanted $want, got $got"; fail=1; fi
}

check "output" hi "$("$run" echo hi)"
"$run" sh -c 'exit 3'; check "exit code" 3 $?
"$run" --memory 9999 true 2>/dev/null; check "no memory" 75 $?

used_us=$("$run" --cores 1 bash -c '
  for _ in 1 2 3 4; do timeout 3 sh -c "while :; do :; done" & done; wait
  awk "/^usage_usec/{print \$2}" "/sys/fs/cgroup$(cut -d: -f3 /proc/self/cgroup)/cpu.stat"')
if ((used_us > 4000000)); then echo "FAIL processor limit: $used_us us in 3 s"; fail=1; fi

# Chromium moves itself to a scope of its own when it can reach systemd.
page=$(mktemp -d)
"$run" bash -c '
  chromium --headless=new --use-angle=swiftshader --enable-unsafe-swiftshader --user-data-dir="$0" about:blank >/dev/null 2>&1 &
  sleep 4; cut -d: -f3 "/proc/$!/cgroup"; kill $!; wait' "$page" | grep -q careful-run
check "browser stays inside" 0 $?
rm -r "$page"

if ((fail == 0)); then echo ok; fi
exit "$fail"
