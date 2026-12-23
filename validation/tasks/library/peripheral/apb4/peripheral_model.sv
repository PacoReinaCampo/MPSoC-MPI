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
//              Tasks PERIPHERAL Model                                        //
//              AMBA4 APB4 Bus Interface                                      //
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

import peripheral_apb4_pkg::*;

// Drive APB4 accesses and check the observed responses.
interface peripheral_design_if (
  // APB4 clock used by the driver tasks.
  input logic clk
);
  // Reset and APB4 transfer signals driven or sampled by the testbench.
  logic        rst;
  logic        apb4_psel_i;
  logic        apb4_penable_i;
  logic [31:0] apb4_paddr_i;
  logic        apb4_pwrite_i;
  logic [31:0] apb4_pwdata_i;
  logic [ 3:0] apb4_pstrb_i;
  logic [ 2:0] apb4_pprot_i;
  logic [31:0] apb4_prdata_o;
  logic        apb4_pready_o;
  logic        apb4_pslverr_o;
  logic        irq;

  // Drive the reset interval with the request lines idle.
  task automatic reset_bus;
    rst            = 1'b1;
    apb4_psel_i    = 1'b0;
    apb4_penable_i = 1'b0;
    apb4_paddr_i   = 32'h0;
    apb4_pwrite_i  = 1'b0;
    apb4_pwdata_i  = 32'h0;
    apb4_pstrb_i   = 4'hF;
    apb4_pprot_i   = PPROT_NORMAL;
    repeat (3) @(negedge clk);
    rst = 1'b0;
    @(negedge clk);
  endtask

  // Drive one request until the bus returns a response.
  task automatic bus_xfer(input logic we,  // Write enable.
                          input logic [31:0] addr,  // Address of the transfer.
                          input logic [31:0] wdata,  // Write payload.
                          output logic [31:0] rdata,  // Sampled read data.
                          output logic err  /* Reported error indication. */);
    @(negedge clk);
    apb4_psel_i    = 1'b1;
    apb4_penable_i = 1'b0;
    apb4_paddr_i   = addr;
    apb4_pwrite_i  = we;
    apb4_pwdata_i  = wdata;
    apb4_pstrb_i   = 4'hF;
    @(posedge clk);
    @(negedge clk);
    apb4_penable_i = 1'b1;
    #1;
    while (!apb4_pready_o) begin
      @(posedge clk);
      #1;
    end
    err   = apb4_pslverr_o;
    rdata = apb4_prdata_o;
    @(posedge clk);
    @(negedge clk);
    apb4_psel_i    = 1'b0;
    apb4_penable_i = 1'b0;
  endtask

  // Compare the bus response with the expected transaction outcome.
  task automatic check_op(input logic we,  // Write enable.
                          input logic [31:0] addr,  // Address of the transfer.
                          input logic [31:0] wdata,  // Write payload.
                          input logic [31:0] exp_data,  // Expected read payload.
                          input logic exp_err  /* Expected error flag. */);
    // Captured bus read data.
    logic [31:0] rdata;
    logic        err;
    bus_xfer(we, addr, wdata, rdata, err);
    if (err !== exp_err) $fatal(1, "MPI APB4 err mismatch at %h: got %b expected %b", addr, err, exp_err);
    if (!we && !exp_err && (rdata !== exp_data))
      $fatal(1, "MPI APB4 rdata mismatch at %h: got %h expected %h", addr, rdata, exp_data);
  endtask

  // Exercise bus accesses and check each expected response.
  task automatic run();
    begin : blk_reset
      // Establish idle bus levels before checking register accesses.
      reset_bus();
    end
    // 1. Read module count N=1
    check_op(1'b0, 32'h00000000, 32'h0, 32'h00000001, 1'b0);
    // 2. Enable endpoint 0 & check status
    check_op(1'b1, 32'h00002004, 32'h00000001, 32'h0, 1'b0);
    check_op(1'b0, 32'h00002004, 32'h0, 32'h00000000, 1'b0);
    // 3. Send 2-flit packet through NoC loopback
    check_op(1'b1, 32'h00002000, 32'h00000002, 32'h0, 1'b0);
    check_op(1'b1, 32'h00002000, 32'hCAFE0001, 32'h0, 1'b0);
    check_op(1'b1, 32'h00002000, 32'hBEEF0002, 32'h0, 1'b0);
    repeat (6) @(posedge clk);
    // 4. Read back 2-flit packet from ingress FIFO
    check_op(1'b0, 32'h00002000, 32'h0, 32'h00000002, 1'b0);
    check_op(1'b0, 32'h00002000, 32'h0, 32'hCAFE0001, 1'b0);
    check_op(1'b0, 32'h00002000, 32'h0, 32'hBEEF0002, 1'b0);
    // 5. Invalid register access error check
    check_op(1'b0, 32'h00002008, 32'h0, 32'h0, 1'b1);
  endtask
endinterface
