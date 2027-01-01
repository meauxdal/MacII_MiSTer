#!/usr/bin/env bash
# Run tb_se30_machine under ModelSim (Starter Edition, as shipped with Quartus
# Prime Lite 17.0).  Mixed-language: the kernel is VHDL, everything else
# Verilog.  See the header of tb_se30_machine.v.
#
#   MODELSIM  the win32aloem bin directory
#   ROM       the 256 KB machine ROM; default the Mac II Rev B image that
#             scripts/prepare_firmware.py writes to firmware/macii/boot0.rom
#             (the IIcx's 97221136 image for CPU020=0 IICX=1)
#   DECLROM   the SE/30's 8 KB video declaration ROM (341-0650); unused by
#             the card machines, so empty by default (zeros)
#   DB0       the MacSE30_MiSTer_db0 checkout, for its SDRAM model
#   CPU020    1 (default): the Mac II's 68020 and HMMU, run on to the chime
#   IICX      1 (default): the card machines' platform (Toby in slot $9)
#
# Ported from db0's sim/machine (2026-12-05).
#   CHECKSUM  "short" (the default) patches the ROM's checksum loop, in the
#             bench's copy only, to two iterations with its verdict forced
#             to "passed" - the real loop is 524,280 bus cycles, 130 ms, an
#             hour and more of ModelSim (plan 3.8 item 17, 4.9); "full"
#             leaves the image as it is.
#
# Both images are converted here (rom.hex: 16-bit big-endian words, one per
# line, for the SDRAM model's preload; declrom.hex: bytes) and are ignored
# by git.  Exit status is the bench's verdict: 0 on "==== PASS".
set -u
cd "$(dirname "$0")"

MODELSIM=${MODELSIM:-/c/intelFPGA_lite/17.0/modelsim_ase/win32aloem}
ROM=${ROM:-../../firmware/macii/boot0.rom}
DB0=${DB0:-../../../MacSE30_MiSTer_db0}
DECLROM=${DECLROM:-}
CHECKSUM=${CHECKSUM:-short}
RTL=../../rtl

python - "$ROM" "$DECLROM" "$CHECKSUM" <<'EOF' || exit 1
import sys
rom = bytearray(open(sys.argv[1], 'rb').read()); assert len(rom) == 262144, len(rom)
if sys.argv[3] == 'short':
    # $408036F8 MOVE.L #$1FFFE,D3 -> #2; $4080370C BEQ.S ok -> BRA.S ok (bytes checked first)
    assert rom[0x36F8:0x36FE] == bytes.fromhex('263c0001fffe') and rom[0x370C:0x370E] == bytes.fromhex('6704'), 'checksum loop not at $36F8'
    rom[0x36FA:0x36FE] = bytes.fromhex('00000002'); rom[0x370C] = 0x60
open('rom.hex', 'w').write(''.join('%02x%02x\n' % (rom[i], rom[i+1]) for i in range(0, len(rom), 2)))
d = open(sys.argv[2], 'rb').read() if sys.argv[2] else bytes(8192); assert len(d) == 8192, len(d)
open('declrom.hex', 'w').write(''.join('%02x\n' % b for b in d))
EOF

# ModelSim rejects se30_fdhd.v's use of trk_ok before its declaration
# (Quartus accepts it): compile a copy with the declaration moved up.
python - "$RTL/se30_fdhd.v" <<'PYEOF' || exit 1
import sys
s = open(sys.argv[1]).read()
d = "  wire trk_ok  = trk_valid && trk_cyl == track;\n"
assert s.count(d) == 1
s = s.replace(d, "")
a = "  reg [17:0] cells;"
assert s.count(a) == 1
s = s.replace(a, d + a)
open("se30_fdhd_sim.v", "w").write(s)
PYEOF
rm -rf work
"$MODELSIM/vlib.exe" work >/dev/null || exit 1
for f in TG68K_Pack.vhd TG68K_ALU.vhd TG68K_PMMU_030.vhd TG68KdotC_Kernel.vhd; do
  "$MODELSIM/vcom.exe" -quiet -93 -work work "$RTL/tg68k/$f" || exit 1
done
mapfile -t chip < <(awk '/SYSTEMVERILOG_FILE rtl\/m68881\// {sub(/\r$/, ""); print "../../" $4}' ../../files.qip)
"$MODELSIM/vlog.exe" -quiet -sv -work work "${chip[@]}" "$RTL/macii_68881.v" || exit 1
"$MODELSIM/vlog.exe" -quiet +define+SIMULATION -work work +incdir+$RTL/fpu +incdir+$RTL/fpu/ucode \
  "$RTL/fpu/se30_fpu.v" "$RTL/fpu/se30_fpu_apu.v" "$RTL/fpu/se30_fpu_unpack.v" "$RTL/fpu/se30_fpu_cond.v" \
  "$RTL/hmmu.v" "$RTL/tg68k/tg68k.v" "$RTL/tg68k/se30_cache030.v" "$RTL/tg68k/se30_pace030.v" "$RTL/se30_glue.v" "$RTL/se30_via.v" "$RTL/se30_swim.v" se30_fdhd_sim.v "$RTL/se30_video.v" "$RTL/nubus_tfb.v" "$RTL/tfb_scan.v" "$RTL/iicx_nuchip.v" "$RTL/se30_sdram.v" "$RTL/se30_machine.v" "$RTL/se30_simms.v" "$RTL/se30_pic1654.v" "$RTL/se30_adb_xcvr.v" "$RTL/se30_adb_dev.v" "$RTL/se30_rtc.v" "$RTL/se30_asc.v" "$RTL/se30_ncr53c80.v" "$RTL/mac_toolbox_slot.sv" "$RTL/se30_scsi.v" "$RTL/se30_scc.v" "$RTL/se30_scc_chan.v" scsi_idle.v \
  "$DB0/sim/sdram/sdram_model.v" tb_se30_machine.v || exit 1
T0=$(date +%s)
# IICX=1: the IIcx build (plan 14.3 step 4), logged to run_iicx.log
IICX=${IICX:-1}; CPU020=${CPU020:-1}
# the Mac II runs on past the RAM tests to its boot chime (about cycle 18000)
[ "$CPU020" = 1 ] && VSIMARGS=${VSIMARGS:-+RUNTO=40000}
LOG=run_cpu020_${CPU020}.log
# RAM_SIZE (0-3 = 8/16/32/64 MB) and MODULE_MB (32/64/128), plan 13.6
RAM_SIZE=${RAM_SIZE:-0}; MODULE_MB=${MODULE_MB:-32}
[ "$RAM_SIZE" != 0 ] && LOG=run_ram${RAM_SIZE}_m${MODULE_MB}.log
"$MODELSIM/vsim.exe" -c -quiet -gIICX=$IICX -gCPU020=$CPU020 -gRAM_SIZE=$RAM_SIZE -gMODULE_MB=$MODULE_MB ${VSIMARGS:-} -do "set StdArithNoWarnings 1; set NumericStdNoWarnings 1; run -all; quit -f" work.tb_se30_machine > $LOG 2>&1
T1=$(date +%s)
grep -E '^# (---- |==== |FAIL |     )' $LOG | sed 's/^# //'
echo "---- ModelSim wall clock: $((T1 - T0)) s"
grep -q '^# ==== PASS' $LOG
