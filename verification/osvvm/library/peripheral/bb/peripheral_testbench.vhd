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

-- Exercise the backbone target and check each transfer.

entity peripheral_osvvm_tb is
end entity peripheral_osvvm_tb;

-- Generate the clock and check transaction responses.

architecture test of peripheral_osvvm_tb is

  -- Backbone clock, reset and register interface.
  signal mclk     : std_logic                                    := '0';
  signal puc_rst  : std_logic                                    := '1';
  signal per_addr : std_logic_vector(BB_ADDR_WIDTH - 1 downto 0) := (others => '0');
  signal per_din  : std_logic_vector(BB_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal per_en   : std_logic                                    := '0';
  signal per_we   : std_logic_vector(BB_WE_WIDTH - 1 downto 0)   := "00";
  signal per_dout : std_logic_vector(BB_DATA_WIDTH - 1 downto 0);
  signal irq      : std_logic;

begin

  mclk <= not mclk after 5 ns;

  -- Apply the shared backbone stimulus to the target.
  u_dut : entity work.peripheral_osvvm_design
    generic map (BASE_ADDR => BB_BASE_ADDR)
    port map (
      mclk     => mclk,
      puc_rst  => puc_rst,
      per_addr => per_addr,
      per_din  => per_din,
      per_en   => per_en,
      per_we   => per_we,
      per_dout => per_dout,
      irq      => irq
    );

  -- Drive bus transactions and check the returned data and status.
  p_stimulus : process

    -- Coverage bins initialized before the first transaction.
    variable cov : bus_cov_bins_t := init_bus_cov;

    -- Assert reset with the bus idle before releasing the target.

    procedure reset_bus is
    begin

      puc_rst  <= '1';
      per_addr <= (others => '0');
      per_din  <= (others => '0');
      per_en   <= '0';
      per_we   <= "00";
      wait until falling_edge(mclk);
      wait until falling_edge(mclk);
      puc_rst  <= '0';
      wait until falling_edge(mclk);

    end procedure reset_bus;

    -- Issue a backbone write and check the response.

    procedure bb_write (
      -- Bus transaction parameters.
      constant ADDR : in std_logic_vector(BB_ADDR_WIDTH - 1 downto 0);
      constant VAL  : in std_logic_vector(BB_DATA_WIDTH - 1 downto 0);
      constant WE   : in std_logic_vector(BB_WE_WIDTH - 1 downto 0)
    ) is
    begin

      wait until falling_edge(mclk);
      per_addr <= ADDR;
      per_din  <= VAL;
      per_en   <= '1';
      per_we   <= WE;
      wait for 1 ns;
      -- Require zero on the readback bus during a write.
      a_write_readback_zero : assert per_dout = x"0000"
        report "OSVVM MPI BB per_dout non-zero during write" severity failure;
      wait until rising_edge(mclk);
      wait until falling_edge(mclk);
      per_en <= '0';
      per_we <= "00";

    end procedure bb_write;

    -- Issue a backbone read and check the response.

    procedure bb_read (
      -- Bus transaction parameters.
      constant ADDR    : in std_logic_vector(BB_ADDR_WIDTH - 1 downto 0);
      constant EXP_VAL : in std_logic_vector(BB_DATA_WIDTH - 1 downto 0)
    ) is
    begin

      wait until falling_edge(mclk);
      per_addr <= ADDR;
      per_din  <= (others => '0');
      per_en   <= '1';
      per_we   <= "00";
      wait for 1 ns;
      -- Check the peripheral readback against the expected word.
      a_readback_data : assert per_dout = EXP_VAL
        report "OSVVM MPI BB per_dout mismatch: got " & to_hstring(per_dout) &
               " expected " & to_hstring(EXP_VAL)
        severity failure;
      wait until rising_edge(mclk);
      wait until falling_edge(mclk);
      per_en <= '0';

    end procedure bb_read;

  begin

    reset_bus;
    -- 1. Read module count N=1
    bb_read (std_logic_vector(unsigned(BB_BASE_WORD) + 0), x"0001");
    mark_bus_bin(cov, COV_BIN_READ_N);
    -- 2. Enable endpoint 0 & check status
    bb_write(std_logic_vector(unsigned(BB_BASE_WORD) + 2), x"0001", "11");
    bb_read (std_logic_vector(unsigned(BB_BASE_WORD) + 3), x"0000");
    -- 3. Byte-lane writes (per_we(0), per_we(1))
    bb_write(std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"1234", "11");
    bb_write(std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"00EF", "01");
    bb_write(std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"BE00", "10");
    bb_read (std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"BEEF");
    mark_bus_bin(cov, COV_BIN_BYTE_WE);
    -- 4. Send 2-flit 32-bit packet through NoC loopback
    bb_write(std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"0002", "11");
    bb_write(std_logic_vector(unsigned(BB_BASE_WORD) + 5), x"0000", "11");
    bb_write(std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"0001", "11");
    bb_write(std_logic_vector(unsigned(BB_BASE_WORD) + 5), x"CAFE", "11");
    bb_write(std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"0002", "11");
    bb_write(std_logic_vector(unsigned(BB_BASE_WORD) + 5), x"BEEF", "11");

    for k in 1 to 6 loop

      wait until rising_edge(mclk);

    end loop;

    -- 5. Read status and 2-flit packet from ingress FIFO
    bb_read (std_logic_vector(unsigned(BB_BASE_WORD) + 3), x"0001");
    bb_read (std_logic_vector(unsigned(BB_BASE_WORD) + 6), x"0002");
    bb_read (std_logic_vector(unsigned(BB_BASE_WORD) + 7), x"0000");
    bb_read (std_logic_vector(unsigned(BB_BASE_WORD) + 6), x"0001");
    bb_read (std_logic_vector(unsigned(BB_BASE_WORD) + 7), x"CAFE");
    bb_read (std_logic_vector(unsigned(BB_BASE_WORD) + 6), x"0002");
    bb_read (std_logic_vector(unsigned(BB_BASE_WORD) + 7), x"BEEF");
    mark_bus_bin(cov, COV_BIN_LOOPBACK);
    -- 6. Unselected address must drive 0x0000 (BackBone Bus OR-bus)
    bb_read ("00000000010000", x"0000");
    mark_bus_bin(cov, COV_BIN_OR_BUS);
    -- Require every bus scenario to be exercised.
    a_bus_coverage : assert all_bus_bins_covered(cov) report "OSVVM MPI BB coverage incomplete" severity failure;
    report "Peripheral osvvm BB MPI PASS" severity note;
    finish;
    wait;

  end process p_stimulus;

end architecture test;
