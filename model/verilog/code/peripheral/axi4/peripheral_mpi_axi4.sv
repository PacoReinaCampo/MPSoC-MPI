// Cycle-based MPI packet endpoint model for AXI4.
// Port zero uses the least significant part of each NoC vector.
// Each transfer uses VALID/READY. LAST terminates a packet.
// SIZE is the usable capacity in flits of each transmit and receive FIFO.
// The bus accesses the low 32 bits of each NoC flit. Transmit writes zero-extend.
// The discovery register returns N. STATUS bits 0 and 1 report receive and transmit availability.
// Writing the low byte of STATUS enables the endpoint in discovery replies.
// An invalid transmit length or insufficient capacity returns a bus error.

module peripheral_mpi_axi4 #(
  // Endpoint count and packet storage dimensions.
  parameter int          N              = 1,
  parameter int          SIZE           = 16,
  parameter int          NOC_FLIT_WIDTH = 32,
  parameter int          ID_WIDTH       = 4,
  parameter logic [31:0] BASE_ADDR      = 32'h00000000
) (
  // AXI4 clock and bus interface signals.
  input logic aclk,
  input logic aresetn,

  // Level interrupt while a completed receive packet is available.
  output logic irq,

  // AXI4 write address channel (AW).
  input  logic [ID_WIDTH - 1:0] awid,
  input  logic [          31:0] awaddr,
  input  logic [           7:0] awlen,
  input  logic [           2:0] awsize,
  input  logic [           1:0] awburst,
  input  logic                  awlock,
  input  logic [           3:0] awcache,
  input  logic [           2:0] awprot,
  input  logic [           3:0] awqos,
  input  logic [           3:0] awregion,
  input  logic                  awvalid,
  output logic                  awready,

  // AXI4 write data channel (W).
  input  logic [31:0] wdata,
  input  logic [ 3:0] wstrb,
  input  logic        wlast,
  input  logic        wvalid,
  output logic        wready,

  // AXI4 write response channel (B).
  output logic [ID_WIDTH - 1:0] bid,
  output logic [           1:0] bresp,
  output logic                  bvalid,
  input  logic                  bready,

  // AXI4 read address channel (AR).
  input  logic [ID_WIDTH - 1:0] arid,
  input  logic [          31:0] araddr,
  input  logic [           7:0] arlen,
  input  logic [           2:0] arsize,
  input  logic [           1:0] arburst,
  input  logic                  arlock,
  input  logic [           3:0] arcache,
  input  logic [           2:0] arprot,
  input  logic [           3:0] arqos,
  input  logic [           3:0] arregion,
  input  logic                  arvalid,
  output logic                  arready,

  // AXI4 read data channel (R).
  output logic [ID_WIDTH - 1:0] rid,
  output logic [          31:0] rdata,
  output logic [           1:0] rresp,
  output logic                  rlast,
  output logic                  rvalid,
  input  logic                  rready,

  // NoC packet interfaces.
  output logic [N * NOC_FLIT_WIDTH - 1:0] noc_out_flit,
  output logic [                 N - 1:0] noc_out_last,
  output logic [                 N - 1:0] noc_out_valid,
  input  logic [                 N - 1:0] noc_out_ready,
  input  logic [N * NOC_FLIT_WIDTH - 1:0] noc_in_flit,
  input  logic [                 N - 1:0] noc_in_last,
  input  logic [                 N - 1:0] noc_in_valid,
  output logic [                 N - 1:0] noc_in_ready
);
  // Byte spacing of endpoint windows, register offsets and response codes.
  localparam int ENDPOINT_STRIDE = 8192;
  localparam int WINDOW_SIZE = N * ENDPOINT_STRIDE + 8;
  localparam int REG_DATA = 0;
  localparam int REG_STATUS = 4;
  localparam int RESP_OKAY = 0;
  localparam int RESP_SLVERR = 2;
  localparam int RESP_DECERR = 3;
  localparam int AXI_FIXED = 0;
  localparam int AXI_INCR = 1;
  localparam int AXI_WRAP = 2;

  // Unsigned 32-bit bus payload.
  typedef logic [31:0] word_t;

  // Transmit and receive storage, queue positions and discovery state for one endpoint.
  typedef struct packed {
    // Packet payloads, boundary bits and occupancy counters.
    logic [SIZE-1:0][NOC_FLIT_WIDTH-1:0] tx_data;
    logic [SIZE-1:0][NOC_FLIT_WIDTH-1:0] rx_data;
    logic [SIZE-1:0] tx_last;
    logic [SIZE-1:0] rx_last;
    int tx_rd;
    int tx_wr;
    int tx_count;
    int tx_available;
    int tx_left;
    int tx_length;
    int rx_rd;
    int rx_wr;
    int rx_count;
    int rx_available;
    int rx_partial;
    int rx_remaining;
    logic rx_discard;
    logic enabled;
    logic data_locked;
    logic control_pending;
    logic [NOC_FLIT_WIDTH-1:0] control_flit;
  } endpoint_t;

  // Transaction state retained between clock edges.
  typedef struct packed {
    // Separate packet state for each independently addressed endpoint.
    endpoint_t [N-1:0] endpoints;
    // Transaction state for the bus interface.
    // AXI4 write burst address, beat counters, ID, and accumulated response.
    logic signed [31:0] aw_active;
    word_t aw_address;
    logic signed [31:0] aw_count;
    logic signed [31:0] aw_left;
    logic signed [31:0] aw_size;
    logic signed [31:0] aw_burst;
    logic signed [31:0] aw_ident;
    logic signed [31:0] aw_error;
    logic signed [31:0] aw_bad;

    // Buffered AXI4 write-data beat and byte strobes.
    logic signed [31:0] w_pending;
    word_t w_value;
    logic signed [31:0] w_mask;
    logic signed [31:0] w_last;

    // Buffered AXI4 write response.
    logic signed [31:0] b_pending;
    logic signed [31:0] b_ident;
    logic signed [31:0] b_error;

    // AXI4 read burst address, beat counters, and ID.
    logic signed [31:0] ar_active;
    word_t ar_address;
    logic signed [31:0] ar_count;
    logic signed [31:0] ar_left;
    logic signed [31:0] ar_size;
    logic signed [31:0] ar_burst;
    logic signed [31:0] ar_ident;
    logic signed [31:0] ar_bad;

    // Buffered AXI4 read response beat.
    logic signed [31:0] r_pending;
    word_t r_value;
    logic signed [31:0] r_ident;
    logic signed [31:0] r_error;
    logic signed [31:0] r_last;
  } state_t;

  // Returned data and completion code for a bus access.
  typedef struct packed {
    // Read payload and error status returned together.
    word_t data;
    int err;
  } result_t;

  // Current and next transaction state for the clocked update.
  state_t q;
  state_t next_state;

  // Represent the integer as a 32-bit bus word.
  function automatic word_t word(input int n  /* Integer value to convert. */);
    return word_t'(n);
  endfunction

  // Shift within the 32-bit word, discarding bits above bit 31.
  function automatic word_t shl(input word_t v,  // Input word.
                                input int n  /* Shift distance in bits. */);
    return v << n;
  endfunction

  // Construct a one-hot mask from the bit position.
  function automatic int pow2(input int n  /* Zero-based bit position. */);
    return 32'd1 << n;
  endfunction

  // Right-align a field and mask away higher bits.
  function automatic int field(input word_t v,  // Input word.
                               input int lo,  // Least significant bit to extract.
                               input int width  /* Number of bits to extract. */);
    return int'((v >> lo) & ((32'h1 << width) - 1));
  endfunction

  // Extract one bit as an integer.
  function automatic int bitval(input int n,  // Operand value.
                                input int k  /* Bit position to test. */);
    return (n >> k) & 1;
  endfunction

  // Test whether the selected mask bit is set.
  function automatic bit has(input int n,  // Operand value.
                             input int k  /* Bit position to test. */);
    return bitval(n, k) == 1;
  endfunction

  // Expand each byte enable into eight adjacent mask bits.
  function automatic word_t byte_mask(input int m  /* One enable bit per byte lane. */);
    // Accumulate the selected byte mask.
    word_t v;
    v = word(0);
    for (int k = 0; k < 4; k++) begin
      if (has(m, k)) begin
        v = (v | shl(word(255), (8 * k)));
      end
    end
    return v;
  endfunction

  // Intersect the two integer bit masks.
  function automatic int iand(input int a,  // First mask operand.
                              input int b  /* Second mask operand. */);
    return a & b;
  endfunction

  // Decode byte enables and reject misaligned transfers.
  function automatic int lanes(input word_t addr,  // Address of the transfer.
                               input int size  /* Encoded transfer size. */);
    // Byte lane offset and transfer length.
    int lo;
    int n;
    if (((size < 0) || (size > 2))) begin
      return 0;
    end
    lo = field(addr, 0, 2);
    n  = pow2(size);
    if ((iand(lo, (n - 1)) != 0)) begin
      return 0;
    end
    return ((pow2(n) - 1) * pow2(lo));
  endfunction

  // Check the requested burst type, size and addressing constraints.
  function automatic bit burst_ok(input word_t addr,  // Address of the transfer.
                                  input int count,  // Number of beats.
                                  input int size,  // Encoded transfer size.
                                  input int burst,  // Burst addressing mode.
                                  input int lock_bit  /* Exclusive access indicator. */);
    // Bytes per beat and boundary information for this burst.
    int step;
    int low;
    if (((lanes(addr, size) == 0) || (lock_bit != 0) || (burst > 2))) begin
      return 1'b0;
    end
    step = pow2(size);
    low  = field(addr, 0, 12);
    if ((burst == AXI_FIXED)) begin
      return ((count <= 16) && ((low + step) <= 4096));
    end
    if ((burst == AXI_INCR)) begin
      return ((low + (count * step)) <= 4096);
    end
    return ((count == 2) || (count == 4) || (count == 8) || (count == 16));
  endfunction

  // Compute the next beat address, including wraparound.
  function automatic word_t burst_next(input word_t addr,  // Address of the transfer.
                                       input int count,  // Number of beats.
                                       input int size,  // Encoded transfer size.
                                       input int burst  /* Burst addressing mode. */);
    // Bytes per beat and boundary information for this burst.
    int step;
    int span;
    if (((burst == AXI_FIXED) || (size > 2))) begin
      return addr;
    end
    step = pow2(size);
    span = (count * step);
    if (((burst == AXI_WRAP) && (span > 0))) begin
      if ((iand(field(addr, 0, 12), (span - 1)) == (span - step))) begin
        return (addr - word((span - step)));
      end
    end
    return (addr + word(step));
  endfunction

  // The discovery word is at BASE_ADDR. Endpoint e begins at BASE_ADDR + 0x2000*(e+1).
  // Each endpoint has DATA at +0 and STATUS/ENABLE at +4.
  function automatic int decode(input word_t addr  /* Byte address to decode. */);
    // Unsigned displacement from the start of the address window.
    word_t delta;
    int    offset;
    int    reg_addr;
    delta = addr - BASE_ADDR;
    if (delta >= word(WINDOW_SIZE)) return -1;
    offset = int'(delta & 32'hFFFFFFFC);
    if (offset == 0) return 0;
    reg_addr = offset % ENDPOINT_STRIDE;
    if (offset >= ENDPOINT_STRIDE && (reg_addr == REG_DATA || reg_addr == REG_STATUS)) return offset;
    return -1;
  endfunction

  // Check all endpoints for complete packets pending software service.
  function automatic bit irq_active(input state_t s  /* Snapshot of all endpoint queues. */);
    for (int e = 0; e < N; e++) begin
      if (s.endpoints[e].rx_available != 0) return 1;
    end
    return 0;
  endfunction

  // Allow control replies only at packet boundaries.
  function automatic bit use_control(input endpoint_t ep  /* Transmit state and pending control reply. */);
    return ep.control_pending && !ep.data_locked;
  endfunction

  // Count queued flits through the first end-of-packet marker.
  function automatic int rx_packet_length(input endpoint_t ep  /* Receive queue to search. */);
    // Loop counters for memory initialization and access.
    int i;
    i = ep.rx_rd;
    for (int length = 1; length <= SIZE; length++) begin
      if (length > ep.rx_available) return 0;
      if (ep.rx_last[i]) return length;
      i = (i + 1) % SIZE;
    end
    return 0;
  endfunction

  // Write a packet as its length followed by the payload words. Reserve its full
  // space at the length write and publish it to the NoC only after the final word.
  // Read DATA first for the length (zero if empty), then once per payload word.
  task automatic access_reg(inout state_t s,  // Working transaction state.
                            input word_t addr,  // Address of the transfer.
                            input int wr,  // Write request flag.
                            input word_t data,  // Transfer payload.
                            input int mask,  // Enabled byte lanes.
                            output result_t result  /* Returned data and completion code. */);
    // Decoded address and temporary register access values.
    int        offset;
    int        index;
    int        reg_addr;
    int        size_read;
    endpoint_t ep;
    result = '{data: '0, err: RESP_OKAY};
    offset = decode(addr);
    if (offset < 0) begin
      result.err = RESP_DECERR;
      return;
    end
    if (offset == 0) begin
      if (wr == 0) begin
        result.data = word(N) & byte_mask(mask);
      end else if (mask != 0) begin
        result.err = RESP_SLVERR;
      end
      return;
    end

    index    = offset / ENDPOINT_STRIDE - 1;
    reg_addr = offset % ENDPOINT_STRIDE;
    ep       = s.endpoints[index];
    if (reg_addr == REG_STATUS) begin
      if (wr == 0) begin
        result.data[0] = ep.rx_available != 0;
        result.data[1] = ep.control_pending || ep.tx_available != 0;
        result.data &= byte_mask(mask);
      end else if ((mask & 1) != 0) begin
        ep.enabled = 1;
      end
    end else if (wr != 0 && mask == 0) begin
      return;
    end else if (mask != 15) begin
      result.err = RESP_SLVERR;
    end else if (wr != 0) begin
      if (ep.tx_left == 0) begin
        if (data == 0 || data > word(SIZE - ep.tx_count)) begin
          result.err = RESP_SLVERR;
        end else begin
          ep.tx_length = int'(data);
          ep.tx_left   = ep.tx_length;
        end
      end else begin
        for (int slot = 0; slot < SIZE; slot++) begin
          if (slot == ep.tx_wr) begin
            ep.tx_data[slot] = NOC_FLIT_WIDTH'(data);
            ep.tx_last[slot] = ep.tx_left == 1;
          end
        end
        ep.tx_wr = (ep.tx_wr + 1) % SIZE;
        ep.tx_count++;
        ep.tx_left--;
        if (ep.tx_left == 0) ep.tx_available += ep.tx_length;
      end
    end else if (ep.rx_remaining == 0) begin
      size_read       = rx_packet_length(ep);
      result.data     = word(size_read);
      ep.rx_remaining = size_read;
    end else begin
      result.data = word_t'(ep.rx_data[ep.rx_rd]);
      ep.rx_rd    = (ep.rx_rd + 1) % SIZE;
      ep.rx_count--;
      ep.rx_available--;
      ep.rx_remaining--;
    end
    s.endpoints[index] = ep;
  endtask

  // A single-flit discovery request is reserved on each endpoint. Return the
  // enabled bit, swap the five-bit node IDs, and set the response bit.
  function automatic bit is_query(input endpoint_t ep,  // Receive queue snapshot.
                                  input logic [NOC_FLIT_WIDTH-1:0] flit,  // Incoming network word.
                                  input logic last  /* End-of-packet marker. */);
    return ep.rx_partial == 0 && !ep.rx_discard && last && flit[26:24] == 3'b111 && !flit[0];
  endfunction

  // Swap the source and destination and return the enable status.
  function automatic logic [NOC_FLIT_WIDTH-1:0] query_reply(
    input logic [NOC_FLIT_WIDTH-1:0] flit,  // Incoming network word.
    input bit enabled  /* Advertised endpoint status. */);
    // Build the discovery reply from the incoming flit.
    logic [NOC_FLIT_WIDTH-1:0] reply;
    reply        = flit;
    reply[31:27] = flit[23:19];
    reply[23:19] = flit[31:27];
    reply[1:0]   = {enabled, 1'b1};
    return reply;
  endfunction

  // Account for control replies and discarded packets when applying backpressure.
  function automatic bit rx_ready(input endpoint_t ep,  // Receive queue snapshot.
                                  input bit valid,  // Incoming flit validity.
                                  input logic [NOC_FLIT_WIDTH-1:0] flit,  // Incoming network word.
                                  input bit last  /* End-of-packet marker. */);
    if (valid && is_query(ep, flit, last)) return !ep.control_pending;
    return ep.rx_discard || ep.rx_count < SIZE;
  endfunction

  // Network handshakes use the pre-edge state. Apply their effects to the same
  // next state as the bus access so simultaneous enqueue/dequeue preserves counts.
  task automatic tick_network(inout state_t s,  // Working transaction state.
                              input state_t old  /* State sampled before the current edge. */);
    // Working endpoint state for this operation.
    endpoint_t                      ep;
    endpoint_t                      prior;
    logic      [NOC_FLIT_WIDTH-1:0] incoming;
    for (int e = 0; e < N; e++) begin
      ep    = s.endpoints[e];
      prior = old.endpoints[e];
      if (use_control(prior)) begin
        if (noc_out_ready[e]) ep.control_pending = 0;
      end else if (prior.tx_available != 0) begin
        // A waiting control reply may preempt only between data packets.
        ep.data_locked = !(noc_out_ready[e] && prior.tx_last[prior.tx_rd]);
        if (noc_out_ready[e]) begin
          ep.tx_rd = (ep.tx_rd + 1) % SIZE;
          ep.tx_count--;
          ep.tx_available--;
        end
      end

      incoming = noc_in_flit[e*NOC_FLIT_WIDTH+:NOC_FLIT_WIDTH];
      if (noc_in_valid[e] && rx_ready(prior, 1, incoming, noc_in_last[e])) begin
        if (is_query(prior, incoming, noc_in_last[e])) begin
          ep.control_pending = 1;
          ep.control_flit    = query_reply(incoming, prior.enabled);
        end else if (prior.rx_discard) begin
          ep.rx_discard = !noc_in_last[e];
        end else if (prior.rx_partial == SIZE - 1 && !noc_in_last[e]) begin
          // Roll back only the incomplete packet and drain through LAST.
          ep.rx_wr = (ep.rx_wr + SIZE - prior.rx_partial) % SIZE;
          ep.rx_count -= prior.rx_partial;
          ep.rx_partial = 0;
          ep.rx_discard = 1;
        end else begin
          for (int slot = 0; slot < SIZE; slot++) begin
            if (slot == ep.rx_wr) begin
              ep.rx_data[slot] = incoming;  // Preserve the full network width.
              ep.rx_last[slot] = noc_in_last[e];
            end
          end
          ep.rx_wr = (ep.rx_wr + 1) % SIZE;
          ep.rx_count++;
          ep.rx_partial++;
          if (noc_in_last[e]) begin
            ep.rx_available += ep.rx_partial;
            ep.rx_partial = 0;
          end
        end
      end
      s.endpoints[e] = ep;
    end
  endtask

  // Clear transaction state and buffered status on reset.
  function automatic state_t reset_state();
    return '0;
  endfunction

  // Validate the complete MPI register window.
  initial begin : p_check_parameters
    // Check word alignment before accepting traffic.
    a_word_alignment :
    assert (BASE_ADDR[1:0] == 2'b00)
    else $fatal(1, "BASE_ADDR must be word aligned");
    // Check window bounds before accepting traffic.
    a_window_bounds :
    assert (33'(BASE_ADDR) + 33'(WINDOW_SIZE) <= 33'h100000000)
    else $fatal(1, "MPI register window exceeds the address space");
    // Check ID width before accepting traffic.
    a_id_width :
    assert (ID_WIDTH >= 1 && ID_WIDTH <= 16)
    else $fatal(1, "ID_WIDTH must be between 1 and 16");
    // Check endpoint count before accepting traffic.
    a_endpoint_count :
    assert (N >= 1 && N <= 127)
    else $fatal(1, "N must be between 1 and 127");
    // Check FIFO depth before accepting traffic.
    a_fifo_depth :
    assert (SIZE >= 1)
    else $fatal(1, "SIZE must be positive");
    // Check flit width before accepting traffic.
    a_flit_width :
    assert (NOC_FLIT_WIDTH >= 32)
    else $fatal(1, "NOC_FLIT_WIDTH must be at least 32");
  end

  // Expose only committed packets. Keep the selected flit stable until READY.
  always_comb begin : p_drive_network
    noc_out_flit  = '0;
    noc_out_last  = '0;
    noc_out_valid = '0;
    noc_in_ready  = '0;
    if (aresetn == 1'b1) begin
      for (int e = 0; e < N; e++) begin
        noc_in_ready[e] =
          rx_ready(q.endpoints[e], noc_in_valid[e], noc_in_flit[e*NOC_FLIT_WIDTH+:NOC_FLIT_WIDTH], noc_in_last[e]);
        if (use_control(q.endpoints[e])) begin
          noc_out_flit[e*NOC_FLIT_WIDTH+:NOC_FLIT_WIDTH] = q.endpoints[e].control_flit;
          noc_out_last[e]                                = 1'b1;
          noc_out_valid[e]                               = 1'b1;
        end else if (q.endpoints[e].tx_available != 0) begin
          noc_out_flit[e*NOC_FLIT_WIDTH+:NOC_FLIT_WIDTH] = q.endpoints[e].tx_data[q.endpoints[e].tx_rd];
          noc_out_last[e]                                = q.endpoints[e].tx_last[q.endpoints[e].tx_rd];
          noc_out_valid[e]                               = 1'b1;
        end
      end
    end
  end

  // Drive bus and interrupt outputs and compute the next state from the current clock cycle.
  always_comb begin : p_next_logic
    // Working state and intermediate values for the current transaction.
    state_t  s;
    result_t res;
    int      expected;
    int      mask;
    int      p_aresetn;
    int      p_irq;
    int      p_awid;
    word_t   p_awaddr;
    int      p_awlen;
    int      p_awsize;
    int      p_awburst;
    int      p_awlock;
    int      p_awcache;
    int      p_awprot;
    int      p_awqos;
    int      p_awregion;
    int      p_awvalid;
    int      p_awready;
    word_t   p_wdata;
    int      p_wstrb;
    int      p_wlast;
    int      p_wvalid;
    int      p_wready;
    int      p_bid;
    int      p_bresp;
    int      p_bvalid;
    int      p_bready;
    int      p_arid;
    word_t   p_araddr;
    int      p_arlen;
    int      p_arsize;
    int      p_arburst;
    int      p_arlock;
    int      p_arcache;
    int      p_arprot;
    int      p_arqos;
    int      p_arregion;
    int      p_arvalid;
    int      p_arready;
    int      p_rid;
    word_t   p_rdata;
    int      p_rresp;
    int      p_rlast;
    int      p_rvalid;
    int      p_rready;

    p_aresetn  = int'(aresetn);
    p_irq      = 0;
    p_awid     = int'(awid);
    p_awaddr   = awaddr;
    p_awlen    = int'(awlen);
    p_awsize   = int'(awsize);
    p_awburst  = int'(awburst);
    p_awlock   = int'(awlock);
    p_awcache  = int'(awcache);
    p_awprot   = int'(awprot);
    p_awqos    = int'(awqos);
    p_awregion = int'(awregion);
    p_awvalid  = int'(awvalid);
    p_awready  = 0;
    p_wdata    = wdata;
    p_wstrb    = int'(wstrb);
    p_wlast    = int'(wlast);
    p_wvalid   = int'(wvalid);
    p_wready   = 0;
    p_bid      = 0;
    p_bresp    = 0;
    p_bvalid   = 0;
    p_bready   = int'(bready);
    p_arid     = int'(arid);
    p_araddr   = araddr;
    p_arlen    = int'(arlen);
    p_arsize   = int'(arsize);
    p_arburst  = int'(arburst);
    p_arlock   = int'(arlock);
    p_arcache  = int'(arcache);
    p_arprot   = int'(arprot);
    p_arqos    = int'(arqos);
    p_arregion = int'(arregion);
    p_arvalid  = int'(arvalid);
    p_arready  = 0;
    p_rid      = 0;
    p_rdata    = word(0);
    p_rresp    = 0;
    p_rlast    = 0;
    p_rvalid   = 0;
    p_rready   = int'(rready);
    s          = q;
    res.data   = word(0);
    res.err    = RESP_OKAY;
    if ((p_aresetn == 0)) begin
      s = reset_state();
    end else begin
      p_irq = int'(irq_active(s));

      // Independent address and data buffers feed a register port that gives writes priority.
      // The model accepts cache, protection, QoS, and region attributes as sideband inputs.
      if (((s.aw_active == 0) && (s.b_pending == 0))) begin
        p_awready = 1;
      end
      if (((s.w_pending == 0) && (s.b_pending == 0))) begin
        p_wready = 1;
      end
      if (((s.ar_active == 0) && (s.r_pending == 0))) begin
        p_arready = 1;
      end

      // Hold B and R responses until their respective handshakes.
      p_bvalid = s.b_pending;
      p_bid    = s.b_ident;
      p_bresp  = s.b_error;
      p_rvalid = s.r_pending;
      p_rid    = s.r_ident;
      p_rdata  = s.r_value;
      p_rresp  = s.r_error;
      p_rlast  = s.r_last;
      if (((p_bvalid == 1) && (p_bready == 1))) begin
        s.b_pending = 0;
      end
      if (((p_rvalid == 1) && (p_rready == 1))) begin
        s.r_pending = 0;
      end

      // Capture independent AW, W, and AR handshakes.
      if (((p_awready == 1) && (p_awvalid == 1))) begin
        s.aw_active  = 1;
        s.aw_address = p_awaddr;
        s.aw_count   = (p_awlen + 1);
        s.aw_left    = s.aw_count;
        s.aw_size    = p_awsize;
        s.aw_burst   = p_awburst;
        s.aw_ident   = p_awid;
        s.aw_error   = RESP_OKAY;
        s.aw_bad     = 0;
        if ((!burst_ok(p_awaddr, s.aw_count, p_awsize, p_awburst, p_awlock))) begin
          s.aw_bad   = 1;
          s.aw_error = RESP_SLVERR;
        end
      end
      if (((p_wready == 1) && (p_wvalid == 1))) begin
        s.w_pending = 1;
        s.w_value   = p_wdata;
        s.w_mask    = p_wstrb;
        s.w_last    = p_wlast;
      end
      if (((p_arready == 1) && (p_arvalid == 1))) begin
        s.ar_active  = 1;
        s.ar_address = p_araddr;
        s.ar_count   = (p_arlen + 1);
        s.ar_left    = s.ar_count;
        s.ar_size    = p_arsize;
        s.ar_burst   = p_arburst;
        s.ar_ident   = p_arid;
        s.ar_bad     = 0;
        if ((!burst_ok(p_araddr, s.ar_count, p_arsize, p_arburst, p_arlock))) begin
          s.ar_bad = 1;
        end
      end

      // Service one write beat, checking WLAST and byte strobes before register access.
      if (((s.aw_active == 1) && (s.w_pending == 1))) begin
        expected = 0;
        if ((s.aw_left == 1)) begin
          expected = 1;
        end
        mask = lanes(s.aw_address, s.aw_size);
        if (((s.w_last != expected) || (iand(s.w_mask, (15 - mask)) != 0))) begin
          if ((s.aw_error < RESP_SLVERR)) begin
            s.aw_error = RESP_SLVERR;
          end
        end else begin
          if ((s.aw_bad == 0)) begin
            access_reg(s, s.aw_address, 1, s.w_value, s.w_mask, res);
            if ((res.err > s.aw_error)) begin
              s.aw_error = res.err;
            end
          end
        end
        s.w_pending = 0;
        s.aw_left   = (s.aw_left - 1);
        if (((expected == 1) || (s.w_last == 1))) begin
          s.b_pending = 1;
          s.b_ident   = s.aw_ident;
          s.b_error   = s.aw_error;
          s.aw_active = 0;
        end else begin
          s.aw_address = burst_next(s.aw_address, s.aw_count, s.aw_size, s.aw_burst);
        end
      end else begin
        // Fill a free R response slot when the register port is available.
        if (((s.ar_active == 1) && (s.r_pending == 0))) begin
          s.r_value = word(0);
          s.r_error = RESP_SLVERR;
          if ((s.ar_bad == 0)) begin
            access_reg(s, s.ar_address, 0, word(0), lanes(s.ar_address, s.ar_size), res);
            s.r_value = res.data;
            s.r_error = res.err;
          end
          s.r_ident   = s.ar_ident;
          s.r_pending = 1;
          s.r_last    = 0;
          s.ar_left   = (s.ar_left - 1);
          if ((s.ar_left == 0)) begin
            s.r_last    = 1;
            s.ar_active = 0;
          end else begin
            s.ar_address = burst_next(s.ar_address, s.ar_count, s.ar_size, s.ar_burst);
          end
        end
      end

      // Advance all NoC interfaces after the bus access.
      tick_network(s, q);
    end

    // Publish the updated state and interface outputs.
    next_state = s;
    irq        = (p_irq != 0);
    awready    = (p_awready != 0);
    wready     = (p_wready != 0);
    bid        = p_bid[ID_WIDTH-1:0];
    bresp      = p_bresp[2-1:0];
    bvalid     = (p_bvalid != 0);
    arready    = (p_arready != 0);
    rid        = p_rid[ID_WIDTH-1:0];
    rdata      = p_rdata;
    rresp      = p_rresp[2-1:0];
    rlast      = (p_rlast != 0);
    rvalid     = (p_rvalid != 0);
  end

  // Commit the next state on the clock edge and apply the interface reset.
  always_ff @(posedge aclk or negedge aresetn) begin : p_commit_state
    if (aresetn == 1'b0) q <= reset_state();
    else q <= next_state;
  end
endmodule
