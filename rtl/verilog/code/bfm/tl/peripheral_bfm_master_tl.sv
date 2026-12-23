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
//              Peripheral-BFM for MPSoC                                      //
//              Bus Functional Model for MPSoC                                //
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
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>

// Declare the TileLink master pinout without a behavioral implementation.
module peripheral_bfm_master_tl #(
  parameter TL_AW    = 32,                         // Address width in bits
  parameter TL_DW    = 32,                         // Data width in bits
  parameter TL_SRCW  = 8,                          // Source id width in bits
  parameter TL_SINKW = 1,                          // Sink id width in bits
  parameter TL_DBW   = (TL_DW >> 3),               // Data mask width in bits
  parameter TL_SZW   = $clog2($clog2(TL_DBW) + 1)  // Size width in bits
) (
  // Global Signals
  input wire clk,
  input wire reset,

  // Channel A Signals (Mandatory)
  output reg  [         2:0] a_opcode,
  output reg  [         2:0] a_param,
  output reg  [TL_SZW  -1:0] a_size,
  output reg  [TL_SRCW -1:0] a_source,
  output reg  [TL_AW   -1:0] a_address,
  output reg  [TL_DBW  -1:0] a_mask,
  output reg  [TL_DW   -1:0] a_data,
  output reg                 a_corrupt,
  output reg                 a_valid,
  input  wire                a_ready,

  // Channel B Signals (TL-C only)
  input  wire [         2:0] b_opcode,
  input  wire [         2:0] b_param,
  input  wire [TL_SZW  -1:0] b_size,
  input  wire [TL_SRCW -1:0] b_source,
  input  wire [TL_AW   -1:0] b_address,
  input  wire [TL_DBW  -1:0] b_mask,
  input  wire [TL_DW   -1:0] b_data,
  input  wire                b_corrupt,
  input  wire                b_valid,
  output reg                 b_ready,

  // Channel C Signals (TL-C only)
  output reg  [         2:0] c_opcode,
  output reg  [         2:0] c_param,
  output reg  [TL_SZW  -1:0] c_size,
  output reg  [TL_SRCW -1:0] c_source,
  output reg  [TL_AW   -1:0] c_address,
  output reg  [TL_DW   -1:0] c_data,
  output reg                 c_corrupt,
  output reg                 c_valid,
  input  wire                c_ready,

  // Channel D Signals (Mandatory)
  input  wire [         2:0] d_opcode,
  input  wire [         1:0] d_param,
  input  wire [TL_SZW  -1:0] d_size,
  input  wire [TL_SRCW -1:0] d_source,
  input  wire [TL_SINKW-1:0] d_sink,
  input  wire                d_denied,
  input  wire [TL_DW   -1:0] d_data,
  input  wire                d_corrupt,
  input  wire                d_valid,
  output reg                 d_ready,

  // Channel E Signals (TL-C only)
  output reg  [TL_SINKW-1:0] e_sink,
  output reg                 e_valid,
  input  wire                e_ready
);
endmodule  // peripheral_bfm_master_tl
