-- Cycle-based MPI packet endpoint model for TileLink UL.
-- Port zero uses the least significant part of each NoC vector.
-- Each transfer uses VALID/READY. LAST terminates a packet.
-- SIZE is the usable capacity in flits of each transmit and receive FIFO.
-- The bus accesses the low 32 bits of each NoC flit. Transmit writes zero-extend.
-- The discovery register returns N. STATUS bits 0 and 1 report receive and transmit availability.
-- Writing the low byte of STATUS enables the endpoint in discovery replies.
-- An invalid transmit length or insufficient capacity returns a bus error.

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

-- Model the TileLink interface to the MPI register window.

entity peripheral_mpi_tl is
  generic (
    -- Configure the network payload and endpoint buffering.
    N              : positive              := 1;
    SIZE           : positive              := 16;
    NOC_FLIT_WIDTH : positive              := 32;
    SOURCE_WIDTH   : integer               := 4;
    BASE_ADDR      : unsigned(31 downto 0) := x"00000000"
  );
  port (
    -- Clock and reset for synchronous transfers.
    clk : in    std_logic;
    rst : in    std_logic;

    -- Level interrupt while a completed receive packet is available.
    irq : out   std_logic;

    -- TileLink request channel (A).
    a_valid   : in    std_logic;
    a_ready   : out   std_logic;
    a_opcode  : in    std_logic_vector(2 downto 0);
    a_param   : in    std_logic_vector(2 downto 0);
    a_size    : in    std_logic_vector(2 downto 0);
    a_source  : in    std_logic_vector(SOURCE_WIDTH - 1 downto 0);
    a_address : in    std_logic_vector(31 downto 0);
    a_mask    : in    std_logic_vector(3 downto 0);
    a_data    : in    std_logic_vector(31 downto 0);
    a_corrupt : in    std_logic;

    -- TileLink response channel (D).
    d_valid   : out   std_logic;
    d_ready   : in    std_logic;
    d_opcode  : out   std_logic_vector(2 downto 0);
    d_param   : out   std_logic_vector(1 downto 0);
    d_size    : out   std_logic_vector(2 downto 0);
    d_source  : out   std_logic_vector(SOURCE_WIDTH - 1 downto 0);
    d_sink    : out   std_logic;
    d_denied  : out   std_logic;
    d_data    : out   std_logic_vector(31 downto 0);
    d_corrupt : out   std_logic;

    -- NoC packet interfaces.
    noc_out_flit  : out   std_logic_vector(N * NOC_FLIT_WIDTH - 1 downto 0);
    noc_out_last  : out   std_logic_vector(N - 1 downto 0);
    noc_out_valid : out   std_logic_vector(N - 1 downto 0);
    noc_out_ready : in    std_logic_vector(N - 1 downto 0);
    noc_in_flit   : in    std_logic_vector(N * NOC_FLIT_WIDTH - 1 downto 0);
    noc_in_last   : in    std_logic_vector(N - 1 downto 0);
    noc_in_valid  : in    std_logic_vector(N - 1 downto 0);
    noc_in_ready  : out   std_logic_vector(N - 1 downto 0)
  );
end entity peripheral_mpi_tl;

-- Track packet queues and memory-mapped transaction state for each endpoint.

