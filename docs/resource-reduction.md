# Mac II resource reduction plan

## Objective and baseline

Route the full Macintosh II design reliably and close setup and hold at the existing clocks. Keep reset-selectable AMU/68851, 68881, both SCSI disks, CD, floppy formats and writeback, SDRAM Toby and current MiSTer outputs. Preserve the shared CPU's 68030 behavior. Keep cycle counts, fault semantics and timing exceptions intact. Leave upstream `sys/` untouched.

Use 80–82% ALM utilization as a planning target, roughly 3,100–3,900 fewer ALMs than the failed seed 2 placement. Local congestion and actual timing decide acceptance. Lower utilization alone cannot guarantee a route.

| Reference | What it establishes |
| --- | --- |
| Dec 14, 2026 MacII | Last complete route, 37,392 ALMs. Slow 100°C setup WNS/TNS −2.195/−99.323 ns, slow −40°C WNS −0.771 ns, minimum hold +0.089 ns. Worst path crossed the CPU bitfield unit. |
| After `23735f1`, seed 1 | Routing failed at 37,444 ALMs. 478 of 497 unrouted signals were under the kernel. Peak vertical interconnect usage was 95.3%. |
| Same RTL, seed 2 | Routing failed at 37,463/41,910 ALMs, 4,004/4,191 LABs occupied and 96.8% peak vertical usage. 248/553 M10Ks and 44/112 DSPs used. |
| `2d0d33e`, seed 1 restored | Starting RTL with shared coprocessor register reads. GHDL analysis passed. No fit yet. Use this revision for paired comparisons. |

The failed fit attributes roughly 15,703 ALMs to the CPU, including 7,786 in the kernel itself, 4,968 in the PMMU and 1,801 in the ALU. The FPU uses 5,520. These are hierarchy totals from placement, not projected savings. The last RBF and STA predate both CPU edits.

## First experiment — PMMU address matching

The [PMMU](../rtl/tg68k/TG68K_PMMU_030.vhd) has a four-entry fast set backed by 22 associative ATC entries. Each lookup can fan a 32-bit address out to every entry, with variable alignment per entry. Reducing replicated compare logic here targets the congested CPU while retaining capacity. First establish how much the synthesizer already shares.

1. **Map concurrent requests.** Trace `align_addr`, `atc_shift`, `atc_log_base` and all hit consumers. Tabulate each request's guard, address, function code, result, priority and side effects. Include live translation, level-zero PTEST, saved-address retry, PLOAD, fill, fault replacement and address-qualified PFLUSH. Check overlap across clocked processes and independent IF blocks. A later assignment overriding a result may leave earlier side effects active.
2. **Measure before editing.** Use identical synthesis settings and hierarchy for baseline and candidate. Compare combinational cells, registers, muxes and fan-out when available. Inspect whether repeated saved-address comparisons already collapse. A generic synthesis count is a relative indicator only. Report unavailable measurements explicitly.
3. **Change one cone.** Keep the fast set and live lookup independent at first. Try sharing the input address of demonstrably exclusive maintenance lookups before the 22 comparisons. Keep operation-specific valid, FC, masked FC, fault, modified and protection rules local. If concurrency precludes sharing, try factoring per-entry alignment masks across addresses. Avoid registering a new stage or adding a high-fan-out select to the fast path.
4. **Check equivalence.** Compare each match vector, winning index and side effects against the original, including multiple matches, shifts 0 through 32, variable page sizes, stale invalid entries and flush races. Cover write to a clean page, protection faults, cached bus errors, miss/refill, replacement, PTEST status, PLOAD and selective flush. Check cycle-by-cycle physical address, completion, MMUSR, bus requests and fast-set invalidation. Exercise both 68851 and 68030 modes. The [CPU probe](../sim/cpu020/gen851.py) keeps TC disabled. It cannot establish walker or ATC correctness. Use a focused translation-enabled comparison or proof for changed logic.
5. **Decide.** Retain a candidate only with a credible reduction and matching behavior. If synthesis already shares the logic or the new select dominates delay, move to CPU writeback. Defer moving ATC payloads to M10Ks until read latency, reset, port conflicts and simultaneous fill/lookup are accounted for.

### ATC experiment results

