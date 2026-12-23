library ieee;
  use ieee.std_logic_1164.all;

-- Bind the suite to a vector design with 128-bit stimulus and response words.

entity peripheral_mpi_suite_design is
  port (
    -- Clock and reset for synchronous transfers.
    clk      : in    std_logic;
    rst      : in    std_logic;
    unit_id  : in    std_logic_vector(2 downto 0);
    stimulus : in    std_logic_vector(127 downto 0);
    response : out   std_logic_vector(127 downto 0)
  );
end entity peripheral_mpi_suite_design;

-- Pass the suite signals through to the vector target.

architecture rtl of peripheral_mpi_suite_design is

  component peripheral_mpi_vector_design is
    port (
      -- Clock and reset for synchronous transfers.
      clk      : in    std_logic;
      rst      : in    std_logic;
      unit_id  : in    std_logic_vector(2 downto 0);
      stimulus : in    std_logic_vector(127 downto 0);
      response : out   std_logic_vector(127 downto 0)
    );
  end component peripheral_mpi_vector_design;

begin

  -- Connect the selected vector signals to the design under test.
  u_dut : peripheral_mpi_vector_design
    port map (
      clk      => clk,
      rst      => rst,
      unit_id  => unit_id,
      stimulus => stimulus,
      response => response
    );

end architecture rtl;
