-- Cycle-based MPI packet endpoint model for AHB4.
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

entity peripheral_mpi_ahb4 is
  generic (
    N              : positive := 1;
    SIZE           : positive := 16;
    NOC_FLIT_WIDTH : positive := 32;
    BASE_ADDR     : unsigned(31 downto 0) := x"00000000"
  );
  port (
    hclk      : in  std_logic;
    hresetn   : in  std_logic;

    -- Level interrupt while a completed receive packet is available.
    irq       : out std_logic;

    -- AHB4 address and control phase.
    hsel      : in  std_logic;
    haddr     : in  std_logic_vector(31 downto 0);
    htrans    : in  std_logic_vector(1 downto 0);
    hwrite    : in  std_logic;
    hsize     : in  std_logic_vector(2 downto 0);
    hburst    : in  std_logic_vector(2 downto 0);
    hprot     : in  std_logic_vector(3 downto 0);
    hmastlock : in  std_logic;

    -- AHB4 data phase and response.
    hwdata    : in  std_logic_vector(31 downto 0);
    hready    : in  std_logic;
    hrdata    : out std_logic_vector(31 downto 0);
    hreadyout : out std_logic;
    hresp     : out std_logic;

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

architecture rtl of peripheral_mpi_ahb4 is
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
    -- Saved AHB4 address phase and error response state.
    pending     : integer;
    address     : word_t;
    wr          : integer;
    size        : integer;
    error_phase : integer;
  end record;

  type result_t is record
    data : word_t;
    err  : integer;
  end record;

  constant HTRANS_NONSEQ  : integer := 2;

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
    s.pending := 0;
    s.address := word(0);
    s.wr := 0;
    s.size := 0;
    s.error_phase := 0;
    return s;
  end function;

  signal q, next_state : state_t := reset_state;
begin

  -- Validate the complete MPI register window.
  assert BASE_ADDR(1 downto 0) = "00"
    report "BASE_ADDR must be word aligned" severity failure;
  assert BASE_ADDR <= unsigned'(x"FFFFFFFF") - word(WINDOW_SIZE - 1)
    report "MPI register window exceeds the address space" severity failure;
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
    if hresetn = '1' then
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
    variable s           : state_t;
    variable res         : result_t;
    variable trial       : state_t;
    variable mask        : integer;
    variable p_hresetn   : integer;
    variable p_irq       : integer;
    variable p_hsel      : integer;
    variable p_haddr     : word_t;
    variable p_htrans    : integer;
    variable p_hwrite    : integer;
    variable p_hsize     : integer;
    variable p_hburst    : integer;
    variable p_hprot     : integer;
    variable p_hmastlock : integer;
    variable p_hwdata    : word_t;
    variable p_hready    : integer;
    variable p_hrdata    : word_t;
    variable p_hreadyout : integer;
    variable p_hresp     : integer;
  begin
    p_hresetn   := bit_in(hresetn);
    p_irq       := 0;
    p_hsel      := bit_in(hsel);
    p_haddr     := unsigned(haddr);
    p_htrans    := to_integer(unsigned(htrans));
    p_hwrite    := bit_in(hwrite);
    p_hsize     := to_integer(unsigned(hsize));
    p_hburst    := to_integer(unsigned(hburst));
    p_hprot     := to_integer(unsigned(hprot));
    p_hmastlock := bit_in(hmastlock);
    p_hwdata    := unsigned(hwdata);
    p_hready    := bit_in(hready);
    p_hrdata    := word(0);
    p_hreadyout := 0;
    p_hresp     := 0;
    s           := q;
    res.data    := word(0);
    res.err     := RESP_OKAY;
    if (p_hresetn = 0) then
      s := reset_state;
    else
      p_irq := boolean'pos(irq_active(s));

      -- The address phase is pipelined; write data belongs to the saved address phase.
      -- The master generates burst addresses; protection and lock arbitration are external.
      p_hreadyout := 1;
      if (s.pending = 1) then
        -- Complete the second cycle of the AHB4 error response.
        if (s.error_phase = 1) then
          p_hresp := 1;
          if (p_hready = 1) then
            s.pending     := 0;
            s.error_phase := 0;
          end if;
        else
          -- Stage register side effects until HREADY completes the data phase.
          trial    := s;
          mask     := lanes(s.address, s.size);
          res.err  := RESP_SLVERR;
          res.data := word(0);
          if (mask /= 0) then
            access_reg(trial, s.address, s.wr, p_hwdata, mask, res);
          end if;
          if (res.err /= RESP_OKAY) then
            p_hresp       := 1;
            p_hreadyout   := 0;
            s.error_phase := 1;
          else
            p_hrdata := res.data;
            if (p_hready = 1) then
              s         := trial;
              s.pending := 0;
            end if;
          end if;
        end if;
      end if;

      -- Capture the next selected NONSEQ or SEQ address phase.
      if ((p_hready = 1) and (p_hreadyout = 1) and (p_hsel = 1) and (p_htrans >= HTRANS_NONSEQ)) then
        s.pending     := 1;
        s.address     := p_haddr;
        s.wr          := p_hwrite;
        s.size        := p_hsize;
        s.error_phase := 0;
      end if;

      -- Advance all NoC interfaces after the bus access.
      tick_network(s, q, noc_out_ready, noc_in_valid, noc_in_last, noc_in_flit);
    end if;

    -- Publish the updated state and interface outputs.
    next_state <= s;
    irq        <= bit_out(p_irq);
    hrdata     <= std_logic_vector(p_hrdata);
    hreadyout  <= bit_out(p_hreadyout);
    hresp      <= bit_out(p_hresp);
  end process;

  -- Commit the next state on the clock edge and apply the interface reset.
  registers : process(hclk, hresetn)
  begin
    if hresetn = '0' then
      q <= reset_state;
    elsif rising_edge(hclk) then
      q <= next_state;
    end if;
  end process;
end architecture;
