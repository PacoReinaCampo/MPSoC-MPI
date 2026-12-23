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
--              AMBA4 AXI-Lite Bus Interface                                  --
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

-- AXI4 slave interface for bus functional models.

entity peripheral_bfm_slave_axi4 is
  port (
    -- Global Signals
    aclk    : in    std_logic;
    aresetn : in    std_logic; -- Active LOW

    -- Write Address Channel
    awid    : in    std_logic_vector(3 downto 0);  -- Address Write ID
    awaddr  : in    std_logic_vector(31 downto 0); -- Write Address
    awlen   : in    std_logic_vector(3 downto 0);  -- Burst Length
    awsize  : in    std_logic_vector(2 downto 0);  -- Burst Size
    awburst : in    std_logic_vector(1 downto 0);  -- Burst Type
    awlock  : in    std_logic_vector(1 downto 0);  -- Lock Type
    awcache : in    std_logic_vector(3 downto 0);  -- Cache Type
    awprot  : in    std_logic_vector(2 downto 0);  -- Protection Type
    awvalid : in    std_logic;                     -- Write Address Valid
    awready : out   std_logic;                     -- Write Address Ready

    -- Write Data Channel
    wid    : in    std_logic_vector(3 downto 0);  -- Write ID
    wdata  : in    std_logic_vector(31 downto 0); -- Write Data
    wstrb  : in    std_logic_vector(3 downto 0);  -- Write Strobes
    wlast  : in    std_logic;                     -- Write Last
    wvalid : in    std_logic;                     -- Write Valid
    wready : out   std_logic;                     -- Write Ready

    -- Write Response Channel
    bid    : out   std_logic_vector(3 downto 0); -- Response ID
    bresp  : out   std_logic_vector(1 downto 0); -- Write Response
    bvalid : out   std_logic;                    -- Write Response Valid
    bready : in    std_logic;                    -- Response Ready

    -- Read Address Channel
    arid    : in    std_logic_vector(3 downto 0);  -- Read Address ID
    araddr  : in    std_logic_vector(31 downto 0); -- Read Address
    arlen   : in    std_logic_vector(3 downto 0);  -- Burst Length
    arsize  : in    std_logic_vector(2 downto 0);  -- Burst Size
    arlock  : in    std_logic_vector(1 downto 0);  -- Lock Type
    arcache : in    std_logic_vector(3 downto 0);  -- Cache Type
    arprot  : in    std_logic_vector(2 downto 0);  -- Protection Type
    arvalid : in    std_logic;                     -- Read Address Valid
    arready : out   std_logic;                     -- Read Address Ready

    -- Read Data Channel
    rid    : out   std_logic_vector(3 downto 0);  -- Read ID
    rdata  : out   std_logic_vector(31 downto 0); -- Read Data
    rresp  : out   std_logic_vector(1 downto 0);  -- Read Response
    rlast  : out   std_logic;                     -- Read Last
    rvalid : out   std_logic;                     -- Read Valid
    rready : in    std_logic                      -- Read Ready
  );
end entity peripheral_bfm_slave_axi4;

-- Interface stub with no bus drivers.

architecture rtl of peripheral_bfm_slave_axi4 is

begin

end architecture rtl;
