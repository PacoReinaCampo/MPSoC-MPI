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
//              AMBA4 AXI4-Lite Bus Interface                                 //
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

import peripheral_axi4_pkg::*;

// Drive AXI4 accesses and check the observed responses.
interface peripheral_design_if (
  // AXI4 clock used by the driver tasks.
  input logic clk
);
  // Reset and AXI4 transfer signals driven or sampled by the testbench.
  logic        rst;
  logic [31:0] axi4_awaddr_i;
  logic [ 2:0] axi4_awprot_i;
  logic        axi4_awvalid_i;
  logic        axi4_awready_o;
  logic [31:0] axi4_wdata_i;
  logic [ 3:0] axi4_wstrb_i;
  logic        axi4_wvalid_i;
  logic        axi4_wready_o;
  logic [ 1:0] axi4_bresp_o;
  logic        axi4_bvalid_o;
  logic        axi4_bready_i;
  logic [31:0] axi4_araddr_i;
  logic [ 2:0] axi4_arprot_i;
  logic        axi4_arvalid_i;
  logic        axi4_arready_o;
  logic [31:0] axi4_rdata_o;
  logic [ 1:0] axi4_rresp_o;
  logic        axi4_rvalid_o;
  logic        axi4_rready_i;
  logic        irq;

  // Drive the reset interval with the request lines idle.
  task automatic reset_bus;
    rst            = 1'b1;
    axi4_awaddr_i  = 32'h0;
    axi4_awprot_i  = 3'b000;
    axi4_awvalid_i = 1'b0;
    axi4_wdata_i   = 32'h0;
    axi4_wstrb_i   = 4'hF;
    axi4_wvalid_i  = 1'b0;
    axi4_bready_i  = 1'b1;
    axi4_araddr_i  = 32'h0;
    axi4_arprot_i  = 3'b000;
    axi4_arvalid_i = 1'b0;
    axi4_rready_i  = 1'b1;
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
    if (we) begin
      @(negedge clk);
      axi4_awaddr_i  = addr;
      axi4_awvalid_i = 1'b1;
      axi4_wdata_i   = wdata;
      axi4_wstrb_i   = 4'hF;
      axi4_wvalid_i  = 1'b1;
      axi4_bready_i  = 1'b1;
      @(posedge clk);
      @(negedge clk);
      axi4_awvalid_i = 1'b0;
      axi4_wvalid_i  = 1'b0;
      while (!axi4_bvalid_o) @(posedge clk);
      #1;
      err   = (axi4_bresp_o != AXI_RESPONSE_OKAY);
      rdata = 32'h0;
      @(posedge clk);
    end else begin
      @(negedge clk);
      axi4_araddr_i  = addr;
      axi4_arvalid_i = 1'b1;
      axi4_rready_i  = 1'b1;
      @(posedge clk);
      @(negedge clk);
      axi4_arvalid_i = 1'b0;
      while (!axi4_rvalid_o) @(posedge clk);
      #1;
      err   = (axi4_rresp_o != AXI_RESPONSE_OKAY);
      rdata = axi4_rdata_o;
      @(posedge clk);
    end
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
    if (err !== exp_err) $fatal(1, "MPI AXI4 err mismatch at %h: got %b expected %b", addr, err, exp_err);
    if (!we && !exp_err && (rdata !== exp_data))
      $fatal(1, "MPI AXI4 rdata mismatch at %h: got %h expected %h", addr, rdata, exp_data);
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
