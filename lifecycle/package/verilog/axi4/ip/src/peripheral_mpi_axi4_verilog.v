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
//              AMBA4 AXI4 Bus Interface                                      //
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

// Connect the AXI4 bus to the MPI network interface.
module peripheral_mpi_axi4_verilog (
  // AXI4 clock and bus interface signals.
  input wire s_axi_aclk,
  input wire s_axi_aresetn,

  // NoC Interface
  output wire [31:0] noc_out_flit,
  output wire        noc_out_last,
  output wire        noc_out_valid,
  input  wire        noc_out_ready,
  input  wire [31:0] noc_in_flit,
  input  wire        noc_in_last,
  input  wire        noc_in_valid,
  output wire        noc_in_ready,

  // Interrupt
  // Interrupt request for software service.
  output wire irq,

  // AXI4 Write Address Channel (AW)
  input  wire [ 3:0] s_axi_awid,
  input  wire [13:0] s_axi_awaddr,
  input  wire [ 7:0] s_axi_awlen,
  input  wire [ 2:0] s_axi_awsize,
  input  wire [ 1:0] s_axi_awburst,
  input  wire        s_axi_awlock,
  input  wire [ 3:0] s_axi_awcache,
  input  wire [ 2:0] s_axi_awprot,
  input  wire [ 3:0] s_axi_awqos,
  input  wire [ 3:0] s_axi_awregion,
  input  wire        s_axi_awvalid,
  output wire        s_axi_awready,

  // AXI4 Write Data Channel (W)
  input  wire [31:0] s_axi_wdata,
  input  wire [ 3:0] s_axi_wstrb,
  input  wire        s_axi_wlast,
  input  wire        s_axi_wvalid,
  output wire        s_axi_wready,

  // AXI4 Write Response Channel (B)
  output wire [3:0] s_axi_bid,
  output wire [1:0] s_axi_bresp,
  output wire       s_axi_bvalid,
  input  wire       s_axi_bready,

  // AXI4 Read Address Channel (AR)
  input  wire [ 3:0] s_axi_arid,
  input  wire [13:0] s_axi_araddr,
  input  wire [ 7:0] s_axi_arlen,
  input  wire [ 2:0] s_axi_arsize,
  input  wire [ 1:0] s_axi_arburst,
  input  wire        s_axi_arlock,
  input  wire [ 3:0] s_axi_arcache,
  input  wire [ 2:0] s_axi_arprot,
  input  wire [ 3:0] s_axi_arqos,
  input  wire [ 3:0] s_axi_arregion,
  input  wire        s_axi_arvalid,
  output wire        s_axi_arready,

  // AXI4 Read Data Channel (R)
  output wire [ 3:0] s_axi_rid,
  output wire [31:0] s_axi_rdata,
  output wire [ 1:0] s_axi_rresp,
  output wire        s_axi_rlast,
  output wire        s_axi_rvalid,
  input  wire        s_axi_rready
);

  // Convert AXI4 bursts to individual MPI register accesses.
  localparam [2:0] STATE_WR_IDLE = 0;
  localparam [2:0] STATE_WR_DATA = 1;
  localparam [2:0] STATE_WR_SEND = 2;
  localparam [2:0] STATE_WR_WAIT = 3;
  localparam [2:0] STATE_WR_RESP = 4;
  localparam [2:0] STATE_WR_SKIP = 5;
  localparam [1:0] STATE_RD_IDLE = 0;
  localparam [1:0] STATE_RD_SEND = 1;
  localparam [1:0] STATE_RD_WAIT = 2;
  localparam [1:0] STATE_RD_ERROR = 3;
  localparam [1:0] OKAY = 2'b00;
  localparam [1:0] SLVERR = 2'b10;

  // Reset and AXI4 transfer signals driven or sampled by the testbench.
  wire rst = ~s_axi_aresetn;

  // Write burst progress and retained address information.
  reg  [ 2:0] wr_state;
  reg  [ 3:0] wr_id;
  reg  [13:0] wr_addr;
  reg  [ 2:0] wr_prot;
  reg  [ 7:0] wr_left;
  reg  [13:0] wr_mask;
  reg  [31:0] wr_data;
  reg         wr_invalid;
  reg         wr_error;
  reg         aw_pending;
  reg         w_pending;
  // Write channel handshake signals.
  wire        aw_ready;
  wire        w_ready;
  wire        b_valid;
  wire [ 1:0] b_resp;
  wire        b_ready;

  // Read burst progress and retained address information.
  reg  [ 1:0] rd_state;
  reg  [ 3:0] rd_id;
  reg  [13:0] rd_addr;
  reg  [ 2:0] rd_prot;
  reg  [ 7:0] rd_left;
  reg  [13:0] rd_mask;
  // Read channel handshake signals.
  wire        ar_valid;
  wire        ar_ready;
  wire [31:0] r_data;
  wire [ 1:0] r_resp;
  wire        r_valid;
  wire        r_ready;

  // For a word-aligned WRAP burst only the low address bits advance.
  function [13:0] burst_mask;
    // Burst type and encoded length.
    input [1:0] burst;
    input [7:0] len;
    begin
      case (burst)
        2'b00:   burst_mask = 14'h0000;
        2'b10:   burst_mask = {4'b0, len, 2'b00};
        default: burst_mask = 14'h3ffc;
      endcase
    end
  endfunction

  // Advance the burst address within the selected mask.
  function [13:0] next_addr;
    // Current address and burst wrap mask.
    input [13:0] addr;
    input [13:0] mask;
    begin
      next_addr = (addr & ~mask) | ((addr + 14'd4) & mask);
    end
  endfunction

  assign s_axi_awready = (wr_state == STATE_WR_IDLE);
  assign s_axi_wready  = (wr_state == STATE_WR_DATA);
  assign s_axi_bid     = wr_id;
  assign s_axi_bvalid  = (wr_state == STATE_WR_RESP);
  assign s_axi_bresp   = wr_error ? SLVERR : OKAY;
  assign b_ready       = (wr_state == STATE_WR_WAIT);

  // Translate each write beat into a separate peripheral transaction.
  always @(posedge s_axi_aclk) begin : p_write_burst
    if (rst) begin
      wr_state   <= STATE_WR_IDLE;
      aw_pending <= 1'b0;
      w_pending  <= 1'b0;
    end else begin
      case (wr_state)
        STATE_WR_IDLE:
        if (s_axi_awvalid) begin
          wr_id      <= s_axi_awid;
          wr_addr    <= s_axi_awaddr;
          wr_prot    <= s_axi_awprot;
          wr_left    <= s_axi_awlen;
          wr_mask    <= burst_mask(s_axi_awburst, s_axi_awlen);
          wr_invalid <= (s_axi_awsize != 2) || (s_axi_awaddr[1:0] != 0) || (s_axi_awburst == 3);
          wr_error   <= 1'b0;
          wr_state   <= STATE_WR_DATA;
        end

        STATE_WR_DATA:
        if (s_axi_wvalid) begin
          // Do not write a partial flit or advance the FIFO for an empty strobe.
          if (wr_invalid || (s_axi_wstrb != 4'hf) || (s_axi_wlast != (wr_left == 0))) begin
            if (wr_invalid || (s_axi_wstrb != 0) || (s_axi_wlast != (wr_left == 0))) wr_error <= 1'b1;
            wr_state <= STATE_WR_SKIP;
          end else begin
            wr_data    <= s_axi_wdata;
            aw_pending <= 1'b1;
            w_pending  <= 1'b1;
            wr_state   <= STATE_WR_SEND;
          end
        end

        STATE_WR_SEND: begin
          if (aw_ready) aw_pending <= 1'b0;
          if (w_ready) w_pending <= 1'b0;
          if ((!aw_pending || aw_ready) && (!w_pending || w_ready)) wr_state <= STATE_WR_WAIT;
        end

        STATE_WR_WAIT, STATE_WR_SKIP:
        if (b_valid || wr_state == STATE_WR_SKIP) begin
          if (b_valid && b_resp != OKAY) wr_error <= 1'b1;
          if (wr_left == 0) begin
            wr_state <= STATE_WR_RESP;
          end else begin
            wr_left  <= wr_left - 1'b1;
            wr_addr  <= next_addr(wr_addr, wr_mask);
            wr_state <= STATE_WR_DATA;
          end
        end

        STATE_WR_RESP: if (s_axi_bready) wr_state <= STATE_WR_IDLE;
        default:       wr_state <= STATE_WR_IDLE;
      endcase
    end
  end

  assign s_axi_arready = (rd_state == STATE_RD_IDLE);
  assign s_axi_rid     = rd_id;
  assign s_axi_rlast   = (rd_left == 0);
  assign s_axi_rvalid  = (rd_state == STATE_RD_ERROR) || ((rd_state == STATE_RD_WAIT) && r_valid);
  assign s_axi_rresp   = (rd_state == STATE_RD_ERROR) ? SLVERR : r_resp;
  assign s_axi_rdata   = (rd_state == STATE_RD_ERROR) ? 32'b0 : r_data;
  assign ar_valid      = (rd_state == STATE_RD_SEND);
  assign r_ready       = (rd_state == STATE_RD_WAIT) && s_axi_rready;

  // Hold read data and burst state while the receiver stalls.
  always @(posedge s_axi_aclk) begin : p_read_burst
    if (rst) begin
      rd_state <= STATE_RD_IDLE;
    end else begin
      case (rd_state)
        STATE_RD_IDLE:
        if (s_axi_arvalid) begin
          rd_id   <= s_axi_arid;
          rd_addr <= s_axi_araddr;
          rd_prot <= s_axi_arprot;
          rd_left <= s_axi_arlen;
          rd_mask <= burst_mask(s_axi_arburst, s_axi_arlen);
          if ((s_axi_arsize != 2) || (s_axi_araddr[1:0] != 0) || (s_axi_arburst == 3)) rd_state <= STATE_RD_ERROR;
          else rd_state <= STATE_RD_SEND;
        end

        STATE_RD_SEND: if (ar_ready) rd_state <= STATE_RD_WAIT;

        STATE_RD_WAIT, STATE_RD_ERROR:
        if (s_axi_rvalid && s_axi_rready) begin
          if (rd_left == 0) begin
            rd_state <= STATE_RD_IDLE;
          end else begin
            rd_left <= rd_left - 1'b1;
            rd_addr <= next_addr(rd_addr, rd_mask);
            if (rd_state == STATE_RD_WAIT) rd_state <= STATE_RD_SEND;
          end
        end

        default: rd_state <= STATE_RD_IDLE;
      endcase
    end
  end

  // Forward single-beat operations to the MPI adapter.
  peripheral_mpi_axi4 u_mpi_axi4 (
    .clk           (s_axi_aclk),
    .rst           (rst),
    .noc_out_flit  (noc_out_flit),
    .noc_out_last  (noc_out_last),
    .noc_out_valid (noc_out_valid),
    .noc_out_ready (noc_out_ready),
    .noc_in_flit   (noc_in_flit),
    .noc_in_last   (noc_in_last),
    .noc_in_valid  (noc_in_valid),
    .noc_in_ready  (noc_in_ready),
    .irq           (irq),
    .axi4_awaddr_i ({18'b0, wr_addr}),
    .axi4_awprot_i (wr_prot),
    .axi4_awvalid_i(aw_pending),
    .axi4_awready_o(aw_ready),
    .axi4_wdata_i  (wr_data),
    .axi4_wstrb_i  (4'hf),
    .axi4_wvalid_i (w_pending),
    .axi4_wready_o (w_ready),
    .axi4_bvalid_o (b_valid),
    .axi4_bresp_o  (b_resp),
    .axi4_bready_i (b_ready),
    .axi4_araddr_i ({18'b0, rd_addr}),
    .axi4_arprot_i (rd_prot),
    .axi4_arvalid_i(ar_valid),
    .axi4_arready_o(ar_ready),
    .axi4_rdata_o  (r_data),
    .axi4_rresp_o  (r_resp),
    .axi4_rvalid_o (r_valid),
    .axi4_rready_i (r_ready)
  );
endmodule
