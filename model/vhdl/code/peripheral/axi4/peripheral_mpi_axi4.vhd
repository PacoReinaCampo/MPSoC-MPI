-- Cycle-based MPI packet endpoint model for AXI4.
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

entity peripheral_mpi_axi4 is
  generic (
    N              : positive := 1;
    SIZE           : positive := 16;
    NOC_FLIT_WIDTH : positive := 32;
    ID_WIDTH      : integer               := 4;
    BASE_ADDR     : unsigned(31 downto 0) := x"00000000"
  );
  port (
    aclk     : in  std_logic;
    aresetn  : in  std_logic;

    -- Level interrupt while a completed receive packet is available.
    irq      : out std_logic;

    -- AXI4 write address channel (AW).
    awid     : in  std_logic_vector(ID_WIDTH - 1 downto 0);
    awaddr   : in  std_logic_vector(31 downto 0);
    awlen    : in  std_logic_vector(7 downto 0);
    awsize   : in  std_logic_vector(2 downto 0);
    awburst  : in  std_logic_vector(1 downto 0);
    awlock   : in  std_logic;
    awcache  : in  std_logic_vector(3 downto 0);
    awprot   : in  std_logic_vector(2 downto 0);
    awqos    : in  std_logic_vector(3 downto 0);
    awregion : in  std_logic_vector(3 downto 0);
    awvalid  : in  std_logic;
    awready  : out std_logic;

    -- AXI4 write data channel (W).
    wdata    : in  std_logic_vector(31 downto 0);
    wstrb    : in  std_logic_vector(3 downto 0);
    wlast    : in  std_logic;
    wvalid   : in  std_logic;
    wready   : out std_logic;

    -- AXI4 write response channel (B).
    bid      : out std_logic_vector(ID_WIDTH - 1 downto 0);
    bresp    : out std_logic_vector(1 downto 0);
    bvalid   : out std_logic;
    bready   : in  std_logic;

    -- AXI4 read address channel (AR).
    arid     : in  std_logic_vector(ID_WIDTH - 1 downto 0);
    araddr   : in  std_logic_vector(31 downto 0);
    arlen    : in  std_logic_vector(7 downto 0);
    arsize   : in  std_logic_vector(2 downto 0);
    arburst  : in  std_logic_vector(1 downto 0);
    arlock   : in  std_logic;
    arcache  : in  std_logic_vector(3 downto 0);
    arprot   : in  std_logic_vector(2 downto 0);
    arqos    : in  std_logic_vector(3 downto 0);
    arregion : in  std_logic_vector(3 downto 0);
    arvalid  : in  std_logic;
    arready  : out std_logic;

    -- AXI4 read data channel (R).
    rid      : out std_logic_vector(ID_WIDTH - 1 downto 0);
    rdata    : out std_logic_vector(31 downto 0);
    rresp    : out std_logic_vector(1 downto 0);
    rlast    : out std_logic;
    rvalid   : out std_logic;
    rready   : in  std_logic;

    -- NoC packet interfaces.
    noc_out_flit  : out std_logic_vector(N * NOC_FLIT_WIDTH - 1 downto 0);
    noc_out_last  : out std_logic_vector(N - 1 downto 0);
    noc_out_valid : out std_logic_vector(N - 1 downto 0);
    noc_out_ready : in  std_logic_vector(N - 1 downto 0);
    noc_in_flit   : in  std_logic_vector(N * NOC_FLIT_WIDTH - 1 downto 0);
    noc_in_last   : in  std_logic_vector(N - 1 downto 0);
    noc_in_valid  : in  std_logic_vector(N - 1 downto 0);
    noc_in_ready  : out std_logic_vector(N - 1 downto 0)
  );
end entity;

