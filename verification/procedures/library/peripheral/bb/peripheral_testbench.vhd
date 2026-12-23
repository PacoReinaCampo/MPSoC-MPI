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
  use work.peripheral_bb_pkg.all;
  use work.peripheral_types_design_pkg.all;
  use work.peripheral_types_model_pkg.all;

-- Exercise the backbone target and check each transfer.

entity peripheral_types_tb is
end entity peripheral_types_tb;

-- Generate the clock and check transaction responses.

architecture test of peripheral_types_tb is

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
  u_dut : entity work.peripheral_types_design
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
      -- Diagnostic context and response values for the comparison.
      constant LBL  : in string;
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
      check_bb_word(LBL & "_or_bus", per_dout, x"0000");
      wait until rising_edge(mclk);
      wait until falling_edge(mclk);
      per_en   <= '0';
      per_we   <= "00";

    end procedure bb_write;

    -- Issue a backbone read and check the response.

    procedure bb_read (
      -- Diagnostic context and response values for the comparison.
      constant LBL     : in string;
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
      check_bb_word(LBL, per_dout, EXP_VAL);
      wait until rising_edge(mclk);
      wait until falling_edge(mclk);
      per_en   <= '0';

    end procedure bb_read;

  begin

    reset_bus;
    bb_read ("read_n",    std_logic_vector(unsigned(BB_BASE_WORD) + 0), x"0001");
    bb_write("enable",    std_logic_vector(unsigned(BB_BASE_WORD) + 2), x"0001", "11");
    bb_read ("status0",   std_logic_vector(unsigned(BB_BASE_WORD) + 3), x"0000");
    bb_write("byte_init", std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"1234", "11");
    bb_write("byte_lo",   std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"00EF", "01");
    bb_write("byte_hi",   std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"BE00", "10");
    bb_read ("byte_chk",  std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"BEEF");
    bb_write("tx_sz_lo",  std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"0002", "11");
    bb_write("tx_sz_hi",  std_logic_vector(unsigned(BB_BASE_WORD) + 5), x"0000", "11");
    bb_write("tx_f0_lo",  std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"0001", "11");
    bb_write("tx_f0_hi",  std_logic_vector(unsigned(BB_BASE_WORD) + 5), x"CAFE", "11");
    bb_write("tx_f1_lo",  std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"0002", "11");
    bb_write("tx_f1_hi",  std_logic_vector(unsigned(BB_BASE_WORD) + 5), x"BEEF", "11");

    for k in 1 to 6 loop

      wait until rising_edge(mclk);

    end loop;

    bb_read ("status1",   std_logic_vector(unsigned(BB_BASE_WORD) + 3), x"0001");
    bb_read ("rx_sz_lo",  std_logic_vector(unsigned(BB_BASE_WORD) + 6), x"0002");
    bb_read ("rx_sz_hi",  std_logic_vector(unsigned(BB_BASE_WORD) + 7), x"0000");
    bb_read ("rx_f0_lo",  std_logic_vector(unsigned(BB_BASE_WORD) + 6), x"0001");
    bb_read ("rx_f0_hi",  std_logic_vector(unsigned(BB_BASE_WORD) + 7), x"CAFE");
    bb_read ("rx_f1_lo",  std_logic_vector(unsigned(BB_BASE_WORD) + 6), x"0002");
    bb_read ("rx_f1_hi",  std_logic_vector(unsigned(BB_BASE_WORD) + 7), x"BEEF");
    bb_read ("unsel_or",  "00000000010000", x"0000");
    report "Peripheral procedures BB MPI PASS" severity note;
    finish;
    wait;

  end process p_stimulus;

end architecture test;
