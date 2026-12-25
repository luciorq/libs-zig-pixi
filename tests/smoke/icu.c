/* zig-icu smoke test (C API, as R uses ICU): a "de" collator from the
 * built-in data (libicudata.a, no ICU_DATA), and ucnv conversions whose
 * mapping tables are in that data (Shift_JIS, windows-1252). Prints OK. */
#include <stdio.h>
#include <string.h>
#include <unicode/ucol.h>
#include <unicode/ucnv.h>
#include <unicode/uloc.h>
#include <unicode/uversion.h>

static int fails = 0;

static void check(int ok, const char *what) {
  if (!ok) {
    printf("FAIL %s\n", what);
    fails++;
  }
}

int main(void) {
  UErrorCode st = U_ZERO_ERROR;
  UVersionInfo v;
  char vs[U_MAX_VERSION_STRING_LENGTH];
  u_getVersion(v);
  u_versionToString(v, vs);
  printf("ICU %s\n", vs);

  UCollator *c = ucol_open("de", &st);
  if (U_FAILURE(st) || c == NULL) {
    printf("FAIL ucol_open(de): %s\n", u_errorName(st));
    return 1;
  }
  /* the locale the data resolved to: "de" only with the full data */
  const char *loc = ucol_getLocaleByType(c, ULOC_VALID_LOCALE, &st);
  check(U_SUCCESS(st) && loc != NULL && strcmp(loc, "de") == 0, "collator locale is de");
  /* "\xC3\x84pfel" (A with diaeresis, U+00C4) sorts before "Zebra",
   * although its first UTF-8 byte (0xC3) is above 'Z'; "Apfel" before
   * "\xC3\x84pfel" (secondary) */
  check(ucol_strcollUTF8(c, "\xC3\x84pfel", -1, "Zebra", -1, &st) == UCOL_LESS, "\xC3\x84pfel < Zebra");
  check(ucol_strcollUTF8(c, "Apfel", -1, "\xC3\x84pfel", -1, &st) == UCOL_LESS, "Apfel < \xC3\x84pfel");
  check(U_SUCCESS(st), "ucol_strcollUTF8 status");
  ucol_close(c);

  /* UTF-8 to Shift_JIS: U+65E5 U+672C is 93 FA 96 7B */
  char out[64];
  st = U_ZERO_ERROR;
  int32_t n = ucnv_convert("Shift_JIS", "UTF-8", out, sizeof out, "\xE6\x97\xA5\xE6\x9C\xAC", -1, &st);
  check(U_SUCCESS(st) && n == 4 && memcmp(out, "\x93\xFA\x96\x7B", 4) == 0, "UTF-8 to Shift_JIS");
  /* windows-1252 to UTF-8: 0x80 is the euro sign, E2 82 AC */
  st = U_ZERO_ERROR;
  n = ucnv_convert("UTF-8", "windows-1252", out, sizeof out, "\x80", 1, &st);
  check(U_SUCCESS(st) && n == 3 && memcmp(out, "\xE2\x82\xAC", 3) == 0, "windows-1252 to UTF-8");

  if (fails) return 1;
  printf("OK\n");
  return 0;
}