architecture rtl of peripheral_mpi_axi4 is
  subtype word_t is unsigned(31 downto 0);

  constant ENDPOINT_STRIDE : positive := 8192;
  constant WINDOW_SIZE     : positive := N * ENDPOINT_STRIDE + 8;
  constant REG_DATA       : natural := 0;
  constant REG_STATUS     : natural := 4;
  constant RESP_OKAY      : natural := 0;
  constant RESP_SLVERR    : natural := 2;
  constant RESP_DECERR    : natural := 3;

  subtype flit_t is std_logic_vector(NOC_FLIT_WIDTH - 1 downto 0);
  type flit_buffer_t is array (0 to SIZE - 1) of flit_t;
  type endpoint_t is record
    tx_data, rx_data : flit_buffer_t;
    tx_last, rx_last : std_logic_vector(0 to SIZE - 1);
    tx_rd, tx_wr, rx_rd, rx_wr : natural range 0 to SIZE - 1;
    tx_count, tx_available, tx_left, tx_length : natural range 0 to SIZE;
    rx_count, rx_available, rx_partial, rx_remaining : natural range 0 to SIZE;
    rx_discard, enabled : boolean;
    data_locked, control_pending : boolean;
    control_flit : flit_t;
  end record;

  constant EMPTY_ENDPOINT : endpoint_t := (
    tx_data => (others => (others => '0')), rx_data => (others => (others => '0')),
    tx_last => (others => '0'), rx_last => (others => '0'),
    tx_rd => 0, tx_wr => 0, tx_count => 0, tx_available => 0, tx_left => 0, tx_length => 0,
    rx_rd => 0, rx_wr => 0, rx_count => 0, rx_available => 0, rx_partial => 0, rx_remaining => 0,
    rx_discard => false, enabled => false, data_locked => false, control_pending => false,
    control_flit => (others => '0')
  );

  type endpoints_t is array (0 to N - 1) of endpoint_t;
  type state_t is record
    endpoints : endpoints_t;
    -- Transaction state for the bus interface.
    -- AXI4 write burst address, beat counters, ID, and accumulated response.
    aw_active  : integer;
    aw_address : word_t;
    aw_count   : integer;
    aw_left    : integer;
    aw_size    : integer;
    aw_burst   : integer;
    aw_ident   : integer;
    aw_error   : integer;
    aw_bad     : integer;

    -- Buffered AXI4 write-data beat and byte strobes.
    w_pending  : integer;
    w_value    : word_t;
    w_mask     : integer;
    w_last     : integer;

    -- Buffered AXI4 write response.
    b_pending  : integer;
    b_ident    : integer;
    b_error    : integer;

    -- AXI4 read burst address, beat counters, and ID.
    ar_active  : integer;
    ar_address : word_t;
    ar_count   : integer;
    ar_left    : integer;
    ar_size    : integer;
    ar_burst   : integer;
    ar_ident   : integer;
    ar_bad     : integer;

    -- Buffered AXI4 read response beat.
    r_pending  : integer;
    r_value    : word_t;
    r_ident    : integer;
    r_error    : integer;
    r_last     : integer;
  end record;

  type result_t is record
    data : word_t;
    err  : integer;
  end record;

  constant AXI_FIXED      : integer := 0;
  constant AXI_INCR       : integer := 1;
  constant AXI_WRAP       : integer := 2;

  function word(amount : integer) return word_t is
  begin
    return to_unsigned(amount, 32);
  end function;

  function shl(v : word_t; amount : integer) return word_t is
  begin
    return shift_left(v, amount);
  end function;

  function pow2(amount : integer) return integer is
  begin
    return to_integer(shift_left(to_unsigned(1, 32), amount));
  end function;

  function field(v : word_t; lo, width : integer) return integer is
  begin
    return to_integer(shift_right(v, lo) and to_unsigned(pow2(width) - 1, 32));
  end function;

  function bitval(amount, k : integer) return integer is
  begin
    return to_integer(shift_right(to_unsigned(amount, 32), k) and to_unsigned(1, 32));
  end function;

  function has(amount, k : integer) return boolean is
  begin
    return bitval(amount, k) = 1;
  end function;

  function byte_mask(m : integer) return word_t is
    variable v : word_t;
  begin
    v := word(0);
    for k in 0 to 4 - 1 loop
      if has(m, k) then
        v := (v or shl(word(255), (8 * k)));
      end if;
    end loop;
    return v;
  end function;

  function iand(a, b : integer) return integer is
  begin
    return to_integer(to_unsigned(a, 32) and to_unsigned(b, 32));
  end function;

  function lanes(addr : word_t; transfer_size : integer) return integer is
    variable lo : integer;
    variable amount  : integer;
  begin
    if ((transfer_size < 0) or (transfer_size > 2)) then
      return 0;
    end if;
    lo := field(addr, 0, 2);
    amount  := pow2(transfer_size);
    if (iand(lo, (amount - 1)) /= 0) then
      return 0;
    end if;
    return ((pow2(amount) - 1) * pow2(lo));
  end function;

  function burst_ok(
    addr : word_t;
    count : integer;
    transfer_size : integer;
    burst : integer;
    lock_bit : integer
  ) return boolean is
    variable step : integer;
    variable low  : integer;
  begin
    if ((lanes(addr, transfer_size) = 0) or (lock_bit /= 0) or (burst > 2)) then
      return false;
    end if;
    step := pow2(transfer_size);
    low  := field(addr, 0, 12);
    if (burst = AXI_FIXED) then
      return ((count <= 16) and ((low + step) <= 4096));
    end if;
    if (burst = AXI_INCR) then
      return ((low + (count * step)) <= 4096);
    end if;
    return ((count = 2) or (count = 4) or (count = 8) or (count = 16));
  end function;

  function burst_next(addr : word_t; count : integer; transfer_size : integer; burst : integer) return word_t is
    variable step : integer;
    variable span : integer;
  begin
    if ((burst = AXI_FIXED) or (transfer_size > 2)) then
      return addr;
    end if;
    step := pow2(transfer_size);
    span := (count * step);
    if ((burst = AXI_WRAP) and (span > 0)) then
      if (iand(field(addr, 0, 12), (span - 1)) = (span - step)) then
        return (addr - word((span - step)));
      end if;
    end if;
    return (addr + word(step));
  end function;

  function bit_in(v : std_logic) return integer is
  begin
    if v = '1' then
      return 1;
    end if;
    return 0;
  end function;

  function bit_out(v : integer) return std_logic is
  begin
    if v /= 0 then
      return '1';
    end if;
    return '0';
  end function;

  -- The discovery word is at BASE_ADDR. Endpoint e begins at BASE_ADDR + 0x2000*(e+1).
  -- Each endpoint has DATA at +0 and STATUS/ENABLE at +4.
  function decode(addr : word_t) return integer is
    variable delta : word_t;
    variable offset, reg_addr : integer;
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
  end function;

  function irq_active(s : state_t) return boolean is
  begin
    for e in s.endpoints'range loop
      if s.endpoints(e).rx_available /= 0 then
        return true;
      end if;
    end loop;
    return false;
  end function;

  function use_control(ep : endpoint_t) return boolean is
  begin
    return ep.control_pending and not ep.data_locked;
  end function;

  function rx_packet_length(ep : endpoint_t) return natural is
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
  end function;

  -- Write a packet as its length followed by the payload words. Reserve its full
  -- space at the length write and publish it to the NoC only after the final word.
  -- Read DATA first for the length (zero if empty), then once per payload word.
  procedure access_reg(
    variable s : inout state_t;
    constant addr : in word_t;
    constant wr : in integer;
    constant data : in word_t;
    constant mask : in integer;
    variable result : out result_t
  ) is
    variable offset, index, reg_addr, size_read : integer;
    variable ep : endpoint_t;
  begin
    result := (data => (others => '0'), err => RESP_OKAY);
    offset := decode(addr);
    if offset < 0 then
      result.err := RESP_DECERR;
      return;
    end if;
    if offset = 0 then
      if wr = 0 then
        result.data := word(N) and byte_mask(mask);
      elsif mask /= 0 then
        result.err := RESP_SLVERR;
      end if;
      return;
    end if;

    index := offset / ENDPOINT_STRIDE - 1;
    reg_addr := offset mod ENDPOINT_STRIDE;
    ep := s.endpoints(index);
    if reg_addr = REG_STATUS then
      if wr = 0 then
        result.data(0) := bit_out(boolean'pos(ep.rx_available /= 0));
        result.data(1) := bit_out(boolean'pos(ep.control_pending or ep.tx_available /= 0));
        result.data := result.data and byte_mask(mask);
      elsif mask mod 2 = 1 then
        ep.enabled := true;
      end if;
    elsif wr /= 0 and mask = 0 then
      return;
    elsif mask /= 15 then
      result.err := RESP_SLVERR;
    elsif wr /= 0 then
      if ep.tx_left = 0 then
        if data = 0 or data > word(SIZE - ep.tx_count) then
          result.err := RESP_SLVERR;
        else
          ep.tx_length := to_integer(data);
          ep.tx_left := ep.tx_length;
        end if;
      else
        ep.tx_data(ep.tx_wr) := std_logic_vector(resize(data, NOC_FLIT_WIDTH));
        ep.tx_last(ep.tx_wr) := bit_out(boolean'pos(ep.tx_left = 1));
        ep.tx_wr := (ep.tx_wr + 1) mod SIZE;
        ep.tx_count := ep.tx_count + 1;
        ep.tx_left := ep.tx_left - 1;
        if ep.tx_left = 0 then
          ep.tx_available := ep.tx_available + ep.tx_length;
        end if;
      end if;
    elsif ep.rx_remaining = 0 then
      size_read := rx_packet_length(ep);
      result.data := word(size_read);
      ep.rx_remaining := size_read;
    else
      result.data := unsigned(ep.rx_data(ep.rx_rd)(31 downto 0));
      ep.rx_rd := (ep.rx_rd + 1) mod SIZE;
      ep.rx_count := ep.rx_count - 1;
      ep.rx_available := ep.rx_available - 1;
      ep.rx_remaining := ep.rx_remaining - 1;
    end if;
    s.endpoints(index) := ep;
  end procedure;

  -- A single-flit discovery request is reserved on each endpoint. Return the
  -- enabled bit, swap the five-bit node IDs, and set the response bit.
  function is_query(ep : endpoint_t; flit : flit_t; last : std_logic) return boolean is
  begin
    return ep.rx_partial = 0 and not ep.rx_discard and last = '1' and
           flit(26 downto 24) = "111" and flit(0) = '0';
  end function;

  function query_reply(flit : flit_t; enabled : boolean) return flit_t is
    variable reply : flit_t := flit;
  begin
    reply(31 downto 27) := flit(23 downto 19);
    reply(23 downto 19) := flit(31 downto 27);
    reply(1) := bit_out(boolean'pos(enabled));
    reply(0) := '1';
    return reply;
  end function;

  function rx_ready(
    ep : endpoint_t; valid : std_logic; flit : flit_t; last : std_logic
  ) return boolean is
  begin
    if valid = '1' and is_query(ep, flit, last) then
      return not ep.control_pending;
    end if;
    return ep.rx_discard or ep.rx_count < SIZE;
  end function;

  -- Network handshakes use the pre-edge state. Apply their effects to the same
  -- next state as the bus access so simultaneous enqueue/dequeue preserves counts.
  procedure tick_network(
    variable s : inout state_t;
    constant old : in state_t;
    constant out_ready, in_valid, in_last, in_flit : in std_logic_vector
  ) is
    variable ep, prior : endpoint_t;
    variable incoming : flit_t;
  begin
    for e in s.endpoints'range loop
      ep := s.endpoints(e);
      prior := old.endpoints(e);
      if use_control(prior) then
        if out_ready(e) = '1' then
          ep.control_pending := false;
        end if;
      elsif prior.tx_available /= 0 then
        -- A waiting control reply may preempt only between data packets.
        ep.data_locked := not (out_ready(e) = '1' and prior.tx_last(prior.tx_rd) = '1');
        if out_ready(e) = '1' then
          ep.tx_rd := (ep.tx_rd + 1) mod SIZE;
          ep.tx_count := ep.tx_count - 1;
          ep.tx_available := ep.tx_available - 1;
        end if;
      end if;

      incoming := in_flit((e+1)*NOC_FLIT_WIDTH - 1 downto e*NOC_FLIT_WIDTH);
      if in_valid(e) = '1' and rx_ready(prior, '1', incoming, in_last(e)) then
        if is_query(prior, incoming, in_last(e)) then
          ep.control_pending := true;
          ep.control_flit := query_reply(incoming, prior.enabled);
        elsif prior.rx_discard then
          ep.rx_discard := in_last(e) = '0';
        elsif prior.rx_partial = SIZE - 1 and in_last(e) = '0' then
          -- Roll back only the incomplete packet and drain through LAST.
          ep.rx_wr := (ep.rx_wr + SIZE - prior.rx_partial) mod SIZE;
          ep.rx_count := ep.rx_count - prior.rx_partial;
          ep.rx_partial := 0;
          ep.rx_discard := true;
        else
          ep.rx_data(ep.rx_wr) := incoming;
          ep.rx_last(ep.rx_wr) := in_last(e);
          ep.rx_wr := (ep.rx_wr + 1) mod SIZE;
          ep.rx_count := ep.rx_count + 1;
          ep.rx_partial := ep.rx_partial + 1;
          if in_last(e) = '1' then
            ep.rx_available := ep.rx_available + ep.rx_partial;
            ep.rx_partial := 0;
          end if;
        end if;
      end if;
      s.endpoints(e) := ep;
    end loop;
  end procedure;

  function reset_state return state_t is
    variable s : state_t;
  begin
    s.endpoints := (others => EMPTY_ENDPOINT);
    s.aw_active := 0;
    s.aw_address := word(0);
    s.aw_count := 0;
    s.aw_left := 0;
    s.aw_size := 0;
    s.aw_burst := 0;
    s.aw_ident := 0;
    s.aw_error := 0;
    s.aw_bad := 0;
    s.w_pending := 0;
    s.w_value := word(0);
    s.w_mask := 0;
    s.w_last := 0;
    s.b_pending := 0;
    s.b_ident := 0;
    s.b_error := 0;
    s.ar_active := 0;
    s.ar_address := word(0);
    s.ar_count := 0;
    s.ar_left := 0;
    s.ar_size := 0;
    s.ar_burst := 0;
    s.ar_ident := 0;
    s.ar_bad := 0;
    s.r_pending := 0;
    s.r_value := word(0);
    s.r_ident := 0;
    s.r_error := 0;
    s.r_last := 0;
    return s;
  end function;

  signal q, next_state : state_t := reset_state;
begin

  -- Validate the complete MPI register window.
  assert BASE_ADDR(1 downto 0) = "00"
    report "BASE_ADDR must be word aligned" severity failure;
  assert BASE_ADDR <= unsigned'(x"FFFFFFFF") - word(WINDOW_SIZE - 1)
    report "MPI register window exceeds the address space" severity failure;
  assert ID_WIDTH >= 1 and ID_WIDTH <= 16
    report "ID_WIDTH must be between 1 and 16" severity failure;
  assert N <= 127
    report "N must be between 1 and 127" severity failure;
  assert SIZE >= 1
    report "SIZE must be positive" severity failure;
  assert NOC_FLIT_WIDTH >= 32
    report "NOC_FLIT_WIDTH must be at least 32" severity failure;

  -- Expose only committed packets. Keep the selected flit stable until READY.
  network_outputs : process(all)
  begin
    noc_out_flit <= (others => '0');
    noc_out_last <= (others => '0');
    noc_out_valid <= (others => '0');
    noc_in_ready <= (others => '0');
    if aresetn = '1' then
      for e in q.endpoints'range loop
        noc_in_ready(e) <= bit_out(boolean'pos(rx_ready(q.endpoints(e), noc_in_valid(e),
            noc_in_flit((e+1)*NOC_FLIT_WIDTH - 1 downto e*NOC_FLIT_WIDTH), noc_in_last(e))));
        if use_control(q.endpoints(e)) then
          noc_out_flit((e+1)*NOC_FLIT_WIDTH - 1 downto e*NOC_FLIT_WIDTH) <= q.endpoints(e).control_flit;
          noc_out_last(e) <= '1';
          noc_out_valid(e) <= '1';
        elsif q.endpoints(e).tx_available /= 0 then
          noc_out_flit((e+1)*NOC_FLIT_WIDTH - 1 downto e*NOC_FLIT_WIDTH) <=
            q.endpoints(e).tx_data(q.endpoints(e).tx_rd);
          noc_out_last(e) <= q.endpoints(e).tx_last(q.endpoints(e).tx_rd);
          noc_out_valid(e) <= '1';
        end if;
      end loop;
    end if;
  end process;

  -- Drive bus and interrupt outputs and compute the next state from the current clock cycle.
  next_logic : process(all)
    variable s          : state_t;
    variable res        : result_t;
    variable expected   : integer;
    variable mask       : integer;
    variable p_aresetn  : integer;
    variable p_irq      : integer;
    variable p_awid     : integer;
    variable p_awaddr   : word_t;
    variable p_awlen    : integer;
    variable p_awsize   : integer;
    variable p_awburst  : integer;
    variable p_awlock   : integer;
    variable p_awcache  : integer;
    variable p_awprot   : integer;
    variable p_awqos    : integer;
    variable p_awregion : integer;
    variable p_awvalid  : integer;
    variable p_awready  : integer;
    variable p_wdata    : word_t;
    variable p_wstrb    : integer;
    variable p_wlast    : integer;
    variable p_wvalid   : integer;
    variable p_wready   : integer;
    variable p_bid      : integer;
    variable p_bresp    : integer;
    variable p_bvalid   : integer;
    variable p_bready   : integer;
    variable p_arid     : integer;
    variable p_araddr   : word_t;
    variable p_arlen    : integer;
    variable p_arsize   : integer;
    variable p_arburst  : integer;
    variable p_arlock   : integer;
    variable p_arcache  : integer;
    variable p_arprot   : integer;
    variable p_arqos    : integer;
    variable p_arregion : integer;
    variable p_arvalid  : integer;
    variable p_arready  : integer;
    variable p_rid      : integer;
    variable p_rdata    : word_t;
    variable p_rresp    : integer;
    variable p_rlast    : integer;
    variable p_rvalid   : integer;
    variable p_rready   : integer;
  begin
    p_aresetn  := bit_in(aresetn);
    p_irq      := 0;
    p_awid     := to_integer(unsigned(awid));
    p_awaddr   := unsigned(awaddr);
    p_awlen    := to_integer(unsigned(awlen));
    p_awsize   := to_integer(unsigned(awsize));
    p_awburst  := to_integer(unsigned(awburst));
    p_awlock   := bit_in(awlock);
    p_awcache  := to_integer(unsigned(awcache));
    p_awprot   := to_integer(unsigned(awprot));
    p_awqos    := to_integer(unsigned(awqos));
    p_awregion := to_integer(unsigned(awregion));
    p_awvalid  := bit_in(awvalid);
    p_awready  := 0;
    p_wdata    := unsigned(wdata);
    p_wstrb    := to_integer(unsigned(wstrb));
    p_wlast    := bit_in(wlast);
    p_wvalid   := bit_in(wvalid);
    p_wready   := 0;
    p_bid      := 0;
    p_bresp    := 0;
    p_bvalid   := 0;
    p_bready   := bit_in(bready);
    p_arid     := to_integer(unsigned(arid));
    p_araddr   := unsigned(araddr);
    p_arlen    := to_integer(unsigned(arlen));
    p_arsize   := to_integer(unsigned(arsize));
    p_arburst  := to_integer(unsigned(arburst));
    p_arlock   := bit_in(arlock);
    p_arcache  := to_integer(unsigned(arcache));
    p_arprot   := to_integer(unsigned(arprot));
    p_arqos    := to_integer(unsigned(arqos));
    p_arregion := to_integer(unsigned(arregion));
    p_arvalid  := bit_in(arvalid);
    p_arready  := 0;
    p_rid      := 0;
    p_rdata    := word(0);
    p_rresp    := 0;
    p_rlast    := 0;
    p_rvalid   := 0;
    p_rready   := bit_in(rready);
    s          := q;
    res.data   := word(0);
    res.err    := RESP_OKAY;
    if (p_aresetn = 0) then
      s := reset_state;
    else
      p_irq := boolean'pos(irq_active(s));

      -- Independent address and data buffers feed a register port that gives writes priority.
      -- The model accepts cache, protection, QoS, and region attributes as sideband inputs.
      if ((s.aw_active = 0) and (s.b_pending = 0)) then
        p_awready := 1;
      end if;
      if ((s.w_pending = 0) and (s.b_pending = 0)) then
        p_wready := 1;
      end if;
      if ((s.ar_active = 0) and (s.r_pending = 0)) then
        p_arready := 1;
      end if;

      -- Hold B and R responses until their respective handshakes.
      p_bvalid := s.b_pending;
      p_bid    := s.b_ident;
      p_bresp  := s.b_error;
      p_rvalid := s.r_pending;
      p_rid    := s.r_ident;
      p_rdata  := s.r_value;
      p_rresp  := s.r_error;
      p_rlast  := s.r_last;
      if ((p_bvalid = 1) and (p_bready = 1)) then
        s.b_pending := 0;
      end if;
      if ((p_rvalid = 1) and (p_rready = 1)) then
        s.r_pending := 0;
      end if;

      -- Capture independent AW, W, and AR handshakes.
      if ((p_awready = 1) and (p_awvalid = 1)) then
        s.aw_active  := 1;
        s.aw_address := p_awaddr;
        s.aw_count   := (p_awlen + 1);
        s.aw_left    := s.aw_count;
        s.aw_size    := p_awsize;
        s.aw_burst   := p_awburst;
        s.aw_ident   := p_awid;
        s.aw_error   := RESP_OKAY;
        s.aw_bad     := 0;
        if (not burst_ok(p_awaddr, s.aw_count, p_awsize, p_awburst, p_awlock)) then
          s.aw_bad   := 1;
          s.aw_error := RESP_SLVERR;
        end if;
      end if;
      if ((p_wready = 1) and (p_wvalid = 1)) then
        s.w_pending := 1;
        s.w_value   := p_wdata;
        s.w_mask    := p_wstrb;
        s.w_last    := p_wlast;
      end if;
      if ((p_arready = 1) and (p_arvalid = 1)) then
        s.ar_active  := 1;
        s.ar_address := p_araddr;
        s.ar_count   := (p_arlen + 1);
        s.ar_left    := s.ar_count;
        s.ar_size    := p_arsize;
        s.ar_burst   := p_arburst;
        s.ar_ident   := p_arid;
        s.ar_bad     := 0;
        if (not burst_ok(p_araddr, s.ar_count, p_arsize, p_arburst, p_arlock)) then
          s.ar_bad := 1;
        end if;
      end if;

      -- Service one write beat, checking WLAST and byte strobes before register access.
      if ((s.aw_active = 1) and (s.w_pending = 1)) then
        expected := 0;
        if (s.aw_left = 1) then
          expected := 1;
        end if;
        mask := lanes(s.aw_address, s.aw_size);
        if ((s.w_last /= expected) or (iand(s.w_mask, (15 - mask)) /= 0)) then
          if (s.aw_error < RESP_SLVERR) then
            s.aw_error := RESP_SLVERR;
          end if;
        else
          if (s.aw_bad = 0) then
            access_reg(s, s.aw_address, 1, s.w_value, s.w_mask, res);
            if (res.err > s.aw_error) then
              s.aw_error := res.err;
            end if;
          end if;
        end if;
        s.w_pending := 0;
        s.aw_left   := (s.aw_left - 1);
        if ((expected = 1) or (s.w_last = 1)) then
          s.b_pending := 1;
          s.b_ident   := s.aw_ident;
          s.b_error   := s.aw_error;
          s.aw_active := 0;
        else
          s.aw_address := burst_next(s.aw_address, s.aw_count, s.aw_size, s.aw_burst);
        end if;
      else
        -- Fill a free R response slot when the register port is available.
        if ((s.ar_active = 1) and (s.r_pending = 0)) then
          s.r_value := word(0);
          s.r_error := RESP_SLVERR;
          if (s.ar_bad = 0) then
            access_reg(s, s.ar_address, 0, word(0), lanes(s.ar_address, s.ar_size), res);
            s.r_value := res.data;
            s.r_error := res.err;
          end if;
          s.r_ident   := s.ar_ident;
          s.r_pending := 1;
          s.r_last    := 0;
          s.ar_left   := (s.ar_left - 1);
          if (s.ar_left = 0) then
            s.r_last    := 1;
            s.ar_active := 0;
          else
            s.ar_address := burst_next(s.ar_address, s.ar_count, s.ar_size, s.ar_burst);
          end if;
        end if;
      end if;

      -- Advance all NoC interfaces after the bus access.
      tick_network(s, q, noc_out_ready, noc_in_valid, noc_in_last, noc_in_flit);
    end if;

    -- Publish the updated state and interface outputs.
    next_state <= s;
    irq        <= bit_out(p_irq);
    awready    <= bit_out(p_awready);
    wready     <= bit_out(p_wready);
    bid        <= std_logic_vector(to_unsigned(p_bid, ID_WIDTH));
    bresp      <= std_logic_vector(to_unsigned(p_bresp, 2));
    bvalid     <= bit_out(p_bvalid);
    arready    <= bit_out(p_arready);
    rid        <= std_logic_vector(to_unsigned(p_rid, ID_WIDTH));
    rdata      <= std_logic_vector(p_rdata);
    rresp      <= std_logic_vector(to_unsigned(p_rresp, 2));
    rlast      <= bit_out(p_rlast);
    rvalid     <= bit_out(p_rvalid);
  end process;

  -- Commit the next state on the clock edge and apply the interface reset.
  registers : process(aclk, aresetn)
  begin
    if aresetn = '0' then
      q <= reset_state;
    elsif rising_edge(aclk) then
      q <= next_state;
    end if;
  end process;
end architecture;
