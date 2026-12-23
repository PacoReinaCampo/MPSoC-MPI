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
--              Procedures PERIPHERAL Design Wrapper                          --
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

-- Declare the AHB4 target interface for the testbench.
package peripheral_types_design_pkg is

  component peripheral_types_design is
    generic (
      -- Configure the network payload and endpoint buffering.
      NOC_FLIT_WIDTH : integer := 32;
      SIZE           : integer := 16;
      N              : integer := 1
    );
    port (
      -- Clock and reset for synchronous transfers.
      clk              : in    std_logic;
      rst              : in    std_logic;
      ahb4_hsel_i      : in    std_logic;
      ahb4_haddr_i     : in    std_logic_vector(31 downto 0);
      ahb4_hwdata_i    : in    std_logic_vector(31 downto 0);
      ahb4_hwrite_i    : in    std_logic;
      ahb4_hsize_i     : in    std_logic_vector(2 downto 0);
      ahb4_hburst_i    : in    std_logic_vector(2 downto 0);
      ahb4_hprot_i     : in    std_logic_vector(3 downto 0);
      ahb4_htrans_i    : in    std_logic_vector(1 downto 0);
      ahb4_hmastlock_i : in    std_logic;
      ahb4_hrdata_o    : out   std_logic_vector(31 downto 0);
      ahb4_hready_o    : out   std_logic;
      ahb4_hresp_o     : out   std_logic;
      irq              : out   std_logic
    );
  end component peripheral_types_design;

end package peripheral_types_design_pkg;

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use work.peripheral_ahb4_pkg.all;

-- Expose the AHB4 interface of the target under test.

entity peripheral_types_design is
  generic (
    -- Configure the network payload and endpoint buffering.
    NOC_FLIT_WIDTH : integer := 32;
    SIZE           : integer := 16;
    N              : integer := 1
  );
  port (
    -- Clock and reset for synchronous transfers.
    clk              : in    std_logic;
    rst              : in    std_logic;
    ahb4_hsel_i      : in    std_logic;
    ahb4_haddr_i     : in    std_logic_vector(31 downto 0);
    ahb4_hwdata_i    : in    std_logic_vector(31 downto 0);
    ahb4_hwrite_i    : in    std_logic;
    ahb4_hsize_i     : in    std_logic_vector(2 downto 0);
    ahb4_hburst_i    : in    std_logic_vector(2 downto 0);
    ahb4_hprot_i     : in    std_logic_vector(3 downto 0);
    ahb4_htrans_i    : in    std_logic_vector(1 downto 0);
    ahb4_hmastlock_i : in    std_logic;
    ahb4_hrdata_o    : out   std_logic_vector(31 downto 0);
    ahb4_hready_o    : out   std_logic;
    ahb4_hresp_o     : out   std_logic;
    irq              : out   std_logic
  );
end entity peripheral_types_design;

-- Loop transmitted flits back into the receive interface.

architecture rtl of peripheral_types_design is

  component peripheral_mpi_ahb4 is
    generic (
      -- Configure the network payload and endpoint buffering.
      NOC_FLIT_WIDTH : integer := 32;
      SIZE           : integer := 16;
      N              : integer := 1
    );
    port (
      -- Clock and reset for synchronous transfers.
      clk              : in    std_logic;
      rst              : in    std_logic;
      noc_out_flit     : out   std_logic_vector(N * NOC_FLIT_WIDTH - 1 downto 0);
      noc_out_last     : out   std_logic_vector(N - 1 downto 0);
      noc_out_valid    : out   std_logic_vector(N - 1 downto 0);
      noc_out_ready    : in    std_logic_vector(N - 1 downto 0);
      noc_in_flit      : in    std_logic_vector(N * NOC_FLIT_WIDTH - 1 downto 0);
      noc_in_last      : in    std_logic_vector(N - 1 downto 0);
      noc_in_valid     : in    std_logic_vector(N - 1 downto 0);
      noc_in_ready     : out   std_logic_vector(N - 1 downto 0);
      ahb4_hsel_i      : in    std_logic;
      ahb4_haddr_i     : in    std_logic_vector(31 downto 0);
      ahb4_hwdata_i    : in    std_logic_vector(31 downto 0);
      ahb4_hwrite_i    : in    std_logic;
      ahb4_hsize_i     : in    std_logic_vector(2 downto 0);
      ahb4_hburst_i    : in    std_logic_vector(2 downto 0);
      ahb4_hprot_i     : in    std_logic_vector(3 downto 0);
      ahb4_htrans_i    : in    std_logic_vector(1 downto 0);
      ahb4_hmastlock_i : in    std_logic;
      ahb4_hrdata_o    : out   std_logic_vector(31 downto 0);
      ahb4_hready_o    : out   std_logic;
      ahb4_hresp_o     : out   std_logic;
      irq              : out   std_logic
    );
  end component peripheral_mpi_ahb4;

  -- Loop transmitted flits back to the receive channel.
  signal noc_loop_flit  : std_logic_vector(N * NOC_FLIT_WIDTH - 1 downto 0);
  signal noc_loop_last  : std_logic_vector(N - 1 downto 0);
  signal noc_loop_valid : std_logic_vector(N - 1 downto 0);
  signal noc_loop_ready : std_logic_vector(N - 1 downto 0);

begin

  -- Apply the shared AHB4 stimulus to the target.
  u_dut : peripheral_mpi_ahb4
    generic map (
      NOC_FLIT_WIDTH => NOC_FLIT_WIDTH,
      SIZE           => SIZE,
      N              => N
    )
    port map (
      clk              => clk,
      rst              => rst,
      noc_out_flit     => noc_loop_flit,
      noc_out_last     => noc_loop_last,
      noc_out_valid    => noc_loop_valid,
      noc_out_ready    => noc_loop_ready,
      noc_in_flit      => noc_loop_flit,
      noc_in_last      => noc_loop_last,
      noc_in_valid     => noc_loop_valid,
      noc_in_ready     => noc_loop_ready,
      ahb4_hsel_i      => ahb4_hsel_i,
      ahb4_haddr_i     => ahb4_haddr_i,
      ahb4_hwdata_i    => ahb4_hwdata_i,
      ahb4_hwrite_i    => ahb4_hwrite_i,
      ahb4_hsize_i     => ahb4_hsize_i,
      ahb4_hburst_i    => ahb4_hburst_i,
      ahb4_hprot_i     => ahb4_hprot_i,
      ahb4_htrans_i    => ahb4_htrans_i,
      ahb4_hmastlock_i => ahb4_hmastlock_i,
      ahb4_hrdata_o    => ahb4_hrdata_o,
      ahb4_hready_o    => ahb4_hready_o,
      ahb4_hresp_o     => ahb4_hresp_o,
      irq              => irq
    );

end architecture rtl;
