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

module peripheral_mpi_ahb4 #(
  parameter PLEN = 32,
  parameter XLEN = 32,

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

  input             ahb4_hsel_i,
  input  [PLEN-1:0] ahb4_haddr_i,
  input  [XLEN-1:0] ahb4_hwdata_i,
  input             ahb4_hwrite_i,
  input  [     2:0] ahb4_hsize_i,
  input  [     2:0] ahb4_hburst_i,
  input  [     3:0] ahb4_hprot_i,
  input  [     1:0] ahb4_htrans_i,
  input             ahb4_hmastlock_i,

  output [XLEN-1:0] ahb4_hrdata_o,
  output            ahb4_hready_o,
  output            ahb4_hresp_o,

  output irq
);

  //////////////////////////////////////////////////////////////////////////////
  // Variables
  //////////////////////////////////////////////////////////////////////////////

  // AHB-Lite address phase pipeline registers
  reg        ahb_valid;
  reg [31:0] ahb_addr;
  reg        ahb_write;
  reg        ahb_err_cycle;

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

  // AHB-Lite two-phase (address/data) slave protocol with 2-cycle ERROR response
  always @(posedge clk) begin
    if (rst) begin
      ahb_valid     <= 1'b0;
      ahb_addr      <= 32'h0;
      ahb_write     <= 1'b0;
      ahb_err_cycle <= 1'b0;
    end else begin
      if (ahb_err_cycle) begin
        ahb_err_cycle <= 1'b0;
        ahb_valid     <= ahb4_hsel_i & ahb4_htrans_i[1];
        if (ahb4_hsel_i & ahb4_htrans_i[1]) begin
          ahb_addr  <= ahb4_haddr_i[31:0];
          ahb_write <= ahb4_hwrite_i;
        end
      end else if (ahb_valid & bus_err) begin
        ahb_err_cycle <= 1'b1;
        ahb_valid     <= 1'b0;
      end else if (ahb4_hready_o) begin
        ahb_valid <= ahb4_hsel_i & ahb4_htrans_i[1];
        if (ahb4_hsel_i & ahb4_htrans_i[1]) begin
          ahb_addr  <= ahb4_haddr_i[31:0];
          ahb_write <= ahb4_hwrite_i;
        end
      end
    end
  end

  assign bus_addr      = ahb_addr;
  assign bus_we        = ahb_write;
  assign bus_en        = ahb_valid & ~ahb_err_cycle;
  assign bus_data_in   = ahb4_hwdata_i[31:0];
  assign ahb4_hrdata_o = bus_data_out;
  assign ahb4_hresp_o  = ahb_err_cycle | (ahb_valid & bus_err);
  assign ahb4_hready_o = ahb_err_cycle ? 1'b1 : (ahb_valid ? (bus_ack & ~bus_err) : 1'b1);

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
