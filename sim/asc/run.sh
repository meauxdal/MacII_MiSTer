#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -f "$work/asc"; rmdir "$work"' EXIT
iverilog -g2012 -s tb_asc -o "$work/asc" rtl/se30_asc.v sim/asc/tb_asc.sv
vvp "$work/asc"
