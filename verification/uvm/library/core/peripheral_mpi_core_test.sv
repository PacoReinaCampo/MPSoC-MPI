`include "uvm_macros.svh"

// Coordinate stimulus, sampling and masked comparisons for core vectors.
package peripheral_mpi_uvm_vector_pkg;
  import uvm_pkg::*;
  import peripheral_mpi_vector_data_pkg::*;

  `uvm_analysis_imp_decl(_expected)
  `uvm_analysis_imp_decl(_observed)

  // Keep stimulus and sampled response data in a common analysis item.
  class peripheral_vector_item extends uvm_sequence_item;
    `uvm_object_utils(peripheral_vector_item)
    // Input row and the sampled interface values used for comparison.
    mpi_vector_t vector_data;
    mpi_vector_sample_t sampled_data;

    // Initialize the UVM object with its registered name.
    function new(
    // Instance name passed to the UVM base constructor.
                 input string name = "peripheral_vector_item");
      super.new(name);
    endfunction
  endclass

  // Read each vector from the configured file and send it as a separate item.
  class peripheral_vector_sequence extends uvm_sequence #(peripheral_vector_item);
    `uvm_object_utils(peripheral_vector_sequence)
    // Number of supported unit selections and vector bookkeeping.
    int unit_count;
    int count;

    // Initialize the UVM object with its registered name.
    function new(
    // Instance name passed to the UVM base constructor.
                 input string name = "peripheral_vector_sequence");
      super.new(name);
    endfunction

    // Read each vector from the configured file and send it as a separate item.
    task body();
      // Input file handle and data for the current vector.
      int                    file_id;
      peripheral_vector_item item;
      mpi_vector_t           row;

      // Read the vector count before requesting the first row.
      open_vectors(.vector_file(file_id), .count(count));
      for (int index = 1; index <= count; index++) begin
        // Validate the next input row against the configured unit count.
        read_vector(.file_id(file_id), .index(index), .unit_count(unit_count), .row(row));
        item = peripheral_vector_item::type_id::create("item");
        start_item(item);
        item.vector_data = row;
        finish_item(item);
      end
      // Reject unconsumed input before closing the vector file.
      close_vectors(file_id, count);
    endtask
  endclass

  // Arbitrate sequence items for the driver.
  class peripheral_vector_sequencer extends uvm_sequencer #(peripheral_vector_item);
    `uvm_component_utils(peripheral_vector_sequencer)

    // Bind the component to its parent in the UVM hierarchy.
    function new(input string name,  // Instance name in the UVM hierarchy.
                 input uvm_component parent  // Owning UVM component.
                   );
      super.new(name, parent);
    endfunction
  endclass

  // Apply each vector before advancing the test clock.
  class peripheral_vector_driver extends uvm_driver #(peripheral_vector_item);
    `uvm_component_utils(peripheral_vector_driver)
    // Virtual interface used to access the MPI vector signals.
    virtual peripheral_mpi_vector_interface vif;
    uvm_analysis_port #(peripheral_vector_item) expected;

    // Bind the component to its parent in the UVM hierarchy.
    function new(input string name,  // Instance name in the UVM hierarchy.
                 input uvm_component parent  // Owning UVM component.
                   );
      super.new(name, parent);
      expected = new("expected", this);
    endfunction

    // Resolve component dependencies during UVM construction.
    function void build_phase(
    // Build phase for creating components and retrieving configuration.
                              input uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual peripheral_mpi_vector_interface)::get(this, "", "vif", vif))
        `uvm_fatal("MPI", "Vector driver interface is missing")
    endfunction

    // Publish the expected item and pulse the sample strobe before advancing the clock.
    task run_phase(
    // Phase whose objections control simulation lifetime.
                   input uvm_phase phase);
      // Current vector item exchanged with the analysis path.
      peripheral_vector_item item;
      forever begin
        seq_item_port.get_next_item(item);
        expected.write(item);
        vif.present(item.vector_data);
        vif.sample = 1;
        #1ps;
        vif.sample = 0;
        vif.next_cycle();
        seq_item_port.item_done();
      end
    endtask
  endclass

  // Sample the interface after stimulus has settled.
  class peripheral_vector_monitor extends uvm_monitor;
    `uvm_component_utils(peripheral_vector_monitor)
    // Virtual interface used to access the MPI vector signals.
    virtual peripheral_mpi_vector_interface vif;
    uvm_analysis_port #(peripheral_vector_item) observed;

    // Bind the component to its parent in the UVM hierarchy.
    function new(input string name,  // Instance name in the UVM hierarchy.
                 input uvm_component parent  // Owning UVM component.
                   );
      super.new(name, parent);
      observed = new("observed", this);
    endfunction

    // Resolve component dependencies during UVM construction.
    function void build_phase(
    // Build phase for creating components and retrieving configuration.
                              input uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual peripheral_mpi_vector_interface)::get(this, "", "vif", vif))
        `uvm_fatal("MPI", "Vector monitor interface is missing")
    endfunction

    // Publish one snapshot per rising edge of the sample strobe.
    task run_phase(
    // Phase whose objections control simulation lifetime.
                   input uvm_phase phase);
      // Current vector item exchanged with the analysis path.
      peripheral_vector_item item;
      forever begin
        @(posedge vif.sample);
        item              = peripheral_vector_item::type_id::create("observed_item");
        item.sampled_data = vif.snapshot();
        observed.write(item);
      end
    endtask
  endclass

  // Match requests to samples and compare only the bits selected by the vector mask.
  class peripheral_vector_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(peripheral_vector_scoreboard)
    // Analysis channel carrying requests before sampling.
    uvm_analysis_imp_expected #(peripheral_vector_item, peripheral_vector_scoreboard) expected;
    uvm_analysis_imp_observed #(peripheral_vector_item, peripheral_vector_scoreboard) observed;
    mpi_vector_t pending;
    bit awaiting_sample;
    bit [7:0] compared;
    int checked;
    int unit_count;
    int planned;

    // Bind the component to its parent in the UVM hierarchy.
    function new(input string name,  // Instance name in the UVM hierarchy.
                 input uvm_component parent  // Owning UVM component.
                   );
      super.new(name, parent);
      expected = new("expected", this);
      observed = new("observed", this);
    endfunction

    // Keep one pending request until the monitor reports its sample.
    function void write_expected(
    // Transaction published on the analysis port.
                                 input peripheral_vector_item item);
      if (awaiting_sample) `uvm_fatal("MPI", "Previous vector was not observed")
      pending         = item.vector_data;
      awaiting_sample = 1;
    endfunction

    // Verify input identity before comparing the masked response.
    function void write_observed(
    // Transaction published on the analysis port.
                                 input peripheral_vector_item item);
      // Snapshot to compare against the pending vector.
      mpi_vector_sample_t actual;

      actual = item.sampled_data;
      if (!awaiting_sample || pending.index != actual.index || pending.unit_id != actual.unit_id ||
          pending.reset != actual.reset || pending.stimulus !== actual.stimulus)
        `uvm_fatal("MPI", "Unexpected vector on the DUT interface")
      if ((actual.response & pending.mask) !== (pending.expected & pending.mask))
        `uvm_fatal("MPI", $sformatf(
                   "Vector %0d unit %0d saw %h, expected %h, mask %h",
                   pending.index,
                   pending.unit_id,
                   actual.response,
                   pending.expected,
                   pending.mask
                   ))
      if (pending.mask != '0) compared[pending.unit_id] = 1;
      checked++;
      awaiting_sample = 0;
    endfunction

    // Check that all expected comparisons completed.
    function void check_phase(
    // Check phase after the final transaction.
                              input uvm_phase phase);
      super.check_phase(phase);
      if (awaiting_sample || planned == 0 || checked != planned)
        `uvm_fatal("MPI", $sformatf("Expected %0d vectors, got %0d", planned, checked))
      for (int unit_id = 0; unit_id < unit_count; unit_id++)
      if (!compared[unit_id]) `uvm_fatal("MPI", $sformatf("No comparison for unit %0d", unit_id))
    endfunction
  endclass

  // Group the driver and monitor with the stimulus source.
  class peripheral_vector_agent extends uvm_agent;
    `uvm_component_utils(peripheral_vector_agent)
    // Sequence arbitration and bus access components.
    peripheral_vector_sequencer sequencer;
    peripheral_vector_driver driver;
    peripheral_vector_monitor monitor;

    // Bind the component to its parent in the UVM hierarchy.
    function new(input string name,  // Instance name in the UVM hierarchy.
                 input uvm_component parent  // Owning UVM component.
                   );
      super.new(name, parent);
    endfunction

    // Resolve component dependencies during UVM construction.
    function void build_phase(
    // Build phase for creating components and retrieving configuration.
                              input uvm_phase phase);
      super.build_phase(phase);
      sequencer = peripheral_vector_sequencer::type_id::create("sequencer", this);
      driver    = peripheral_vector_driver::type_id::create("driver", this);
      monitor   = peripheral_vector_monitor::type_id::create("monitor", this);
    endfunction

    // Bind transaction ports to their consumers.
    function void connect_phase(
    // Connection phase for the analysis and sequence ports.
                                input uvm_phase phase);
      super.connect_phase(phase);
      driver.seq_item_port.connect(sequencer.seq_item_export);
    endfunction
  endclass

  // Connect transaction generation and observation to the scoreboard.
  class peripheral_vector_environment extends uvm_env;
    `uvm_component_utils(peripheral_vector_environment)
    // Stimulus and checking components connected by the environment.
    peripheral_vector_agent agent;
    peripheral_vector_scoreboard scoreboard;

    // Bind the component to its parent in the UVM hierarchy.
    function new(input string name,  // Instance name in the UVM hierarchy.
                 input uvm_component parent  // Owning UVM component.
                   );
      super.new(name, parent);
    endfunction

    // Resolve component dependencies during UVM construction.
    function void build_phase(
    // Build phase for creating components and retrieving configuration.
                              input uvm_phase phase);
      super.build_phase(phase);
      agent      = peripheral_vector_agent::type_id::create("agent", this);
      scoreboard = peripheral_vector_scoreboard::type_id::create("scoreboard", this);
    endfunction

    // Bind transaction ports to their consumers.
    function void connect_phase(
    // Connection phase for the analysis and sequence ports.
                                input uvm_phase phase);
      super.connect_phase(phase);
      agent.driver.expected.connect(scoreboard.expected);
      agent.monitor.observed.connect(scoreboard.observed);
    endfunction
  endclass

  // Run the four core configurations through the vector suite.
  virtual class peripheral_vector_test extends uvm_test;
    // Test environment shared by the stimulus and checking threads.
    peripheral_vector_environment environment;
    // Specify the number of addressable test configurations.
    pure virtual function int unit_count();

    // Bind the component to its parent in the UVM hierarchy.
    function new(input string name,  // Instance name in the UVM hierarchy.
                 input uvm_component parent  // Owning UVM component.
                   );
      super.new(name, parent);
    endfunction

    // Resolve component dependencies during UVM construction.
    function void build_phase(
    // Build phase for creating components and retrieving configuration.
                              input uvm_phase phase);
      super.build_phase(phase);
      environment = peripheral_vector_environment::type_id::create("environment", this);
    endfunction

    // Keep the run phase active until the stimulus sequence returns.
    task run_phase(
    // Phase whose objections control simulation lifetime.
                   input uvm_phase phase);
      // Sequence that feeds the configured units.
      peripheral_vector_sequence stimulus;
      phase.raise_objection(this);
      stimulus                          = peripheral_vector_sequence::type_id::create("stimulus");
      stimulus.unit_count               = unit_count();
      environment.scoreboard.unit_count = stimulus.unit_count;
      stimulus.start(environment.agent.sequencer);
      environment.scoreboard.planned = stimulus.count;
      phase.drop_objection(this);
    endtask

    // Report the outcome after transaction checking.
    function void report_phase(
    // Reporting phase after transaction checks.
                               input uvm_phase phase);
      super.report_phase(phase);
      $display("MPI vectors PASS (%0d)", environment.scoreboard.checked);
      $display("MPI suite PASS");
    endfunction
  endclass

  // Run the four core configurations through the vector suite.
  class peripheral_mpi_core_test extends peripheral_vector_test;
    `uvm_component_utils(peripheral_mpi_core_test)

    // Bind the component to its parent in the UVM hierarchy.
    function new(input string name,  // Instance name in the UVM hierarchy.
                 input uvm_component parent  // Owning UVM component.
                   );
      super.new(name, parent);
    endfunction

    // Specify the number of addressable test configurations.
    function int unit_count();
      return 4;
    endfunction
  endclass
endpackage
