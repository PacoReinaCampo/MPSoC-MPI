// Cycle-based MPI packet endpoint model for TileLink UL.
// Port zero uses the least significant part of each NoC vector.
// Each transfer uses VALID/READY. LAST terminates a packet.
// SIZE is the usable capacity in flits of each transmit and receive FIFO.
// The bus accesses the low 32 bits of each NoC flit. Transmit writes zero-extend.
// The discovery register returns N. STATUS bits 0 and 1 report receive and transmit availability.
// Writing the low byte of STATUS enables the endpoint in discovery replies.
// An invalid transmit length or insufficient capacity returns a bus error.

module peripheral_mpi_tl #(
    parameter int N              = 1,
    parameter int SIZE           = 16,
    parameter int NOC_FLIT_WIDTH = 32,
    parameter int SOURCE_WIDTH       = 4,
    parameter logic [31:0] BASE_ADDR = 32'h00000000
) (
    input logic clk,
    input logic rst,

    // Level interrupt while a completed receive packet is available.
    output logic irq,

    // TileLink request channel (A).
    input logic a_valid,
    output logic a_ready,
    input logic [2:0] a_opcode,
    input logic [2:0] a_param,
    input logic [2:0] a_size,
    input logic [SOURCE_WIDTH - 1:0] a_source,
    input logic [31:0] a_address,
    input logic [3:0] a_mask,
    input logic [31:0] a_data,
    input logic a_corrupt,

    // TileLink response channel (D).
    output logic d_valid,
    input logic d_ready,
    output logic [2:0] d_opcode,
    output logic [1:0] d_param,
    output logic [2:0] d_size,
    output logic [SOURCE_WIDTH - 1:0] d_source,
    output logic d_sink,
    output logic d_denied,
    output logic [31:0] d_data,
    output logic d_corrupt,

    // NoC packet interfaces.
    output logic [N * NOC_FLIT_WIDTH - 1:0] noc_out_flit,
    output logic [N - 1:0] noc_out_last,
    output logic [N - 1:0] noc_out_valid,
    input logic [N - 1:0] noc_out_ready,
    input logic [N * NOC_FLIT_WIDTH - 1:0] noc_in_flit,
    input logic [N - 1:0] noc_in_last,
    input logic [N - 1:0] noc_in_valid,
    output logic [N - 1:0] noc_in_ready
);
    typedef logic [31:0] word_t;

    localparam int ENDPOINT_STRIDE = 8192;
    localparam int WINDOW_SIZE = N * ENDPOINT_STRIDE + 8;
    localparam int REG_DATA = 0;
    localparam int REG_STATUS = 4;
    localparam int RESP_OKAY = 0;
    localparam int RESP_SLVERR = 2;
    localparam int RESP_DECERR = 3;

    typedef struct packed {
        logic [SIZE-1:0][NOC_FLIT_WIDTH-1:0] tx_data, rx_data;
        logic [SIZE-1:0] tx_last, rx_last;
        int tx_rd, tx_wr, tx_count, tx_available, tx_left, tx_length;
        int rx_rd, rx_wr, rx_count, rx_available, rx_partial, rx_remaining;
        logic rx_discard, enabled;
        logic data_locked, control_pending;
        logic [NOC_FLIT_WIDTH-1:0] control_flit;
    } endpoint_t;

    typedef struct packed {
        endpoint_t [N-1:0] endpoints;
        // Transaction state for the bus interface.
        // Buffered TileLink D-channel response.
        logic signed [31:0] d_pending;
        logic signed [31:0] d_op;
        logic signed [31:0] d_sz;
        logic signed [31:0] d_src;
        logic signed [31:0] d_error;
        word_t d_value;
        logic signed [31:0] d_bad;
    } state_t;

    typedef struct packed {
        word_t data;
        int err;
    } result_t;

    localparam int TL_PUT_FULL        = 0;
    localparam int TL_PUT_PARTIAL     = 1;
    localparam int TL_GET             = 4;
    localparam int TL_ACCESS_ACK      = 0;
    localparam int TL_ACCESS_ACK_DATA = 1;

    function automatic word_t word(input int n);
        return word_t'(n);
    endfunction

    function automatic word_t shl(input word_t v, input int n);
        return v << n;
    endfunction

    function automatic int pow2(input int n);
        return 32'd1 << n;
    endfunction

    function automatic int field(input word_t v, input int lo, input int width);
        return int'((v >> lo) & ((32'h1 << width) - 1));
    endfunction

    function automatic int bitval(input int n, input int k);
        return (n >> k) & 1;
    endfunction

    function automatic bit has(input int n, input int k);
        return bitval(n, k) == 1;
    endfunction

    function automatic word_t byte_mask(input int m);
        word_t v;
        v = word(0);
        for (int k = 0; k < 4; k++) begin
            if (has(m, k)) begin
                v = (v | shl(word(255), (8 * k)));
            end
        end
        return v;
    endfunction

    function automatic int iand(input int a, b);
        return a & b;
    endfunction

    function automatic int lanes(input word_t addr, input int size);
        int lo;
        int n;
        if (((size < 0) || (size > 2))) begin
            return 0;
        end
        lo = field(addr, 0, 2);
        n = pow2(size);
        if ((iand(lo, (n - 1)) != 0)) begin
            return 0;
        end
        return ((pow2(n) - 1) * pow2(lo));
    endfunction

    // The discovery word is at BASE_ADDR. Endpoint e begins at BASE_ADDR + 0x2000*(e+1).
    // Each endpoint has DATA at +0 and STATUS/ENABLE at +4.
    function automatic int decode(input word_t addr);
        word_t delta;
        int offset, reg_addr;
        delta = addr - BASE_ADDR;
        if (delta >= word(WINDOW_SIZE))
            return -1;
        offset = int'(delta & 32'hFFFFFFFC);
        if (offset == 0)
            return 0;
        reg_addr = offset % ENDPOINT_STRIDE;
        if (offset >= ENDPOINT_STRIDE && (reg_addr == REG_DATA || reg_addr == REG_STATUS))
            return offset;
        return -1;
    endfunction

    function automatic bit irq_active(input state_t s);
        for (int e = 0; e < N; e++) begin
            if (s.endpoints[e].rx_available != 0)
                return 1;
        end
        return 0;
    endfunction

    function automatic bit use_control(input endpoint_t ep);
        return ep.control_pending && !ep.data_locked;
    endfunction

    function automatic int rx_packet_length(input endpoint_t ep);
        int i;
        i = ep.rx_rd;
        for (int length = 1; length <= SIZE; length++) begin
            if (length > ep.rx_available)
                return 0;
            if (ep.rx_last[i])
                return length;
            i = (i + 1) % SIZE;
        end
        return 0;
    endfunction

    // Write a packet as its length followed by the payload words. Reserve its full
    // space at the length write and publish it to the NoC only after the final word.
    // Read DATA first for the length (zero if empty), then once per payload word.
    task automatic access_reg(
        inout state_t s,
        input word_t addr,
        input int wr,
        input word_t data,
        input int mask,
        output result_t result
    );
        int offset, index, reg_addr, size_read;
        endpoint_t ep;
        result = '{data: '0, err: RESP_OKAY};
        offset = decode(addr);
        if (offset < 0) begin
            result.err = RESP_DECERR;
            return;
        end
        if (offset == 0) begin
            if (wr == 0)
                result.data = word(N) & byte_mask(mask);
            else if (mask != 0)
                result.err = RESP_SLVERR;
            return;
        end

        index = offset / ENDPOINT_STRIDE - 1;
        reg_addr = offset % ENDPOINT_STRIDE;
        ep = s.endpoints[index];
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
                    ep.tx_left = ep.tx_length;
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
                if (ep.tx_left == 0)
                    ep.tx_available += ep.tx_length;
            end
        end else if (ep.rx_remaining == 0) begin
            size_read = rx_packet_length(ep);
            result.data = word(size_read);
            ep.rx_remaining = size_read;
        end else begin
            result.data = word_t'(ep.rx_data[ep.rx_rd]);
            ep.rx_rd = (ep.rx_rd + 1) % SIZE;
            ep.rx_count--;
            ep.rx_available--;
            ep.rx_remaining--;
        end
        s.endpoints[index] = ep;
    endtask

    // A single-flit discovery request is reserved on each endpoint. Return the
    // enabled bit, swap the five-bit node IDs, and set the response bit.
    function automatic bit is_query(
        input endpoint_t ep,
        input logic [NOC_FLIT_WIDTH-1:0] flit,
        input logic last
    );
        return ep.rx_partial == 0 && !ep.rx_discard && last &&
               flit[26:24] == 3'b111 && !flit[0];
    endfunction

    function automatic logic [NOC_FLIT_WIDTH-1:0] query_reply(
        input logic [NOC_FLIT_WIDTH-1:0] flit,
        input bit enabled
    );
        logic [NOC_FLIT_WIDTH-1:0] reply;
        reply = flit;
        reply[31:27] = flit[23:19];
        reply[23:19] = flit[31:27];
        reply[1:0] = {enabled, 1'b1};
        return reply;
    endfunction

    function automatic bit rx_ready(
        input endpoint_t ep,
        input bit valid,
        input logic [NOC_FLIT_WIDTH-1:0] flit,
        input bit last
    );
        if (valid && is_query(ep, flit, last))
            return !ep.control_pending;
        return ep.rx_discard || ep.rx_count < SIZE;
    endfunction

    // Network handshakes use the pre-edge state. Apply their effects to the same
    // next state as the bus access so simultaneous enqueue/dequeue preserves counts.
    task automatic tick_network(inout state_t s, input state_t old);
        endpoint_t ep, prior;
        logic [NOC_FLIT_WIDTH-1:0] incoming;
        for (int e = 0; e < N; e++) begin
            ep = s.endpoints[e];
            prior = old.endpoints[e];
            if (use_control(prior)) begin
                if (noc_out_ready[e])
                    ep.control_pending = 0;
            end else if (prior.tx_available != 0) begin
                // A waiting control reply may preempt only between data packets.
                ep.data_locked = !(noc_out_ready[e] && prior.tx_last[prior.tx_rd]);
                if (noc_out_ready[e]) begin
                    ep.tx_rd = (ep.tx_rd + 1) % SIZE;
                    ep.tx_count--;
                    ep.tx_available--;
                end
            end

            incoming = noc_in_flit[e*NOC_FLIT_WIDTH +: NOC_FLIT_WIDTH];
            if (noc_in_valid[e] && rx_ready(prior, 1, incoming, noc_in_last[e])) begin
                if (is_query(prior, incoming, noc_in_last[e])) begin
                    ep.control_pending = 1;
                    ep.control_flit = query_reply(incoming, prior.enabled);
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
                            ep.rx_data[slot] = incoming;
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

    function automatic state_t reset_state();
        return '0;
    endfunction

    state_t q, next_state;

    // Validate the complete MPI register window.
    initial begin
        assert (BASE_ADDR[1:0] == 2'b00)
            else $fatal(1, "BASE_ADDR must be word aligned");
        assert (33'(BASE_ADDR) + 33'(WINDOW_SIZE) <= 33'h100000000)
            else $fatal(1, "MPI register window exceeds the address space");
        assert (SOURCE_WIDTH >= 1 && SOURCE_WIDTH <= 16)
            else $fatal(1, "SOURCE_WIDTH must be between 1 and 16");
        assert (N >= 1 && N <= 127)
            else $fatal(1, "N must be between 1 and 127");
        assert (SIZE >= 1)
            else $fatal(1, "SIZE must be positive");
        assert (NOC_FLIT_WIDTH >= 32)
            else $fatal(1, "NOC_FLIT_WIDTH must be at least 32");
    end

    // Expose only committed packets. Keep the selected flit stable until READY.
    always_comb begin
        noc_out_flit = '0;
        noc_out_last = '0;
        noc_out_valid = '0;
        noc_in_ready = '0;
        if (rst == 1'b0) begin
            for (int e = 0; e < N; e++) begin
                noc_in_ready[e] = rx_ready(q.endpoints[e], noc_in_valid[e],
                    noc_in_flit[e*NOC_FLIT_WIDTH +: NOC_FLIT_WIDTH], noc_in_last[e]);
                if (use_control(q.endpoints[e])) begin
                    noc_out_flit[e*NOC_FLIT_WIDTH +: NOC_FLIT_WIDTH] = q.endpoints[e].control_flit;
                    noc_out_last[e] = 1'b1;
                    noc_out_valid[e] = 1'b1;
                end else if (q.endpoints[e].tx_available != 0) begin
                    noc_out_flit[e*NOC_FLIT_WIDTH +: NOC_FLIT_WIDTH] =
                        q.endpoints[e].tx_data[q.endpoints[e].tx_rd];
                    noc_out_last[e] = q.endpoints[e].tx_last[q.endpoints[e].tx_rd];
                    noc_out_valid[e] = 1'b1;
                end
            end
        end
    end

    // Drive bus and interrupt outputs and compute the next state from the current clock cycle.
    always_comb begin : next_logic
        state_t s;
        result_t res;
        int mask;
        bit valid;
        int p_rst;
        int p_irq;
        int p_a_valid;
        int p_a_ready;
        int p_a_opcode;
        int p_a_param;
        int p_a_size;
        int p_a_source;
        word_t p_a_address;
        int p_a_mask;
        word_t p_a_data;
        int p_a_corrupt;
        int p_d_valid;
        int p_d_ready;
        int p_d_opcode;
        int p_d_param;
        int p_d_size;
        int p_d_source;
        int p_d_sink;
        int p_d_denied;
        word_t p_d_data;
        int p_d_corrupt;

        p_rst = int'(rst);
        p_irq = 0;
        p_a_valid = int'(a_valid);
        p_a_ready = 0;
        p_a_opcode = int'(a_opcode);
        p_a_param = int'(a_param);
        p_a_size = int'(a_size);
        p_a_source = int'(a_source);
        p_a_address = a_address;
        p_a_mask = int'(a_mask);
        p_a_data = a_data;
        p_a_corrupt = int'(a_corrupt);
        p_d_valid = 0;
        p_d_ready = int'(d_ready);
        p_d_opcode = 0;
        p_d_param = 0;
        p_d_size = 0;
        p_d_source = 0;
        p_d_sink = 0;
        p_d_denied = 0;
        p_d_data = word(0);
        p_d_corrupt = 0;
        s = q;
        res.data = word(0);
        res.err = RESP_OKAY;
        if ((p_rst == 1)) begin
            s = reset_state();
        end else begin
            p_irq = int'(irq_active(s));

            // Buffer one D-channel response and keep it stable under backpressure.
            if ((s.d_pending == 0)) begin
                p_a_ready = 1;
            end
            p_d_valid = s.d_pending;
            p_d_opcode = s.d_op;
            p_d_size = s.d_sz;
            p_d_source = s.d_src;
            p_d_denied = s.d_error;
            p_d_data = s.d_value;
            p_d_corrupt = s.d_bad;
            if (((p_d_valid == 1) && (p_d_ready == 1))) begin
                s.d_pending = 0;
            end

            // Check request opcode, size, alignment, byte mask, and integrity before access.
            if (((p_a_valid == 1) && (p_a_ready == 1))) begin
                mask = lanes(p_a_address, p_a_size);
                valid = ((mask != 0) && (p_a_param == 0) && (p_a_corrupt == 0));
                s.d_op = TL_ACCESS_ACK;
                if ((p_a_opcode == TL_GET)) begin
                    s.d_op = TL_ACCESS_ACK_DATA;
                end
                if (((p_a_opcode == TL_GET) || (p_a_opcode == TL_PUT_FULL))) begin
                    if ((p_a_mask != mask)) begin
                        valid = 1'b0;
                    end
                end else begin
                    if ((p_a_opcode == TL_PUT_PARTIAL)) begin
                        if ((iand(p_a_mask, (15 - mask)) != 0)) begin
                            valid = 1'b0;
                        end
                    end else begin
                        valid = 1'b0;
                    end
                end
                res.err = RESP_SLVERR;
                res.data = word(0);
                if (valid) begin
                    if ((p_a_opcode == TL_GET)) begin
                        access_reg(s, p_a_address, 0, word(0), mask, res);
                    end else begin
                        access_reg(s, p_a_address, 1, p_a_data, p_a_mask, res);
                    end
                end

                // Save the response and mark failed GET data as corrupt.
                s.d_pending = 1;
                s.d_sz = p_a_size;
                s.d_src = p_a_source;
                s.d_value = res.data;
                s.d_error = 0;
                s.d_bad = 0;
                if ((res.err != RESP_OKAY)) begin
                    s.d_error = 1;
                    if ((p_a_opcode == TL_GET)) begin
                        s.d_bad = 1;
                    end
                end
            end

            // Advance all NoC interfaces after the bus access.
            tick_network(s, q);
        end

        // Publish the updated state and interface outputs.
        next_state = s;
        irq = (p_irq != 0);
        a_ready = (p_a_ready != 0);
        d_valid = (p_d_valid != 0);
        d_opcode = p_d_opcode[3 - 1:0];
        d_param = p_d_param[2 - 1:0];
        d_size = p_d_size[3 - 1:0];
        d_source = p_d_source[SOURCE_WIDTH - 1:0];
        d_sink = (p_d_sink != 0);
        d_denied = (p_d_denied != 0);
        d_data = p_d_data;
        d_corrupt = (p_d_corrupt != 0);
    end

    // Commit the next state on the clock edge and apply the interface reset.
    always_ff @(posedge clk or posedge rst) begin
        if (rst == 1'b1)
            q <= reset_state();
        else
            q <= next_state;
    end
endmodule
