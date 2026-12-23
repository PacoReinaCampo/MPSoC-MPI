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
--              AMBA4 AXI4-Lite Bus Interface                                 --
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
  use work.peripheral_axi4_pkg.all;
  use work.peripheral_osvvm_design_pkg.all;
  use work.peripheral_osvvm_model_pkg.all;

-- Exercise the AXI4 target and check each transfer.

entity peripheral_osvvm_tb is
end entity peripheral_osvvm_tb;

-- Generate the clock and check transaction responses.

architecture test of peripheral_osvvm_tb is

  -- Clock and reset for synchronous transfers.
  signal clk            : std_logic                     := '0';
  signal rst            : std_logic                     := '1';
  signal axi4_awaddr_i  : std_logic_vector(31 downto 0) := (others => '0');
  signal axi4_awprot_i  : std_logic_vector(2 downto 0)  := (others => '0');
  signal axi4_awvalid_i : std_logic                     := '0';
  signal axi4_awready_o : std_logic;
  signal axi4_wdata_i   : std_logic_vector(31 downto 0) := (others => '0');
  signal axi4_wstrb_i   : std_logic_vector(3 downto 0)  := x"F";
  signal axi4_wvalid_i  : std_logic                     := '0';
  signal axi4_wready_o  : std_logic;
  signal axi4_bresp_o   : std_logic_vector(1 downto 0);
  signal axi4_bvalid_o  : std_logic;
  signal axi4_bready_i  : std_logic                     := '1';
  signal axi4_araddr_i  : std_logic_vector(31 downto 0) := (others => '0');
  signal axi4_arprot_i  : std_logic_vector(2 downto 0)  := (others => '0');
  signal axi4_arvalid_i : std_logic                     := '0';
  signal axi4_arready_o : std_logic;
  signal axi4_rdata_o   : std_logic_vector(31 downto 0);
  signal axi4_rresp_o   : std_logic_vector(1 downto 0);
  signal axi4_rvalid_o  : std_logic;
  signal axi4_rready_i  : std_logic                     := '1';
  signal irq            : std_logic;

begin

  clk <= not clk after 5 ns;

  -- Apply the shared AXI4 stimulus to the target.
  u_dut : entity work.peripheral_osvvm_design
    port map (
      clk            => clk,
      rst            => rst,
      axi4_awaddr_i  => axi4_awaddr_i,
      axi4_awprot_i  => axi4_awprot_i,
      axi4_awvalid_i => axi4_awvalid_i,
      axi4_awready_o => axi4_awready_o,
      axi4_wdata_i   => axi4_wdata_i,
      axi4_wstrb_i   => axi4_wstrb_i,
      axi4_wvalid_i  => axi4_wvalid_i,
      axi4_wready_o  => axi4_wready_o,
      axi4_bresp_o   => axi4_bresp_o,
      axi4_bvalid_o  => axi4_bvalid_o,
      axi4_bready_i  => axi4_bready_i,
      axi4_araddr_i  => axi4_araddr_i,
      axi4_arprot_i  => axi4_arprot_i,
      axi4_arvalid_i => axi4_arvalid_i,
      axi4_arready_o => axi4_arready_o,
      axi4_rdata_o   => axi4_rdata_o,
      axi4_rresp_o   => axi4_rresp_o,
      axi4_rvalid_o  => axi4_rvalid_o,
      axi4_rready_i  => axi4_rready_i,
      irq            => irq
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

      rst            <= '1';
      axi4_awvalid_i <= '0';
      axi4_wvalid_i  <= '0';
      axi4_arvalid_i <= '0';
      axi4_bready_i  <= '1';
      axi4_rready_i  <= '1';
      wait until falling_edge(clk);
      wait until falling_edge(clk);
      rst            <= '0';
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

      if WE = '1' then
        wait until falling_edge(clk);
        axi4_awaddr_i  <= ADDR;
        axi4_awvalid_i <= '1';
        axi4_wdata_i   <= WDATA;
        axi4_wvalid_i  <= '1';
        wait until rising_edge(clk);
        wait until falling_edge(clk);
        axi4_awvalid_i <= '0';
        axi4_wvalid_i  <= '0';

        while axi4_bvalid_o = '0' loop

          wait until rising_edge(clk);
          wait for 1 ns;

        end loop;

        if axi4_bresp_o /= AXI_RESPONSE_OKAY then
          err := '1';
        else
          err := '0';
        end if;
        rdata := (others => '0');
        wait until rising_edge(clk);
      else
        wait until falling_edge(clk);
        axi4_araddr_i  <= ADDR;
        axi4_arvalid_i <= '1';
        wait until rising_edge(clk);
        wait until falling_edge(clk);
        axi4_arvalid_i <= '0';

        while axi4_rvalid_o = '0' loop

          wait until rising_edge(clk);
          wait for 1 ns;

        end loop;

        if axi4_rresp_o /= AXI_RESPONSE_OKAY then
          err := '1';
        else
          err := '0';
        end if;
        rdata := axi4_rdata_o;
        wait until rising_edge(clk);
      end if;

      -- Check the error flag for this transfer.
      a_err_match : assert err = EXP_ERR report "OSVVM MPI AXI4 err mismatch" severity failure;

      if WE = '0' and EXP_ERR = '0' then
        -- Check the RDATA for this transfer.
        a_rdata_match : assert rdata = EXP_DATA report "OSVVM MPI AXI4 rdata mismatch" severity failure;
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
    a_bus_coverage : assert all_bus_bins_covered(cov) report "OSVVM MPI AXI4 coverage incomplete" severity failure;
    report "Peripheral osvvm AXI4 MPI PASS" severity note;
    finish;
    wait;

  end process p_stimulus;

end architecture test;
