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
//              APB4 Bus Interface                                            //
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

module peripheral_mpi_apb4_verilog (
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

  // APB4 slave interface
  input  wire         s_apb4_psel,
  input  wire         s_apb4_penable,
  input  wire [ 31:0] s_apb4_paddr,
  input  wire         s_apb4_pwrite,
  input  wire [ 31:0] s_apb4_pwdata,
  input  wire [  3:0] s_apb4_pstrb,
  input  wire [  2:0] s_apb4_pprot,
  output wire [ 31:0] s_apb4_prdata,
  output wire         s_apb4_pready,
  output wire         s_apb4_pslverr
);

  peripheral_mpi_apb4 u_peripheral (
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
    .apb4_psel_i            (s_apb4_psel),
    .apb4_penable_i         (s_apb4_penable),
    .apb4_paddr_i           (s_apb4_paddr),
    .apb4_pwrite_i          (s_apb4_pwrite),
    .apb4_pwdata_i          (s_apb4_pwdata),
    .apb4_pstrb_i           (s_apb4_pstrb),
    .apb4_pprot_i           (s_apb4_pprot),
    .apb4_prdata_o          (s_apb4_prdata),
    .apb4_pready_o          (s_apb4_pready),
    .apb4_pslverr_o         (s_apb4_pslverr),
    .irq                    (irq)
  );

endmodule
