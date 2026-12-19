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

module peripheral_mpi_tl_verilog (
  // Common and peripheral signals
  input  wire         clk,
  input  wire         rst,
  output wire [ 31:0] noc_out_flit,
  output wire [  0:0] noc_out_last,
  output wire [  0:0] noc_out_valid,
  input  wire [  0:0] noc_out_ready,
  input  wire [ 31:0] noc_in_flit,
  input  wire [  0:0] noc_in_last,
  input  wire [  0:0] noc_in_valid,
  output wire [  0:0] noc_in_ready,
  output wire         irq,

  // TileLink slave interface
  input  wire [  2:0] s_tl_a_opcode,
  input  wire [  2:0] s_tl_a_param,
  input  wire [  1:0] s_tl_a_size,
  input  wire [  7:0] s_tl_a_source,
  input  wire [ 31:0] s_tl_a_address,
  input  wire [  3:0] s_tl_a_mask,
  input  wire [ 31:0] s_tl_a_data,
  input  wire         s_tl_a_corrupt,
  input  wire         s_tl_a_valid,
  output wire         s_tl_a_ready,
  output wire [  2:0] s_tl_d_opcode,
  output wire [  1:0] s_tl_d_param,
  output wire [  1:0] s_tl_d_size,
  output wire [  7:0] s_tl_d_source,
  output wire [  0:0] s_tl_d_sink,
  output wire         s_tl_d_denied,
  output wire [ 31:0] s_tl_d_data,
  output wire         s_tl_d_corrupt,
  output wire         s_tl_d_valid,
  input  wire         s_tl_d_ready
);

  peripheral_mpi_tl u_peripheral (
    .clk                    (clk),
    .rst                    (rst),
    .noc_out_flit           (noc_out_flit),
    .noc_out_last           (noc_out_last),
    .noc_out_valid          (noc_out_valid),
    .noc_out_ready          (noc_out_ready),
    .noc_in_flit            (noc_in_flit),
    .noc_in_last            (noc_in_last),
    .noc_in_valid           (noc_in_valid),
    .noc_in_ready           (noc_in_ready),
    .tl_a_opcode_i          (s_tl_a_opcode),
    .tl_a_param_i           (s_tl_a_param),
    .tl_a_size_i            (s_tl_a_size),
    .tl_a_source_i          (s_tl_a_source),
    .tl_a_address_i         (s_tl_a_address),
    .tl_a_mask_i            (s_tl_a_mask),
    .tl_a_data_i            (s_tl_a_data),
    .tl_a_corrupt_i         (s_tl_a_corrupt),
    .tl_a_valid_i           (s_tl_a_valid),
    .tl_a_ready_o           (s_tl_a_ready),
    .tl_d_opcode_o          (s_tl_d_opcode),
    .tl_d_param_o           (s_tl_d_param),
    .tl_d_size_o            (s_tl_d_size),
    .tl_d_source_o          (s_tl_d_source),
    .tl_d_sink_o            (s_tl_d_sink),
    .tl_d_denied_o          (s_tl_d_denied),
    .tl_d_data_o            (s_tl_d_data),
    .tl_d_corrupt_o         (s_tl_d_corrupt),
    .tl_d_valid_o           (s_tl_d_valid),
    .tl_d_ready_i           (s_tl_d_ready),
    .irq                    (irq)
  );

endmodule
