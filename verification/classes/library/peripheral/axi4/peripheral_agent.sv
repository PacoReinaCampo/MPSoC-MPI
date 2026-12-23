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
//              Classes PERIPHERAL Agent                                      //
//              AMBA4 AXI4-Lite Bus Interface                                 //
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

// Group the driver and monitor with the stimulus source.
class peripheral_agent;
  // Transaction source and bus access components.
  peripheral_generator generator;
  peripheral_driver    driver;
  peripheral_monitor   monitor;

  // Mailboxes carry requests from generation through completion.
  mailbox #(peripheral_transaction) gen2drv;
  mailbox #(peripheral_transaction) drv2mon;

  // Connect the interface and transaction channels used by this component.
  function new(input virtual peripheral_design_if vif,  // Shared interface handle.
               input mailbox#(peripheral_transaction) mon2scb  // Observations sent to the checker.
                 );
    gen2drv   = new();
    drv2mon   = new();
    generator = new(gen2drv);
    driver    = new(vif, gen2drv, drv2mon);
    monitor   = new(vif, drv2mon, mon2scb);
  endfunction

  // Start stimulus, drive and observation threads together.
  task run();
    // Run the driver and monitor alongside request generation.
    fork : blk_run_agent
      generator.run();
      driver.run(generator.count);
      monitor.run(generator.count);
    join
  endtask
endclass
