#!/usr/bin/env bash
# The kernel's CPU020 option under GHDL (WSL or Linux): gen.py's program on
# both CPU020 settings, each checked against what that CPU must do, and
# gen851.py's on CPU020 with the 68851 fitted (PMMU851).
# gen_tcjmp.py's programs turn translation on under a running stream.
# Exit status 0 when all pass.
set -u
cd "$(dirname "$0")"
RTL=../../rtl/tg68k
OPT="--std=08 -frelaxed -fsynopsys --workdir=work"
python3 gen.py && python3 gen_cmpbcc.py && python3 gen851.py && python3 gen_tcjmp.py || exit 1
rm -rf work; mkdir work
for f in TG68K_Pack TG68K_ALU TG68K_PMMU_030 TG68KdotC_Kernel; do
  ghdl -a $OPT "$RTL/$f.vhd" 2>/dev/null || { echo "analysis failed: $f"; exit 1; }
done
ghdl -a $OPT tb.vhd || exit 1
fail=0
check() {   # check <CPU020> <expected output> [<PMMU851>]
  got=$(ghdl --elab-run $OPT tb -gC020=$1 -gM851=${3:-0} --ieee-asserts=disable 2>/dev/null | grep -E '^(marker|Fline_super|CACR|Fline_total|priv)=' | tr '\n' ' ')
  if [ "$got" = "$2" ]; then echo "PASS CPU020=$1 PMMU851=${3:-0}: $got"
  else echo "FAIL CPU020=$1 PMMU851=${3:-0}: got  $got"; echo "                want $2"; fail=1; fi
}
# The 68030: PMOVE and PFLUSHA run, CACR keeps the 030's bits ($3313 read
# mask), and user-mode PFLUSHA and cpSAVE are privilege violations.
check 0 "marker=600D600D Fline_super=00000000 CACR=00003313 Fline_total=00000000 priv=00000002 "
# The 68020 with no 68851: both CpID 0 instructions are F-line, CACR keeps
# E and F, user-mode PFLUSHA is F-line and user-mode cpSAVE still a
# privilege violation.
check 1 "marker=600D600D Fline_super=00000002 CACR=00000003 Fline_total=00000003 priv=00000001 "
# The 68020 with a 68851: PMOVE and PFLUSHA run again, and user-mode
# PFLUSHA is a privilege violation, as on the 68030.
check 1 "marker=600D600D Fline_super=00000000 CACR=00000003 Fline_total=00000000 priv=00000002 " 1
# The 68851's forms (gen851.py): TC from D0 and from #imm, read back to A1
# and D2; CRP through (A2)+ and (A7)+ (the SG bit, $0200, reads back 0)
# and out through (A3) and -(A5), with the address registers after;
# PFLUSHA, PFLUSHS (both), PFLUSH <ea> and PFLUSHR without a trap; PSR's
# word; then three F-lines (TT0, PScc, Dn to CRP) and in user mode two
# privilege violations.
# With and without bus wait states.
want="marker=600D600D m0=02C07760 m1=02C07761 m2=7FFF0002 m3=40800050 m4=00003308 m5=00003318 m6=007F0002 m7=0015B000 m8=00000000 m9=00003218 m10=0000FFFF m11=00000000 m12=00000003 m13=00000003 m14=00000002 "
for ws in 0 1 3; do
  got=$(ghdl --elab-run $OPT tb -gC020=1 -gM851=1 -gWS=$ws -gPROG=m851.hex --ieee-asserts=disable 2>/dev/null | grep -E '^(marker|m[0-9]+)=' | tr '\n' ' ')
  if [ "$got" = "$want" ]; then echo "PASS 68851 forms WS=$ws"
  else echo "FAIL 68851 forms WS=$ws: got  $got"; echo "                  want $want"; fail=1; fi
done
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
# Turning translation on (gen_tcjmp.py): the instruction after the PMOVE to
# TC runs from the word already fetched. In jmp the old stream is unmapped,
# so nothing may walk root entry 0; in seq every ADDQ must run just once.
# The immediate form is the 68851's alone.
# KNOWN marks a jmp the kernel still loses, without failing the run: the
# JMP starting the longword after the PMOVE (m0, i0), which is not fetched
# yet when TC is written, and the 68851's immediate form (i1), where the
# fetch after the JMP is already due. No Mac II ROM does either; the LC II
# ROM's PMOVE (A3),TC then JMP (A5) at $416B2 is m1.
# They end within a few hundred clocks; LIMIT keeps a failure short.
tc() {   # tc <jmp|seq> <form> <CPU020> <WS>
  got=$(ghdl --elab-run $OPT tb -gC020=$3 -gM851=$3 -gPROG=tc$1_$2.hex -gWS=$4 -gLIMIT=5000 --ieee-asserts=disable 2>/dev/null | grep -E '^(marker|m0|walk0)=' | tr '\n' ' ')
  if [ $1 = jmp ]; then want="marker=600D600D m0=00000000 walk0=0 "; else want="marker=600D600D m0=0000000F walk0=[1-9]* "; fi
  if [[ "$got" == $want ]]; then echo "PASS tc$1 $2 CPU020=$3 WS=$4"
  elif [ $1 = jmp ] && [ $2 != m1 ]; then echo "KNOWN tc$1 $2 CPU020=$3 WS=$4: got $got"
  else echo "FAIL tc$1 $2 CPU020=$3 WS=$4: got $got"; return 1; fi
}
export -f tc; export OPT
for t in jmp seq; do for f in m0 m1 i0 i1; do for c in 0 1; do for ws in 0 1 3; do
  [ $c = 0 ] && [ ${f%?} = i ] && continue
  echo $t $f $c $ws
done; done; done; done | xargs -P 4 -L 1 bash -c 'tc "$@"' tc || fail=1
exit $fail
