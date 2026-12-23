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
--              Procedures PERIPHERAL Model                                   --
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

  -- Compare the Wishbone response with the expected transaction result.

  procedure check_mpi_resp (
    -- Diagnostic context and response values for the comparison.
    constant LABEL_S  : in string;
    constant IS_WRITE : in std_logic;
    constant DUT_ERR  : in std_logic;
    constant EXP_ERR  : in std_logic;
    constant DUT_DATA : in std_logic_vector(31 downto 0);
    constant EXP_DATA : in std_logic_vector(31 downto 0)
  );

end package peripheral_types_model_pkg;

-- Implement the subprograms declared in the package interface.

package body peripheral_types_model_pkg is

  -- Compare the Wishbone response with the expected transaction result.

  procedure check_mpi_resp (
    -- Diagnostic context and response values for the comparison.
    constant LABEL_S  : in string;
    constant IS_WRITE : in std_logic;
    constant DUT_ERR  : in std_logic;
    constant EXP_ERR  : in std_logic;
    constant DUT_DATA : in std_logic_vector(31 downto 0);
    constant EXP_DATA : in std_logic_vector(31 downto 0)
  ) is
  begin

    -- Check the error flag for this transfer.
    a_err_match : assert DUT_ERR = EXP_ERR
      report "MPI WB " & LABEL_S & " err mismatch" severity failure;

    if IS_WRITE = '0' and EXP_ERR = '0' then
      -- Check the DATA for this transfer.
      a_data_match : assert DUT_DATA = EXP_DATA
        report "MPI WB " & LABEL_S & " data mismatch: got " & to_hstring(DUT_DATA) &
               " expected " & to_hstring(EXP_DATA)
        severity failure;
    end if;

  end procedure check_mpi_resp;

end package body peripheral_types_model_pkg;
