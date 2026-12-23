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
//              MPSoC-NoC Verification Template                               //
//              Tasks BFM Model Interface                                     //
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

import peripheral_ahb4_pkg::*;

// Drive AHB4 accesses and check the observed responses.
interface peripheral_design_if (
  // AHB4 clock used by the driver tasks.
  input logic hclk
);
  // Reset and AHB4 transfer signals driven or sampled by the testbench.
  logic        hresetn;
  logic        hsel;
  logic [31:0] haddr;
  logic [ 1:0] htrans;
  logic        hwrite;
  logic [ 2:0] hsize;
  logic [ 2:0] hburst;
  logic [ 3:0] hprot;
  logic        hmastlock;
  logic [31:0] hwdata;
  logic        hready;
  logic        hreadyout;
  logic        hresp;
  logic [31:0] hrdata;

  // Drive the reset interval with the request lines idle.
  task automatic reset_bus;
    hresetn   = 1'b0;
    hsel      = 1'b0;
    haddr     = 32'h0;
    htrans    = HTRANS_IDLE;
    hwrite    = 1'b0;
    hsize     = HSIZE_WORD;
    hburst    = HBURST_SINGLE;
    hprot     = HPROT_DATA;
    hmastlock = 1'b0;
    hwdata    = 32'h0;
    hready    = 1'b1;
    repeat (2) @(negedge hclk);
    hresetn = 1'b1;
    @(negedge hclk);
  endtask

  // Present the write address and data in their respective bus phases.
  task automatic write_transfer(input logic [31:0] address,  // Byte address of the transfer.
                                input logic [31:0] data,  // Transfer payload.
                                input logic [2:0] size  /* Encoded transfer size. */);
    // Address phase
    @(negedge hclk);
    hsel   = 1'b1;
    haddr  = address;
    htrans = HTRANS_NONSEQ;
    hwrite = 1'b1;
    hsize  = size;
    hready = hreadyout;
    @(posedge hclk);
    // Data phase
    @(negedge hclk);
    hsel   = 1'b0;
    htrans = HTRANS_IDLE;
    hwdata = data;
    hready = hreadyout;
    @(posedge hclk);
    if (hreadyout !== 1'b1 || hresp !== HRESP_OKAY)
      $fatal(1, "AHB4 write at %h failed (hreadyout=%b hresp=%b)", address, hreadyout, hresp);
  endtask

  // Sample read data and verify the transfer completed successfully.
  task automatic read_transfer(input logic [31:0] address,  // Byte address of the transfer.
                               input logic [31:0] expected  /* Expected read data. */);
    // Address phase
    @(negedge hclk);
    hsel   = 1'b1;
    haddr  = address;
    htrans = HTRANS_NONSEQ;
    hwrite = 1'b0;
    hsize  = HSIZE_WORD;
    hready = hreadyout;
    @(posedge hclk);
    // Data phase
    @(negedge hclk);
    hsel   = 1'b0;
    htrans = HTRANS_IDLE;
    hready = hreadyout;
    @(posedge hclk);
    if (hreadyout !== 1'b1 || hresp !== HRESP_OKAY || hrdata !== expected)
      $fatal(1, "AHB4 read at %h returned %h (resp=%b), expected %h", address, hrdata, hresp, expected);
  endtask

  // Verify the response to an invalid bus address.
  task automatic check_error(input logic [31:0] address  /* Address expected to return an error. */);
    @(negedge hclk);
    hsel   = 1'b1;
    haddr  = address;
    htrans = HTRANS_NONSEQ;
    hwrite = 1'b0;
    hsize  = HSIZE_WORD;
    hready = 1'b1;
    @(posedge hclk);
    // Cycle 1 of 2-cycle ERROR response
    @(negedge hclk);
    hsel   = 1'b0;
    htrans = HTRANS_IDLE;
    if (hreadyout !== 1'b0 || hresp !== HRESP_ERROR)
      $fatal(1, "AHB4 error beat 1 failed at %h (hreadyout=%b hresp=%b)", address, hreadyout, hresp);
    @(posedge hclk);
    // Cycle 2 of 2-cycle ERROR response
    @(negedge hclk);
    if (hreadyout !== 1'b1 || hresp !== HRESP_ERROR)
      $fatal(1, "AHB4 error beat 2 failed at %h (hreadyout=%b hresp=%b)", address, hreadyout, hresp);
    @(posedge hclk);
  endtask

  // Exercise bus accesses and check each expected response.
  task automatic run();
    begin : blk_reset
      // Establish idle bus levels before checking register accesses.
      reset_bus();
    end
    write_transfer(32'h0000_0004, 32'h1234_5678, HSIZE_WORD);
    write_transfer(32'h0000_0008, 32'h96a5_5a69, HSIZE_WORD);
    read_transfer(32'h0000_0004, 32'h1234_5678);
    read_transfer(32'h0000_0008, 32'h96a5_5a69);
    // Byte and halfword updates
    write_transfer(32'h0000_0005, 32'h0000_aa00, HSIZE_BYTE);
    read_transfer(32'h0000_0004, 32'h1234_aa78);
    write_transfer(32'h0000_000a, 32'hbeef_0000, HSIZE_HWORD);
    read_transfer(32'h0000_0008, 32'hbeef_5a69);
    // Out-of-range error check
    check_error(32'h0000_0400);
  endtask
endinterface
