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
//              Classes PERIPHERAL Testbench                                  //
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

`include "peripheral_model.sv"

import peripheral_bb_pkg::*;

// Connect the Backbone design to the class-based test environment.
module peripheral_tb;
  // Clock shared by the interface and design under test.
  bit mclk;

  // Toggle the bus clock every five simulation time units.
  always begin : p_clock
    #5 mclk = ~mclk;
  end

  // Expose one interface instance to both stimulus and observation.
  peripheral_design_if u_vif (.mclk(mclk));

  // Connect the design to the signals driven and sampled by the test.
  peripheral_design #(
    .BASE_ADDR(BB_BASE_ADDR)
  ) u_dut (
    .per_dout(u_vif.per_dout),
    .irq     (u_vif.irq),
    .mclk    (u_vif.mclk),
    .per_addr(u_vif.per_addr),
    .per_din (u_vif.per_din),
    .per_en  (u_vif.per_en),
    .per_we  (u_vif.per_we),
    .puc_rst (u_vif.puc_rst)
  );

  // Expose one interface instance to both stimulus and observation.
  peripheral_test u_test (.vif(u_vif));

  // Trace the testbench hierarchy from the start of simulation.
  initial begin : p_trace
    $dumpfile("dump.vcd");
    $dumpvars(0, peripheral_tb);
  end
endmodule
