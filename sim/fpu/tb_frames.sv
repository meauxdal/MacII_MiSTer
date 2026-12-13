`timescale 1ns/1ps
module tb_frames #(parameter [0:0] M68881 = 1'b1);
  localparam [15:0] IDLE = M68881 ? 16'h1F18 : 16'h1F38;
  localparam [15:0] BUSY = M68881 ? 16'h1FB4 : 16'h1FD4;
  localparam [15:0] NULL_FMT = {8'h00, IDLE[7:0]};
  localparam [15:0] AGAIN = {8'h01, IDLE[7:0]};
  localparam [15:0] BAD = {8'h02, IDLE[7:0]};
  reg clk=0, ce=0, reset=1, cs=0, rw=0;
  reg [4:0] a;
  reg [31:0] din;
  wire [31:0] dout;
  wire [1:0] dsack_n;
  se30_fpu #(.M68881(M68881)) dut (
    .clk(clk), .ce(ce), .reset(reset), .cs(cs), .rw(rw), .a(a),
    .din(din), .dout(dout), .dsack_n(dsack_n));
  always #5 clk = !clk;
  always @(posedge clk) ce <= !ce;
  initial #2000000 $fatal(1,"timeout at CIR %h, response %h",a,dout);

  reg [31:0] data, frame[1:53];
  wire [15:0] reply = data[31:16];
  task cycle(input bit read_op, input [4:0] addr, input [31:0] value);
    begin
      @(negedge clk);
      cs=1; rw=read_op; a=addr; din=value;
      do @(negedge clk); while (dsack_n === 2'b11);
      if (dsack_n !== (addr[4] ? 2'b00 : 2'b01)) $fatal(1,"DSACK %b",dsack_n);
      data=dout;
      cs=0;
      repeat(2) @(negedge clk);
    end
  endtask
  task rd(input [4:0] addr);
    cycle(1,addr,0);
  endtask
  task wr(input [4:0] addr, input [31:0] value);
    cycle(0,addr,value);
  endtask
  task check_word(input [15:0] expected);
    if (reply !== expected) $fatal(1,"CIR %h expected %h got %h",a,expected,reply);
  endtask
  task header(input [15:0] fmt, input [15:0] expected);
    begin
      wr(6,{fmt,16'd0}); rd(6); check_word(expected);
    end
  endtask
  task save(input [15:0] fmt);
    integer k;
    begin
      rd(4);
      while (reply === AGAIN) rd(4);
      check_word(fmt);
      for (k=fmt[7:2]; k>0; k=k-1) begin
        rd(16); frame[k]=data;
      end
      rd(0); check_word(16'h0802);
    end
  endtask
  task restore(input [15:0] fmt);
    integer k;
    begin
      header(fmt,fmt);
      for (k=1; k<=fmt[7:2]; k=k+1) wr(16,frame[k]);
    end
  endtask
  task response;
    begin
      rd(0);
      while (reply === 16'h8900) rd(0);
    end
  endtask
  task read_fp0;
    begin
      wr(10,32'h64000000); // FMOVE.S FP0,<ea>
      response;
      check_word(16'h3104);
      rd(16);
    end
  endtask
  localparam N = IDLE[7:2];
  initial begin
    repeat(6) @(negedge clk);
    reset=0;
    repeat(24) @(negedge clk);
    rd(4); check_word(NULL_FMT);
    header(M68881 ? 16'h1F38 : 16'h1F18,BAD);
    header(M68881 ? 16'h1FD4 : 16'h1FB4,BAD);
    header({8'h3F,IDLE[7:0]},BAD);
    header(16'h00A5,16'h00A5);
    rd(4); check_word(NULL_FMT);

    // Pending condition survives the idle frame. A nested save is illegal.
    wr(14,32'h000F0000);
    rd(4); check_word(IDLE);
    rd(4); check_word(BAD);
    wr(2,32'h00010000);
    wr(14,32'h000F0000);
    save(IDLE);
    if (frame[1] !== (M68881 ? 32'h000FFFFF : 32'h000F0000) ||
        frame[N][30:27] !== 4'b0011) $fatal(1,"idle layout %h %h",frame[1],frame[N]);
    frame[N-4]=32'h40000000; frame[N-3]=32'hABCDEF01; frame[N-2]=32'h23456789;
    restore(IDLE);
    rd(0); check_word(16'h0801);
    save(IDLE);
    if ({frame[N-4],frame[N-3],frame[N-2]} !== 96'h40000000ABCDEF0123456789)
      $fatal(1,"exceptional operand");

    // Make divide-by-zero pending using the programmer's model and BIU bit 27.
    wr(10,32'h98000000); response; check_word(16'h9608);
    wr(16,32'h400); wr(16,32'h400); rd(0); check_word(16'h0802);
    frame[N][27]=0;
    restore(IDLE);
    wr(14,0); rd(0); check_word(16'h1C32);
    wr(2,32'h00020000); // exception acknowledge
    save(IDLE);
    if (frame[N][27] !== 0) $fatal(1,"lost pending exception");
    frame[N][27]=1;
    restore(IDLE);
    wr(14,0); rd(0); check_word(16'h0800);
    header(16'h00A5,16'h00A5);
    repeat(24) @(negedge clk);
    wr(10,32'hBC000000); response; check_word(16'hB20C);
    repeat(3) begin
      rd(16); if (data !== 0) $fatal(1,"null restore control register %h",data);
    end
    rd(0); check_word(16'h0802);

    // Interrupt FMOVE.D halfway through 1.0, then finish the restored write.
    wr(10,32'h54000000); response; check_word(16'h1608);
    wr(16,32'h3FF00000);
    save(BUSY);
    header(0,0);
    restore(BUSY);
    wr(16,0);
    if (M68881) begin
      // A CU move still retiring must not be lost, or stall a save forever.
      save(IDLE);
      restore(IDLE);
    end else repeat(400) @(negedge clk);
    read_fp0();
    if (data !== 32'h3F800000) $fatal(1,"partial double %h",data);

    // Mid-store, the next double word must survive the round trip.
    wr(10,32'h74000000); response; check_word(16'h3208);
    rd(16);
    if (data !== 32'h3FF00000) $fatal(1,"store high %h",data);
    save(M68881 ? BUSY : IDLE);
    restore(M68881 ? BUSY : IDLE);
    rd(16);
    if (data !== 0) $fatal(1,"store low %h",data);

    // FSIN(1) has microcode checkpoints. Resume after saving T0-T10.
    wr(10,32'h000E0000); response; check_word(16'h0900);
    repeat(80) @(negedge clk);
    if (M68881) begin
      wr(10,32'h00220000); // FADD FP0,FP0 must wait behind FSIN
      rd(0); check_word(16'h8900);
    end
    rd(4); check_word(AGAIN);
    save(BUSY);
    wr(10,32'h00040000); response; check_word(16'h0900); // FSQRT FP0
    repeat(2000) @(negedge clk);
    restore(BUSY);
    repeat(12000) @(negedge clk);
    if (M68881) begin
      response; check_word(16'h0900);
      save(IDLE); // poll immediately, even while FADD is queued
    end
    read_fp0();
    if (data !== (M68881 ? 32'h3FD76AA4 : 32'h3F576AA4)) $fatal(1,"resumed FSIN %h",data);
    $display("PASS MC6888%0d",M68881 ? 1 : 2);
    $finish;
  end
endmodule
