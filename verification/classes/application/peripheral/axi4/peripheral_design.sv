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
//              MPSoC-MPI Verification                                        //
//              Classes PERIPHERAL Design Wrapper                             //
//              AMBA4 AXI4-Lite Bus Interface                                 //
//                                                                            //
////////////////////////////////////////////////////////////////////////////////
// Copyright (c) 2022-2025 by the author(s)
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
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>

import peripheral_axi4_pkg::*;

// Exercise the AXI4 MPI wrapper with a closed NoC loopback path.
module peripheral_design #(
  // Flit width, buffer size and number of MPI endpoints.
  parameter NOC_FLIT_WIDTH = 32,
  parameter SIZE           = 16,
  parameter N              = 1
) (
  // AXI4 request, data and handshake signals.
  input  logic        clk,
  input  logic        rst,
  input  logic [31:0] axi4_awaddr_i,
  input  logic [ 2:0] axi4_awprot_i,
  input  logic        axi4_awvalid_i,
  output logic        axi4_awready_o,
  input  logic [31:0] axi4_wdata_i,
  input  logic [ 3:0] axi4_wstrb_i,
  input  logic        axi4_wvalid_i,
  output logic        axi4_wready_o,
  output logic [ 1:0] axi4_bresp_o,
  output logic        axi4_bvalid_o,
  input  logic        axi4_bready_i,
  input  logic [31:0] axi4_araddr_i,
  input  logic [ 2:0] axi4_arprot_i,
  input  logic        axi4_arvalid_i,
  output logic        axi4_arready_o,
  output logic [31:0] axi4_rdata_o,
  output logic [ 1:0] axi4_rresp_o,
  output logic        axi4_rvalid_o,
  input  logic        axi4_rready_i,
  output logic        irq
);

  // Feed outgoing flits back to the input with the corresponding ready and valid signals.
  logic [N*NOC_FLIT_WIDTH-1:0] noc_loop_flit;
  logic [N               -1:0] noc_loop_last;
  logic [N               -1:0] noc_loop_valid;
  logic [N               -1:0] noc_loop_ready;

  // Loop all output channels back to their matching input channels.
  peripheral_mpi_axi4 #(
    .NOC_FLIT_WIDTH(NOC_FLIT_WIDTH),
    .SIZE          (SIZE),
    .N             (N)
  ) u_dut (
    .clk(clk),
    .rst(rst),

    .noc_out_flit (noc_loop_flit),
    .noc_out_last (noc_loop_last),
    .noc_out_valid(noc_loop_valid),
    .noc_out_ready(noc_loop_ready),

    .noc_in_flit (noc_loop_flit),
    .noc_in_last (noc_loop_last),
    .noc_in_valid(noc_loop_valid),
    .noc_in_ready(noc_loop_ready),

    .axi4_awaddr_i (axi4_awaddr_i),
    .axi4_awprot_i (axi4_awprot_i),
    .axi4_awvalid_i(axi4_awvalid_i),
    .axi4_awready_o(axi4_awready_o),
    .axi4_wdata_i  (axi4_wdata_i),
    .axi4_wstrb_i  (axi4_wstrb_i),
    .axi4_wvalid_i (axi4_wvalid_i),
    .axi4_wready_o (axi4_wready_o),
    .axi4_bresp_o  (axi4_bresp_o),
    .axi4_bvalid_o (axi4_bvalid_o),
    .axi4_bready_i (axi4_bready_i),
    .axi4_araddr_i (axi4_araddr_i),
    .axi4_arprot_i (axi4_arprot_i),
    .axi4_arvalid_i(axi4_arvalid_i),
    .axi4_arready_o(axi4_arready_o),
    .axi4_rdata_o  (axi4_rdata_o),
    .axi4_rresp_o  (axi4_rresp_o),
    .axi4_rvalid_o (axi4_rvalid_o),
    .axi4_rready_i (axi4_rready_i),

    .irq(irq)
  );
endmodule
