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
//              TileLink Bus Interface                                        //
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

// Connect the TileLink bus to the MPI network interface.
module peripheral_mpi_tl #(
  // TileLink bus dimensions and interface configuration.
  parameter TL_AW    = 32,
  parameter TL_DW    = 32,
  parameter TL_SRCW  = 8,
  parameter TL_SINKW = 1,
  parameter TL_DBW   = 4,
  parameter TL_SZW   = 2,

  // Flit width in bits, FIFO depth and endpoint configuration.
  parameter NOC_FLIT_WIDTH = 32,
  parameter SIZE           = 16,
  parameter N              = 1
) (
  // TileLink clock and bus interface signals.
  input clk,
  input rst,

  // Transmit flits and end markers on valid and ready together.
  output [N*NOC_FLIT_WIDTH-1:0] noc_out_flit,
  output [N               -1:0] noc_out_last,
  output [N               -1:0] noc_out_valid,
  input  [N               -1:0] noc_out_ready,

  // Accept an incoming flit only when both sides complete the handshake.
  input  [N*NOC_FLIT_WIDTH-1:0] noc_in_flit,
  input  [N               -1:0] noc_in_last,
  input  [N               -1:0] noc_in_valid,
  output [N               -1:0] noc_in_ready,

  // Channel A (Request)
  input  [         2:0] tl_a_opcode_i,
  input  [         2:0] tl_a_param_i,
  input  [TL_SZW  -1:0] tl_a_size_i,
  input  [TL_SRCW -1:0] tl_a_source_i,
  input  [TL_AW   -1:0] tl_a_address_i,
  input  [TL_DBW  -1:0] tl_a_mask_i,
  input  [TL_DW   -1:0] tl_a_data_i,
  input                 tl_a_corrupt_i,
  input                 tl_a_valid_i,
  output                tl_a_ready_o,

  // Channel D (Response)
  output reg [         2:0] tl_d_opcode_o,
  output reg [         1:0] tl_d_param_o,
  output reg [TL_SZW  -1:0] tl_d_size_o,
  output reg [TL_SRCW -1:0] tl_d_source_o,
  output reg [TL_SINKW-1:0] tl_d_sink_o,
  output reg                tl_d_denied_o,
  output reg [TL_DW   -1:0] tl_d_data_o,
  output reg                tl_d_corrupt_o,
  output reg                tl_d_valid_o,
  input                     tl_d_ready_i,

  // Interrupt request for software service.
  output irq
);

  //////////////////////////////////////////////////////////////////////////////
  // Constants
  //////////////////////////////////////////////////////////////////////////////

  // State encodings for the TileLink transaction sequence.
  localparam [1:0] STATE_TL_IDLE = 2'd0;
  localparam [1:0] STATE_TL_EXEC = 2'd1;
  localparam [1:0] STATE_TL_RESP = 2'd2;

  // TileLink channel A request opcodes.
  localparam [2:0] OPCODE_TL_A_PUT_FULL_DATA = 3'b000;
  localparam [2:0] OPCODE_TL_A_PUT_PARTIAL_DATA = 3'b001;
  localparam [2:0] OPCODE_TL_A_GET = 3'b100;

  // TileLink channel D response opcodes.
  localparam [2:0] OPCODE_TL_D_ACCESS_ACK = 3'b000;
  localparam [2:0] OPCODE_TL_D_ACCESS_ACK_DATA = 3'b001;

  //////////////////////////////////////////////////////////////////////////////
  // Variables
  //////////////////////////////////////////////////////////////////////////////

  // Track transaction progress and retain request fields across stalls.
  reg [         1:0] state;
  reg [TL_SZW  -1:0] req_size;
  reg [TL_SRCW -1:0] req_source;
  reg [        31:0] req_addr;
  reg [        31:0] req_data;
  reg                req_we;
  reg                req_invalid;

  // Bus side (generic)
  wire [31:0] bus_addr;
  wire        bus_we;
  wire        bus_en;
  wire [31:0] bus_data_in;
  wire [31:0] bus_data_out;
  wire        bus_ack;
  wire        bus_err;

  //////////////////////////////////////////////////////////////////////////////
  // Body
  //////////////////////////////////////////////////////////////////////////////

  assign tl_a_ready_o = (state == STATE_TL_IDLE);

  assign bus_addr    = req_addr;
  assign bus_we      = req_we;
  assign bus_en      = (state == STATE_TL_EXEC) & ~req_invalid;
  assign bus_data_in = req_data;

  // Latch channel A requests and retain channel D responses until accepted.
  always @(posedge clk) begin : p_service_request
    if (rst) begin
      state          <= STATE_TL_IDLE;
      req_size       <= {TL_SZW{1'b0}};
      req_source     <= {TL_SRCW{1'b0}};
      req_addr       <= 32'h0;
      req_data       <= 32'h0;
      req_we         <= 1'b0;
      req_invalid    <= 1'b0;
      tl_d_opcode_o  <= OPCODE_TL_D_ACCESS_ACK;
      tl_d_param_o   <= 2'b00;
      tl_d_size_o    <= {TL_SZW{1'b0}};
      tl_d_source_o  <= {TL_SRCW{1'b0}};
      tl_d_sink_o    <= {TL_SINKW{1'b0}};
      tl_d_denied_o  <= 1'b0;
      tl_d_data_o    <= {TL_DW{1'b0}};
      tl_d_corrupt_o <= 1'b0;
      tl_d_valid_o   <= 1'b0;
    end else begin
      case (state)
        STATE_TL_IDLE: begin
          if (tl_a_valid_i) begin
            req_size   <= tl_a_size_i;
            req_source <= tl_a_source_i;
            req_addr   <= tl_a_address_i[31:0];
            req_data   <= tl_a_data_i[31:0];
            if ((tl_a_opcode_i == OPCODE_TL_A_PUT_FULL_DATA) || (tl_a_opcode_i == OPCODE_TL_A_PUT_PARTIAL_DATA)) begin
              req_we      <= 1'b1;
              req_invalid <= tl_a_corrupt_i;
            end else if (tl_a_opcode_i == OPCODE_TL_A_GET) begin
              req_we      <= 1'b0;
              req_invalid <= tl_a_corrupt_i;
            end else begin
              req_we      <= 1'b0;
              req_invalid <= 1'b1;
            end
            state <= STATE_TL_EXEC;
          end
        end

        STATE_TL_EXEC: begin
          if (req_invalid) begin
            tl_d_opcode_o  <= OPCODE_TL_D_ACCESS_ACK;
            tl_d_param_o   <= 2'b00;
            tl_d_size_o    <= req_size;
            tl_d_source_o  <= req_source;
            tl_d_sink_o    <= {TL_SINKW{1'b0}};
            tl_d_denied_o  <= 1'b1;
            tl_d_data_o    <= {TL_DW{1'b0}};
            tl_d_corrupt_o <= 1'b0;
            tl_d_valid_o   <= 1'b1;
            state          <= STATE_TL_RESP;
          end else if (bus_ack | bus_err) begin
            tl_d_opcode_o  <= req_we ? OPCODE_TL_D_ACCESS_ACK : OPCODE_TL_D_ACCESS_ACK_DATA;
            tl_d_param_o   <= 2'b00;
            tl_d_size_o    <= req_size;
            tl_d_source_o  <= req_source;
            tl_d_sink_o    <= {TL_SINKW{1'b0}};
            tl_d_denied_o  <= bus_err;
            tl_d_data_o    <= req_we ? {TL_DW{1'b0}} : bus_data_out;
            tl_d_corrupt_o <= (~req_we) & bus_err;
            tl_d_valid_o   <= 1'b1;
            state          <= STATE_TL_RESP;
          end
        end

        STATE_TL_RESP: begin
          if (tl_d_ready_i) begin
            tl_d_valid_o <= 1'b0;
            state        <= STATE_TL_IDLE;
          end
        end

        default: begin
          state <= STATE_TL_IDLE;
        end
      endcase
    end
  end

  // Connect decoded bus accesses to the endpoint bank.
  peripheral_mpi_buffer #(
    .NOC_FLIT_WIDTH(NOC_FLIT_WIDTH),
    .SIZE          (SIZE),
    .N             (N)
  ) u_mpi_buffer (
    .clk(clk),
    .rst(rst),

    .noc_out_flit (noc_out_flit),
    .noc_out_last (noc_out_last),
    .noc_out_valid(noc_out_valid),
    .noc_out_ready(noc_out_ready),

    .noc_in_flit (noc_in_flit),
    .noc_in_last (noc_in_last),
    .noc_in_valid(noc_in_valid),
    .noc_in_ready(noc_in_ready),

    // Bus side (generic)
    .bus_addr    (bus_addr),
    .bus_we      (bus_we),
    .bus_en      (bus_en),
    .bus_data_in (bus_data_in),
    .bus_data_out(bus_data_out),
    .bus_ack     (bus_ack),
    .bus_err     (bus_err),

    .irq(irq)
  );
endmodule
