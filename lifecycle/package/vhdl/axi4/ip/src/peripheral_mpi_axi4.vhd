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
--              AMBA4 AXI4-Lite Bus Interface                                 --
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

-- Implement the AXI4 interface to the MPI register window.

entity peripheral_mpi_axi4 is
  generic (
    -- Bus field widths in bits.
    AXI_ADDR_WIDTH : integer := 32;
    AXI_DATA_WIDTH : integer := 32;
    AXI_STRB_WIDTH : integer := 4;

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

    -- Write Address Channel
    axi4_awaddr_i  : in    std_logic_vector(AXI_ADDR_WIDTH - 1 downto 0);
    axi4_awprot_i  : in    std_logic_vector(2 downto 0);
    axi4_awvalid_i : in    std_logic;
    axi4_awready_o : out   std_logic;

    -- Write Data Channel
    axi4_wdata_i  : in    std_logic_vector(AXI_DATA_WIDTH - 1 downto 0);
    axi4_wstrb_i  : in    std_logic_vector(AXI_STRB_WIDTH - 1 downto 0);
    axi4_wvalid_i : in    std_logic;
    axi4_wready_o : out   std_logic;

    -- Write Response Channel
    axi4_bresp_o  : out   std_logic_vector(1 downto 0);
    axi4_bvalid_o : out   std_logic;
    axi4_bready_i : in    std_logic;

    -- Read Address Channel
    axi4_araddr_i  : in    std_logic_vector(AXI_ADDR_WIDTH - 1 downto 0);
    axi4_arprot_i  : in    std_logic_vector(2 downto 0);
    axi4_arvalid_i : in    std_logic;
    axi4_arready_o : out   std_logic;

    -- Read Data Channel
    axi4_rdata_o  : out   std_logic_vector(AXI_DATA_WIDTH - 1 downto 0);
    axi4_rresp_o  : out   std_logic_vector(1 downto 0);
    axi4_rvalid_o : out   std_logic;
    axi4_rready_i : in    std_logic;

    -- Interrupt indication from the MPI endpoint logic.
    irq : out   std_logic
  );
end entity peripheral_mpi_axi4;

-- Adapt the AXI4 signals to the MPI register interface.

architecture rtl of peripheral_mpi_axi4 is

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

  -- Bus adapter state encodings.
  constant STATE_AXI_IDLE  : std_logic_vector(2 downto 0) := "000";
  constant STATE_AXI_WRITE : std_logic_vector(2 downto 0) := "001";
  constant STATE_AXI_WRESP : std_logic_vector(2 downto 0) := "010";
  constant STATE_AXI_READ  : std_logic_vector(2 downto 0) := "011";
  constant STATE_AXI_RDATA : std_logic_vector(2 downto 0) := "100";

  -- Response values for completed transfers.
  constant AXI_RESP_OKAY   : std_logic_vector(1 downto 0) := "00";
  constant AXI_RESP_SLVERR : std_logic_vector(1 downto 0) := "10";

  ------------------------------------------------------------------------------
  -- Variables
  ------------------------------------------------------------------------------

  -- Current transaction phase and latched request information.
  signal state : std_logic_vector(2 downto 0);

  -- AXI write-address channel and capture handshake.
  signal aw_captured : std_logic;
  signal aw_addr_r   : std_logic_vector(31 downto 0);
  signal w_captured  : std_logic;
  signal w_data_r    : std_logic_vector(31 downto 0);
  signal ar_captured : std_logic;
  signal ar_addr_r   : std_logic_vector(31 downto 0);

  -- AXI write-address channel and capture handshake.
  signal axi4_awready_s : std_logic;
  signal axi4_wready_s  : std_logic;
  signal axi4_arready_s : std_logic;

  -- Bus side (generic)
  signal bus_addr     : std_logic_vector(31 downto 0);
  signal bus_we       : std_logic;
  signal bus_en       : std_logic;
  signal bus_data_in  : std_logic_vector(31 downto 0);
  signal bus_data_out : std_logic_vector(31 downto 0);
  signal bus_ack      : std_logic;
  signal bus_err      : std_logic;

