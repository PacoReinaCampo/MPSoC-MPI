`timescale 1ns / 1ps

// Connect the MPI vector design to the class-based test environment.
module peripheral_mpi_core_tb;

  // Expose one interface instance to both stimulus and observation.
  peripheral_mpi_vector_interface u_vif ();
  // Connect the design to the signals driven and sampled by the test.
  peripheral_mpi_suite_design u_dut (
    .clk     (u_vif.clk),
    .rst     (u_vif.rst),
    .unit_id (u_vif.unit_id),
    .stimulus(u_vif.stimulus),
    .response(u_vif.response)
  );

  import peripheral_mpi_classes_vector_pkg::*;

  // Construct the test and run the complete vector suite.
  initial begin : p_run_test
    // Core test bound to the local vector interface.
    peripheral_mpi_core_test test_case;
    test_case = new(u_vif);
    test_case.run();
    $display("MPI suite PASS");
    $finish;
  end
endmodule
