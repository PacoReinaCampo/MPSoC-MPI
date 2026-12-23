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
//              TileLink Bus Interface                                        //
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

import peripheral_tl_pkg::*;

// Exercise the TileLink MPI wrapper with a closed NoC loopback path.
module peripheral_design #(
  // Flit width, buffer size and number of MPI endpoints.
  parameter NOC_FLIT_WIDTH = 32,
  parameter SIZE           = 16,
  parameter N              = 1
) (
  // TileLink request, data and handshake signals.
  input  logic        clk,
  input  logic        rst,
  input  logic [ 2:0] tl_a_opcode_i,
  input  logic [ 2:0] tl_a_param_i,
  input  logic [ 1:0] tl_a_size_i,
  input  logic [ 7:0] tl_a_source_i,
  input  logic [31:0] tl_a_address_i,
  input  logic [ 3:0] tl_a_mask_i,
  input  logic [31:0] tl_a_data_i,
  input  logic        tl_a_corrupt_i,
  input  logic        tl_a_valid_i,
  output logic        tl_a_ready_o,
  output logic [ 2:0] tl_d_opcode_o,
  output logic [ 1:0] tl_d_param_o,
  output logic [ 1:0] tl_d_size_o,
  output logic [ 7:0] tl_d_source_o,
  output logic [ 0:0] tl_d_sink_o,
  output logic        tl_d_denied_o,
  output logic [31:0] tl_d_data_o,
  output logic        tl_d_corrupt_o,
  output logic        tl_d_valid_o,
  input  logic        tl_d_ready_i,
  output logic        irq
);

  // Feed outgoing flits back to the input with the corresponding ready and valid signals.
  logic [N*NOC_FLIT_WIDTH-1:0] noc_loop_flit;
  logic [N               -1:0] noc_loop_last;
  logic [N               -1:0] noc_loop_valid;
  logic [N               -1:0] noc_loop_ready;

  // Loop all output channels back to their matching input channels.
  peripheral_mpi_tl #(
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

    .tl_a_opcode_i (tl_a_opcode_i),
    .tl_a_param_i  (tl_a_param_i),
    .tl_a_size_i   (tl_a_size_i),
    .tl_a_source_i (tl_a_source_i),
    .tl_a_address_i(tl_a_address_i),
    .tl_a_mask_i   (tl_a_mask_i),
    .tl_a_data_i   (tl_a_data_i),
    .tl_a_corrupt_i(tl_a_corrupt_i),
    .tl_a_valid_i  (tl_a_valid_i),
    .tl_a_ready_o  (tl_a_ready_o),
    .tl_d_opcode_o (tl_d_opcode_o),
    .tl_d_param_o  (tl_d_param_o),
    .tl_d_size_o   (tl_d_size_o),
    .tl_d_source_o (tl_d_source_o),
    .tl_d_sink_o   (tl_d_sink_o),
    .tl_d_denied_o (tl_d_denied_o),
    .tl_d_data_o   (tl_d_data_o),
    .tl_d_corrupt_o(tl_d_corrupt_o),
    .tl_d_valid_o  (tl_d_valid_o),
    .tl_d_ready_i  (tl_d_ready_i),

    .irq(irq)
  );
endmodule
