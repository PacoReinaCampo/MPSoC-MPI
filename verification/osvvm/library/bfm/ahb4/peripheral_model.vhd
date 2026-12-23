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
--              MPSoC-NoC Verification Template                               --
--              Osvvm BFM Model Package & Reference                           --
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

library osvvm;
  use osvvm.CoveragePkg.all;
  use work.peripheral_ahb4_pkg.all;

-- Share the AHB4 reference definitions used by the transaction checks.
package peripheral_osvvm_model_pkg is

  component peripheral_osvvm_model is
    generic (
      -- Storage capacity in words.
      MEM_DEPTH : positive := 64
    );
    port (
      -- AHB clock, active-low reset and transfer signals.
      hclk    : in    std_logic;
      hresetn : in    std_logic;

      -- AHB selection, address and transfer attributes.
      hsel      : in    std_logic;
      haddr     : in    std_logic_vector(31 downto 0);
      hwdata    : in    std_logic_vector(31 downto 0);
      hwrite    : in    std_logic;
      hsize     : in    std_logic_vector(2 downto 0);
      hburst    : in    std_logic_vector(2 downto 0);
      hprot     : in    std_logic_vector(3 downto 0);
      htrans    : in    std_logic_vector(1 downto 0);
      hmastlock : in    std_logic;
      hready    : in    std_logic;

      -- AHB read data, completion and response.
      hrdata    : out   std_logic_vector(31 downto 0);
      hreadyout : out   std_logic;
      hresp     : out   std_logic
    );
  end component peripheral_osvvm_model;

  -- Indices into the bus coverage counters.
  constant COV_BIN_FULL_WRITE : natural := 0;
  constant COV_BIN_PART_WRITE : natural := 1;
  constant COV_BIN_READBACK   : natural := 2;
  constant COV_BIN_CORNER     : natural := 3;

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
    variable res : bus_cov_bins_t;

  begin

    for i in res'range loop

      res(i) := (
                  BinVal  => (1 => (i, i)),
                  Action  => COV_COUNT,
                  Count   => 0,
                  AtLeast => 1,
                  Weight  => 1
                );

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

      if bins(i).Count < bins(i).AtLeast then
        return false;
      end if;

    end loop;

    return true;

  end function all_bus_bins_covered;

end package body peripheral_osvvm_model_pkg;

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use work.peripheral_ahb4_pkg.all;

-- Provide the reference response for AHB4 transfers.

entity peripheral_osvvm_model is
  generic (
    -- Storage capacity in words.
    MEM_DEPTH : positive := 64
  );
  port (
    -- AHB clock, active-low reset and transfer signals.
    hclk    : in    std_logic;
    hresetn : in    std_logic;

    -- AHB selection, address and transfer attributes.
    hsel      : in    std_logic;
    haddr     : in    std_logic_vector(31 downto 0);
    hwdata    : in    std_logic_vector(31 downto 0);
    hwrite    : in    std_logic;
    hsize     : in    std_logic_vector(2 downto 0);
    hburst    : in    std_logic_vector(2 downto 0);
    hprot     : in    std_logic_vector(3 downto 0);
    htrans    : in    std_logic_vector(1 downto 0);
    hmastlock : in    std_logic;
    hready    : in    std_logic;

    -- AHB read data, completion and response.
    hrdata    : out   std_logic_vector(31 downto 0);
    hreadyout : out   std_logic;
    hresp     : out   std_logic
  );
end entity peripheral_osvvm_model;

-- Model the AHB4 target registers and transfer responses.

