#!/usr/bin/env bash
# Git Bash, ModelSim-Intel FPGA Starter Edition. No ROM or SDRAM model needed.
set -eu
cd "$(dirname "$0")/../.."
m=${MODELSIM:-/c/intelFPGA_lite/17.0/modelsim_ase/win32aloem}
root=$PWD
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
mapfile -t chip < <(awk '/SYSTEMVERILOG_FILE rtl\/m68881\// {sub(/\r$/, ""); print $4}' files.qip)
cd "$out"
"$m/vlib.exe" work
"$m/vcom.exe" -quiet -93 "$root"/rtl/tg68k/{TG68K_Pack,TG68K_ALU,TG68K_PMMU_030,TG68KdotC_Kernel}.vhd
"$m/vlog.exe" -quiet "$root"/rtl/{hmmu,se30_glue}.v "$root"/rtl/tg68k/{tg68k,se30_cache030,se30_pace030}.v
"$m/vlog.exe" -quiet -sv "${chip[@]/#/$root/}" "$root/rtl/macii_68881.v" "$root/sim/fpu/tb_macii_68881.sv"
for mmu in 0 1; do
  "$m/vsim.exe" -c -quiet -gMMU851=$mmu -do 'set StdArithNoWarnings 1; set NumericStdNoWarnings 1; run 650 us; quit -f' work.tb_macii_68881 >run.log 2>&1 &&
    grep "^# PASS Mac II MC68881 MMU851=$mmu" run.log || { tail -40 run.log; exit 1; }
done
