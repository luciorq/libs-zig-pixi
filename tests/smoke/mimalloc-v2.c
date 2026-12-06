/* zig-mimalloc smoke test: mi_version against the header, malloc, calloc
   (zeroed), realloc (contents kept), usable size; a heap of its own
   (mi_heap_new), allocations in it, mi_heap_contains, mi_heap_destroy;
   aligned allocation and aligned realloc as Arrow's memory pool calls them
   (64-byte alignment, mi_malloc_aligned / mi_realloc_aligned / mi_collect
   / mi_free, memory_pool_mimalloc.cc), plus a 4096-byte alignment; the
   statistics printer through a callback; four threads (Win32 threads on
   Windows, pthreads elsewhere) allocating, writing, reallocating and
   freeing, and one freeing blocks another thread allocated; mimalloc's
   thread count (statistics) back where it was once the threads have
   exited, which on Windows needs mimalloc's TLS callback to see
   DLL_THREAD_DETACH (zig-mimalloc patch 0001: without it the count stays
   4 higher) and on linux and macOS its pthread key destructor. mimalloc
   is built without malloc override, so the C runtime's malloc is
   untouched. No network; prints OK. mimalloc.c with the threads also on
   linux and macOS (slice7; the published Windows packages carry
   mimalloc.c). */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>
#else
#include <pthread.h>
#endif
#include <mimalloc.h>
#include <mimalloc-stats.h>

static int ok = 1;

#define CHECK(cond, what) \
    do { if (!(cond)) { printf("FAIL: %s\n", what); ok = 0; } } while (0)

static int64_t threads_now(void) {
    mi_stats_t st;
    mi_stats_init(&st);
    if (!mi_stats_get(&st)) return -1;
    return st.threads.current;
}

static size_t stats_bytes = 0;
static void stats_out(const char *msg, void *arg) {
    (void)arg;
    stats_bytes += strlen(msg);
}

#define NTHREADS 4
#define NBLOCKS 2000
static void *handoff[NBLOCKS];

static int work(uintptr_t id) {
    void *blocks[NBLOCKS];
    for (int round = 0; round < 20; round++) {
        for (int i = 0; i < NBLOCKS; i++) {
            size_t n = 8 + (size_t)((i * 37 + round * 11 + (int)id) % 1024);
            unsigned char *p = mi_malloc(n);
            if (p == NULL) return 1;
            memset(p, (int)(id + 1), n);
            blocks[i] = p;
        }
        for (int i = 0; i < NBLOCKS; i += 2) {
            unsigned char *p = mi_realloc(blocks[i], 2048);
            if (p == NULL || p[0] != (unsigned char)(id + 1)) return 2;
            blocks[i] = p;
        }
        for (int i = 0; i < NBLOCKS; i++) mi_free(blocks[i]);
    }
    /* thread 0 also frees what the main thread allocated (cross-thread
       free, the path a thread pool takes) */
    if (id == 0)
        for (int i = 0; i < NBLOCKS; i++) mi_free(handoff[i]);
    return 0;
}

#ifdef _WIN32
static DWORD WINAPI worker(LPVOID arg) { return (DWORD)work((uintptr_t)arg); }
#else
static void *worker(void *arg) { return (void *)(uintptr_t)work((uintptr_t)arg); }
#endif

int main(void) {
    int v = mi_version();
    printf("mimalloc %d (header %d)\n", v, MI_MALLOC_VERSION);
    CHECK(v == MI_MALLOC_VERSION, "mi_version differs from MI_MALLOC_VERSION");

    /* malloc, calloc, realloc, free */
    char *s = mi_malloc(32);
    CHECK(s != NULL, "mi_malloc");
    strcpy(s, "zig-mimalloc");
    CHECK(mi_usable_size(s) >= 32, "mi_usable_size");
    s = mi_realloc(s, 100000);
    CHECK(s != NULL && strcmp(s, "zig-mimalloc") == 0, "mi_realloc keeps contents");
    mi_free(s);
    unsigned char *z = mi_calloc(1000, 8);
    int zero = z != NULL;
    for (int i = 0; zero && i < 8000; i++) zero = z[i] == 0;
    CHECK(zero, "mi_calloc zeroed");
    mi_free(z);

    /* a heap of its own */
    mi_heap_t *h = mi_heap_new();
    CHECK(h != NULL, "mi_heap_new");
    void *hp[100];
    for (int i = 0; i < 100; i++) {
        hp[i] = mi_heap_malloc(h, 16 + 8 * (size_t)i);
        CHECK(hp[i] != NULL, "mi_heap_malloc");
    }
    double *dz = mi_heap_calloc(h, 512, sizeof(double));
    CHECK(dz != NULL && dz[511] == 0.0, "mi_heap_calloc");
    CHECK(mi_heap_contains(h, hp[50]), "mi_heap_contains (own block)");
    void *outside = mi_malloc(64);
    CHECK(!mi_heap_contains(h, outside), "mi_heap_contains (other heap's block)");
    mi_free(outside);
    mi_heap_destroy(h); /* frees every block in it */

    /* aligned, as Arrow's pool (kAlignment 64) */
    void *a = mi_malloc_aligned(1000, 64);
    CHECK(a != NULL && ((uintptr_t)a % 64) == 0, "mi_malloc_aligned 64");
    memset(a, 0xab, 1000);
    a = mi_realloc_aligned(a, 50000, 64);
    CHECK(a != NULL && ((uintptr_t)a % 64) == 0 && ((unsigned char *)a)[999] == 0xab,
          "mi_realloc_aligned 64");
    mi_free(a);
    void *pg = mi_malloc_aligned(100, 4096);
    CHECK(pg != NULL && ((uintptr_t)pg % 4096) == 0, "mi_malloc_aligned 4096");
    mi_free(pg);

    /* threads */
    int64_t threads_before = threads_now();
    for (int i = 0; i < NBLOCKS; i++) handoff[i] = mi_malloc(24 + (size_t)i % 200);
#ifdef _WIN32
    HANDLE th[NTHREADS];
    for (uintptr_t i = 0; i < NTHREADS; i++) {
        th[i] = CreateThread(NULL, 0, worker, (LPVOID)i, 0, NULL);
        CHECK(th[i] != NULL, "CreateThread");
    }
    WaitForMultipleObjects(NTHREADS, th, TRUE, INFINITE);
    for (int i = 0; i < NTHREADS; i++) {
        DWORD rc = 1;
        GetExitCodeThread(th[i], &rc);
        CHECK(rc == 0, "worker thread result");
        CloseHandle(th[i]);
    }
#else
    pthread_t th[NTHREADS];
    int started[NTHREADS];
    for (uintptr_t i = 0; i < NTHREADS; i++) {
        started[i] = pthread_create(&th[i], NULL, worker, (void *)i) == 0;
        CHECK(started[i], "pthread_create");
    }
    for (int i = 0; i < NTHREADS; i++) {
        void *rc = (void *)1;
        if (started[i]) pthread_join(th[i], &rc);
        CHECK(rc == NULL, "worker thread result");
    }
#endif
    int64_t threads_after = threads_now();
    printf("mimalloc threads: %lld before, %lld after the workers exited\n",
           (long long)threads_before, (long long)threads_after);
    CHECK(threads_before >= 1 && threads_after == threads_before,
          "thread exit seen by mimalloc (TLS callback / pthread key)");

    mi_collect(true);
    mi_stats_print_out(stats_out, NULL);
    CHECK(stats_bytes > 0, "mi_stats_print_out");

    if (!ok) return 1;
    printf("OK\n");
    return 0;
}