The translation process has independent blocks for live requests, PTEST, PLOAD launch and walker return. The walker processes PFLUSH after its state case, so an idle edge can service both PLOAD invalidation and PFLUSH. A busy walker can defer PFLUSH until the completion edge. The PMMU interface alone gives no general exclusion guarantee. Keep four address inputs.

| Lookup and guard | Address and FC | Selection and effects |
| --- | --- | --- |
| New translated request after fault hold, CPU space, TT and bypass checks | Live, exact FC, valid, no ATC flush | Last eligible hit requests MRU and supplies translation or fault. A clean, writable, non-error write match separately requests invalidation at its last index. A miss can start a walk. |
| Active unfinished level-zero PTEST, no pending translation or TT hit | PTEST, exact FC, valid | Last hit supplies status including cached errors. Miss also updates MMUSR and completes without walking. |
| Walker completion after fault priority and TT check | Saved, exact FC, valid | Last hit feeds retry, protection and fault handling or instruction status. |
| Idle walk launch with PLOAD flush pending, or W_PLOAD_FLUSH | Saved, any FC, valid | Clear all matching valid, MRU and error flags. Launch also clears fault status. |
| W_FILL or caching W_FAULT (PTEST fault bypasses caching) | Saved, exact FC, valid | First match, else first invalid, first non-MRU, then index zero. Remove other matches and install translation or cached fault. |
| Pending address-qualified PFLUSH in W_IDLE | PFLUSH, masked FC, valid | Clear all matches including fault status. All-entry and FC-only modes bypass address matching. |

All loops read pre-edge tags. Later MRU, clean-write invalidation, global flush and PFLUSH assignments retain their order and can override individual walker writes. The four-entry fast set retains its own mask, promotion and invalidation logic.

**Invariant.** Reset selects 12. Both walker assignments use `tc_page_shift` (8–15, reserved encodings default to 12), including early termination. Both fill paths copy that value into the ATC. Larger effective shifts apply to descriptor calculations only. Thus every stored shift after reset is in 8–15, independently of flushes, TC changes or tag validity. Only bits 14–8 need conditional masking. Compare all 32 result bits against the stored base.

**Evidence against 2d0d33e.** Standalone PMMU, GHDL 5.0.1 `synth --std=08 --out=verilog --no-formal`, Yosys 0.52 `read_verilog; proc; opt; stat; write_json`, then a fresh process with `read_json; techmap; opt -fast; abc -fast -lut 6; stat`. Two runs reproduced the mapped counts.

| Metric | Original | Narrow mask |
| --- | ---: | ---: |
| Tag equalities after opt | 88 | 88 |
| Left shifts / mux cells after opt | 29 / 3,967 | 7 / 4,165 |
| Mapped six-input LUTs | 22,527 | 19,878 |
| Mapped flip-flops | 3,849 | 3,796 |
| Peak mapped input loads per ATC shift bit | 48 | 19 |

The original already shares saved comparisons and alignment shifts. Peak loads per address bit stayed at 43 live, 40 saved, 25 PTEST and 22 PFLUSH. Generic mapping can overstate savings if Quartus already infers the range. No placement or timing evidence yet.

Run `python3 sim/cpu020/prove_atc.py` with GHDL and Yosys. SAT passed for every binary address and PS encoding, plus a separate general alignment check covering shifts 0–32. Equal aligned words imply equal hit vectors even for stale or duplicate tags. With the range invariant and unchanged consumers, winners and simultaneous side effects follow on each edge in both CPU modes. This is a local proof with manual review of state updates. All 18 CPU regression cases passed. Translation-enabled end-to-end traces of walker traffic, completion, physical addresses, MMUSR, fault recovery and fast-set invalidation remain untested.

## Kernel register file ports (Dec 21, 2026)

The two Dec 21 MacII fits failed routing at 36,662 and 35,679 ALMs, so total area is no longer the limit: the second one averages 46% vertical interconnect usage and peaks at 95.5%. The kernel's own logic is the largest block (7,577 ALMs), and its register file is flip-flops, so each extra port is 512 wires into 32 16:1 muxes or a data bus to all 512 bits.

