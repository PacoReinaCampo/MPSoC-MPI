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
--              MPI Buffer Endpoint                                           --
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

-- Bridge bus accesses to the receive and transmit packet FIFOs.

entity peripheral_mpi_buffer_endpoint is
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
end entity peripheral_mpi_buffer_endpoint;

-- Coordinate bus operations, buffered transfers and network control responses.

architecture rtl of peripheral_mpi_buffer_endpoint is

  --                   +-> Input path <- packet buffer <-- Ingress
  --                   |    * raise interrupt (!empty)
  -- Bus interface --> +    * read size flits from packet buffer
  --                   |
  --                   +-> Output path -> packet buffer --> Egress
  --                        * set size
  --                        * write flits to packet buffer
  --
  -- Ingress <---+----- NoC
  --             |
  --       Handle control message
  --             |
  --  Egress ----+----> NoC

  ------------------------------------------------------------------------------
  -- Components
  ------------------------------------------------------------------------------

  component peripheral_noc_buffer
    generic (
      -- Flit width and FIFO configuration.
      FLIT_WIDTH : integer := 32;
      DEPTH      : integer := 16;
      FULLPACKET : integer := 0;
      AW         : integer := 4
    );
    port (
      -- Clock and reset for synchronous transfers.
      clk : in    std_logic;
      rst : in    std_logic;

      -- Incoming payload and packet boundary handshake.
      in_flit  : in    std_logic_vector(FLIT_WIDTH - 1 downto 0);
      in_last  : in    std_logic;
      in_valid : in    std_logic;
      in_ready : out   std_logic;

      -- Outgoing payload and packet boundary handshake.
      out_flit  : out   std_logic_vector(FLIT_WIDTH - 1 downto 0);
      out_last  : out   std_logic;
      out_valid : out   std_logic;
      out_ready : in    std_logic;

      -- Length derived from the first buffered packet boundary.
      packet_size : out   std_logic_vector(AW downto 0)
    );
  end component peripheral_noc_buffer;

  ------------------------------------------------------------------------------
  -- Constants
  ------------------------------------------------------------------------------

  -- Bit widths for buffer addresses and packet lengths.
  constant BUF_AW     : integer := clog2(SIZE);
  constant SIZE_WIDTH : integer := clog2_width(SIZE + 1);

  -- States of output state machine
  constant STATE_OUT_IDLE    : std_logic_vector(1 downto 0) := "00";
  constant STATE_OUT_FIRST   : std_logic_vector(1 downto 0) := "01";
  constant STATE_OUT_PAYLOAD : std_logic_vector(1 downto 0) := "10";

  -- States of input state machine
  constant STATE_INPUT_IDLE : std_logic := '0';
  constant STATE_INPUT_FLIT : std_logic := '1';

  ------------------------------------------------------------------------------
  -- Variables
  ------------------------------------------------------------------------------

  -- Connect from the outgoing state machine to the packet buffer
  signal out_flit  : std_logic_vector(NOC_FLIT_WIDTH - 1 downto 0);
  signal out_last  : std_logic;
  signal out_valid : std_logic;
  signal out_ready : std_logic;

  -- Incoming payload and packet boundary handshake.
  signal in_flit  : std_logic_vector(NOC_FLIT_WIDTH - 1 downto 0);
  signal in_last  : std_logic;
  signal in_valid : std_logic;
  signal in_ready : std_logic;

  -- Endpoint enable flag and its pending update.
  signal enabled     : std_logic;
  signal nxt_enabled : std_logic;

  -- Bus request and acknowledgement paths for the packet FIFOs.
  signal if_fifo_in_en   : std_logic;
  signal if_fifo_in_ack  : std_logic;
  signal if_fifo_in_data : std_logic_vector(31 downto 0);
  signal if_fifo_out_en  : std_logic;
  signal if_fifo_out_ack : std_logic;

  -- State register
  signal state_out     : std_logic_vector(1 downto 0);
  signal nxt_state_out : std_logic_vector(1 downto 0);

  -- Packet transfer phases on the receive and transmit paths.
  signal state_in     : std_logic;
  signal nxt_state_in : std_logic;

  -- Size register that is also used to count down the remaining
  -- Flits remaining in the outgoing packet
  signal size_out     : unsigned(SIZE_WIDTH - 1 downto 0);
  signal nxt_size_out : unsigned(SIZE_WIDTH - 1 downto 0);

  -- Receive packet size reported by the FIFO.
  signal size_in : std_logic_vector(SIZE_WIDTH - 1 downto 0);

  -- Flit handshake from the incoming network path.
  signal ingress_flit  : std_logic_vector(NOC_FLIT_WIDTH - 1 downto 0);
  signal ingress_last  : std_logic;
  signal ingress_valid : std_logic;
  signal ingress_ready : std_logic;

  -- Flit handshake toward the outgoing network path.
  signal egress_flit  : std_logic_vector(NOC_FLIT_WIDTH - 1 downto 0);
  signal egress_last  : std_logic;
  signal egress_valid : std_logic;
  signal egress_ready : std_logic;

  -- Pending control response and its next value.
  signal control_flit        : std_logic_vector(NOC_FLIT_WIDTH - 1 downto 0);
  signal nxt_control_flit    : std_logic_vector(NOC_FLIT_WIDTH - 1 downto 0);
  signal control_pending     : std_logic;
  signal nxt_control_pending : std_logic;

  -- Internal valid flag for the outgoing flit.
  signal noc_out_valid_s : std_logic;

