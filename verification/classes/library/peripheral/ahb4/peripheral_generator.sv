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
//              Classes PERIPHERAL Generator                                  //
//              AMBA4 AHB-Lite Bus Interface                                  //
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

// Queue directed MPI accesses with expected read data and completion delays.
class peripheral_generator;
  // Mailboxes carry requests from generation through completion.
  mailbox #(peripheral_transaction) gen2drv;
  int count;

  // Attach the queue used to send requests to the driver.
  function new(
  // Mailbox for generated requests.
               input mailbox#(peripheral_transaction) gen2drv);
    this.gen2drv = gen2drv;
    this.count   = 10;
  endfunction

  // Send a fresh transaction object for each directed operation.
  task run();
    // Fresh transaction handle for each mailbox entry.
    peripheral_transaction request;

    request = new(1'b0, 32'h00000000, 32'h00000000, 32'h00000001, 1'b0, 0);
    this.gen2drv.put(request);
    request = new(1'b1, 32'h00002004, 32'h00000001, 32'h00000000, 1'b0, 0);
    this.gen2drv.put(request);
    request = new(1'b0, 32'h00002004, 32'h00000000, 32'h00000000, 1'b0, 0);
    this.gen2drv.put(request);
    request = new(1'b1, 32'h00002000, 32'h00000002, 32'h00000000, 1'b0, 0);
    this.gen2drv.put(request);
    request = new(1'b1, 32'h00002000, 32'hCAFE0001, 32'h00000000, 1'b0, 0);
    this.gen2drv.put(request);
    request = new(1'b1, 32'h00002000, 32'hBEEF0002, 32'h00000000, 1'b0, 6);
    this.gen2drv.put(request);
    request = new(1'b0, 32'h00002000, 32'h00000000, 32'h00000002, 1'b0, 0);
    this.gen2drv.put(request);
    request = new(1'b0, 32'h00002000, 32'h00000000, 32'hCAFE0001, 1'b0, 0);
    this.gen2drv.put(request);
    request = new(1'b0, 32'h00002000, 32'h00000000, 32'hBEEF0002, 1'b0, 0);
    this.gen2drv.put(request);
    request = new(1'b0, 32'h00002008, 32'h00000000, 32'h00000000, 1'b1, 0);
    this.gen2drv.put(request);
  endtask
endclass
