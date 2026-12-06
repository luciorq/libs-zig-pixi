/* zig-readline smoke test: links the static readline and history (on
 * ncursesw for termcap) and edits lines non-interactively: readline()
 * reads from a file (not a terminal) with TERM=dumb and its own INPUTRC,
 * applies emacs key bindings (C-b, C-a, C-e, C-k), add_history and the
 * history list, then history expansion. Prints OK. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <readline/readline.h>
#include <readline/history.h>

#define FAIL(...) do { fprintf(stderr, "readline-smoke: " __VA_ARGS__); fputc('\n', stderr); return 1; } while (0)

static int put_file(const char *path, const char *text) {
  FILE *f = fopen(path, "wb");
  if (!f) return 0;
  fputs(text, f);
  return fclose(f) == 0;
}

static int setvar(const char *k, const char *v) {
#ifdef _WIN32
  return _putenv_s(k, v) == 0;
#else
  return setenv(k, v, 1) == 0;
#endif
}

int main(void) {
  /* the lines typed: plain; C-b C-b then X (insert before the last two);
   * C-a then > (insert at the start), C-e then <; C-a C-k kills the line
   * and new text follows */
  const char *input = "hello world\n" "abcd\002\002X\n" "mid\001>\005<\n" "junk\001\013kept\n";
  const char *want[] = { "hello world", "abXcd", ">mid<", "kept" };
  FILE *in, *out;
  char *line, *exp = NULL;
  int i;
  HIST_ENTRY *h;

  if (!put_file("readline-smoke.in", input)) FAIL("cannot write the input file");
  if (!put_file("readline-smoke.inputrc", "set editing-mode emacs\nset bell-style none\n"))
    FAIL("cannot write the inputrc");
  if (!setvar("TERM", "dumb") || !setvar("INPUTRC", "readline-smoke.inputrc")) FAIL("setenv");
  in = fopen("readline-smoke.in", "rb");
  out = fopen("readline-smoke.out", "wb");
  if (!in || !out) FAIL("fopen");
  rl_instream = in;
  rl_outstream = out;
  rl_readline_name = "readline-smoke";

  printf("readline %s (0x%04x)\n", rl_library_version, rl_readline_version);
  if (rl_readline_version < 0x0800) FAIL("readline version 0x%04x", rl_readline_version);

  using_history();
  for (i = 0; i < 4; i++) {
    line = readline("> ");
    if (line == NULL) FAIL("readline returned NULL at line %d", i + 1);
    if (strcmp(line, want[i]) != 0) FAIL("line %d: got '%s', want '%s'", i + 1, line, want[i]);
    add_history(line);
    free(line);
  }
  line = readline("> ");
  if (line != NULL) FAIL("expected EOF, got '%s'", line);

  if (history_length != 4) FAIL("history_length=%d", history_length);
  h = history_get(history_base + 1);
  if (h == NULL || strcmp(h->line, "abXcd") != 0) FAIL("history_get");
  if (history_expand("echo !!", &exp) != 1 || exp == NULL || strcmp(exp, "echo kept") != 0)
    FAIL("history_expand gave '%s'", exp ? exp : "(null)");
  free(exp);
  clear_history();
  fclose(in);
  fclose(out);
  printf("OK\n");
  return 0;
}
