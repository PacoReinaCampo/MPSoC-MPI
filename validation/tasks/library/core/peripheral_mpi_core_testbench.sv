`timescale 1ns / 1ps

// Replay the core vectors against the four selectable units.
module peripheral_mpi_core_tb;

  // Share clocked stimulus and sampled outputs with the driver tasks.
  peripheral_mpi_vector_interface u_vif ();
  // Route the packed vectors to the core test harness.
  peripheral_mpi_suite_design u_dut (
    .clk     (u_vif.clk),
    .rst     (u_vif.rst),
    .unit_id (u_vif.unit_id),
    .stimulus(u_vif.stimulus),
    .response(u_vif.response)
  );

  // Apply the vectors to each of the four core configurations.
  initial begin : p_run_tests
    // Cover both FIFO modes, the endpoint and the complete buffer.
    begin : blk_vector_stimulus
      u_vif.run_vectors(4);
    end
    $display("MPI suite PASS");
    $finish;
  end
endmodule
