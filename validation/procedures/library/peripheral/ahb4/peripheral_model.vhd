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
--              AMBA4 AHB-Lite Bus Interface                                  --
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
use work.peripheral_ahb4_pkg.all;

package peripheral_types_model_pkg is

  procedure check_mpi_resp(
    constant label_s  : in string;
    constant is_write : in std_logic;
    constant dut_err  : in std_logic;
    constant exp_err  : in std_logic;
    constant dut_data : in std_logic_vector(31 downto 0);
    constant exp_data : in std_logic_vector(31 downto 0)
  );

end package peripheral_types_model_pkg;

package body peripheral_types_model_pkg is
  procedure check_mpi_resp(
    constant label_s  : in string;
    constant is_write : in std_logic;
    constant dut_err  : in std_logic;
    constant exp_err  : in std_logic;
    constant dut_data : in std_logic_vector(31 downto 0);
    constant exp_data : in std_logic_vector(31 downto 0)
  ) is
  begin
    assert dut_err = exp_err
      report "MPI AHB4 " & label_s & " err mismatch" severity failure;
    if is_write = '0' and exp_err = '0' then
      assert dut_data = exp_data
        report "MPI AHB4 " & label_s & " data mismatch: got " & to_hstring(dut_data) &
               " expected " & to_hstring(exp_data)
        severity failure;
    end if;
  end procedure;
end package body peripheral_types_model_pkg;