architecture behavioral of peripheral_osvvm_model is

  -- Word array indexed by the decoded bus address.

  type mem_t is array (0 to MEM_DEPTH - 1) of std_logic_vector(31 downto 0);

  -- Data storage for the bus target.
  signal memory   : mem_t                         := (others => (others => '0'));
  signal active_q : std_logic                     := '0';
  signal write_q  : std_logic                     := '0';
  signal oob_q    : std_logic                     := '0';
  signal err_cyc  : std_logic                     := '0';
  signal addr_q   : std_logic_vector(31 downto 0) := (others => '0');
  signal size_q   : std_logic_vector(2 downto 0)  := HSIZE_WORD;
  signal hrdata_q : std_logic_vector(31 downto 0) := (others => '0');
  signal hready_q : std_logic                     := '1';
  signal hresp_q  : std_logic                     := HRESP_OKAY;

begin

  hrdata    <= hrdata_q;
  hreadyout <= hready_q;
  hresp     <= hresp_q;

  -- Update bus state on the active clock edge and honor reset priority.
  p_registers : process (hclk, hresetn)

    -- Index into the selected buffer or register bank.
    variable idx      : integer range 0 to MEM_DEPTH - 1;
    variable next_idx : integer range 0 to MEM_DEPTH - 1;
    variable next_oob : boolean;
    variable strb     : std_logic_vector(3 downto 0);
    variable word_v   : std_logic_vector(31 downto 0);

  begin

    if hresetn = '0' then
      memory   <= (others => (others => '0'));
      active_q <= '0';
      write_q  <= '0';
      oob_q    <= '0';
      err_cyc  <= '0';
      addr_q   <= (others => '0');
      size_q   <= HSIZE_WORD;
      hrdata_q <= (others => '0');
      hready_q <= '1';
      hresp_q  <= HRESP_OKAY;
    elsif rising_edge(hclk) then
      if err_cyc = '1' then
        -- Second cycle of two-cycle AHB4 ERROR response
        err_cyc  <= '0';
        hready_q <= '1';
        hresp_q  <= HRESP_ERROR;
        active_q <= '0';
      elsif hready = '1' then
        -- Complete previous data phase if it was a valid write
        if active_q = '1' and write_q = '1' and oob_q = '0' then
          idx := to_integer(unsigned(addr_q(7 downto 2)));

          case size_q is

            when HSIZE_BYTE =>

              case addr_q(1 downto 0) is

                when "00" => strb := "0001";

                when "01" => strb := "0010";

                when "10" => strb := "0100";

                when others => strb := "1000";

              end case;

            when HSIZE_HWORD =>

              if addr_q(1) = '1' then
                strb := "1100";
              else
                strb := "0011";
              end if;

            when others =>

              strb := "1111";

          end case;

          word_v := memory(idx);

          for b in 0 to 3 loop

            if strb(b) = '1' then
              word_v(8 * b + 7 downto 8 * b) := hwdata(8 * b + 7 downto 8 * b);
            end if;

          end loop;

          memory(idx) <= word_v;
        end if;

        -- Capture new address phase
        if hsel = '1' and (htrans = HTRANS_NONSEQ or htrans = HTRANS_SEQ) then
          next_oob := (haddr(31 downto 8) /= x"000000");
          next_idx := to_integer(unsigned(haddr(7 downto 2)));
          active_q <= '1';
          write_q  <= hwrite;
          addr_q   <= haddr;
          size_q   <= hsize;
          if next_oob then
            oob_q    <= '1';
            err_cyc  <= '1';
            hready_q <= '0';
            hresp_q  <= HRESP_ERROR;
            hrdata_q <= (others => '0');
          else
            oob_q    <= '0';
            hready_q <= '1';
            hresp_q  <= HRESP_OKAY;
            if hwrite = '0' then
              -- Read-after-write bypass if same word written in this cycle
              if active_q = '1' and write_q = '1' and oob_q = '0' and
                 addr_q(7 downto 2) = haddr(7 downto 2) then
                hrdata_q <= word_v;
              else
                hrdata_q <= memory(next_idx);
              end if;
            end if;
          end if;
        else
          active_q <= '0';
          oob_q    <= '0';
          hready_q <= '1';
          hresp_q  <= HRESP_OKAY;
        end if;
      end if;
    end if;

  end process p_registers;

end architecture behavioral;
