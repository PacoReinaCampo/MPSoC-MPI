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
--              Bus Functional Model                                          --
--              BackBone Bus Interface                                        --
--                                                                            --
--------------------------------------------------------------------------------

-- Copyright (c) 2018-2019 by the author(s)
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

-- Define common backbone widths and transfer encodings.
package peripheral_bb_pkg is

  ------------------------------------------------------------------------------
  -- Constants
  ------------------------------------------------------------------------------

  -- Address bus (BackBone Bus 14-bit word address)
  constant AW : integer := 14;

  -- Data bus (BackBone Bus 16-bit data)
  constant DW : integer := 16;

  -- Write enable bus (BackBone Bus 2-bit byte write strobes)
  constant WW : integer := 2;

  -- Memory size in bytes (14-bit word address = 32 KiB)
  constant MEMORY_SIZE : std_logic_vector(31 downto 0) := X"00008000";

  -- BackBone Bus peripheral parameters
  constant BB_ADDR_WIDTH : integer                       := 14;
  constant BB_DATA_WIDTH : integer                       := 16;
  constant BB_WE_WIDTH   : integer                       := 2;
  constant BB_BASE_ADDR  : std_logic_vector(14 downto 0) := "000000110010000";
  constant BB_BASE_WORD  : std_logic_vector(13 downto 0) := BB_BASE_ADDR(14 downto 1);
  constant BB_DEC_WD     : integer                       := 3;

  -- Addresses of the backbone control registers.
  constant BB_CNTRL1 : std_logic_vector(1 downto 0) := "00";
  constant BB_CNTRL2 : std_logic_vector(1 downto 0) := "01";
  constant BB_CNTRL3 : std_logic_vector(1 downto 0) := "10";
  constant BB_CNTRL4 : std_logic_vector(1 downto 0) := "11";

  -- MPI BackBone 16-bit register offsets (word offsets from BB_BASE_WORD)
  constant BB_MPI_DEC_WD : integer                      := 4;
  constant BB_MPI_INFO   : std_logic_vector(2 downto 0) := "000";
  constant BB_MPI_EP_SEL : std_logic_vector(2 downto 0) := "001";
  constant BB_MPI_CTRL   : std_logic_vector(2 downto 0) := "010";
  constant BB_MPI_STAT   : std_logic_vector(2 downto 0) := "011";
  constant BB_MPI_TX_LO  : std_logic_vector(2 downto 0) := "100";
  constant BB_MPI_TX_HI  : std_logic_vector(2 downto 0) := "101";
  constant BB_MPI_RX_LO  : std_logic_vector(2 downto 0) := "110";
  constant BB_MPI_RX_HI  : std_logic_vector(2 downto 0) := "111";

end package peripheral_bb_pkg;
