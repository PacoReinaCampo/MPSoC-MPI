use std.env.all;

entity peripheral_mpi_core_testbench is
end peripheral_mpi_core_testbench;

architecture rtl of peripheral_mpi_core_testbench is
  signal planned, checked : natural;
  signal done : boolean;
begin
  runner : entity work.peripheral_mpi_vector_runner
    generic map (unit_count => 4)
    port map (planned, checked, done);

  monitor : process
  begin
    wait until done;
    assert checked = planned report "Incomplete MPI vector suite" severity failure;
    report "MPI suite PASS" severity note;
    finish;
    wait;
  end process;
end rtl;
