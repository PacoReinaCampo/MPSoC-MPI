// Expose the common clocked vector interface to the core test.
module peripheral_mpi_suite_design (
  // Clock, reset, unit selection and 128-bit request and response vectors.
  input  wire         clk,
  input  wire         rst,
  input  wire [  2:0] unit_id,
  input  wire [127:0] stimulus,
  output wire [127:0] response
);
  // Forward packed vectors to the unit selector.
  peripheral_mpi_vector_design u_dut (
    .clk     (clk),
    .rst     (rst),
    .unit_id (unit_id),
    .stimulus(stimulus),
    .response(response)
  );
endmodule
