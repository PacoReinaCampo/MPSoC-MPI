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
//              Classes PERIPHERAL Interface                                  //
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

// Share the TileLink clock and transfer signals between test components.
interface peripheral_design_if (
  // Bus clock supplied by the testbench.
  input logic clk
);
  // TileLink request and response signals shared with the DUT.
  logic        rst;
  logic [ 2:0] tl_a_opcode_i;
  logic [ 2:0] tl_a_param_i;
  logic [ 1:0] tl_a_size_i;
  logic [ 7:0] tl_a_source_i;
  logic [31:0] tl_a_address_i;
  logic [ 3:0] tl_a_mask_i;
  logic [31:0] tl_a_data_i;
  logic        tl_a_corrupt_i;
  logic        tl_a_valid_i;
  logic        tl_a_ready_o;
  logic [ 2:0] tl_d_opcode_o;
  logic [ 1:0] tl_d_param_o;
  logic [ 1:0] tl_d_size_o;
  logic [ 7:0] tl_d_source_o;
  logic [ 0:0] tl_d_sink_o;
  logic        tl_d_denied_o;
  logic [31:0] tl_d_data_o;
  logic        tl_d_corrupt_o;
  logic        tl_d_valid_o;
  logic        tl_d_ready_i;
  logic        irq;

  // Initialize request signals and release reset on a falling clock edge.
  task automatic reset_bus;
    rst            = 1'b1;
    tl_a_opcode_i  = OPCODE_TL_A_GET;
    tl_a_param_i   = 3'b000;
    tl_a_size_i    = 2'd2;
    tl_a_source_i  = 8'h00;
    tl_a_address_i = 32'h0;
    tl_a_mask_i    = 4'hF;
    tl_a_data_i    = 32'h0;
    tl_a_corrupt_i = 1'b0;
    tl_a_valid_i   = 1'b0;
    tl_d_ready_i   = 1'b1;
    repeat (3) @(negedge clk);
    rst = 1'b0;
    @(negedge clk);
  endtask

  // Issue one TileLink operation and sample the response.
  task automatic bus_xfer(input logic we,  // Write control for this operation.
                          input logic [31:0] addr,  // Target bus address.
                          input logic [31:0] wdata,  // Payload supplied on writes.
                          output logic [31:0] rdata,  // Captured read response.
                          output logic err  // Error reported by the target.
                            );
    @(negedge clk);
    tl_a_opcode_i  = we ? OPCODE_TL_A_PUT_FULL_DATA : OPCODE_TL_A_GET;
    tl_a_size_i    = 2'd2;
    tl_a_source_i  = 8'h5A;
    tl_a_address_i = addr;
    tl_a_mask_i    = 4'hF;
    tl_a_data_i    = wdata;
    tl_a_corrupt_i = 1'b0;
    tl_a_valid_i   = 1'b1;
    tl_d_ready_i   = 1'b1;
    @(posedge clk);
    @(negedge clk);
    tl_a_valid_i = 1'b0;
    while (!tl_d_valid_o) @(posedge clk);
    #1;
    err   = tl_d_denied_o;
    rdata = tl_d_data_o;
    @(posedge clk);
  endtask

  // Count rising clock edges between transfers.
  task automatic wait_cycles(
  // Number of rising edges to wait.
                             input int n);
    repeat (n) @(posedge clk);
  endtask
endinterface
