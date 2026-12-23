--------------------------------------------------------------------------------
--                                            __ _      _     _               --
--                                           / _(_)    | |   | |              --
--                __ _ _   _  ___  ___ _ __ | |_ _  ___| | __| |              --
--               / _` | | | |/ _ \/ _ \ '_ \|  _| |/ _ \ |/ _` |              --
--              | (_| | |_| |  __/  __/ | | | | | |  __/ | (_| |              --
--               \__, |\__,_|\___|\___|_| |_|_| |_|\___|_|\__,_|              --
--                  | |                                                       --
--                  |_|                                                       --
--                                                                            --
--                                                                            --
--              Package                                                       --
--              Hardware Description Language                                 --
--              Bus Interface                                                 --
--                                                                            --
--------------------------------------------------------------------------------

-- Copyright (c) 2017-2018 by the author(s)
--
-- Permission is hereby granted, free of charge, to any person obtaining a copy
-- of this software and associated documentation files (the "Software"), to deal
-- in the Software without restriction, including without limitation the rights
-- to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
-- copies of the Software, and to permit persons to whom the Software is
-- furnished to do so, subject to the following conditions:
--
-- The above copyright notice and this permission notice shall be included in
-- all copies or substantial portions of the Software.
--
-- THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
-- IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
-- FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
-- AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
-- LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
-- OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
-- THE SOFTWARE.
--
--------------------------------------------------------------------------------
-- Author(s):
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use ieee.math_real.all;

-- Share unconstrained array types, reductions and FIFO width calculations.
package vhdl_pkg is

  ------------------------------------------------------------------------------
  -- Types
  ------------------------------------------------------------------------------
  -- Nested unconstrained arrays of logic vectors.

  type std_logic_matrix_t is array (natural range <>) of std_logic_vector;

  -- Extend the payload to 3 nested dimensions.

  type std_logic_3_array_t is array (natural range <>) of std_logic_matrix_t;

  -- Extend the payload to 4 nested dimensions.

  type std_logic_4_array_t is array (natural range <>) of std_logic_3_array_t;

  -- Extend the payload to 5 nested dimensions.

  type std_logic_5_array_t is array (natural range <>) of std_logic_4_array_t;

  -- Extend the payload to 6 nested dimensions.

  type std_logic_6_array_t is array (natural range <>) of std_logic_5_array_t;

  -- Extend the payload to 7 nested dimensions.

  type std_logic_7_array_t is array (natural range <>) of std_logic_6_array_t;

  -- Extend the payload to 8 nested dimensions.

  type std_logic_8_array_t is array (natural range <>) of std_logic_7_array_t;

  -- Extend the payload to 9 nested dimensions.

  type std_logic_9_array_t is array (natural range <>) of std_logic_8_array_t;

  -- Coordinate-indexed arrays of logic and vector elements.

  type xy_std_logic_t is array (natural range <>, natural range <>) of std_logic;

  -- Attach a vector to each point on the two-dimensional grid.

  type xy_std_logic_vector_t is array (natural range <>, natural range <>) of std_logic_vector;

  -- Index a matrix with two independent coordinates.

  type xy_std_logic_matrix_t is array (natural range <>, natural range <>) of std_logic_matrix_t;

  -- Store a rank-3 array at each point of the two-dimensional grid.

  type xy_std_logic_3_array_t is array (natural range <>, natural range <>) of std_logic_3_array_t;

  -- Store a rank-4 array at each point of the two-dimensional grid.

  type xy_std_logic_4_array_t is array (natural range <>, natural range <>) of std_logic_4_array_t;

  -- Store a rank-5 array at each point of the two-dimensional grid.

  type xy_std_logic_5_array_t is array (natural range <>, natural range <>) of std_logic_5_array_t;

  -- Store a rank-6 array at each point of the two-dimensional grid.

  type xy_std_logic_6_array_t is array (natural range <>, natural range <>) of std_logic_6_array_t;

  -- Store a rank-7 array at each point of the two-dimensional grid.

  type xy_std_logic_7_array_t is array (natural range <>, natural range <>) of std_logic_7_array_t;

  -- Store a rank-8 array at each point of the two-dimensional grid.

  type xy_std_logic_8_array_t is array (natural range <>, natural range <>) of std_logic_8_array_t;

  -- Store a rank-9 array at each point of the two-dimensional grid.

  type xy_std_logic_9_array_t is array (natural range <>, natural range <>) of std_logic_9_array_t;

  -- Coordinate-indexed arrays of logic and vector elements.

  type xyz_std_logic_t is array (natural range <>, natural range <>, natural range <>) of std_logic;

  -- Attach a vector to each point on the three-dimensional grid.

  type xyz_std_logic_vector_t is array (natural range <>, natural range <>, natural range <>) of std_logic_vector;

  -- Index a matrix with three independent coordinates.

  type xyz_std_logic_matrix_t is array (natural range <>, natural range <>, natural range <>) of std_logic_matrix_t;

  -- Store a rank-3 array at each point of the three-dimensional grid.

  type xyz_std_logic_3_array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_3_array_t;

  -- Store a rank-4 array at each point of the three-dimensional grid.

  type xyz_std_logic_4_array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_4_array_t;

  -- Store a rank-5 array at each point of the three-dimensional grid.

  type xyz_std_logic_5_array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_5_array_t;

  -- Store a rank-6 array at each point of the three-dimensional grid.

  type xyz_std_logic_6_array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_6_array_t;

  -- Store a rank-7 array at each point of the three-dimensional grid.

  type xyz_std_logic_7_array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_7_array_t;

  -- Store a rank-8 array at each point of the three-dimensional grid.

  type xyz_std_logic_8_array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_8_array_t;

  -- Store a rank-9 array at each point of the three-dimensional grid.

  type xyz_std_logic_9_array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_9_array_t;

  -- Convert a boolean condition to a logic bit.

  function to_stdlogic (
    -- Boolean input condition.
    input          : boolean
  ) return std_logic;
  -- Reduce the entire input vector to one logic bit.

  function reduce_and (
    -- Logic vector to reduce.
    reduce_and_in   : std_logic_vector
  ) return std_logic;
  -- Reduce the entire input vector to one logic bit.

  function reduce_nand (
    -- Logic vector to reduce.
    reduce_nand_in : std_logic_vector
  ) return std_logic;
  -- Reduce the entire input vector to one logic bit.

  function reduce_nor (
    -- Logic vector to reduce.
    reduce_nor_in   : std_logic_vector
  ) return std_logic;
  -- Reduce the entire input vector to one logic bit.

  function reduce_or (
    -- Logic vector to reduce.
    reduce_or_in     : std_logic_vector
  ) return std_logic;
  -- Reduce the entire input vector to one logic bit.

  function reduce_xor (
    -- Logic vector to reduce.
    reduce_xor_in   : std_logic_vector
  ) return std_logic;
  -- Count the bits needed to address the given number of entries.

  function clog2 (
    -- Number of representable entries.
    value                : integer
  ) return integer;
  -- Return a ceiling logarithm with a minimum width of one bit.

  function clog2_width (
    -- Number of representable entries.
    value          : integer
  ) return integer;

end package vhdl_pkg;

-- Implement the subprograms declared in the package interface.

package body vhdl_pkg is

  ------------------------------------------------------------------------------
  -- Functions
  ------------------------------------------------------------------------------
  -- Convert a boolean condition to a logic bit.

  function to_stdlogic (
    -- Boolean input condition.
    input : boolean
  ) return std_logic is
  begin

    if input then
      return('1');
    else
      return('0');
    end if;

  end function to_stdlogic;

  -- Reduce the entire input vector to one logic bit.

  function reduce_and (
    -- Logic vector to reduce.
    reduce_and_in : std_logic_vector
  ) return std_logic is

    -- Partial reduction across the visited bits.
    variable reduce_and_out : std_logic := '1';

  begin

    for i in reduce_and_in'range loop

      reduce_and_out := reduce_and_out and reduce_and_in(i);

    end loop;

    return reduce_and_out;

  end function reduce_and;

  -- Reduce the entire input vector to one logic bit.

  function reduce_nand (
    -- Logic vector to reduce.
    reduce_nand_in : std_logic_vector
  ) return std_logic is
  begin

    return not reduce_and(reduce_nand_in);

  end function reduce_nand;

  -- Reduce the entire input vector to one logic bit.

  function reduce_nor (
    -- Logic vector to reduce.
    reduce_nor_in : std_logic_vector
  ) return std_logic is
  begin

    return not reduce_or(reduce_nor_in);

  end function reduce_nor;

  -- Reduce the entire input vector to one logic bit.

  function reduce_or (
    -- Logic vector to reduce.
    reduce_or_in : std_logic_vector
  ) return std_logic is

    -- Partial reduction across the visited bits.
    variable reduce_or_out : std_logic := '0';

  begin

    for i in reduce_or_in'range loop

      reduce_or_out := reduce_or_out or reduce_or_in(i);

    end loop;

    return reduce_or_out;

  end function reduce_or;

  -- Reduce the entire input vector to one logic bit.

  function reduce_xor (
    -- Logic vector to reduce.
    reduce_xor_in : std_logic_vector
  ) return std_logic is

    -- Partial reduction across the visited bits.
    variable reduce_xor_out : std_logic := '0';

  begin

    for i in reduce_xor_in'range loop

      reduce_xor_out := reduce_xor_out xor reduce_xor_in(i);

    end loop;

    return reduce_xor_out;

  end function reduce_xor;

  -- Count the bits needed to address the given number of entries.

  function clog2 (
    -- Number of representable entries.
    value : integer
  ) return integer is

    -- Intermediate values for the bit calculation.
    variable v : integer;
    variable r : integer := 0;

  begin

    v := value - 1;

    while v > 0 loop

      v := v / 2;
      r := r + 1;

    end loop;

    return r;

  end function clog2;

  -- Return a ceiling logarithm with a minimum width of one bit.

  function clog2_width (
    -- Number of representable entries.
    value : integer
  ) return integer is
  begin

    if value <= 1 then
      return 1;
    else
      return clog2(value);
    end if;

  end function clog2_width;

end package body vhdl_pkg;
