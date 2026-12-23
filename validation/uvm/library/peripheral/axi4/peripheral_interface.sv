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
//              UVM PERIPHERAL Interface                                      //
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

// Share the AXI4 clock and transfer signals between test components.
interface peripheral_design_if (
  // Bus clock supplied by the testbench.
  input logic clk
);
  // AXI4 request and response signals shared with the DUT.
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

  // Initialize request signals and release reset on a falling clock edge.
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

  // Issue one AXI4 operation and sample the response.
  task automatic bus_xfer(input logic we,  // Write control for this operation.
                          input logic [31:0] addr,  // Target bus address.
                          input logic [31:0] wdata,  // Payload supplied on writes.
                          output logic [31:0] rdata,  // Captured read response.
                          output logic err  // Error reported by the target.
                            );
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

  // Count rising clock edges between transfers.
  task automatic wait_cycles(
  // Number of rising edges to wait.
                             input int n);
    repeat (n) @(posedge clk);
  endtask
endinterface
