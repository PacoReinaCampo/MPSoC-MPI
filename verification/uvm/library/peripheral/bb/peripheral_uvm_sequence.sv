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
//              UVM PERIPHERAL Sequence                                       //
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

// Exercise MPI loopback with directed bus transfers.
class peripheral_uvm_sequence extends uvm_sequence #(peripheral_uvm_sequence_item);
  `uvm_object_utils(peripheral_uvm_sequence)

  // Initialize the UVM object with its registered name.
  function new(
  // Instance name passed to the UVM base constructor.
               input string name = "peripheral_uvm_sequence");
    super.new(name);
  endfunction

  // Issue one request and wait for the driver to complete it.
  task send_op(input logic [BB_WE_WIDTH-1:0] we,  // Independent low and high byte strobes.
               input logic [BB_ADDR_WIDTH-1:0] addr,  // Target word address.
               input logic [BB_DATA_WIDTH-1:0] wdata,  // Payload supplied on writes.
               input logic [BB_DATA_WIDTH-1:0] exp_data,  // Expected readback value.
               input int post_delay = 0  // Idle cycles after completion.
                 );
    // Sequence item for the current operation.
    peripheral_uvm_sequence_item req;
    req = peripheral_uvm_sequence_item::type_id::create("req");
    start_item(req);
    req.we         = we;
    req.addr       = addr;
    req.wdata      = wdata;
    req.exp_data   = exp_data;
    req.post_delay = post_delay;
    finish_item(req);
  endtask

  // Exercise MPI loopback with directed bus transfers.
  task body();
    // 1. Read module count N=1
    this.send_op(2'b00, BB_BASE_WORD + 14'd0, 16'h0000, 16'h0001, 0);
    // 2. Enable endpoint 0 & check status
    this.send_op(2'b11, BB_BASE_WORD + 14'd2, 16'h0001, 16'h0000, 0);
    this.send_op(2'b00, BB_BASE_WORD + 14'd3, 16'h0000, 16'h0000, 0);
    // 3. Byte-lane writes (per_we[0], per_we[1])
    this.send_op(2'b11, BB_BASE_WORD + 14'd4, 16'h1234, 16'h0000, 0);
    this.send_op(2'b01, BB_BASE_WORD + 14'd4, 16'h00EF, 16'h0000, 0);
    this.send_op(2'b10, BB_BASE_WORD + 14'd4, 16'hBE00, 16'h0000, 0);
    this.send_op(2'b00, BB_BASE_WORD + 14'd4, 16'h0000, 16'hBEEF, 0);
    // 4. Send 2-flit 32-bit packet through NoC loopback
    this.send_op(2'b11, BB_BASE_WORD + 14'd4, 16'h0002, 16'h0000, 0);
    this.send_op(2'b11, BB_BASE_WORD + 14'd5, 16'h0000, 16'h0000, 0);
    this.send_op(2'b11, BB_BASE_WORD + 14'd4, 16'h0001, 16'h0000, 0);
    this.send_op(2'b11, BB_BASE_WORD + 14'd5, 16'hCAFE, 16'h0000, 0);
    this.send_op(2'b11, BB_BASE_WORD + 14'd4, 16'h0002, 16'h0000, 0);
    this.send_op(2'b11, BB_BASE_WORD + 14'd5, 16'hBEEF, 16'h0000, 6);
    // 5. Read status and 2-flit packet from ingress FIFO
    this.send_op(2'b00, BB_BASE_WORD + 14'd3, 16'h0000, 16'h0001, 0);
    this.send_op(2'b00, BB_BASE_WORD + 14'd6, 16'h0000, 16'h0002, 0);
    this.send_op(2'b00, BB_BASE_WORD + 14'd7, 16'h0000, 16'h0000, 0);
    this.send_op(2'b00, BB_BASE_WORD + 14'd6, 16'h0000, 16'h0001, 0);
    this.send_op(2'b00, BB_BASE_WORD + 14'd7, 16'h0000, 16'hCAFE, 0);
    this.send_op(2'b00, BB_BASE_WORD + 14'd6, 16'h0000, 16'h0002, 0);
    this.send_op(2'b00, BB_BASE_WORD + 14'd7, 16'h0000, 16'hBEEF, 0);
    // 6. Unselected address must drive 0x0000 (BackBone Bus OR-bus)
    this.send_op(2'b00, 14'h0010, 16'h0000, 16'h0000, 0);
  endtask
endclass
