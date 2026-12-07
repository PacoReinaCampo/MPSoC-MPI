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
--              TileLink Bus Interface                                        --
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
use work.peripheral_tl_pkg.all;
use work.peripheral_osvvm_design_pkg.all;
use work.peripheral_osvvm_model_pkg.all;

entity peripheral_osvvm_testbench is
end entity peripheral_osvvm_testbench;

architecture test of peripheral_osvvm_testbench is
  signal clk            : std_logic := '0';
  signal rst            : std_logic := '1';
  signal tl_a_opcode_i  : std_logic_vector(2 downto 0) := TL_A_GET;
  signal tl_a_param_i   : std_logic_vector(2 downto 0) := (others => '0');
  signal tl_a_size_i    : std_logic_vector(1 downto 0) := "10";
  signal tl_a_source_i  : std_logic_vector(7 downto 0) := x"5A";
  signal tl_a_address_i : std_logic_vector(31 downto 0) := (others => '0');
  signal tl_a_mask_i    : std_logic_vector(3 downto 0) := x"F";
  signal tl_a_data_i    : std_logic_vector(31 downto 0) := (others => '0');
  signal tl_a_corrupt_i : std_logic := '0';
  signal tl_a_valid_i   : std_logic := '0';
  signal tl_a_ready_o   : std_logic;
  signal tl_d_opcode_o  : std_logic_vector(2 downto 0);
  signal tl_d_param_o   : std_logic_vector(1 downto 0);
  signal tl_d_size_o    : std_logic_vector(1 downto 0);
  signal tl_d_source_o  : std_logic_vector(7 downto 0);
  signal tl_d_sink_o    : std_logic_vector(0 downto 0);
  signal tl_d_denied_o  : std_logic;
  signal tl_d_data_o    : std_logic_vector(31 downto 0);
  signal tl_d_corrupt_o : std_logic;
  signal tl_d_valid_o   : std_logic;
  signal tl_d_ready_i   : std_logic := '1';
  signal irq            : std_logic;
begin
  clk <= not clk after 5 ns;

  dut : entity work.peripheral_osvvm_design
    port map (
      clk => clk,
      rst => rst,
      tl_a_opcode_i  => tl_a_opcode_i,
      tl_a_param_i   => tl_a_param_i,
      tl_a_size_i    => tl_a_size_i,
      tl_a_source_i  => tl_a_source_i,
      tl_a_address_i => tl_a_address_i,
      tl_a_mask_i    => tl_a_mask_i,
      tl_a_data_i    => tl_a_data_i,
      tl_a_corrupt_i => tl_a_corrupt_i,
      tl_a_valid_i   => tl_a_valid_i,
      tl_a_ready_o   => tl_a_ready_o,
      tl_d_opcode_o  => tl_d_opcode_o,
      tl_d_param_o   => tl_d_param_o,
      tl_d_size_o    => tl_d_size_o,
      tl_d_source_o  => tl_d_source_o,
      tl_d_sink_o    => tl_d_sink_o,
      tl_d_denied_o  => tl_d_denied_o,
      tl_d_data_o    => tl_d_data_o,
      tl_d_corrupt_o => tl_d_corrupt_o,
      tl_d_valid_o   => tl_d_valid_o,
      tl_d_ready_i   => tl_d_ready_i,
      irq => irq
    );

  stimulus : process
    variable cov   : bus_cov_bins_t := init_bus_cov;
    variable rdata : std_logic_vector(31 downto 0);
    variable err   : std_logic;

    procedure reset_bus is
    begin
      rst          <= '1';
      tl_a_valid_i <= '0';
      tl_d_ready_i <= '1';
      wait until falling_edge(clk);
      wait until falling_edge(clk);
      rst          <= '0';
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
      if we = '1' then
        tl_a_opcode_i <= TL_A_PUT_FULL_DATA;
      else
        tl_a_opcode_i <= TL_A_GET;
      end if;
      tl_a_address_i <= addr;
      tl_a_data_i    <= wdata;
      tl_a_valid_i   <= '1';
      wait until rising_edge(clk);
      wait until falling_edge(clk);
      tl_a_valid_i   <= '0';
      while tl_d_valid_o = '0' loop
        wait until rising_edge(clk);
        wait for 1 ns;
      end loop;
      err   := tl_d_denied_o;
      rdata := tl_d_data_o;
      wait until rising_edge(clk);
      assert err = exp_err report "OSVVM MPI TL err mismatch" severity failure;
      if we = '0' and exp_err = '0' then
        assert rdata = exp_data report "OSVVM MPI TL rdata mismatch" severity failure;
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
    assert all_bus_bins_covered(cov) report "OSVVM MPI TL coverage incomplete" severity failure;
    report "Peripheral osvvm TL MPI PASS" severity note;
    finish;
    wait;
  end process;
end architecture test;
