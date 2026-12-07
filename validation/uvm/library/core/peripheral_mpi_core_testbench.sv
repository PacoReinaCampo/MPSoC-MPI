`timescale 1ns/1ps

module peripheral_mpi_core_testbench;

  peripheral_mpi_vector_interface vif ();
  peripheral_mpi_suite_design dut (
    .clk(vif.clk), .rst(vif.rst), .unit_id(vif.unit_id), .stimulus(vif.stimulus), .response(vif.response)
  );

  import uvm_pkg::*;
  import peripheral_mpi_uvm_vector_pkg::*;

  initial begin
    uvm_object_wrapper test_type;
    test_type = peripheral_mpi_core_test::get_type();
    uvm_config_db#(virtual peripheral_mpi_vector_interface)::set(null, "uvm_test_top.*", "vif", vif);
    run_test(test_type.get_type_name());
  end
endmodule
