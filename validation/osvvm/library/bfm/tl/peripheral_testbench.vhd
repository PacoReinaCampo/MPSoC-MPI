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
--              MPSoC-NoC Verification Template                               --
--              Osvvm BFM Testbench                                           --
--              TileLink TL-UL Bus Interface                                  --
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

-- Exercise the TileLink target and check each transfer.

entity peripheral_osvvm_tb is
end entity peripheral_osvvm_tb;

-- Generate the clock and check transaction responses.

architecture test of peripheral_osvvm_tb is

  -- Clock and reset for synchronous transfers.
  signal clk         : std_logic                                      := '0';
  signal rst_n       : std_logic                                      := '0';
  signal a_valid     : std_logic                                      := '0';
  signal a_ready_dut : std_logic;
  signal a_ready_ref : std_logic;
  signal a_opcode    : std_logic_vector(2 downto 0)                   := OPCODE_TL_A_GET;
  signal a_param     : std_logic_vector(2 downto 0)                   := "000";
  signal a_size      : std_logic_vector(TL_SIZE_WIDTH - 1 downto 0)   := "10";
  signal a_source    : std_logic_vector(TL_SOURCE_WIDTH - 1 downto 0) := (others => '0');
  signal a_address   : std_logic_vector(TL_ADDR_WIDTH - 1 downto 0)   := (others => '0');
  signal a_mask      : std_logic_vector(TL_MASK_WIDTH - 1 downto 0)   := (others => '0');
  signal a_data      : std_logic_vector(TL_DATA_WIDTH - 1 downto 0)   := (others => '0');
  signal a_corrupt   : std_logic                                      := '0';

  -- TileLink response channels from the target and reference.
  signal d_valid_dut   : std_logic;
  signal d_valid_ref   : std_logic;
  signal d_ready       : std_logic := '0';
  signal d_opcode_dut  : std_logic_vector(2 downto 0);
  signal d_opcode_ref  : std_logic_vector(2 downto 0);
  signal d_param_dut   : std_logic_vector(1 downto 0);
  signal d_param_ref   : std_logic_vector(1 downto 0);
  signal d_size_dut    : std_logic_vector(TL_SIZE_WIDTH - 1 downto 0);
  signal d_size_ref    : std_logic_vector(TL_SIZE_WIDTH - 1 downto 0);
  signal d_source_dut  : std_logic_vector(TL_SOURCE_WIDTH - 1 downto 0);
  signal d_source_ref  : std_logic_vector(TL_SOURCE_WIDTH - 1 downto 0);
  signal d_sink_dut    : std_logic;
  signal d_sink_ref    : std_logic;
  signal d_denied_dut  : std_logic;
  signal d_denied_ref  : std_logic;
  signal d_data_dut    : std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
  signal d_data_ref    : std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
  signal d_corrupt_dut : std_logic;
  signal d_corrupt_ref : std_logic;

