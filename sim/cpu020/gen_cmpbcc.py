# The ld_An1 probe (MacLC 42ae7a68): CMP.L (An),Dn straight after another
# compare, then a Bcc.  On the LC the (An) form committed its flags a cycle
# late, so the Bcc saw the first compare's Z.  Both directions are tried:
#   A: first compare unequal, (An) compare equal -> BEQ must be taken
#   B: first compare equal, (An) compare unequal -> BEQ must not be taken
# Each writes $55 to its result long when right, 1 when the Bcc saw stale
# flags, 2 when the first branch went wrong.
mem = [0] * 65536
def put(a, *ws):
    for i, x in enumerate(ws): mem[a // 2 + i] = x & 0xFFFF

def asm(base, items):
    # items: words, ("L", name) labels, ("B", cc, name) 8-bit branches
    labels, pc = {}, base
    for it in items:
        if isinstance(it, tuple) and it[0] == "L": labels[it[1]] = pc
        else: pc += 2
    pc, out = base, []
    for it in items:
        if isinstance(it, tuple) and it[0] == "L": continue
        if isinstance(it, tuple):
            d = labels[it[2]] - (pc + 2)
            assert -128 <= d < 128 and d != 0
            out.append(0x6000 | (it[1] << 8) | (d & 0xFF))
        else: out.append(it)
        pc += 2
    put(base, *out)

BRA, BNE, BEQ = 0x0, 0x6, 0x7
put(0x0000, 0x0000, 0x2000, 0x0000, 0x1000)    # SSP, PC
asm(0x1000, [
    0x203C, 0x1234, 0x5678,                    # MOVE.L #$12345678,D0
    0x7200,                                    # MOVEQ #0,D1
    0x7404,                                    # MOVEQ #4,D2
    0x41F9, 0x0000, 0x3800,                    # LEA $3800,A0
    0x2080,                                    # MOVE.L D0,(A0)
    0x2141, 0x0004,                            # MOVE.L D1,4(A0)
    # A: (A0,D2) = 0 <> D0, then (A0) = D0
    0xB0B0, 0x2000,                            # CMP.L (A0,D2.W),D0
    ("B", BEQ, "a_bad1"),
    0xB090,                                    # CMP.L (A0),D0
    ("B", BEQ, "a_ok"),
    0x7601, ("B", BRA, "a_end"),               # MOVEQ #1,D3
    ("L", "a_bad1"), 0x7602, ("B", BRA, "a_end"),
    ("L", "a_ok"), 0x7655,
    ("L", "a_end"), 0x23C3, 0x0000, 0x3010,    # MOVE.L D3,$3010
    # B: (A0,D2) = 0 = D1, then (A0) = $12345678 <> D1
    0xB2B0, 0x2000,                            # CMP.L (A0,D2.W),D1
    ("B", BNE, "b_bad1"),
    0xB290,                                    # CMP.L (A0),D1
    ("B", BEQ, "b_bad"),
    0x7655, ("B", BRA, "b_end"),
    ("L", "b_bad"), 0x7601, ("B", BRA, "b_end"),
    ("L", "b_bad1"), 0x7602,
    ("L", "b_end"), 0x23C3, 0x0000, 0x3014,    # MOVE.L D3,$3014
    0x23FC, 0x600D, 0x600D, 0x0000, 0x3FFC,    # end marker
    0x60FE])
open("cmpbcc.hex", "w").write("\n".join("%04x" % x for x in mem) + "\n")
