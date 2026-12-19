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
//              BB Bus Interface                                              //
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

module peripheral_mpi_bb_verilog (
  // Common and peripheral signals
  input  wire         mclk,
  input  wire         puc_rst,
  output wire [ 31:0] noc_out_flit,
  output wire [  0:0] noc_out_last,
  output wire [  0:0] noc_out_valid,
  input  wire [  0:0] noc_out_ready,
  input  wire [ 31:0] noc_in_flit,
  input  wire [  0:0] noc_in_last,
  input  wire [  0:0] noc_in_valid,
  output wire [  0:0] noc_in_ready,
  output wire         irq,

  // BB slave interface
  input  wire [ 13:0] s_bb_addr,
  input  wire [ 15:0] s_bb_din,
  input  wire         s_bb_en,
  input  wire [  1:0] s_bb_we,
  output wire [ 15:0] s_bb_dout
);

  peripheral_mpi_bb u_peripheral (
    .mclk                   (mclk),
    .puc_rst                (puc_rst),
    .noc_out_flit           (noc_out_flit),
    .noc_out_last           (noc_out_last),
    .noc_out_valid          (noc_out_valid),
    .noc_out_ready          (noc_out_ready),
    .noc_in_flit            (noc_in_flit),
    .noc_in_last            (noc_in_last),
    .noc_in_valid           (noc_in_valid),
    .noc_in_ready           (noc_in_ready),
    .per_addr               (s_bb_addr),
    .per_din                (s_bb_din),
    .per_en                 (s_bb_en),
    .per_we                 (s_bb_we),
    .per_dout               (s_bb_dout),
    .irq                    (irq)
  );

endmodule
