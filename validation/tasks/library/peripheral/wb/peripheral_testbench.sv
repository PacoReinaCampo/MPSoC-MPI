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

`include "peripheral_model.sv"

import peripheral_wb_pkg::*;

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
    .clk     (u_vif.clk),
    .rst     (u_vif.rst),
    .wb_adr_i(u_vif.wb_adr_i),
    .wb_we_i (u_vif.wb_we_i),
    .wb_cyc_i(u_vif.wb_cyc_i),
    .wb_stb_i(u_vif.wb_stb_i),
    .wb_dat_i(u_vif.wb_dat_i),
    .wb_dat_o(u_vif.wb_dat_o),
    .wb_ack_o(u_vif.wb_ack_o),
    .wb_err_o(u_vif.wb_err_o),
    .irq     (u_vif.irq)
  );

  // Run the self-checking stimulus and stop when it returns.
  initial begin : p_run_tests
    $dumpfile("dump.vcd");
    $dumpvars(0, peripheral_tb);
    u_vif.run();
    $display("Peripheral tasks WB MPI PASS");
    $finish;
  end
endmodule
