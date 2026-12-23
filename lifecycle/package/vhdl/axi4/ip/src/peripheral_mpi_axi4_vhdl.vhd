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
--              AMBA4 AXI4 Bus Interface                                      --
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

-- Expose the packaged AXI4 interface of the MPI peripheral.

entity peripheral_mpi_axi4_vhdl is
  port (
    -- AXI slave clock and active-low reset.
    s_axi_aclk    : in    std_logic;
    s_axi_aresetn : in    std_logic;

    -- NoC Interface
    noc_out_flit  : out   std_logic_vector(31 downto 0);
    noc_out_last  : out   std_logic;
    noc_out_valid : out   std_logic;
    noc_out_ready : in    std_logic;
    noc_in_flit   : in    std_logic_vector(31 downto 0);
    noc_in_last   : in    std_logic;
    noc_in_valid  : in    std_logic;
    noc_in_ready  : out   std_logic;

    -- Interrupt
    -- Interrupt indication from the MPI endpoint logic.
    irq : out   std_logic;

    -- AXI4 Write Address Channel (AW)
    s_axi_awid     : in    std_logic_vector(3 downto 0);
    s_axi_awaddr   : in    std_logic_vector(13 downto 0);
    s_axi_awlen    : in    std_logic_vector(7 downto 0);
    s_axi_awsize   : in    std_logic_vector(2 downto 0);
    s_axi_awburst  : in    std_logic_vector(1 downto 0);
    s_axi_awlock   : in    std_logic;
    s_axi_awcache  : in    std_logic_vector(3 downto 0);
    s_axi_awprot   : in    std_logic_vector(2 downto 0);
    s_axi_awqos    : in    std_logic_vector(3 downto 0);
    s_axi_awregion : in    std_logic_vector(3 downto 0);
    s_axi_awvalid  : in    std_logic;
    s_axi_awready  : out   std_logic;

    -- AXI4 Write Data Channel (W)
    s_axi_wdata  : in    std_logic_vector(31 downto 0);
    s_axi_wstrb  : in    std_logic_vector(3 downto 0);
    s_axi_wlast  : in    std_logic;
    s_axi_wvalid : in    std_logic;
    s_axi_wready : out   std_logic;

    -- AXI4 Write Response Channel (B)
    s_axi_bid    : out   std_logic_vector(3 downto 0);
    s_axi_bresp  : out   std_logic_vector(1 downto 0);
    s_axi_bvalid : out   std_logic;
    s_axi_bready : in    std_logic;

    -- AXI4 Read Address Channel (AR)
    s_axi_arid     : in    std_logic_vector(3 downto 0);
    s_axi_araddr   : in    std_logic_vector(13 downto 0);
    s_axi_arlen    : in    std_logic_vector(7 downto 0);
    s_axi_arsize   : in    std_logic_vector(2 downto 0);
    s_axi_arburst  : in    std_logic_vector(1 downto 0);
    s_axi_arlock   : in    std_logic;
    s_axi_arcache  : in    std_logic_vector(3 downto 0);
    s_axi_arprot   : in    std_logic_vector(2 downto 0);
    s_axi_arqos    : in    std_logic_vector(3 downto 0);
    s_axi_arregion : in    std_logic_vector(3 downto 0);
    s_axi_arvalid  : in    std_logic;
    s_axi_arready  : out   std_logic;

    -- AXI4 Read Data Channel (R)
    s_axi_rid    : out   std_logic_vector(3 downto 0);
    s_axi_rdata  : out   std_logic_vector(31 downto 0);
    s_axi_rresp  : out   std_logic_vector(1 downto 0);
    s_axi_rlast  : out   std_logic;
    s_axi_rvalid : out   std_logic;
    s_axi_rready : in    std_logic
  );
end entity peripheral_mpi_axi4_vhdl;

-- Adapt the AXI4 signals to the MPI register interface.

