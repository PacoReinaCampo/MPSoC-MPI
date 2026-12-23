// Coordinate stimulus, sampling and masked comparisons for core vectors.
package peripheral_mpi_classes_vector_pkg;
  import peripheral_mpi_vector_data_pkg::*;

  // Apply each vector before advancing the test clock.
  class peripheral_vector_driver;
    // Virtual interface used to access the MPI vector signals.
    virtual peripheral_mpi_vector_interface vif;

    // Bind the test component to the vector interface.
    function new(
    // Interface handle supplied by the test.
                 input virtual peripheral_mpi_vector_interface vif);
      this.vif = vif;
    endfunction

    // Drive the selected unit and allow the response to settle before sampling.
    task present(
    // Vector applied before advancing the clock.
                 input mpi_vector_t request);
      vif.present(request);
    endtask

    // Advance the interface clock after the current comparison.
    task advance();
      vif.next_cycle();
    endtask
  endclass

  // Sample the interface after stimulus has settled.
  class peripheral_vector_monitor;
    // Virtual interface used to access the MPI vector signals.
    virtual peripheral_mpi_vector_interface vif;

    // Bind the test component to the vector interface.
    function new(
    // Interface handle supplied by the test.
                 input virtual peripheral_mpi_vector_interface vif);
      this.vif = vif;
    endfunction

    // Read the driven inputs and outputs together from the interface.
    function mpi_vector_sample_t observe();
      return vif.snapshot();
    endfunction
  endclass

  // Match requests to samples and compare only the bits selected by the vector mask.
  class peripheral_vector_scoreboard;
    // Track completed comparisons and coverage of the selected units.
    int checked;
    bit [7:0] compared;

    // Match the stimulus before checking the masked response bits.
    function void compare(input mpi_vector_t request,  // Expected inputs and masked result.
                          input mpi_vector_sample_t actual  // Sample captured at the interface.
                            );
      if (request.index != actual.index || request.unit_id != actual.unit_id || request.reset != actual.reset ||
          request.stimulus !== actual.stimulus)
        $fatal(
          1,
          "Vector inputs differ: got %0d/%0d/%b/%h, expected %0d/%0d/%b/%h",
          actual.index,
          actual.unit_id,
          actual.reset,
          actual.stimulus,
          request.index,
          request.unit_id,
          request.reset,
          request.stimulus
        );
      if ((actual.response & request.mask) !== (request.expected & request.mask))
        $fatal(
          1,
          "Vector %0d unit %0d saw %h, expected %h, mask %h",
          request.index,
          request.unit_id,
          actual.response,
          request.expected,
          request.mask
        );
      if (request.mask != '0) compared[request.unit_id] = 1;
      checked++;
    endfunction

    // Require the declared row count and a comparison for every configured unit.
    function void verify(input int count,  // Number of expected rows.
                         input int unit_count  // Number of selectable units.
                           );
      if (checked != count) $fatal(1, "Expected %0d vectors, got %0d", count, checked);
      for (int unit_id = 0; unit_id < unit_count; unit_id++)
      if (!compared[unit_id]) $fatal(1, "No comparison for unit %0d", unit_id);
    endfunction
  endclass

  // Run the four core configurations through the vector suite.
  class peripheral_vector_test;
    // Driver and monitor handles for the active interface.
    peripheral_vector_driver driver;
    peripheral_vector_monitor monitor;
    peripheral_vector_scoreboard scoreboard;
    int unit_count;

    // Bind the test component to the vector interface.
    function new(input virtual peripheral_mpi_vector_interface vif,  // Clocked vector interface.
                 input int unit_count  // Number of selectable units.
                   );
      this.unit_count = unit_count;
      driver          = new(vif);
      monitor         = new(vif);
      scoreboard      = new();
    endfunction

    // Drive, sample and check every vector before closing the file.
    task run();
      // Input file handle and data for the current vector.
      int          file_id;
      int          count;
      mpi_vector_t request;

      // Read the vector count before requesting the first row.
      open_vectors(.vector_file(file_id), .count(count));
      for (int index = 1; index <= count; index++) begin
        // Validate the next input row against the configured unit count.
        read_vector(.file_id(file_id), .index(index), .unit_count(unit_count), .row(request));
        driver.present(request);
        scoreboard.compare(request, monitor.observe());
        driver.advance();
      end
      // Reject unconsumed input before closing the vector file.
      close_vectors(file_id, count);
      scoreboard.verify(count, unit_count);
      $display("MPI vectors PASS (%0d)", count);
    endtask
  endclass

  // Run the four core configurations through the vector suite.
  class peripheral_mpi_core_test extends peripheral_vector_test;
    // Bind the test component to the vector interface.
    function new(
    // Interface handle supplied by the test.
                 input virtual peripheral_mpi_vector_interface vif);
      super.new(vif, 4);
    endfunction
  endclass
endpackage
