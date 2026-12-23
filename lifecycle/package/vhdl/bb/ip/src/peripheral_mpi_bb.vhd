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
--   Stefan Wallentowitz <stefan.wallentowitz@tum.de>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

-- Implement the backbone interface to the MPI register window.

entity peripheral_mpi_bb is
  generic (
    -- Start of the memory-mapped window.
    BASE_ADDR      : std_logic_vector(14 downto 0) := "000000110010000";
    NOC_FLIT_WIDTH : integer                       := 32;
    SIZE           : integer                       := 16;
    N              : integer                       := 1
  );
  port (
    -- Backbone clock, reset and register interface.
    mclk    : in    std_logic;
    puc_rst : in    std_logic;

    -- Transmit flits when valid and ready coincide, with last marking the end of a packet.
    noc_out_flit  : out   std_logic_vector(N * NOC_FLIT_WIDTH - 1 downto 0);
    noc_out_last  : out   std_logic_vector(N - 1 downto 0);
    noc_out_valid : out   std_logic_vector(N - 1 downto 0);
    noc_out_ready : in    std_logic_vector(N - 1 downto 0);

    -- Receive flits and their last flags subject to backpressure.
    noc_in_flit  : in    std_logic_vector(N * NOC_FLIT_WIDTH - 1 downto 0);
    noc_in_last  : in    std_logic_vector(N - 1 downto 0);
    noc_in_valid : in    std_logic_vector(N - 1 downto 0);
    noc_in_ready : out   std_logic_vector(N - 1 downto 0);

    -- BackBone Bus Interface
    per_addr : in    std_logic_vector(13 downto 0);
    per_din  : in    std_logic_vector(15 downto 0);
    per_en   : in    std_logic;
    per_we   : in    std_logic_vector(1 downto 0);
    per_dout : out   std_logic_vector(15 downto 0);

    -- Interrupt indication from the MPI endpoint logic.
    irq : out   std_logic
  );
end entity peripheral_mpi_bb;

-- Adapt the backbone signals to the MPI register interface.

architecture rtl of peripheral_mpi_bb is

  ------------------------------------------------------------------------------
  -- Components
  ------------------------------------------------------------------------------

  component peripheral_mpi_buffer
    generic (
      -- Configure the network payload and endpoint buffering.
      NOC_FLIT_WIDTH : integer := 32;
      SIZE           : integer := 16;
      N              : integer := 1
    );
    port (
      -- Clock and reset for synchronous transfers.
      clk : in    std_logic;
      rst : in    std_logic;

      -- Transmit flits when valid and ready coincide, with last marking the end of a packet.
      noc_out_flit  : out   std_logic_vector(N * NOC_FLIT_WIDTH - 1 downto 0);
      noc_out_last  : out   std_logic_vector(N - 1 downto 0);
      noc_out_valid : out   std_logic_vector(N - 1 downto 0);
      noc_out_ready : in    std_logic_vector(N - 1 downto 0);

      -- Receive flits and their last flags subject to backpressure.
      noc_in_flit  : in    std_logic_vector(N * NOC_FLIT_WIDTH - 1 downto 0);
      noc_in_last  : in    std_logic_vector(N - 1 downto 0);
      noc_in_valid : in    std_logic_vector(N - 1 downto 0);
      noc_in_ready : out   std_logic_vector(N - 1 downto 0);

      -- Bus side (generic)
      bus_addr     : in    std_logic_vector(31 downto 0);
      bus_we       : in    std_logic;
      bus_en       : in    std_logic;
      bus_data_in  : in    std_logic_vector(31 downto 0);
      bus_data_out : out   std_logic_vector(31 downto 0);
      bus_ack      : out   std_logic;
      bus_err      : out   std_logic;

      -- Interrupt indication from the MPI endpoint logic.
      irq : out   std_logic
    );
  end component peripheral_mpi_buffer;

  ------------------------------------------------------------------------------
  -- Constants
  ------------------------------------------------------------------------------

  -- Register decoder window: 16 bytes (8 x 16-bit registers at BASE_ADDR..BASE_ADDR+14)
  constant DEC_WD   : integer                       := 4;
  constant BASE_REG : std_logic_vector(10 downto 0) := BASE_ADDR(14 downto DEC_WD);

  -- Word offsets (per_addr(2 downto 0))
  constant REG_INFO   : integer := 0;
  constant REG_EP_SEL : integer := 1;
  constant REG_CTRL   : integer := 2;
  constant REG_STAT   : integer := 3;
  constant REG_TX_LO  : integer := 4;
  constant REG_TX_HI  : integer := 5;
  constant REG_RX_LO  : integer := 6;
  constant REG_RX_HI  : integer := 7;

  ------------------------------------------------------------------------------
  -- Variables
  ------------------------------------------------------------------------------

  -- Register decoder signals (BackBone Bus)
  signal reg_sel   : std_logic;
  signal reg_dec   : std_logic_vector(7 downto 0);
  signal reg_read  : std_logic;
  signal reg_write : std_logic;
  signal reg_lo_wr : std_logic_vector(7 downto 0);
  signal reg_hi_wr : std_logic_vector(7 downto 0);
  signal reg_wr    : std_logic_vector(7 downto 0);
  signal reg_rd    : std_logic_vector(7 downto 0);

  -- 16-bit BackBone staging/control registers
  signal ep_sel_reg : std_logic_vector(15 downto 0) := (others => '0');
  signal ctrl_reg   : std_logic_vector(15 downto 0) := (others => '0');
  signal tx_lo_reg  : std_logic_vector(15 downto 0) := (others => '0');
  signal tx_hi_reg  : std_logic_vector(15 downto 0) := (others => '0');
  signal rx_hi_reg  : std_logic_vector(15 downto 0) := (others => '0');

  -- Pending updates to the bus adapter registers.
  signal ctrl_next  : std_logic_vector(15 downto 0);
  signal tx_hi_next : std_logic_vector(15 downto 0);
  signal ep_mod_id  : std_logic_vector(6 downto 0);

  -- Bus side (generic 32-bit MPI buffer interface)
  signal bus_addr    : std_logic_vector(31 downto 0);
  signal bus_data_in : std_logic_vector(31 downto 0);
  signal bus_en      : std_logic;
  signal bus_we      : std_logic;

  -- Readback path from the MPI buffer.
  signal bus_data_out : std_logic_vector(31 downto 0);
  signal bus_ack      : std_logic;
  signal bus_err      : std_logic;

  -- Internal bus controls for halfword access to MPI registers.
  signal mpi_bus_lo : std_logic_vector(15 downto 0);

