# MC68881

Imported from [Kitrinx/MC68881](https://github.com/Kitrinx/MC68881/tree/23f9b6a1a20467e50c01a1a447889323ec1b0f07)
under the included MIT license. The only local RTL change exposes the
existing APU busy signal as `dbg_apu` in `m68881.sv` for the PFPU probe.
The other activity bit uses `ss_busy`, which includes open bus cycles.

The Mac II socket wiring lives in [macii_68881.v](../macii_68881.v).
The external scan interface is disabled. Architectural FSAVE and
FRESTORE use the normal coprocessor interface. See the
[CPU regression](../../sim/fpu/README.md) for the board references and tests.
