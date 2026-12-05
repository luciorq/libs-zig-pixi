# slice6: one bundled font set (Liberation) for every OS

Brief written 2026-12-05 on top of main 6742f5c (slice 5 merged as PR
#18; its publish is pending, recorded in slice5/PLAN.md). Interface:
CONTRACT.md. Previous record: slice5/PLAN.md (D145-D160, S5-F1..F30);
the font decisions that start this slice are D154, D158 and D159 there.
Decisions here continue at D161; findings are S6-F1 onward.

Tags: **V** verified, **I** inferred, **A** assumption.

## Goal (user, 2026-12-04 and 2026-12-05)

"One font set everywhere, with the option of selecting system fonts"
(D154). The font set is Liberation 2.1.x (D158). r-zig wires it into R's
own graphics devices on every OS (its build 16 if this package is on
universe by its CI round, else build 17); this slice ships the fonts as
one noarch conda package that serves all six subdirs.

## Decisions

| ID | Question | Options (★ = recommended) | Decision | Reason | Who |
|---|---|---|---|---|---|
| D161 | When the fonts slice runs (D159) | a ★ right after slice 5; b alongside slice 5; c later (r-zig build 17) | a: started 2026-12-05, after PR #18 merged ("PR 18 is already merged. You can work on it now.") | r-zig build 16 lands the fonts only if the package is on universe by its CI round | user |
| D162 | Package name and layout | a ★ zig-font-ttf-liberation; b font-ttf-liberation (conda-forge's naming; could clash with a future conda-forge package); c zig-fonts-liberation. Layout: conda-forge's font-ttf-* (noarch: generic, files at <prefix>/fonts/, the same relative path on every OS), as r-zig asked (S5-F26), not CONTRACT 2's Library/zig-libs/<triple>/ | a, user 2026-12-05; layout as r-zig asked | the zig- prefix marks the repo and avoids a clash; noarch is the only way one package serves the six subdirs our CI does not build | user (name), r-zig (layout) |
| D163 | The alias file (sans/serif/mono and the CSS generic names to Liberation; alias rules only, no <dir>) | a ★ etc/fonts/conf.avail/30-zig-liberation-aliases.conf: off until a config includes it (r-zig's fonts.conf does, unless R_ZIG_SYSTEM_FONTS is set); b etc/fonts/conf.d/: active in any conda env on install | a, user 2026-12-05 | r-zig controls the dirs each tree scans and the opt-out; a plain conda env keeps its fonts | user |
| D164 | How CI builds and publishes a noarch package (our CI builds only zig-toolchain on linux-64 and the libraries for the two Windows subdirs) | a ★ build it in the toolchain job (linux-64, default leg) every run, next to zig-toolchain; the publish guard accepts noarch files named zig-font-ttf-* from the linux-64 artifact; the D96 step uploads it only when new, as zig-toolchain; b a separate noarch job with its own artifact; c plan-recipes.py selects it like a library | a, 2026-12-05 | the build is a file copy plus a 1 s test; the D96 step, the verify step (prefix.dev reports platform "noarch", S6-F4) and check-alignment (a package only outside the expected subdirs is allowed, as zig-toolchain) need no change; a recipe change without a build-number bump is caught at publish (D96), not at plan (S6-F4) | my default |
| D165 | What zig-fontconfig does on Windows for the bundled fonts | a ★ no change: packages (Cairo, unigd, systemfonts) keep the Windows fonts, sans Arial as CRAN; b scan %CONDA_PREFIX%\fonts, Arial first (Liberation by name); c scan it, Liberation first (changes packages' defaults) | a, user 2026-12-05 | r-zig's recorded user decisions (S6-F3): R exports no FONTCONFIG_FILE (R-D62/R-D63) and the bundled set is for R's own devices, packages keep their fonts (B16-D42). This replaces the user's first pick the same day ("r-zig's fonts.conf + env fallback"), whose r-zig half conflicted with those decisions | user |

## Findings

**S6-F1 V. The source (2026-12-05).** Liberation 2.1.5 is the newest
release (2021-09-30). Upstream attaches the tarballs to the release notes
as GitHub "files", not release assets:
https://github.com/liberationfonts/liberation-fonts/files/7261482/liberation-fonts-ttf-2.1.5.tar.gz,
sha256 7191c669bf38899f73a2094ed00f7b800553364f90e2637010a69c0e268f25d0.
It holds the 12 TTFs (Sans, Serif, Mono; Regular, Bold, Italic,
BoldItalic), LICENSE (SIL OFL 1.1; Reserved Font Names Liberation,
Arimo, Tinos, Cousine), README, AUTHORS, ChangeLog, TODO. conda-forge has
no Liberation package (S5-F25).

**S6-F2 V. Build and recipe test on omega (2026-12-05, ~/libs/b-fonts,
build2.log).** zig-font-ttf-liberation-2.1.5-zig_5ad5a56_0.conda, noarch
generic, no dependencies, 1.63 MiB: fonts/liberation/ (12 TTFs),
etc/fonts/conf.avail/30-zig-liberation-aliases.conf,
share/licenses/zig-font-ttf-liberation/LICENSE. The test
(recipes/zig-font-ttf-liberation/test-fonts.sh) uses conda-forge's
fontconfig and font-ttf-dejavu with a config like r-zig's: <dir>
$PREFIX/fonts, the alias file, then the stock conf.d. With the alias
file, sans-serif, sans, serif, monospace and mono resolve to Liberation
Sans/Serif/Mono, and sans:bold:italic to LiberationSans-BoldItalic.ttf,
with nothing on stderr. Without it, the stock 60-latin.conf gives DejaVu
Sans and DejaVu Sans Mono (the control: a first version of the test
scanned only Liberation, so it would have passed with an empty alias
file), and "Liberation Serif" is still found by name. Include order
matters: of two <prefer> lists for one family, the first processed comes
first, so a fonts.conf must include the alias file before conf.d (sent to
r-zig).

**S6-F3 I. r-zig's side (r-zig-pixi-ed, 2026-12-05).** R exports no
FONTCONFIG_FILE; each R module configures its private fontconfig itself
(r-zig R-D62/R-D63; patch 0020 on unix). R's own Windows devices use no
fontconfig (winCairo.dll is GDI-only): build 16 loads
<prefix>\fonts\liberation\*.ttf with AddFontResourceExW(FR_PRIVATE) at
grDevices' init and sets windowsFonts() defaults; R_HOME is
Library\lib\R there, so the fonts are at R_HOME\..\..\..\fonts\liberation.
The opt-out is R_ZIG_SYSTEM_FONTS=true. Scope (B16-D42, user): the
bundled set is for R's own devices; packages keep their own fonts. R's
cairo code rewrites sans/serif/mono to Helvetica/times/courier (unix) and
Arial/Times New Roman/courier (Windows) before it asks fontconfig
(cairoFns.c), so the alias file alone does not reach R's default text;
r-zig changes that mapping in its R patch. The alias file still serves
packages and explicit family names on unix.

**S6-F4 V. What the CI needs for a noarch package (2026-12-05).** The
publish job reads only channels/<sd>/<sd>/ for linux-64, win-64 and
win-arm64, so the guard gets a noarch row (channels/linux-64/noarch/,
only zig-font-ttf-*, at least one). The D96 step takes the subdir from
the file's directory (noarch) and fetches $UNIVERSE_URL/noarch/<file>;
the verify step compares GraphQL's platform with it, and prefix.dev
reports "noarch" for universe's noarch packages (polyglot-0.1.0,
checked). check-alignment allows a package found only outside the
expected subdirs. plan-recipes.py reads only build-libs (Windows
libraries), so it does not see the fonts recipe: a changed recipe
without a build-number bump fails at the publish job's D96 step, not at
plan (accepted, D164).
