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
--              APB4 Bus Interface                                            --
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

entity peripheral_mpi_apb4_vhdl is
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

    -- APB4 slave interface
    s_apb4_psel               : in  std_logic;
    s_apb4_penable            : in  std_logic;
    s_apb4_paddr              : in  std_logic_vector(31 downto 0);
    s_apb4_pwrite             : in  std_logic;
    s_apb4_pwdata             : in  std_logic_vector(31 downto 0);
    s_apb4_pstrb              : in  std_logic_vector(3 downto 0);
    s_apb4_pprot              : in  std_logic_vector(2 downto 0);
    s_apb4_prdata             : out std_logic_vector(31 downto 0);
    s_apb4_pready             : out std_logic;
    s_apb4_pslverr            : out std_logic
  );
end entity peripheral_mpi_apb4_vhdl;

architecture rtl of peripheral_mpi_apb4_vhdl is
begin

  u_peripheral : entity work.peripheral_mpi_apb4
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
      apb4_psel_i               => s_apb4_psel,
      apb4_penable_i            => s_apb4_penable,
      apb4_paddr_i              => s_apb4_paddr,
      apb4_pwrite_i             => s_apb4_pwrite,
      apb4_pwdata_i             => s_apb4_pwdata,
      apb4_pstrb_i              => s_apb4_pstrb,
      apb4_pprot_i              => s_apb4_pprot,
      apb4_prdata_o             => s_apb4_prdata,
      apb4_pready_o             => s_apb4_pready,
      apb4_pslverr_o            => s_apb4_pslverr,
      irq                       => irq
    );

end architecture rtl;
