library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use work.vhdl_pkg.all;

-- Route a packed stimulus to the selected FIFO or endpoint and return its response.

entity peripheral_mpi_vector_design is
  port (
    -- Clock and reset for synchronous transfers.
    clk      : in    std_logic;
    rst      : in    std_logic;
    unit_id  : in    std_logic_vector(2 downto 0);
    stimulus : in    std_logic_vector(127 downto 0);
    response : out   std_logic_vector(127 downto 0)
  );
end entity peripheral_mpi_vector_design;

-- Select one of four response words using the low unit identifier bits.

architecture rtl of peripheral_mpi_vector_design is

  -- Receive flits and their last flags subject to backpressure.
  signal noc_in_flit   : std_logic_vector(31 downto 0);
  signal bus_addr      : std_logic_vector(31 downto 0);
  signal bus_data_in   : std_logic_vector(31 downto 0);
  signal noc_in_valid  : std_logic;
  signal noc_in_last   : std_logic;
  signal noc_out_ready : std_logic;
  signal bus_en        : std_logic;
  signal bus_we        : std_logic;

  -- Packed response for each selectable unit.
  signal answers : std_logic_matrix_t(0 to 3)(127 downto 0);

begin

  noc_in_flit   <= stimulus(31 downto 0);
  bus_addr      <= stimulus(63 downto 32);
  bus_data_in   <= stimulus(95 downto 64);
  noc_in_valid  <= stimulus(96);
  noc_in_last   <= stimulus(97);
  noc_out_ready <= stimulus(98);
  bus_en        <= stimulus(99);
  bus_we        <= stimulus(100);

  response <= answers(to_integer(unsigned(unit_id(1 downto 0))));

  -- Unit 0: peripheral_noc_buffer (DEPTH=2, FULLPACKET=0)

  blk_stream_fifo : block is

    -- Outgoing payload and packet boundary handshake.
    signal out_flit     : std_logic_vector(31 downto 0);
    signal out_last     : std_logic;
    signal out_valid    : std_logic;
    signal in_ready     : std_logic;
    signal pkt_size     : std_logic_vector(1 downto 0);
    signal pkt_size_ext : std_logic_vector(7 downto 0);
    signal flags        : std_logic_vector(7 downto 0);
    signal u_in_valid   : std_logic;
    signal u_out_ready  : std_logic;

  begin

    u_in_valid   <= noc_in_valid when unit_id = "000" else '0';
    u_out_ready  <= noc_out_ready when unit_id = "000" else '0';
    pkt_size_ext <= "000000" & pkt_size;
    flags        <= "00000" & in_ready & out_last & out_valid;
    answers(0)   <= (47 downto 0 => '0') & pkt_size_ext & flags & (31 downto 0 => '0') & out_flit;

    -- Connect the selected vector signals to the design under test.
    u_dut : entity work.peripheral_noc_buffer
      generic map (
        FLIT_WIDTH => 32,
        DEPTH      => 2,
        FULLPACKET => 0,
        AW         => 1
      )
      port map (
        clk         => clk,
        rst         => rst,
        in_flit     => noc_in_flit,
        in_last     => noc_in_last,
        in_valid    => u_in_valid,
        in_ready    => in_ready,
        out_flit    => out_flit,
        out_last    => out_last,
        out_valid   => out_valid,
        out_ready   => u_out_ready,
        packet_size => pkt_size
      );

  end block blk_stream_fifo;

  -- Unit 1: peripheral_noc_buffer (DEPTH=4, FULLPACKET=1)

  blk_packet_fifo : block is

    -- Outgoing payload and packet boundary handshake.
    signal out_flit     : std_logic_vector(31 downto 0);
    signal out_last     : std_logic;
    signal out_valid    : std_logic;
    signal in_ready     : std_logic;
    signal pkt_size     : std_logic_vector(2 downto 0);
    signal pkt_size_ext : std_logic_vector(7 downto 0);
    signal flags        : std_logic_vector(7 downto 0);
    signal u_in_valid   : std_logic;
    signal u_out_ready  : std_logic;

  begin

    u_in_valid   <= noc_in_valid when unit_id = "001" else '0';
    u_out_ready  <= noc_out_ready when unit_id = "001" else '0';
    pkt_size_ext <= "00000" & pkt_size;
    flags        <= "00000" & in_ready & out_last & out_valid;
    answers(1)   <= (47 downto 0 => '0') & pkt_size_ext & flags & (31 downto 0 => '0') & out_flit;

    -- Connect the selected vector signals to the design under test.
    u_dut : entity work.peripheral_noc_buffer
      generic map (
        FLIT_WIDTH => 32,
        DEPTH      => 4,
        FULLPACKET => 1,
        AW         => 2
      )
      port map (
        clk         => clk,
        rst         => rst,
        in_flit     => noc_in_flit,
        in_last     => noc_in_last,
        in_valid    => u_in_valid,
        in_ready    => in_ready,
        out_flit    => out_flit,
        out_last    => out_last,
        out_valid   => out_valid,
        out_ready   => u_out_ready,
        packet_size => pkt_size
      );

  end block blk_packet_fifo;

  -- Unit 2: peripheral_mpi_buffer_endpoint (NOC_FLIT_WIDTH=32, SIZE=16)

  blk_endpoint : block is

    -- Outgoing payload and packet boundary handshake.
    signal out_flit     : std_logic_vector(31 downto 0);
    signal bus_data_out : std_logic_vector(31 downto 0);
    signal out_last     : std_logic;
    signal out_valid    : std_logic;
    signal in_ready     : std_logic;
    signal bus_ack      : std_logic;
    signal bus_err      : std_logic;
    signal irq          : std_logic;
    signal flags        : std_logic_vector(7 downto 0);
    signal u_in_valid   : std_logic;
    signal u_out_ready  : std_logic;
    signal u_bus_en     : std_logic;

  begin

    u_in_valid  <= noc_in_valid when unit_id = "010" else '0';
    u_out_ready <= noc_out_ready when unit_id = "010" else '0';
    u_bus_en    <= bus_en when unit_id = "010" else '0';
    flags       <= "00" & irq & bus_err & bus_ack & in_ready & out_last & out_valid;
    answers(2)  <= (55 downto 0 => '0') & flags & bus_data_out & out_flit;

    -- Connect the selected vector signals to the design under test.
    u_dut : entity work.peripheral_mpi_buffer_endpoint
      generic map (
        NOC_FLIT_WIDTH => 32,
        SIZE           => 16
      )
      port map (
        clk           => clk,
        rst           => rst,
        noc_out_flit  => out_flit,
        noc_out_last  => out_last,
        noc_out_valid => out_valid,
        noc_out_ready => u_out_ready,
        noc_in_flit   => noc_in_flit,
        noc_in_last   => noc_in_last,
        noc_in_valid  => u_in_valid,
        noc_in_ready  => in_ready,
        bus_addr      => bus_addr,
        bus_we        => bus_we,
        bus_en        => u_bus_en,
        bus_data_in   => bus_data_in,
        bus_data_out  => bus_data_out,
        bus_ack       => bus_ack,
        bus_err       => bus_err,
        irq           => irq
      );

  end block blk_endpoint;

  -- Unit 3: peripheral_mpi_buffer (NOC_FLIT_WIDTH=32, SIZE=16, N=1)

  blk_mpi_buffer : block is

    -- Outgoing payload and packet boundary handshake.
    signal out_flit     : std_logic_vector(31 downto 0);
    signal bus_data_out : std_logic_vector(31 downto 0);
    signal out_last     : std_logic_vector(0 downto 0);
    signal out_valid    : std_logic_vector(0 downto 0);
    signal in_ready     : std_logic_vector(0 downto 0);
    signal u_in_valid   : std_logic_vector(0 downto 0);
    signal u_in_last    : std_logic_vector(0 downto 0);
    signal u_out_ready  : std_logic_vector(0 downto 0);
    signal bus_ack      : std_logic;
    signal bus_err      : std_logic;
    signal irq          : std_logic;
    signal flags        : std_logic_vector(7 downto 0);
    signal u_bus_en     : std_logic;

  begin

    u_in_valid(0)  <= noc_in_valid when unit_id = "011" else '0';
    u_in_last(0)   <= noc_in_last;
    u_out_ready(0) <= noc_out_ready when unit_id = "011" else '0';
    u_bus_en       <= bus_en when unit_id = "011" else '0';
    flags          <= "00" & irq & bus_err & bus_ack & in_ready(0) & out_last(0) & out_valid(0);
    answers(3)     <= (55 downto 0 => '0') & flags & bus_data_out & out_flit;

    -- Connect the selected vector signals to the design under test.
    u_dut : entity work.peripheral_mpi_buffer
      generic map (
        NOC_FLIT_WIDTH => 32,
        SIZE           => 16,
        N              => 1
      )
      port map (
        clk           => clk,
        rst           => rst,
        noc_out_flit  => out_flit,
        noc_out_last  => out_last,
        noc_out_valid => out_valid,
        noc_out_ready => u_out_ready,
        noc_in_flit   => noc_in_flit,
        noc_in_last   => u_in_last,
        noc_in_valid  => u_in_valid,
        noc_in_ready  => in_ready,
        bus_addr      => bus_addr,
        bus_we        => bus_we,
        bus_en        => u_bus_en,
        bus_data_in   => bus_data_in,
        bus_data_out  => bus_data_out,
        bus_ack       => bus_ack,
        bus_err       => bus_err,
        irq           => irq
      );

  end block blk_mpi_buffer;

end architecture rtl;
