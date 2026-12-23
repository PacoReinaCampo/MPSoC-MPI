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

// Share the Backbone clock and transfer signals between test components.
interface peripheral_design_if (
  // Bus clock supplied by the testbench.
  input logic mclk
);
  // Backbone request and response signals shared with the DUT.
  logic                     puc_rst;
  logic [BB_ADDR_WIDTH-1:0] per_addr;
  logic [BB_DATA_WIDTH-1:0] per_din;
  logic                     per_en;
  logic [  BB_WE_WIDTH-1:0] per_we;
  logic [BB_DATA_WIDTH-1:0] per_dout;
  logic                     irq;

  // Initialize request signals and release reset on a falling clock edge.
  task automatic reset_bus;
    puc_rst  = 1'b1;
    per_addr = '0;
    per_din  = '0;
    per_en   = 1'b0;
    per_we   = 2'b00;
    repeat (3) @(negedge mclk);
    puc_rst = 1'b0;
    @(negedge mclk);
  endtask

  // Issue one Backbone operation and sample the response.
  task automatic bus_xfer(input logic [BB_WE_WIDTH-1:0] we,  // Independent low and high byte strobes.
                          input logic [BB_ADDR_WIDTH-1:0] addr,  // Target word address.
                          input logic [BB_DATA_WIDTH-1:0] wdata,  // Payload supplied on writes.
                          output logic [BB_DATA_WIDTH-1:0] rdata  // Captured read response.
                            );
    @(negedge mclk);
    per_addr = addr;
    per_din  = wdata;
    per_en   = 1'b1;
    per_we   = we;
    #1;
    rdata = per_dout;
    @(posedge mclk);
    @(negedge mclk);
    per_en = 1'b0;
    per_we = 2'b00;
  endtask

  // Count rising clock edges between transfers.
  task automatic wait_cycles(
  // Number of rising edges to wait.
                             input int n);
    repeat (n) @(posedge mclk);
  endtask
endinterface
