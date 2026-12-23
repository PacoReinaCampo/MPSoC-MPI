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
--              Peripheral-BFM for MPSoC                                      --
--              Bus Functional Model for MPSoC                                --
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

-- backbone master interface for bus functional models.

entity peripheral_bfm_master_bb is
  generic (
    -- Address bits used to index the FIFO.
    AW : integer := 14;
    DW : integer := 16;
    WW : integer := 2
  );
  port (
    -- Global Signals
    mclk    : in    std_logic;
    puc_rst : in    std_logic;

    -- BackBone Bus Master Interface
    per_addr : out   std_logic_vector(AW - 1 downto 0);
    per_din  : out   std_logic_vector(DW - 1 downto 0);
    per_en   : out   std_logic;
    per_we   : out   std_logic_vector(WW - 1 downto 0);

    -- Read data returned on the peripheral bus.
    per_dout : in    std_logic_vector(DW - 1 downto 0)
  );
end entity peripheral_bfm_master_bb;

-- Interface stub with no bus drivers.

architecture rtl of peripheral_bfm_master_bb is

begin

end architecture rtl;
