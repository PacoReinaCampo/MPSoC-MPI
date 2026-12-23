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
--              Osvvm PERIPHERAL Model                                        --
--              TileLink Bus Interface                                        --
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

library osvvm;
  use osvvm.CoveragePkg.all;
  use work.peripheral_tl_pkg.all;

-- Share the TileLink reference definitions used by the transaction checks.
package peripheral_osvvm_model_pkg is

  -- Indices into the bus coverage counters.
  constant COV_BIN_READ_N   : natural := 0;
  constant COV_BIN_ENABLE   : natural := 1;
  constant COV_BIN_LOOPBACK : natural := 2;
  constant COV_BIN_ERROR    : natural := 3;

  -- Per-scenario coverage storage.

  subtype bus_cov_bins_t is CovBinType(0 to 3);

  -- Initialize the scenario coverage bins.

  function init_bus_cov return bus_cov_bins_t;
  -- Record a hit in the selected coverage bin.

  procedure mark_bus_bin (
    -- Coverage bins initialized before the first transaction.
    variable bins : inout bus_cov_bins_t;
    -- Index of the transaction or coverage entry.
    constant IDX : in natural
  );
  -- Require an observation in every coverage bin.

  function all_bus_bins_covered (
    -- Coverage bins to inspect.
    bins : bus_cov_bins_t
  ) return boolean;

end package peripheral_osvvm_model_pkg;

-- Implement the subprograms declared in the package interface.

package body peripheral_osvvm_model_pkg is

  -- Initialize the scenario coverage bins.

  function init_bus_cov return bus_cov_bins_t is

    -- Coverage bins initialized before the first transaction.
    variable res : bus_cov_bins_t := (others => ONE_BIN(ONE_BIN'low));

  begin

    for i in res'range loop

      res(i).BinVal(1) := (i, i);

    end loop;

    return res;

  end function init_bus_cov;

  -- Record a hit in the selected coverage bin.

  procedure mark_bus_bin (
    -- Coverage bins initialized before the first transaction.
    variable bins : inout bus_cov_bins_t;
    -- Index of the transaction or coverage entry.
    constant IDX : in natural
  ) is
  begin

    bins(IDX).Count := bins(IDX).Count + 1;

  end procedure mark_bus_bin;

  -- Require an observation in every coverage bin.

  function all_bus_bins_covered (
    -- Coverage bins to inspect.
    bins : bus_cov_bins_t
  ) return boolean is
  begin

    for i in bins'range loop

      if bins(i).Count = 0 then
        return false;
      end if;

    end loop;

    return true;

  end function all_bus_bins_covered;

end package body peripheral_osvvm_model_pkg;
