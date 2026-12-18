"""Prove the PMMU's cached-page aligner against its general aligner (GHDL/Yosys)."""

from pathlib import Path
import re
import subprocess
import tempfile


rtl = Path(__file__).resolve().parents[2] / "rtl/tg68k/TG68K_PMMU_030.vhd"
source = rtl.read_text(encoding="utf-8")


def extract(pattern):
    match = re.search(pattern, source, re.DOTALL)
    if not match:
        raise RuntimeError(f"Check PMMU declarations for {pattern}")
    return match.group()


# Use the actual RTL bodies. The unconstrained address represents any request
# to any entry. Equality of the full result implies equality against any tag.
probe = f"""
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
entity check_atc is
  port(request_addr : in std_logic_vector(31 downto 0);
       ps : in integer range 0 to 15;
       general_shift : in integer range 0 to 32;
       ok : out std_logic);
end entity;
architecture proof of check_atc is
  {extract('subtype atc_shift_bits_t is .*?;')}
  {extract('function align_addr[(].*?end function;')}
  {extract('function align_atc[(].*?end function;')}
  {extract('function get_page_offset_bits[(].*?end function;')}
  signal cached : atc_shift_bits_t;
begin
  cached <= get_page_offset_bits(ps);
  ok <= '1' when align_atc(request_addr, cached) = align_addr(request_addr, cached)
             and align_addr(request_addr, general_shift) =
                 std_logic_vector(shift_left(shift_right(unsigned(request_addr), general_shift), general_shift))
             and (ps >= 8 or cached = 12)
             and (ps < 8 or cached = ps)
        else '0';
end architecture;
"""

with tempfile.TemporaryDirectory() as work:
    Path(work, "probe.vhd").write_text(probe)
    with Path(work, "probe.v").open("w") as output:
        subprocess.run(["ghdl", "synth", "--std=08", "--out=verilog",
                        "probe.vhd", "-e", "check_atc"],
                       cwd=work, stdout=output, check=True)
    subprocess.run(["yosys", "-p", "read_verilog probe.v; prep -top check_atc; "
                    "sat -verify -prove ok 1 -show-inputs"], cwd=work, check=True)
