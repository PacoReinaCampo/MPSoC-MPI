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
--              AMBA4 AHB-Lite Bus Interface                                  --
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
  use work.peripheral_ahb4_pkg.all;
  use work.peripheral_osvvm_design_pkg.all;
  use work.peripheral_osvvm_model_pkg.all;

-- Exercise the AHB4 target and check each transfer.

entity peripheral_osvvm_tb is
end entity peripheral_osvvm_tb;

-- Generate the clock and check transaction responses.

architecture test of peripheral_osvvm_tb is

  -- Clock and reset for synchronous transfers.
  signal clk              : std_logic                     := '0';
  signal rst              : std_logic                     := '1';
  signal ahb4_hsel_i      : std_logic                     := '0';
  signal ahb4_haddr_i     : std_logic_vector(31 downto 0) := (others => '0');
  signal ahb4_hwdata_i    : std_logic_vector(31 downto 0) := (others => '0');
  signal ahb4_hwrite_i    : std_logic                     := '0';
  signal ahb4_hsize_i     : std_logic_vector(2 downto 0)  := HSIZE_WORD;
  signal ahb4_hburst_i    : std_logic_vector(2 downto 0)  := HBURST_SINGLE;
  signal ahb4_hprot_i     : std_logic_vector(3 downto 0)  := HPROT_DATA;
  signal ahb4_htrans_i    : std_logic_vector(1 downto 0)  := HTRANS_IDLE;
  signal ahb4_hmastlock_i : std_logic                     := '0';
  signal ahb4_hrdata_o    : std_logic_vector(31 downto 0);
  signal ahb4_hready_o    : std_logic;
  signal ahb4_hresp_o     : std_logic;
  signal irq              : std_logic;

begin

  clk <= not clk after 5 ns;

  -- Apply the shared AHB4 stimulus to the target.
  u_dut : entity work.peripheral_osvvm_design
    port map (
      clk              => clk,
      rst              => rst,
      ahb4_hsel_i      => ahb4_hsel_i,
      ahb4_haddr_i     => ahb4_haddr_i,
      ahb4_hwdata_i    => ahb4_hwdata_i,
      ahb4_hwrite_i    => ahb4_hwrite_i,
      ahb4_hsize_i     => ahb4_hsize_i,
      ahb4_hburst_i    => ahb4_hburst_i,
      ahb4_hprot_i     => ahb4_hprot_i,
      ahb4_htrans_i    => ahb4_htrans_i,
      ahb4_hmastlock_i => ahb4_hmastlock_i,
      ahb4_hrdata_o    => ahb4_hrdata_o,
      ahb4_hready_o    => ahb4_hready_o,
      ahb4_hresp_o     => ahb4_hresp_o,
      irq              => irq
    );

  -- Drive bus transactions and check the returned data and status.
  p_stimulus : process

    -- Coverage bins initialized before the first transaction.
    variable cov   : bus_cov_bins_t := init_bus_cov;
    variable rdata : std_logic_vector(31 downto 0);
    variable err   : std_logic;

    -- Assert reset with the bus idle before releasing the target.

    procedure reset_bus is
    begin

      rst           <= '1';
      ahb4_hsel_i   <= '0';
      ahb4_haddr_i  <= (others => '0');
      ahb4_hwdata_i <= (others => '0');
      ahb4_hwrite_i <= '0';
      ahb4_htrans_i <= HTRANS_IDLE;
      wait until falling_edge(clk);
      wait until falling_edge(clk);
      rst           <= '0';
      wait until falling_edge(clk);

    end procedure reset_bus;

    -- Execute a bus operation and collect its response.

    procedure do_op (
      -- Bus transaction parameters.
      constant WE       : in std_logic;
      constant ADDR     : in std_logic_vector(31 downto 0);
      constant WDATA    : in std_logic_vector(31 downto 0);
      constant EXP_DATA : in std_logic_vector(31 downto 0);
      constant EXP_ERR  : in std_logic
    ) is
    begin

      wait until falling_edge(clk);
      ahb4_hsel_i   <= '1';
      ahb4_haddr_i  <= ADDR;
      ahb4_hwrite_i <= WE;
      ahb4_htrans_i <= HTRANS_NONSEQ;
      wait until rising_edge(clk);
      wait until falling_edge(clk);
      ahb4_hsel_i   <= '0';
      ahb4_htrans_i <= HTRANS_IDLE;
      ahb4_hwdata_i <= WDATA;
      wait for 1 ns;

      if ahb4_hresp_o = '1' then
        err   := '1';
        rdata := (others => '0');
        wait until rising_edge(clk);
        wait until rising_edge(clk);
      else

        while ahb4_hready_o = '0' loop

          wait until rising_edge(clk);
          wait for 1 ns;

        end loop;

        err   := ahb4_hresp_o;
        rdata := ahb4_hrdata_o;
        wait until rising_edge(clk);
      end if;

      -- Check the error flag for this transfer.
      a_err_match : assert err = EXP_ERR report "OSVVM MPI AHB4 err mismatch" severity failure;

      if WE = '0' and EXP_ERR = '0' then
        -- Check the RDATA for this transfer.
        a_rdata_match : assert rdata = EXP_DATA report "OSVVM MPI AHB4 rdata mismatch" severity failure;
      end if;

    end procedure do_op;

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
    -- Require every bus scenario to be exercised.
    a_bus_coverage : assert all_bus_bins_covered(cov) report "OSVVM MPI AHB4 coverage incomplete" severity failure;
    report "Peripheral osvvm AHB4 MPI PASS" severity note;
    finish;
    wait;

  end process p_stimulus;

end architecture test;