begin

  ------------------------------------------------------------------------------
  -- Module Body
  ------------------------------------------------------------------------------

  -- 1) Address decoder
  reg_sel <= '1' when (per_en = '1' and per_addr(13 downto 3) = BASE_REG) else '0';

  -- Decode the peripheral address into register selects.
  p_address_decode : process (reg_sel, per_addr)
  begin

    reg_dec <= (others => '0');

    if reg_sel = '1' then
      reg_dec(to_integer(unsigned(per_addr(2 downto 0)))) <= '1';
    end if;

  end process p_address_decode;

  reg_read  <= '1' when per_we = "00" else '0';
  reg_write <= '1' when per_we /= "00" else '0';
  reg_lo_wr <= reg_dec when per_we(0) = '1' else (others => '0');
  reg_hi_wr <= reg_dec when per_we(1) = '1' else (others => '0');
  reg_wr    <= reg_dec when reg_write = '1' else (others => '0');
  reg_rd    <= reg_dec when reg_read = '1' else (others => '0');

  -- Next byte-merged values for immediate 32-bit commit
  ctrl_next(7 downto 0)   <= per_din(7 downto 0) when per_we(0) = '1' else ctrl_reg(7 downto 0);
  ctrl_next(15 downto 8)  <= per_din(15 downto 8) when per_we(1) = '1' else ctrl_reg(15 downto 8);
  tx_hi_next(7 downto 0)  <= per_din(7 downto 0) when per_we(0) = '1' else tx_hi_reg(7 downto 0);
  tx_hi_next(15 downto 8) <= per_din(15 downto 8) when per_we(1) = '1' else tx_hi_reg(15 downto 8);
  ep_mod_id               <= std_logic_vector(unsigned(ep_sel_reg(6 downto 0)) + 1);

  -- 2) Registers (byte-lane writable via per_we(0)/per_we(1))
  p_registers : process (mclk, puc_rst)
  begin

    if puc_rst = '1' then
      ep_sel_reg <= (others => '0');
      ctrl_reg   <= (others => '0');
      tx_lo_reg  <= (others => '0');
      tx_hi_reg  <= (others => '0');
      rx_hi_reg  <= (others => '0');
    elsif rising_edge(mclk) then
      if reg_lo_wr(REG_EP_SEL) = '1' then ep_sel_reg(7 downto 0) <= per_din(7 downto 0);  end if;
      if reg_hi_wr(REG_EP_SEL) = '1' then ep_sel_reg(15 downto 8) <= per_din(15 downto 8); end if;
      if reg_lo_wr(REG_CTRL) = '1'   then ctrl_reg(7 downto 0) <= per_din(7 downto 0);  end if;
      if reg_hi_wr(REG_CTRL) = '1'   then ctrl_reg(15 downto 8) <= per_din(15 downto 8); end if;
      if reg_lo_wr(REG_TX_LO) = '1'  then tx_lo_reg(7 downto 0) <= per_din(7 downto 0);  end if;
      if reg_hi_wr(REG_TX_LO) = '1'  then tx_lo_reg(15 downto 8) <= per_din(15 downto 8); end if;
      if reg_lo_wr(REG_TX_HI) = '1'  then tx_hi_reg(7 downto 0) <= per_din(7 downto 0);  end if;
      if reg_hi_wr(REG_TX_HI) = '1'  then tx_hi_reg(15 downto 8) <= per_din(15 downto 8); end if;
      if reg_rd(REG_RX_LO) = '1' and bus_ack = '1' then
        rx_hi_reg <= bus_data_out(31 downto 16);
      end if;
    end if;

  end process p_registers;

  -- 3) 16-bit BackBone to 32-bit generic MPI buffer bridge
  p_mpi_transfer : process (reg_rd, reg_wr, ep_mod_id, ctrl_next, tx_hi_next, tx_lo_reg)
  begin

    bus_en      <= '0';
    bus_we      <= '0';
    bus_addr    <= (others => '0');
    bus_data_in <= (others => '0');

    if reg_rd(REG_INFO) = '1' then
      bus_en   <= '1';
      bus_we   <= '0';
      bus_addr <= (others => '0');
    elsif reg_wr(REG_CTRL) = '1' then
      bus_en      <= '1';
      bus_we      <= '1';
      bus_addr    <= X"000" & ep_mod_id & "0" & X"004";
      bus_data_in <= X"0000" & ctrl_next;
    elsif reg_rd(REG_STAT) = '1' then
      bus_en   <= '1';
      bus_we   <= '0';
      bus_addr <= X"000" & ep_mod_id & "0" & X"004";
    elsif reg_wr(REG_TX_HI) = '1' then
      bus_en      <= '1';
      bus_we      <= '1';
      bus_addr    <= X"000" & ep_mod_id & "0" & X"000";
      bus_data_in <= tx_hi_next & tx_lo_reg;
    elsif reg_rd(REG_RX_LO) = '1' then
      bus_en   <= '1';
      bus_we   <= '0';
      bus_addr <= X"000" & ep_mod_id & "0" & X"000";
    end if;

  end process p_mpi_transfer;

  -- 4) Data output generation (OR-bus compatible: 0x0000 when unselected/write)
  mpi_bus_lo <= bus_data_out(15 downto 0) when bus_ack = '1' else (others => '0');

  -- Select the addressed register during a read.
  p_read_mux : process (reg_rd, mpi_bus_lo, ep_sel_reg, ctrl_reg, tx_lo_reg, tx_hi_reg, rx_hi_reg)
  begin

    if reg_rd(REG_INFO) = '1' then
      per_dout <= mpi_bus_lo;
    elsif reg_rd(REG_EP_SEL) = '1' then
      per_dout <= ep_sel_reg;
    elsif reg_rd(REG_CTRL) = '1' then
      per_dout <= ctrl_reg;
    elsif reg_rd(REG_STAT) = '1' then
      per_dout <= mpi_bus_lo;
    elsif reg_rd(REG_TX_LO) = '1' then
      per_dout <= tx_lo_reg;
    elsif reg_rd(REG_TX_HI) = '1' then
      per_dout <= tx_hi_reg;
    elsif reg_rd(REG_RX_LO) = '1' then
      per_dout <= mpi_bus_lo;
    elsif reg_rd(REG_RX_HI) = '1' then
      per_dout <= rx_hi_reg;
    else
      per_dout <= (others => '0');
    end if;

  end process p_read_mux;

  -- Connect the decoded bus transfer to the shared endpoint buffer.
  u_mpi_buffer : peripheral_mpi_buffer
    generic map (
      NOC_FLIT_WIDTH => NOC_FLIT_WIDTH,
      SIZE           => SIZE,
      N              => N
    )
    port map (
      clk => mclk,
      rst => puc_rst,

      noc_out_flit  => noc_out_flit,
      noc_out_last  => noc_out_last,
      noc_out_valid => noc_out_valid,
      noc_out_ready => noc_out_ready,

      noc_in_flit  => noc_in_flit,
      noc_in_last  => noc_in_last,
      noc_in_valid => noc_in_valid,
      noc_in_ready => noc_in_ready,

      -- Bus side (generic)
      bus_addr     => bus_addr,
      bus_we       => bus_we,
      bus_en       => bus_en,
      bus_data_in  => bus_data_in,
      bus_data_out => bus_data_out,
      bus_ack      => bus_ack,
      bus_err      => bus_err,

      irq => irq
    );

end architecture rtl;
