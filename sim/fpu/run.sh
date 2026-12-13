#!/bin/bash
set -eu
cd "$(dirname "$0")/../../rtl/fpu/ucode"
out=$(mktemp)
trap 'rm -f "$out"' EXIT
for model in 1 0; do
  timeout 10 iverilog -g2012 -DSIMULATION -I. -I.. -s tb_frames \
    -Ptb_frames.M68881=$model -o "$out" ../../../sim/fpu/tb_frames.sv ../se30_fpu*.v
  timeout 10 vvp "$out"
done
