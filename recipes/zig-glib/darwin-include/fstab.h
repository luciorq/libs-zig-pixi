/* zig-glib build-time shim for macOS (never installed): zig ships no
 * <fstab.h> for darwin (slice7 D172). The BSD interface GIO's
 * gunixmounts.c uses for the mount points listed in /etc/fstab
 * (getfsent and friends, which libSystem exports and zig's
 * libSystem.tbd lists), with the BSD struct fstab layout. */
#ifndef ZIG_GLIB_FSTAB_H
#define ZIG_GLIB_FSTAB_H

#define _PATH_FSTAB	"/etc/fstab"
#define FSTAB		"/etc/fstab"
#define FSTAB_RW	"rw"
#define FSTAB_RQ	"rq"
#define FSTAB_RO	"ro"
#define FSTAB_SW	"sw"
#define FSTAB_XX	"xx"

struct fstab {
	char	*fs_spec;
	char	*fs_file;
	char	*fs_vfstype;
	char	*fs_mntops;
	char	*fs_type;
	int	fs_freq;
	int	fs_passno;
};

#ifdef __cplusplus
extern "C" {
#endif
struct fstab *getfsent(void);
struct fstab *getfsspec(const char *spec);
struct fstab *getfsfile(const char *file);
int setfsent(void);
void endfsent(void);
#ifdef __cplusplus
}
#endif

#endif
