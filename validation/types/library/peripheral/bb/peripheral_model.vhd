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
--              BackBone Bus Interface                                        --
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
  use work.peripheral_bb_pkg.all;

-- Share the backbone reference definitions used by the transaction checks.
package peripheral_types_model_pkg is

  -- Stimulus and expected response for one transaction.

  type bus_tx_t is record
    -- Transaction fields and expected result.
    we         : std_logic_vector(BB_WE_WIDTH - 1 downto 0);
    addr       : std_logic_vector(BB_ADDR_WIDTH - 1 downto 0);
    din        : std_logic_vector(BB_DATA_WIDTH - 1 downto 0);
    exp_dout   : std_logic_vector(BB_DATA_WIDTH - 1 downto 0);
    post_delay : natural;
  end record;

  -- Sequence of bus transactions with expected outcomes.

  type bus_cases_t is array (natural range <>) of bus_tx_t;

  -- Ordered bus stimuli with expected results and timing.
  constant BUS_TEST_VECTOR : bus_cases_t(0 to 20) := (("00", std_logic_vector(unsigned(BB_BASE_WORD) + 0), x"0000", x"0001", 0), ("11", std_logic_vector(unsigned(BB_BASE_WORD) + 2), x"0001", x"0000", 0), ("00", std_logic_vector(unsigned(BB_BASE_WORD) + 3), x"0000", x"0000", 0), ("11", std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"1234", x"0000", 0), ("01", std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"00EF", x"0000", 0), ("10", std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"BE00", x"0000", 0), ("00", std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"0000", x"BEEF", 0), ("11", std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"0002", x"0000", 0), ("11", std_logic_vector(unsigned(BB_BASE_WORD) + 5), x"0000", x"0000", 0), ("11", std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"0001", x"0000", 0), ("11", std_logic_vector(unsigned(BB_BASE_WORD) + 5), x"CAFE", x"0000", 0), ("11", std_logic_vector(unsigned(BB_BASE_WORD) + 4), x"0002", x"0000", 0), ("11", std_logic_vector(unsigned(BB_BASE_WORD) + 5), x"BEEF", x"0000", 6), ("00", std_logic_vector(unsigned(BB_BASE_WORD) + 3), x"0000", x"0001", 0), ("00", std_logic_vector(unsigned(BB_BASE_WORD) + 6), x"0000", x"0002", 0), ("00", std_logic_vector(unsigned(BB_BASE_WORD) + 7), x"0000", x"0000", 0), ("00", std_logic_vector(unsigned(BB_BASE_WORD) + 6), x"0000", x"0001", 0), ("00", std_logic_vector(unsigned(BB_BASE_WORD) + 7), x"0000", x"CAFE", 0), ("00", std_logic_vector(unsigned(BB_BASE_WORD) + 6), x"0000", x"0002", 0), ("00", std_logic_vector(unsigned(BB_BASE_WORD) + 7), x"0000", x"BEEF", 0), ("00", "00000000010000",                             x"0000", x"0000", 0));

end package peripheral_types_model_pkg;
