module peripheral_mpi_suite_design (
  input  wire         clk,
  input  wire         rst,
  input  wire [  2:0] unit_id,
  input  wire [127:0] stimulus,
  output wire [127:0] response
);
  peripheral_mpi_vector_design dut (
    .clk     (clk),
    .rst     (rst),
    .unit_id (unit_id),
    .stimulus(stimulus),
    .response(response)
  );
endmodule
