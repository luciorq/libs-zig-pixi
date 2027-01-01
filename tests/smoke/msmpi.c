/* zig-msmpi smoke (slice13 MPI-D7, MPI-D8). mpi.h compiles with zig's
 * MinGW headers and gives MS-MPI's handle values; the program imports
 * nothing from msmpi.dll (the DLL is the system's MS-MPI runtime, which a
 * test runner may not have, and an import would stop the program before
 * main), so it loads msmpi.dll at run time: when it is installed, it
 * calls MPI_Get_version, then MPI_Init as a singleton, MPI_Comm_rank,
 * MPI_Comm_size, MPI_Allreduce and MPI_Finalize through GetProcAddress
 * with mpi.h's prototypes. The import library libmsmpi.a is checked by
 * build.sh and, in the installed package, by tests/msmpi-imports.zig (a
 * DLL linked against it imports these names from msmpi.dll; MPI-D13).
 * Prints OK. */
#include <mpi.h>
#include <windows.h>
#include <stdio.h>

_Static_assert(sizeof(MPI_Comm) == 4, "MS-MPI handles are int");
_Static_assert(sizeof(MPI_Aint) == sizeof(void *), "MPI_Aint is pointer-sized");

static int fail(const char *what) {
  fprintf(stderr, "msmpi smoke: FAIL %s\n", what);
  return 1;
}

#define LOAD(var, name)                                   \
  __typeof__(&name) var = (__typeof__(&name))(void (*)(void))GetProcAddress(h, #name); \
  if (!var) return fail("no " #name " in msmpi.dll")

int main(void) {
  if (MPI_COMM_WORLD != 0x44000000 || MPI_INT != 0x4c000405 || MPI_SUM != 0x58000003)
    return fail("mpi.h handle values are not MS-MPI's");
  HMODULE h = LoadLibraryA("msmpi.dll");
  if (!h) {
    printf("msmpi.dll is not installed here: header checked, nothing run\n");
    printf("OK\n");
    return 0;
  }
  LOAD(get_version, MPI_Get_version);
  LOAD(init, MPI_Init);
  LOAD(rank_of, MPI_Comm_rank);
  LOAD(size_of, MPI_Comm_size);
  LOAD(allreduce, MPI_Allreduce);
  LOAD(finalize, MPI_Finalize);
  int major = 0, minor = 0, rank = -1, size = -1, v = 5, sum = 0;
  if (get_version(&major, &minor) != MPI_SUCCESS || major < 2) return fail("MPI_Get_version");
  if (init(NULL, NULL) != MPI_SUCCESS) return fail("MPI_Init");
  rank_of(MPI_COMM_WORLD, &rank);
  size_of(MPI_COMM_WORLD, &size);
  if (allreduce(&v, &sum, 1, MPI_INT, MPI_SUM, MPI_COMM_WORLD) != MPI_SUCCESS || sum != 5 * size)
    return fail("MPI_Allreduce");
  finalize();
  printf("MS-MPI: MPI %d.%d, rank %d of %d\n", major, minor, rank, size);
  printf("OK\n");
  return 0;
}
