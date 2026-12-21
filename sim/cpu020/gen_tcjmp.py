# The MMU-enable handoff: PMOVE to TC, then the instruction after it, which
# a 68030 has already fetched untranslated. TC maps logical $40xxxxxx to
# physical 0 and leaves $00xxxxxx either invalid (jmp: a ROM enabling
# translation and leaving through JMP (A0), so any walk for the old stream
# is wrong) or mapped to itself (seq: straight-line code goes on running).
# Each comes with TC loaded from memory (m) and, on the 68851, from an
# immediate (i), with the next instruction at both longword alignments.
def image(jmp, imm, pad):
    mem = [0] * 65536
    def put(a, *ws):
        for i, x in enumerate(ws): mem[a // 2 + i] = x & 0xFFFF
    put(0x0000, 0x0000, 0x2000, 0x0000, 0x1000)     # SSP, PC
    put(0x3300, 0x7FFF, 0x0002, 0x0000, 0x4000)     # CRP: short table at $4000
    put(0x3308, 0x80C0, 0x8C00)                     # TC: E, 4 KB, TIA 8, TIB 12
    put(0x4000, 0x0000, 0x0000 if jmp else 0x0001)  # $00xxxxxx
    put(0x4100, 0x0000, 0x0001)                     # $40xxxxxx: physical 0
    code = [0x41F9, 0x4000, 0x1200,                 # LEA $40001200,A0
            0x43F9, 0x0000, 0x3308,                 # LEA $3308,A1
            0x45F9, 0x0000, 0x3300,                 # LEA $3300,A2
            0x7C00,                                 # MOVEQ #0,D6
            0xF012, 0x4C00]                         # PMOVE (A2),CRP
    code += [0x4E71] * pad                          # NOP: the alignment
    code += [0xF03C, 0x4000, 0x80C0, 0x8C00] if imm else [0xF011, 0x4000]
    if not jmp:
        code += [0x5286, 0x5486, 0x5886, 0x5086]    # ADDQ.L #1, #2, #4, #8,D6
    code += [0x4ED0, 0x4AFC, 0x4AFC]                # JMP (A0); ILLEGAL
    put(0x1000, *code)
    put(0x1200, 0x23C6, 0x4000, 0x3200,             # MOVE.L D6,$40003200
        0x23FC, 0x600D, 0x600D, 0x4000, 0x3FFC,     # end marker
        0x60FE)
    return mem
for jmp in 0, 1:
    for imm in 0, 1:
        for pad in 0, 1:
            name = "tc%s_%s%d.hex" % ("jmp" if jmp else "seq", "i" if imm else "m", pad)
            open(name, "w").write("\n".join("%04x" % x for x in image(jmp, imm, pad)) + "\n")