architecture rtl of peripheral_mpi_axi4_vhdl is

  -- Convert AXI4 bursts to individual MPI register accesses.
  constant OKAY   : std_logic_vector(1 downto 0) := "00";
  constant SLVERR : std_logic_vector(1 downto 0) := "10";

  -- Phases of independent read and write transactions.

  type wr_state_t is (STATE_WR_IDLE, STATE_WR_DATA_BEAT, STATE_WR_SEND, STATE_WR_WAIT, STATE_WR_RESP, STATE_WR_SKIP);

  -- Read phases from acceptance to the final response.

  type rd_state_t is (STATE_RD_IDLE, STATE_RD_SEND, STATE_RD_WAIT, STATE_RD_ERROR);

  -- Address bits retained by the peripheral adapter.

  subtype address_t is std_logic_vector(13 downto 0);

  -- Internal reset for the bus adapter.
  signal rst : std_logic;

  -- Write-channel progress and pending transaction information.
  signal wr_state   : wr_state_t;
  signal wr_id      : std_logic_vector(3 downto 0);
  signal wr_addr    : address_t;
  signal wr_prot    : std_logic_vector(2 downto 0);
  signal wr_left    : unsigned(7 downto 0);
  signal wr_mask    : address_t;
  signal wr_data    : std_logic_vector(31 downto 0);
  signal wr_invalid : boolean;
  signal wr_error   : std_logic;
  signal aw_pending : std_logic;
  signal w_pending  : std_logic;
  signal aw_addr    : std_logic_vector(31 downto 0);
  signal aw_ready   : std_logic;
  signal w_ready    : std_logic;
  signal b_valid    : std_logic;
  signal b_resp     : std_logic_vector(1 downto 0);
  signal b_ready    : std_logic;

  -- Read-channel progress and pending transaction information.
  signal rd_state : rd_state_t;
  signal rd_id    : std_logic_vector(3 downto 0);
  signal rd_addr  : address_t;
  signal rd_prot  : std_logic_vector(2 downto 0);
  signal rd_left  : unsigned(7 downto 0);
  signal rd_mask  : address_t;
  signal ar_addr  : std_logic_vector(31 downto 0);
  signal ar_valid : std_logic;
  signal ar_ready : std_logic;
  signal r_data   : std_logic_vector(31 downto 0);
  signal r_resp   : std_logic_vector(1 downto 0);
  signal r_valid  : std_logic;
  signal r_ready  : std_logic;

  -- For a word-aligned WRAP burst only the low address bits advance.

  function burst_mask (
    -- Burst mode and addressing information.
    burst : std_logic_vector(1 downto 0);
    len   : std_logic_vector(7 downto 0)
  ) return address_t is
  begin

    case burst is

      when "00" => return (others => '0');

      when "10" => return "0000" & len & "00";

      when others => return (13 downto 2 => '1', others => '0');

    end case;

  end function burst_mask;

  -- Calculate the address of the next burst beat.

  function next_addr (
    -- Bus address and applicable transfer attributes.
    addr : address_t;
    mask : address_t
  ) return address_t is
  begin

    return (addr and not mask) or (std_logic_vector(unsigned(addr) + 4) and mask);

  end function next_addr;

