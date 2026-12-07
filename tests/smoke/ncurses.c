/* zig-ncurses smoke test: links the static ncursesw and reads terminal
 * descriptions.
 * 1. The test writes a compiled "dumb" entry (the legacy binary format of
 *    ncurses' own dumb: am, cols#80, bel=^G, cr=\r, cud1=\n, ind=\n, plus
 *    it#7, which ncurses' dumb lacks) into its own TERMINFO directory:
 *    setupterm("dumb"), tigetflag/tigetnum/tigetstr, the termcap calls
 *    tgetent/tgetnum/tgetstr (what readline uses), tiparm and keyname.
 *    it 7 shows the database entry won over the compiled-in dumb (not
 *    cols: on Windows the console driver replaces cols and lines by the
 *    console's size, so cols is checked off Windows only).
 * 2. With TERMINFO, TERMINFO_DIRS and HOME at empty directories:
 *    setupterm("xterm-256color") succeeds with colors 256 and setaf. The
 *    library's compiled-in entries (zig-ncurses' --with-fallbacks) must
 *    hold xterm-256color, dumb and ms-terminal (_nc_fallback2, ncurses'
 *    internal lookup). Where no system database has xterm-256color
 *    (Windows, a bare container) step 2 can only have used the
 *    compiled-in entry; the program says which case it saw.
 * Prints OK. */
#include <ncursesw/curses.h>
#include <ncursesw/term.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <direct.h>
#define mkdir1(d) _mkdir(d)
#else
#include <sys/stat.h>
#define mkdir1(d) mkdir(d, 0755)
#endif

/* ncurses' lookup of its compiled-in entries (fallback.c, generated from
 * --with-fallbacks; declared in its private term_entry.h): the entry or
 * NULL. Only a static library exposes it this way. */
extern const void *_nc_fallback2(const char *name);

static int setvar(const char *k, const char *v) {
#ifdef _WIN32
  return _putenv_s(k, v) == 0;
#else
  return setenv(k, v, 1) == 0;
#endif
}

static int exists(const char *path) {
  FILE *f = fopen(path, "rb");
  if (!f) return 0;
  fclose(f);
  return 1;
}

#define FAIL(...) do { fprintf(stderr, "ncurses-smoke: " __VA_ARGS__); fputc('\n', stderr); return 1; } while (0)

static int put16(unsigned char *b, int i, int v) { b[i] = (unsigned char)(v & 0xff); b[i + 1] = (unsigned char)((v >> 8) & 0xff); return i + 2; }

/* the legacy-format entry: header, names, booleans, numbers, string
 * offsets (130, the count tic writes for dumb), string table */
static size_t dumb_entry(unsigned char *b) {
  static const char names[] = "dumb|80-column dumb tty";
  static const char table[8] = { 7, 0, '\r', 0, '\n', 0, '\n', 0 };
  const int nstr = 130;
  int i = 0, k;
  i = put16(b, i, 0432);                 /* magic */
  i = put16(b, i, (int)sizeof names);    /* names, with the NUL */
  i = put16(b, i, 2);                    /* booleans: bw, am */
  i = put16(b, i, 2);                    /* numbers: cols, it */
  i = put16(b, i, nstr);
  i = put16(b, i, (int)sizeof table);
  memcpy(b + i, names, sizeof names); i += (int)sizeof names;
  b[i++] = 0; b[i++] = 1;                /* bw no, am yes */
  if (i % 2) b[i++] = 0;
  i = put16(b, i, 80);                   /* cols */
  i = put16(b, i, 7);                    /* it (init_tabs; ncurses' dumb has none) */
  for (k = 0; k < nstr; k++) {
    int off = -1;
    if (k == 1) off = 0;                 /* bel */
    else if (k == 2) off = 2;            /* cr */
    else if (k == 11) off = 4;           /* cud1 */
    else if (k == 129) off = 6;          /* ind */
    i = put16(b, i, off);
  }
  memcpy(b + i, table, sizeof table); i += (int)sizeof table;
  return (size_t)i;
}

static int write_entry(const char *path, const unsigned char *b, size_t n) {
  FILE *f = fopen(path, "wb");
  if (!f) return 0;
  if (fwrite(b, 1, n, f) != n) { fclose(f); return 0; }
  return fclose(f) == 0;
}

