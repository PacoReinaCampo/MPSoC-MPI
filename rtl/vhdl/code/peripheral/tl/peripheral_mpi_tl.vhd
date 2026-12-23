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
--              TileLink Bus Interface                                        --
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

-- Implement the TileLink interface to the MPI register window.

entity peripheral_mpi_tl is
  generic (
    -- Bus field widths in bits.
    TL_AW    : integer := 32;
    TL_DW    : integer := 32;
    TL_SRCW  : integer := 8;
    TL_SINKW : integer := 1;
    TL_DBW   : integer := 4;
    TL_SZW   : integer := 2;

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

    -- Channel A (Request)
    tl_a_opcode_i  : in    std_logic_vector(2 downto 0);
    tl_a_param_i   : in    std_logic_vector(2 downto 0);
    tl_a_size_i    : in    std_logic_vector(TL_SZW - 1 downto 0);
    tl_a_source_i  : in    std_logic_vector(TL_SRCW - 1 downto 0);
    tl_a_address_i : in    std_logic_vector(TL_AW - 1 downto 0);
    tl_a_mask_i    : in    std_logic_vector(TL_DBW - 1 downto 0);
    tl_a_data_i    : in    std_logic_vector(TL_DW - 1 downto 0);
    tl_a_corrupt_i : in    std_logic;
    tl_a_valid_i   : in    std_logic;
    tl_a_ready_o   : out   std_logic;

    -- Channel D (Response)
    tl_d_opcode_o  : out   std_logic_vector(2 downto 0);
    tl_d_param_o   : out   std_logic_vector(1 downto 0);
    tl_d_size_o    : out   std_logic_vector(TL_SZW - 1 downto 0);
    tl_d_source_o  : out   std_logic_vector(TL_SRCW - 1 downto 0);
    tl_d_sink_o    : out   std_logic_vector(TL_SINKW - 1 downto 0);
    tl_d_denied_o  : out   std_logic;
    tl_d_data_o    : out   std_logic_vector(TL_DW - 1 downto 0);
    tl_d_corrupt_o : out   std_logic;
    tl_d_valid_o   : out   std_logic;
    tl_d_ready_i   : in    std_logic;

    -- Interrupt indication from the MPI endpoint logic.
    irq : out   std_logic
  );
end entity peripheral_mpi_tl;

-- Adapt the TileLink signals to the MPI register interface.

