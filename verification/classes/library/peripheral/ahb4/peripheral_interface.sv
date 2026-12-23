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

// Share the AHB clock and transfer signals between test components.
interface peripheral_design_if (
  // Bus clock supplied by the testbench.
  input logic clk
);
  // AHB request and response signals shared with the DUT.
  logic        rst;
  logic        ahb4_hsel_i;
  logic [31:0] ahb4_haddr_i;
  logic [31:0] ahb4_hwdata_i;
  logic        ahb4_hwrite_i;
  logic [ 2:0] ahb4_hsize_i;
  logic [ 2:0] ahb4_hburst_i;
  logic [ 3:0] ahb4_hprot_i;
  logic [ 1:0] ahb4_htrans_i;
  logic        ahb4_hmastlock_i;
  logic [31:0] ahb4_hrdata_o;
  logic        ahb4_hready_o;
  logic        ahb4_hresp_o;
  logic        irq;

  // Initialize request signals and release reset on a falling clock edge.
  task automatic reset_bus;
    rst              = 1'b1;
    ahb4_hsel_i      = 1'b0;
    ahb4_haddr_i     = 32'h0;
    ahb4_hwdata_i    = 32'h0;
    ahb4_hwrite_i    = 1'b0;
    ahb4_hsize_i     = HSIZE_WORD;
    ahb4_hburst_i    = HBURST_SINGLE;
    ahb4_hprot_i     = HPROT_DATA;
    ahb4_htrans_i    = HTRANS_IDLE;
    ahb4_hmastlock_i = 1'b0;
    repeat (3) @(negedge clk);
    rst = 1'b0;
    @(negedge clk);
  endtask

  // Issue one AHB operation and sample the response.
  task automatic bus_xfer(input logic we,  // Write control for this operation.
                          input logic [31:0] addr,  // Target bus address.
                          input logic [31:0] wdata,  // Payload supplied on writes.
                          output logic [31:0] rdata,  // Captured read response.
                          output logic err  // Error reported by the target.
                            );
    // Address phase
    @(negedge clk);
    ahb4_hsel_i   = 1'b1;
    ahb4_haddr_i  = addr;
    ahb4_hwrite_i = we;
    ahb4_htrans_i = HTRANS_NONSEQ;
    @(posedge clk);
    // Data phase
    @(negedge clk);
    ahb4_hsel_i   = 1'b0;
    ahb4_htrans_i = HTRANS_IDLE;
    ahb4_hwdata_i = wdata;
    #1;
    if (ahb4_hresp_o) begin
      err   = 1'b1;
      rdata = 32'h0;
      @(posedge clk);
      @(posedge clk);
    end else begin
      while (!ahb4_hready_o) @(posedge clk);
      #1;
      err   = ahb4_hresp_o;
      rdata = ahb4_hrdata_o;
      @(posedge clk);
    end
  endtask

  // Count rising clock edges between transfers.
  task automatic wait_cycles(
  // Number of rising edges to wait.
                             input int n);
    repeat (n) @(posedge clk);
  endtask
endinterface
