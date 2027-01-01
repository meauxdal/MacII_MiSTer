#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
out=$(mktemp)
trap 'rm -f "$out"' EXIT
sources=(rtl/se30_scsi.v rtl/se30_ncr53c80.v rtl/scsi.v rtl/mac_toolbox_slot.sv)
iverilog -g2012 -tnull -s se30_scsi -Pse30_scsi.CDROM_EN=0 "${sources[@]}"
iverilog -g2012 -s tb -o "$out" "${sources[@]}" sim/toolbox/tb.sv
timeout 20 vvp "$out"