begin

  ------------------------------------------------------------------------------
  -- Module Body
  ------------------------------------------------------------------------------

  axi4_awready_s <= '1' when state = STATE_AXI_IDLE and aw_captured = '0' else '0';
  axi4_wready_s  <= '1' when state = STATE_AXI_IDLE and w_captured = '0' else '0';
  axi4_arready_s <= '1' when state = STATE_AXI_IDLE and ar_captured = '0' else '0';

  axi4_awready_o <= axi4_awready_s;
  axi4_wready_o  <= axi4_wready_s;
  axi4_arready_o <= axi4_arready_s;

  bus_addr    <= aw_addr_r when state = STATE_AXI_WRITE else ar_addr_r;
  bus_we      <= '1' when state = STATE_AXI_WRITE else '0';
  bus_en      <= '1' when state = STATE_AXI_WRITE or state = STATE_AXI_READ else '0';
  bus_data_in <= w_data_r;

  -- Sequence AXI transfers and hold each response until accepted.
  p_axi_fsm : process (clk)
  begin

    if rising_edge(clk) then
      if rst = '1' then
        state         <= STATE_AXI_IDLE;
        aw_captured   <= '0';
        aw_addr_r     <= (others => '0');
        w_captured    <= '0';
        w_data_r      <= (others => '0');
        ar_captured   <= '0';
        ar_addr_r     <= (others => '0');
        axi4_bresp_o  <= AXI_RESP_OKAY;
        axi4_bvalid_o <= '0';
        axi4_rdata_o  <= (others => '0');
        axi4_rresp_o  <= AXI_RESP_OKAY;
        axi4_rvalid_o <= '0';
      else

        case state is

          when STATE_AXI_IDLE =>

            if axi4_awvalid_i = '1' and axi4_awready_s = '1' then
              aw_captured <= '1';
              aw_addr_r   <= axi4_awaddr_i(31 downto 0);
            end if;
            if axi4_wvalid_i = '1' and axi4_wready_s = '1' then
              w_captured <= '1';
              w_data_r   <= axi4_wdata_i(31 downto 0);
            end if;
            if axi4_arvalid_i = '1' and axi4_arready_s = '1' then
              ar_captured <= '1';
              ar_addr_r   <= axi4_araddr_i(31 downto 0);
            end if;

            if (aw_captured = '1' or (axi4_awvalid_i = '1' and axi4_awready_s = '1')) and
               (w_captured = '1' or (axi4_wvalid_i = '1' and axi4_wready_s = '1')) then
              aw_captured <= '0';
              w_captured  <= '0';
              state       <= STATE_AXI_WRITE;
            elsif ar_captured = '1' or (axi4_arvalid_i = '1' and axi4_arready_s = '1') then
              ar_captured <= '0';
              state       <= STATE_AXI_READ;
            end if;

          when STATE_AXI_WRITE =>

            if bus_ack = '1' or bus_err = '1' then
              if bus_err = '1' then
                axi4_bresp_o <= AXI_RESP_SLVERR;
              else
                axi4_bresp_o <= AXI_RESP_OKAY;
              end if;
              axi4_bvalid_o <= '1';
              state         <= STATE_AXI_WRESP;
            end if;

          when STATE_AXI_WRESP =>

            if axi4_bready_i = '1' then
              axi4_bvalid_o <= '0';
              state         <= STATE_AXI_IDLE;
            end if;

          when STATE_AXI_READ =>

            if bus_ack = '1' or bus_err = '1' then
              axi4_rdata_o <= std_logic_vector(resize(unsigned(bus_data_out), AXI_DATA_WIDTH));
              if bus_err = '1' then
                axi4_rresp_o <= AXI_RESP_SLVERR;
              else
                axi4_rresp_o <= AXI_RESP_OKAY;
              end if;
              axi4_rvalid_o <= '1';
              state         <= STATE_AXI_RDATA;
            end if;

          when STATE_AXI_RDATA =>

            if axi4_rready_i = '1' then
              axi4_rvalid_o <= '0';
              state         <= STATE_AXI_IDLE;
            end if;

          when others =>

            state <= STATE_AXI_IDLE;

        end case;

      end if;
    end if;

  end process p_axi_fsm;

  -- Connect the decoded bus transfer to the shared endpoint buffer.
  u_mpi_buffer : peripheral_mpi_buffer
    generic map (
      NOC_FLIT_WIDTH => NOC_FLIT_WIDTH,
      SIZE           => SIZE,
      N              => N
    )
    port map (
      clk => clk,
      rst => rst,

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
