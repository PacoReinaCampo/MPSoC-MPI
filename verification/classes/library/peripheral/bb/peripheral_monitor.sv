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
//              Classes PERIPHERAL Monitor                                    //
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

// Forward completed requests and their responses to the scoreboard.
class peripheral_monitor;
  // Virtual interface used to access the Backbone signals.
  virtual peripheral_design_if vif;
  mailbox #(peripheral_transaction) drv2mon;
  mailbox #(peripheral_transaction) mon2scb;

  // Connect the interface and transaction channels used by this component.
  function new(input virtual peripheral_design_if vif,  // Shared interface handle.
               input mailbox#(peripheral_transaction) drv2mon,  // Transfers completed by the driver.
               input mailbox#(peripheral_transaction) mon2scb  // Observations sent to the checker.
                 );
    this.vif     = vif;
    this.drv2mon = drv2mon;
    this.mon2scb = mon2scb;
  endfunction

  // Relay completed transfers to the checker.
  task run(
  // Number of transfers to process.
           input int count);
    // Current transfer and its response.
    peripheral_transaction tr;
    for (int i = 0; i < count; i++) begin
      drv2mon.get(tr);
      mon2scb.put(tr);
    end
  endtask
endclass