int main(void) {
  unsigned char buf[512];
  size_t n = dumb_entry(buf);
  const char *dir = "ncurses-smoke-terminfo";
  int err = 0;
  char *s;
  char area_buf[256], *area = area_buf, tc[2048];

  /* both layouts: d/ (mixed-case file systems) and 64/ (hex, as built) */
  mkdir1(dir);
  mkdir1("ncurses-smoke-terminfo/d");
  mkdir1("ncurses-smoke-terminfo/64");
  if (!write_entry("ncurses-smoke-terminfo/d/dumb", buf, n)
      || !write_entry("ncurses-smoke-terminfo/64/dumb", buf, n))
    FAIL("cannot write the terminfo entry under %s", dir);
  if (!setvar("TERMINFO", dir)) FAIL("setenv TERMINFO");
#ifdef _WIN32
  _putenv_s("TERMINFO_DIRS", "");
#else
  unsetenv("TERMINFO_DIRS");
#endif

  printf("%s\n", curses_version());
  if (strncmp(curses_version(), "ncurses 6.", 10) != 0) FAIL("version %s", curses_version());

  if (setupterm("dumb", 1, &err) != OK) FAIL("setupterm(dumb) failed, err=%d", err);
  if (tigetflag("am") != 1) FAIL("tigetflag(am)=%d", tigetflag("am"));
  if (tigetflag("bw") != 0) FAIL("tigetflag(bw)=%d", tigetflag("bw"));
  if (tigetnum("it") != 7) FAIL("tigetnum(it)=%d (7: the TERMINFO entry; the compiled-in dumb has none)", tigetnum("it"));
#ifndef _WIN32
  if (tigetnum("cols") != 80) FAIL("tigetnum(cols)=%d", tigetnum("cols"));
#endif
  s = tigetstr("cr");
  if (s == NULL || s == (char *)-1 || strcmp(s, "\r") != 0) FAIL("tigetstr(cr)");
  s = tigetstr("ind");
  if (s == NULL || s == (char *)-1 || strcmp(s, "\n") != 0) FAIL("tigetstr(ind)");
  s = tigetstr("cup");
  if (s != NULL) FAIL("tigetstr(cup) should be absent");
  s = tiparm("%p1%d;%p2%dH", 12, 34);
  if (s == NULL || strcmp(s, "12;34H") != 0) FAIL("tiparm gave %s", s ? s : "(null)");
  del_curterm(cur_term);

  /* the termcap interface readline uses */
  if (tgetent(tc, "dumb") != 1) FAIL("tgetent(dumb)");
  if (tgetnum("it") != 7) FAIL("tgetnum(it)=%d", tgetnum("it"));
#ifndef _WIN32
  if (tgetnum("co") != 80) FAIL("tgetnum(co)=%d", tgetnum("co"));
#endif
  if (tgetflag("am") != 1) FAIL("tgetflag(am)");
  s = tgetstr("do", &area);
  if (s == NULL || strcmp(s, "\n") != 0) FAIL("tgetstr(do)");
  if (tgetstr("cm", &area) != NULL) FAIL("tgetstr(cm) should be absent");

  if (strcmp(keyname(KEY_UP), "KEY_UP") != 0) FAIL("keyname(KEY_UP)=%s", keyname(KEY_UP));

  /* 2. the compiled-in entries, with every database variable at an
   * empty directory */
  if (_nc_fallback2("xterm-256color") == NULL) FAIL("no compiled-in xterm-256color");
  if (_nc_fallback2("dumb") == NULL) FAIL("no compiled-in dumb");
  if (_nc_fallback2("ms-terminal") == NULL) FAIL("no compiled-in ms-terminal");
  if (_nc_fallback2("no-such-terminal") != NULL) FAIL("compiled-in no-such-terminal?");
  mkdir1("ncurses-smoke-empty");
  mkdir1("ncurses-smoke-empty/ti");
  mkdir1("ncurses-smoke-empty/dirs");
  mkdir1("ncurses-smoke-empty/home");
  if (!setvar("TERMINFO", "ncurses-smoke-empty/ti") || !setvar("TERMINFO_DIRS", "ncurses-smoke-empty/dirs")
      || !setvar("HOME", "ncurses-smoke-empty/home"))
    FAIL("setenv");
  err = 0;
  if (setupterm("xterm-256color", 1, &err) != OK) FAIL("setupterm(xterm-256color) failed, err=%d", err);
  if (tigetnum("colors") != 256) FAIL("tigetnum(colors)=%d", tigetnum("colors"));
  s = tigetstr("setaf");
  if (s == NULL || s == (char *)-1) FAIL("tigetstr(setaf)");
  s = tiparm(s, 196);
  if (s == NULL || strstr(s, "196") == NULL) FAIL("tiparm(setaf, 196)");
  del_curterm(cur_term);
  {
    static const char *sys[] = { "/etc/terminfo/x/xterm-256color", "/lib/terminfo/x/xterm-256color",
      "/usr/share/terminfo/x/xterm-256color", "/usr/lib/terminfo/x/xterm-256color",
      "/usr/share/terminfo/78/xterm-256color" };
    const char *found = NULL;
    size_t k;
    for (k = 0; k < sizeof sys / sizeof sys[0]; k++)
      if (exists(sys[k])) { found = sys[k]; break; }
    if (found) printf("xterm-256color: colors 256 (the system database has %s)\n", found);
    else printf("xterm-256color: colors 256 from the compiled-in entry (no system database)\n");
  }
  printf("OK\n");
  return 0;
}
