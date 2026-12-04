#!/usr/bin/env bash
# The kernel's CPU020 option under GHDL (WSL or Linux): gen.py's program on
# both CPU020 settings, each checked against what that CPU must do.
# Exit status 0 when both pass.
set -u
cd "$(dirname "$0")"
RTL=../../rtl/tg68k
OPT="--std=08 -frelaxed -fsynopsys --workdir=work"
python3 gen.py && python3 gen_cmpbcc.py || exit 1
rm -rf work; mkdir work
for f in TG68K_Pack TG68K_ALU TG68K_PMMU_030 TG68KdotC_Kernel; do
  ghdl -a $OPT "$RTL/$f.vhd" 2>/dev/null || { echo "analysis failed: $f"; exit 1; }
done
ghdl -a $OPT tb.vhd || exit 1
fail=0
check() {   # check <CPU020> <expected output>
  got=$(ghdl --elab-run $OPT tb -gC020=$1 --ieee-asserts=disable 2>/dev/null | grep -E '^(marker|Fline_super|CACR|Fline_total|priv)=' | tr '\n' ' ')
  if [ "$got" = "$2" ]; then echo "PASS CPU020=$1: $got"
  else echo "FAIL CPU020=$1: got  $got"; echo "                want $2"; fail=1; fi
}
# The 68030: PMOVE and PFLUSHA run, CACR keeps the 030's bits ($3313 read
# mask), and user-mode PFLUSHA and cpSAVE are privilege violations.
check 0 "marker=600D600D Fline_super=00000000 CACR=00003313 Fline_total=00000000 priv=00000002 "
# The 68020 with no 68851: both CpID 0 instructions are F-line, CACR keeps
# E and F, user-mode PFLUSHA is F-line and user-mode cpSAVE still a
# privilege violation.
check 1 "marker=600D600D Fline_super=00000002 CACR=00000003 Fline_total=00000003 priv=00000001 "
# The ld_An1 probe (gen_cmpbcc.py): CMP.L (An),Dn then BEQ must see its own
# flags on a zero-wait 32-bit bus, with wait states, and on a 16-bit port
# (the LC's case: the longword read takes two beats).
for c in 0 1; do for ws in 0 1 3; do for p in 0 1; do
  got=$(ghdl --elab-run $OPT tb -gC020=$c -gPROG=cmpbcc.hex -gWS=$ws -gP16=$p --ieee-asserts=disable 2>/dev/null | grep -E '^(marker|cmpA|cmpB)=' | tr '
' ' ')
  want="marker=600D600D cmpA=00000055 cmpB=00000055 "
  if [ "$got" = "$want" ]; then echo "PASS cmpbcc CPU020=$c WS=$ws P16=$p"
  else echo "FAIL cmpbcc CPU020=$c WS=$ws P16=$p: got $got"; fail=1; fi
done; done; done
exit $fail
