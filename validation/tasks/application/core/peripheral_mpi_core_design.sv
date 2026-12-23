// Expose the vector driver interface to the selected core suite.
module peripheral_mpi_suite_design (
  // Clock and reset shared by the packet interface.
  input  wire         clk,
  input  wire         rst,
  input  wire [  2:0] unit_id,
  input  wire [127:0] stimulus,
  output wire [127:0] response
);
  // Route the stimulus to the selected design and collect its outputs.
  peripheral_mpi_vector_design u_dut (
    .clk     (clk),
    .rst     (rst),
    .unit_id (unit_id),
    .stimulus(stimulus),
    .response(response)
  );
endmodule
