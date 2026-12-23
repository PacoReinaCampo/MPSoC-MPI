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

-- Decode the endpoint windows and combine their responses and interrupts.

entity peripheral_mpi_buffer is
  generic (
    -- Configure the network payload and endpoint buffering.
    NOC_FLIT_WIDTH : integer := 32;
    SIZE           : integer := 16;
    N              : integer := 1
  );
  port (
    -- Clock and reset for synchronous transfers.
    clk : in    std_logic;
    rst : in    std_logic;

    -- Transmit flits when valid and ready coincide, with last marking the end of a packet.
    noc_out_flit  : out   std_logic_vector(N * NOC_FLIT_WIDTH - 1 downto 0);
    noc_out_last  : out   std_logic_vector(N - 1 downto 0);
    noc_out_valid : out   std_logic_vector(N - 1 downto 0);
    noc_out_ready : in    std_logic_vector(N - 1 downto 0);

    -- Receive flits and their last flags subject to backpressure.
    noc_in_flit  : in    std_logic_vector(N * NOC_FLIT_WIDTH - 1 downto 0);
    noc_in_last  : in    std_logic_vector(N - 1 downto 0);
    noc_in_valid : in    std_logic_vector(N - 1 downto 0);
    noc_in_ready : out   std_logic_vector(N - 1 downto 0);

    -- Bus side (generic)
    bus_addr     : in    std_logic_vector(31 downto 0);
    bus_we       : in    std_logic;
    bus_en       : in    std_logic;
    bus_data_in  : in    std_logic_vector(31 downto 0);
    bus_data_out : out   std_logic_vector(31 downto 0);
    bus_ack      : out   std_logic;
    bus_err      : out   std_logic;

    -- Interrupt indication from the MPI endpoint logic.
    irq : out   std_logic
  );
end entity peripheral_mpi_buffer;

-- Reserve slot zero for the endpoint count and use the following slots for endpoint data.

architecture rtl of peripheral_mpi_buffer is

  ------------------------------------------------------------------------------
  -- Components
  ------------------------------------------------------------------------------

  component peripheral_mpi_buffer_endpoint
    generic (
      -- Configure the network payload and endpoint buffering.
      NOC_FLIT_WIDTH : integer := 32;
      SIZE           : integer := 16
    );
    port (
      -- Clock and reset for synchronous transfers.
      clk : in    std_logic;
      rst : in    std_logic;

      -- Transmit flits when valid and ready coincide, with last marking the end of a packet.
      noc_out_flit  : out   std_logic_vector(NOC_FLIT_WIDTH - 1 downto 0);
      noc_out_last  : out   std_logic;
      noc_out_valid : out   std_logic;
      noc_out_ready : in    std_logic;

      -- Receive flits and their last flags subject to backpressure.
      noc_in_flit  : in    std_logic_vector(NOC_FLIT_WIDTH - 1 downto 0);
      noc_in_last  : in    std_logic;
      noc_in_valid : in    std_logic;
      noc_in_ready : out   std_logic;

      -- Bus side (generic)
      bus_addr     : in    std_logic_vector(31 downto 0);
      bus_we       : in    std_logic;
      bus_en       : in    std_logic;
      bus_data_in  : in    std_logic_vector(31 downto 0);
      bus_data_out : out   std_logic_vector(31 downto 0);
      bus_ack      : out   std_logic;
      bus_err      : out   std_logic;

      -- Interrupt indication from the MPI endpoint logic.
      irq : out   std_logic
    );
  end component peripheral_mpi_buffer_endpoint;

  ------------------------------------------------------------------------------
  -- Variables
  ------------------------------------------------------------------------------

  -- Selection and response for the discovery slot and each endpoint.
  signal bus_sel_mod  : std_logic_vector(N downto 0);
  signal bus_err_mod  : std_logic_vector(N downto 0);
  signal bus_ack_mod  : std_logic_vector(N downto 0);
  signal bus_data_mod : std_logic_matrix_t(N downto 0)(31 downto 0);
  signal bus_en_mod   : std_logic_vector(N - 1 downto 0);
  signal irq_mod      : std_logic_vector(N - 1 downto 0);

begin

  ------------------------------------------------------------------------------
  -- Module Body
  ------------------------------------------------------------------------------

  -- Decode the discovery slot and endpoint addresses from bits 19 through 13.

  gen_bus_sel : for slot in 0 to N generate
    bus_sel_mod(slot) <= '1' when unsigned(bus_addr(19 downto 13)) = to_unsigned(slot, 7) else '0';
  end generate gen_bus_sel;

  -- Select the data from the addressed bus slot.
  p_bus_mux : process (bus_sel_mod, bus_data_mod)
  begin

    bus_data_out <= (others => 'X');

    for i in 0 to N loop

      if bus_sel_mod(i) = '1' then
        bus_data_out <= bus_data_mod(i);
      end if;

    end loop;

  end process p_bus_mux;

  bus_ack <= reduce_or(bus_ack_mod);
  bus_err <= reduce_or(bus_err_mod);
  irq     <= reduce_or(irq_mod);

  bus_ack_mod(0)  <= bus_en and bus_sel_mod(0) and (not bus_we) and to_stdlogic(unsigned(bus_addr(12 downto 0)) = to_unsigned(0, 13));
  bus_err_mod(0)  <= bus_en and bus_sel_mod(0) and (bus_we or to_stdlogic(unsigned(bus_addr(12 downto 0)) /= to_unsigned(0, 13)));
  bus_data_mod(0) <= std_logic_vector(to_unsigned(N, 32));

  -- Map each endpoint to its own bus slot and slice of the network ports.

  gen_endpoints : for endpoint in 0 to N - 1 generate
    bus_en_mod(endpoint) <= bus_en and bus_sel_mod(endpoint + 1);

    -- Bind the selected endpoint to this slice of the flit vectors.
    u_mpi_buffer_endpoint : peripheral_mpi_buffer_endpoint
      generic map (
        NOC_FLIT_WIDTH => NOC_FLIT_WIDTH,
        SIZE           => SIZE
      )
      port map (
        clk => clk,
        rst => rst,

        noc_out_flit  => noc_out_flit((endpoint + 1) * NOC_FLIT_WIDTH - 1 downto endpoint * NOC_FLIT_WIDTH),
        noc_out_last  => noc_out_last(endpoint),
        noc_out_valid => noc_out_valid(endpoint),
        noc_out_ready => noc_out_ready(endpoint),

        noc_in_flit  => noc_in_flit((endpoint + 1) * NOC_FLIT_WIDTH - 1 downto endpoint * NOC_FLIT_WIDTH),
        noc_in_last  => noc_in_last(endpoint),
        noc_in_valid => noc_in_valid(endpoint),
        noc_in_ready => noc_in_ready(endpoint),

        bus_addr     => bus_addr,
        bus_we       => bus_we,
        bus_en       => bus_en_mod(endpoint),
        bus_data_in  => bus_data_in,
        bus_data_out => bus_data_mod(endpoint + 1),
        bus_ack      => bus_ack_mod(endpoint + 1),
        bus_err      => bus_err_mod(endpoint + 1),

        irq => irq_mod(endpoint)
      );

  end generate gen_endpoints;

end architecture rtl;
