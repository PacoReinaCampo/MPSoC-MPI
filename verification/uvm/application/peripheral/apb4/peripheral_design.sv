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
//              UVM PERIPHERAL Design Wrapper                                 //
//              AMBA4 APB4 Bus Interface                                      //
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

import peripheral_apb4_pkg::*;

// Exercise the APB MPI wrapper with a closed NoC loopback path.
module peripheral_design #(
  // Flit width, buffer size and number of MPI endpoints.
  parameter NOC_FLIT_WIDTH = 32,
  parameter SIZE           = 16,
  parameter N              = 1
) (
  // APB request, data and handshake signals.
  input  logic        clk,
  input  logic        rst,
  input  logic        apb4_psel_i,
  input  logic        apb4_penable_i,
  input  logic [31:0] apb4_paddr_i,
  input  logic        apb4_pwrite_i,
  input  logic [31:0] apb4_pwdata_i,
  input  logic [ 3:0] apb4_pstrb_i,
  input  logic [ 2:0] apb4_pprot_i,
  output logic [31:0] apb4_prdata_o,
  output logic        apb4_pready_o,
  output logic        apb4_pslverr_o,
  output logic        irq
);

  // Feed outgoing flits back to the input with the corresponding ready and valid signals.
  logic [N*NOC_FLIT_WIDTH-1:0] noc_loop_flit;
  logic [N               -1:0] noc_loop_last;
  logic [N               -1:0] noc_loop_valid;
  logic [N               -1:0] noc_loop_ready;

  // Loop all output channels back to their matching input channels.
  peripheral_mpi_apb4 #(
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

    .apb4_psel_i   (apb4_psel_i),
    .apb4_penable_i(apb4_penable_i),
    .apb4_paddr_i  (apb4_paddr_i),
    .apb4_pwrite_i (apb4_pwrite_i),
    .apb4_pwdata_i (apb4_pwdata_i),
    .apb4_pstrb_i  (apb4_pstrb_i),
    .apb4_pprot_i  (apb4_pprot_i),
    .apb4_prdata_o (apb4_prdata_o),
    .apb4_pready_o (apb4_pready_o),
    .apb4_pslverr_o(apb4_pslverr_o),

    .irq(irq)
  );
endmodule
