/* zig-msmpi import-library smoke (slice13 MPI-D8, MPI-D13): linked by
 * tests/msmpi-imports.zig as a DLL with -lmsmpi, as an R package's DLL
 * (Rmpi, pbdMPI, npRmpi, Rhpc) is linked against an msmpi import
 * library, so the DLL imports the MPI names it calls from msmpi.dll. The
 * DLL is never loaded: the MS-MPI runtime is the system's, and a test
 * host may not have it. */
#include <stddef.h>
#include <mpi.h>

__declspec(dllexport) int msmpi_check(void) {
  int rank = -1, size = -1, v = 1, sum = 0;
  if (MPI_Init(NULL, NULL) != MPI_SUCCESS) return -1;
  MPI_Comm_rank(MPI_COMM_WORLD, &rank);
  MPI_Comm_size(MPI_COMM_WORLD, &size);
  MPI_Allreduce(&v, &sum, 1, MPI_INT, MPI_SUM, MPI_COMM_WORLD);
  MPI_Finalize();
  return sum == size ? rank : -1;
}
