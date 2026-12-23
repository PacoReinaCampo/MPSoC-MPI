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
//              MPSoC-NoC Verification Template                               //
//              Classes BFM Design Template                                   //
//              AMBA4 APB4 Bus Interface                                      //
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

import peripheral_apb4_pkg::*;

// Model a APB target backed by word-addressed memory.
module peripheral_design #(
  // Number of words in the target memory.
  parameter MEM_DEPTH = 64
) (
  // Rising-edge clock with asynchronous active-low reset.
  input logic pclk,
  input logic presetn,

  // APB request, data and handshake signals.
  input logic [PADDR_SIZE-1:0] paddr,
  input logic [           2:0] pprot,
  input logic                  psel,
  input logic                  penable,
  input logic                  pwrite,
  input logic [PDATA_SIZE-1:0] pwdata,
  input logic [PSTRB_SIZE-1:0] pstrb,

  // APB response and status signals.
  output logic                  pready,
  output logic [PDATA_SIZE-1:0] prdata,
  output logic                  pslverr
);

  // Word storage shared by the read and write paths.
  logic [PDATA_SIZE-1:0] memory[0:MEM_DEPTH-1];

  // Decode the word address and detect requests outside the low 256 bytes.
  wire [5:0] word_idx = paddr[7:2];
  wire       addr_oob = (paddr[PADDR_SIZE-1:8] != '0);

  // Loop indices for clearing words and updating enabled byte lanes.
  integer word_index;
  integer byte_index;

  // Apply byte strobes on writes and return data for selected reads.
  always @(posedge pclk or negedge presetn) begin : p_memory_access
    if (!presetn) begin
      for (word_index = 0; word_index < MEM_DEPTH; word_index = word_index + 1) begin
        memory[word_index] <= '0;
      end
      pready  <= 1'b0;
      prdata  <= '0;
      pslverr <= PSLVERR_OKAY;
    end else begin
      if (psel && !penable) begin
        // SETUP phase: prepare 0-wait-state response for ACCESS phase
        pready  <= 1'b1;
        pslverr <= addr_oob ? PSLVERR_ERROR : PSLVERR_OKAY;
        if (!pwrite) begin
          prdata <= addr_oob ? '0 : memory[word_idx];
        end
      end else if (psel && penable && pready) begin
        // ACCESS phase completes on this rising edge
        if (pwrite && !addr_oob) begin
          for (byte_index = 0; byte_index < PSTRB_SIZE; byte_index = byte_index + 1) begin
            if (pstrb[byte_index]) begin
              memory[word_idx][8*byte_index+:8] <= pwdata[8*byte_index+:8];
            end
          end
        end
        pready  <= 1'b0;
        pslverr <= PSLVERR_OKAY;
      end else begin
        pready  <= 1'b0;
        pslverr <= PSLVERR_OKAY;
      end
    end
  end

endmodule
