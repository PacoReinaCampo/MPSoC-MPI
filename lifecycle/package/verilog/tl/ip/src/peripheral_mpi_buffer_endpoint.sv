////////////////////////////////////////////////////////////////////////////////
//                                            __ _      _     _               //
//                                           / _(_)    | |   | |              //
//                __ _ _   _  ___  ___ _ __ | |_ _  ___| | __| |              //
//               / _` | | | |/ _ \/ _ \ '_ \|  _| |/ _ \ |/ _` |              //
//              | (_| | |_| |  __/  __/ | | | | | |  __/ | (_| |              //
//               \__, |\__,_|\___|\___|_| |_|_| |_|\___|_|\__,_|              //
//                  | |                                                       //
//                  |_|                                                       //
//                                                                            //
//                                                                            //
//              Peripheral-MPI for MPSoC                                      //
//              Message Passing Interface for MPSoC                           //
//              AMBA4 AHB-Lite Bus Interface                                  //
//                                                                            //
////////////////////////////////////////////////////////////////////////////////
// Copyright (c) 2018-2019 by the author(s)
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.
//
////////////////////////////////////////////////////////////////////////////////
// Author(s):
//   Stefan Wallentowitz <stefan.wallentowitz@tum.de>
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>

// Translate length-prefixed bus accesses into packet transfers and answer discovery queries.
module peripheral_mpi_buffer_endpoint #(
  // Flit width in bits, FIFO depth and endpoint configuration.
  parameter NOC_FLIT_WIDTH = 32,
  parameter SIZE           = 16
) (
  // Clock and reset shared by the packet interface.
  input clk,
  input rst,

  // Transmit flits and end markers on valid and ready together.
  output reg [NOC_FLIT_WIDTH-1:0] noc_out_flit,
  output reg                      noc_out_last,
  output reg                      noc_out_valid,
  input                           noc_out_ready,

  // Accept an incoming flit only when both sides complete the handshake.
  input      [NOC_FLIT_WIDTH-1:0] noc_in_flit,
  input                           noc_in_last,
  input                           noc_in_valid,
  output reg                      noc_in_ready,

  // Bus side (generic)
  input      [31:0] bus_addr,
  input             bus_we,
  input             bus_en,
  input      [31:0] bus_data_in,
  output reg [31:0] bus_data_out,
  output reg        bus_ack,
  output reg        bus_err,

  // Interrupt request for software service.
  output irq
);

  //                   +-> Input path <- packet buffer <-- Ingress
  //                   |    * raise interrupt (!empty)
  // Bus interface --> +    * read size flits from packet buffer
  //                   |
  //                   +-> Output path -> packet buffer --> Egress
  //                        * set size
  //                        * write flits to packet buffer
  //
  // Ingress <---+----- NoC
  //             |
  //       Handle control message
  //             |
  //  Egress ----+----> NoC

  // States of output state machine
  localparam STATE_OUT_IDLE = 0;
  localparam STATE_OUT_FIRST = 1;
  localparam STATE_OUT_PAYLOAD = 2;

  // States of input state machine
  localparam STATE_IN_IDLE = 0;
  localparam STATE_IN_FLIT = 1;

  //////////////////////////////////////////////////////////////////////////////
  // Functions
  //////////////////////////////////////////////////////////////////////////////

  // Count the bits needed to represent values below the supplied bound.
  function automatic integer clog2;
    // Upper bound on the represented range.
    input integer value;
    begin
      value = value - 1;
      for (clog2 = 0; value > 0; clog2 = clog2 + 1) begin
        value = value >> 1;
      end
    end
  endfunction

  // Reserve at least one bit even for a single entry.
  function automatic integer clog2_width;
    // Number of possible values.
    input integer value;
    begin
      if (value == 1) begin
        clog2_width = 1;
      end else begin
        clog2_width = clog2(value);
      end
    end
  endfunction

  //////////////////////////////////////////////////////////////////////////////
  // Constants
  //////////////////////////////////////////////////////////////////////////////

  // Include the full FIFO depth in the representable length range.
  localparam SIZE_WIDTH = clog2_width(SIZE + 1);

  //////////////////////////////////////////////////////////////////////////////
  // Variables
  //////////////////////////////////////////////////////////////////////////////

  // Connect from the outgoing state machine to the packet buffer
  wire [NOC_FLIT_WIDTH-1:0] out_flit;
  // Qualify the final flit and indicate a pending transfer.
  reg                       out_last;
  reg                       out_valid;
  // Backpressure from the outgoing packet buffer.
  wire                      out_ready;

  // Receive data and transfer controls from the ingress buffer.
  wire [NOC_FLIT_WIDTH-1:0] in_flit;
  wire                      in_last;
  wire                      in_valid;
  // Acknowledge the payload word when software reads it.
  reg                       in_ready;

  // Advertised endpoint enable bit and its pending update.
  reg enabled;
  reg nxt_enabled;

  // Read enable, acknowledgment and data for the receive FIFO.
  wire        if_fifo_in_en;
  // Return the packet length or next payload word on a completed read.
  reg         if_fifo_in_ack;
  reg  [31:0] if_fifo_in_data;
  // Write enable and acknowledgment for the transmit FIFO.
  wire        if_fifo_out_en;
  // Complete the write once the transmit path accepts it.
  reg         if_fifo_out_ack;

  // State register
  reg [1:0] state_out;
  reg [1:0] nxt_state_out;

  // Receive path alternates between a length read and payload reads.
  reg state_in;
  reg nxt_state_in;

  // Count down the remaining flits in the outgoing packet.
  reg [SIZE_WIDTH-1:0] size_out;
  reg [SIZE_WIDTH-1:0] nxt_size_out;

  // Length reported by the incoming packet buffer.
  wire [SIZE_WIDTH-1:0] size_in;

  // Incoming packet path after filtering control messages.
  reg  [NOC_FLIT_WIDTH-1:0] ingress_flit;
  reg                       ingress_last;
  reg                       ingress_valid;
  // Input FIFO capacity limits network acceptance.
  wire                      ingress_ready;

  // Outgoing packet path before arbitration with control replies.
  wire [NOC_FLIT_WIDTH-1:0] egress_flit;
  wire                      egress_last;
  wire                      egress_valid;
  // Stall outgoing packets while servicing a control reply.
  reg                       egress_ready;

  // Hold a discovery response across stalled output cycles.
  reg [NOC_FLIT_WIDTH-1:0] control_flit;
  reg [NOC_FLIT_WIDTH-1:0] nxt_control_flit;
  reg                      control_pending;
  reg                      nxt_control_pending;

  // +------+---+------------------------+
  // | 0x0  | R | Read from Ingress FIFO |
  // +------+---+------------------------+
  // |      | W | Write to Egress FIFO   |
  // +------+---+------------------------+
  // | 0x4  | W | Enable interface       |
  // +------+---+------------------------+
  // |      | R | Status                 |
  // +------+---+------------------------+
  //

  //////////////////////////////////////////////////////////////////////////////
  // Body
  //////////////////////////////////////////////////////////////////////////////

  assign irq = in_valid;

  assign out_flit = bus_data_in;

  assign if_fifo_in_en  = bus_en & !bus_we & (bus_addr[5:2] == 4'h0);
  assign if_fifo_out_en = bus_en & bus_we & (bus_addr[5:2] == 4'h0);

  // Decode FIFO and status accesses and flag unsupported offsets.
  always @(*) begin : p_decode_bus
    bus_ack      = 0;
    bus_err      = 0;
    bus_data_out = 32'hx;
    nxt_enabled  = enabled;

    if (bus_en) begin
      if (bus_addr[5:2] == 4'h0) begin
        if (!bus_we) begin
          bus_ack      = if_fifo_in_ack;
          bus_data_out = if_fifo_in_data;
        end else begin
          bus_ack = if_fifo_out_ack;
        end
      end else if (bus_addr[5:2] == 4'h1) begin
        bus_ack = 1'b1;
        if (bus_we) begin
          nxt_enabled = 1'b1;
        end else begin
          bus_data_out = {30'h0, noc_out_valid, in_valid};
        end
      end else begin
        bus_err = 1'b1;
      end
    end
  end

  // Latch the enable bit until synchronous reset.
  always @(posedge clk) begin : p_enable_endpoint
    if (rst) begin
      enabled <= 1'b0;
    end else begin
      enabled <= nxt_enabled;
    end
  end

  // Simple writes to 0x0
  //  * Start transfer and set size S
  //  * For S flits: Write flit

  // Combinational part of input state machine
  always @(*) begin : p_read_packet
    in_ready        = 1'b0;
    if_fifo_in_ack  = 1'b0;
    if_fifo_in_data = 32'hx;
    nxt_state_in    = state_in;

    case (state_in)
      STATE_IN_IDLE: begin
        if (if_fifo_in_en) begin
          if (in_valid) begin
            if_fifo_in_data = {{32 - SIZE_WIDTH{1'b0}}, size_in};
            if_fifo_in_ack  = 1'b1;
            if (size_in != 0) begin
              nxt_state_in = STATE_IN_FLIT;
            end
          end else begin
            if_fifo_in_data = 0;
            if_fifo_in_ack  = 1'b1;
            nxt_state_in    = STATE_IN_IDLE;
          end
        end else begin
          nxt_state_in = STATE_IN_IDLE;
        end
      end
      STATE_IN_FLIT: begin
        if (if_fifo_in_en) begin
          if_fifo_in_data = in_flit[31:0];
          in_ready        = 1'b1;
          if_fifo_in_ack  = 1'b1;
          if (size_in == 1) begin
            nxt_state_in = STATE_IN_IDLE;
          end else begin
            nxt_state_in = STATE_IN_FLIT;
          end
        end else begin
          nxt_state_in = STATE_IN_FLIT;
        end
      end
      default: begin
        nxt_state_in = STATE_IN_IDLE;
      end
    endcase
  end

  // Combinational part of output state machine
  always @(*) begin : p_write_packet
    // default values
    out_valid       = 1'b0;  // no flit
    nxt_size_out    = size_out;  // keep size
    if_fifo_out_ack = 1'b0;  // don't acknowledge
    out_last        = 1'b0;  // Only the final flit ends the packet

    case (state_out)
      STATE_OUT_IDLE: begin
        // Transition from IDLE to FIRST
        // when write on bus, which is the size
        if (if_fifo_out_en) begin
          // Store the written value as size
          nxt_size_out    = bus_data_in[SIZE_WIDTH-1:0];
          // Acknowledge to the bus
          if_fifo_out_ack = 1'b1;
          nxt_state_out   = STATE_OUT_FIRST;
        end else begin
          nxt_state_out = STATE_OUT_IDLE;
        end
      end
      STATE_OUT_FIRST: begin
        // The first flit is written from the bus now.
        // This can be either the only flit (size==1)
        // or a further flits will follow.
        // Forward the flits to the packet buffer.
        if (if_fifo_out_en) begin
          // When the bus writes, the data is statically assigned
          // to out_flit. Set out_valid to signal the flit should
          // be output
          out_valid = 1'b1;

          if (size_out == 1) begin
            out_last = 1'b1;
          end

          if (out_ready) begin
            // When the output packet buffer is ready this cycle
            // the flit has been stored in the packet buffer

            // Decrement size
            nxt_size_out = size_out - 1;

            // Acknowledge to the bus
            if_fifo_out_ack = 1'b1;

            if (size_out == 1) begin
              // When this was the only flit, go to IDLE again
              nxt_state_out = STATE_OUT_IDLE;
            end else begin
              // Otherwise accept further flits as payload
              nxt_state_out = STATE_OUT_PAYLOAD;
            end
          end else begin
            // If the packet buffer is not ready, we simply hold
            // the data and valid and wait another cycle for the
            // packet buffer to become ready
            nxt_state_out = STATE_OUT_FIRST;
          end
        end else begin
          // Wait for the bus
          nxt_state_out = STATE_OUT_FIRST;
        end
      end
      STATE_OUT_PAYLOAD: begin
        // After the first flit (HEADER) further flits are
        // forwarded in this state. The essential difference to the
        // FIRST state is in the output type which can here be
        // PAYLOAD or LAST
        if (if_fifo_out_en) begin
          // When the bus writes, the data is statically assigned
          // to out_flit. Set out_valid to signal the flit should
          // be output
          out_valid = 1'b1;

          if (size_out == 1) begin
            out_last = 1'b1;
          end

          if (out_ready) begin
            // When the output packet buffer is ready this cycle
            // the flit has been stored in the packet buffer

            // Decrement size
            nxt_size_out = size_out - 1;

            // Acknowledge to the bus
            if_fifo_out_ack = 1'b1;

            if (size_out == 1) begin
              // When this was the last flit, go to IDLE again
              nxt_state_out = STATE_OUT_IDLE;
            end else begin
              // Otherwise accept further flits as payload
              nxt_state_out = STATE_OUT_PAYLOAD;
            end
          end else begin
            // If the packet buffer is not ready, we simply hold
            // the data and valid and wait another cycle for the
            // packet buffer to become ready
            nxt_state_out = STATE_OUT_PAYLOAD;
          end
        end else begin
          // Wait for the bus
          nxt_state_out = STATE_OUT_PAYLOAD;
        end
      end
      default: begin
        // Defaulting to go to idle
        nxt_state_out = STATE_OUT_IDLE;
      end
    endcase
  end

  // Sequential part of both state machines
  always @(posedge clk) begin : p_packet_state
    if (rst) begin
      state_out <= STATE_OUT_IDLE;  // Start in idle state
      // size does not require a reset value (not used before set)
      state_in  <= STATE_IN_IDLE;
    end else begin
      // Register combinational values
      state_out <= nxt_state_out;
      size_out  <= nxt_size_out;
      state_in  <= nxt_state_in;
    end
  end

  // Intercept discovery queries and swap node identifiers in the reply.
  always @(*) begin : p_control_reply
    noc_in_ready        = !control_pending & ingress_ready;
    ingress_flit        = noc_in_flit;
    nxt_control_pending = control_pending;
    nxt_control_flit    = control_flit;

    // Ingress part
    ingress_valid = noc_in_valid & !control_pending;
    ingress_last  = noc_in_last;
    if ((noc_in_valid & noc_in_ready) && (noc_in_flit[26:24] == 3'b111) && !noc_in_flit[0]) begin
      nxt_control_pending     = 1'b1;
      nxt_control_flit[31:27] = noc_in_flit[23:19];
      nxt_control_flit[26:24] = 3'b111;
      nxt_control_flit[23:19] = noc_in_flit[31:27];
      nxt_control_flit[18:2]  = noc_in_flit[18:2];
      nxt_control_flit[1]     = enabled;
      nxt_control_flit[0]     = 1'b1;
      ingress_valid           = 1'b0;
      ingress_last            = 1'b1;
    end

    // Egress part
    if (egress_valid & !egress_last) begin
      egress_ready  = noc_out_ready;
      noc_out_valid = egress_valid;
      noc_out_flit  = egress_flit;
      noc_out_last  = egress_last;
    end else if (control_pending) begin
      egress_ready  = 1'b0;
      noc_out_valid = 1'b1;
      noc_out_flit  = control_flit;
      noc_out_last  = 1'b1;
      if (noc_out_ready) begin
        nxt_control_pending = 1'b0;
      end
    end else begin
      egress_ready  = noc_out_ready;
      noc_out_valid = egress_valid;
      noc_out_last  = egress_last;
      noc_out_flit  = egress_flit;
    end
  end

  // Retain the control response until the network accepts it.
  always @(posedge clk) begin : p_control_state
    if (rst) begin
      control_pending <= 1'b0;
      control_flit    <= {NOC_FLIT_WIDTH{1'hx}};
    end else begin
      control_pending <= nxt_control_pending;
      control_flit    <= nxt_control_flit;
    end
  end

  // The output packet buffer
  peripheral_noc_buffer #(
    .DEPTH     (SIZE),
    .FLIT_WIDTH(NOC_FLIT_WIDTH),
    .FULLPACKET(1)
  ) u_noc_buffer_out (
    .clk(clk),
    .rst(rst),

    .in_ready(out_ready),
    .in_flit (out_flit),
    .in_last (out_last),
    .in_valid(out_valid),

    .packet_size(),

    .out_flit (egress_flit),
    .out_last (egress_last),
    .out_valid(egress_valid),
    .out_ready(egress_ready)
  );

  // The input packet buffer
  peripheral_noc_buffer #(
    .DEPTH     (SIZE),
    .FLIT_WIDTH(NOC_FLIT_WIDTH),
    .FULLPACKET(1)
  ) u_noc_buffer_in (
    .clk(clk),
    .rst(rst),

    .in_ready(ingress_ready),
    .in_flit (ingress_flit),
    .in_last (ingress_last),
    .in_valid(ingress_valid),

    .packet_size(size_in),
    .out_flit   (in_flit),
    .out_last   (in_last),
    .out_valid  (in_valid),
    .out_ready  (in_ready)
  );
endmodule
