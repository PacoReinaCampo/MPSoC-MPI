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
//              Package                                                       //
//              Bus Functional Model                                          //
//              BackBone Bus Interface                                        //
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

// Share the BackBone interface widths and protocol definitions.
package peripheral_bb_pkg;

  //////////////////////////////////////////////////////////////////////////////
  // Constants
  //////////////////////////////////////////////////////////////////////////////

  // Address bus (BackBone Bus 14-bit word address)
  localparam AW = 14;

  // Data bus (BackBone Bus 16-bit data)
  localparam DW = 16;

  // Write enable bus (BackBone Bus 2-bit byte write strobes)
  localparam WW = 2;

  // Memory size in bytes (14-bit word address = 32 KiB)
  localparam MEMORY_SIZE = 32'h00008000;

  // BackBone Bus peripheral parameters
  localparam BB_ADDR_WIDTH = 14;
  localparam BB_DATA_WIDTH = 16;
  localparam BB_WE_WIDTH = 2;
  localparam [14:0] BB_BASE_ADDR = 15'h0190;
  localparam [13:0] BB_BASE_WORD = BB_BASE_ADDR[14:1];
  localparam BB_DEC_WD = 3;

  // BackBone interface constants and bit widths.
  localparam [1:0] BB_CNTRL1 = 2'd0;
  localparam [1:0] BB_CNTRL2 = 2'd1;
  localparam [1:0] BB_CNTRL3 = 2'd2;
  localparam [1:0] BB_CNTRL4 = 2'd3;

  // MPI BackBone 16-bit register offsets (word offsets from BB_BASE_WORD)
  localparam BB_MPI_DEC_WD = 4;
  localparam [2:0] BB_MPI_INFO = 3'd0;
  localparam [2:0] BB_MPI_EP_SEL = 3'd1;
  localparam [2:0] BB_MPI_CTRL = 3'd2;
  localparam [2:0] BB_MPI_STAT = 3'd3;
  localparam [2:0] BB_MPI_TX_LO = 3'd4;
  localparam [2:0] BB_MPI_TX_HI = 3'd5;
  localparam [2:0] BB_MPI_RX_LO = 3'd6;
  localparam [2:0] BB_MPI_RX_HI = 3'd7;

endpackage
