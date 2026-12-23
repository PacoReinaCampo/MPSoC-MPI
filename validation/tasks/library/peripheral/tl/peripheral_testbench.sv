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
//              TileLink Bus Interface                                        //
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
    .tl_a_opcode_i (u_vif.tl_a_opcode_i),
    .tl_a_param_i  (u_vif.tl_a_param_i),
    .tl_a_size_i   (u_vif.tl_a_size_i),
    .tl_a_source_i (u_vif.tl_a_source_i),
    .tl_a_address_i(u_vif.tl_a_address_i),
    .tl_a_mask_i   (u_vif.tl_a_mask_i),
    .tl_a_data_i   (u_vif.tl_a_data_i),
    .tl_a_corrupt_i(u_vif.tl_a_corrupt_i),
    .tl_a_valid_i  (u_vif.tl_a_valid_i),
    .tl_a_ready_o  (u_vif.tl_a_ready_o),
    .tl_d_opcode_o (u_vif.tl_d_opcode_o),
    .tl_d_param_o  (u_vif.tl_d_param_o),
    .tl_d_size_o   (u_vif.tl_d_size_o),
    .tl_d_source_o (u_vif.tl_d_source_o),
    .tl_d_sink_o   (u_vif.tl_d_sink_o),
    .tl_d_denied_o (u_vif.tl_d_denied_o),
    .tl_d_data_o   (u_vif.tl_d_data_o),
    .tl_d_corrupt_o(u_vif.tl_d_corrupt_o),
    .tl_d_valid_o  (u_vif.tl_d_valid_o),
    .tl_d_ready_i  (u_vif.tl_d_ready_i),
    .irq           (u_vif.irq)
  );

  // Run the self-checking stimulus and stop when it returns.
  initial begin : p_run_tests
    $dumpfile("dump.vcd");
    $dumpvars(0, peripheral_tb);
    u_vif.run();
    $display("Peripheral tasks TL MPI PASS");
    $finish;
  end
endmodule
