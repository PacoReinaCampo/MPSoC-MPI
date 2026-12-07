`timescale 1ns/1ps

module peripheral_mpi_core_testbench;

  peripheral_mpi_vector_interface vif ();
  peripheral_mpi_suite_design dut (
    .clk(vif.clk), .rst(vif.rst), .unit_id(vif.unit_id), .stimulus(vif.stimulus), .response(vif.response)
  );

  import peripheral_mpi_classes_vector_pkg::*;

  initial begin
    peripheral_mpi_core_test test_case;
    test_case = new(vif);
    test_case.run();
    $display("MPI suite PASS");
    $finish;
  end
endmodule
