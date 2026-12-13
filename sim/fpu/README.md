# Macintosh II FPU state frames

Run `bash sim/fpu/run.sh` with Icarus Verilog and GNU timeout. The bench drives
the coprocessor interface registers with the production microcode. It covers
both models independently of the CPU, ROM and FPGA build.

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

## State and test scope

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
