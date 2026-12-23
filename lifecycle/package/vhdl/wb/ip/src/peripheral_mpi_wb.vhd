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
--              WishBone Bus Interface                                        --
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

-- Implement the Wishbone interface to the MPI register window.

entity peripheral_mpi_wb is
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

    -- Wishbone request and data connections.
    wb_adr_i : in    std_logic_vector(31 downto 0);
    wb_we_i  : in    std_logic;
    wb_cyc_i : in    std_logic;
    wb_stb_i : in    std_logic;
    wb_dat_i : in    std_logic_vector(31 downto 0);
    wb_dat_o : out   std_logic_vector(31 downto 0);
    wb_ack_o : out   std_logic;
    wb_err_o : out   std_logic;

    -- Interrupt indication from the MPI endpoint logic.
    irq : out   std_logic
  );
end entity peripheral_mpi_wb;

-- Adapt the Wishbone signals to the MPI register interface.

architecture rtl of peripheral_mpi_wb is

  ------------------------------------------------------------------------------
  -- Components
  ------------------------------------------------------------------------------

  component peripheral_mpi_buffer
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
  end component peripheral_mpi_buffer;

  ------------------------------------------------------------------------------
  -- Variables
  ------------------------------------------------------------------------------

  -- Bus side (generic)
  signal bus_addr     : std_logic_vector(31 downto 0);
  signal bus_we       : std_logic;
  signal bus_en       : std_logic;
  signal bus_data_in  : std_logic_vector(31 downto 0);
  signal bus_data_out : std_logic_vector(31 downto 0);
  signal bus_ack      : std_logic;
  signal bus_err      : std_logic;

begin

  ------------------------------------------------------------------------------
  -- Module Body
  ------------------------------------------------------------------------------

  bus_addr    <= wb_adr_i;
  bus_we      <= wb_we_i;
  bus_en      <= wb_cyc_i and wb_stb_i;
  bus_data_in <= wb_dat_i;
  wb_dat_o    <= bus_data_out;
  wb_ack_o    <= bus_ack;
  wb_err_o    <= bus_err;

  -- Connect the decoded bus transfer to the shared endpoint buffer.
  u_mpi_buffer : peripheral_mpi_buffer
    generic map (
      NOC_FLIT_WIDTH => NOC_FLIT_WIDTH,
      SIZE           => SIZE,
      N              => N
    )
    port map (
      clk => clk,
      rst => rst,

      noc_out_flit  => noc_out_flit,
      noc_out_last  => noc_out_last,
      noc_out_valid => noc_out_valid,
      noc_out_ready => noc_out_ready,

      noc_in_flit  => noc_in_flit,
      noc_in_last  => noc_in_last,
      noc_in_valid => noc_in_valid,
      noc_in_ready => noc_in_ready,

      -- Bus side (generic)
      bus_addr     => bus_addr,
      bus_we       => bus_we,
      bus_en       => bus_en,
      bus_data_in  => bus_data_in,
      bus_data_out => bus_data_out,
      bus_ack      => bus_ack,
      bus_err      => bus_err,

      irq => irq
    );

end architecture rtl;
