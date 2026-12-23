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
--              MPSoC-MPI Verification                                        --
--              Types PERIPHERAL Model                                        --
--              WishBone B4 Bus Interface                                     --
--                                                                            --
--------------------------------------------------------------------------------
-- Copyright (c) 2022-2025 by the author(s)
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
  use work.peripheral_wb_pkg.all;

-- Share the Wishbone reference definitions used by the transaction checks.
package peripheral_types_model_pkg is

  -- Stimulus and expected response for one transaction.

  type bus_tx_t is record
    -- Transaction fields and expected result.
    we         : std_logic;
    addr       : std_logic_vector(31 downto 0);
    wdata      : std_logic_vector(31 downto 0);
    exp_data   : std_logic_vector(31 downto 0);
    exp_err    : std_logic;
    post_delay : natural;
  end record;

  -- Sequence of bus transactions with expected outcomes.

  type bus_cases_t is array (natural range <>) of bus_tx_t;

  -- Ordered bus stimuli with expected results and timing.
  constant BUS_TEST_VECTOR : bus_cases_t(0 to 9) := (('0', x"00000000", x"00000000", x"00000001", '0', 0), ('1', x"00002004", x"00000001", x"00000000", '0', 0), ('0', x"00002004", x"00000000", x"00000000", '0', 0), ('1', x"00002000", x"00000002", x"00000000", '0', 0), ('1', x"00002000", x"CAFE0001", x"00000000", '0', 0), ('1', x"00002000", x"BEEF0002", x"00000000", '0', 6), ('0', x"00002000", x"00000000", x"00000002", '0', 0), ('0', x"00002000", x"00000000", x"CAFE0001", '0', 0), ('0', x"00002000", x"00000000", x"BEEF0002", '0', 0), ('0', x"00002008", x"00000000", x"00000000", '1', 0));

end package peripheral_types_model_pkg;
