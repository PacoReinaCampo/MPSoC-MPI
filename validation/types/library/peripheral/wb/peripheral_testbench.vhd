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
--              Types PERIPHERAL Testbench                                    --
--              WishBone B4 Bus Interface                                     --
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
use work.peripheral_wb_pkg.all;
use work.peripheral_types_design_pkg.all;
use work.peripheral_types_model_pkg.all;

entity peripheral_types_testbench is
end entity peripheral_types_testbench;

architecture test of peripheral_types_testbench is
  signal clk      : std_logic := '0';
  signal rst      : std_logic := '1';
  signal wb_adr_i : std_logic_vector(31 downto 0) := (others => '0');
  signal wb_we_i  : std_logic := '0';
  signal wb_cyc_i : std_logic := '0';
  signal wb_stb_i : std_logic := '0';
  signal wb_dat_i : std_logic_vector(31 downto 0) := (others => '0');
  signal wb_dat_o : std_logic_vector(31 downto 0);
  signal wb_ack_o : std_logic;
  signal wb_err_o : std_logic;
  signal irq      : std_logic;
begin
  clk <= not clk after 5 ns;

  dut : entity work.peripheral_types_design
    port map (
      clk => clk,
      rst => rst,
      wb_adr_i => wb_adr_i,
      wb_we_i  => wb_we_i,
      wb_cyc_i => wb_cyc_i,
      wb_stb_i => wb_stb_i,
      wb_dat_i => wb_dat_i,
      wb_dat_o => wb_dat_o,
      wb_ack_o => wb_ack_o,
      wb_err_o => wb_err_o,
      irq => irq
    );

  stimulus : process
    variable rdata : std_logic_vector(31 downto 0);
    variable err   : std_logic;
    variable tx    : bus_tx_t;

    procedure reset_bus is
    begin
      rst      <= '1';
      wb_adr_i <= (others => '0');
      wb_we_i  <= '0';
      wb_cyc_i <= '0';
      wb_stb_i <= '0';
      wb_dat_i <= (others => '0');
      wait until falling_edge(clk);
      wait until falling_edge(clk);
      rst      <= '0';
      wait until falling_edge(clk);
    end procedure;

    procedure run_tx(
      constant we    : in std_logic;
      constant addr  : in std_logic_vector(31 downto 0);
      constant wdata : in std_logic_vector(31 downto 0)
    ) is
    begin
      wait until falling_edge(clk);
      wb_adr_i <= addr;
      wb_dat_i <= wdata;
      wb_we_i  <= we;
      wb_cyc_i <= '1';
      wb_stb_i <= '1';
      wait for 1 ns;
      while wb_ack_o = '0' and wb_err_o = '0' loop
        wait until rising_edge(clk);
        wait for 1 ns;
      end loop;
      err   := wb_err_o;
      rdata := wb_dat_o;
      wait until rising_edge(clk);
      wait until falling_edge(clk);
      wb_cyc_i <= '0';
      wb_stb_i <= '0';
    end procedure;
  begin
    reset_bus;
    for i in BUS_TEST_VECTOR'range loop
      tx := BUS_TEST_VECTOR(i);
      run_tx(tx.we, tx.addr, tx.wdata);
      assert err = tx.exp_err report "Types MPI WB err mismatch" severity failure;
      if tx.we = '0' and tx.exp_err = '0' then
        assert rdata = tx.exp_data report "Types MPI WB rdata mismatch" severity failure;
      end if;
      for k in 1 to tx.post_delay loop
        wait until rising_edge(clk);
      end loop;
    end loop;
    report "Peripheral types WB MPI PASS" severity note;
    finish;
    wait;
  end process;
end architecture test;
