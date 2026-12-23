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
  use work.peripheral_ahb4_pkg.all;
  use work.peripheral_types_design_pkg.all;
  use work.peripheral_types_model_pkg.all;

-- Exercise the AHB4 target and check each transfer.

entity peripheral_types_tb is
end entity peripheral_types_tb;

-- Generate the clock and check transaction responses.

architecture test of peripheral_types_tb is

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
  u_dut : entity work.peripheral_types_design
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

    -- Data and status for the current access.
    variable rdata : std_logic_vector(31 downto 0);
    variable err   : std_logic;
    variable tx    : bus_tx_t;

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

    procedure run_tx (
      -- Bus transaction parameters.
      constant WE    : in std_logic;
      constant ADDR  : in std_logic_vector(31 downto 0);
      constant WDATA : in std_logic_vector(31 downto 0)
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

    end procedure run_tx;

  begin

    reset_bus;

    for i in BUS_TEST_VECTOR'range loop

      tx := BUS_TEST_VECTOR(i);
      run_tx(tx.we, tx.addr, tx.wdata);
      -- Check the error flag for this transfer.
      a_err_match : assert err = tx.exp_err report "Types MPI AHB4 err mismatch" severity failure;

      if tx.we = '0' and tx.exp_err = '0' then
        -- Check the RDATA for this transfer.
        a_rdata_match : assert rdata = tx.exp_data report "Types MPI AHB4 rdata mismatch" severity failure;
      end if;

      for k in 1 to tx.post_delay loop

        wait until rising_edge(clk);

      end loop;

    end loop;

    report "Peripheral types AHB4 MPI PASS" severity note;
    finish;
    wait;

  end process p_stimulus;

end architecture test;
