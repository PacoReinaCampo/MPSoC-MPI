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
//              Tasks PERIPHERAL Testbench                                    //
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

`include "peripheral_model.sv"

import peripheral_apb4_pkg::*;

// Run the protocol checks through a shared bus interface.
module peripheral_tb;
  // Free-running clock shared by the test driver and the design.
  bit clk;

  // Toggle the bus clock every five simulation time units.
  always #5 begin : p_clock
    clk = ~clk;
  end

  // Share clocked stimulus and sampled outputs with the driver tasks.
  peripheral_design_if u_vif (clk);

  // Route the stimulus to the selected design and collect its outputs.
  peripheral_design u_dut (
    .clk           (u_vif.clk),
    .rst           (u_vif.rst),
    .apb4_psel_i   (u_vif.apb4_psel_i),
    .apb4_penable_i(u_vif.apb4_penable_i),
    .apb4_paddr_i  (u_vif.apb4_paddr_i),
    .apb4_pwrite_i (u_vif.apb4_pwrite_i),
    .apb4_pwdata_i (u_vif.apb4_pwdata_i),
    .apb4_pstrb_i  (u_vif.apb4_pstrb_i),
    .apb4_pprot_i  (u_vif.apb4_pprot_i),
    .apb4_prdata_o (u_vif.apb4_prdata_o),
    .apb4_pready_o (u_vif.apb4_pready_o),
    .apb4_pslverr_o(u_vif.apb4_pslverr_o),
    .irq           (u_vif.irq)
  );

  // Run the self-checking stimulus and stop when it returns.
  initial begin : p_run_tests
    $dumpfile("dump.vcd");
    $dumpvars(0, peripheral_tb);
    u_vif.run();
    $display("Peripheral tasks APB4 MPI PASS");
    $finish;
  end
endmodule
