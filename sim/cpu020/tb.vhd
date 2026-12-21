-- The CPU020 probe on the kernel alone (gen.py has the program). Table walks
-- are answered from the same memory (gen_tcjmp.py).
library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all;
use std.textio.all;
entity tb is generic (C020 : integer := 0;
  PROG : string := "program.hex";   -- gen.py or gen_cmpbcc.py's image
  WS : integer := 0;                 -- wait clocks (clkena_in low) per bus access
  P16 : integer := 0;                -- 1: $3800-$38FF is a 16-bit port (DSACK "01")
  M851 : integer := 0;               -- 1: a 68851 fitted (the kernel's PMMU851; gen851.py)
  LIMIT : integer := 200000;         -- give up after this many clocks
  TRACE : integer := 0);             -- >0: print the first TRACE bus beats (address, state, R/W, data)
end;
architecture a of tb is
  signal clk : std_logic := '0';
  signal nReset : std_logic := '0';
  signal data_in, data_write, addr_out : std_logic_vector(31 downto 0);
  signal nWr : std_logic; signal busstate, siz : std_logic_vector(1 downto 0);
  signal FC : std_logic_vector(2 downto 0); signal berr : std_logic;
  type mem_t is array (0 to 65535) of std_logic_vector(15 downto 0);
  signal done : boolean := false;
  signal clkena : std_logic := '1';
  signal dsack : std_logic_vector(1 downto 0) := "00";
  signal pmmu851 : std_logic;
  signal w_req, w_we, m_busy, m_fault, park : std_logic;
  signal valid : std_logic := '1';
  signal w_ack : std_logic := '0';
  signal w_addr, w_wdat : std_logic_vector(31 downto 0);
  signal w_data : std_logic_vector(31 downto 0) := (others => '0');
begin
  clk <= not clk after 5 ns when not done;
  pmmu851 <= '1' when M851 = 1 else '0';
  dut : entity work.TG68KdotC_Kernel
    generic map (SR_Read => 2, VBR_Stackframe => 2, extAddr_Mode => 2, MUL_Mode => 2, DIV_Mode => 2,
                 BitField => 2, BarrelShifter => 2, MUL_Hardware => 1, CPU020 => C020, DATA_WIDTH => 32)
    port map (clk => clk, nReset => nReset, clkena_in => clkena, beat_valid => valid, data_in => data_in,
              dsack => dsack, IPL => "111", IPL_autovector => '1', berr => berr, CPU => "10", PMMU851 => pmmu851,
              pmmu_walker_req => w_req, pmmu_walker_we => w_we, pmmu_walker_addr => w_addr, pmmu_walker_wdat => w_wdat,
              pmmu_walker_ack => w_ack, pmmu_walker_data => w_data, pmmu_walker_berr => '0',
              debug_pmmu_busy => m_busy, debug_pmmu_fault => m_fault,
              addr_out => addr_out, data_write => data_write, siz => siz, nWr => nWr,
              busstate => busstate, FC => FC);
  -- CPU space holds nothing: a coprocessor access ends in a bus error
  -- the 16-bit port answers on D31-D16 (UM 7.2.1), as the LC's RAM and
  -- the Mac II's 16-bit NuBus and I/O devices do
  dsack <= "01" when P16 = 1 and addr_out(31 downto 8) = x"000038" and busstate /= "01" else "00";
  -- as tg68k.v: no bus cycle while the PMMU is busy, walking or faulted, and
  -- a fault releases the beat with no data
  park <= m_busy or m_fault or w_req;
  berr <= '1' when FC = "111" and (busstate = "10" or busstate = "11") else '0';
  process
    variable mem : mem_t;
    file f : text; variable l : line; variable w : std_logic_vector(15 downto 0); variable i, n, tail : integer;
    variable a : integer; variable sn : integer; variable wc : integer := 0;
    variable w0 : integer := 0;   -- walks through the root table's entry 0 (gen_tcjmp.py)
    impure function rd(ad : integer) return std_logic_vector is
    begin return mem(ad / 2) & mem(ad / 2 + 1); end;
    procedure pr(s : string; ad : integer) is variable o : line;
    begin write(o, s); write(o, string'("=")); hwrite(o, rd(ad)); writeline(output, o); end;
  begin
    file_open(f, PROG, read_mode); i := 0;
    while not endfile(f) loop readline(f, l); hread(l, w); mem(i) := w; i := i + 1; end loop;
    data_in <= (others => '0');
    for k in 1 to 20 loop wait until rising_edge(clk); end loop;
    nReset <= '1'; tail := -1; n := 0;
    while n < LIMIT loop
      wait until falling_edge(clk);
      a := to_integer(unsigned(addr_out(16 downto 2))) * 2;
      if busstate = "11" and nWr = '0' and FC /= "111" and park = '0' then
        if siz = "00" then sn := 4; else sn := to_integer(unsigned(siz)); end if;
        if addr_out(1 downto 0) = "00" then mem(a)(15 downto 8) := data_write(31 downto 24); end if;
        if to_integer(unsigned(addr_out(1 downto 0))) <= 1 and to_integer(unsigned(addr_out(1 downto 0))) + sn > 1 then mem(a)(7 downto 0) := data_write(23 downto 16); end if;
        if to_integer(unsigned(addr_out(1 downto 0))) <= 2 and to_integer(unsigned(addr_out(1 downto 0))) + sn > 2 then mem(a+1)(15 downto 8) := data_write(15 downto 8); end if;
        if to_integer(unsigned(addr_out(1 downto 0))) + sn > 3 then mem(a+1)(7 downto 0) := data_write(7 downto 0); end if;
        if addr_out = x"00003FFC" and tail < 0 then tail := 20; end if;
      end if;
      if TRACE > 0 and n < TRACE and busstate /= "01" and park = '0' then
        write(l, string'("beat ")); hwrite(l, addr_out); write(l, string'(" st="));
        write(l, to_integer(unsigned(busstate))); write(l, string'(" wr="));
        write(l, std_logic'image(nWr)); write(l, string'(" fc=")); write(l, to_integer(unsigned(FC)));
        write(l, string'(" d=")); hwrite(l, data_write); writeline(output, l);
      end if;
      -- the table walker's port: a longword a request, one clock's acknowledge
      if w_req = '1' and w_ack = '0' then
        a := to_integer(unsigned(w_addr(16 downto 2))) * 2;
        if w_we = '1' then mem(a) := w_wdat(31 downto 16); mem(a + 1) := w_wdat(15 downto 0);
        elsif w_addr = x"00004000" then w0 := w0 + 1; end if;
        w_data <= mem(a) & mem(a + 1); w_ack <= '1';
      else w_ack <= '0'; end if;
      valid <= not m_fault;
      if m_fault = '1' then clkena <= '1'; wc := 0;
      elsif park = '1' then clkena <= '0';
      elsif busstate /= "01" and wc < WS then clkena <= '0'; wc := wc + 1;
      else clkena <= '1'; wc := 0; end if;
      a := to_integer(unsigned(addr_out(16 downto 2))) * 2;
      if dsack = "01" then
        a := to_integer(unsigned(addr_out(16 downto 1)));
        data_in <= mem(a) & mem(a);
      else
        data_in <= mem(a) & mem(a + 1);
      end if;
      if tail > 0 then tail := tail - 1; end if;
      exit when tail = 0;
      n := n + 1;
    end loop;
    pr("marker", 16#3FFC#); pr("Fline_super", 16#3000#); pr("CACR", 16#3004#);
    pr("Fline_total", 16#3008#); pr("priv", 16#300C#);
    pr("cmpA", 16#3010#); pr("cmpB", 16#3014#);
    for k in 0 to 14 loop pr("m" & integer'image(k), 16#3200# + 4 * k); end loop;
    write(l, string'("walk0=")); write(l, w0); writeline(output, l);
    done <= true; wait;
  end process;
end;
