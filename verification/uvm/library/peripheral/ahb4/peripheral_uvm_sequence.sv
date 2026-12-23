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
//              AMBA4 AHB-Lite Bus Interface                                  //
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
  task send_op(input logic we,  // Write control for this operation.
               input logic [31:0] addr,  // Target bus address.
               input logic [31:0] wdata,  // Payload supplied on writes.
               input logic [31:0] exp_data,  // Expected readback value.
               input logic exp_err,  // Expected error status.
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
    req.exp_err    = exp_err;
    req.post_delay = post_delay;
    finish_item(req);
  endtask

  // Exercise MPI loopback with directed bus transfers.
  task body();
    this.send_op(1'b0, 32'h00000000, 32'h00000000, 32'h00000001, 1'b0, 0);
    this.send_op(1'b1, 32'h00002004, 32'h00000001, 32'h00000000, 1'b0, 0);
    this.send_op(1'b0, 32'h00002004, 32'h00000000, 32'h00000000, 1'b0, 0);
    this.send_op(1'b1, 32'h00002000, 32'h00000002, 32'h00000000, 1'b0, 0);
    this.send_op(1'b1, 32'h00002000, 32'hCAFE0001, 32'h00000000, 1'b0, 0);
    this.send_op(1'b1, 32'h00002000, 32'hBEEF0002, 32'h00000000, 1'b0, 6);
    this.send_op(1'b0, 32'h00002000, 32'h00000000, 32'h00000002, 1'b0, 0);
    this.send_op(1'b0, 32'h00002000, 32'h00000000, 32'hCAFE0001, 1'b0, 0);
    this.send_op(1'b0, 32'h00002000, 32'h00000000, 32'hBEEF0002, 1'b0, 0);
    this.send_op(1'b0, 32'h00002008, 32'h00000000, 32'h00000000, 1'b1, 0);
  endtask
endclass
