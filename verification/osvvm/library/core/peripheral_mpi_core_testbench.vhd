library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use std.env.all;
  use std.textio.all;
  use work.peripheral_mpi_vector_pkg.all;

library osvvm;
  use osvvm.CoveragePkg.all;
  use work.peripheral_mpi_coverage_pkg.all;

-- Check vector execution across the MPI core configurations.

entity peripheral_mpi_core_tb is
end entity peripheral_mpi_core_tb;

-- Coordinate suite execution and completion checks.

architecture rtl of peripheral_mpi_core_tb is

  -- Number of selectable units in the vector suite.
  constant UNITS_UNDER_TEST : positive := 4;

  -- Clock and vector connections for the selected unit.
  signal clk         : std_logic := '0';
  signal request     : vector_t  := (0, 1, (others => '0'), (others => '0'), (others => '0'));
  signal reset       : std_logic;
  signal unit_select : std_logic_vector(2 downto 0);
  signal response    : vector_bits_t;
  signal observed    : vector_sample_t;

begin

  reset       <= '1' when request.reset = 1 else '0';
  unit_select <= std_logic_vector(to_unsigned(request.unit_id, unit_select'length));
  observed    <= (to_integer(unsigned(unit_select)), reset, request.stimulus, response);

  -- Connect the selected vector signals to the design under test.
  u_dut : entity work.peripheral_mpi_suite_design
    port map (
      clk      => clk,
      rst      => reset,
      unit_id  => unit_select,
      stimulus => request.stimulus,
      response => response
    );

  -- Apply each vector and check the masked response before advancing the clock.
  p_run_suite : process

    -- Read the suite path before opening the vector file.
    file config_file : text open read_mode is "system.vectors";
    file vector_file : text;
    -- Text input and current vector bookkeeping.
    variable input       : line;
    variable count       : positive;
    variable row         : vector_t;
    variable resets      : CovBinType(1 to 4) := (others => ONE_BIN(ONE_BIN'low));
    variable comparisons : CovBinType(1 to 4) := (others => ONE_BIN(ONE_BIN'low));

  begin

    readline(config_file, input);
    file_open(vector_file, input.all, read_mode);
    readline(vector_file, input);
    read(input, count);

    for unit_index in 1 to 4 loop

      resets(unit_index).BinVal(1)      := (unit_index, unit_index);
      comparisons(unit_index).BinVal(1) := (unit_index, unit_index);

    end loop;

    for index in 1 to count loop

      readline(vector_file, input);
      read_vector(input, row);
      validate_vector(row, index, UNITS_UNDER_TEST);
      request <= row;
      wait for 5 ns;

      -- Confirm that the intended stimulus reached the selected unit.
      a_vector_input : assert observed.selected = row.unit_id and observed.stimulus = row.stimulus
        report "Incorrect vector at DUT input" severity failure;
      -- Compare only the bits enabled by the vector mask.
      a_masked_response : assert (observed.response and row.mask) = (row.expected and row.mask)
        report "Vector " & integer'image(index) & " unit " & integer'image(observed.selected) &
               " saw " & to_hstring(observed.response) & ", expected " & to_hstring(row.expected)
        severity failure;

      if observed.reset = '1' then
        mark_bin(resets, observed.selected + 1);
      end if;

      if row.mask /= (row.mask'range => '0') then
        mark_bin(comparisons, observed.selected + 1);
      end if;

      clk <= '1';
      wait for 5 ns;
      clk <= '0';

    end loop;

    -- Require the file to end at the declared vector count.
    a_vector_count : assert endfile(vector_file) report "Extra vectors in suite" severity failure;
    file_close(vector_file);
    -- Require a reset sample for every unit.
    a_reset_coverage : assert all_bins_covered(resets) report "Incomplete MPI reset coverage" severity failure;
    -- Require a comparison for every selected unit.
    a_unit_coverage : assert all_bins_covered(comparisons) report "Incomplete MPI unit coverage" severity failure;
    report "MPI vectors PASS (" & integer'image(count) & ")" severity note;
    report "MPI suite PASS" severity note;
    finish;
    wait;

  end process p_run_suite;

end architecture rtl;
