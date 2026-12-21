/* zig-c-ares smoke (slice11 D327): library init, a channel with its
   servers set by hand (no query sent, no network needed), an
   address parsed and printed back, and the header against the library
   version. */
#include <stdio.h>
#include <string.h>
#include <ares.h>

int main(void) {
  int st = ares_library_init(ARES_LIB_INIT_ALL);
  if (st != ARES_SUCCESS) { printf("ares_library_init: %s\n", ares_strerror(st)); return 1; }
  int ver = 0;
  const char *vs = ares_version(&ver);
  if (ver != ARES_VERSION || strcmp(vs, ARES_VERSION_STR) != 0) {
    printf("header %s, library %s\n", ARES_VERSION_STR, vs);
    return 1;
  }
  struct ares_options opts;
  memset(&opts, 0, sizeof opts);
  opts.flags = ARES_FLAG_NOCHECKRESP;
  ares_channel_t *ch = NULL;
  /* init reads the system's resolver configuration (no query is sent);
     the next call replaces its servers */
  st = ares_init_options(&ch, &opts, ARES_OPT_FLAGS);
  if (st != ARES_SUCCESS) { printf("ares_init_options: %s\n", ares_strerror(st)); return 1; }
  st = ares_set_servers_csv(ch, "192.0.2.53,[2001:db8::53]:5353");
  if (st != ARES_SUCCESS) { printf("ares_set_servers_csv: %s\n", ares_strerror(st)); return 1; }
  char *csv = ares_get_servers_csv(ch);
  int ok = csv && strstr(csv, "192.0.2.53") && strstr(csv, "2001:db8::53");
  unsigned char buf[16];
  char back[64];
  ok = ok && ares_inet_pton(AF_INET6, "2001:db8::1", buf) == 1 &&
       ares_inet_ntop(AF_INET6, buf, back, sizeof back) && strcmp(back, "2001:db8::1") == 0;
  printf("c-ares %s: servers %s\n%s\n", vs, csv ? csv : "(none)", ok ? "OK" : "FAIL");
  ares_free_string(csv);
  ares_destroy(ch);
  ares_library_cleanup();
  return ok ? 0 : 1;
}
