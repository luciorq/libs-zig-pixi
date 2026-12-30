/* zig-icu collation-only data smoke test (icu-coll.pc: libicudata-coll.a,
 * slice7 D210). R's ICU calls (src/main/util.c): uloc_setDefault,
 * ucol_open, ucol_setAttribute, ucol_setStrength, uiter_setUTF8,
 * ucol_strcollIter, ucol_getLocaleByType, u_getVersion, ucol_close; then,
 * per locale, the order of a pair that the locale's tailoring decides,
 * by sort keys (ucol_getSortKey) and by R's comparison, which must agree.
 * Prints OK. */
#include <stdio.h>
#include <string.h>
#include <unicode/ucol.h>
#include <unicode/uiter.h>
#include <unicode/uloc.h>
#include <unicode/ustring.h>
#include <unicode/uversion.h>

static int fails = 0;

/* R's comparison: ucol_strcollIter over two UTF-8 iterators */
static UCollationResult rcmp(UCollator *c, const char *a, const char *b) {
  UCharIterator ia, ib;
  UErrorCode st = U_ZERO_ERROR;
  uiter_setUTF8(&ia, a, (int32_t)strlen(a));
  uiter_setUTF8(&ib, b, (int32_t)strlen(b));
  UCollationResult r = ucol_strcollIter(c, &ia, &ib, &st);
  if (U_FAILURE(st)) {
    printf("FAIL ucol_strcollIter: %s\n", u_errorName(st));
    fails++;
  }
  return r;
}

/* the order of the sort keys of a and b: -1, 0, 1 */
static int keycmp(UCollator *c, const char *a, const char *b) {
  UChar ua[64], ub[64];
  uint8_t ka[256], kb[256];
  int32_t la, lb;
  UErrorCode st = U_ZERO_ERROR;
  u_strFromUTF8(ua, 64, &la, a, -1, &st);
  u_strFromUTF8(ub, 64, &lb, b, -1, &st);
  if (U_FAILURE(st)) {
    printf("FAIL u_strFromUTF8: %s\n", u_errorName(st));
    fails++;
    return 0;
  }
  int32_t na = ucol_getSortKey(c, ua, la, ka, sizeof ka);
  int32_t nb = ucol_getSortKey(c, ub, lb, kb, sizeof kb);
  int r = strcmp((const char *)ka, (const char *)kb);
  (void)na; (void)nb;
  return r < 0 ? -1 : r > 0 ? 1 : 0;
}

/* open as R does (uloc_setDefault, ucol_open(NULL)), with R's attribute
   calls; expect the valid locale `valid` and a < b (want = -1) or a > b
   (want = 1) */
static void check(const char *loc, const char *valid, const char *a, const char *b, int want) {
  UErrorCode st = U_ZERO_ERROR;
  uloc_setDefault(loc, &st);
  UCollator *c = ucol_open(NULL, &st);
  if (U_FAILURE(st) || c == NULL) {
    printf("FAIL %s: ucol_open: %s\n", loc, u_errorName(st));
    fails++;
    return;
  }
  ucol_setAttribute(c, UCOL_NORMALIZATION_MODE, UCOL_ON, &st);
  ucol_setStrength(c, UCOL_TERTIARY);
  const char *v = ucol_getLocaleByType(c, ULOC_VALID_LOCALE, &st);
  if (U_FAILURE(st) || v == NULL || strcmp(v, valid) != 0) {
    printf("FAIL %s: valid locale %s (%s), want %s\n", loc, v ? v : "(null)", u_errorName(st), valid);
    fails++;
  }
  int k = keycmp(c, a, b);
  UCollationResult r = rcmp(c, a, b);
  int ri = r == UCOL_LESS ? -1 : r == UCOL_GREATER ? 1 : 0;
  if (k != want || ri != want) {
    printf("FAIL %s: %s vs %s: sort key %d, strcollIter %d, want %d\n", loc, a, b, k, ri, want);
    fails++;
  }
  ucol_close(c);
}

int main(void) {
  UVersionInfo v;
  char vs[U_MAX_VERSION_STRING_LENGTH];
  u_getVersion(v);
  u_versionToString(v, vs);
  printf("ICU %s\n", vs);
  /* de: "\u00c4z" > "Af" (U+00C4 is A plus an accent); phonebook: U+00C4
     is AE, so < */
  check("de", "de", "\xC3\x84z", "Af", 1);
  check("de@collation=phonebook", "de@collation=phonebook", "\xC3\x84z", "Af", -1);
  /* sv: U+00F6 after z; root: U+00F6 with o, before z */
  check("sv", "sv", "\xC3\xB6" "a", "zz", 1);
  check("root", "root", "\xC3\xB6" "a", "zz", -1);
  /* ja: kanji in JIS X 0208 order, U+4E9C (889F) before U+4E00 (88EA);
     root (radical-stroke): U+4E00 before U+4E9C */
  check("ja", "ja", "\xE4\xBA\x9C", "\xE4\xB8\x80", -1);
  check("root", "root", "\xE4\xBA\x9C", "\xE4\xB8\x80", 1);
  /* zh (pinyin): U+963F (a) before U+4E2D (zhong); root: U+4E2D (radical
     2) before U+963F (radical 170) */
  check("zh", "zh", "\xE9\x98\xBF", "\xE4\xB8\xAD", -1);
  check("root", "root", "\xE9\x98\xBF", "\xE4\xB8\xAD", 1);
  if (fails) return 1;
  printf("OK\n");
  return 0;
}
