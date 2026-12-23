use std.env.all;

-- Check vector execution across the MPI core configurations.

entity peripheral_mpi_core_tb is
end entity peripheral_mpi_core_tb;

-- Coordinate suite execution and completion checks.

architecture rtl of peripheral_mpi_core_tb is

  -- Expected and completed vector counts with end-of-suite indication.
  signal planned : natural;
  signal checked : natural;
  signal done    : boolean;

begin

  -- Execute the suite and expose completion to the monitor.
  u_runner : entity work.peripheral_mpi_vector_runner
    generic map (UNIT_COUNT => 4)
    port map (
      planned => planned,
      checked => checked,
      done    => done
    );

  -- Wait for completion and require all planned comparisons to finish.
  p_monitor : process
  begin

    wait until done;
    -- Require one check per planned vector.
    a_all_checked : assert checked = planned report "Incomplete MPI vector suite" severity failure;
    report "MPI suite PASS" severity note;
    finish;
    wait;

  end process p_monitor;

end architecture rtl;
