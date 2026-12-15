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
//              UVM PERIPHERAL Scoreboard                                     //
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

class peripheral_uvm_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(peripheral_uvm_scoreboard)

  uvm_analysis_imp #(peripheral_uvm_sequence_item, peripheral_uvm_scoreboard) ap_imp;
  int checked;

  function new(string name = "peripheral_uvm_scoreboard", uvm_component parent = null);
    super.new(name, parent);
    ap_imp  = new("ap_imp", this);
    checked = 0;
  endfunction

  function void write(peripheral_uvm_sequence_item item);
    if (|item.we) begin
      if (item.rdata !== 16'h0000)
        `uvm_fatal("SCB", $sformatf("UVM MPI BB write at %h drove non-zero per_dout=%h", item.addr, item.rdata))
    end else begin
      if (item.rdata !== item.exp_data)
        `uvm_fatal("SCB", $sformatf("UVM MPI BB rdata mismatch at %h: got %h expected %h", item.addr, item.rdata, item.exp_data))
    end
    checked++;
  endfunction

  function void check_phase(uvm_phase phase);
    super.check_phase(phase);
    if (checked != 21)
      `uvm_fatal("SCB", $sformatf("Expected 21 MPI BB transactions, got %0d", checked))
    $display("Peripheral uvm BB MPI PASS");
  endfunction
endclass
