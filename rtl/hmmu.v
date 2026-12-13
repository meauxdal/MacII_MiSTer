// Mac II HMMU / AMU address translation
//
// When VIA2 PB3 is driven low (DDRB[3]=1 and ORB[3]=0), the Mac II HMMU
// is active: the low 24 bits of every CPU bus cycle get remapped to the
// 32-bit physical address space using the same table used by MAME's
// hmmu_translate_addr() and Snow's amu_translate():
//
//   24-bit input          32-bit physical
//   0x00_0000..0x7F_FFFF  0x0000_0000 | addr24                    RAM
//   0x80_0000..0x8F_FFFF  0x4000_0000 | (addr24 & 0xFFFFF)        ROM
//   0x90..0xEF            0xF000_0000 | ((addr24 & 0xF00000)<<4)
//                                     | (addr24 & 0xFFFFF)        NuBus
//   0xF0_0000..0xFF_FFFF  0x50F0_0000 | (addr24 & 0xFFFFF)        I/O
//
// MAME models the Mac II I/O map at 0x5000_0000 with a 0x00f0_0000 mirror,
// so both 0x500x_xxxx and 0x50Fx_xxxx resolve there. This core's physical
// decoder intentionally only selects the verified 0x50Fx_xxxx window, so the
// translated HMMU output must land in that window.
//
// When PB3 is high (DDRB[3]=1, ORB[3]=1) or configured as input, the
// HMMU is inactive and the address passes through unchanged (full 32-bit
// mode). Purely combinational.

module hmmu (
    input  [31:0] addr_in,
    input         active,       // 1 = 24-bit HMMU mode, 0 = passthrough
    output [31:0] addr_out
);
    wire [3:0] region = addr_in[23:20];
    (* keep *) reg [31:20] mapped;

    always @* begin
        casez (region)
            4'b0???: mapped = {8'h00, region};        // 0..7 RAM
            4'b1000: mapped = 12'h400;                // 8    ROM
            4'b1001,
            4'b1010,
            4'b1011,
            4'b1100,
            4'b1101,
            4'b1110: mapped = {4'hF, region, 4'h0};   // 9..E NuBus
            4'b1111: mapped = 12'h50F;                // F    I/O
            default: mapped = {8'h00, region};
        endcase
    end

    // In 24-bit mode the Mac II HMMU/AMU masks off the CPU address high byte.
    // Resource handles and master-pointer flags commonly use high bits such as
    // $A0; those still must translate through the low 24-bit address.
    // FC can arrive late through MOVES and the PMMU fault comparison.
    // Keep the table independent of that select so only the final mux
    // waits for it. Every region passes the low 20 bits through.
    assign addr_out = {active ? mapped : addr_in[31:20], addr_in[19:0]};
endmodule