architecture rtl of peripheral_mpi_tl is

  -- Endpoint address spacing, register offsets and response encodings.
  constant ENDPOINT_STRIDE           : positive := 8192;
  constant WINDOW_SIZE               : positive := N * ENDPOINT_STRIDE + 8;
  constant REG_DATA                  : natural  := 0;
  constant REG_STATUS                : natural  := 4;
  constant RESP_OKAY                 : natural  := 0;
  constant RESP_SLVERR               : natural  := 2;
  constant RESP_DECERR               : natural  := 3;
  constant OPCODE_TL_PUT_FULL        : integer  := 0;
  constant OPCODE_TL_PUT_PARTIAL     : integer  := 1;
  constant OPCODE_TL_GET             : integer  := 4;
  constant OPCODE_TL_ACCESS_ACK      : integer  := 0;
  constant OPCODE_TL_ACCESS_ACK_DATA : integer  := 1;

  -- Word representation used in the bus model.

  subtype word_t is unsigned(31 downto 0);

  -- Network payload and packet storage types.

  subtype flit_t is std_logic_vector(NOC_FLIT_WIDTH - 1 downto 0);

  -- Fixed-depth storage for one direction of the packet queue.

  type flit_buffer_t is array (0 to SIZE - 1) of flit_t;

  -- Queue metadata and network control for a single endpoint.

  type endpoint_t is record
    -- Transmit and receive queues, packet boundaries and occupancy.
    tx_data         : flit_buffer_t;
    rx_data         : flit_buffer_t;
    tx_last         : std_logic_vector(0 to SIZE - 1);
    rx_last         : std_logic_vector(0 to SIZE - 1);
    tx_rd           : natural range 0 to SIZE - 1;
    tx_wr           : natural range 0 to SIZE - 1;
    rx_rd           : natural range 0 to SIZE - 1;
    rx_wr           : natural range 0 to SIZE - 1;
    tx_count        : natural range 0 to SIZE;
    tx_available    : natural range 0 to SIZE;
    tx_left         : natural range 0 to SIZE;
    tx_length       : natural range 0 to SIZE;
    rx_count        : natural range 0 to SIZE;
    rx_available    : natural range 0 to SIZE;
    rx_partial      : natural range 0 to SIZE;
    rx_remaining    : natural range 0 to SIZE;
    rx_discard      : boolean;
    enabled         : boolean;
    data_locked     : boolean;
    control_pending : boolean;
    control_flit    : flit_t;
  end record;

  -- Reset image of an endpoint with empty queues and no pending control flit.
  constant EMPTY_ENDPOINT : endpoint_t := (tx_data => (others => (others => '0')), rx_data => (others => (others => '0')), tx_last => (others => '0'), rx_last => (others => '0'), tx_rd => 0, tx_wr => 0, tx_count => 0, tx_available => 0, tx_left => 0, tx_length => 0, rx_rd => 0, rx_wr => 0, rx_count => 0, rx_available => 0, rx_partial => 0, rx_remaining => 0, rx_discard => false, enabled => false, data_locked => false, control_pending => false, control_flit => (others => '0'));

  -- One state record per network endpoint.

  type endpoints_t is array (0 to N - 1) of endpoint_t;

  -- Transaction state retained between bus cycles.

  type state_t is record
    -- Per-endpoint queues and control state.
    endpoints : endpoints_t;
    -- Transaction state for the bus interface.
    -- Buffered TileLink D-channel response.
    d_pending : integer;
    d_op      : integer;
    d_sz      : integer;
    d_src     : integer;
    d_error   : integer;
    d_value   : word_t;
    d_bad     : integer;
  end record;

  -- Read data and error status returned by register access.

  type result_t is record
    -- Read data and error status.
    data : word_t;
    err  : integer;
  end record;

  -- Convert an integer to the unsigned bus word representation.

  function word (
    -- Integer value to encode in the bus word.
    amount : integer
  ) return word_t is
  begin

    return to_unsigned(amount, 32);

  end function word;

  -- Shift the unsigned word toward the most significant bit.

  function shl (
    -- Unsigned operand and left shift count.
    v : word_t;
    amount : integer
  ) return word_t is
  begin

    return shift_left(v, amount);

  end function shl;

  -- Generate a power of two by shifting an unsigned one.

  function pow2 (
    -- Exponent used as the left shift count.
    amount : integer
  ) return integer is
  begin

    return to_integer(shift_left(to_unsigned(1, 32), amount));

  end function pow2;

  -- Extract an unsigned field by bit offset and width.

  function field (
    -- Source word, least significant bit and field width.
    v : word_t;
    lo : integer;
    width : integer
  ) return integer is
  begin

    return to_integer(shift_right(v, lo) and to_unsigned(pow2(width) - 1, 32));

  end function field;

  -- Extract one bit of the unsigned operand as an integer.

  function bitval (
    -- Unsigned operand and zero-based bit index.
    amount : integer;
    k : integer
  ) return integer is
  begin

    return to_integer(shift_right(to_unsigned(amount, 32), k) and to_unsigned(1, 32));

  end function bitval;

  -- Test whether a selected bit is set.

  function has (
    -- Unsigned operand and zero-based bit index.
    amount : integer;
    k : integer
  ) return boolean is
  begin

    return bitval(amount, k) = 1;

  end function has;

  -- Expand each active byte lane to eight mask bits.

  function byte_mask (
    -- One enable bit per byte lane.
    m : integer
  ) return word_t is

    -- Intermediate values for the bit calculation.
    variable v : word_t;

  begin

    v := word(0);

    for k in 0 to 4 - 1 loop

      if has(m, k) then
        v := (v or shl(word(255), (8 * k)));
      end if;

    end loop;

    return v;

  end function byte_mask;

  -- Compute a bitwise AND through unsigned word conversion.

  function iand (
    -- Operands interpreted as unsigned 32-bit words.
    a : integer;
    b : integer
  ) return integer is
  begin

    return to_integer(to_unsigned(a, 32) and to_unsigned(b, 32));

  end function iand;

  -- Derive enabled byte lanes from the address and transfer size.

  function lanes (
    -- Bus address and applicable transfer attributes.
    addr : word_t;
    transfer_size : integer
  ) return integer is

    -- Byte offset within the addressed word.
    variable lo     : integer;
    variable amount : integer;

  begin

    if ((transfer_size < 0) or (transfer_size > 2)) then
      return 0;
    end if;

    lo     := field(addr, 0, 2);
    amount := pow2(transfer_size);

    if (iand(lo, (amount - 1)) /= 0) then
      return 0;
    end if;

    return ((pow2(amount) - 1) * pow2(lo));

  end function lanes;

  -- Map a logic one to integer one and all other values to zero.

  function bit_in (
    -- Input pin level.
    v : std_logic
  ) return integer is
  begin

    if v = '1' then
      return 1;
    end if;

    return 0;

  end function bit_in;

  -- Assert the logic result for a nonzero integer.

  function bit_out (
    -- Numeric value to drive onto the pin.
    v : integer
  ) return std_logic is
  begin

    if v /= 0 then
      return '1';
    end if;

    return '0';

  end function bit_out;

  -- The discovery word is at BASE_ADDR. Endpoint e begins at BASE_ADDR + 0x2000*(e+1).
  -- Each endpoint has DATA at +0 and STATUS/ENABLE at +4.

  function decode (
    -- Byte address to decode within the target window.
    addr : word_t
  ) return integer is

    -- Intermediate address and offset calculations.
    variable delta    : word_t;
    variable offset   : integer;
    variable reg_addr : integer;

  begin

    delta := addr - BASE_ADDR;

    if delta >= word(WINDOW_SIZE) then
      return -1;
    end if;

    offset := to_integer(delta and x"FFFFFFFC");

    if offset = 0 then
      return 0;
    end if;

    reg_addr := offset mod ENDPOINT_STRIDE;

    if offset >= ENDPOINT_STRIDE and (reg_addr = REG_DATA or reg_addr = REG_STATUS) then
      return offset;
    end if;

    return -1;

  end function decode;

  -- Test the endpoints for an interrupt condition.

  function irq_active (
    -- State sampled before the update.
    s : state_t
  ) return boolean is
  begin

    for e in s.endpoints'range loop

      if s.endpoints(e).rx_available /= 0 then
        return true;
      end if;

    end loop;

    return false;

  end function irq_active;

  -- Determine when a queued control reply can use the transmit channel.

  function use_control (
    -- State sampled before the update.
    ep : endpoint_t
  ) return boolean is
  begin

    return ep.control_pending and not ep.data_locked;

  end function use_control;

  -- Count receive flits through the next packet boundary.

  function rx_packet_length (
    -- State sampled before the update.
    ep : endpoint_t
  ) return natural is

    -- Index into the selected buffer or register bank.
    variable i : natural := ep.rx_rd;

  begin

    for length in 1 to SIZE loop

      if length > ep.rx_available then
        return 0;
      end if;

      if ep.rx_last(i) = '1' then
        return length;
      end if;

      i := (i + 1) mod SIZE;

    end loop;

    return 0;

  end function rx_packet_length;

  -- Write a packet as its length followed by the payload words. Reserve its full
  -- space at the length write and publish it to the NoC only after the final word.
  -- Read DATA first for the length (zero if empty), then once per payload word.

  procedure access_reg (
    -- Working state for the current operation.
    variable s : inout state_t;
    -- Bus transaction parameters.
    constant ADDR : in word_t;
    constant WR   : in integer;
    constant DATA : in word_t;
    constant MASK : in integer;
    -- Data and status for the current access.
    variable result : out result_t
  ) is

    -- Intermediate address and offset calculations.
    variable offset    : integer;
    variable index     : integer;
    variable reg_addr  : integer;
    variable size_read : integer;
    variable ep        : endpoint_t;

  begin

    result := (DATA => (others => '0'), err => RESP_OKAY);
    offset := decode(ADDR);

    if offset < 0 then
      result.err := RESP_DECERR;
      return;
    end if;

    if offset = 0 then
      if WR = 0 then
        result.data := word(N) and byte_mask(MASK);
      elsif MASK /= 0 then
        result.err := RESP_SLVERR;
      end if;
      return;
    end if;

    index    := offset / ENDPOINT_STRIDE - 1;
    reg_addr := offset mod ENDPOINT_STRIDE;
    ep       := s.endpoints(index);

    if reg_addr = REG_STATUS then
      if WR = 0 then
        result.data(0) := bit_out(boolean'pos(ep.rx_available /= 0));
        result.data(1) := bit_out(boolean'pos(ep.control_pending or ep.tx_available /= 0));
        result.data    := result.data and byte_mask(MASK);
      elsif MASK mod 2 = 1 then
        ep.enabled := true;
      end if;
    elsif WR /= 0 and MASK = 0 then
      return;
    elsif MASK /= 15 then
      result.err := RESP_SLVERR;
    elsif WR /= 0 then
      if ep.tx_left = 0 then
        if DATA = 0 or DATA > word(SIZE - ep.tx_count) then
          result.err := RESP_SLVERR;
        else
          ep.tx_length := to_integer(DATA);
          ep.tx_left   := ep.tx_length;
        end if;
      else
        ep.tx_data(ep.tx_wr) := std_logic_vector(resize(DATA, NOC_FLIT_WIDTH));
        ep.tx_last(ep.tx_wr) := bit_out(boolean'pos(ep.tx_left = 1));
        ep.tx_wr             := (ep.tx_wr + 1) mod SIZE;
        ep.tx_count          := ep.tx_count + 1;
        ep.tx_left           := ep.tx_left - 1;
        if ep.tx_left = 0 then
          ep.tx_available := ep.tx_available + ep.tx_length;
        end if;
      end if;
    elsif ep.rx_remaining = 0 then
      size_read       := rx_packet_length(ep);
      result.data     := word(size_read);
      ep.rx_remaining := size_read;
    else
      result.data     := unsigned(ep.rx_data(ep.rx_rd)(31 downto 0));
      ep.rx_rd        := (ep.rx_rd + 1) mod SIZE;
      ep.rx_count     := ep.rx_count - 1;
      ep.rx_available := ep.rx_available - 1;
      ep.rx_remaining := ep.rx_remaining - 1;
    end if;

    s.endpoints(index) := ep;

  end procedure access_reg;

  -- A single-flit discovery request is reserved on each endpoint. Return the
  -- enabled bit, swap the five-bit node IDs, and set the response bit.

  function is_query (
    -- State sampled before the update.
    ep : endpoint_t;
    flit : flit_t;
    last : std_logic
  ) return boolean is
  begin

    return ep.rx_partial = 0 and not ep.rx_discard and last = '1' and
           flit(26 downto 24) = "111" and flit(0) = '0';

  end function is_query;

  -- Build a network response carrying the endpoint enable flag.

  function query_reply (
    -- Incoming control data and endpoint status.
    flit : flit_t;
    enabled : boolean
  ) return flit_t is

    -- Copy the request before updating response fields.
    variable reply : flit_t := flit;

  begin

    reply(31 downto 27) := flit(23 downto 19);
    reply(23 downto 19) := flit(31 downto 27);
    reply(1)            := bit_out(boolean'pos(enabled));
    reply(0)            := '1';
    return reply;

  end function query_reply;

  -- Determine whether the endpoint can accept the incoming flit.

  function rx_ready (
    -- State sampled before the update.
    ep : endpoint_t;
    valid : std_logic;
    flit : flit_t;
    last : std_logic
  ) return boolean is
  begin

    if valid = '1' and is_query(ep, flit, last) then
      return not ep.control_pending;
    end if;

    return ep.rx_discard or ep.rx_count < SIZE;

  end function rx_ready;

  -- Network handshakes use the pre-edge state. Apply their effects to the same
  -- next state as the bus access so simultaneous enqueue/dequeue preserves counts.

  procedure tick_network (
    -- Working state for the current operation.
    variable s : inout state_t;
    -- Previous network state and channel inputs sampled for this update.
    constant OLD       : in state_t;
    constant OUT_READY : in std_logic_vector;
    constant IN_VALID  : in std_logic_vector;
    constant IN_LAST   : in std_logic_vector;
    constant IN_FLIT   : in std_logic_vector
  ) is

    -- Endpoint snapshot for the current access.
    variable ep       : endpoint_t;
    variable prior    : endpoint_t;
    variable incoming : flit_t;

  begin

    for e in s.endpoints'range loop

      ep    := s.endpoints(e);
      prior := OLD.endpoints(e);

      if use_control(prior) then
        if OUT_READY(e) = '1' then
          ep.control_pending := false;
        end if;
      elsif prior.tx_available /= 0 then
        -- A waiting control reply may preempt only between data packets.
        ep.data_locked := not (OUT_READY(e) = '1' and prior.tx_last(prior.tx_rd) = '1');
        if OUT_READY(e) = '1' then
          ep.tx_rd        := (ep.tx_rd + 1) mod SIZE;
          ep.tx_count     := ep.tx_count - 1;
          ep.tx_available := ep.tx_available - 1;
        end if;
      end if;

      incoming := IN_FLIT((e+1) * NOC_FLIT_WIDTH - 1 downto e * NOC_FLIT_WIDTH);

      if IN_VALID(e) = '1' and rx_ready(prior, '1', incoming, IN_LAST(e)) then
        if is_query(prior, incoming, IN_LAST(e)) then
          ep.control_pending := true;
          ep.control_flit    := query_reply(incoming, prior.enabled);
        elsif prior.rx_discard then
          ep.rx_discard := IN_LAST(e) = '0';
        elsif prior.rx_partial = SIZE - 1 and IN_LAST(e) = '0' then
          -- Roll back only the incomplete packet and drain through LAST.
          ep.rx_wr      := (ep.rx_wr + SIZE - prior.rx_partial) mod SIZE;
          ep.rx_count   := ep.rx_count - prior.rx_partial;
          ep.rx_partial := 0;
          ep.rx_discard := true;
        else
          ep.rx_data(ep.rx_wr) := incoming;
          ep.rx_last(ep.rx_wr) := IN_LAST(e);
          ep.rx_wr             := (ep.rx_wr + 1) mod SIZE;
          ep.rx_count          := ep.rx_count + 1;
          ep.rx_partial        := ep.rx_partial + 1;
          if IN_LAST(e) = '1' then
            ep.rx_available := ep.rx_available + ep.rx_partial;
            ep.rx_partial   := 0;
          end if;
        end if;
      end if;

      s.endpoints(e) := ep;

    end loop;

  end procedure tick_network;

  -- Construct the initial transaction state.

  function reset_state return state_t is

    -- Working state for the current operation.
    variable s : state_t;

  begin

    s.endpoints := (others => EMPTY_ENDPOINT);
    s.d_pending := 0;
    s.d_op      := 0;
    s.d_sz      := 0;
    s.d_src     := 0;
    s.d_error   := 0;
    s.d_value   := word(0);
    s.d_bad     := 0;
    return s;

  end function reset_state;

  -- Initialize both the registered state and its successor from the reset function.
  signal current_state : state_t := reset_state;
  signal next_state    : state_t := reset_state;

begin

  -- Validate the complete MPI register window.
  a_word_alignment : assert BASE_ADDR(1 downto 0) = "00"
    report "BASE_ADDR must be word aligned" severity failure;
  -- Prevent the decoded window from wrapping around the address space.
  a_window_range : assert BASE_ADDR <= unsigned'(x"FFFFFFFF") - word(WINDOW_SIZE - 1)
    report "MPI register window exceeds the address space" severity failure;
  -- Check the supported identifier width.
  a_source_width : assert SOURCE_WIDTH >= 1 and SOURCE_WIDTH <= 16
    report "SOURCE_WIDTH must be between 1 and 16" severity failure;
  -- Keep the endpoint count within the decoded address range.
  a_endpoint_count : assert N <= 127
    report "N must be between 1 and 127" severity failure;
  -- Require storage for at least one flit.
  a_buffer_depth : assert SIZE >= 1
    report "SIZE must be positive" severity failure;
  -- Require room for the full MPI word in each network flit.
  a_flit_width : assert NOC_FLIT_WIDTH >= 32
    report "NOC_FLIT_WIDTH must be at least 32" severity failure;

  -- Expose only committed packets. Keep the selected flit stable until READY.
  p_network_outputs : process (all)
  begin

    noc_out_flit  <= (others => '0');
    noc_out_last  <= (others => '0');
    noc_out_valid <= (others => '0');
    noc_in_ready  <= (others => '0');

    if rst = '0' then

      for e in current_state.endpoints'range loop

        noc_in_ready(e) <= bit_out(boolean'pos(rx_ready(current_state.endpoints(e), noc_in_valid(e),
            noc_in_flit((e+1) * NOC_FLIT_WIDTH - 1 downto e * NOC_FLIT_WIDTH), noc_in_last(e))));
        if use_control(current_state.endpoints(e)) then
          noc_out_flit((e + 1) * NOC_FLIT_WIDTH - 1 downto e * NOC_FLIT_WIDTH) <= current_state.endpoints(e).control_flit;
          noc_out_last(e)                                                      <= '1';
          noc_out_valid(e)                                                     <= '1';
        elsif current_state.endpoints(e).tx_available /= 0 then
          noc_out_flit((e + 1) * NOC_FLIT_WIDTH - 1 downto e * NOC_FLIT_WIDTH) <=
                                                                                  current_state.endpoints(e).tx_data(current_state.endpoints(e).tx_rd);
          noc_out_last(e)                                                      <= current_state.endpoints(e).tx_last(current_state.endpoints(e).tx_rd);
          noc_out_valid(e)                                                     <= '1';
        end if;

      end loop;

    end if;

  end process p_network_outputs;

  -- Drive bus and interrupt outputs and compute the next state from the current clock cycle.
  p_next_logic : process (all)

    -- Working state for the current operation.
    variable s           : state_t;
    variable res         : result_t;
    variable mask        : integer;
    variable valid       : boolean;
    variable p_rst       : integer;
    variable p_irq       : integer;
    variable p_a_valid   : integer;
    variable p_a_ready   : integer;
    variable p_a_opcode  : integer;
    variable p_a_param   : integer;
    variable p_a_size    : integer;
    variable p_a_source  : integer;
    variable p_a_address : word_t;
    variable p_a_mask    : integer;
    variable p_a_data    : word_t;
    variable p_a_corrupt : integer;
    variable p_d_valid   : integer;
    variable p_d_ready   : integer;
    variable p_d_opcode  : integer;
    variable p_d_param   : integer;
    variable p_d_size    : integer;
    variable p_d_source  : integer;
    variable p_d_sink    : integer;
    variable p_d_denied  : integer;
    variable p_d_data    : word_t;
    variable p_d_corrupt : integer;

  begin

    p_rst       := bit_in(rst);
    p_irq       := 0;
    p_a_valid   := bit_in(a_valid);
    p_a_ready   := 0;
    p_a_opcode  := to_integer(unsigned(a_opcode));
    p_a_param   := to_integer(unsigned(a_param));
    p_a_size    := to_integer(unsigned(a_size));
    p_a_source  := to_integer(unsigned(a_source));
    p_a_address := unsigned(a_address);
    p_a_mask    := to_integer(unsigned(a_mask));
    p_a_data    := unsigned(a_data);
    p_a_corrupt := bit_in(a_corrupt);
    p_d_valid   := 0;
    p_d_ready   := bit_in(d_ready);
    p_d_opcode  := 0;
    p_d_param   := 0;
    p_d_size    := 0;
    p_d_source  := 0;
    p_d_sink    := 0;
    p_d_denied  := 0;
    p_d_data    := word(0);
    p_d_corrupt := 0;
    s           := current_state;
    res.data    := word(0);
    res.err     := RESP_OKAY;

    if (p_rst = 1) then
      s := reset_state;
    else
      p_irq := boolean'pos(irq_active(s));

      -- Buffer one D-channel response and keep it stable under backpressure.
      if (s.d_pending = 0) then
        p_a_ready := 1;
      end if;
      p_d_valid   := s.d_pending;
      p_d_opcode  := s.d_op;
      p_d_size    := s.d_sz;
      p_d_source  := s.d_src;
      p_d_denied  := s.d_error;
      p_d_data    := s.d_value;
      p_d_corrupt := s.d_bad;
      if ((p_d_valid = 1) and (p_d_ready = 1)) then
        s.d_pending := 0;
      end if;

      -- Check request opcode, size, alignment, byte mask, and integrity before access.
      if ((p_a_valid = 1) and (p_a_ready = 1)) then
        mask   := lanes(p_a_address, p_a_size);
        valid  := ((mask /= 0) and (p_a_param = 0) and (p_a_corrupt = 0));
        s.d_op := OPCODE_TL_ACCESS_ACK;
        if (p_a_opcode = OPCODE_TL_GET) then
          s.d_op := OPCODE_TL_ACCESS_ACK_DATA;
        end if;
        if ((p_a_opcode = OPCODE_TL_GET) or (p_a_opcode = OPCODE_TL_PUT_FULL)) then
          if (p_a_mask /= mask) then
            valid := false;
          end if;
        else
          if (p_a_opcode = OPCODE_TL_PUT_PARTIAL) then
            if (iand(p_a_mask, (15 - mask)) /= 0) then
              valid := false;
            end if;
          else
            valid := false;
          end if;
        end if;
        res.err  := RESP_SLVERR;
        res.data := word(0);
        if valid then
          if (p_a_opcode = OPCODE_TL_GET) then
            access_reg(s, p_a_address, 0, word(0), mask, res);
          else
            access_reg(s, p_a_address, 1, p_a_data, p_a_mask, res);
          end if;
        end if;

        -- Save the response and mark failed GET data as corrupt.
        s.d_pending := 1;
        s.d_sz      := p_a_size;
        s.d_src     := p_a_source;
        s.d_value   := res.data;
        s.d_error   := 0;
        s.d_bad     := 0;
        if (res.err /= RESP_OKAY) then
          s.d_error := 1;
          if (p_a_opcode = OPCODE_TL_GET) then
            s.d_bad := 1;
          end if;
        end if;
      end if;

      -- Advance all NoC interfaces after the bus access.
      tick_network(s, current_state, noc_out_ready, noc_in_valid, noc_in_last, noc_in_flit);
    end if;

    -- Publish the updated state and interface outputs.
    next_state <= s;
    irq        <= bit_out(p_irq);
    a_ready    <= bit_out(p_a_ready);
    d_valid    <= bit_out(p_d_valid);
    d_opcode   <= std_logic_vector(to_unsigned(p_d_opcode, 3));
    d_param    <= std_logic_vector(to_unsigned(p_d_param, 2));
    d_size     <= std_logic_vector(to_unsigned(p_d_size, 3));
    d_source   <= std_logic_vector(to_unsigned(p_d_source, SOURCE_WIDTH));
    d_sink     <= bit_out(p_d_sink);
    d_denied   <= bit_out(p_d_denied);
    d_data     <= std_logic_vector(p_d_data);
    d_corrupt  <= bit_out(p_d_corrupt);

  end process p_next_logic;

  -- Commit the next state on the clock edge and apply the interface reset.
  p_registers : process (clk, rst)
  begin

    if rst = '1' then
      current_state <= reset_state;
    elsif rising_edge(clk) then
      current_state <= next_state;
    end if;

  end process p_registers;

end architecture rtl;
