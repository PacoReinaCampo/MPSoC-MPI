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
//              Classes PERIPHERAL Generator                                  //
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

class peripheral_generator;
  mailbox #(peripheral_transaction) gen2drv;
  int count;

  function new(mailbox #(peripheral_transaction) gen2drv);
    this.gen2drv = gen2drv;
    this.count   = 21;
  endfunction

  task run();
    // 1. Read module count N=1
    gen2drv.put(new(2'b00, BB_BASE_WORD + 14'd0, 16'h0000, 16'h0001, 0));
    // 2. Enable endpoint 0 & check status
    gen2drv.put(new(2'b11, BB_BASE_WORD + 14'd2, 16'h0001, 16'h0000, 0));
    gen2drv.put(new(2'b00, BB_BASE_WORD + 14'd3, 16'h0000, 16'h0000, 0));
    // 3. Byte-lane writes (per_we[0], per_we[1])
    gen2drv.put(new(2'b11, BB_BASE_WORD + 14'd4, 16'h1234, 16'h0000, 0));
    gen2drv.put(new(2'b01, BB_BASE_WORD + 14'd4, 16'h00EF, 16'h0000, 0));
    gen2drv.put(new(2'b10, BB_BASE_WORD + 14'd4, 16'hBE00, 16'h0000, 0));
    gen2drv.put(new(2'b00, BB_BASE_WORD + 14'd4, 16'h0000, 16'hBEEF, 0));
    // 4. Send 2-flit 32-bit packet through NoC loopback
    gen2drv.put(new(2'b11, BB_BASE_WORD + 14'd4, 16'h0002, 16'h0000, 0));
    gen2drv.put(new(2'b11, BB_BASE_WORD + 14'd5, 16'h0000, 16'h0000, 0));
    gen2drv.put(new(2'b11, BB_BASE_WORD + 14'd4, 16'h0001, 16'h0000, 0));
    gen2drv.put(new(2'b11, BB_BASE_WORD + 14'd5, 16'hCAFE, 16'h0000, 0));
    gen2drv.put(new(2'b11, BB_BASE_WORD + 14'd4, 16'h0002, 16'h0000, 0));
    gen2drv.put(new(2'b11, BB_BASE_WORD + 14'd5, 16'hBEEF, 16'h0000, 6));
    // 5. Read status and 2-flit packet from ingress FIFO
    gen2drv.put(new(2'b00, BB_BASE_WORD + 14'd3, 16'h0000, 16'h0001, 0));
    gen2drv.put(new(2'b00, BB_BASE_WORD + 14'd6, 16'h0000, 16'h0002, 0));
    gen2drv.put(new(2'b00, BB_BASE_WORD + 14'd7, 16'h0000, 16'h0000, 0));
    gen2drv.put(new(2'b00, BB_BASE_WORD + 14'd6, 16'h0000, 16'h0001, 0));
    gen2drv.put(new(2'b00, BB_BASE_WORD + 14'd7, 16'h0000, 16'hCAFE, 0));
    gen2drv.put(new(2'b00, BB_BASE_WORD + 14'd6, 16'h0000, 16'h0002, 0));
    gen2drv.put(new(2'b00, BB_BASE_WORD + 14'd7, 16'h0000, 16'hBEEF, 0));
    // 6. Unselected address must drive 0x0000 (BackBone Bus OR-bus)
    gen2drv.put(new(2'b00, 14'h0010,             16'h0000, 16'h0000, 0));
  endtask
endclass
