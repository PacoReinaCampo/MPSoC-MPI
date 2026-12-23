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
//              UVM PERIPHERAL Test                                           //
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

// Coordinate reset and stimulus for the Backbone test.
class peripheral_uvm_test extends uvm_test;
  `uvm_component_utils(peripheral_uvm_test)

  // Environment containing the bus agent and reference checker.
  peripheral_uvm_environment env;

  // Bind the component to its parent in the UVM hierarchy.
  function new(input string name = "peripheral_uvm_test",  // Instance name in the UVM hierarchy.
               input uvm_component parent = null  // Owning UVM component.
                 );
    super.new(name, parent);
  endfunction

  // Resolve component dependencies during UVM construction.
  function void build_phase(
  // Build phase for creating components and retrieving configuration.
                            input uvm_phase phase);
    super.build_phase(phase);
    env = peripheral_uvm_environment::type_id::create("env", this);
  endfunction

  // Keep the run phase active until the stimulus sequence returns.
  task run_phase(
  // Phase whose objections control simulation lifetime.
                 input uvm_phase phase);
    // Stimulus started on the agent sequencer.
    peripheral_uvm_sequence seq;
    phase.raise_objection(this);
    seq = peripheral_uvm_sequence::type_id::create("seq");
    seq.start(env.agent.sequencer);
    phase.drop_objection(this);
  endtask
endclass
