/* zig-glib build-time shim for macOS (never installed): zig ships no
 * <sys/xattr.h> for darwin (slice7 D172). The darwin extended-attribute
 * calls GIO's glocalfileinfo.c and glocalfile.c use (libSystem exports
 * them; zig's libSystem.tbd lists them), with darwin's signatures (a
 * position and an options argument; meson.build's XATTR_NOFOLLOW check
 * selects them) and option bits. */
#ifndef ZIG_GLIB_SYS_XATTR_H
#define ZIG_GLIB_SYS_XATTR_H

#include <sys/types.h>
#include <stdint.h>

#define XATTR_NOFOLLOW		0x0001
#define XATTR_CREATE		0x0002
#define XATTR_REPLACE		0x0004
#define XATTR_NOSECURITY	0x0008
#define XATTR_NODEFAULT		0x0010
#define XATTR_SHOWCOMPRESSION	0x0020
#define XATTR_MAXNAMELEN	127

#ifdef __cplusplus
extern "C" {
#endif
ssize_t getxattr(const char *path, const char *name, void *value, size_t size, uint32_t position, int options);
ssize_t fgetxattr(int fd, const char *name, void *value, size_t size, uint32_t position, int options);
int setxattr(const char *path, const char *name, const void *value, size_t size, uint32_t position, int options);
int fsetxattr(int fd, const char *name, const void *value, size_t size, uint32_t position, int options);
int removexattr(const char *path, const char *name, int options);
int fremovexattr(int fd, const char *name, int options);
ssize_t listxattr(const char *path, char *namebuff, size_t size, int options);
ssize_t flistxattr(int fd, char *namebuff, size_t size, int options);
#ifdef __cplusplus
}
#endif

#endif