architecture rtl of peripheral_mpi_tl is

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
  -- Constants
  ------------------------------------------------------------------------------

  -- Bus adapter state encodings.
  constant STATE_TL_IDLE : std_logic_vector(1 downto 0) := "00";
  constant STATE_TL_EXEC : std_logic_vector(1 downto 0) := "01";
  constant STATE_TL_RESP : std_logic_vector(1 downto 0) := "10";

  -- TileLink request opcodes for channel A.
  constant OPCODE_TL_A_PUT_FULL_DATA    : std_logic_vector(2 downto 0) := "000";
  constant OPCODE_TL_A_PUT_PARTIAL_DATA : std_logic_vector(2 downto 0) := "001";
  constant OPCODE_TL_A_GET              : std_logic_vector(2 downto 0) := "100";

  -- TileLink response opcodes for channel D.
  constant OPCODE_TL_D_ACCESS_ACK      : std_logic_vector(2 downto 0) := "000";
  constant OPCODE_TL_D_ACCESS_ACK_DATA : std_logic_vector(2 downto 0) := "001";

  ------------------------------------------------------------------------------
  -- Variables
  ------------------------------------------------------------------------------

  -- Current transaction phase and latched request information.
  signal state       : std_logic_vector(1 downto 0);
  signal req_size    : std_logic_vector(TL_SZW - 1 downto 0);
  signal req_source  : std_logic_vector(TL_SRCW - 1 downto 0);
  signal req_addr    : std_logic_vector(31 downto 0);
  signal req_data    : std_logic_vector(31 downto 0);
  signal req_we      : std_logic;
  signal req_invalid : std_logic;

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

  tl_a_ready_o <= '1' when state = STATE_TL_IDLE else '0';

  bus_addr    <= req_addr;
  bus_we      <= req_we;
  bus_en      <= '1' when state = STATE_TL_EXEC and req_invalid = '0' else '0';
  bus_data_in <= req_data;

  -- Latch an A request, execute the bus access and return its D response.
  p_tl_fsm : process (clk)
  begin

    if rising_edge(clk) then
      if rst = '1' then
        state          <= STATE_TL_IDLE;
        req_size       <= (others => '0');
        req_source     <= (others => '0');
        req_addr       <= (others => '0');
        req_data       <= (others => '0');
        req_we         <= '0';
        req_invalid    <= '0';
        tl_d_opcode_o  <= OPCODE_TL_D_ACCESS_ACK;
        tl_d_param_o   <= "00";
        tl_d_size_o    <= (others => '0');
        tl_d_source_o  <= (others => '0');
        tl_d_sink_o    <= (others => '0');
        tl_d_denied_o  <= '0';
        tl_d_data_o    <= (others => '0');
        tl_d_corrupt_o <= '0';
        tl_d_valid_o   <= '0';
      else

        case state is

          when STATE_TL_IDLE =>

            if tl_a_valid_i = '1' then
              req_size   <= tl_a_size_i;
              req_source <= tl_a_source_i;
              req_addr   <= tl_a_address_i(31 downto 0);
              req_data   <= tl_a_data_i(31 downto 0);
              if tl_a_opcode_i = OPCODE_TL_A_PUT_FULL_DATA or tl_a_opcode_i = OPCODE_TL_A_PUT_PARTIAL_DATA then
                req_we      <= '1';
                req_invalid <= tl_a_corrupt_i;
              elsif tl_a_opcode_i = OPCODE_TL_A_GET then
                req_we      <= '0';
                req_invalid <= tl_a_corrupt_i;
              else
                req_we      <= '0';
                req_invalid <= '1';
              end if;
              state <= STATE_TL_EXEC;
            end if;

          when STATE_TL_EXEC =>

            if req_invalid = '1' then
              tl_d_opcode_o  <= OPCODE_TL_D_ACCESS_ACK;
              tl_d_param_o   <= "00";
              tl_d_size_o    <= req_size;
              tl_d_source_o  <= req_source;
              tl_d_sink_o    <= (others => '0');
              tl_d_denied_o  <= '1';
              tl_d_data_o    <= (others => '0');
              tl_d_corrupt_o <= '0';
              tl_d_valid_o   <= '1';
              state          <= STATE_TL_RESP;
            elsif bus_ack = '1' or bus_err = '1' then
              if req_we = '1' then
                tl_d_opcode_o <= OPCODE_TL_D_ACCESS_ACK;
                tl_d_data_o   <= (others => '0');
              else
                tl_d_opcode_o <= OPCODE_TL_D_ACCESS_ACK_DATA;
                tl_d_data_o   <= std_logic_vector(resize(unsigned(bus_data_out), TL_DW));
              end if;
              tl_d_param_o   <= "00";
              tl_d_size_o    <= req_size;
              tl_d_source_o  <= req_source;
              tl_d_sink_o    <= (others => '0');
              tl_d_denied_o  <= bus_err;
              tl_d_corrupt_o <= (not req_we) and bus_err;
              tl_d_valid_o   <= '1';
              state          <= STATE_TL_RESP;
            end if;

          when STATE_TL_RESP =>

            if tl_d_ready_i = '1' then
              tl_d_valid_o <= '0';
              state        <= STATE_TL_IDLE;
            end if;

          when others =>

            state <= STATE_TL_IDLE;

        end case;

      end if;
    end if;

  end process p_tl_fsm;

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
