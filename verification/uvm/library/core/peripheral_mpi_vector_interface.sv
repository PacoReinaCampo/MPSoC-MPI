`timescale 1ns / 1ps

// Define packed vector formats and validate input file records.
package peripheral_mpi_vector_data_pkg;
  // Reference row including the expected response and comparison mask.
  typedef struct packed {
    // Row number, unit selector, reset and packed vector data.
    int index;
    int unit_id;
    bit reset;
    logic [127:0] stimulus;
    logic [127:0] expected;
    logic [127:0] mask;
  } mpi_vector_t;

  // Observed inputs and response captured at the sampling point.
  typedef struct packed {
    // Row number, unit selector, reset and packed vector data.
    int index;
    int unit_id;
    bit reset;
    logic [127:0] stimulus;
    logic [127:0] response;
  } mpi_vector_sample_t;

  // Resolve the configured vector file and validate its row count.
  task automatic open_vectors(output int vector_file,  // Open vector stream.
                              output int count  // Row count read from the header.
                                );
    // File handles and scan status for resolving the input path.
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

  // Decode a single row and reject invalid unit numbers, reset levels and masks.
  task automatic read_vector(input int file_id,  // Input file handle.
                             input int index,  // One-based row number.
                             input int unit_count,  // Number of selectable units.
                             output mpi_vector_t row  // Validated vector fields.
                               );
    // Temporary fields read before validating and packing this row.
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

  // Reject non-whitespace data after the last row before closing the file.
  task automatic close_vectors(input int file_id,  // Input file handle.
                               input int count  // Number of expected rows.
                                 );
    // Character used to check for trailing non-whitespace data.
    int trailing;

    trailing = $fgetc(file_id);
    while (trailing == 9 || trailing == 10 || trailing == 13 || trailing == 32) trailing = $fgetc(file_id);
    if (trailing != -1) $fatal(1, "Extra vectors after %0d rows", count);
    $fclose(file_id);
  endtask
endpackage

// Drive packed vectors and sample results before advancing the test clock.
interface peripheral_mpi_vector_interface;
  import peripheral_mpi_vector_data_pkg::*;

  // Clock, reset and sample strobe for the vector driver.
  bit           clk;
  bit           rst = 1;
  bit           sample;
  int           index;
  logic [  2:0] unit_id = 0;
  logic [127:0] stimulus = 0;
  // Packed output sampled before advancing the clock.
  wire  [127:0] response;

  // Drive the selected unit and allow the response to settle before sampling.
  task automatic present(
  // Input row with reset, selection and stimulus.
                         input mpi_vector_t row);
    index    = row.index;
    unit_id  = row.unit_id[2:0];
    rst      = row.reset;
    stimulus = row.stimulus;
    #5;
  endtask

  // Pack the applied vector and current DUT response into one sample.
  function automatic mpi_vector_sample_t snapshot();
    return {index, 29'b0, unit_id, rst, stimulus, response};
  endfunction

  // Pulse the clock high for five time units before the next row.
  task automatic next_cycle;
    clk = 1;
    #5;
    clk = 0;
  endtask

  // Apply file rows in order and require at least one masked comparison per unit.
  task automatic run_vectors(
  // Number of addressable test configurations.
                             input int unit_count);
    // Input stream, row count and per-unit comparison coverage.
    int                vector_file;
    int                count;
    mpi_vector_t       row;
    bit          [7:0] compared;

    compared = '0;
    // Read the vector count before requesting the first row.
    open_vectors(.vector_file(vector_file), .count(count));
    for (int row_index = 1; row_index <= count; row_index++) begin
      // Validate the next input row against the configured unit count.
      read_vector(.file_id(vector_file), .index(row_index), .unit_count(unit_count), .row(row));
      // Allow combinational outputs to settle before checking them.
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
    // Reject unconsumed input before closing the vector file.
    close_vectors(vector_file, count);
    for (int unit_index = 0; unit_index < unit_count; unit_index++)
      if (!compared[unit_index]) $fatal(1, "No comparison for unit %0d", unit_index);
    $display("MPI vectors PASS (%0d)", count);
  endtask
endinterface
