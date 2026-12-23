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
//              BackBone Bus Interface                                        //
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

import peripheral_bb_pkg::*;

// Exercise the Backbone MPI wrapper with a closed NoC loopback path.
module peripheral_design #(
  // Register base, flit width, buffer size and endpoint count.
  parameter [14:0] BASE_ADDR      = BB_BASE_ADDR,
  parameter        NOC_FLIT_WIDTH = 32,
  parameter        SIZE           = 16,
  parameter        N              = 1
) (
  // Backbone response and status signals.
  output logic [BB_DATA_WIDTH-1:0] per_dout,
  output logic                     irq,
  input  logic                     mclk,
  input  logic [BB_ADDR_WIDTH-1:0] per_addr,
  input  logic [BB_DATA_WIDTH-1:0] per_din,
  input  logic                     per_en,
  input  logic [  BB_WE_WIDTH-1:0] per_we,
  input  logic                     puc_rst
);

  // Feed outgoing flits back to the input with the corresponding ready and valid signals.
  logic [N*NOC_FLIT_WIDTH-1:0] noc_loop_flit;
  logic [N               -1:0] noc_loop_last;
  logic [N               -1:0] noc_loop_valid;
  logic [N               -1:0] noc_loop_ready;

  // Loop all output channels back to their matching input channels.
  peripheral_mpi_bb #(
    .BASE_ADDR     (BASE_ADDR),
    .NOC_FLIT_WIDTH(NOC_FLIT_WIDTH),
    .SIZE          (SIZE),
    .N             (N)
  ) u_dut (
    .mclk   (mclk),
    .puc_rst(puc_rst),

    .noc_out_flit (noc_loop_flit),
    .noc_out_last (noc_loop_last),
    .noc_out_valid(noc_loop_valid),
    .noc_out_ready(noc_loop_ready),

    .noc_in_flit (noc_loop_flit),
    .noc_in_last (noc_loop_last),
    .noc_in_valid(noc_loop_valid),
    .noc_in_ready(noc_loop_ready),

    .per_addr(per_addr),
    .per_din (per_din),
    .per_en  (per_en),
    .per_we  (per_we),
    .per_dout(per_dout),

    .irq(irq)
  );
endmodule
