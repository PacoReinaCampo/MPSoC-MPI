`timescale 1ns / 1ps

// Connect the MPI vector design to the UVM test environment.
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

  import uvm_pkg::*;
  import peripheral_mpi_uvm_vector_pkg::*;

  // Publish the interface before starting the registered test.
  initial begin : p_run_test
    // Factory registration of the selected core test.
    uvm_object_wrapper test_type;
    test_type = peripheral_mpi_core_test::get_type();
    // Share the interface with all matching components through the configuration database.
    uvm_config_db#(virtual peripheral_mpi_vector_interface)::set(null, "uvm_test_top.*", "vif", u_vif);
    run_test(test_type.get_type_name());
  end
endmodule
