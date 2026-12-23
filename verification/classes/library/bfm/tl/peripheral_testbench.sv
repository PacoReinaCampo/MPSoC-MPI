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
//              TileLink TL-UL Bus Interface                                  //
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

import peripheral_tl_pkg::*;

// Connect the TileLink design to the class-based test environment.
module peripheral_tb;
  // Clock shared by the interface and design under test.
  bit clk;

  // Toggle the bus clock every five simulation time units.
  always begin : p_clock
    #5 clk = ~clk;
  end

  // Expose one interface instance to both stimulus and observation.
  peripheral_design_if u_vif (.clk(clk));

  // Connect the design to the signals driven and sampled by the test.
  peripheral_design u_dut (
    .clk      (u_vif.clk),
    .rst_n    (u_vif.rst_n),
    .a_valid  (u_vif.a_valid),
    .a_ready  (u_vif.a_ready),
    .a_opcode (u_vif.a_opcode),
    .a_param  (u_vif.a_param),
    .a_size   (u_vif.a_size),
    .a_source (u_vif.a_source),
    .a_address(u_vif.a_address),
    .a_mask   (u_vif.a_mask),
    .a_data   (u_vif.a_data),
    .a_corrupt(u_vif.a_corrupt),
    .d_valid  (u_vif.d_valid),
    .d_ready  (u_vif.d_ready),
    .d_opcode (u_vif.d_opcode),
    .d_param  (u_vif.d_param),
    .d_size   (u_vif.d_size),
    .d_source (u_vif.d_source),
    .d_sink   (u_vif.d_sink),
    .d_denied (u_vif.d_denied),
    .d_data   (u_vif.d_data),
    .d_corrupt(u_vif.d_corrupt)
  );

  // Expose one interface instance to both stimulus and observation.
  peripheral_test u_test (.vif(u_vif));

  // Trace the testbench hierarchy from the start of simulation.
  initial begin : p_trace
    $dumpfile("dump.vcd");
    $dumpvars(0, peripheral_tb);
  end
endmodule
