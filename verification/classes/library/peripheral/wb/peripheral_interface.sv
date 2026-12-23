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
//              WishBone B4 Bus Interface                                     //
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

// Share the Wishbone clock and transfer signals between test components.
interface peripheral_design_if (
  // Bus clock supplied by the testbench.
  input logic clk
);
  // Wishbone request and response signals shared with the DUT.
  logic        rst;
  logic [31:0] wb_adr_i;
  logic        wb_we_i;
  logic        wb_cyc_i;
  logic        wb_stb_i;
  logic [31:0] wb_dat_i;
  logic [31:0] wb_dat_o;
  logic        wb_ack_o;
  logic        wb_err_o;
  logic        irq;

  // Initialize request signals and release reset on a falling clock edge.
  task automatic reset_bus;
    rst      = 1'b1;
    wb_adr_i = 32'h0;
    wb_we_i  = 1'b0;
    wb_cyc_i = 1'b0;
    wb_stb_i = 1'b0;
    wb_dat_i = 32'h0;
    repeat (3) @(negedge clk);
    rst = 1'b0;
    @(negedge clk);
  endtask

  // Issue one Wishbone operation and sample the response.
  task automatic bus_xfer(input logic we,  // Write control for this operation.
                          input logic [31:0] addr,  // Target bus address.
                          input logic [31:0] wdata,  // Payload supplied on writes.
                          output logic [31:0] rdata,  // Captured read response.
                          output logic err  // Error reported by the target.
                            );
    @(negedge clk);
    wb_adr_i = addr;
    wb_dat_i = wdata;
    wb_we_i  = we;
    wb_cyc_i = 1'b1;
    wb_stb_i = 1'b1;
    #1;
    while (!wb_ack_o && !wb_err_o) begin
      @(posedge clk);
      #1;
    end
    err   = wb_err_o;
    rdata = wb_dat_o;
    @(posedge clk);
    @(negedge clk);
    wb_cyc_i = 1'b0;
    wb_stb_i = 1'b0;
  endtask

  // Count rising clock edges between transfers.
  task automatic wait_cycles(
  // Number of rising edges to wait.
                             input int n);
    repeat (n) @(posedge clk);
  endtask
endinterface
