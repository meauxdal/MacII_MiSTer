#!/usr/bin/env bash
# The persistent PRAM block against the real RTC. Run from any directory, in
# Linux or WSL. Another checkout's copy can be named: run.sh ../MacPortable_MiSTer
set -euo pipefail
cd "$(dirname "$0")/../.."
src=${1:-.}
work=$(mktemp -d)
trap 'rm -f "$work/pram.vvp"; rmdir "$work"' EXIT

iverilog -g2012 -s tb_se30_pram -o "$work/pram.vvp" \
  sim/pram/tb_se30_pram.v "$src/rtl/se30_pram.v" "$src/rtl/se30_rtc.v"
timeout 120s vvp -n "$work/pram.vvp" | tee "$work/log"
grep -q '==== PASS' "$work/log" && ok=0 || ok=1
rm -f "$work/log"
exit $ok
