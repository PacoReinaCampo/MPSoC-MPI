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
//              Classes BFM Testbench                                         //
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

`include "peripheral_model.sv"

import peripheral_ahb4_pkg::*;

// Connect the AHB design to the class-based test environment.
module peripheral_tb;
  // Clock shared by the interface and design under test.
  bit hclk;

  // Toggle the bus clock every five simulation time units.
  always begin : p_clock
    #5 hclk = ~hclk;
  end

  // Expose one interface instance to both stimulus and observation.
  peripheral_design_if u_vif (.hclk(hclk));

  // Connect the design to the signals driven and sampled by the test.
  peripheral_design u_dut (
    .hclk     (u_vif.hclk),
    .hresetn  (u_vif.hresetn),
    .hsel     (u_vif.hsel),
    .haddr    (u_vif.haddr),
    .htrans   (u_vif.htrans),
    .hwrite   (u_vif.hwrite),
    .hsize    (u_vif.hsize),
    .hburst   (u_vif.hburst),
    .hprot    (u_vif.hprot),
    .hmastlock(u_vif.hmastlock),
    .hwdata   (u_vif.hwdata),
    .hready   (u_vif.hready),
    .hreadyout(u_vif.hreadyout),
    .hresp    (u_vif.hresp),
    .hrdata   (u_vif.hrdata)
  );

  // Expose one interface instance to both stimulus and observation.
  peripheral_test u_test (.vif(u_vif));

  // Trace the testbench hierarchy from the start of simulation.
  initial begin : p_trace
    $dumpfile("dump.vcd");
    $dumpvars(0, peripheral_tb);
  end
endmodule
