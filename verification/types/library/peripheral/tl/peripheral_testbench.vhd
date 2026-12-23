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
  use work.peripheral_tl_pkg.all;
  use work.peripheral_types_design_pkg.all;
  use work.peripheral_types_model_pkg.all;

-- Exercise the TileLink target and check each transfer.

entity peripheral_types_tb is
end entity peripheral_types_tb;

-- Generate the clock and check transaction responses.

architecture test of peripheral_types_tb is

  -- Clock and reset for synchronous transfers.
  signal clk            : std_logic                     := '0';
  signal rst            : std_logic                     := '1';
  signal tl_a_opcode_i  : std_logic_vector(2 downto 0)  := OPCODE_TL_A_GET;
  signal tl_a_param_i   : std_logic_vector(2 downto 0)  := (others => '0');
  signal tl_a_size_i    : std_logic_vector(1 downto 0)  := "10";
  signal tl_a_source_i  : std_logic_vector(7 downto 0)  := x"5A";
  signal tl_a_address_i : std_logic_vector(31 downto 0) := (others => '0');
  signal tl_a_mask_i    : std_logic_vector(3 downto 0)  := x"F";
  signal tl_a_data_i    : std_logic_vector(31 downto 0) := (others => '0');
  signal tl_a_corrupt_i : std_logic                     := '0';
  signal tl_a_valid_i   : std_logic                     := '0';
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
  signal tl_d_ready_i   : std_logic                     := '1';
  signal irq            : std_logic;

begin

  clk <= not clk after 5 ns;

  -- Apply the shared TileLink stimulus to the target.
  u_dut : entity work.peripheral_types_design
    port map (
      clk            => clk,
      rst            => rst,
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
      irq            => irq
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

      rst          <= '1';
      tl_a_valid_i <= '0';
      tl_d_ready_i <= '1';
      wait until falling_edge(clk);
      wait until falling_edge(clk);
      rst          <= '0';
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

      if WE = '1' then
        tl_a_opcode_i <= OPCODE_TL_A_PUT_FULL_DATA;
      else
        tl_a_opcode_i <= OPCODE_TL_A_GET;
      end if;

      tl_a_address_i <= ADDR;
      tl_a_data_i    <= WDATA;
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

    end procedure run_tx;

  begin

    reset_bus;

    for i in BUS_TEST_VECTOR'range loop

      tx := BUS_TEST_VECTOR(i);
      run_tx(tx.we, tx.addr, tx.wdata);
      -- Check the error flag for this transfer.
      a_err_match : assert err = tx.exp_err report "Types MPI TL err mismatch" severity failure;

      if tx.we = '0' and tx.exp_err = '0' then
        -- Check the RDATA for this transfer.
        a_rdata_match : assert rdata = tx.exp_data report "Types MPI TL rdata mismatch" severity failure;
      end if;

      for k in 1 to tx.post_delay loop

        wait until rising_edge(clk);

      end loop;

    end loop;

    report "Peripheral types TL MPI PASS" severity note;
    finish;
    wait;

  end process p_stimulus;

end architecture test;
