// zig-re2 smoke test: full, partial and UTF-8 matches with captures,
// GlobalReplace, RE2::Set, and an invalid pattern's error; prints OK.
#include <cstdio>
#include <string>
#include <vector>
#include <re2/re2.h>
#include <re2/set.h>

int main() {
    int year = 0;
    std::string name;
    if (!RE2::FullMatch("zig-re2 2024", "([a-z0-9-]+) (\\d+)", &name, &year) || name != "zig-re2" || year != 2024) {
        std::puts("FAIL: FullMatch");
        return 1;
    }
    std::string word;
    if (!RE2::PartialMatch("the quick brown fox", "(b\\w+)", &word) || word != "brown") {
        std::puts("FAIL: PartialMatch");
        return 1;
    }
    // UTF-8 by default: \p{Greek} and a two-byte character as one rune
    std::string greek;
    if (!RE2::PartialMatch("alpha \xce\xb1\xce\xb2\xce\xb3 omega", "(\\p{Greek}+)", &greek) ||
        greek != "\xce\xb1\xce\xb2\xce\xb3") {
        std::puts("FAIL: UTF-8 match");
        return 1;
    }
    std::string text = "a1b22c333";
    int n = RE2::GlobalReplace(&text, "\\d+", "#");
    if (n != 3 || text != "a#b#c#") {
        std::printf("FAIL: GlobalReplace gave %d, '%s'\n", n, text.c_str());
        return 1;
    }

    RE2::Set set(RE2::DefaultOptions, RE2::UNANCHORED);
    if (set.Add("foo", nullptr) != 0 || set.Add("ba[rz]", nullptr) != 1 || !set.Compile()) {
        std::puts("FAIL: RE2::Set Add/Compile");
        return 1;
    }
    std::vector<int> hits;
    if (!set.Match("xx baz yy", &hits) || hits.size() != 1 || hits[0] != 1) {
        std::puts("FAIL: RE2::Set Match");
        return 1;
    }

    RE2::Options quiet;
    quiet.set_log_errors(false);
    RE2 bad("(unclosed", quiet);
    if (bad.ok() || bad.error_code() != RE2::ErrorMissingParen) {
        std::puts("FAIL: an invalid pattern compiled");
        return 1;
    }
    std::printf("re2: %s %d, %s, %s, %s\n", name.c_str(), year, word.c_str(), greek.c_str(), text.c_str());
    std::puts("OK");
    return 0;
}
