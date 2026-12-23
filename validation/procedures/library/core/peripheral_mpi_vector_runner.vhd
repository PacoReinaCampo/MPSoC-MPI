library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use std.textio.all;
  use work.peripheral_mpi_vector_pkg.all;

-- Read the configured suite, apply its vectors and count completed checks.

entity peripheral_mpi_vector_runner is
  generic (
    -- Number of selectable units in the vector suite.
    UNIT_COUNT : positive range 1 to 8
  );
  port (
    -- Expected and completed vector counts with end-of-suite indication.
    planned : out   natural := 0;
    checked : out   natural := 0;
    done    : out   boolean := false
  );
end entity peripheral_mpi_vector_runner;

-- Load the suite from the configured file and compare responses before each rising edge.

architecture rtl of peripheral_mpi_vector_runner is

  -- Clock and vector connections for the selected unit.
  signal clk      : std_logic                    := '0';
  signal rst      : std_logic                    := '1';
  signal unit_id  : std_logic_vector(2 downto 0) := "000";
  signal stimulus : vector_bits_t                := (others => '0');
  signal response : vector_bits_t;

begin

  -- Connect the selected vector signals to the design under test.
  u_dut : entity work.peripheral_mpi_suite_design
    port map (
      clk      => clk,
      rst      => rst,
      unit_id  => unit_id,
      stimulus => stimulus,
      response => response
    );

  -- Drive bus transactions and check the returned data and status.
  p_stimulus : process

    -- Read the suite path before opening the vector file.
    file config_file : text open read_mode is "system.vectors";
    file vector_file : text;
    -- Text input and current vector bookkeeping.
    variable row      : line;
    variable count    : positive;
    variable current  : vector_t;
    variable compared : std_logic_vector(UNIT_COUNT - 1 downto 0) := (others => '0');

    -- Present the selected stimulus and check its masked result.

    procedure apply_vector (
      -- Vector contents and suite position.
      value : vector_t;
      index : positive
    ) is
    begin

      validate_vector(value, index, UNIT_COUNT);
      unit_id  <= std_logic_vector(to_unsigned(value.unit_id, unit_id'length));
      rst <= '1' when value.reset = 1 else '0';
      stimulus <= value.stimulus;
      wait for 5 ns;
      -- Compare only the bits enabled by the vector mask.
      a_masked_response : assert (response and value.mask) = (value.expected and value.mask)
        report "Vector " & integer'image(index) & " unit " & integer'image(value.unit_id) &
               " saw " & to_hstring(response) & ", expected " & to_hstring(value.expected) &
               ", mask " & to_hstring(value.mask)
        severity failure;
      clk <= '1';
      wait for 5 ns;
      clk <= '0';

    end procedure apply_vector;

  begin

    readline(config_file, row);
    file_open(vector_file, row.all, read_mode);
    readline(vector_file, row);
    read(row, count);
    planned <= count;

    for index in 1 to count loop

      readline(vector_file, row);
      read_vector(row, current);
      apply_vector(current, index);

      if current.mask /= (current.mask'range => '0') then
        compared(current.unit_id) := '1';
      end if;

      checked <= index;

    end loop;

    -- Require the file to end at the declared vector count.
    a_vector_count : assert endfile(vector_file) report "Extra vectors in suite" severity failure;
    file_close(vector_file);

    for unit_index in compared'range loop

      -- Require a comparison for every selected unit.
      a_unit_checked : assert compared(unit_index) = '1'
        report "No comparison for unit " & integer'image(unit_index) severity failure;

    end loop;

    report "MPI vectors PASS (" & integer'image(count) & ")" severity note;
    done <= true;
    wait;

  end process p_stimulus;

end architecture rtl;
