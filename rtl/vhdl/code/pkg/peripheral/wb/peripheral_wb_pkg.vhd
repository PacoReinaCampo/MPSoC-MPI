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
--              WishBone Bus Interface                                        --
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

-- Define common Wishbone widths and transfer encodings.
package peripheral_wb_pkg is

  ------------------------------------------------------------------------------
  -- Constants
  ------------------------------------------------------------------------------

  -- Bus field widths in bits.
  constant WB_ADDR_WIDTH : integer := 32;
  constant WB_DATA_WIDTH : integer := 32;
  constant WB_SEL_WIDTH  : integer := WB_DATA_WIDTH / 8;

  -- Distinguish classic cycles from bursts.
  constant CLASSIC_CYCLE : std_logic := '0';
  constant BURST_CYCLE   : std_logic := '1';

  -- Wishbone transfer direction encodings.
  constant READ    : std_logic := '0';
  constant WRITE   : std_logic := '1';
  constant READING : std_logic := '0';
  constant WRITING : std_logic := '1';

  -- Wishbone cycle type identifiers.
  constant CTI_CLASSIC      : std_logic_vector(2 downto 0) := "000";
  constant CTI_CONST_BURST  : std_logic_vector(2 downto 0) := "001";
  constant CTI_INC_BURST    : std_logic_vector(2 downto 0) := "010";
  constant CTI_END_OF_BURST : std_logic_vector(2 downto 0) := "111";

  -- Wishbone burst extension values.
  constant BTE_LINEAR  : std_logic_vector(1 downto 0) := "00";
  constant BTE_WRAP_4  : std_logic_vector(1 downto 0) := "01";
  constant BTE_WRAP_8  : std_logic_vector(1 downto 0) := "10";
  constant BTE_WRAP_16 : std_logic_vector(1 downto 0) := "11";

  ------------------------------------------------------------------------------
  -- Functions
  ------------------------------------------------------------------------------

  -- Decode the Wishbone cycle type identifier.

  function get_cycle_type (
    -- Wishbone cycle attributes.
    cti : std_logic_vector(2 downto 0)
  ) return std_logic;

  -- Detect the final beat of a Wishbone cycle.

  function wb_is_last (
    -- Wishbone cycle attributes.
    cti : std_logic_vector(2 downto 0)
  ) return std_logic;

  -- Advance the address with the selected burst wrap behavior.

  function wb_next_adr (
    -- Wishbone cycle attributes.
    adr_i : std_logic_vector(31 downto 0);
    cti_i : std_logic_vector(2 downto 0);
    bte_i : std_logic_vector(1 downto 0);
    dw    : integer
  ) return std_logic_vector;

end package peripheral_wb_pkg;

-- Implement the subprograms declared in the package interface.

package body peripheral_wb_pkg is

  -- Decode the Wishbone cycle type identifier.

  function get_cycle_type (
    -- Wishbone cycle attributes.
    cti : std_logic_vector(2 downto 0)
  ) return std_logic is
  begin

    if cti = CTI_CLASSIC then
      return CLASSIC_CYCLE;
    else
      return BURST_CYCLE;
    end if;

  end function get_cycle_type;

  -- Detect the final beat of a Wishbone cycle.

  function wb_is_last (
    -- Wishbone cycle attributes.
    cti : std_logic_vector(2 downto 0)
  ) return std_logic is
  begin

    case cti is

      when CTI_CLASSIC =>

        return '1';

      when CTI_CONST_BURST =>

        return '0';

      when CTI_INC_BURST =>

        return '0';

      when CTI_END_OF_BURST =>

        return '1';

      when others =>

        report "Illegal Wishbone B3 cycle type" severity warning;
        return '1';

    end case;

  end function wb_is_last;

  -- Advance the address with the selected burst wrap behavior.

  function wb_next_adr (
    -- Wishbone cycle attributes.
    adr_i : std_logic_vector(31 downto 0);
    cti_i : std_logic_vector(2 downto 0);
    bte_i : std_logic_vector(1 downto 0);
    dw    : integer
  ) return std_logic_vector is

    -- Intermediate address and offset calculations.
    variable adr   : unsigned(31 downto 0);
    variable shift : integer;

  begin

    if dw = 64 then
      shift := 3;
    elsif dw = 32 then
      shift := 2;
    elsif dw = 16 then
      shift := 1;
    else
      shift := 0;
    end if;

    adr := shift_right(unsigned(adr_i), shift);

    if cti_i = CTI_INC_BURST then

      case bte_i is

        when BTE_LINEAR =>

          adr := adr + 1;

        when BTE_WRAP_4 =>

          adr := adr(31 downto 2) & (adr(1 downto 0) + 1);

        when BTE_WRAP_8 =>

          adr := adr(31 downto 3) & (adr(2 downto 0) + 1);

        when BTE_WRAP_16 =>

          adr := adr(31 downto 4) & (adr(3 downto 0) + 1);

        when others =>

          null;

      end case;

    end if;

    return std_logic_vector(shift_left(adr, shift));

  end function wb_next_adr;

end package body peripheral_wb_pkg;
