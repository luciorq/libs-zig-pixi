/* zig-libuv smoke test (slice8 D239): the header against the library
 * version; an event loop with a 10 ms timer, an idle handle that runs
 * until the timer fires, an async handle woken from another thread
 * (uv_thread_create), a work request on libuv's thread pool, and a file
 * written, stat'ed, read back and unlinked through uv_fs_* (synchronous
 * calls); uv_hrtime moves forward. Prints OK. */
#include <stdio.h>
#include <string.h>
#include <uv.h>

static int fails = 0;
#define CHECK(c, ...) do { if (!(c)) { printf("FAIL: " __VA_ARGS__); printf("\n"); fails++; } } while (0)

static int timer_fired = 0, idle_runs = 0, async_seen = 0, work_done = 0, after_work = 0;
static uv_idle_t idle;
static uv_async_t async;

static void on_timer(uv_timer_t *t) { timer_fired++; uv_idle_stop(&idle); uv_close((uv_handle_t *)t, NULL); }
static void on_idle(uv_idle_t *h) { (void)h; idle_runs++; }
static void on_async(uv_async_t *h) { async_seen++; uv_close((uv_handle_t *)h, NULL); }
static void thread_main(void *arg) { (void)arg; uv_async_send(&async); }
static void work_cb(uv_work_t *w) { *(int *)w->data = 42; work_done++; }
static void after_work_cb(uv_work_t *w, int status) { (void)w; if (status == 0) after_work++; }

int main(void) {
    printf("libuv %s (headers %d.%d.%d)\n", uv_version_string(), UV_VERSION_MAJOR, UV_VERSION_MINOR, UV_VERSION_PATCH);
    CHECK(uv_version() == (unsigned)UV_VERSION_HEX, "uv_version %x, header %x", uv_version(), (unsigned)UV_VERSION_HEX);

    uv_loop_t *loop = uv_default_loop();
    CHECK(loop != NULL, "uv_default_loop");
    uint64_t t0 = uv_hrtime();

    uv_timer_t timer;
    CHECK(uv_timer_init(loop, &timer) == 0, "uv_timer_init");
    CHECK(uv_timer_start(&timer, on_timer, 10, 0) == 0, "uv_timer_start");
    CHECK(uv_idle_init(loop, &idle) == 0 && uv_idle_start(&idle, on_idle) == 0, "idle");
    CHECK(uv_async_init(loop, &async, on_async) == 0, "uv_async_init");
    uv_thread_t th;
    CHECK(uv_thread_create(&th, thread_main, NULL) == 0, "uv_thread_create");
    int result = 0;
    uv_work_t work;
    work.data = &result;
    CHECK(uv_queue_work(loop, &work, work_cb, after_work_cb) == 0, "uv_queue_work");

    int rc = uv_run(loop, UV_RUN_DEFAULT);
    CHECK(rc == 0, "uv_run returned %d", rc);
    CHECK(uv_thread_join(&th) == 0, "uv_thread_join");
    uv_close((uv_handle_t *)&idle, NULL);
    uv_run(loop, UV_RUN_DEFAULT);
    uint64_t t1 = uv_hrtime();
    CHECK(timer_fired == 1, "timer fired %d times", timer_fired);
    CHECK(idle_runs > 0, "idle ran %d times", idle_runs);
    CHECK(async_seen == 1, "async seen %d times", async_seen);
    CHECK(work_done == 1 && after_work == 1 && result == 42, "work %d/%d result %d", work_done, after_work, result);
    /* only that the clock moved: libuv runs a timer from its cached loop
     * time (uv_now, taken when the loop last updated it, before t0), so a
     * 10 ms timer may fire a little under 10 ms after t0 (8.97 ms seen in
     * CI, slice8 S8-F18); timer_fired == 1 is the timer check */
    CHECK(t1 > t0, "uv_hrtime did not advance (%llu, %llu)", (unsigned long long)t0, (unsigned long long)t1);
    printf("loop: timer %d, idle %d, async %d, work %d, %.1f ms\n", timer_fired, idle_runs, async_seen, work_done, (t1 - t0) / 1e6);

    /* synchronous filesystem calls (NULL callback) */
    const char *path = "libuv-smoke.txt";
    const char text[] = "zig-libuv smoke\n";
    uv_fs_t req;
    int fd = uv_fs_open(NULL, &req, path, UV_FS_O_CREAT | UV_FS_O_TRUNC | UV_FS_O_WRONLY, 0644, NULL);
    uv_fs_req_cleanup(&req);
    CHECK(fd >= 0, "uv_fs_open (write): %s", fd < 0 ? uv_strerror(fd) : "");
    if (fd >= 0) {
        uv_buf_t b = uv_buf_init((char *)text, (unsigned)strlen(text));
        int n = uv_fs_write(NULL, &req, fd, &b, 1, -1, NULL);
        uv_fs_req_cleanup(&req);
        CHECK(n == (int)strlen(text), "uv_fs_write wrote %d", n);
        uv_fs_close(NULL, &req, fd, NULL);
        uv_fs_req_cleanup(&req);
    }
    CHECK(uv_fs_stat(NULL, &req, path, NULL) == 0 && req.statbuf.st_size == strlen(text), "uv_fs_stat size %llu", (unsigned long long)req.statbuf.st_size);
    uv_fs_req_cleanup(&req);
    fd = uv_fs_open(NULL, &req, path, UV_FS_O_RDONLY, 0, NULL);
    uv_fs_req_cleanup(&req);
    char back[64] = {0};
    if (fd >= 0) {
        uv_buf_t b = uv_buf_init(back, sizeof back - 1);
        int n = uv_fs_read(NULL, &req, fd, &b, 1, 0, NULL);
        uv_fs_req_cleanup(&req);
        CHECK(n == (int)strlen(text) && strcmp(back, text) == 0, "uv_fs_read gave %d bytes", n);
        uv_fs_close(NULL, &req, fd, NULL);
        uv_fs_req_cleanup(&req);
    } else {
        CHECK(0, "uv_fs_open (read)");
    }
    CHECK(uv_fs_unlink(NULL, &req, path, NULL) == 0, "uv_fs_unlink");
    uv_fs_req_cleanup(&req);
    printf("fs: wrote, stat'ed, read back %zu bytes, unlinked\n", strlen(text));

    CHECK(uv_loop_close(loop) == 0, "uv_loop_close");
    if (fails) return 1;
    puts("OK");
    return 0;
}
