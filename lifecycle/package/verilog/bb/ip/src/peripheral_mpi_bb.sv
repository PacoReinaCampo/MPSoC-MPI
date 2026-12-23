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
//              Peripheral-MPI for MPSoC                                      //
//              Message Passing Interface for MPSoC                           //
//              BackBone Bus Interface                                        //
//                                                                            //
////////////////////////////////////////////////////////////////////////////////
// Copyright (c) 2018-2019 by the author(s)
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
//   Stefan Wallentowitz <stefan.wallentowitz@tum.de>
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>

// Connect the BackBone bus to the MPI network interface.
module peripheral_mpi_bb #(
  // Base address of the memory-mapped window.
  parameter [14:0] BASE_ADDR      = 15'h0190,
  parameter        NOC_FLIT_WIDTH = 32,
  parameter        SIZE           = 16,
  parameter        N              = 1
) (
  // BackBone clock and bus interface signals.
  input mclk,
  input puc_rst,

  // Transmit flits and end markers on valid and ready together.
  output [N*NOC_FLIT_WIDTH-1:0] noc_out_flit,
  output [N               -1:0] noc_out_last,
  output [N               -1:0] noc_out_valid,
  input  [N               -1:0] noc_out_ready,

  // Accept an incoming flit only when both sides complete the handshake.
  input  [N*NOC_FLIT_WIDTH-1:0] noc_in_flit,
  input  [N               -1:0] noc_in_last,
  input  [N               -1:0] noc_in_valid,
  output [N               -1:0] noc_in_ready,

  // BackBone Bus Interface
  input  [13:0] per_addr,
  input  [15:0] per_din,
  input         per_en,
  input  [ 1:0] per_we,
  output [15:0] per_dout,

  // Interrupt request for software service.
  output irq
);

  //////////////////////////////////////////////////////////////////////////////
  // Constants
  //////////////////////////////////////////////////////////////////////////////

  // Register decoder window: 16 bytes (8 x 16-bit registers at BASE_ADDR..BASE_ADDR+14)
  localparam DEC_WD = 4;
  localparam [10:0] BASE_REG = BASE_ADDR[14:DEC_WD];

  // Word offsets (per_addr[2:0])
  localparam [2:0] REG_INFO = 3'd0;
  localparam [2:0] REG_EP_SEL = 3'd1;
  localparam [2:0] REG_CTRL = 3'd2;
  localparam [2:0] REG_STAT = 3'd3;
  localparam [2:0] REG_TX_LO = 3'd4;
  localparam [2:0] REG_TX_HI = 3'd5;
  localparam [2:0] REG_RX_LO = 3'd6;
  localparam [2:0] REG_RX_HI = 3'd7;

  //////////////////////////////////////////////////////////////////////////////
  // Variables
  //////////////////////////////////////////////////////////////////////////////

  // Register decoder signals (BackBone Bus)
  wire       reg_sel;
  wire [2:0] reg_idx;
  wire [7:0] reg_dec;
  wire       reg_read;
  wire       reg_write;
  wire [7:0] reg_lo_wr;
  wire [7:0] reg_hi_wr;
  wire [7:0] reg_wr;
  wire [7:0] reg_rd;

  // 16-bit BackBone staging/control registers
  reg [15:0] ep_sel_reg;
  reg [15:0] ctrl_reg;
  reg [15:0] tx_lo_reg;
  reg [15:0] tx_hi_reg;
  reg [15:0] rx_hi_reg;

  // Updated control word after byte enables are applied.
  wire [15:0] ctrl_next;
  wire [15:0] tx_hi_next;
  wire [ 6:0] ep_mod_id;

  // Bus side (generic 32-bit MPI buffer interface)
  reg [31:0] bus_addr;
  reg [31:0] bus_data_in;
  reg        bus_en;
  reg        bus_we;

  // Readback data and completion signals from the MPI bus.
  wire [31:0] bus_data_out;
  wire        bus_ack;
  wire        bus_err;

  // Low half of the 32-bit MPI bus word.
  wire [15:0] mpi_bus_lo;

  //////////////////////////////////////////////////////////////////////////////
  // Body
  //////////////////////////////////////////////////////////////////////////////

  // 1) Address decoder
  assign reg_sel = per_en & (per_addr[13:3] == BASE_REG);
  assign reg_idx = per_addr[2:0];
  assign reg_dec = (8'b0000_0001 << reg_idx) & {8{reg_sel}};

  assign reg_read  = ~(|per_we);
  assign reg_write = |per_we;
  assign reg_lo_wr = reg_dec & {8{per_we[0]}};
  assign reg_hi_wr = reg_dec & {8{per_we[1]}};
  assign reg_wr    = reg_dec & {8{reg_write}};
  assign reg_rd    = reg_dec & {8{reg_read}};

  // Next byte-merged values for immediate 32-bit commit
  assign ctrl_next  = {per_we[1] ? per_din[15:8] : ctrl_reg[15:8], per_we[0] ? per_din[7:0] : ctrl_reg[7:0]};
  assign tx_hi_next = {per_we[1] ? per_din[15:8] : tx_hi_reg[15:8], per_we[0] ? per_din[7:0] : tx_hi_reg[7:0]};
  assign ep_mod_id  = ep_sel_reg[6:0] + 7'd1;

  // 2) Registers (byte-lane writable via per_we[0]/per_we[1])
  always @(posedge mclk or posedge puc_rst) begin : p_capture_halves
    if (puc_rst) begin
      ep_sel_reg <= 16'h0000;
      ctrl_reg   <= 16'h0000;
      tx_lo_reg  <= 16'h0000;
      tx_hi_reg  <= 16'h0000;
      rx_hi_reg  <= 16'h0000;
    end else begin
      if (reg_lo_wr[REG_EP_SEL]) ep_sel_reg[7:0] <= per_din[7:0];
      if (reg_hi_wr[REG_EP_SEL]) ep_sel_reg[15:8] <= per_din[15:8];
      if (reg_lo_wr[REG_CTRL]) ctrl_reg[7:0] <= per_din[7:0];
      if (reg_hi_wr[REG_CTRL]) ctrl_reg[15:8] <= per_din[15:8];
      if (reg_lo_wr[REG_TX_LO]) tx_lo_reg[7:0] <= per_din[7:0];
      if (reg_hi_wr[REG_TX_LO]) tx_lo_reg[15:8] <= per_din[15:8];
      if (reg_lo_wr[REG_TX_HI]) tx_hi_reg[7:0] <= per_din[7:0];
      if (reg_hi_wr[REG_TX_HI]) tx_hi_reg[15:8] <= per_din[15:8];
      if (reg_rd[REG_RX_LO] && bus_ack) begin
        rx_hi_reg <= bus_data_out[31:16];
      end
    end
  end

  // 3) 16-bit BackBone to 32-bit generic MPI buffer bridge
  always @(*) begin : p_decode_registers
    bus_en      = 1'b0;
    bus_we      = 1'b0;
    bus_addr    = 32'h0000_0000;
    bus_data_in = 32'h0000_0000;

    if (reg_rd[REG_INFO]) begin
      bus_en   = 1'b1;
      bus_we   = 1'b0;
      bus_addr = 32'h0000_0000;
    end else if (reg_wr[REG_CTRL]) begin
      bus_en      = 1'b1;
      bus_we      = 1'b1;
      bus_addr    = {12'h000, ep_mod_id, 13'h0004};
      bus_data_in = {16'h0000, ctrl_next};
    end else if (reg_rd[REG_STAT]) begin
      bus_en   = 1'b1;
      bus_we   = 1'b0;
      bus_addr = {12'h000, ep_mod_id, 13'h0004};
    end else if (reg_wr[REG_TX_HI]) begin
      bus_en      = 1'b1;
      bus_we      = 1'b1;
      bus_addr    = {12'h000, ep_mod_id, 13'h0000};
      bus_data_in = {tx_hi_next, tx_lo_reg};
    end else if (reg_rd[REG_RX_LO]) begin
      bus_en   = 1'b1;
      bus_we   = 1'b0;
      bus_addr = {12'h000, ep_mod_id, 13'h0000};
    end
  end

  // 4) Data output generation (OR-bus compatible: 16'h0000 when unselected/write)
  assign mpi_bus_lo = bus_ack ? bus_data_out[15:0] : 16'h0000;

  assign per_dout = (mpi_bus_lo & {16{reg_rd[REG_INFO]}}) | (ep_sel_reg & {16{reg_rd[REG_EP_SEL]}}) |
    (ctrl_reg & {16{reg_rd[REG_CTRL]}}) | (mpi_bus_lo & {16{reg_rd[REG_STAT]}}) |
    (tx_lo_reg & {16{reg_rd[REG_TX_LO]}}) | (tx_hi_reg & {16{reg_rd[REG_TX_HI]}}) |
    (mpi_bus_lo & {16{reg_rd[REG_RX_LO]}}) | (rx_hi_reg & {16{reg_rd[REG_RX_HI]}});

  // Connect decoded bus accesses to the endpoint bank.
  peripheral_mpi_buffer #(
    .NOC_FLIT_WIDTH(NOC_FLIT_WIDTH),
    .SIZE          (SIZE),
    .N             (N)
  ) u_mpi_buffer (
    .clk(mclk),
    .rst(puc_rst),

    .noc_out_flit (noc_out_flit),
    .noc_out_last (noc_out_last),
    .noc_out_valid(noc_out_valid),
    .noc_out_ready(noc_out_ready),

    .noc_in_flit (noc_in_flit),
    .noc_in_last (noc_in_last),
    .noc_in_valid(noc_in_valid),
    .noc_in_ready(noc_in_ready),

    // Bus side (generic)
    .bus_addr    (bus_addr),
    .bus_we      (bus_we),
    .bus_en      (bus_en),
    .bus_data_in (bus_data_in),
    .bus_data_out(bus_data_out),
    .bus_ack     (bus_ack),
    .bus_err     (bus_err),

    .irq(irq)
  );
endmodule
