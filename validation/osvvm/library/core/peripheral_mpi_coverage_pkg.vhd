library osvvm;
  use osvvm.CoveragePkg.all;

-- Record and check coverage of individual MPI units.
package peripheral_mpi_coverage_pkg is

  -- Record a hit in the selected coverage bin.

  procedure mark_bin (
    -- Coverage state accumulated across transactions.
    variable bins : inout CovBinType;
    -- Value used to select a coverage bin.
    sample : integer
  );
  -- Require an observation in every coverage bin.

  function all_bins_covered (
    -- Coverage bins to inspect.
    bins : CovBinType
  ) return boolean;

end package peripheral_mpi_coverage_pkg;

-- Implement the subprograms declared in the package interface.

package body peripheral_mpi_coverage_pkg is

  -- Record a hit in the selected coverage bin.

  procedure mark_bin (
    -- Coverage state accumulated across transactions.
    variable bins : inout CovBinType;
    -- Value used to select a coverage bin.
    sample : integer
  ) is
  begin

    for index in bins'range loop

      if sample >= bins(index).BinVal(1).min and sample <= bins(index).BinVal(1).max then
        bins(index).Count := bins(index).Count + 1;
        return;
      end if;

    end loop;

    -- Fail when no coverage bin accepts the sample.
    a_coverage_bin : assert false report "No MPI coverage bin for sample " & integer'image(sample) severity failure;

  end procedure mark_bin;

  -- Require an observation in every coverage bin.

  function all_bins_covered (
    -- Coverage bins to inspect.
    bins : CovBinType
  ) return boolean is
  begin

    for index in bins'range loop

      if bins(index).Count = 0 or bins(index).Count < bins(index).AtLeast then
        return false;
      end if;

    end loop;

    return true;

  end function all_bins_covered;

end package body peripheral_mpi_coverage_pkg;
