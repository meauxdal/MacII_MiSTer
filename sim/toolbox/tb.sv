// Drive the initiator pins at the 53C80 boundary. Keep the real SCSI
// selection, deskew, service buffers and slot 3 mux in the test.
module tb;
  reg clk=0, reset_n=0, mount=0, ro=0, ack=0, push=0;
  reg [2:0] disks=0;
  reg [12:0] addr=0;
  reg [15:0] word_in=0;
  wire [15:0] word_out;
  wire [31:0] lba;
  wire rd,wr;
  wire [2:0] disk_rd,disk_wr;
  reg sel=0, handshake=0, drive=0, rst=0;
  reg [7:0] db=0;
  always #5 clk=!clk;
  se30_scsi dut(.clk(clk),.reset_n(reset_n),.sys_reset_n(reset_n),
    .cs(1'b0),.dack(1'b0),.rd(1'b0),.wr(1'b0),.rs(3'b0),.wdata(8'b0),
    .img_mounted(disks),.img_blocks(32'd32768),.io_ack(3'b0),
    .io_rd(disk_rd),.io_wr(disk_wr),
    .tb_mount(mount),.tb_readonly(ro),.tb_ack(ack),.tb_lba(lba),
    .tb_rd(rd),.tb_wr(wr),.tb_din(word_out),
    .sd_buff_addr(addr),.sd_buff_dout(word_in),.sd_buff_wr(push));

  task tick; @(negedge clk); endtask
  task announce(input bit flag);
    begin ro=flag; mount=1; tick; mount=0; tick; end
  endtask
  task beat(input [2:0] phase, input [7:0] value, input bit check_data);
    begin
      while (!dut.b_req) tick;
      if ({dut.t_msg_b,dut.t_cd_b,dut.t_io_b} !== phase)
        $fatal(1,"phase expected %b got %b",phase,{dut.t_msg_b,dut.t_cd_b,dut.t_io_b});
      if (phase[0] && check_data && dut.b_db !== value)
        $fatal(1,"expected %h got %h",value,dut.b_db);
      drive=!phase[0]; db=value; handshake=1; repeat(5) tick;
      handshake=0; repeat(5) tick; drive=0;
    end
  endtask
  task command(input integer id, input [79:0] cdb, input integer size);
    integer i;
    begin
      db=8'h80 | (1<<id); drive=1; sel=1; repeat(4) tick; sel=0;
      if (!dut.b_bsy) $fatal(1,"selection failed");
      for(i=0;i<size;i=i+1) beat(2,cdb[79-i*8 -: 8],1);
    end
  endtask
  task finish_cmd(input [7:0] status);
    begin
      beat(3,status,1); beat(7,0,1); repeat(4) tick;
      if (dut.b_bsy || rd || wr) $fatal(1,"bus still busy");
    end
  endtask
  task block_io(input bit write, input [31:0] sector, input integer len, input [7:0] opcode);
    integer j;
    begin
      while (!(rd||wr)) tick;
      if ({wr,rd,lba} !== {write,!write,sector}) $fatal(1,"bad request %h expected %h",lba,sector);
      ack=1; push=!write;
      for(j=0;j<256;j=j+1) begin
        addr=j;
        if (sector[30:0]==0) case(j)
          0: word_in=16'hb500;
          1: word_in={len[7:0],len[15:8]};
          2: word_in={15'b0,len[16]};
          default: word_in=0;
        endcase
        else word_in={j[7:0],sector[7:0]};
        tick;
        if (write && j==0 && sector[30:0]==0 && word_out[7:0]!==opcode) $fatal(1,"bad opcode %h",word_out);
        if (write && opcode==8'hd3 && j==8 && word_out!==16'h4241) $fatal(1,"upload name");
        if (write && opcode==8'hd4 && j==0 && sector!=0 && word_out!==16'hf1f0) $fatal(1,"upload tail");
      end
      ack=0; push=0; repeat(3) tick;
    end
  endtask
  task exchange(input bit changer, input [7:0] op, input integer len);
    integer i,j;
    reg [31:0] tag;
    begin
      tag=changer ? 32'h80000000 : 0;
      command(changer ? 3 : 0,{op,72'b0},10);
      if(op==8'hd3) for(i=0;i<33;i=i+1) beat(0,65+i,1);
      if(op==8'hd4) begin
        for(i=0;i<512;i=i+1) beat(0,i,1);
        block_io(1,1,0,op);
      end
      block_io(1,tag,0,op);
      block_io(0,tag,len,op);
      fork
        for(j=1;j<=(len+511)/512;j=j+1) block_io(0,tag+j,0,op);
        for(i=0;i<len;i=i+1) beat(1,i[0] ? (i>>1) : (1+(i>>9)),1);
      join
      finish_cmd(0);
    end
  endtask
  integer k;
  always @(negedge clk) if (reset_n && (|disk_rd || |disk_wr)) $fatal(1,"unexpected disk I/O");
  initial begin #10000000; $fatal(1,"timeout"); end
  initial begin
    force dut.c_db=db; force dut.c_db_en=drive; force dut.c_sel=sel;
    force dut.c_ack=handshake; force dut.c_rst=rst;
    repeat(8) tick; reset_n=1; disks=3; tick; disks=0; repeat(8) tick;
    command(0,80'hd2000000000000000000,10); finish_cmd(2);
    command(3,80'hda000000000000000000,10); finish_cmd(2);
    announce(0);
    exchange(1,8'hda,1);
    // Preserve the CD target's initial UNIT ATTENTION, then detect the
    // changer even without media or a shared folder.
    command(3,80'h1a003100380000000000,6); finish_cmd(2);
    command(3,80'h1a003100380000000000,6);
    for(k=0;k<56;k=k+1) beat(1,8'h42,k==14);
    finish_cmd(0);
    command(0,80'hd9000000000000000000,10); finish_cmd(2);
    announce(1);
    command(1,80'hd2000000000000000000,10); finish_cmd(2);
    command(0,80'h1a003100380000000000,6);
    for(k=0;k<56;k=k+1) beat(1,8'h42,k==14);
    finish_cmd(0);
    command(0,80'hd9010000000000000800,10);
    for(k=0;k<8;k=k+1) beat(1,k==1 ? 8'h82 : 0,1);
    finish_cmd(0);
    // A truncated response must trigger another status read, not a replay.
    command(0,80'hd2000000000000000000,10);
    block_io(1,0,0,8'hd2);
    while(!rd) tick;
    addr=0; ack=1; push=1; word_in=16'hb500; tick; ack=0; push=0; tick;
    block_io(0,0,0,8'hd2); finish_cmd(0);
    exchange(0,8'hd2,1); exchange(0,8'hd0,1024); exchange(0,8'hd1,9217);
    exchange(0,8'hd3,0); exchange(0,8'hd4,0); exchange(0,8'hd5,0);
    exchange(1,8'hd7,1024); exchange(1,8'hd8,0);
    // A stopped initiator must not commit a partial file.
    command(0,80'hd4000000000000000000,10);
    beat(0,8'h55,1); repeat(65600) tick; finish_cmd(2);
    // Force the SEND ring to wrap. Tail sectors must precede the CDB.
    command(0,80'hd4000000000012000000,10);
    fork
      for(k=0;k<18*512;k=k+1) beat(0,k,1);
      begin : ship
        integer n;
        for(n=1;n<=18;n=n+1) block_io(1,n,0,8'hd4);
      end
    join
    block_io(1,0,0,8'hd4); block_io(0,0,0,8'hd4); finish_cmd(0);
    command(0,80'hd2000000000000000000,10);
    while(!wr) tick;
    rst=1; repeat(5) tick; rst=0; repeat(5) tick;
    exchange(1,8'hda,1);
    command(0,80'h12000000240000000000,6);
    for(k=0;k<36;k=k+1) beat(1,0,k==0);
    finish_cmd(0);
    $display("PASS shared slot 3"); $finish;
  end
endmodule
