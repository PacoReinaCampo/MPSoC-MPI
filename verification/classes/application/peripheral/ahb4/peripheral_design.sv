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
//              AMBA4 AHB-Lite Bus Interface                                  //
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

import peripheral_ahb4_pkg::*;

// Exercise the AHB MPI wrapper with a closed NoC loopback path.
module peripheral_design #(
  // Flit width, buffer size and number of MPI endpoints.
  parameter NOC_FLIT_WIDTH = 32,
  parameter SIZE           = 16,
  parameter N              = 1
) (
  // AHB request, data and handshake signals.
  input  logic        clk,
  input  logic        rst,
  input  logic        ahb4_hsel_i,
  input  logic [31:0] ahb4_haddr_i,
  input  logic [31:0] ahb4_hwdata_i,
  input  logic        ahb4_hwrite_i,
  input  logic [ 2:0] ahb4_hsize_i,
  input  logic [ 2:0] ahb4_hburst_i,
  input  logic [ 3:0] ahb4_hprot_i,
  input  logic [ 1:0] ahb4_htrans_i,
  input  logic        ahb4_hmastlock_i,
  output logic [31:0] ahb4_hrdata_o,
  output logic        ahb4_hready_o,
  output logic        ahb4_hresp_o,
  output logic        irq
);

  // Feed outgoing flits back to the input with the corresponding ready and valid signals.
  logic [N*NOC_FLIT_WIDTH-1:0] noc_loop_flit;
  logic [N               -1:0] noc_loop_last;
  logic [N               -1:0] noc_loop_valid;
  logic [N               -1:0] noc_loop_ready;

  // Loop all output channels back to their matching input channels.
  peripheral_mpi_ahb4 #(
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

    .ahb4_hsel_i     (ahb4_hsel_i),
    .ahb4_haddr_i    (ahb4_haddr_i),
    .ahb4_hwdata_i   (ahb4_hwdata_i),
    .ahb4_hwrite_i   (ahb4_hwrite_i),
    .ahb4_hsize_i    (ahb4_hsize_i),
    .ahb4_hburst_i   (ahb4_hburst_i),
    .ahb4_hprot_i    (ahb4_hprot_i),
    .ahb4_htrans_i   (ahb4_htrans_i),
    .ahb4_hmastlock_i(ahb4_hmastlock_i),
    .ahb4_hrdata_o   (ahb4_hrdata_o),
    .ahb4_hready_o   (ahb4_hready_o),
    .ahb4_hresp_o    (ahb4_hresp_o),

    .irq(irq)
  );
endmodule
