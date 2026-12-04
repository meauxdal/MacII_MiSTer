# The CPU020 probe: PMOVE and PFLUSHA (CpID 0) take the F-line on a 68020
# with no 68851 and run on the 68030; CACR keeps E/F only on the 020.
mem = [0] * 65536
def put(a, *ws):
    for i, x in enumerate(ws): mem[a // 2 + i] = x & 0xFFFF
put(0x0000, 0x0000, 0x2000, 0x0000, 0x1000)    # SSP, PC
put(0x002C, 0x0000, 0x1800)                    # F-line
put(0x0020, 0x0000, 0x1900)                    # privilege violation
put(0x1000,
    0x7C00,                                    # MOVEQ #0,D6
    0x7A00,                                    # MOVEQ #0,D5
    0x41F9, 0x0000, 0x3800,                    # LEA $3800,A0
    0xF010, 0x4200,                            # PMOVE TC,(A0)
    0xF000, 0x2400,                            # PFLUSHA
    0x203C, 0x0000, 0x3F1F,                    # MOVE.L #$3F1F,D0
    0x4E7B, 0x0002,                            # MOVEC D0,CACR
    0x4E7A, 0x1002,                            # MOVEC CACR,D1
    0x23C6, 0x0000, 0x3000,                    # MOVE.L D6,$3000
    0x23C1, 0x0000, 0x3004,                    # MOVE.L D1,$3004
    0x46FC, 0x0000,                            # MOVE #$0000,SR (user)
    0xF000, 0x2400,                            # PFLUSHA in user mode
    0xF110,                                    # cpSAVE (A0), CpID 0, user
    0x23C6, 0x0000, 0x3008,                    # MOVE.L D6,$3008
    0x23C5, 0x0000, 0x300C,                    # MOVE.L D5,$300C
    0x23FC, 0x600D, 0x600D, 0x0000, 0x3FFC,    # end marker
    0x60FE)
put(0x1800, 0x5286, 0x58AF, 0x0002, 0x4E73)    # ADDQ.L #1,D6; ADDQ.L #4,2(SP); RTE
put(0x1900, 0x5285, 0x54AF, 0x0002, 0x4E73)    # ADDQ.L #1,D5; ADDQ.L #2,2(SP); RTE
open("program.hex", "w").write("\n".join("%04x" % x for x in mem) + "\n")
