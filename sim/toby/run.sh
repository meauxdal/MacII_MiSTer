#!/usr/bin/env bash
# Run from any directory. The db0 checkout supplies the SDRAM model.
set -euo pipefail
cd "$(dirname "$0")/../.."
db0=${1:-../MacSE30_MiSTer_db0}
work=$(mktemp -d)
trap 'rm -f "$work/toby.vvp"; rmdir "$work"' EXIT

timeout 15s iverilog -g2012 -DSIMULATION -s tb_toby -o "$work/toby.vvp" \
  sim/toby/tb_toby.v "$db0/sim/sdram/sdram_model.v" \
  rtl/se30_sdram.v rtl/nubus_tfb.v rtl/tfb_scan.v
timeout 20s vvp -n "$work/toby.vvp"