- **Writes.** The coprocessor, MOVES's load and RTE's completed read each had their own path to all 16 registers. They now share one port with byte lanes. They cannot coincide: coprocessor writes happen in `cp_*` states, RTE's in `rte5`, and MOVES's load ends before the next instruction decodes. Simulation-only asserts check this.
- **Reads.** PMOVE's source, the coprocessor's register read and the coprocessor EA index share one port, selected by `micro_state`.

| Kernel only, `CPU020=1`, Yosys 0.52 `abc -fast -lut 6`, PMMU and ALU as black boxes | LUTs | Flip-flops |
| --- | ---: | ---: |
| c821e69 | 19,804 | 6,612 |
| Shared read port alone | 19,342 | 6,612 |
| Shared write port alone | 17,349 | 6,612 |
| Both | 16,888 | 6,612 |

**Equivalence.** A SAT comparison with every register, the PMMU and the ALU cut open proves the same next state and outputs in both CPU settings (16,154 signals with `CPU020=1`), given the exclusivity above. The one intended difference is `pmmu_reg_wdat` while no PMMU write is in progress. sim/cpu020 and sim/fpu/run_macii.sh give the same results as before.

**Fit (2efd58c, seed 1, Dec 21, 2026).** Routed, and every corner meets setup, hold, recovery, removal and pulse width. Worst setup is +0.379 ns (HDMI) and +0.399 ns (`clk_mem`), worst hold +0.099 ns. The Yosys saving did not show up as ALMs: the kernel's own logic is 7,603 against 7,577 in the failed c821e69 fit, and the total 35,874 against 35,679. What changed is the congestion, 88.3% peak vertical usage against 95.5%. One fit of each does not separate the edit from placement luck.

## Remaining strategies in priority order

| Area | Experiment | Main risk or stop condition |
| --- | --- | --- |
| [Kernel writeback](../rtl/tg68k/TG68KdotC_Kernel.vhd) (first part done, see below) | Map the ordered writes to `v_regfile`. Share data and byte enables for exclusive writers. Separate A7 overrides and review the 512-bit restart snapshot. | Preserve concurrent writes to different registers, same-register priority, partial writes, stack swaps and snapshot of the merged value. A serial restore would change timing. |
| [FPU](../rtl/fpu/se30_fpu_apu.v) | Inspect the 86-bit operand muxes, shifters and arithmetic. Check DSP mapping of suitable arithmetic and storage inference before changing the microcode interface. | The APU uses about 3,387 ALMs and zero DSPs. Spare DSPs do not imply a compatible operation. Preserve rounding, exceptions, busy frames and execution timing. |
| [SCSI](../rtl/se30_scsi.v) | Share command decode or transfer control across the two disks and CD. Keep device state and buffers separate. | A target may still have outstanding I/O after releasing the bus. Check interleaved selections, writes, sense state and CD commands. |
| Floppy and reset distribution | Inspect track-buffer banking and write enables. Seed 2 reports fan-out above 1,000 on `tb_d`, `wbit_r` and kernel Reset. Consider local enables or equivalent bank layouts. | Preserve simultaneous access, bit timing, reset release and writeback. Replication can improve routing while increasing ALMs. |
| [Quartus settings](../MacII.qsf) | Compare balanced synthesis, packing effort or aggressive routability individually against fixed RTL. Inspect duplication before disabling it. | Denser packing can increase local congestion. Reject timing regressions and avoid seed sweeps as a substitute for area measurements. |

## Measurement and release gates

Keep one change per comparison. Record revision, Quartus version, macros, seed, device, constraints and report timestamps. For an authorized [MacII project](../MacII.qpf) comparison, use seed 1 and identical settings. Record ALMs by entity, LAB occupancy, RAM/DSP counts, peak horizontal and vertical routing, high fan-out nets and unrouted signals. Without a matched baseline, attribute any gains to the combined changes only.

After a successful route check fresh setup WNS/TNS and failing endpoints at all corners, hold, recovery, removal and pulse width. Revisit the CPU bitfield path, PMMU paths and SDRAM crossings. A failed route supplies no new timing result. Recent attempts took 29–54 minutes, with the last successful flow taking 45 minutes.

Before accepting a hardware release, check AMU cold boot and disk I/O, 68851 translation and fault recovery with a suitable workload, FPU save/restore, and any changed peripherals. Keep hardware observations distinct from simulation and timing results.
