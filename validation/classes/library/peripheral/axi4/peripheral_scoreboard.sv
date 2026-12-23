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
//              Classes PERIPHERAL Scoreboard                                 //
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

// Check returned data against the expected values for each transaction.
class peripheral_scoreboard;
  // Queue of completed operations waiting for comparison.
  mailbox #(peripheral_transaction) mon2scb;

  // Attach the queue used to receive completed observations.
  function new(
  // Mailbox for completed observations.
               input mailbox#(peripheral_transaction) mon2scb);
    this.mon2scb = mon2scb;
  endfunction

  // Check each response against the expected read data and error status.
  task run(
  // Number of transfers to process.
           input int count);
    // Current transfer and its response.
    peripheral_transaction tr;
    for (int i = 0; i < count; i++) begin
      mon2scb.get(tr);
      if (tr.err !== tr.exp_err)
        $fatal(1, "Classes MPI AXI4 err mismatch at %h: got %b expected %b", tr.addr, tr.err, tr.exp_err);
      if (!tr.we && !tr.exp_err && (tr.rdata !== tr.exp_data))
        $fatal(1, "Classes MPI AXI4 rdata mismatch at %h: got %h expected %h", tr.addr, tr.rdata, tr.exp_data);
    end
  endtask
endclass
