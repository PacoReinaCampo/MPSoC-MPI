// Cycle-based MPI packet endpoint model for AHB4.
// Port zero uses the least significant part of each NoC vector.
// Each transfer uses VALID/READY. LAST terminates a packet.
// SIZE is the usable capacity in flits of each transmit and receive FIFO.
// The bus accesses the low 32 bits of each NoC flit. Transmit writes zero-extend.
// The discovery register returns N. STATUS bits 0 and 1 report receive and transmit availability.
// Writing the low byte of STATUS enables the endpoint in discovery replies.
// An invalid transmit length or insufficient capacity returns a bus error.

module peripheral_mpi_ahb4 #(
  // Endpoint count and packet storage dimensions.
  parameter int          N              = 1,
  parameter int          SIZE           = 16,
  parameter int          NOC_FLIT_WIDTH = 32,
  parameter logic [31:0] BASE_ADDR      = 32'h00000000
) (
  // AHB4 clock and bus interface signals.
  input logic hclk,
  input logic hresetn,

  // Level interrupt while a completed receive packet is available.
  output logic irq,

  // AHB4 address and control phase.
  input logic        hsel,
  input logic [31:0] haddr,
  input logic [ 1:0] htrans,
  input logic        hwrite,
  input logic [ 2:0] hsize,
  input logic [ 2:0] hburst,
  input logic [ 3:0] hprot,
  input logic        hmastlock,

  // AHB4 data phase and response.
  input  logic [31:0] hwdata,
  input  logic        hready,
  output logic [31:0] hrdata,
  output logic        hreadyout,
  output logic        hresp,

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
  localparam int HTRANS_NONSEQ = 2;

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
    // Saved AHB4 address phase and error response state.
    logic signed [31:0] pending;
    word_t address;
    logic signed [31:0] wr;
    logic signed [31:0] size;
    logic signed [31:0] error_phase;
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
    if (hresetn == 1'b1) begin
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
    state_t  trial;
    int      mask;
    int      p_hresetn;
    int      p_irq;
    int      p_hsel;
    word_t   p_haddr;
    int      p_htrans;
    int      p_hwrite;
    int      p_hsize;
    int      p_hburst;
    int      p_hprot;
    int      p_hmastlock;
    word_t   p_hwdata;
    int      p_hready;
    word_t   p_hrdata;
    int      p_hreadyout;
    int      p_hresp;

    p_hresetn   = int'(hresetn);
    p_irq       = 0;
    p_hsel      = int'(hsel);
    p_haddr     = haddr;
    p_htrans    = int'(htrans);
    p_hwrite    = int'(hwrite);
    p_hsize     = int'(hsize);
    p_hburst    = int'(hburst);
    p_hprot     = int'(hprot);
    p_hmastlock = int'(hmastlock);
    p_hwdata    = hwdata;
    p_hready    = int'(hready);
    p_hrdata    = word(0);
    p_hreadyout = 0;
    p_hresp     = 0;
    s           = q;
    res.data    = word(0);
    res.err     = RESP_OKAY;
    if ((p_hresetn == 0)) begin
      s = reset_state();
    end else begin
      p_irq = int'(irq_active(s));

      // The address phase is pipelined; write data belongs to the saved address phase.
      // The master generates burst addresses; protection and lock arbitration are external.
      p_hreadyout = 1;
      if ((s.pending == 1)) begin
        // Complete the second cycle of the AHB4 error response.
        if ((s.error_phase == 1)) begin
          p_hresp = 1;
          if ((p_hready == 1)) begin
            s.pending     = 0;
            s.error_phase = 0;
          end
        end else begin
          // Stage register side effects until HREADY completes the data phase.
          trial    = s;
          mask     = lanes(s.address, s.size);
          res.err  = RESP_SLVERR;
          res.data = word(0);
          if ((mask != 0)) begin
            access_reg(trial, s.address, s.wr, p_hwdata, mask, res);
          end
          if ((res.err != RESP_OKAY)) begin
            p_hresp       = 1;
            p_hreadyout   = 0;
            s.error_phase = 1;
          end else begin
            p_hrdata = res.data;
            if ((p_hready == 1)) begin
              s         = trial;
              s.pending = 0;
            end
          end
        end
      end

      // Capture the next selected NONSEQ or SEQ address phase.
      if (((p_hready == 1) && (p_hreadyout == 1) && (p_hsel == 1) && (p_htrans >= HTRANS_NONSEQ))) begin
        s.pending     = 1;
        s.address     = p_haddr;
        s.wr          = p_hwrite;
        s.size        = p_hsize;
        s.error_phase = 0;
      end

      // Advance all NoC interfaces after the bus access.
      tick_network(s, q);
    end

    // Publish the updated state and interface outputs.
    next_state = s;
    irq        = (p_irq != 0);
    hrdata     = p_hrdata;
    hreadyout  = (p_hreadyout != 0);
    hresp      = (p_hresp != 0);
  end

  // Commit the next state on the clock edge and apply the interface reset.
  always_ff @(posedge hclk or negedge hresetn) begin : p_commit_state
    if (hresetn == 1'b0) q <= reset_state();
    else q <= next_state;
  end
endmodule
