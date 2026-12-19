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
//              AMBA4 AXI4-Lite Bus Interface                                 //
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

module peripheral_mpi_axi4 #(
  parameter AXI_ADDR_WIDTH = 32,
  parameter AXI_DATA_WIDTH = 32,
  parameter AXI_STRB_WIDTH = 4,

  parameter NOC_FLIT_WIDTH = 32,
  parameter SIZE           = 16,
  parameter N              = 1
) (
  input clk,
  input rst,

  output [N*NOC_FLIT_WIDTH-1:0] noc_out_flit,
  output [N               -1:0] noc_out_last,
  output [N               -1:0] noc_out_valid,
  input  [N               -1:0] noc_out_ready,

  input  [N*NOC_FLIT_WIDTH-1:0] noc_in_flit,
  input  [N               -1:0] noc_in_last,
  input  [N               -1:0] noc_in_valid,
  output [N               -1:0] noc_in_ready,

  // Write Address Channel
  input  [AXI_ADDR_WIDTH-1:0] axi4_awaddr_i,
  input  [               2:0] axi4_awprot_i,
  input                       axi4_awvalid_i,
  output                      axi4_awready_o,

  // Write Data Channel
  input  [AXI_DATA_WIDTH-1:0] axi4_wdata_i,
  input  [AXI_STRB_WIDTH-1:0] axi4_wstrb_i,
  input                       axi4_wvalid_i,
  output                      axi4_wready_o,

  // Write Response Channel
  output reg [           1:0] axi4_bresp_o,
  output reg                  axi4_bvalid_o,
  input                       axi4_bready_i,

  // Read Address Channel
  input  [AXI_ADDR_WIDTH-1:0] axi4_araddr_i,
  input  [               2:0] axi4_arprot_i,
  input                       axi4_arvalid_i,
  output                      axi4_arready_o,

  // Read Data Channel
  output reg [AXI_DATA_WIDTH-1:0] axi4_rdata_o,
  output reg [               1:0] axi4_rresp_o,
  output reg                      axi4_rvalid_o,
  input                           axi4_rready_i,

  output irq
);

  //////////////////////////////////////////////////////////////////////////////
  // Constants
  //////////////////////////////////////////////////////////////////////////////

  localparam [2:0] AXI_IDLE  = 3'd0;
  localparam [2:0] AXI_WRITE = 3'd1;
  localparam [2:0] AXI_WRESP = 3'd2;
  localparam [2:0] AXI_READ  = 3'd3;
  localparam [2:0] AXI_RDATA = 3'd4;

  localparam [1:0] AXI_RESP_OKAY   = 2'b00;
  localparam [1:0] AXI_RESP_SLVERR = 2'b10;

  //////////////////////////////////////////////////////////////////////////////
  // Variables
  //////////////////////////////////////////////////////////////////////////////

  reg [2:0]  state;

  reg        aw_captured;
  reg [31:0] aw_addr_r;
  reg        w_captured;
  reg [31:0] w_data_r;
  reg        ar_captured;
  reg [31:0] ar_addr_r;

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

  assign axi4_awready_o = (state == AXI_IDLE) & ~aw_captured;
  assign axi4_wready_o  = (state == AXI_IDLE) & ~w_captured;
  assign axi4_arready_o = (state == AXI_IDLE) & ~ar_captured;

  assign bus_addr    = (state == AXI_WRITE) ? aw_addr_r : ar_addr_r;
  assign bus_we      = (state == AXI_WRITE);
  assign bus_en      = (state == AXI_WRITE) | (state == AXI_READ);
  assign bus_data_in = w_data_r;

  always @(posedge clk) begin
    if (rst) begin
      state         <= AXI_IDLE;
      aw_captured   <= 1'b0;
      aw_addr_r     <= 32'h0;
      w_captured    <= 1'b0;
      w_data_r      <= 32'h0;
      ar_captured   <= 1'b0;
      ar_addr_r     <= 32'h0;
      axi4_bresp_o  <= AXI_RESP_OKAY;
      axi4_bvalid_o <= 1'b0;
      axi4_rdata_o  <= {AXI_DATA_WIDTH{1'b0}};
      axi4_rresp_o  <= AXI_RESP_OKAY;
      axi4_rvalid_o <= 1'b0;
    end else begin
      case (state)
        AXI_IDLE: begin
          if (axi4_awvalid_i & axi4_awready_o) begin
            aw_captured <= 1'b1;
            aw_addr_r   <= axi4_awaddr_i[31:0];
          end
          if (axi4_wvalid_i & axi4_wready_o) begin
            w_captured <= 1'b1;
            w_data_r   <= axi4_wdata_i[31:0];
          end
          if (axi4_arvalid_i & axi4_arready_o) begin
            ar_captured <= 1'b1;
            ar_addr_r   <= axi4_araddr_i[31:0];
          end

          if ((aw_captured | (axi4_awvalid_i & axi4_awready_o)) &
              (w_captured  | (axi4_wvalid_i  & axi4_wready_o))) begin
            aw_captured <= 1'b0;
            w_captured  <= 1'b0;
            state       <= AXI_WRITE;
          end else if (ar_captured | (axi4_arvalid_i & axi4_arready_o)) begin
            ar_captured <= 1'b0;
            state       <= AXI_READ;
          end
        end

        AXI_WRITE: begin
          if (bus_ack | bus_err) begin
            axi4_bresp_o  <= bus_err ? AXI_RESP_SLVERR : AXI_RESP_OKAY;
            axi4_bvalid_o <= 1'b1;
            state         <= AXI_WRESP;
          end
        end

        AXI_WRESP: begin
          if (axi4_bready_i) begin
            axi4_bvalid_o <= 1'b0;
            state         <= AXI_IDLE;
          end
        end

        AXI_READ: begin
          if (bus_ack | bus_err) begin
            axi4_rdata_o  <= bus_data_out;
            axi4_rresp_o  <= bus_err ? AXI_RESP_SLVERR : AXI_RESP_OKAY;
            axi4_rvalid_o <= 1'b1;
            state         <= AXI_RDATA;
          end
        end

        AXI_RDATA: begin
          if (axi4_rready_i) begin
            axi4_rvalid_o <= 1'b0;
            state         <= AXI_IDLE;
          end
        end

        default: begin
          state <= AXI_IDLE;
        end
      endcase
    end
  end

  peripheral_mpi_buffer #(
    .NOC_FLIT_WIDTH(NOC_FLIT_WIDTH),
    .SIZE          (SIZE),
    .N             (N)
  ) mpi_buffer (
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
