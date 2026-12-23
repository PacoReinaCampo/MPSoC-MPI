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
//              Classes PERIPHERAL Transaction                                //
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

// Carry the bus operation, reference data and delay after completion.
class peripheral_transaction;
  // Access direction, payload, expected response and post-transfer delay.
  logic [  BB_WE_WIDTH-1:0] we;
  logic [BB_ADDR_WIDTH-1:0] addr;
  logic [BB_DATA_WIDTH-1:0] wdata;
  logic [BB_DATA_WIDTH-1:0] rdata;
  logic [BB_DATA_WIDTH-1:0] exp_data;
  int                       post_delay;

  // Initialize the operation and its expected return values.
  function new(input logic [BB_WE_WIDTH-1:0] we = 2'b00,  // Independent low and high byte strobes.
               input logic [BB_ADDR_WIDTH-1:0] addr = '0,  // Target word address.
               input logic [BB_DATA_WIDTH-1:0] wdata = '0,  // Payload supplied on writes.
               input logic [BB_DATA_WIDTH-1:0] exp_data = '0,  // Expected readback value.
               input int post_delay = 0  // Idle cycles after completion.
                 );
    this.we         = we;
    this.addr       = addr;
    this.wdata      = wdata;
    this.exp_data   = exp_data;
    this.post_delay = post_delay;
  endfunction
endclass
