// Route packed stimulus to the selected NoC buffer or MPI endpoint.
module peripheral_mpi_vector_design (
  // Clock, reset, unit selection and 128-bit request and response vectors.
  input  wire         clk,
  input  wire         rst,
  input  wire [  2:0] unit_id,
  input  wire [127:0] stimulus,
  output wire [127:0] response
);
  // Unpack three 32-bit data fields and the flow-control bits above them.
  wire [31:0] noc_in_flit = stimulus[31:0];
  wire [31:0] bus_addr = stimulus[63:32];
  wire [31:0] bus_data_in = stimulus[95:64];
  wire        noc_in_valid = stimulus[96];
  wire        noc_in_last = stimulus[97];
  wire        noc_out_ready = stimulus[98];
  wire        bus_en = stimulus[99];
  wire        bus_we = stimulus[100];

  // Select one packed response using the low two bits of the unit number.
  wire [127:0] answers[0:3];
  assign response = answers[unit_id[1:0]];

  // Unit 0: peripheral_noc_buffer (DEPTH=2, FULLPACKET=0)
  if (1) begin : gen_unit_0
    // Collect output data and status bits for the unit response word.
    wire [31:0] out_flit;
    wire        out_last;
    wire        out_valid;
    wire        in_ready;
    wire [ 1:0] pkt_size;
    wire [ 7:0] pkt_size_ext = {6'b0, pkt_size};
    wire [ 7:0] flags = {2'b0, 1'b0, 1'b0, 1'b0, in_ready, out_last, out_valid};
    assign answers[0] = {48'b0, pkt_size_ext, flags, 32'b0, out_flit};

    // Gate input acceptance and output consumption by the selected unit.
    peripheral_noc_buffer #(
      .FLIT_WIDTH(32),
      .DEPTH     (2),
      .FULLPACKET(0)
    ) u_dut (
      .clk        (clk),
      .rst        (rst),
      .in_flit    (noc_in_flit),
      .in_last    (noc_in_last),
      .in_valid   ((unit_id == 3'd0) & noc_in_valid),
      .in_ready   (in_ready),
      .out_flit   (out_flit),
      .out_last   (out_last),
      .out_valid  (out_valid),
      .out_ready  ((unit_id == 3'd0) & noc_out_ready),
      .packet_size(pkt_size)
    );
  end

  // Unit 1: peripheral_noc_buffer (DEPTH=4, FULLPACKET=1)
  if (1) begin : gen_unit_1
    // Collect output data and status bits for the unit response word.
    wire [31:0] out_flit;
    wire        out_last;
    wire        out_valid;
    wire        in_ready;
    wire [ 2:0] pkt_size;
    wire [ 7:0] pkt_size_ext = {5'b0, pkt_size};
    wire [ 7:0] flags = {2'b0, 1'b0, 1'b0, 1'b0, in_ready, out_last, out_valid};
    assign answers[1] = {48'b0, pkt_size_ext, flags, 32'b0, out_flit};

    // Gate input acceptance and output consumption by the selected unit.
    peripheral_noc_buffer #(
      .FLIT_WIDTH(32),
      .DEPTH     (4),
      .FULLPACKET(1)
    ) u_dut (
      .clk        (clk),
      .rst        (rst),
      .in_flit    (noc_in_flit),
      .in_last    (noc_in_last),
      .in_valid   ((unit_id == 3'd1) & noc_in_valid),
      .in_ready   (in_ready),
      .out_flit   (out_flit),
      .out_last   (out_last),
      .out_valid  (out_valid),
      .out_ready  ((unit_id == 3'd1) & noc_out_ready),
      .packet_size(pkt_size)
    );
  end

  // Unit 2: peripheral_mpi_buffer_endpoint (NOC_FLIT_WIDTH=32, SIZE=16)
  if (1) begin : gen_unit_2
    // Collect output data and status bits for the unit response word.
    wire [31:0] out_flit;
    wire [31:0] bus_data_out;
    wire        out_last;
    wire        out_valid;
    wire        in_ready;
    wire        bus_ack;
    wire        bus_err;
    wire        irq;
    wire [ 7:0] flags = {2'b0, irq, bus_err, bus_ack, in_ready, out_last, out_valid};
    assign answers[2] = {56'b0, flags, bus_data_out, out_flit};

    // Gate input acceptance and output consumption by the selected unit.
    peripheral_mpi_buffer_endpoint #(
      .NOC_FLIT_WIDTH(32),
      .SIZE          (16)
    ) u_dut (
      .clk          (clk),
      .rst          (rst),
      .noc_out_flit (out_flit),
      .noc_out_last (out_last),
      .noc_out_valid(out_valid),
      .noc_out_ready((unit_id == 3'd2) & noc_out_ready),
      .noc_in_flit  (noc_in_flit),
      .noc_in_last  (noc_in_last),
      .noc_in_valid ((unit_id == 3'd2) & noc_in_valid),
      .noc_in_ready (in_ready),
      .bus_addr     (bus_addr),
      .bus_we       (bus_we),
      .bus_en       ((unit_id == 3'd2) & bus_en),
      .bus_data_in  (bus_data_in),
      .bus_data_out (bus_data_out),
      .bus_ack      (bus_ack),
      .bus_err      (bus_err),
      .irq          (irq)
    );
  end

  // Unit 3: peripheral_mpi_buffer (NOC_FLIT_WIDTH=32, SIZE=16, N=1)
  if (1) begin : gen_unit_3
    // Collect output data and status bits for the unit response word.
    wire [31:0] out_flit;
    wire [31:0] bus_data_out;
    wire [ 0:0] out_last;
    wire [ 0:0] out_valid;
    wire [ 0:0] in_ready;
    wire        bus_ack;
    wire        bus_err;
    wire        irq;
    wire [ 7:0] flags = {2'b0, irq, bus_err, bus_ack, in_ready[0], out_last[0], out_valid[0]};
    assign answers[3] = {56'b0, flags, bus_data_out, out_flit};

    // Gate input acceptance and output consumption by the selected unit.
    peripheral_mpi_buffer #(
      .NOC_FLIT_WIDTH(32),
      .SIZE          (16),
      .N             (1)
    ) u_dut (
      .clk          (clk),
      .rst          (rst),
      .noc_out_flit (out_flit),
      .noc_out_last (out_last),
      .noc_out_valid(out_valid),
      .noc_out_ready((unit_id == 3'd3) & noc_out_ready),
      .noc_in_flit  (noc_in_flit),
      .noc_in_last  (noc_in_last),
      .noc_in_valid ((unit_id == 3'd3) & noc_in_valid),
      .noc_in_ready (in_ready),
      .bus_addr     (bus_addr),
      .bus_we       (bus_we),
      .bus_en       ((unit_id == 3'd3) & bus_en),
      .bus_data_in  (bus_data_in),
      .bus_data_out (bus_data_out),
      .bus_ack      (bus_ack),
      .bus_err      (bus_err),
      .irq          (irq)
    );
  end
endmodule
