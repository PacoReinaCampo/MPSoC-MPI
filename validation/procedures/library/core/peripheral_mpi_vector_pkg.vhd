library ieee;
  use ieee.std_logic_1164.all;
  use std.textio.all;

-- Define the suite record format and validate masked response checks.
package peripheral_mpi_vector_pkg is

  -- Packed test stimulus or response width.

  subtype vector_bits_t is std_logic_vector(127 downto 0);

  -- One input row with its expected result and comparison mask.

  type vector_t is record
    -- Unit selection, reset, stimulus and masked expectations.
    unit_id  : natural range 0 to 7;
    reset    : natural range 0 to 1;
    stimulus : vector_bits_t;
    expected : vector_bits_t;
    mask     : vector_bits_t;
  end record;

  -- Valid unit identifiers and per-unit comparison tracking.

  subtype unit_id_t is natural range 0 to 7;

  -- Track whether each unit received a valid comparison.

  type unit_hits_t is array (unit_id_t range <>) of boolean;

  -- Input selection and output sampled for one suite step.

  type vector_sample_t is record
    -- Snapshot of the selected unit and its observed response.
    selected : unit_id_t;
    reset    : std_logic;
    stimulus : vector_bits_t;
    response : vector_bits_t;
  end record;

  -- Reject an invalid unit or an indeterminate comparison mask.

  procedure validate_vector (
    -- Vector contents and suite position.
    value      : vector_t;
    index      : positive;
    unit_count : positive
  );
  -- Parse the unit, reset and packed fields from one text row.

  procedure read_vector (
    -- Text input and current vector bookkeeping.
    variable row : inout line;
    value        : out vector_t
  );

end package peripheral_mpi_vector_pkg;

-- Implement the subprograms declared in the package interface.

package body peripheral_mpi_vector_pkg is

  -- Reject an invalid unit or an indeterminate comparison mask.

  procedure validate_vector (
    -- Vector contents and suite position.
    value      : vector_t;
    index      : positive;
    unit_count : positive
  ) is
  begin

    -- Reject vectors outside the configured unit count.
    a_unit_range : assert value.unit_id < unit_count
      report "Invalid unit in vector " & integer'image(index) severity failure;
    -- Reject unknown mask bits and undefined expected data under the mask.
    a_comparison_mask : assert not is_x(value.mask) and not is_x(value.expected and value.mask)
      and (value.mask /= (value.mask'range => '0') or value.reset = 1)
      report "Invalid comparison mask or expected value in vector " & integer'image(index) severity failure;

  end procedure validate_vector;

  -- Parse the unit, reset and packed fields from one text row.

  procedure read_vector (
    -- Text input and current vector bookkeeping.
    variable row : inout line;
    value        : out vector_t
  ) is
  begin

    read(row, value.unit_id);
    read(row, value.reset);
    hread(row, value.stimulus);
    hread(row, value.expected);
    hread(row, value.mask);

  end procedure read_vector;

end package body peripheral_mpi_vector_pkg;