-- +------+---+------------------------+
-- | 0x0  | R | Read from Ingress FIFO |
-- +------+---+------------------------+
-- |      | W | Write to Egress FIFO   |
-- +------+---+------------------------+
-- | 0x4  | W | Enable interface       |
-- +------+---+------------------------+
-- |      | R | Status                 |
-- +------+---+------------------------+

begin

  ------------------------------------------------------------------------------
  -- Module Body
  ------------------------------------------------------------------------------

  irq           <= in_valid;
  out_flit      <= bus_data_in;
  noc_out_valid <= noc_out_valid_s;

  -- Decode register accesses and handshake with the packet FIFOs.
  p_bus_if : process (bus_en, bus_addr, bus_we, enabled, if_fifo_in_ack, if_fifo_in_data, if_fifo_out_ack, noc_out_valid_s, in_valid)
  begin

    bus_ack      <= '0';
    bus_err      <= '0';
    bus_data_out <= (others => 'X');
    nxt_enabled  <= enabled;

    if_fifo_in_en  <= '0';
    if_fifo_out_en <= '0';

    if bus_en = '1' then
      if bus_addr(5 downto 2) = X"0" then
        if bus_we = '0' then
          if_fifo_in_en <= '1';
          bus_ack       <= if_fifo_in_ack;
          bus_data_out  <= if_fifo_in_data;
        else
          if_fifo_out_en <= '1';
          bus_ack        <= if_fifo_out_ack;
        end if;
      elsif bus_addr(5 downto 2) = X"1" then
        bus_ack <= '1';
        if bus_we = '1' then
          nxt_enabled <= '1';
        else
          bus_data_out <= (31 downto 2 => '0') & noc_out_valid_s & in_valid;
        end if;
      else
        bus_err <= '1';
      end if;
    end if;

  end process p_bus_if;

  -- Latch the endpoint enable state on the rising clock edge.
  p_enabled_reg : process (clk)
  begin

    if rising_edge(clk) then
      if rst = '1' then
        enabled <= '0';
      else
        enabled <= nxt_enabled;
      end if;
    end if;

  end process p_enabled_reg;

  -- Simple writes to 0x0
  --  * Start transfer and set size S
  --  * For S flits: Write flit

  -- Combinational part of input state machine
  p_in_fsm_comb : process (state_in, if_fifo_in_en, in_valid, size_in, in_flit)
  begin

    in_ready        <= '0';
    if_fifo_in_ack  <= '0';
    if_fifo_in_data <= (others => 'X');
    nxt_state_in    <= state_in;

    case state_in is

      when STATE_INPUT_IDLE =>

        if if_fifo_in_en = '1' then
          if in_valid = '1' then
            if_fifo_in_data <= (31 downto SIZE_WIDTH => '0') & size_in;
            if_fifo_in_ack  <= '1';
            if unsigned(size_in) /= to_unsigned(0, SIZE_WIDTH) then
              nxt_state_in <= STATE_INPUT_FLIT;
            end if;
          else
            if_fifo_in_data <= (others => '0');
            if_fifo_in_ack  <= '1';
            nxt_state_in    <= STATE_INPUT_IDLE;
          end if;
        else
          nxt_state_in <= STATE_INPUT_IDLE;
        end if;

      when STATE_INPUT_FLIT =>

        if if_fifo_in_en = '1' then
          if_fifo_in_data <= in_flit(31 downto 0);
          in_ready        <= '1';
          if_fifo_in_ack  <= '1';
          if unsigned(size_in) = to_unsigned(1, SIZE_WIDTH) then
            nxt_state_in <= STATE_INPUT_IDLE;
          else
            nxt_state_in <= STATE_INPUT_FLIT;
          end if;
        else
          nxt_state_in <= STATE_INPUT_FLIT;
        end if;

      when others =>

        nxt_state_in <= STATE_INPUT_IDLE;

    end case;

  end process p_in_fsm_comb;

  -- Combinational part of output state machine
  p_out_fsm_comb : process (state_out, size_out, if_fifo_out_en, bus_data_in, out_ready)
  begin

    -- default values
    out_valid       <= '0';      -- no flit
    nxt_size_out    <= size_out; -- keep size
    if_fifo_out_ack <= '0';      -- don't acknowledge
    out_last        <= '0';
    nxt_state_out   <= state_out;

    case state_out is

      when STATE_OUT_IDLE =>

        -- Transition from IDLE to FIRST
        -- when write on bus, which is the size
        if if_fifo_out_en = '1' then
          -- Store the written value as size
          nxt_size_out <= unsigned(bus_data_in(SIZE_WIDTH - 1 downto 0));
          -- Acknowledge to the bus
          if_fifo_out_ack <= '1';
          nxt_state_out   <= STATE_OUT_FIRST;
        else
          nxt_state_out <= STATE_OUT_IDLE;
        end if;

      when STATE_OUT_FIRST =>

        -- The first flit is written from the bus now.
        -- This can be either the only flit (size==1)
        -- or further flits will follow.
        -- Forward the flits to the packet buffer.
        if if_fifo_out_en = '1' then
          out_valid <= '1';

          if size_out = to_unsigned(1, SIZE_WIDTH) then
            out_last <= '1';
          end if;

          if out_ready = '1' then
            -- Decrement size
            nxt_size_out <= size_out - 1;
            -- Acknowledge to the bus
            if_fifo_out_ack <= '1';

            if size_out = to_unsigned(1, SIZE_WIDTH) then
              -- When this was the only flit, go to IDLE again
              nxt_state_out <= STATE_OUT_IDLE;
            else
              -- Otherwise accept further flits as payload
              nxt_state_out <= STATE_OUT_PAYLOAD;
            end if;
          else
            nxt_state_out <= STATE_OUT_FIRST;
          end if;
        else
          -- Wait for the bus
          nxt_state_out <= STATE_OUT_FIRST;
        end if;

      when STATE_OUT_PAYLOAD =>

        -- After the first flit (HEADER) further flits are
        -- forwarded in this state.
        if if_fifo_out_en = '1' then
          out_valid <= '1';

          if size_out = to_unsigned(1, SIZE_WIDTH) then
            out_last <= '1';
          end if;

          if out_ready = '1' then
            -- Decrement size
            nxt_size_out <= size_out - 1;
            -- Acknowledge to the bus
            if_fifo_out_ack <= '1';

            if size_out = to_unsigned(1, SIZE_WIDTH) then
              -- When this was the last flit, go to IDLE again
              nxt_state_out <= STATE_OUT_IDLE;
            else
              -- Otherwise accept further flits as payload
              nxt_state_out <= STATE_OUT_PAYLOAD;
            end if;
          else
            nxt_state_out <= STATE_OUT_PAYLOAD;
          end if;
        else
          -- Wait for the bus
          nxt_state_out <= STATE_OUT_PAYLOAD;
        end if;

      when others =>

        -- Defaulting to go to idle
        nxt_state_out <= STATE_OUT_IDLE;

    end case;

  end process p_out_fsm_comb;

  -- Sequential part of both state machines
  p_fsm_seq : process (clk)
  begin

    if rising_edge(clk) then
      if rst = '1' then
        state_out <= STATE_OUT_IDLE;  -- Start in idle state
        -- size does not require a reset value (not used before set)
        state_in <= STATE_INPUT_IDLE;
      else
        -- Register combinational values
        state_out <= nxt_state_out;
        size_out  <= nxt_size_out;
        state_in  <= nxt_state_in;
      end if;
    end if;

  end process p_fsm_seq;

  -- Route network traffic and arbitrate pending control responses.
  p_noc_ctrl_comb : process (control_pending, ingress_ready, noc_in_flit, control_flit, noc_in_valid, noc_in_last, enabled, egress_valid, egress_last, egress_flit, noc_out_ready)
  begin

    noc_in_ready        <= (not control_pending) and ingress_ready;
    ingress_flit        <= noc_in_flit;
    nxt_control_pending <= control_pending;
    nxt_control_flit    <= control_flit;

    -- Ingress part
    ingress_valid <= noc_in_valid and not control_pending;
    ingress_last  <= noc_in_last;

    if (noc_in_valid = '1' and control_pending = '0' and ingress_ready = '1') and (noc_in_flit(26 downto 24) = "111") and (noc_in_flit(0) = '0') then
      nxt_control_pending            <= '1';
      nxt_control_flit(31 downto 27) <= noc_in_flit(23 downto 19);
      nxt_control_flit(26 downto 24) <= "111";
      nxt_control_flit(23 downto 19) <= noc_in_flit(31 downto 27);
      nxt_control_flit(18 downto 2)  <= noc_in_flit(18 downto 2);
      nxt_control_flit(1)            <= enabled;
      nxt_control_flit(0)            <= '1';
      ingress_valid                  <= '0';
      ingress_last                   <= '1';
    end if;

    -- Egress part
    if egress_valid = '1' and egress_last = '0' then
      egress_ready    <= noc_out_ready;
      noc_out_valid_s <= egress_valid;
      noc_out_flit    <= egress_flit;
      noc_out_last    <= egress_last;
    elsif control_pending = '1' then
      egress_ready    <= '0';
      noc_out_valid_s <= '1';
      noc_out_flit    <= control_flit;
      noc_out_last    <= '1';
      if noc_out_ready = '1' then
        nxt_control_pending <= '0';
      end if;
    else
      egress_ready    <= noc_out_ready;
      noc_out_valid_s <= egress_valid;
      noc_out_last    <= egress_last;
      noc_out_flit    <= egress_flit;
    end if;

  end process p_noc_ctrl_comb;

  -- Register the pending control reply and its payload.
  p_noc_ctrl_seq : process (clk)
  begin

    if rising_edge(clk) then
      if rst = '1' then
        control_pending <= '0';
        control_flit    <= (others => 'X');
      else
        control_pending <= nxt_control_pending;
        control_flit    <= nxt_control_flit;
      end if;
    end if;

  end process p_noc_ctrl_seq;

  -- The output packet buffer
  u_noc_buffer_out : peripheral_noc_buffer
    generic map (
      DEPTH      => SIZE,
      FLIT_WIDTH => NOC_FLIT_WIDTH,
      FULLPACKET => 1,
      AW         => BUF_AW
    )
    port map (
      clk => clk,
      rst => rst,

      in_ready => out_ready,
      in_flit  => out_flit,
      in_last  => out_last,
      in_valid => out_valid,

      packet_size => open,

      out_flit  => egress_flit,
      out_last  => egress_last,
      out_valid => egress_valid,
      out_ready => egress_ready
    );

  -- The input packet buffer
  u_noc_buffer_in : peripheral_noc_buffer
    generic map (
      DEPTH      => SIZE,
      FLIT_WIDTH => NOC_FLIT_WIDTH,
      FULLPACKET => 1,
      AW         => BUF_AW
    )
    port map (
      clk => clk,
      rst => rst,

      in_ready => ingress_ready,
      in_flit  => ingress_flit,
      in_last  => ingress_last,
      in_valid => ingress_valid,

      packet_size => size_in,
      out_flit    => in_flit,
      out_last    => in_last,
      out_valid   => in_valid,
      out_ready   => in_ready
    );

end architecture rtl;
