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
--              Procedures PERIPHERAL Testbench                               --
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
  use std.env.all;
  use work.peripheral_apb4_pkg.all;
  use work.peripheral_types_design_pkg.all;
  use work.peripheral_types_model_pkg.all;

-- Exercise the APB4 target and check each transfer.

entity peripheral_types_tb is
end entity peripheral_types_tb;

-- Generate the clock and check transaction responses.

architecture test of peripheral_types_tb is

  -- Clock and reset for synchronous transfers.
  signal clk            : std_logic                     := '0';
  signal rst            : std_logic                     := '1';
  signal apb4_psel_i    : std_logic                     := '0';
  signal apb4_penable_i : std_logic                     := '0';
  signal apb4_paddr_i   : std_logic_vector(31 downto 0) := (others => '0');
  signal apb4_pwrite_i  : std_logic                     := '0';
  signal apb4_pwdata_i  : std_logic_vector(31 downto 0) := (others => '0');
  signal apb4_pstrb_i   : std_logic_vector(3 downto 0)  := x"F";
  signal apb4_pprot_i   : std_logic_vector(2 downto 0)  := PPROT_NORMAL;
  signal apb4_prdata_o  : std_logic_vector(31 downto 0);
  signal apb4_pready_o  : std_logic;
  signal apb4_pslverr_o : std_logic;
  signal irq            : std_logic;

begin

  clk <= not clk after 5 ns;

  -- Apply the shared APB4 stimulus to the target.
  u_dut : entity work.peripheral_types_design
    port map (
      clk            => clk,
      rst            => rst,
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
      irq            => irq
    );

  -- Drive bus transactions and check the returned data and status.
  p_stimulus : process

    -- Data and status for the current access.
    variable rdata : std_logic_vector(31 downto 0);
    variable err   : std_logic;

    -- Assert reset with the bus idle before releasing the target.

    procedure reset_bus is
    begin

      rst            <= '1';
      apb4_psel_i    <= '0';
      apb4_penable_i <= '0';
      apb4_paddr_i   <= (others => '0');
      apb4_pwrite_i  <= '0';
      apb4_pwdata_i  <= (others => '0');
      wait until falling_edge(clk);
      wait until falling_edge(clk);
      rst            <= '0';
      wait until falling_edge(clk);

    end procedure reset_bus;

    -- Execute a bus operation and collect its response.

    procedure do_op (
      -- Diagnostic context and response values for the comparison.
      constant LBL      : in string;
      constant WE       : in std_logic;
      constant ADDR     : in std_logic_vector(31 downto 0);
      constant WDATA    : in std_logic_vector(31 downto 0);
      constant EXP_DATA : in std_logic_vector(31 downto 0);
      constant EXP_ERR  : in std_logic
    ) is
    begin

      wait until falling_edge(clk);
      apb4_psel_i    <= '1';
      apb4_penable_i <= '0';
      apb4_paddr_i   <= ADDR;
      apb4_pwrite_i  <= WE;
      apb4_pwdata_i  <= WDATA;
      wait until rising_edge(clk);
      wait until falling_edge(clk);
      apb4_penable_i <= '1';
      wait for 1 ns;

      while apb4_pready_o = '0' loop

        wait until rising_edge(clk);
        wait for 1 ns;

      end loop;

      err            := apb4_pslverr_o;
      rdata          := apb4_prdata_o;
      wait until rising_edge(clk);
      wait until falling_edge(clk);
      apb4_psel_i    <= '0';
      apb4_penable_i <= '0';
      check_mpi_resp(LBL, WE, err, EXP_ERR, rdata, EXP_DATA);

    end procedure do_op;

  begin

    reset_bus;
    do_op("read_n",   '0', x"00000000", x"00000000", x"00000001", '0');
    do_op("enable",   '1', x"00002004", x"00000001", x"00000000", '0');
    do_op("status",   '0', x"00002004", x"00000000", x"00000000", '0');
    do_op("tx_size",  '1', x"00002000", x"00000002", x"00000000", '0');
    do_op("tx_f0",    '1', x"00002000", x"CAFE0001", x"00000000", '0');
    do_op("tx_f1",    '1', x"00002000", x"BEEF0002", x"00000000", '0');

    for k in 1 to 6 loop

      wait until rising_edge(clk);

    end loop;

    do_op("rx_size",  '0', x"00002000", x"00000000", x"00000002", '0');
    do_op("rx_f0",    '0', x"00002000", x"00000000", x"CAFE0001", '0');
    do_op("rx_f1",    '0', x"00002000", x"00000000", x"BEEF0002", '0');
    do_op("err_reg",  '0', x"00002008", x"00000000", x"00000000", '1');
    report "Peripheral procedures APB4 MPI PASS" severity note;
    finish;
    wait;

  end process p_stimulus;

end architecture test;
