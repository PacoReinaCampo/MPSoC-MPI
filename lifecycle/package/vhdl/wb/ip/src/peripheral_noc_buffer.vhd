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
--              Peripheral-MPI for MPSoC                                      --
--              Message Passing Interface for MPSoC                           --
--              NoC Packet Buffer                                             --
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
--   Stefan Wallentowitz <stefan.wallentowitz@tum.de>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use work.vhdl_pkg.all;

-- Queue flits and their last flags with optional complete-packet detection.

entity peripheral_noc_buffer is
  generic (
    -- Flit width and FIFO configuration.
    FLIT_WIDTH : integer := 32;
    DEPTH      : integer := 16; -- must be a power of 2
    FULLPACKET : integer := 0;

    AW : integer := 4 -- the width of the index: clog2(DEPTH)
  );
  port (
    -- Clock and reset for synchronous transfers.
    clk : in    std_logic;
    rst : in    std_logic;

    -- FIFO input side
    in_flit  : in    std_logic_vector(FLIT_WIDTH - 1 downto 0);
    in_last  : in    std_logic;
    in_valid : in    std_logic;
    in_ready : out   std_logic;

    -- FIFO output side
    out_flit  : out   std_logic_vector(FLIT_WIDTH - 1 downto 0);
    out_last  : out   std_logic;
    out_valid : out   std_logic;
    out_ready : in    std_logic;

    -- Length derived from the first buffered packet boundary.
    packet_size : out   std_logic_vector(AW downto 0)
  );
end entity peripheral_noc_buffer;

-- Maintain FIFO occupancy and support bypass when a write supplies the next output.

architecture rtl of peripheral_noc_buffer is

  ------------------------------------------------------------------------------
  -- Variables
  ------------------------------------------------------------------------------

  -- Read and write indices with FIFO occupancy and transfer enables.
  signal wr_addr       : unsigned(AW - 1 downto 0) := (others => '0');
  signal rd_addr       : unsigned(AW - 1 downto 0) := (others => '0');
  signal rd_count      : unsigned(AW downto 0)     := (others => '0');
  signal fifo_read     : std_logic;
  signal fifo_write    : std_logic;
  signal read_ram      : std_logic;
  signal write_through : std_logic;
  signal write_ram     : std_logic;

  -- Internal ready and valid flags for the FIFO.
  signal in_ready_s  : std_logic;
  signal out_valid_s : std_logic;

  -- Generic dual-port, single clock memory
  signal ram : std_logic_matrix_t(DEPTH - 1 downto 0)(FLIT_WIDTH downto 0);

  -- Buffer packet boundaries so the oldest complete packet can be located.
  signal data_last_buf     : std_logic_vector(DEPTH downto 0) := (others => '0');
  signal data_last_shifted : std_logic_vector(DEPTH downto 0);

  ------------------------------------------------------------------------------
  -- Functions
  ------------------------------------------------------------------------------

  -- Locate a packet boundary in the shifted last flags.

  function find_first_one (
    -- Shifted last flags to scan for the first packet boundary.
    data : std_logic_vector(DEPTH downto 0)
  ) return unsigned is
  begin

    for i in DEPTH downto 0 loop

      if data(i) = '1' then
        return to_unsigned(i, AW + 1);
      end if;

    end loop;

    return to_unsigned(DEPTH + 1, AW + 1);

  end function find_first_one;

begin

  ------------------------------------------------------------------------------
  -- Module Body
  ------------------------------------------------------------------------------

  -- Ensure that parameters are set to allowed values
  a_fifo_depth : assert (2 ** clog2(DEPTH)) = DEPTH
    report "noc_buffer: the DEPTH must be a power of two."
    severity failure;

  -- The actual depth is DEPTH+1 because of the output register
  in_ready_s    <= '1' when rd_count < to_unsigned(DEPTH + 1, AW + 1) else '0';
  in_ready      <= in_ready_s;
  out_valid     <= out_valid_s;
  fifo_read     <= out_valid_s and out_ready;
  fifo_write    <= in_ready_s and in_valid;
  read_ram      <= fifo_read when rd_count > to_unsigned(1, AW + 1) else '0';
  write_through <= '1' when (rd_count = to_unsigned(0, AW + 1)) or ((rd_count = to_unsigned(1, AW + 1)) and fifo_read = '1') else '0';
  write_ram     <= fifo_write and not write_through;

  -- Address logic
  p_address : process (clk)
  begin

    if rising_edge(clk) then
      if rst = '1' then
        wr_addr  <= (others => '0');
        rd_addr  <= (others => '0');
        rd_count <= (others => '0');
      else
        if fifo_write = '1' and fifo_read = '0' then
          rd_count <= rd_count + 1;
        elsif fifo_read = '1' and fifo_write = '0' then
          rd_count <= rd_count - 1;
        end if;

        if write_ram = '1' then
          wr_addr <= wr_addr + 1;
        end if;

        if read_ram = '1' then
          rd_addr <= rd_addr + 1;
        end if;
      end if;
    end if;

  end process p_address;

  -- Commit accepted writes on the rising clock edge.
  p_write : process (clk)
  begin

    if rising_edge(clk) then
      if write_ram = '1' then
        ram(to_integer(wr_addr)) <= in_last & in_flit;
      end if;
    end if;

  end process p_write;

  -- Read queued data or forward an accepted flit directly to the output.
  p_read : process (clk)
  begin

    if rising_edge(clk) then
      if read_ram = '1' then
        out_flit <= ram(to_integer(rd_addr))(FLIT_WIDTH - 1 downto 0);
        out_last <= ram(to_integer(rd_addr))(FLIT_WIDTH);
      elsif fifo_write = '1' and write_through = '1' then
        out_flit <= in_flit;
        out_last <= in_last;
      end if;
    end if;

  end process p_read;

  -- Delay output validity until the FIFO holds a complete packet.

  gen_fullpacket : if gen_packet_tracking : FULLPACKET /= 0 generate
    -- Shift packet boundaries on accepted writes and clear them on reset.
    p_last_buf : process (clk)
    begin

      if rising_edge(clk) then
        if rst = '1' then
          data_last_buf <= (others => '0');
        elsif fifo_write = '1' then
          data_last_buf <= data_last_buf(DEPTH - 1 downto 0) & in_last;
        end if;
      end if;

    end process p_last_buf;

    -- Extra logic to get the packet size in a stable manner
    data_last_shifted <= std_logic_vector(shift_left(unsigned(data_last_buf), DEPTH + 1 - to_integer(rd_count)));

    out_valid_s <= '1' when (rd_count > to_unsigned(0, AW + 1)) and (reduce_or(data_last_shifted) = '1') else '0';
    packet_size <= std_logic_vector(to_unsigned(DEPTH + 1, AW + 1) - find_first_one(data_last_shifted));
  end generate gen_fullpacket;

  -- Allow streaming as soon as the FIFO contains a flit.

  gen_no_fullpacket : if gen_streaming : FULLPACKET = 0 generate
    out_valid_s <= '1' when rd_count > to_unsigned(0, AW + 1) else '0';
    packet_size <= (others => '0');
  end generate gen_no_fullpacket;

end architecture rtl;
