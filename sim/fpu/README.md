# Macintosh II FPU tests

## CPU and MC68881

Run `bash sim/fpu/run_macii.sh` in Git Bash with ModelSim-Intel FPGA
Starter Edition. Set `MODELSIM` to the simulator bin directory if it is
outside the default Quartus 17.0 installation. No firmware is required.

The test runs a short 68020 program with GLUE, the board wrapper and
Kitrinx's MC68881. It exercises the HMMU in 24-bit mode and the 68851
at reset with translation off. It checks the port widths and Come Again
responses, loads 1.0 as a double, runs FSIN and FADD, and checks the
single-precision result before and after FSAVE -(SP) and FRESTORE (SP)+.
It also checks the idle header on the stack and the restored SP.

The Mac II and II FDHD select this chip at elaboration. The IIx, IIcx
and SE/30 retain the 68882. The Guide to the Macintosh Family Hardware,
second edition, p. 107 describes the shared CPU/FPU clock and GLUE select.
Bomarc's Macintosh II schematic (820-0228-A, sheet 4, I11) shows the
32-bit straps, separate strobes and both DSACK lines.

## Standalone se30_fpu regression

Run `bash sim/fpu/run.sh` with Icarus Verilog and GNU timeout. The bench drives
the coprocessor interface registers of `rtl/fpu/se30_fpu.v` in its production
68882 and legacy 68881 modes. This test does not exercise Kitrinx's RTL.

## Format selection

Motorola's [MC68881/MC68882 User's Manual, §6.4](https://www.arithmazium.org/classroom/lib/Motorola_MC68881_MC68882_Floating_Point_Coprocessor_1987.pdf#page=245)
defines the frame layouts in figures 6-4 through 6-6 and the protocol in
tables 6-4 through 6-6. The low byte counts payload bytes. Total sizes below
include the four-byte header.

| State | Mac II and II FDHD | IIx, IIcx and SE/30 |
| --- | --- | --- |
| Reset / null | $0018, 4 bytes | $0038, 4 bytes |
| Idle | $1F18, 28 bytes | $1F38, 60 bytes |
| Busy | $1FB4, 184 bytes | $1FD4, 216 bytes |
| Retry / illegal | $0118 / $0218 | $0138 / $0238 |

The manual lists both $1F and $3F for the 68881 and $1F for the 68882.
This core models revision $1F on each, matching the 68881 idle probe in
`SingleStepTests/gen/mame_save_restore_capture.lua`. The original 68882
already used $1F. The size byte is unspecified for null, retry and illegal.
Any $00xx restore resets FP registers to quiet NaNs and clears FPCR, FPSR
and FPIAR. Other restores require the selected model's exact idle or busy
word. The restore CIR echoes a valid word or reports $02xx.

## Legacy implementation and standalone test scope

FSAVE streams high addresses first and clears pending exceptions on completion.
FRESTORE loads low addresses first. Non-null frames leave programmer registers
to FMOVEM. In both idle frames the command image starts at +4. Only the 68882
has 32 more bytes of conversion-unit state before the exceptional operand.
The last two longwords contain the operand image and BIU flags. Clearing
bit 27 in the final longword requests an exception selected by FPSR and FPCR.

The 68881 path waits for queued work before accepting another arithmetic
operation. A save can retry until a checkpoint or completion. Interrupted
transfers needing more state than the idle flags can represent use a busy
frame, including partial stores. The busy payload is private to this RTL.
It holds either an interrupted dialog or the arithmetic checkpoint and all
eleven temporaries. The bench interrupts a double transfer in each direction,
runs another operation between saving and resuming FSIN, and checks the result.
Physical-chip busy image interchange, exact cycle timing and CPU stack
addressing are outside this test.
