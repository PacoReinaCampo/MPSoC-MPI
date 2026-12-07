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
--              Osvvm PERIPHERAL Testbench                                    --
--              BackBone Bus Interface                                        --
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
use std.env.all;
library osvvm;
use osvvm.CoveragePkg.all;
use work.peripheral_bb_pkg.all;
use work.peripheral_osvvm_design_pkg.all;
use work.peripheral_osvvm_model_pkg.all;

entity peripheral_osvvm_testbench is
end entity peripheral_osvvm_testbench;

architecture test of peripheral_osvvm_testbench is
  signal clk       : std_logic := '0';
  signal rst       : std_logic := '1';
  signal bb_addr_i : std_logic_vector(31 downto 0) := (others => '0');
  signal bb_din_i  : std_logic_vector(31 downto 0) := (others => '0');
  signal bb_en_i   : std_logic := '0';
  signal bb_we_i   : std_logic := '0';
  signal bb_dout_o : std_logic_vector(31 downto 0);
  signal bb_ack_o  : std_logic;
  signal bb_err_o  : std_logic;
  signal irq       : std_logic;
begin
  clk <= not clk after 5 ns;

  dut : entity work.peripheral_osvvm_design
    port map (
      clk => clk,
      rst => rst,
      bb_addr_i => bb_addr_i,
      bb_din_i  => bb_din_i,
      bb_en_i   => bb_en_i,
      bb_we_i   => bb_we_i,
      bb_dout_o => bb_dout_o,
      bb_ack_o  => bb_ack_o,
      bb_err_o  => bb_err_o,
      irq => irq
    );

  stimulus : process
    variable cov   : bus_cov_bins_t := init_bus_cov;
    variable rdata : std_logic_vector(31 downto 0);
    variable err   : std_logic;

    procedure reset_bus is
    begin
      rst       <= '1';
      bb_addr_i <= (others => '0');
      bb_din_i  <= (others => '0');
      bb_en_i   <= '0';
      bb_we_i   <= '0';
      wait until falling_edge(clk);
      wait until falling_edge(clk);
      rst       <= '0';
      wait until falling_edge(clk);
    end procedure;

    procedure do_op(
      constant we       : in std_logic;
      constant addr     : in std_logic_vector(31 downto 0);
      constant wdata    : in std_logic_vector(31 downto 0);
      constant exp_data : in std_logic_vector(31 downto 0);
      constant exp_err  : in std_logic
    ) is
    begin
      wait until falling_edge(clk);
      bb_addr_i <= addr;
      bb_din_i  <= wdata;
      bb_we_i   <= we;
      bb_en_i   <= '1';
      wait for 1 ns;
      while bb_ack_o = '0' and bb_err_o = '0' loop
        wait until rising_edge(clk);
        wait for 1 ns;
      end loop;
      err   := bb_err_o;
      rdata := bb_dout_o;
      wait until rising_edge(clk);
      wait until falling_edge(clk);
      bb_en_i <= '0';
      assert err = exp_err report "OSVVM MPI BB err mismatch" severity failure;
      if we = '0' and exp_err = '0' then
        assert rdata = exp_data report "OSVVM MPI BB rdata mismatch" severity failure;
      end if;
    end procedure;
  begin
    reset_bus;
    do_op('0', x"00000000", x"00000000", x"00000001", '0');
    mark_bus_bin(cov, COV_BIN_READ_N);
    do_op('1', x"00002004", x"00000001", x"00000000", '0');
    do_op('0', x"00002004", x"00000000", x"00000000", '0');
    mark_bus_bin(cov, COV_BIN_ENABLE);
    do_op('1', x"00002000", x"00000002", x"00000000", '0');
    do_op('1', x"00002000", x"CAFE0001", x"00000000", '0');
    do_op('1', x"00002000", x"BEEF0002", x"00000000", '0');
    for k in 1 to 6 loop
      wait until rising_edge(clk);
    end loop;
    do_op('0', x"00002000", x"00000000", x"00000002", '0');
    do_op('0', x"00002000", x"00000000", x"CAFE0001", '0');
    do_op('0', x"00002000", x"00000000", x"BEEF0002", '0');
    mark_bus_bin(cov, COV_BIN_LOOPBACK);
    do_op('0', x"00002008", x"00000000", x"00000000", '1');
    mark_bus_bin(cov, COV_BIN_ERROR);
    assert all_bus_bins_covered(cov) report "OSVVM MPI BB coverage incomplete" severity failure;
    report "Peripheral osvvm BB MPI PASS" severity note;
    finish;
    wait;
  end process;
end architecture test;
