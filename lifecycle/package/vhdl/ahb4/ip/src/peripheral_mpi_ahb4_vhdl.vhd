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
--              Peripheral-MPI for MPSoC                                      --
--              Message Passing Interface for MPSoC                           --
--              AHB4 Bus Interface                                            --
--                                                                            --
--------------------------------------------------------------------------------

-- Copyright (c) 2018-2019 by the author(s)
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
--   Stefan Wallentowitz <stefan.wallentowitz@tum.de>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
use ieee.std_logic_1164.all;

entity peripheral_mpi_ahb4_vhdl is
  port (
    -- Common and peripheral signals
    clk                       : in  std_logic;
    rst                       : in  std_logic;
    noc_out_flit              : out std_logic_vector(31 downto 0);
    noc_out_last              : out std_logic_vector(0 downto 0);
    noc_out_valid             : out std_logic_vector(0 downto 0);
    noc_out_ready             : in  std_logic_vector(0 downto 0);
    noc_in_flit               : in  std_logic_vector(31 downto 0);
    noc_in_last               : in  std_logic_vector(0 downto 0);
    noc_in_valid              : in  std_logic_vector(0 downto 0);
    noc_in_ready              : out std_logic_vector(0 downto 0);
    irq                       : out std_logic;

    -- AHB4 slave interface
    s_ahb4_hsel               : in  std_logic;
    s_ahb4_haddr              : in  std_logic_vector(31 downto 0);
    s_ahb4_hwdata             : in  std_logic_vector(31 downto 0);
    s_ahb4_hwrite             : in  std_logic;
    s_ahb4_hsize              : in  std_logic_vector(2 downto 0);
    s_ahb4_hburst             : in  std_logic_vector(2 downto 0);
    s_ahb4_hprot              : in  std_logic_vector(3 downto 0);
    s_ahb4_htrans             : in  std_logic_vector(1 downto 0);
    s_ahb4_hmastlock          : in  std_logic;
    s_ahb4_hrdata             : out std_logic_vector(31 downto 0);
    s_ahb4_hreadyout          : out std_logic;
    s_ahb4_hresp              : out std_logic
  );
end entity peripheral_mpi_ahb4_vhdl;

architecture rtl of peripheral_mpi_ahb4_vhdl is
begin

  u_peripheral : entity work.peripheral_mpi_ahb4
    port map (
      clk                       => clk,
      rst                       => rst,
      noc_out_flit              => noc_out_flit,
      noc_out_last              => noc_out_last,
      noc_out_valid             => noc_out_valid,
      noc_out_ready             => noc_out_ready,
      noc_in_flit               => noc_in_flit,
      noc_in_last               => noc_in_last,
      noc_in_valid              => noc_in_valid,
      noc_in_ready              => noc_in_ready,
      ahb4_hsel_i               => s_ahb4_hsel,
      ahb4_haddr_i              => s_ahb4_haddr,
      ahb4_hwdata_i             => s_ahb4_hwdata,
      ahb4_hwrite_i             => s_ahb4_hwrite,
      ahb4_hsize_i              => s_ahb4_hsize,
      ahb4_hburst_i             => s_ahb4_hburst,
      ahb4_hprot_i              => s_ahb4_hprot,
      ahb4_htrans_i             => s_ahb4_htrans,
      ahb4_hmastlock_i          => s_ahb4_hmastlock,
      ahb4_hrdata_o             => s_ahb4_hrdata,
      ahb4_hready_o             => s_ahb4_hreadyout,
      ahb4_hresp_o              => s_ahb4_hresp,
      irq                       => irq
    );

end architecture rtl;
