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
//              UVM PERIPHERAL Testbench                                      //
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

`include "uvm_macros.svh"
import uvm_pkg::*;

`include "peripheral_model.sv"

// Connect the TileLink design to the UVM test environment.
module peripheral_uvm_tb;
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

  // Publish the interface before starting the registered test.
  initial begin : p_run_test
    // Scope the shared interface configuration to the UVM root.
    uvm_root root_handle;
    root_handle = uvm_root::get();
    // Share the interface with all matching components through the configuration database.
    uvm_config_db#(virtual peripheral_design_if)::set(root_handle, "*", "vif", u_vif);
    $dumpfile("dump.vcd");
    $dumpvars(0, peripheral_uvm_tb);
    run_test("peripheral_uvm_test");
  end
endmodule
