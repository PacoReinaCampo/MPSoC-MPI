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
//              Tasks PERIPHERAL Model                                        //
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

import peripheral_bb_pkg::*;

interface peripheral_design_if (
  input logic mclk
);
  logic                     puc_rst;
  logic [BB_ADDR_WIDTH-1:0] per_addr;
  logic [BB_DATA_WIDTH-1:0] per_din;
  logic                     per_en;
  logic [  BB_WE_WIDTH-1:0] per_we;
  logic [BB_DATA_WIDTH-1:0] per_dout;
  logic                     irq;

  task automatic reset_bus;
    puc_rst  = 1'b1;
    per_addr = '0;
    per_din  = '0;
    per_en   = 1'b0;
    per_we   = 2'b00;
    repeat (3) @(negedge mclk);
    puc_rst = 1'b0;
    @(negedge mclk);
  endtask

  task automatic write_reg(
    input logic [BB_ADDR_WIDTH-1:0] addr,
    input logic [BB_DATA_WIDTH-1:0] wdata,
    input logic [  BB_WE_WIDTH-1:0] we
  );
    @(negedge mclk);
    per_addr = addr;
    per_din  = wdata;
    per_en   = 1'b1;
    per_we   = we;
    #1;
    if (per_dout !== 16'h0000)
      $fatal(1, "MPI BB per_dout must be 0x0000 during write at %h, got %h", addr, per_dout);
    @(posedge mclk);
    @(negedge mclk);
    per_en = 1'b0;
    per_we = 2'b00;
  endtask

  task automatic read_reg(
    input logic [BB_ADDR_WIDTH-1:0] addr,
    input logic [BB_DATA_WIDTH-1:0] exp_data
  );
    @(negedge mclk);
    per_addr = addr;
    per_din  = 16'h0000;
    per_en   = 1'b1;
    per_we   = 2'b00;
    #1;
    if (per_dout !== exp_data)
      $fatal(1, "MPI BB read mismatch at %h: got %h expected %h", addr, per_dout, exp_data);
    @(posedge mclk);
    @(negedge mclk);
    per_en = 1'b0;
  endtask

  task automatic run;
    reset_bus();
    // 1. Read module count N=1
    read_reg(BB_BASE_WORD + 14'd0, 16'h0001);
    // 2. Enable endpoint 0 & check status
    write_reg(BB_BASE_WORD + 14'd2, 16'h0001, 2'b11);
    read_reg (BB_BASE_WORD + 14'd3, 16'h0000);
    // 3. Byte-lane write test (per_we[0] low byte, per_we[1] high byte)
    write_reg(BB_BASE_WORD + 14'd4, 16'h1234, 2'b11);
    write_reg(BB_BASE_WORD + 14'd4, 16'h00EF, 2'b01);
    write_reg(BB_BASE_WORD + 14'd4, 16'hBE00, 2'b10);
    read_reg (BB_BASE_WORD + 14'd4, 16'hBEEF);
    // 4. Send 2-flit 32-bit packet through NoC loopback
    write_reg(BB_BASE_WORD + 14'd4, 16'h0002, 2'b11);
    write_reg(BB_BASE_WORD + 14'd5, 16'h0000, 2'b11);
    write_reg(BB_BASE_WORD + 14'd4, 16'h0001, 2'b11);
    write_reg(BB_BASE_WORD + 14'd5, 16'hCAFE, 2'b11);
    write_reg(BB_BASE_WORD + 14'd4, 16'h0002, 2'b11);
    write_reg(BB_BASE_WORD + 14'd5, 16'hBEEF, 2'b11);
    repeat (6) @(posedge mclk);
    // 5. Read status and 2-flit 32-bit packet from ingress FIFO
    read_reg(BB_BASE_WORD + 14'd3, 16'h0001);
    read_reg(BB_BASE_WORD + 14'd6, 16'h0002);
    read_reg(BB_BASE_WORD + 14'd7, 16'h0000);
    read_reg(BB_BASE_WORD + 14'd6, 16'h0001);
    read_reg(BB_BASE_WORD + 14'd7, 16'hCAFE);
    read_reg(BB_BASE_WORD + 14'd6, 16'h0002);
    read_reg(BB_BASE_WORD + 14'd7, 16'hBEEF);
    // 6. Unselected address must drive 0x0000 (BackBone Bus OR-bus)
    read_reg(14'h0010, 16'h0000);
  endtask
endinterface
