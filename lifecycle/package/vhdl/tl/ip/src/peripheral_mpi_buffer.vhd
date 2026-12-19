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
--              Peripheral-MPI for MPSoC                                      --
--              Message Passing Interface for MPSoC                           --
--              MPI Buffer Core                                               --
--                                                                            --
--------------------------------------------------------------------------------

-- Copyright (c) 2018-2019 by the author(s)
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
--   Stefan Wallentowitz <stefan.wallentowitz@tum.de>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.vhdl_pkg.all;

entity peripheral_mpi_buffer is
  generic (
    NOC_FLIT_WIDTH : integer := 32;
    SIZE           : integer := 16;
    N              : integer := 1
    );
  port (
    clk : in std_logic;
    rst : in std_logic;

    noc_out_flit  : out std_logic_vector(N*NOC_FLIT_WIDTH-1 downto 0);
    noc_out_last  : out std_logic_vector(N-1 downto 0);
    noc_out_valid : out std_logic_vector(N-1 downto 0);
    noc_out_ready : in  std_logic_vector(N-1 downto 0);

    noc_in_flit  : in  std_logic_vector(N*NOC_FLIT_WIDTH-1 downto 0);
    noc_in_last  : in  std_logic_vector(N-1 downto 0);
    noc_in_valid : in  std_logic_vector(N-1 downto 0);
    noc_in_ready : out std_logic_vector(N-1 downto 0);

    -- Bus side (generic)
    bus_addr     : in  std_logic_vector(31 downto 0);
    bus_we       : in  std_logic;
    bus_en       : in  std_logic;
    bus_data_in  : in  std_logic_vector(31 downto 0);
    bus_data_out : out std_logic_vector(31 downto 0);
    bus_ack      : out std_logic;
    bus_err      : out std_logic;

    irq : out std_logic
    );
end peripheral_mpi_buffer;

architecture rtl of peripheral_mpi_buffer is

  ------------------------------------------------------------------------------
  -- Components
  ------------------------------------------------------------------------------

  component peripheral_mpi_buffer_endpoint
    generic (
      NOC_FLIT_WIDTH : integer := 32;
      SIZE           : integer := 16
      );
    port (
      clk : in std_logic;
      rst : in std_logic;

      noc_out_flit  : out std_logic_vector(NOC_FLIT_WIDTH-1 downto 0);
      noc_out_last  : out std_logic;
      noc_out_valid : out std_logic;
      noc_out_ready : in  std_logic;

      noc_in_flit  : in  std_logic_vector(NOC_FLIT_WIDTH-1 downto 0);
      noc_in_last  : in  std_logic;
      noc_in_valid : in  std_logic;
      noc_in_ready : out std_logic;

      -- Bus side (generic)
      bus_addr     : in  std_logic_vector(31 downto 0);
      bus_we       : in  std_logic;
      bus_en       : in  std_logic;
      bus_data_in  : in  std_logic_vector(31 downto 0);
      bus_data_out : out std_logic_vector(31 downto 0);
      bus_ack      : out std_logic;
      bus_err      : out std_logic;

      irq : out std_logic
      );
  end component;

  ------------------------------------------------------------------------------
  -- Variables
  ------------------------------------------------------------------------------

  signal bus_sel_mod  : std_logic_vector(N downto 0);
  signal bus_err_mod  : std_logic_vector(N downto 0);
  signal bus_ack_mod  : std_logic_vector(N downto 0);
  signal bus_data_mod : std_logic_matrix(N downto 0)(31 downto 0);
  signal bus_en_mod   : std_logic_vector(N-1 downto 0);
  signal irq_mod      : std_logic_vector(N-1 downto 0);

begin
  ------------------------------------------------------------------------------
  -- Module Body
  ------------------------------------------------------------------------------

  gen_bus_sel : for i in 0 to N generate
    bus_sel_mod(i) <= '1' when unsigned(bus_addr(19 downto 13)) = to_unsigned(i, 7) else '0';
  end generate;

  bus_mux_proc : process (bus_sel_mod, bus_data_mod)
  begin
    bus_data_out <= (others => 'X');
    for i in 0 to N loop
      if bus_sel_mod(i) = '1' then
        bus_data_out <= bus_data_mod(i);
      end if;
    end loop;
  end process;

  bus_ack <= reduce_or(bus_ack_mod);
  bus_err <= reduce_or(bus_err_mod);
  irq     <= reduce_or(irq_mod);

  bus_ack_mod(0)  <= bus_en and bus_sel_mod(0) and (not bus_we) and to_stdlogic(unsigned(bus_addr(12 downto 0)) = to_unsigned(0, 13));
  bus_err_mod(0)  <= bus_en and bus_sel_mod(0) and (bus_we or to_stdlogic(unsigned(bus_addr(12 downto 0)) /= to_unsigned(0, 13)));
  bus_data_mod(0) <= std_logic_vector(to_unsigned(N, 32));

  gen_endpoints : for i in 0 to N-1 generate
    bus_en_mod(i) <= bus_en and bus_sel_mod(i + 1);

    mpi_buffer_endpoint : peripheral_mpi_buffer_endpoint
      generic map (
        NOC_FLIT_WIDTH => NOC_FLIT_WIDTH,
        SIZE           => SIZE
        )
      port map (
        clk => clk,
        rst => rst,

        noc_out_flit  => noc_out_flit((i+1)*NOC_FLIT_WIDTH-1 downto i*NOC_FLIT_WIDTH),
        noc_out_last  => noc_out_last(i),
        noc_out_valid => noc_out_valid(i),
        noc_out_ready => noc_out_ready(i),

        noc_in_flit  => noc_in_flit((i+1)*NOC_FLIT_WIDTH-1 downto i*NOC_FLIT_WIDTH),
        noc_in_last  => noc_in_last(i),
        noc_in_valid => noc_in_valid(i),
        noc_in_ready => noc_in_ready(i),

        bus_addr     => bus_addr,
        bus_we       => bus_we,
        bus_en       => bus_en_mod(i),
        bus_data_in  => bus_data_in,
        bus_data_out => bus_data_mod(i + 1),
        bus_ack      => bus_ack_mod(i + 1),
        bus_err      => bus_err_mod(i + 1),

        irq => irq_mod(i)
        );
  end generate;
end rtl;
