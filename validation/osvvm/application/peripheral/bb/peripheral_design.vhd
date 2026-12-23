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
--              Osvvm PERIPHERAL Design Wrapper                               --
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

-- Declare the backbone target interface for the testbench.
package peripheral_osvvm_design_pkg is

  component peripheral_osvvm_design is
    generic (
      -- Start of the memory-mapped window.
      BASE_ADDR      : std_logic_vector(14 downto 0) := BB_BASE_ADDR;
      NOC_FLIT_WIDTH : integer                       := 32;
      SIZE           : integer                       := 16;
      N              : integer                       := 1
    );
    port (
      -- Backbone clock, reset and register interface.
      mclk     : in    std_logic;
      puc_rst  : in    std_logic;
      per_addr : in    std_logic_vector(BB_ADDR_WIDTH - 1 downto 0);
      per_din  : in    std_logic_vector(BB_DATA_WIDTH - 1 downto 0);
      per_en   : in    std_logic;
      per_we   : in    std_logic_vector(BB_WE_WIDTH - 1 downto 0);
      per_dout : out   std_logic_vector(BB_DATA_WIDTH - 1 downto 0);
      irq      : out   std_logic
    );
  end component peripheral_osvvm_design;

end package peripheral_osvvm_design_pkg;

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use work.peripheral_bb_pkg.all;

-- Expose the backbone interface of the target under test.

entity peripheral_osvvm_design is
  generic (
    -- Start of the memory-mapped window.
    BASE_ADDR      : std_logic_vector(14 downto 0) := BB_BASE_ADDR;
    NOC_FLIT_WIDTH : integer                       := 32;
    SIZE           : integer                       := 16;
    N              : integer                       := 1
  );
  port (
    -- Backbone clock, reset and register interface.
    mclk     : in    std_logic;
    puc_rst  : in    std_logic;
    per_addr : in    std_logic_vector(BB_ADDR_WIDTH - 1 downto 0);
    per_din  : in    std_logic_vector(BB_DATA_WIDTH - 1 downto 0);
    per_en   : in    std_logic;
    per_we   : in    std_logic_vector(BB_WE_WIDTH - 1 downto 0);
    per_dout : out   std_logic_vector(BB_DATA_WIDTH - 1 downto 0);
    irq      : out   std_logic
  );
end entity peripheral_osvvm_design;

-- Loop transmitted flits back into the receive interface.

architecture rtl of peripheral_osvvm_design is

  component peripheral_mpi_bb is
    generic (
      -- Start of the memory-mapped window.
      BASE_ADDR      : std_logic_vector(14 downto 0) := BB_BASE_ADDR;
      NOC_FLIT_WIDTH : integer                       := 32;
      SIZE           : integer                       := 16;
      N              : integer                       := 1
    );
    port (
      -- Backbone clock, reset and register interface.
      mclk          : in    std_logic;
      puc_rst       : in    std_logic;
      noc_out_flit  : out   std_logic_vector(N * NOC_FLIT_WIDTH - 1 downto 0);
      noc_out_last  : out   std_logic_vector(N - 1 downto 0);
      noc_out_valid : out   std_logic_vector(N - 1 downto 0);
      noc_out_ready : in    std_logic_vector(N - 1 downto 0);
      noc_in_flit   : in    std_logic_vector(N * NOC_FLIT_WIDTH - 1 downto 0);
      noc_in_last   : in    std_logic_vector(N - 1 downto 0);
      noc_in_valid  : in    std_logic_vector(N - 1 downto 0);
      noc_in_ready  : out   std_logic_vector(N - 1 downto 0);
      per_addr      : in    std_logic_vector(BB_ADDR_WIDTH - 1 downto 0);
      per_din       : in    std_logic_vector(BB_DATA_WIDTH - 1 downto 0);
      per_en        : in    std_logic;
      per_we        : in    std_logic_vector(BB_WE_WIDTH - 1 downto 0);
      per_dout      : out   std_logic_vector(BB_DATA_WIDTH - 1 downto 0);
      irq           : out   std_logic
    );
  end component peripheral_mpi_bb;

  -- Loop transmitted flits back to the receive channel.
  signal noc_loop_flit  : std_logic_vector(N * NOC_FLIT_WIDTH - 1 downto 0);
  signal noc_loop_last  : std_logic_vector(N - 1 downto 0);
  signal noc_loop_valid : std_logic_vector(N - 1 downto 0);
  signal noc_loop_ready : std_logic_vector(N - 1 downto 0);

begin

  -- Apply the shared backbone stimulus to the target.
  u_dut : peripheral_mpi_bb
    generic map (
      BASE_ADDR      => BASE_ADDR,
      NOC_FLIT_WIDTH => NOC_FLIT_WIDTH,
      SIZE           => SIZE,
      N              => N
    )
    port map (
      mclk          => mclk,
      puc_rst       => puc_rst,
      noc_out_flit  => noc_loop_flit,
      noc_out_last  => noc_loop_last,
      noc_out_valid => noc_loop_valid,
      noc_out_ready => noc_loop_ready,
      noc_in_flit   => noc_loop_flit,
      noc_in_last   => noc_loop_last,
      noc_in_valid  => noc_loop_valid,
      noc_in_ready  => noc_loop_ready,
      per_addr      => per_addr,
      per_din       => per_din,
      per_en        => per_en,
      per_we        => per_we,
      per_dout      => per_dout,
      irq           => irq
    );

end architecture rtl;
