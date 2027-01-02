/* zig-mpich smoke (slice13 MPI-D1, MPI-D5). One program, four modes:
 *   (none)     a singleton (no process manager, as an R session that loads
 *              Rmpi or pbdMPI): MPICH's library version, rank 0 of 1, a
 *              reduction, a vector datatype packed and unpacked, a
 *              send/receive to itself; prints OK (tests/pkgtest2.zig);
 *   world <n>  started by `mpiexec -n <n>`: every rank checks the size,
 *              an MPI_Allreduce and an MPI_Bcast over MPI_COMM_WORLD;
 *              rank 0 prints OK;
 *   spawn      a singleton that starts 2 copies of itself (mode child)
 *              with MPI_Comm_spawn, as Rmpi's mpi.spawn.Rslaves and
 *              pbdMPI's spawn do: MPICH's singleton starts `mpiexec` from
 *              PATH (src/pmi/src/pmi_v1.c); an MPI_Reduce over the
 *              intercommunicator gives 1 + 2; prints OK;
 *   child      a spawned copy.
 * Exit 0 on success; a failed check prints what failed and exits 1. */
#include <mpi.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int fail(const char *what) {
  fprintf(stderr, "mpich smoke: FAIL %s\n", what);
  fflush(stderr);
  MPI_Abort(MPI_COMM_WORLD, 1);
  return 1;
}

static int singleton(int rank, int size) {
  if (rank != 0 || size != 1) return fail("singleton is not rank 0 of 1");
  int v = 21, sum = 0;
  if (MPI_Allreduce(&v, &sum, 1, MPI_INT, MPI_SUM, MPI_COMM_WORLD) != MPI_SUCCESS || sum != 21)
    return fail("MPI_Allreduce");
  /* every other double of 8, packed and unpacked */
  double a[8], b[8] = {0};
  for (int i = 0; i < 8; i++) a[i] = i + 0.5;
  MPI_Datatype vec;
  MPI_Type_vector(4, 1, 2, MPI_DOUBLE, &vec);
  MPI_Type_commit(&vec);
  char buf[256];
  int pos = 0;
  if (MPI_Pack(a, 1, vec, buf, sizeof buf, &pos, MPI_COMM_WORLD) != MPI_SUCCESS || pos != 4 * (int)sizeof(double))
    return fail("MPI_Pack");
  pos = 0;
  MPI_Unpack(buf, sizeof buf, &pos, b, 1, vec, MPI_COMM_WORLD);
  for (int i = 0; i < 8; i++)
    if (b[i] != (i % 2 == 0 ? a[i] : 0.0)) return fail("MPI_Unpack");
  MPI_Type_free(&vec);
  /* a message to itself */
  int out[3] = {1, 2, 3}, in[3] = {0};
  MPI_Status st;
  MPI_Sendrecv(out, 3, MPI_INT, 0, 7, in, 3, MPI_INT, 0, 7, MPI_COMM_WORLD, &st);
  int n = 0;
  MPI_Get_count(&st, MPI_INT, &n);
  if (n != 3 || in[0] != 1 || in[2] != 3 || st.MPI_TAG != 7) return fail("MPI_Sendrecv");
  return 0;
}

static int world(int rank, int size, const char *want) {
  int n = atoi(want);
  if (size != n) return fail("MPI_COMM_WORLD size is not the mpiexec -n count");
  int v = rank + 1, sum = 0;
  MPI_Allreduce(&v, &sum, 1, MPI_INT, MPI_SUM, MPI_COMM_WORLD);
  if (sum != n * (n + 1) / 2) return fail("MPI_Allreduce over the ranks");
  int x = rank == 0 ? 4242 : 0;
  MPI_Bcast(&x, 1, MPI_INT, 0, MPI_COMM_WORLD);
  if (x != 4242) return fail("MPI_Bcast");
  return 0;
}

static int spawn(const char *self) {
  MPI_Comm inter;
  char *args[] = {"child", NULL};
  int errs[2];
  if (MPI_Comm_spawn(self, args, 2, MPI_INFO_NULL, 0, MPI_COMM_SELF, &inter, errs) != MPI_SUCCESS)
    return fail("MPI_Comm_spawn");
  int remote = 0, sum = 0;
  MPI_Comm_remote_size(inter, &remote);
  if (remote != 2) return fail("spawned group size");
  MPI_Reduce(NULL, &sum, 1, MPI_INT, MPI_SUM, MPI_ROOT, inter);
  if (sum != 3) return fail("MPI_Reduce over the intercommunicator");
  MPI_Comm_disconnect(&inter);
  return 0;
}

static int child(int rank) {
  MPI_Comm parent;
  MPI_Comm_get_parent(&parent);
  if (parent == MPI_COMM_NULL) return fail("child without a parent");
  int v = rank + 1;
  MPI_Reduce(&v, NULL, 1, MPI_INT, MPI_SUM, 0, parent);
  MPI_Comm_disconnect(&parent);
  return 0;
}

int main(int argc, char **argv) {
  const char *mode = argc > 1 ? argv[1] : "";
  int provided = 0, rank = -1, size = -1, len = 0, major = 0, minor = 0;
  char ver[MPI_MAX_LIBRARY_VERSION_STRING];
  if (MPI_Init_thread(&argc, &argv, MPI_THREAD_MULTIPLE, &provided) != MPI_SUCCESS) {
    fprintf(stderr, "mpich smoke: FAIL MPI_Init_thread\n");
    return 1;
  }
  MPI_Comm_rank(MPI_COMM_WORLD, &rank);
  MPI_Comm_size(MPI_COMM_WORLD, &size);
  MPI_Get_library_version(ver, &len);
  MPI_Get_version(&major, &minor);
  if (strncmp(ver, "MPICH Version:", 14) != 0) return fail("MPI_Get_library_version is not MPICH's");
  int r = 0;
  if (strcmp(mode, "child") == 0) {
    r = child(rank);
  } else if (strcmp(mode, "world") == 0 && argc > 2) {
    r = world(rank, size, argv[2]);
  } else if (strcmp(mode, "spawn") == 0) {
    r = spawn(argv[0]);
  } else if (mode[0] == '\0') {
    r = singleton(rank, size);
  } else {
    return fail("unknown mode");
  }
  if (r == 0 && rank == 0 && strcmp(mode, "child") != 0) {
    char *nl = strchr(ver, '\n');
    if (nl) *nl = '\0';
    printf("%s, MPI %d.%d, thread level %d\n", ver, major, minor, provided);
    printf("OK\n");
  }
  MPI_Finalize();
  return r;
}