begin

  rst     <= not s_axi_aresetn;
  aw_addr <= std_logic_vector(resize(unsigned(wr_addr), 32));
  ar_addr <= std_logic_vector(resize(unsigned(rd_addr), 32));

  s_axi_awready <= '1' when wr_state = STATE_WR_IDLE else '0';
  s_axi_wready  <= '1' when wr_state = STATE_WR_DATA_BEAT else '0';
  s_axi_bid     <= wr_id;
  s_axi_bvalid  <= '1' when wr_state = STATE_WR_RESP else '0';
  s_axi_bresp   <= SLVERR when wr_error = '1' else OKAY;
  b_ready       <= '1' when wr_state = STATE_WR_WAIT else '0';

  -- Advance write transactions and accumulate response status.
  p_write : process (s_axi_aclk)
  begin

    if rising_edge(s_axi_aclk) then
      if rst = '1' then
        wr_state   <= STATE_WR_IDLE;
        aw_pending <= '0';
        w_pending  <= '0';
      else

        case wr_state is

          when STATE_WR_IDLE =>

            if s_axi_awvalid = '1' then
              wr_id      <= s_axi_awid;
              wr_addr    <= s_axi_awaddr;
              wr_prot    <= s_axi_awprot;
              wr_left    <= unsigned(s_axi_awlen);
              wr_mask    <= burst_mask(s_axi_awburst, s_axi_awlen);
              wr_invalid <= s_axi_awsize /= "010" or s_axi_awaddr(1 downto 0) /= "00" or s_axi_awburst = "11";
              wr_error   <= '0';
              wr_state   <= STATE_WR_DATA_BEAT;
            end if;

          when STATE_WR_DATA_BEAT =>

            if s_axi_wvalid = '1' then
              -- Do not write a partial flit or advance the FIFO for an empty strobe.
              if wr_invalid or s_axi_wstrb /= "1111" or ((s_axi_wlast = '1') /= (wr_left = 0)) then
                if wr_invalid or s_axi_wstrb /= "0000" or ((s_axi_wlast = '1') /= (wr_left = 0)) then
                  wr_error <= '1';
                end if;
                wr_state <= STATE_WR_SKIP;
              else
                wr_data    <= s_axi_wdata;
                aw_pending <= '1';
                w_pending  <= '1';
                wr_state   <= STATE_WR_SEND;
              end if;
            end if;

          when STATE_WR_SEND =>

            if aw_ready = '1' then
              aw_pending <= '0';
            end if;
            if w_ready = '1' then
              w_pending <= '0';
            end if;
            if (aw_pending = '0' or aw_ready = '1') and (w_pending = '0' or w_ready = '1') then
              wr_state <= STATE_WR_WAIT;
            end if;

          when STATE_WR_WAIT | STATE_WR_SKIP =>

            if b_valid = '1' or wr_state = STATE_WR_SKIP then
              if b_valid = '1' and b_resp /= OKAY then
                wr_error <= '1';
              end if;
              if wr_left = 0 then
                wr_state <= STATE_WR_RESP;
              else
                wr_left  <= wr_left - 1;
                wr_addr  <= next_addr(wr_addr, wr_mask);
                wr_state <= STATE_WR_DATA_BEAT;
              end if;
            end if;

          when STATE_WR_RESP =>

            if s_axi_bready = '1' then
              wr_state <= STATE_WR_IDLE;
            end if;

        end case;

      end if;
    end if;

  end process p_write;

  s_axi_arready <= '1' when rd_state = STATE_RD_IDLE else '0';
  s_axi_rid     <= rd_id;
  s_axi_rlast   <= '1' when rd_left = 0 else '0';
  s_axi_rvalid  <= '1' when rd_state = STATE_RD_ERROR else r_valid when rd_state = STATE_RD_WAIT else '0';
  s_axi_rresp   <= SLVERR when rd_state = STATE_RD_ERROR else r_resp;
  s_axi_rdata   <= (others => '0') when rd_state = STATE_RD_ERROR else r_data;
  ar_valid      <= '1' when rd_state = STATE_RD_SEND else '0';
  r_ready       <= s_axi_rready when rd_state = STATE_RD_WAIT else '0';

  -- Capture read data and update the output handshake.
  p_read : process (s_axi_aclk)
  begin

    if rising_edge(s_axi_aclk) then
      if rst = '1' then
        rd_state <= STATE_RD_IDLE;
      else

        case rd_state is

          when STATE_RD_IDLE =>

            if s_axi_arvalid = '1' then
              rd_id   <= s_axi_arid;
              rd_addr <= s_axi_araddr;
              rd_prot <= s_axi_arprot;
              rd_left <= unsigned(s_axi_arlen);
              rd_mask <= burst_mask(s_axi_arburst, s_axi_arlen);
              if s_axi_arsize /= "010" or s_axi_araddr(1 downto 0) /= "00" or s_axi_arburst = "11" then
                rd_state <= STATE_RD_ERROR;
              else
                rd_state <= STATE_RD_SEND;
              end if;
            end if;

          when STATE_RD_SEND =>

            if ar_ready = '1' then
              rd_state <= STATE_RD_WAIT;
            end if;

          when STATE_RD_WAIT | STATE_RD_ERROR =>

            if (rd_state = STATE_RD_ERROR or r_valid = '1') and s_axi_rready = '1' then
              if rd_left = 0 then
                rd_state <= STATE_RD_IDLE;
              else
                rd_left <= rd_left - 1;
                rd_addr <= next_addr(rd_addr, rd_mask);
                if rd_state = STATE_RD_WAIT then
                  rd_state <= STATE_RD_SEND;
                end if;
              end if;
            end if;

        end case;

      end if;
    end if;

  end process p_read;

  -- Connect the transaction adapter to the AXI register interface.
  u_mpi_axi4 : entity work.peripheral_mpi_axi4
    port map (
      clk              => s_axi_aclk,
      rst              => rst,
      noc_out_flit     => noc_out_flit,
      noc_out_last(0)  => noc_out_last,
      noc_out_valid(0) => noc_out_valid,
      noc_out_ready(0) => noc_out_ready,
      noc_in_flit      => noc_in_flit,
      noc_in_last(0)   => noc_in_last,
      noc_in_valid(0)  => noc_in_valid,
      noc_in_ready(0)  => noc_in_ready,
      irq              => irq,
      axi4_awaddr_i    => aw_addr,
      axi4_awprot_i    => wr_prot,
      axi4_awvalid_i   => aw_pending,
      axi4_awready_o   => aw_ready,
      axi4_wdata_i     => wr_data,
      axi4_wstrb_i     => "1111",
      axi4_wvalid_i    => w_pending,
      axi4_wready_o    => w_ready,
      axi4_bvalid_o    => b_valid,
      axi4_bresp_o     => b_resp,
      axi4_bready_i    => b_ready,
      axi4_araddr_i    => ar_addr,
      axi4_arprot_i    => rd_prot,
      axi4_arvalid_i   => ar_valid,
      axi4_arready_o   => ar_ready,
      axi4_rdata_o     => r_data,
      axi4_rresp_o     => r_resp,
      axi4_rvalid_o    => r_valid,
      axi4_rready_i    => r_ready
    );

end architecture rtl;