begin

  clk <= not clk after 5 ns;

  -- Apply the shared TileLink stimulus to the target.
  u_dut : entity work.peripheral_osvvm_design
    port map (
      clk       => clk,
      rst_n     => rst_n,
      a_valid   => a_valid,
      a_ready   => a_ready_dut,
      a_opcode  => a_opcode,
      a_param   => a_param,
      a_size    => a_size,
      a_source  => a_source,
      a_address => a_address,
      a_mask    => a_mask,
      a_data    => a_data,
      a_corrupt => a_corrupt,
      d_valid   => d_valid_dut,
      d_ready   => d_ready,
      d_opcode  => d_opcode_dut,
      d_param   => d_param_dut,
      d_size    => d_size_dut,
      d_source  => d_source_dut,
      d_sink    => d_sink_dut,
      d_denied  => d_denied_dut,
      d_data    => d_data_dut,
      d_corrupt => d_corrupt_dut
    );

  -- Drive the reference with the same requests as the target.
  u_model : entity work.peripheral_osvvm_model
    port map (
      clk       => clk,
      rst_n     => rst_n,
      a_valid   => a_valid,
      a_ready   => a_ready_ref,
      a_opcode  => a_opcode,
      a_param   => a_param,
      a_size    => a_size,
      a_source  => a_source,
      a_address => a_address,
      a_mask    => a_mask,
      a_data    => a_data,
      a_corrupt => a_corrupt,
      d_valid   => d_valid_ref,
      d_ready   => d_ready,
      d_opcode  => d_opcode_ref,
      d_param   => d_param_ref,
      d_size    => d_size_ref,
      d_source  => d_source_ref,
      d_sink    => d_sink_ref,
      d_denied  => d_denied_ref,
      d_data    => d_data_ref,
      d_corrupt => d_corrupt_ref
    );

  -- Drive bus transactions and check the returned data and status.
  p_stimulus : process

    -- Coverage bins initialized before the first transaction.
    variable cov : bus_cov_bins_t := init_bus_cov;
    -- Assert reset with the bus idle before releasing the target.

    procedure reset_bus is
    begin

      rst_n     <= '0';
      a_valid   <= '0';
      d_ready   <= '0';
      a_corrupt <= '0';
      wait until falling_edge(clk);
      wait until falling_edge(clk);
      rst_n     <= '1';
      wait until falling_edge(clk);

    end procedure reset_bus;

    -- Send a TileLink request and check its D-channel response.

    procedure tl_req (
      -- Bus transaction parameters.
      constant OPCODE     : in std_logic_vector(2 downto 0);
      constant SRC        : in std_logic_vector(TL_SOURCE_WIDTH - 1 downto 0);
      constant ADDR       : in std_logic_vector(TL_ADDR_WIDTH - 1 downto 0);
      constant MASK       : in std_logic_vector(TL_MASK_WIDTH - 1 downto 0);
      constant DATA       : in std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
      constant EXP_DATA   : in std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
      constant EXP_DENIED : in std_logic;
      constant D_STALL    : in natural
    ) is

      -- Expected response for the current transfer.
      variable exp_op : std_logic_vector(2 downto 0);

    begin

      if OPCODE = OPCODE_TL_A_GET then
        exp_op := OPCODE_TL_D_ACCESS_ACK_DATA;
      else
        exp_op := OPCODE_TL_D_ACCESS_ACK;
      end if;

      wait until falling_edge(clk);
      a_valid   <= '1';
      a_opcode  <= OPCODE;
      a_param   <= "000";
      a_size    <= "10";
      a_source  <= SRC;
      a_address <= ADDR;
      a_mask    <= MASK;
      a_data    <= DATA;
      a_corrupt <= '0';
      d_ready   <= '0';
      wait until rising_edge(clk);

      while a_ready_dut /= '1' loop

        wait until rising_edge(clk);

      end loop;

      -- Compare request acceptance on the target and reference.
      a_a_ready_match : assert a_ready_dut = a_ready_ref report "TL a_ready mismatch" severity failure;

      wait until falling_edge(clk);
      a_valid <= '0';

      if D_STALL > 0 then

        for s in 1 to D_STALL loop

          wait until rising_edge(clk);
          -- Keep the D response valid throughout backpressure.
          a_d_valid_held : assert d_valid_dut = '1' and d_valid_ref = '1'
            report "TL d_valid dropped during stall" severity failure;

        end loop;

        wait until falling_edge(clk);
      end if;

      d_ready <= '1';

      wait until rising_edge(clk);

      while d_valid_dut /= '1' loop

        wait until rising_edge(clk);

      end loop;

      -- Check the D_VALID for this transfer.
      a_d_valid_match : assert d_valid_dut = d_valid_ref report "TL d_valid mismatch" severity failure;
      -- Check the D_OPCODE for this transfer.
      a_d_opcode_match : assert d_opcode_dut = exp_op and d_opcode_ref = exp_op and
             d_source_dut = SRC    and d_source_ref = SRC    and
             d_denied_dut = EXP_DENIED and d_denied_ref = EXP_DENIED
        report "TL Channel D meta mismatch" severity failure;

      if OPCODE = OPCODE_TL_A_GET and EXP_DENIED = '0' then
        -- Check the D_DATA for this transfer.
        a_d_data_match : assert d_data_dut = EXP_DATA and d_data_ref = EXP_DATA
          report "TL Channel D data mismatch" severity failure;
      end if;

      wait until falling_edge(clk);
      d_ready <= '0';

    end procedure tl_req;

  begin

    reset_bus;
    tl_req(OPCODE_TL_A_PUT_FULL_DATA,    x"1", x"00000004", "1111", x"12345678", x"00000000", '0', 0);
    mark_bus_bin(cov, COV_BIN_FULL_WRITE);
    tl_req(OPCODE_TL_A_PUT_PARTIAL_DATA, x"2", x"00000004", "1010", x"AA00BB00", x"00000000", '0', 0);
    mark_bus_bin(cov, COV_BIN_PART_WRITE);
    tl_req(OPCODE_TL_A_GET,              x"3", x"00000004", "1111", x"00000000", x"AA34BB78", '0', 2);
    mark_bus_bin(cov, COV_BIN_READBACK);
    tl_req(OPCODE_TL_A_GET,              x"4", x"00000400", "1111", x"00000000", x"00000000", '1', 0);
    mark_bus_bin(cov, COV_BIN_CORNER);
    -- Require every bus scenario to be exercised.
    a_bus_coverage : assert all_bus_bins_covered(cov)
      report "OSVVM TL coverage incomplete" severity failure;
    report "Peripheral osvvm TL template PASS" severity note;
    finish;
    wait;

  end process p_stimulus;

end architecture test;
