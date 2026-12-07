--------------------------------------------------------------------------------
--                                            __ _      _     _               --
--                                           / _(_)    | |   | |              --
--                __ _ _   _  ___  ___ _ __ | |_ _  ___| | __| |              --
--               / _` | | | |/ _ \/ _ \ '_ \|  _| |/ _ \ |/ _` |              --
--              | (_| | |_| |  __/  __/ | | | | | |  __/ | (_| |              --
--               \__, |\__,_|\___|\___|_| |_|_| |_|\___|_|\__,_|              --
--                  | |                                                       --
--                  |_|                                                       --
--                                                                            --
--                                                                            --
--              MPSoC-MPI Verification                                        --
--              Procedures PERIPHERAL Design Wrapper                          --
--              AMBA4 APB4 Bus Interface                                      --
--                                                                            --
--------------------------------------------------------------------------------
-- Copyright (c) 2022-2025 by the author(s)
--
-- Permission is hereby granted, free of charge, to any person obtaining a copy
-- of this software and associated documentation files (the "Software"), to deal
-- in the Software without restriction, including without limitation the rights
-- to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
-- copies of the Software, and to permit persons to whom the Software is
-- furnished to do so, subject to the following conditions:
--
-- The above copyright notice and this permission notice shall be included in
-- all copies or substantial portions of the Software.
--
-- THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
-- IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
-- FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
-- AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
-- LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
-- OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
-- THE SOFTWARE.
--
--------------------------------------------------------------------------------
-- Author(s):
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.peripheral_apb4_pkg.all;

package peripheral_types_design_pkg is

  component peripheral_types_design is
    generic (
      NOC_FLIT_WIDTH : integer := 32;
      SIZE           : integer := 16;
      N              : integer := 1
    );
    port (
      clk            : in  std_logic;
      rst            : in  std_logic;
      apb4_psel_i    : in  std_logic;
      apb4_penable_i : in  std_logic;
      apb4_paddr_i   : in  std_logic_vector(31 downto 0);
      apb4_pwrite_i  : in  std_logic;
      apb4_pwdata_i  : in  std_logic_vector(31 downto 0);
      apb4_pstrb_i   : in  std_logic_vector(3 downto 0);
      apb4_pprot_i   : in  std_logic_vector(2 downto 0);
      apb4_prdata_o  : out std_logic_vector(31 downto 0);
      apb4_pready_o  : out std_logic;
      apb4_pslverr_o : out std_logic;
      irq            : out std_logic
    );
  end component peripheral_types_design;

end package peripheral_types_design_pkg;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.peripheral_apb4_pkg.all;

entity peripheral_types_design is
  generic (
    NOC_FLIT_WIDTH : integer := 32;
    SIZE           : integer := 16;
    N              : integer := 1
  );
  port (
      clk            : in  std_logic;
      rst            : in  std_logic;
      apb4_psel_i    : in  std_logic;
      apb4_penable_i : in  std_logic;
      apb4_paddr_i   : in  std_logic_vector(31 downto 0);
      apb4_pwrite_i  : in  std_logic;
      apb4_pwdata_i  : in  std_logic_vector(31 downto 0);
      apb4_pstrb_i   : in  std_logic_vector(3 downto 0);
      apb4_pprot_i   : in  std_logic_vector(2 downto 0);
      apb4_prdata_o  : out std_logic_vector(31 downto 0);
      apb4_pready_o  : out std_logic;
      apb4_pslverr_o : out std_logic;
      irq            : out std_logic
  );
end entity peripheral_types_design;

architecture rtl of peripheral_types_design is
  component peripheral_mpi_apb4 is
    generic (
      NOC_FLIT_WIDTH : integer := 32;
      SIZE           : integer := 16;
      N              : integer := 1
    );
    port (
      clk           : in  std_logic;
      rst           : in  std_logic;
      noc_out_flit  : out std_logic_vector(N*NOC_FLIT_WIDTH-1 downto 0);
      noc_out_last  : out std_logic_vector(N-1 downto 0);
      noc_out_valid : out std_logic_vector(N-1 downto 0);
      noc_out_ready : in  std_logic_vector(N-1 downto 0);
      noc_in_flit   : in  std_logic_vector(N*NOC_FLIT_WIDTH-1 downto 0);
      noc_in_last   : in  std_logic_vector(N-1 downto 0);
      noc_in_valid  : in  std_logic_vector(N-1 downto 0);
      noc_in_ready  : out std_logic_vector(N-1 downto 0);
      apb4_psel_i    : in  std_logic;
      apb4_penable_i : in  std_logic;
      apb4_paddr_i   : in  std_logic_vector(31 downto 0);
      apb4_pwrite_i  : in  std_logic;
      apb4_pwdata_i  : in  std_logic_vector(31 downto 0);
      apb4_pstrb_i   : in  std_logic_vector(3 downto 0);
      apb4_pprot_i   : in  std_logic_vector(2 downto 0);
      apb4_prdata_o  : out std_logic_vector(31 downto 0);
      apb4_pready_o  : out std_logic;
      apb4_pslverr_o : out std_logic;
      irq            : out std_logic
    );
  end component peripheral_mpi_apb4;

  signal noc_loop_flit  : std_logic_vector(N*NOC_FLIT_WIDTH-1 downto 0);
  signal noc_loop_last  : std_logic_vector(N-1 downto 0);
  signal noc_loop_valid : std_logic_vector(N-1 downto 0);
  signal noc_loop_ready : std_logic_vector(N-1 downto 0);
begin
  dut : peripheral_mpi_apb4
    generic map (
      NOC_FLIT_WIDTH => NOC_FLIT_WIDTH,
      SIZE           => SIZE,
      N              => N
    )
    port map (
      clk           => clk,
      rst           => rst,
      noc_out_flit  => noc_loop_flit,
      noc_out_last  => noc_loop_last,
      noc_out_valid => noc_loop_valid,
      noc_out_ready => noc_loop_ready,
      noc_in_flit   => noc_loop_flit,
      noc_in_last   => noc_loop_last,
      noc_in_valid  => noc_loop_valid,
      noc_in_ready  => noc_loop_ready,
      apb4_psel_i    => apb4_psel_i,
      apb4_penable_i => apb4_penable_i,
      apb4_paddr_i   => apb4_paddr_i,
      apb4_pwrite_i  => apb4_pwrite_i,
      apb4_pwdata_i  => apb4_pwdata_i,
      apb4_pstrb_i   => apb4_pstrb_i,
      apb4_pprot_i   => apb4_pprot_i,
      apb4_prdata_o  => apb4_prdata_o,
      apb4_pready_o  => apb4_pready_o,
      apb4_pslverr_o => apb4_pslverr_o,
      irq           => irq
    );
end architecture rtl;
