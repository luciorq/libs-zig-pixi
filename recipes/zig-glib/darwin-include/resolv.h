/* zig-glib build-time shim for macOS (never installed): zig ships no
 * <resolv.h> for darwin (slice7 D172). Declares the resolver functions
 * GIO calls with the plain names libSystem exports (libsystem_info:
 * _res_init, _res_query, _res_search, _dn_expand, _dn_skipname; zig's
 * libSystem.tbd lists them), so no -lresolv is needed. No struct
 * __res_state: GIO then uses res_query() (gio/meson.build's res_n*
 * checks fail). */
#ifndef ZIG_GLIB_RESOLV_H
#define ZIG_GLIB_RESOLV_H

#include <sys/types.h>
#include <netinet/in.h>
#include <arpa/nameser.h>

#ifndef _PATH_RESCONF
#define _PATH_RESCONF "/etc/resolv.conf"
#endif

#ifdef __cplusplus
extern "C" {
#endif
int res_init(void);
int res_query(const char *dname, int klass, int type, u_char *answer, int anslen);
int res_search(const char *dname, int klass, int type, u_char *answer, int anslen);
int dn_expand(const u_char *msg, const u_char *eom, const u_char *src, char *dst, int dstsiz);
int dn_skipname(const u_char *comp_dn, const u_char *eom);
#ifdef __cplusplus
}
#endif

#endif
