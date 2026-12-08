# The 68851 probe (CPU020 with PMMU851): every 68851 form the Snow trace of
# A/UX 3.1 showed that the 68030 PMMU did not take (docs/aux-gap-list.md,
# "68851 scope"), plus the forms that must stay F-line.  TC is kept disabled
# (E=0): the bench has no table walker.
mem = [0] * 65536
def put(a, *ws):
    for i, x in enumerate(ws): mem[a // 2 + i] = x & 0xFFFF
put(0x0000, 0x0000, 0x2000, 0x0000, 0x1000)    # SSP, PC
put(0x002C, 0x0000, 0x1800)                    # F-line
put(0x0020, 0x0000, 0x1900)                    # privilege violation
put(0x3300, 0x7FFF, 0x0202, 0x4080, 0x0050)    # a CRP with the 68851's SG bit (the ROM's)
put(0x3310, 0x007F, 0x0202, 0x0015, 0xB000)    # ... and A/UX's
put(0x3228, 0xFFFF, 0xFFFF)                    # PSR's word lands over the first half
put(0x1000,
    0x7C00,                                    # MOVEQ #0,D6
    0x7A00,                                    # MOVEQ #0,D5
    0x203C, 0x02C0, 0x7760,                    # MOVE.L #$02C07760,D0
    0xF000, 0x4000,                            # PMOVE D0,TC
    0xF009, 0x4200,                            # PMOVE TC,A1 (the ROM's probe form)
    0x23C9, 0x0000, 0x3200,                    # MOVE.L A1,$3200
    0xF03C, 0x4000, 0x02C0, 0x7761,            # PMOVE #$02C07761,TC (A/UX's form)
    0xF002, 0x4200,                            # PMOVE TC,D2
    0x23C2, 0x0000, 0x3204,                    # MOVE.L D2,$3204
    0x45F9, 0x0000, 0x3300,                    # LEA $3300,A2
    0xF01A, 0x4C00,                            # PMOVE (A2)+,CRP
    0x47F9, 0x0000, 0x3208,                    # LEA $3208,A3
    0xF013, 0x4E00,                            # PMOVE CRP,(A3)
    0x23CA, 0x0000, 0x3210,                    # MOVE.L A2,$3210
    0x284F,                                    # MOVEA.L A7,A4
    0x4FF9, 0x0000, 0x3310,                    # LEA $3310,A7
    0xF01F, 0x4C00,                            # PMOVE (A7)+,CRP (the ROM's form)
    0x23CF, 0x0000, 0x3214,                    # MOVE.L A7,$3214
    0x2E4C,                                    # MOVEA.L A4,A7
    0x4BF9, 0x0000, 0x3220,                    # LEA $3220,A5
    0xF025, 0x4E00,                            # PMOVE CRP,-(A5)
    0x23CD, 0x0000, 0x3224,                    # MOVE.L A5,$3224
    0x41F9, 0x0000, 0x3400,                    # LEA $3400,A0
    0xF000, 0x2400,                            # PFLUSHA
    0xF000, 0x3494,                            # PFLUSHS #4,#4
    0xF010, 0x3893,                            # PFLUSH #3,#4,(A0)
    0xF010, 0x3CF5,                            # PFLUSHS #5,#7,(A0)
    0xF010, 0xA000,                            # PFLUSHR (A0)
    0x43F9, 0x0000, 0x3228,                    # LEA $3228,A1
    0xF011, 0x6200,                            # PMOVE PSR,(A1)
    0xF010, 0x0A00,                            # PMOVE TT0,(A0): F-line on a 68851
    0xF040, 0x0000,                            # PScc D0: F-line (not modelled)
    0xF000, 0x4C00,                            # PMOVE D0,CRP: F-line (64-bit)
    0x23C6, 0x0000, 0x3230,                    # MOVE.L D6,$3230
    0x46FC, 0x0000,                            # MOVE #$0000,SR (user)
    0xF000, 0x2400,                            # PFLUSHA in user mode
    0xF110,                                    # cpSAVE (A0), CpID 0, user
    0x23C6, 0x0000, 0x3234,                    # MOVE.L D6,$3234
    0x23C5, 0x0000, 0x3238,                    # MOVE.L D5,$3238
    0x23FC, 0x600D, 0x600D, 0x0000, 0x3FFC,    # end marker
    0x60FE)
put(0x1800, 0x5286, 0x58AF, 0x0002, 0x4E73)    # ADDQ.L #1,D6; ADDQ.L #4,2(SP); RTE
put(0x1900, 0x5285, 0x54AF, 0x0002, 0x4E73)    # ADDQ.L #1,D5; ADDQ.L #2,2(SP); RTE
open("m851.hex", "w").write("\n".join("%04x" % x for x in mem) + "\n")
