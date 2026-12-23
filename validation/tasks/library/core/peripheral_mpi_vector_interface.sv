`timescale 1ns / 1ps

// Define the file format and masked comparison record for core tests.
package peripheral_mpi_vector_data_pkg;
  // Input row with a masked expected response.
  typedef struct packed {
    // Position within the current record or address window.
    int index;
    int unit_id;
    bit reset;
    logic [127:0] stimulus;
    logic [127:0] expected;
    logic [127:0] mask;
  } mpi_vector_t;

  // Captured stimulus and response for a single test cycle.
  typedef struct packed {
    // Position within the current record or address window.
    int index;
    int unit_id;
    bit reset;
    logic [127:0] stimulus;
    logic [127:0] response;
  } mpi_vector_sample_t;

  // Resolve the configured vector file and validate its row count.
  task automatic open_vectors(output int vector_file,  // Open vector stream.
                              output int count  /* Expected row count. */);
    // Configuration stream and number of fields decoded.
    int    config_file;
    int    fields;
    string vector_path;

    config_file = $fopen("system.vectors", "r");
    if (config_file == 0) $fatal(1, "Cannot open system.vectors");
    fields = $fscanf(config_file, "%s", vector_path);
    $fclose(config_file);
    if (fields != 1) $fatal(1, "Missing vector file path");

    vector_file = $fopen(vector_path, "r");
    if (vector_file == 0) $fatal(1, "Cannot open %s", vector_path);
    fields = $fscanf(vector_file, "%d", count);
    if (fields != 1 || count <= 0) $fatal(1, "Invalid vector count in %s", vector_path);
  endtask

  // Decode a row and reject invalid unit indices or comparison masks.
  task automatic read_vector(input int file_id,  // Input stream.
                             input int index,  // Current row number.
                             input int unit_count,  // Number of selectable units.
                             output mpi_vector_t row  /* Decoded input and reference values. */);
    // Decoded row fields and scan result.
    int           fields;
    int           unit_id;
    int           reset;
    logic [127:0] stimulus;
    logic [127:0] expected;
    logic [127:0] mask;

    fields = $fscanf(file_id, "%d %d %h %h %h", unit_id, reset, stimulus, expected, mask);
    if (fields != 5 || unit_id < 0 || unit_id >= unit_count || reset < 0 || reset > 1)
      $fatal(1, "Invalid vector %0d", index);
    if ($isunknown(mask) || $isunknown(expected & mask) || (mask == '0 && reset == 0))
      $fatal(1, "Invalid comparison mask or expected value in vector %0d", index);
    row = {index, unit_id, reset[0], stimulus, expected, mask};
  endtask

  // Reject trailing vector data before closing the input file.
  task automatic close_vectors(input int file_id,  // Input stream.
                               input int count  /* Expected row count. */);
    // Character used to check for unexpected input after the final row.
    int trailing;

    trailing = $fgetc(file_id);
    while (trailing == 9 || trailing == 10 || trailing == 13 || trailing == 32) trailing = $fgetc(file_id);
    if (trailing != -1) $fatal(1, "Extra vectors after %0d rows", count);
    $fclose(file_id);
  endtask
endpackage

// Drive and sample the core vector bus one cycle at a time.
interface peripheral_mpi_vector_interface;
  import peripheral_mpi_vector_data_pkg::*;

  // Free-running clock shared by the test driver and the design.
  bit           clk;
  bit           rst = 1;
  bit           sample;
  int           index;
  logic [  2:0] unit_id = 0;
  logic [127:0] stimulus = 0;
  // Packed result returned to the vector checker.
  wire  [127:0] response;

  // Apply a complete vector before advancing the clock.
  task automatic present(input mpi_vector_t row  /* Decoded vector to apply. */);
    index    = row.index;
    unit_id  = row.unit_id[2:0];
    rst      = row.reset;
    stimulus = row.stimulus;
    #5;
  endtask

  // Capture the current stimulus and response with their vector index.
  function automatic mpi_vector_sample_t snapshot();
    return {index, 29'b0, unit_id, rst, stimulus, response};
  endfunction

  // Clock the selected design once and return to the low phase.
  task automatic next_cycle;
    clk = 1;
    #5;
    clk = 0;
  endtask

  // Compare masked outputs before each edge and require coverage of every unit.
  task automatic run_vectors(input int unit_count  /* Number of selectable units to cover. */);
    // Open vector stream and expected number of rows.
    int                vector_file;
    int                count;
    mpi_vector_t       row;
    bit          [7:0] compared;

    compared = '0;
    open_vectors(vector_file, count);
    for (int row_index = 1; row_index <= count; row_index++) begin
      // Decode the next row and validate the selected unit.
      read_vector(vector_file, row_index, unit_count, row);
      // Allow the response to settle before the masked comparison.
      present(row);
      if ((response & row.mask) !== (row.expected & row.mask))
        $fatal(
          1,
          "Vector %0d unit %0d saw %h, expected %h, mask %h",
          row.index,
          row.unit_id,
          response,
          row.expected,
          row.mask
        );
      if (row.mask != '0) compared[row.unit_id] = 1;
      next_cycle();
    end
    close_vectors(vector_file, count);
    for (int unit_index = 0; unit_index < unit_count; unit_index++)
      if (!compared[unit_index]) $fatal(1, "No comparison for unit %0d", unit_index);
    $display("MPI vectors PASS (%0d)", count);
  endtask
endinterface
