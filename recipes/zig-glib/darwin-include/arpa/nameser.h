/* zig-glib build-time shim for macOS (never installed): zig ships no
 * <arpa/nameser.h> for darwin (no macOS SDK in the cross build, slice7
 * D172). Only what GLib's GIO uses (gio/meson.build's checks, gnetworking.h
 * and gthreadedresolver.c's DNS record parser): the DNS message header,
 * the big-endian GETSHORT/GETLONG readers, class IN and the record types.
 * The values are DNS wire-format constants (RFC 1035, RFC 2782); the
 * HEADER layout and the macros are those of the BSD resolver headers
 * (the same as GLib's own copy for Android in gthreadedresolver.c). */
#ifndef ZIG_GLIB_ARPA_NAMESER_H
#define ZIG_GLIB_ARPA_NAMESER_H

#include <sys/types.h>
#include <stdint.h>
#include <machine/endian.h>

typedef struct {
	unsigned	id :16;
#if BYTE_ORDER == BIG_ENDIAN
	unsigned	qr: 1;
	unsigned	opcode: 4;
	unsigned	aa: 1;
	unsigned	tc: 1;
	unsigned	rd: 1;
	unsigned	ra: 1;
	unsigned	unused :1;
	unsigned	ad: 1;
	unsigned	cd: 1;
	unsigned	rcode :4;
#else
	unsigned	rd :1;
	unsigned	tc :1;
	unsigned	aa :1;
	unsigned	opcode :4;
	unsigned	qr :1;
	unsigned	rcode :4;
	unsigned	cd: 1;
	unsigned	ad: 1;
	unsigned	unused :1;
	unsigned	ra :1;
#endif
	unsigned	qdcount :16;
	unsigned	ancount :16;
	unsigned	nscount :16;
	unsigned	arcount :16;
} HEADER;

#define NS_PACKETSZ	512
#define NS_MAXDNAME	1025
#define NS_HFIXEDSZ	12
#define NS_QFIXEDSZ	4
#define NS_RRFIXEDSZ	10
#define NS_INT32SZ	4
#define NS_INT16SZ	2
#define PACKETSZ	NS_PACKETSZ
#define MAXDNAME	NS_MAXDNAME
#define HFIXEDSZ	NS_HFIXEDSZ
#define QFIXEDSZ	NS_QFIXEDSZ
#define RRFIXEDSZ	NS_RRFIXEDSZ
#define INT32SZ		NS_INT32SZ
#define INT16SZ		NS_INT16SZ

#define NS_GET16(s, cp) do { \
	const u_char *t_cp = (const u_char *)(cp); \
	(s) = ((uint16_t)t_cp[0] << 8) | ((uint16_t)t_cp[1]); \
	(cp) += NS_INT16SZ; \
} while (0)

#define NS_GET32(l, cp) do { \
	const u_char *t_cp = (const u_char *)(cp); \
	(l) = ((uint32_t)t_cp[0] << 24) | ((uint32_t)t_cp[1] << 16) \
	    | ((uint32_t)t_cp[2] << 8) | ((uint32_t)t_cp[3]); \
	(cp) += NS_INT32SZ; \
} while (0)

#define GETSHORT	NS_GET16
#define GETLONG		NS_GET32

typedef enum __ns_class {
	ns_c_invalid = 0,
	ns_c_in = 1,
	ns_c_any = 255
} ns_class;

typedef enum __ns_type {
	ns_t_invalid = 0,
	ns_t_a = 1,
	ns_t_ns = 2,
	ns_t_cname = 5,
	ns_t_soa = 6,
	ns_t_ptr = 12,
	ns_t_mx = 15,
	ns_t_txt = 16,
	ns_t_aaaa = 28,
	ns_t_srv = 33,
	ns_t_any = 255
} ns_type;

#define C_IN	ns_c_in
#define C_ANY	ns_c_any
#define T_A	ns_t_a
#define T_NS	ns_t_ns
#define T_CNAME	ns_t_cname
#define T_SOA	ns_t_soa
#define T_PTR	ns_t_ptr
#define T_MX	ns_t_mx
#define T_TXT	ns_t_txt
#define T_AAAA	ns_t_aaaa
#define T_SRV	ns_t_srv
#define T_ANY	ns_t_any

#endif
