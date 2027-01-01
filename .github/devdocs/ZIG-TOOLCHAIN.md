# zig toolchain register (zig 0.17.1; libs-zig-pixi, r-zig-pixi, flang-pixi)

The one register of zig wrapper and toolchain behaviour shared by the
three repositories (libs-zig-pixi slice8 D245; written from r-zig-pixi's
merged register v3 in slice10 D302). It lives in libs-zig-pixi beside
CONTRACT.md, changes only by pull request here, and is cited by commit
and row id from r-zig-pixi and flang-pixi (`ZIG-TOOLCHAIN.md@<commit>
ZT-<nnn>`, `M-<n>`). Code for the shared rules is zig-toolchain-core
(https://github.com/luciorq/zig-toolchain-core). libs-zig-pixi names a
tagged release by url and zig package hash in toolchain/build.zig.zon
(libs slice11 P81, D333); r-zig-pixi still checks in a copy
(zigbuild/vendor/zig-toolchain-core, v0.6.0) until its build 20 (open
on 2026-12-24) takes the same url and hash. A repository that checks in
a copy verifies its tree hash (S-2, slice8 D247, D248).
A problem that traces to a shared rule is fixed in zig-toolchain-core
(a release, then each repository takes it), not in one repository's
wrapper (the users' rule, 2026-12-19).

Sources of v3 (merged 2026-12-11): r-zig-pixi's inventory (T1-T156),
libs-zig-pixi's inventory (LZ-01..LZ-65) and its review, flang-pixi's
inventory (FP-1..FP-84), and the settled contradictions C-1..C-7
(measured on omega 2026-12-11). The text from "Shared rules" to the end
of "Contradictions" is v3 as merged (ASCII spelling: * for the
recommended option), with the menu answers of all three users (section
"Users' answers"). Later rows and findings are in "After v3"; a v3 row
that later changes is noted there, not edited in place. Exceptions:
ZT-110's libs cell was edited in place (slice10 D313); ZT-173 and
ZT-174 (section 5) were in r-zig-pixi's register when libs copied it
(slice10 D308: 126 rows) but are not in "Counts (v3)" (124 rows,
ZT-001..ZT-172), and their status "shared" is not in "Status legend".

Marks: **corrected by libs 2026-12-11** (libs' review); **settled C-n** (row
changed by a settled contradiction).

## Shared rules (agreed)

1. **Upstream zig is the reference.** Everything must work with upstream zig
   0.17.1. The PyPI ziglang wheel and the ziglang.org archive hold the same `zig`
   binary (settled C-6: 19,518 shared files byte-identical on four platforms; the
   wheel lacks `doc/langref.html` and one FreeBSD header).
2. **A conda-forge zig quirk gets a small, isolated, removable workaround** (one
   place, named after the quirk, a no-op with upstream zig, with a note on when to
   delete it). Never a design change because of conda-forge zig.
3. **No patching zig itself.** Workarounds live in wrappers, toolchain binaries or
   link objects, not in zig's lib dir or binary.
4. **Equal behaviour across OSes:** a wrapper rule applies on every OS unless the
   problem is provably OS-specific; the same input words mean the same thing on
   linux, macOS and Windows.
5. Record facts and reproductions; a person writes any report to zig
   upstream (T148; flang open 6).

## Counts (v3)

Register rows: **124** (ZT-001..ZT-172 with gaps; 5 of them summary rows of
project-local items or policy in section 11).

| status | rows | notes |
|---|---|---|
| same | 26 | includes ZT-143 (policy) |
| diverge | 38 | all live |
| one-only | 51 | includes 4 project-local summary rows (ZT-140, 141, 142, 170) |
| open | 4 | ZT-015 (`-E` with `-c`), ZT-039 (win-arm64 kernel32, verify), ZT-070 (D244), ZT-165 (staging cache) |
| history | 5 | ZT-033, ZT-040, ZT-159, ZT-171, ZT-172: retired or conda-zig-only; not live |

Live divergence groups in "Divergences to decide": **G1-G8 (27 items, D-1..D-27)**.
Decision menus: **20** (M-1..M-20). Contradictions: C-1..C-7 settled, C-8 open.

## Status legend

- **same**: every repo that meets the problem solves it the same way (spellings may
  differ); repos that cannot meet it are n/a.
- **diverge**: at least two repos handle it differently (how is stated).
- **one-only**: one repo handles it; the row names the others as *exposed* (the
  same tool or link step reaches it), *low* (reachable, unlikely) or *n/a*.
- **open**: nobody has solved it (recipe-local or partial fixes may exist).
- **history**: the problem is retired (fixed in zig 0.17, or only on the
  conda-forge zig path that a repo no longer ships); kept for the record, not
  counted as live.

Shorthand: r = r-zig-pixi, l = libs-zig-pixi, f = flang-pixi. "cf" = conda-forge
zig, "up" = upstream zig. Who uses which zig for releases: r = up (B16-D58),
l = cf (published; up is a gated leg, D194 waits for D244), f = up (FP-7,
`zig_source: upstream`; cf kept working until cut 3).

## Register

### 1. Target, CPU and floors

| id | area | OSes | problem (best evidence) | r-zig (T) | libs (LZ) | flang (FP) | status |
|---|---|---|---|---|---|---|---|
| ZT-001 | target | all | With no `-target`, zig compiles for the platform of its own binary (x64 zig on Windows on ARM built x64 packages; chore-release-11 F26/F29). Conda's wrappers bake their own target (FP-2). | `-target` always R's own (T1). | `<triple>-<tool>` wrappers always pass `-target` (LZ-38, LZ-60). | shims add `-target $ZIG_SHIM_TARGET` unless one is given (FP-2). | same |
| ZT-002 | target / macOS SDK | macOS | Target spelling decides headers and libraries: `<arch>-macos.13.0` uses zig's own darwin libc (no SDK usr/include, no frameworks); `<arch>-native.13.0` uses the host SDK with minos 13.0; a fully native query stamps the host version (T15, T18). zig adds no SDK framework paths (FP-24); without an SDK, framework code and some headers are missing (LZ-40, LZ-41, FP-37). | `<arch>-native.13.0` + `-F<SDK>/Frameworks`, `-L<SDK>/usr/lib` last (T15, T16); SDK-less fallback warns (T17); host tools `os_tag=.macos` (T18). | `<arch>-macos.13.0` always, cross from linux (LZ-38); feature cuts, build-time header shims (LZ-40, LZ-41). | `<arch>-macos.<floor>-none`; CMake on Apple hosts still adds `-isysroot <host SDK>` (FP-28); dsymutil off (FP-24); `sys/syscall.h` stub (FP-37). | diverge: r = host SDK; l = zig's darwin libc only; f = zig target with the host SDK sysroot from CMake. |
| ZT-003 | floors | linux, macOS | Floors glibc 2.17 and macOS 13.0 (flang: per-package floor); zig 0.17 runs only on macOS 15+ but builds for 13.0 (T19). conda wrapper dropped the version, so zig's default min (13.0 on 0.16, 15.0 on 0.17) beat MACOSX_DEPLOYMENT_TARGET (FP-14). | `<arch>-linux-gnu.2.17`, minos 13.0 (T1, T19). | same floors; no GLIBC_2.18+ test (LZ-38). | explicit floors in the target via CMAKE_*_COMPILER_TARGET (FP-3, FP-14); minos tripwire on every Mach-O incl. archive members (FP-14); glibc ceiling tripwire (FP-5). | same (f adds tripwires) |
| ZT-004 | CPU baseline | all | zig cc compiles for the build CPU (`skylake` on kappa), unlike gcc/clang (fix-rzig-baseline-cpu PLAN:38-74; M0-F10; flang docs/17 section 9). | `-mcpu=baseline` before caller args (T2). | `-mcpu=baseline` before caller args (LZ-01). | `-mcpu=baseline` prepended **unless** the caller gives `-mcpu=`/`-march=`; also in CFLAGS (FP-1). | same (f skips it when the caller names a CPU; see ZT-005) |
| ZT-005 | CPU: `=native` | all | A caller's `-march/-mcpu=native` targets the build CPU (AVX2 in a Windows lib, M0-F10). | kept: "a package's own -march=native still wins" (T2). | dropped (LZ-04). | kept (FP-1: no baseline when `-march=` is given). | diverge: r and f let native through, l drops it. |
| ZT-006 | CPU: `-mtune` | all | zig reads `-mtune=<cpu>` as the CPU: `-mtune=generic`/aarch64 `cortex-a76` fail "unknown target CPU"; a zig CPU name after `-mcpu=baseline` silently retargets (`-mtune=haswell` gives haswell/ymm code), both zigs 0.17.1 (libs zreg-check V). **corrected by libs 2026-12-11** | every `-mtune=` dropped (T3); zig-fc keeps it for flang. | only `-mtune=native` dropped (LZ-04); build-5 candidate: drop all. | not found | diverge: l (and f, unknown) exposed to failures and silent retargeting. |
| ZT-007 | CPU: clang spellings | all (aarch64 mostly) | zig's `-mcpu` refuses clang's `-march=armv8[.N]-a+ext`, CPU names with `-`, clang extension names (Z5; 2026-11-15). | rewrite + name map (T4, T5). | copy of rzig's map at f951022 (LZ-05). | not found | same (r, l); f exposed (no rewrite found) |
| ZT-008 | `-Xarch_` / `-X<tool>` | macOS (rule on all) | `-Xarch_<arch> <arg>` reaches clang unparsed, missing ZT-007's rewrite; a non-matching pair is "argument unused" (error under -Werror) (S8-F15). | passed through with clang spelling (T6). | resolved by clang's rule (LZ-06). | not found | diverge (r passes, l resolves; f unknown) |
| ZT-009 | Fortran driver | all | flang compiles for its binary's platform, stamps host minos, refuses `-mcpu` on x86_64; option tables differ; macOS flang lacks a module path (T20-T24). | zig-fc rules (T20-T24). | n/a (FC=no, LZ-62) | flang.cfg: `--target`/triple renames + `-fintrinsic-modules-path` (FP-79). | diverge (r: per-call wrapper flags; f: flang.cfg in the package) |
| ZT-010 | Fortran link | all | flang's driver links with ld.lld/GCC pieces and the system C runtime; probes crtbeginS.o/libgcc/system ld (T25, T133; FP-77, FP-78). | flang only compiles; every Fortran link is a zig cc link (T25, T133). | n/a | flang.cfg `-fuse-ld=lld --rtlib=compiler-rt --sysroot`, compiler-rt CRT built (FP-77); Windows `-fuse-ld=lld` (FP-78). | diverge (r links with zig; f makes flang's own driver work) |
| ZT-150 | glibc stub baseline | linux | cf zig's implicit glibc stub baseline flipped 2.31 -> 2.17 between feedstock builds; `logf128` auto-detected into LLVM broke later links (FP-3, FP-4; flang docs/13). | explicit `.2.17` in every target (T1). | explicit `.2.17` (LZ-38). | explicit target + `LLVM_HAS_LOGF128=OFF` + ceiling tripwire (FP-3..FP-5). | same (explicit floor everywhere; f's tripwire extra) |

### 2. Compile driver behaviour

| id | area | OSes | problem (best evidence) | r-zig (T) | libs (LZ) | flang (FP) | status |
|---|---|---|---|---|---|---|---|
| ZT-011 | UBSan | all | zig cc adds the UBSan trap set only with no `-O` or `-O0` (Debug); none at -O1+, both zigs (settled C-5a; libs zreg-check). Archives then carry `__ubsan_*` refs (FP-10). **corrected by libs 2026-12-11; settled C-5** | `-fno-sanitize=undefined` every command (T7). | same (LZ-02). | same, first on every cc/c++ call (FP-10). | same |
| ZT-012 | `__DATE__`/`__TIME__` | all | zig adds `-Werror=date-time` itself at -O1/-O2/-O3/-Os/-Oz (not -O0/-Og/no -O), both zigs; `-Wno-error=date-time` makes it a warning (settled C-4). **corrected by libs 2026-12-11; settled C-4** | `-Wno-error=date-time` (T8). | `-Wno-date-time` (LZ-03, corrected). | not found (fixed SOURCE_DATE_EPOCH, FP-55) | diverge (spelling: r keeps the warning, l silences; f unknown) |
| ZT-013 | default debug info | all | zig cc emits DWARF unless `-g0`, at -O2 too: linux -O2 objects of both zigs carry `.debug_*` relocations (contradictions-settled extra); packages 60-150x conda-forge's size (FP-11); mlpack .so 304 MB (T9). **settled (extra)** | `-g0` in the wrapper unless any `-g*` (T9). | `-g0 ...` in CFLAGS by activation; ASMFLAGS = CFLAGS (LZ-11, LZ-12). | `-g0` in CFLAGS/CXXFLAGS, then llvm-strip passes (FP-11). | diverge (r: wrapper rule; l and f: env flags) |
| ZT-014 | `-S` with `-c` | all | zig adds clang `-c` beside `-S`; "unused" -> error under -Werror (R's visibility probe). | `-Wno-unused-command-line-argument` with `-S` (T10). | none | not found | one-only (l exposed: autoconf `-Werror -S` probes; f unknown) |
| ZT-015 | `-E` with `-c` | all | meson `cc.preprocess` runs `cc -E ... -c`; zig takes the last mode and compiles (S5-F8, D153). | none | zig-fontconfig patch; wrapper rule planned (LZ-09, libs open 4). | not found | open (r exposed for meson sources) |
| ZT-016 | `.obj` naming | Windows | zig names `-c` output without `-o` `x.obj` (QuickJSR Z7; bzip2, PostgreSQL). | `<stem>.o` (T50). | `-o <stem>.o` (LZ-10). | not found (CMake always passes -o) | same (r, l); f low |
| ZT-017 | `--version` writes `a.o` | macOS hosts | `zig cc --version` writes an empty `a.o` in cwd (both zigs; b13-rzig H1). | `-c` appended (T11). | n/a (linux hosts) | not found; f builds on macOS hosts | one-only (f low: CMake probes run `--version` in its own dirs) |
| ZT-018 | `--print-prog-name` | all | cgo asks `$CC --print-prog-name=ar`; zig answers the bare name. | own zig-ar/ranlib (T12). | none | none | one-only (l, f low) |
| ZT-019 | MinGW `_Float16` limits | Windows | MinGW fenv.h includes float.h before TS 18661-3 names can be asked (Rhdf5lib HDF5 2.0). | `-D__STDC_WANT_IEC_60559_TYPES_EXT__` (T13). | none (LZ-32 notes hdf5 FLT128_DIG separately) | not found | one-only (l exposed with HDF5 2.x; unsure) |
| ZT-020 | macOS C++20 `<cfloat>` | macOS | Apple math.h under C++20 modules + libc++ 22's float.h guard: "undeclared identifier 'DBL_MAX'" (tc4 F2; LLVM 501645cbebf7). | none | `-D__need_float_float=` on macOS C++ (LZ-08). | not found | one-only (r exposed? unsure, its math.h is the SDK's; f exposed if C++20 on macOS) |
| ZT-021 | PIC | linux | zig forces PIC for glibc targets (`-pic-level 2`; `-fno-PIC` refused: "the selected target requires position independent code"); musl/none targets are static (settled C-7). **corrected by libs 2026-12-11; settled C-7** | none needed (Makeconf `-fpic` redundant). | `-fPIC` always (LZ-07): precautionary; D207 was gmp asm. | not found | same (no zig problem on gnu targets; l's flag is harmless) |
| ZT-022 | header search order | all | zig's libc include dirs sit between `-I` and `-isystem`: zig's copies (darwin zlib.h, iconv.h) shadow `-isystem` imports (D188); env `-I` shadows zig's MinGW/libc++ headers on Windows (feat-winarm-gaps F22). | env and zig-libs `-I` as `-idirafter` (T92, T136, T137). | `CMAKE_NO_SYSTEM_FROM_IMPORTED ON` (LZ-46). | not found | diverge (opposite directions for different headers; not contradictory) |
| ZT-023 | old C / clang defaults | all | K&R/implicit declarations, `-Wint-conversion`, MSVC-only code paths (T26, LZ-33, FP-68). | per tool (T26). | per recipe (LZ-33). | RTBuilder patch (FP-68). | same (per-project) |
| ZT-024 | rustc / cc-rs words | all | cc-rs `--target=<LLVM triple>`, `-arch`, rustc link words, rsp files (T14, T39, T46-T48). | rzig rules. | n/a | n/a | one-only (r) |
| ZT-151 | conda zig activation | all | cf's activation exports ZIG_CC/ZIG_CXX, not CC/CXX/CFLAGS; CMake then finds system gcc; conda's gcc-shaped flags (FP-12). conda's `$ZIG_CXX` with no `-target` links GNU `libstdc++.so.6` (env's gcc headers); with `-target ...gnu.2.17` it links static libc++ (settled C-2 extra). | not used: find_zig never picks the conda wrappers (T86). | own `<triple>-<tool>` wrappers; CMake files name them (LZ-60, LZ-61). | clean slate `unset CFLAGS ... CC CXX`, explicit `-DCMAKE_C_COMPILER=$ZIG_CC` (FP-12); conda path only. | same (nobody relies on conda's wrappers or env; always an explicit target) |
| ZT-152 | conda Windows wrappers | Windows | cf's Windows `zig` is `zig.bat`; `zig_win-64` `-cc/-cxx` wrappers default to `-target x86_64-windows-msvc` (WindowsSdkNotFound) and drop flags (T86, FP-15); its wrapper .exe strips embedded quotes (FP-17); `ZIG_RC_CMAKE` only from activation, else windres (FP-18). | find_zig takes `<arch>-w64-mingw32-zig.exe`, never the wrappers (T86). | n/a (cross from linux) | explicit `-target x86_64-windows-gnu` (FP-15); define filtered (FP-17, still applied); own zig-rc.exe shim (FP-18). | same (avoid cf's Windows wrappers; f's FP-17 filter is now history on the up path) |
| ZT-153 | CMake ASM target | Windows | `CMAKE_ASM_COMPILER_TARGET` does not reach `.S` compiles; zig fell back to MSVC (FP-16). | n/a (packages pass no CMake target) | n/a (target is in the wrapper name) | `-DCMAKE_ASM_FLAGS=--target=<triple>` (FP-16). | one-only (f; r, l not exposed because their wrappers carry the target) |

### 3. Linker arguments and missing objects

| id | area | OSes | problem (best evidence) | r-zig (T) | libs (LZ) | flang (FP) | status |
|---|---|---|---|---|---|---|---|
| ZT-030 | `--exclude-libs` | all targets | **Every zig rejects it**: up and cf 0.17.1 (ee705bc_1, 89c0722_0) and cf 0.17.0 _6, direct and through conda's `$ZIG_CC`, 3 spellings x 3 targets: "error: unsupported linker arg: --exclude-libs" rc 1 (settled C-1). llvm-zig 0's ~2,300 exports came from elsewhere (likely MLIR's linker-flag probe, untested). MLIR adds it on linux (FP-13). **settled C-1** | **no rule: fails** (T33; B16-D68 not implemented); r hides zig-libs symbols itself (T110). | dropped, every spelling (LZ-16). | unix shim drops 3 spellings (FP-13); comments still say "conda's zig dropped it" (flang open 1). | diverge (l, f drop; r fails) |
| ZT-031 | `-Wl,-L`, `-Wl,-l` | all | "unsupported linker arg" for `-Wl,-L`, `-Wl,-l`, `-Xlinker -l`, `--library=` (Z2; Q24). | rewritten to `-L`/`-l` (T27, T28). | none | not found | one-only (l, f exposed; low) |
| ZT-032 | muldefs / auto-import | all / Windows | `--allow-multiple-definition`, `-z muldefs`, `--disable-auto-import` rejected (Z8; PostgreSQL). | dropped (T29, T30). | dropped (LZ-15). | not found | same (r, l); f low |
| ZT-154 | ld64 options zig rejects | macOS | zig rejects `-sectcreate` (FP-20), `-compatibility_version 1` (needs x.y.z, FP-21), `-Wl,-flat_namespace` (FP-22), `-unexported_symbols_list`/`-hidden-l`/`-load_hidden` (T101); `-Wl,-exported_symbols_list,<file>` (comma form) breaks the driver ("library not found for -lSystem"), the `=` form is accepted and ignored (FP-19). | no rule (T101 records the export-list ones; R's links do not pass them). | n/a (static) | per-project CMake edits (sed, features off) (FP-19..FP-22). | one-only (f; r exposed for macOS package Makevars/CMake; l n/a) |
| ZT-033 | `--dependency-file` | all | zig 0.16 panicked; 0.17 takes it (T31). | retired. | n/a | n/a | history |
| ZT-034 | lld `--no-undefined-version` | linux | ld.lld stops at a version script naming an undefined symbol (Z4). | `-Wl,--undefined-version` with a version script (T32). | n/a | not found (LLVM's version scripts are complete) | one-only (r; f low) |
| ZT-035 | SONAME | linux | lld records the resolved path in DT_NEEDED with no SONAME (T34). | `-soname` (T34). | n/a | not found (CMake sets SONAME) | one-only (r) |
| ZT-036 | crtbeginS / `__dso_handle` | linux | zig links linux-gnu shared libraries without crtbeginS.o: atexit handlers run after dlclose (Z9). | `dso_fini.o` (T35). | n/a | not found; f ships static archives mostly (FP-42) and libomp.so | one-only (r; f exposed only for libomp.so; unsure) |
| ZT-037 | CFG `__guard_dispatch_icall_dummy` | Windows x86_64 | zig's libmingw32 lacks guard_dispatch.S (Z11). | `cfguard.o` (T36). | none | not found | one-only (r; l, f low) |
| ZT-038 | `__clear_cache` | Windows aarch64 | compiler_rt's Windows `__clear_cache` is a TODO (finding 36). | `clear_cache.o` (T37). | n/a: zig-libffi uses `FlushInstructionCache` (V). **corrected by libs 2026-12-11** | not found (LLVM's JIT uses FlushInstructionCache) | one-only (r) |
| ZT-039 | arm64 `__C_specific_handler` via `-lkernel32` | Windows aarch64 | zig 0.16's arm64 kernel32 import library claimed `__C_specific_handler`; a link naming `-lkernel32` ahead of the CRT died with 0xC0000139 (FP-70; FLANG_PIXI_HANDOFF section 3). flang: **retired 2026-10-11, zig 0.17 resolves it from the UCRT private api set** (d10:1436-1443). | rzig adds `-lkernel32` to every package DLL link (T41); unmeasured (T42). | not reached by shipped executables (V). **corrected by libs 2026-12-11** | `libcompat_arm64.a` retired on 0.17 (FP-70). | open (verify): one cheap check whether zig 0.17.1's arm64 kernel32 def still lists the name decides between history and a fix |
| ZT-040 | `wcstold` | Windows aarch64 | zig 0.16's aarch64 CRT lacked `wcstold` (FP-69). flang: **retired on 0.17** (d10:1436-1443). | none (T43). | none | shim retired on 0.17 (FP-69); MLIR ExecutionEngine still off for parity (FP-73). | history (per flang; same check as ZT-039) |
| ZT-041 | default system libs | Windows | zig links MinGW's default set but not ws2_32 or the synch API set (ragg `htons`; Rust `WakeByAddressSingle`; gpgme, openssl). | appended to package DLL links (T41, T45). | closed .pc names every imported DLL (LZ-34). | import allowlist tripwire (FP-41) | diverge (complementary: r on the link line, l in the interface) |
| ZT-042 | `-lsynchronization` / `msvcrt.def` | Windows | up ships no `synchronization.def` or `msvcrt.def`; cf does (T40, T46). zig-libuv's Windows .pc ends in `-lsynchronization` (libs zreg-check V). **corrected by libs 2026-12-11** | `-lsynchronization` -> `-lapi-ms-win-core-synch-l1-2-0`; `-lmsvcrt` dropped (T40, T46). | none: exposed under up (zig-libuv smoke link, I). | not found | one-only (r; l exposed under up) |
| ZT-043 | unwinder for C links | Windows | zig links no unwinder for C (Rust staticlib). | `-lunwind` (T44). | n/a | not found | one-only (r) |
| ZT-044 | MinGW `-l` search names | Windows | zig misses `lib<n>.dll.a` and `lib<n>.lib`; `-Bdynamic` = dll only (T38, T39); MSVC names in CMake configs (LZ-35); flang's driver wants GNU names (FP-61). | names the file (T38, T39). | CMake configs removed (LZ-35). | CRT harvest under GNU names (FP-61). | one-only per repo (different facets; no shared rule needed) |
| ZT-045 | `.exe` suffix | Windows | gcc names `-o px` `px.exe` (T49). | appended (T49). | none | n/a | one-only (r) |
| ZT-046 | stray import library | Windows | zig writes an import library for every DLL (T51). | `--out-implib=...rzig.lib`, deleted (T51). | n/a | not found | one-only (r) |
| ZT-047 | ICF and bad addrsig | Windows | `-s` gives lld no -DEBUG, so /OPT:ICF reads third-party bad addrsig (textshaping, ragg). | `_LINK_=/OPT:NOICF` (T52). | none; l now `-s` on DLL links (LZ-18). | none; f `-s` on Windows links (FP-52). | one-only (r; l, f low: own sources only) |
| ZT-048 | `-flto` on Windows links | Windows | `-flto` builds zig's MinGW runtime as LTO, then "undefined symbol: wmemchr" (kappa 2026-10-11). | dropped on image links (T53). | IPO off (LZ-61). | not found | diverge (r: wrapper rule; l: policy) |
| ZT-049 | OpenMP | all | zig ships no omp.h/libomp; flang needs `-lomp -latomic`, no MASM, `-fuse-ld=lld` on macOS (T54, FP-34, FP-66, FP-67). | env's llvm-openmp `-lomp` (T54). | none recorded | builds llvm-openmp itself; per-OS fixes (FP-34, FP-66, FP-67). | diverge (r consumes f's libomp; no conflict) |
| ZT-050 | inputs by extension | all | zig stops "unrecognized file extension" (V8, `*.pico`). | content sniffing (T56). | none | not found | one-only (r) |
| ZT-051 | duplicate `-l` | macOS | dyld refuses a Mach-O naming one dylib twice. | dedupLibs (T55). | n/a | not found | one-only (r) |
| ZT-052 | libtool's GNU-ld test | Windows | libtool takes its MSVC branch when `$LD` is not GNU ld (S2-F8). | `lt_cv_prog_gnu_ld=yes` (build.zig:3156). | same (LZ-19). | n/a (CMake) | same |
| ZT-053 | implicit glibc libs | linux | zig adds libm/libpthread/libdl to every glibc link (D199). | n/a | kept (LZ-21). | n/a | one-only (l) |
| ZT-054 | missing binutils | all | zig has no nm/objdump/objcopy/readelf/strip/as; `zig objcopy` fails on PE (M0-F7) and `--strip-debug` is unimplemented (FP-51). | rzig implements nm, objdump, strip, dlltool, windres, as (T87). | strip no-op, others fenced (LZ-20, LZ-37). | uses llvm-zig's own LLVM tools (llvm-strip, llvm-ar, llvm-ml64) (FP-11, FP-32, FP-67). | diverge (r: own tools; l: fences; f: LLVM's tools) |
| ZT-055 | zig rc vs windres | Windows | zig rc: (a) `--escape`d quotes literal, (b) `#line __LINE__`, (c) no clang resource headers (LZ-36). | (c) zig's lib/include first (T87). | (a),(b) avoided; (c) not added (libs open 9). | own zig-rc.exe shim (FP-18); (c) not found | diverge on (c) |
| ZT-155 | rpaths | linux, macOS | zig injects no LC_RPATH; std.Build/`-L` make absolute rpaths; absolute `$PREFIX/lib` rpaths left build paths once relinking was off (T59, FP-25). | relative `$ORIGIN`/`@loader_path` only (T59); env rpath opt-out for packages (T156). | n/a (static, no run path, LZ-44) | `-Wl,-rpath,@loader_path/../lib` + install rpath (FP-25). | same (relative rpaths; l n/a) |

### 4. C++ runtime

| id | area | OSes | problem (best evidence) | r-zig (T) | libs (LZ) | flang (FP) | status |
|---|---|---|---|---|---|---|---|
| ZT-060 | cf prefer-shared-libcxx | macOS targets | **Settled C-2:** the cf patch `Lld.zig-prefer-shared-libcxx` acts only for **darwin targets**, only in the **macOS-host** cf zig binaries, and only when `ZIG_LIBCXX` is exactly `shared`; it then probes the `-L` dirs and `<zig lib>/../../lib` for a Mach-O libc++ of the target arch. cf's activation sets `ZIG_LIBCXX=shared` when CONDA_BUILD is set. linux-64 cf zig never links shared libc++ (0 `ZIG_LIBCXX` strings). Upstream: never. T66's and FP-39's "whenever libc++ sits in ../../lib" trigger is wrong for 0.17.x. (macOS behaviour from patch source; no macOS host ran it.) **settled C-2** | ZIG_LIB_DIR symlink mirror (T66): defeats only the `../../lib` probe, not `-L <env>/lib` (rzig adds env -L on macOS); `ZIG_LIBCXX` unhandled (T68). | `ZIG_LIBCXX` removed in pkgtest2 (LZ-25); builds on linux, not exposed; osx exes load only libSystem (V). **corrected by libs 2026-12-11** | mirror, conda zig only (FP-39); load-dep allowlist tripwire (FP-41); trigger text outdated (flang open 2). | diverge (r, f: mirror; l: unset the variable) |
| ZT-061 | one C++ runtime | all | zig's static libc++ (`std::__1`) vs conda/distro libstdc++. | static libc++ default; libstdc++ opt-out (T69-T73, T77, T78). | static libc++ only (LZ-23). | static libc++, no libLLVM.so (FP-42); allowlist (FP-41). | same |
| ZT-062 | `-lstdc++` spellings | all | `-lstdc++` and absolute zig-cache runtime paths in build systems and .pc files (GEOS, CMake implicit libs) (T70, T75, LZ-24). | link-time rewrite (T70, T75). | close-pc rewrite (LZ-24). | not found | diverge (complementary) |
| ZT-063 | C-driver links of C++ code | all | a C-driver link of C++ archives needs `-lc++` (cc-rs, CMake C targets; gmpxx, icu-uc, snappy). | C `-shared` gets `-lc++` (linux only, T74). | `.pc` `-lc++` on every OS; cairo's Windows-only by content (LZ-24). **corrected by libs 2026-12-11** | float128 detection in C TUs needs `-D_LIBCPP_VERSION=1` (FP-43, project-local) | diverge (r's rule linux-only) |
| ZT-064 | static libc++ in many DSOs | all | two static libc++ copies cannot share streams or exception types across DSOs (S8-F8; FP-42). | accepted (T69). | accepted (LZ-26). | avoided: static LLVM, no libLLVM.so (FP-42). | same (accepted) |
| ZT-156 | cf zig run-exports | all | cf zig 0.17.0 _6 run-exports its C++ runtime (libcxx osx; libstdcxx+libgcc linux/win), putting a shared libc++ in host prefixes (FP-40). | not found (r's compilers group ships up zig) | not found | `ignore_run_exports` by name (FP-40). | one-only (f; r, l exposed only where a recipe has cf zig in host/build with run-exports; unsure) |
| ZT-157 | load-dependency allowlist | all | a shared libc++/libstdcxx or any non-libc load dep must fail the build. | partial: verify-tree ISA check (T109); not found as an allowlist | pt2 `--libcxx` closure (LZ-23); osx exes libSystem only (V) | positive allowlist tripwires ELF/Mach-O/PE (FP-41). | diverge (f full allowlist; l closure check; r none found) |

### 5. Windows CRT, mingw-w64, conda-forge vs upstream

| id | area | OSes | problem (best evidence) | r-zig (T) | libs (LZ) | flang (FP) | status |
|---|---|---|---|---|---|---|---|
| ZT-070 | **D244** setjmp `_CRTIMP` | Windows x64, arm64 | cf's setjmp.h lacks `_CRTIMP` on `_setjmp/_setjmp3`; up-compiled objects reference `__imp__setjmp` and fail when cf zig links them ("duplicate symbol: __intrinsic_setjmp"; libpng, poppler; S8-F21). The other three pairs link. | none; exposed (r releases up-built, conda users link with cf zig; T80). | D244 = c, not built (LZ-31, libs open 1). | never mix: one pinned zig per chain (FP-6, FP-7; S8-F22). | open |
| ZT-071 | two zigs differ; release zig | all | the two 0.17.1 builds differ (setjmp, prefer-shared-libcxx, linux linker patches, glibc stub baseline, `[W7R]` guard, ident) (T80, LZ-50, S8-F22, FP-3, FP-39). Unexplained: gdal osx `tif_pixarlog.c.o` 4 bytes apart (S8-F21, C-8). **corrected by libs 2026-12-11** | up is the release zig; both-zig CI legs (T127). | cf publishes; up a gated leg; D194 waits for D244 (LZ-50). | up is the release zig; `zig_source` variant keeps cf working until cut 3 (FP-7). | diverge (l releases with cf) |
| ZT-072 | upstream zig source and pin | all | where up zig comes from and how it is pinned; settled C-6: wheel and archive hold the same binary. **settled C-6** | PyPI wheel; `scripts/fetch-zig.sh` pins wheel shas and source sha, not the archive sha; its "lib/ byte-identical" note is off by one FreeBSD header (C-6). | ziglang.org archive, sha256-pinned (LZ-52, D242, uncommitted). | archives sha256-pinned per build platform; exact version, cf build unpinned (FP-6). | same in substance (pinned identical binaries); spellings differ |
| ZT-073 | which zig ran (provenance) | all | which zig a wrapper runs must be explicit and provable (M0-F8); audit trail per package (FP-76). | find_zig order for end users (T143); zig-build.sh prints zig, version, lib dir (T142). | `$ZIG_BIN` or PATH; version check in build.sh; which-zig CI action; trace (LZ-51). | `build-info.txt`/`zig-toolchain.txt` in each package (FP-76). | diverge (three mechanisms) |
| ZT-074 | clang ident | all | cf's ident names the clangdev-feedstock commit (M0-F5, S8-F21). | accepted implicitly (T80). | accepted (LZ-48). | not normalised (S8-F22). | same |
| ZT-075 | MinGW auto-export of CRT names | Windows | lld's MinGW auto-export misses zig's CRT objects: DLLs export `atexit` (F4). | `-exclude-symbols:atexit` (T81). | n/a | not found (f's DLLs: libomp with explicit exports) | one-only (r) |
| ZT-076 | ReleaseFast TLS crash | Windows | R.dll ReleaseFast access violation (F7.1). | ReleaseSafe (T82). | n/a (ReleaseSafe, linux only). **corrected by libs 2026-12-11** | n/a (zig-shim.zig: mode not found) | one-only (r) |
| ZT-077 | dllexport in static archives | Windows | `__declspec(dllexport)` in archive objects stops auto-export (oneTBB). | .def-based package links (I). | pt2 `--no-dllexport` (LZ-27). | `-fvisibility=hidden` for parity only (FP-46) | one-only (l) |
| ZT-078 | `dllimport` without `*_STATIC` | Windows | headers declare dllimport unless `*_STATIC` (LZ-28). | consumer | `*_STATIC` in .pc Cflags (LZ-28). | n/a | one-only (l) |
| ZT-079 | duplicate C symbols across archives | all | internal copies and gnulib replacements clash (S8-F3). | consumer | pt2 `--unique-c-symbols` (LZ-29). | n/a | one-only (l) |
| ZT-080 | MinGW header gaps / clang-on-MinGW | Windows | WinRT, regex.h, quadmath.h; TLS pragmas; `__builtin_setjmp` on aarch64; `CR` vs winnt.h (LZ-32, LZ-33, T97). | per tool (T97). | per recipe (LZ-32, LZ-33). | per recipe (FP-68). | same (per-project) |
| ZT-081 | Windows stdout STATUS_PENDING | Windows | zig 0.17's stdout write panics on overlapped (MSYS2) pipes over 64 KiB (kappa 2026-11-10). | own write loop (T88). | none | zig-shim.zig execs zig; not found | one-only (r; l, f low) |
| ZT-082 | MSYS-free Windows shell/tools | Windows | busybox/make/autoconf without MSYS2 (T95, T96). | patches, config.site. | n/a | n/a (CMake + cmd) | one-only (r) |
| ZT-158 | zig's MinGW CRT is private | Windows | zig materializes its CRT in its cache; flang's MinGW driver needs crt2.o, dllcrt2.o, libmingw32.a, libmsvcrt.a, libgcc*.a in a prefix dir (FP-61, FP-62, FP-63 dllcrt2.o for `flang -shared`, FP-64). Still changing (`fix/win-crt-private-cache`). | n/a (zig links every image) | n/a | harvest from `zig cc -v`, GNU names, empty stand-ins, merged libmsvcrt.a (FP-61..FP-64). | one-only (f) |
| ZT-173 | compiler_rt `__anon_N` names follow the compile thread count | all | zig 0.17.1 builds compiler_rt on several threads and the names encode the thread (linux, macOS, Windows MinGW); the cache key ignores -j, so a later -j1 build reuses a multi-threaded entry (checks/anon-drift.md; flang docs/10). `zig cc` rejects -j1. On linux the drift stayed in the archive: fixed-path bl-j1 and bl-none linked byte-equal .so (1a54f110) because the test image pulls in no anon-referencing function; libs F12 saw equal executables across 4 vCPU and omega. | same | same | pre-warm with `zig build-lib -j1` into an empty cache; key shared caches (rzig) by single-job (M-20). | shared |
| ZT-174 | macOS archive and linked dylib differ per run even at -j1 | macOS | fixed-path runs: the archive embeds a `b/<hash>/builtin.zig` debug-info path that varies (anon-drift-logs/omicron/macdiff.log), and the linked dylib also varies per run with the same names (bl-j1 r3 = bl-none r1, c3bc3098), so the cause is not the names (UUID or a path, untested); flang's osx-arm64 flang-rt/openmp payloads are equal across omega/omicron/CI since efd13bd, so it does not reach those (stripping or not linking the archive, unchecked); linux at a fixed path is byte-equal (libs S8-F29). | unknown | yes | open: find what makes the hash vary; until then, link at -g0 or strip. | shared |
| ZT-159 | cf conda zig on win-arm64 / cross hosts | Windows arm64, linux aarch64 | cf `zig_win-arm64` crashes "Illegal instruction" on the build host; cross via `zig_win-64` / `zig_linux-64` + explicit target (FP-71, FP-72). | n/a (up zig per host) | n/a (cross from linux with explicit targets) | conda zig only (FP-71, FP-72). | history |

### 6. macOS Mach-O, signing, availability

| id | area | OSes | problem (best evidence) | r-zig (T) | libs (LZ) | flang (FP) | status |
|---|---|---|---|---|---|---|---|
| ZT-090 | bind addend corruption | macOS | zig 0.17.x's Mach-O linker writes weak/bind addends wrongly (SET_ADDEND only on symbol change, reset per segment; "weak binds without addends"): `&weak+k` loads as `&weak` or another slot's addend (b16 T2; flang emptied folding tables, FP-38; 0.17.0, 0.17.1, 0.18-dev). | `rzig bindcheck` after every macOS link; corrupt slot fails it (T100). | no per-build check; published protobuf/xz osx exes clean (0 mismatches, 8 stub-ok; V). **corrected by libs 2026-12-11** | `-fvisibility=hidden` for flang on osx + `check-macho-weak-addend.py` tripwire + fold.f90 test (FP-38). | diverge (r: checker on every link; f: avoid weak defs + python tripwire; l: manual check) |
| ZT-091 | dylib exports | macOS | zig ignores the `=` form of `-exported_symbols_list`, rejects `-unexported_symbols_list`/`-hidden-l`/`-load_hidden` (T101, FP-19, flang open 7). Every dylib exports `___dso_handle` and `__mh_dylib_header` with **both** zigs (settled C-3; libs' "cf patches them out" was wrong); a dylib exporting `___dso_handle` breaks Apple ld's link of an archive's static initializer (FP-33). Executables export `___dso_handle` too (libs V). **corrected by libs 2026-12-11; settled C-3** | `macho-exports`: rebuild trie from the list, N_PEXT others, re-hash signature (T101). | n/a (no dylibs); planned `nm -gU` check (LZ-53) now answered by C-3. | `-fuse-ld=lld` dylib links routed to lld-zig's ld64.lld (zig-ld64-dylib.sh), which needs its own compiler_rt (FP-35) and SDK-version pinning (FP-36); export tripwire (FP-33); LLVM's lists ignored, over-export accepted (FP-19). | diverge (r: post-link Zig rewrite; f: another linker for libomp) |
| ZT-092 | codesign | macOS | zig signs only arm64 (adhoc, linker-signed); x86_64 unsigned; CrowdStrike killed unsigned/linker-signed and, 5 of 7 runs, codesign'd x86_64 rzig (T102; libs zreg-check). Any edit invalidates arm64 page hashes (T103). rattler-build's relink re-signs every Mach-O, and its built-in signer (arwen_codesign) wrote signatures macOS 26 rejects (llvm-config killed, 137) (FP-26). **corrected by libs 2026-12-11** | host `codesign --sign -` for rzig; page hashes rewritten by macho_exports (T102, T103). | recorded: arm64 linker-signed valid, x86_64 unsigned (libs open 10). | avoids re-signing: no relink on osx (FP-26). | diverge |
| ZT-093 | Mach-O relink by rattler-build | macOS (linux) | rattler-build relinks with install_name_tool (needs header slack, T57) and re-signs (FP-26); linux patchelf adds an unused RPATH (LZ-44). | `headerpad_max_install_names` (T57); install names, relative rpaths (T58, T59): relink allowed. | static exes, `binary_relocation: false` (LZ-44). | `binary_relocation: ${{ not osx }}` + `check-macho-relocatable.py` tripwire (FP-26). | diverge (r allows relink; l, f forbid it on osx) |
| ZT-094 | symbols newer than the floor | macOS (+linux) | link-only probes pass against zig's stubs for functions newer than the floor (weak `pipe2`, `strchrnul` in zig-glib _0, zig-libidn2 _1; jq `pow10`) (LZ-39, LZ-22; T105). | one-R check for two names; no generic check (T105). | recipe fixes + CI `macos-weak.py` (LZ-39). | minos tripwire (FP-14) and glibc ceiling tripwire (FP-5); weak imports not found | diverge (l: weak-import check; f: floor tripwires; r: none) |
| ZT-095 | `zig ar` on macOS | macOS | cf's macOS `zig ar` cannot create an archive (0.16-0.17.1; under Rosetta too, FP-32); ld64 wants BSD format (S7-F3). | zig-ar seeds `!<arch>\n`, pins darwin format (T128). | n/a on linux hosts; format asserted (LZ-45). | uses llvm-zig's llvm-ar/llvm-ranlib when present (FP-32). | diverge (r: seed; f: other ar) |
| ZT-096 | fd limit | macOS | zig's linker opens every input; default 256 (T106, FP-23). | `ulimit -n 4096` (T106). | n/a | `ulimit -n 65536` chain (FP-23). | same |
| ZT-097 | zig-glib proxy libintl | macOS | zig-glib's proxy `libintl.h` renames gettext's API; R crashed (OF14). | env's libintl.h first (T108). | deliberate, D196 (STUB_ONLY on macOS/Windows). **corrected by libs 2026-12-11** | n/a | one-only (interface item) |
| ZT-160 | SDK version in objects | macOS | CMake passes `-isysroot <host SDK>`; clang writes the host SDK version into LC_BUILD_VERSION (26.4 vs 15.5) (FP-28); ld64.lld recorded `xcrun --show-sdk-version` and libSystem.tbd version (FP-36). | host tools: `os_tag=.macos` (T18); packages with `-native.13.0` record the host SDK (I). | n/a (no SDK) | `-Xclang -target-sdk-version=$MACOSX_DEPLOYMENT_TARGET` (FP-28); `-platform_version` floor, zig's libSystem.tbd (FP-36). | one-only (f; r exposed for its own macOS release builds) |

### 7. Symbol export and hiding

| id | area | OSes | problem (best evidence) | r-zig (T) | libs (LZ) | flang (FP) | status |
|---|---|---|---|---|---|---|---|
| ZT-100 | static archive symbols re-exported | linux, macOS (Windows auto-export) | consumer shared objects export the static archives' globals; with `--exclude-libs` gone nothing hides them (b16 T9 finding 4; llvm-zig 0's ~2,300 MLIR exports, flang open 1). | version script of `local:` names (T110); macOS `--drop` (T111, oner2). | n/a (static only) | archives built hidden (FP-44); MLIR exports not hidden (flang open 1). | diverge (r: hide at the consumer's link; f: hide at the archive's compile) |
| ZT-101 | export lists for own libraries | all | lld auto-export / ELF default export everything (Rlapack 1,252 names) (T114); libomp must export its API while zig ignores export lists on macOS (FP-45). | version script / .def / macho-exports (T114). | n/a | `-fvisibility=default` for libomp + export tripwire (FP-45). | diverge (r: export lists; f: visibility) |
| ZT-102 | flang-rt runtime symbols | all | a Fortran .so linking flang-rt statically re-exported ~1,100-1,240 symbols (T115, FP-44). | archive by path once (T115, T151). | n/a | `-fvisibility=hidden`, static only, tripwire (FP-44). | same (r relies on f's hidden build) |

### 8. Debug info, stripping and reproducibility

| id | area | OSes | problem (best evidence) | r-zig (T) | libs (LZ) | flang (FP) | status |
|---|---|---|---|---|---|---|---|
| ZT-110 | zig's runtimes and start files carry DWARF | linux, macOS | zig builds libc++/libc++abi/libunwind/compiler_rt and glibc start files with DWARF naming its lib dir/cache (T79, LZ-17, FP-51); the Mach-O UUID hashes the N_OSO debug map (FP-27). | `-Wl,--strip-debug` on links with no `-g` and no debug input (linux = full strip; macOS = ld64 `-S`) (T119, T104); R `.strip=true` (T120). | `-s` on executable links with no `-g` after the last `-g0` (LZ-17); from zig-toolchain 0.4.0 _2 also on shared library links (`-shared`, `-dynamiclib`, `-bundle`; slice10 D313). | `-Wl,--strip-debug` on linux links, `-Wl,-S` on osx links, in the shim (FP-51, FP-27). | diverge (scope and spelling) |
| ZT-111 | Windows PDB / RSDS / timestamp | Windows | zig writes a .pdb for exe and dll **even at `-g0` and `-O2`** (about 980 KB); only `-s` suppresses it; 20 bytes differ per link (settled C-5b; FP-52; S8-F6). T84's "with debug info" understates it. **settled C-5** | R's binaries `.strip=true`; package DLLs `-s` from R CMD INSTALL (T84, T120). | `-s` on exe and `-shared` links unless `-g` (LZ-18). | `-s` on Windows link lines (FP-52). | diverge (l, f: wrapper rule; r: R's own build only) |
| ZT-112 | SOURCE_DATE_EPOCH | all | clang/lld-link read SDE; rattler-build sets it to the build start (13 DLLs differ in 3 bytes; netcdf `__DATE__`); a commit-time epoch moved with every docs commit (T85, T121, LZ-47, FP-55). The COFF stamp of a stripped (-s) PE depends on the link's -O (flang, upstream 0.17.1, x86_64-windows-gnu): no -O/-O0 = SDE if set, else wall clock; -O2 = content hash, SDE ignored. R's SHLIB link line carries no -O, which likely explains T85's SDE-stamped DLLs (I); stripped PE sections are equal across 1/4/12 CPUs (flang, omega, windows-gnu x86_64/aarch64, 2026-12-11), so the stamp is the only drift there. End-user package DLLs linked without -O get a wall-clock stamp unless rzig sets SDE. | commit time in CI (T121); package DLL stamps open (T85). | fixed `1700000000` in activation (LZ-47). | fixed per-release epoch in `build-alignment.json` (FP-55). | diverge |
| ZT-113 | COFF `.debug$S` object name | Windows | CodeView S_OBJNAME names the build dir or zig's cache temp path even at `-g0`; prefix maps do not reach it; zig rejects `-gno-codeview` (FP-53, LZ-30, T83). | **not passed** (T83). | `-Xclang -object-file-name=zig-libs.obj` (LZ-30). | `-Xclang -object-file-name=<-o basename>` (FP-53). | diverge |
| ZT-114 | file paths in objects | all | `__FILE__`, asserts and debug info record checkout, env, zig cache, lib dir (T118, FP-47); maps leak when a project embeds its CFLAGS (LZ-13). | prefix maps for R's own build (T118); **packages none**. | `-ffile-prefix-map=$SRC_DIR=.` in CFLAGS (LZ-11, LZ-13). | in the shim: SRC_DIR->/usr/src/<pkg>, PREFIX->/opt/prefix, BUILD_PREFIX->/opt/build-prefix, both slash spellings (FP-47). | diverge |
| ZT-115 | flang writes absolute source paths | all (Fortran) | flang makes the source path absolute; no prefix-map option (T124, FP-49, FP-50). | none (T124). | n/a | backport of llvm-project 2b36039c6d49 + recipe test (FP-49); unpatched: logical cwd only (FP-50). | one-only (f) |
| ZT-116 | zig cache timestamps | all | zig's Cache stores a too-new mtime as 0 (T122, T123). | content-keyed gate (T122, T123). | n/a | n/a | one-only (r) |
| ZT-117 | `__anon_N` in zig's Windows CRT | Windows | multi-threaded compiler_rt/zigc builds give CPU-count-dependent `__anon_N` names; cache key ignores `-j`; archive members named by cache path (FP-65). | n/a (ships no materialized CRT). | n/a for archives; cross-host linux/macOS exes identical (F12 V); Windows not compared. **corrected by libs 2026-12-11** | `-j1 -fstrip` in a private empty cache; bare member names (FP-65; changing). | one-only (f) |
| ZT-118 | reproducibility audits | all | payload identity across hosts/runs (T125, LZ-49, F12). | measured (T125). | measured (LZ-49, F12). | recipe tests + canonicalized double builds (FP-57). | same |
| ZT-119 | .conda metadata | all | rattler-build metadata not reproducible: tar mtimes, index.json time, about.json channels, rendered paths, `_placehold` padding, hash-map and solver order, host virtual packages (FP-57; libs open 3, D234); stale output index (FP-58). Lane (compat/channel.py, F79/P58): tar owner 0 + empty names + one time, fixed zip member times in the .conda, sorted JSON keys; zstd -19 on one thread gave equal bytes with libzstd 1.5.7 and 1.6.0 (148 packages) flang (2026-12-11, 2 MB and 96 MB tars): 1.5.7 == 1.6.0 at every worker count; bytes differ between workers=0 and workers>=1 (framing) but not across 1/4/8. Compatibility key: zstd level + workers=0 vs >=1 (+ pinned libzstd for future releases). flang canonicalize-conda.py uses nb_workers=4 (MT framing); lane channel.py uses one thread (workers=0): the shared tool must pick one mode (open, M-10). Repodata patches (flang 2026-12-12, CI 48815756463): conda-forge adds fields (license_family) to published records, so rendered_recipe.yaml's resolved: lists change even with --exclude-newer while payloads stay equal; proposed row: resolved: records reduced to identity fields, sha256 untouched, url dropped (flang: all 41 flang-rt-zig records have url == channel+subdir+/+fn), keep-list name, version, build, build_number, subdir, fn, channel (normalized by --map), sha256, md5, size; resolved: lists sorted by fn (unique per list); .why: "identity fields only; a different solver pick still differs"; agreed r+f 2026-12-12; r-zig exposed but masked (fresh solve). Open: a repodata snapshot to guard patch-driven pick drift. | not in the inventory | accepted; "follow r-zig" (D234). | `canonicalize-conda.py` + `rattler-index --force` (FP-57, FP-58). | one-only (f; r, l exposed) |
| ZT-120 | date macros in tools | all | `zip -v` date (T126). | `-U__DATE__` (T126). | via fixed SDE (LZ-47). | via fixed SDE (FP-55). | same in effect |
| ZT-161 | deterministic archives | macOS (all) | LLVM's ar/ranlib write real mtimes/uids on Darwin; `xcrun libtool -static` too (FP-30, FP-31). | zig-ar pins darwin format; determinism not recorded (T128). | archive members uid/gid/mtime 0 (LZ-49; linux hosts). | `zig-ar` adds `D`, `zig-ranlib -D`, `zig-libtool` shim (FP-30, FP-31). | one-only (f; r low: package archives are intermediate) |
| ZT-162 | git revision / host values in builds | all | version strings embed the checkout's git revision; host `ld -v`; llvm-config source/obj roots (FP-48, FP-29, FP-54). | n/a | n/a | per-project CMake options and seds (FP-48, FP-29, FP-54). | one-only (f, project-local) |
| ZT-163 | Windows CRLF in packaged files | Windows | runners check out with core.autocrlf=true; packaged recipe files differed by CRLF (FP-59). | hit in hosted CI 2026-09-19 (project memory; not in the inventory). | n/a (linux hosts) | `.gitattributes` eol=lf (FP-59). | same (r, f); l n/a |
| ZT-164 | build-env solve drift | all | build env solves drift between hosts/hours (libcurl 8.23 vs 8.24 in rendered_recipe) (FP-56). | not found | not found | `--exclude-newer` = release epoch (FP-56). | one-only (f; r, l exposed) |
| ZT-165 | rattler staging cache | all | rattler-build's staging `build_cache` key ignores recipe scripts (FP-60). | not found | not found | manual delete (FP-60; flang open 5). | open (all exposed where staging outputs are used) |

### 9. pkg-config, response files, caches, wrapper form

| id | area | OSes | problem (best evidence) | r-zig (T) | libs (LZ) | flang (FP) | status |
|---|---|---|---|---|---|---|---|
| ZT-130 | response files | all | rules must see words inside `@file`; zig 0.16's reader overran on a trailing comment (T134). | expands `@file` with zig's reader (T134, T91). | `@file` not parsed; rules skip it (LZ-56). | not found | diverge |
| ZT-131 | zig global cache | all | cf zig is dynamically linked to conda LLVM (T132); zig aborts AppDataDirUnavailable without a writable cache (FP-74); a shared cache deadlocked under ~40 parallel `zig cc` (S7-F18). | caches keyed by zig binary + LLVM libs cksum (T132); rzig's own cache in XDG/LOCALAPPDATA (T141). | local: per build under SRC_DIR; CI: one per (subdir, env) job, recipes in turn (LZ-57, LZ-58). **corrected by libs 2026-12-11** | `$SRC_DIR/.zig-global-cache` per build (FP-74). | diverge (r: keyed shared; l, f: per build) |
| ZT-166 | first compile inside CMake detection | linux | the first compile for a new target builds zig's libc++/glibc stubs; inside CMake's feature detection this twice corrupted CMakeCXXCompiler.cmake (FP-75). | not found | not found | pre-warm compile+link before CMake (FP-75). | one-only (f; r, l plausibly exposed, low) |
| ZT-132 | zig lib dir discovery | all | ZIG_LIB_DIR vs wheel vs conda layout (T142). | zigLibDir (T142). | none (libs open 8) | mirror path, conda only (FP-39) | one-only (r) |
| ZT-133 | `zig fetch` cache poisoning | all | `zig fetch <url>` outside a build poisons the cache (T144). | never with the project cache (T144). | n/a | n/a | one-only (r) |
| ZT-134 | wrapper form | all | one compiler front per tool per OS; CMake and MinGW's driver need a real .exe per tool on Windows (FP-9). | rzig: Zig multi-call binary on every OS (T149). | zig-toolchain: Zig multi-call binary `<triple>-<tool>` (LZ-60). | sh heredoc shims on unix (FP-8); `zig-shim.zig` multi-call on Windows (FP-9). | diverge (f has two implementations: sh on unix, Zig on Windows) |
| ZT-135 | .pc relocation and closure | all | absolute prefixes and `.private` fields in .pc; bare `-l` needs a closure (LZ-54, T117). | closure at link time (T117); `*-config` shims (T139). | close-pc, PKG_CONFIG_LIBDIR (LZ-54, LZ-55). | n/a | diverge (complementary) |
| ZT-136 | build-system integration | all | CMake/meson/autotools must find the wrappers, not host tools (LZ-61..LZ-63). | n/a | toolchain files, fences (LZ-61..LZ-63). | explicit CMake compilers (FP-12, FP-16). | one-only per repo (no shared rule needed) |
| ZT-167 | Windows Defender | Windows CI | Defender real-time scanning halves build throughput (LZ-59, FP-84). | not found | exclusions (LZ-59). | exclusions incl. zig.exe, clang.exe, lld-link.exe (FP-84). | same (l, f); r unknown |
| ZT-168 | parallel jobs and memory | all | flang TUs need 2-4 GB; flang-rt at -j CPU_COUNT hung a 24 GB VM (FP-80, FP-81). | n/a | n/a | jobs by free memory (FP-80, FP-81). | one-only (f, project-local) |

### 10. Publishing (not zig, listed because all three publish)

| id | area | OSes | problem | r-zig | libs | flang | status |
|---|---|---|---|---|---|---|---|
| ZT-169 | cross-built publish | all | `pixi publish` panics on cross builds and shipped wrong stdlib floors (FP-83). | not found | not found | standalone rattler-build + floor tripwire (FP-83). | one-only (f) |

### 11. Project-local items (no cross-repo counterpart; listed so every id maps)

| id | items | status |
|---|---|---|
| ZT-140 | r-zig R-specific design: T58, T59, T60, T61, T64, T65, T76, T89, T90, T93, T94, T109, T112, T135, T136, T137, T138, T140, T145, T146, T150, T152, T153, T154, T156; pointer rows T99, T129, T130, T131. | one-only (r) |
| ZT-141 | r-zig link objects in Zig, std/std.Build API: T62, T63, T147. | one-only (r) |
| ZT-142 | libs project-specific: LZ-14, LZ-42, LZ-64, LZ-65. | one-only (l) |
| ZT-170 | flang project-specific: FP-4 (logf128 off), FP-29, FP-34, FP-35, FP-36 (libomp via ld64.lld), FP-42, FP-43, FP-45, FP-46, FP-48, FP-54, FP-62..FP-64 (CRT stand-ins), FP-66, FP-67 (MASM via llvm-ml64), FP-68, FP-73, FP-77..FP-79, FP-82. | one-only (f) |
| ZT-143 | shared policy: T148 (reports upstream written by a person), T155 (`zig ast-check`), flang open 6. | same (policy) |
| ZT-171 | retired on the up path: FP-17 (quote stripping, conda wrapper), FP-69, FP-70 (see ZT-039/040), FP-71, FP-72 (ZT-159), T31 (ZT-033). | history |
| ZT-172 | r-zig's `--exclude-libs` record T33/T131 and flang's comments (FP-13, flang open 1) state the refuted "cf drops it": records to fix (settled C-1). | history |

FP mapping check: FP-1 ZT-004/005; 2 ZT-001; 3 ZT-003/150; 4 ZT-150/170; 5 ZT-003/150/094;
6 ZT-072/070; 7 ZT-071/070; 8 ZT-134; 9 ZT-134; 10 ZT-011; 11 ZT-013/054; 12 ZT-151;
13 ZT-030/172; 14 ZT-003/094; 15 ZT-152; 16 ZT-153; 17 ZT-152/171; 18 ZT-152/055; 19 ZT-154/091;
20-22 ZT-154; 23 ZT-096; 24 ZT-002; 25 ZT-155; 26 ZT-092/093; 27 ZT-110; 28 ZT-160/002;
29 ZT-162/170; 30-31 ZT-161; 32 ZT-095/054; 33 ZT-091; 34-36 ZT-091/170/160; 37 ZT-002;
38 ZT-090; 39 ZT-060; 40 ZT-156; 41 ZT-157/060/061; 42 ZT-061/064/170; 43 ZT-063/170;
44 ZT-100/102; 45 ZT-101/170; 46 ZT-077/170; 47 ZT-114; 48 ZT-162; 49-50 ZT-115;
51 ZT-110/054; 52 ZT-111; 53 ZT-113; 54 ZT-162; 55 ZT-112/120; 56 ZT-164; 57-58 ZT-119/118;
59 ZT-163; 60 ZT-165; 61-64 ZT-158/044/170; 65 ZT-117; 66-67 ZT-049/170; 68 ZT-023/170;
69 ZT-040; 70 ZT-039; 71-72 ZT-159; 73 ZT-040/170; 74 ZT-131; 75 ZT-166; 76 ZT-073;
77-79 ZT-010/009; 80-81 ZT-168; 82 ZT-170; 83 ZT-169; 84 ZT-167.
flang open 1 ZT-030/100/172; 2 ZT-060; 3 ZT-115; 4 ZT-119; 5 ZT-165; 6 ZT-143; 7 ZT-091/154.

## Divergences to decide (three repos)

Ordered by importance; items in one group can be decided together. Each option
names the repo whose current solution it is. Rules: up is the reference, cf quirks
get small removable workarounds, no zig patches, equal behaviour across OSes.

### G1. One wrapper core (decides how every other rule is shipped)

**D-1 (ZT-134, and every wrapper-rule row below).** Three repos implement the same
rules three times (r: rzig in Zig; l: zig-toolchain in Zig, with copies of rzig's
code at f951022; f: sh heredocs on unix, `zig-shim.zig` on Windows). Every
divergence in G3-G5 is a drift between copies.
- a. One shared Zig module of compiler-driver rules (flag rewrites, drops,
  defaults), vendored by each repo's multi-call binary; each repo keeps its own
  project rules (r's R rules, f's CMake bits). (new; built from r's rzig + l's flags.zig)
- b. Each repo keeps its wrapper; a shared test table (input words -> expected zig
  argv, per OS) that all three run in CI. (new; l's tcr tests and r's unit tests are the seed)
- c. Status quo with occasional copying (l today; f's sh shims).
- **Rec.: b now, a later.** A shared test table enforces equal behaviour across
  repos and OSes without a code merge; it also shows each drift as a failing row.
  f's unix sh shims should move to its Zig shim (one implementation per repo, same on every OS).

**D-2 (ZT-031, ZT-032, ZT-154, ZT-030).** Linker arguments zig rejects.
- a. One shared table of "rewrite / drop / fail" decisions per argument, applied
  in every wrapper on every OS (r's linker_args.zig is the largest table).
- b. Per-project CMake edits (f's seds for `-sectcreate`, `-flat_namespace`, ...).
- **Rec.: a**, as part of D-1. Default: rewrite what has a zig meaning (`-Wl,-L`,
  `-Wl,-l`, comma form of `-exported_symbols_list` to the `=` form), drop what a
  successful link does not need (muldefs, auto-import, `--exclude-libs`,
  `-sectcreate`), fail on what changes the meaning (`-flat_namespace`?) with a
  message. Each drop logged under the trace switch.

### G2. Windows link compatibility between the zigs and the CRT

**D-3 (ZT-070) D244 setjmp.**
- a. A narrow workaround so up-compiled objects link with cf zig (l's D244 c),
  as a link object that only acts when the linking zig is cf (detected by its
  setjmp.h), a no-op with up.
- b. Never mix: every artifact compiled and linked by one zig (f's rule, FP-7).
  Leaves conda users' rzig (cf zig) unable to link up-built objects.
- c. Keep l publishing with cf zig (status quo).
- **Rec.: a, written once (in rzig, which is the linker in users' hands), shared
  with l**; then l can switch to up (D194). Measure first whether any R-shipped
  object already references `__imp__setjmp`.

**D-4 (ZT-039, ZT-040) win-arm64 `__C_specific_handler` and `wcstold`.** flang
retired both on zig 0.17 (FP-69, FP-70).
- a. Verify with one check (zig 0.17.1's arm64 kernel32 import list and aarch64
  CRT for `wcstold`), then nothing (f's current state).
- b. Shared one-symbol `libcompat_arm64.a` (f's retired fix) in every win-arm64 link.
- c. r stops adding `-lkernel32` (T41).
- **Rec.: a** (fewest workarounds); c only if the check shows the name still listed.

**D-5 (ZT-041, ZT-042) Windows system libraries.**
- a. r's rename `-lsynchronization` -> `-lapi-ms-win-core-synch-l1-2-0` in every
  wrapper (works with both zigs; up lacks the .def, so it is a zig gap, not a cf quirk).
- b. l writes the api-set name into its .pc files.
- **Rec.: a** (one rule covers every .pc and Makevars); b optional.

### G3. Debug info, stripping and Windows PDB (decide together)

**D-6 (ZT-013) default `-g0`.** zig emits DWARF at -O2 unless `-g0` (settled extra).
- a. Wrapper rule: `-g0` unless the caller passes any `-g*` (r).
- b. `-g0` in CFLAGS/CXXFLAGS (l, with ASMFLAGS; f).
- **Rec.: a.** CFLAGS miss assemblers and build systems that ignore them (l needed
  ASMFLAGS); the wrapper is the same on every OS.

**D-7 (ZT-110, ZT-111) strip.** zig writes a .pdb even at `-g0` (C-5b).
- a. Strip on links with no `-g` and no debug-info input: `-Wl,--strip-debug` on
  ELF/Mach-O (zig reads it as ld64 `-S` on macOS), `-s` on COFF (r's condition,
  f's spellings).
- b. `-s` on executable links and Windows DLL links only (l).
- c. Shim spellings without the input check (f).
- **Rec.: a** in all three; with `-s` on every Windows link, adopt r's
  `/OPT:NOICF` (ZT-047) too.

### G4. Reproducibility (decide together)

**D-8 (ZT-113) COFF object name.**
- a. `-object-file-name=<-o basename>` (f).
- b. fixed `zig-libs.obj` (l).
- c. nothing (r).
- **Rec.: a** in all three (path-free and still useful in a debugger).

**D-9 (ZT-114) prefix maps.**
- a. Wrapper maps for toolchain-owned paths (env/PREFIX, BUILD_PREFIX, zig lib dir,
  zig cache) plus the source dir, both slash spellings (f, extended with r's zig paths).
- b. Map in CFLAGS (l).
- c. R's own build only (r).
- **Rec.: a**; wrapper-side maps do not leak into embedded CFLAGS (LZ-13).

**D-10 (ZT-112) SOURCE_DATE_EPOCH.**
- a. Fixed per-release value in an alignment file (f).
- b. Fixed constant (l).
- c. Commit time (r).
- **Rec.: a** (stable across docs commits, changes with a release); never
  rattler-build's build-start value. Closes T85.

**D-11 (ZT-119, ZT-164, ZT-165) .conda metadata, solve drift, staging cache.**
- a. Share f's `canonicalize-conda.py`, `--exclude-newer` and a scripted
  build_cache delete (f).
- b. Accept (l, r today).
- **Rec.: a** for releases.

**D-12 (ZT-160, ZT-161) macOS SDK version and deterministic archives.**
- a. f's `-Xclang -target-sdk-version=<floor>` and `ar D`/`ranlib -D` in every
  macOS wrapper. b. Nothing (r, l).
- **Rec.: a** in r for its macOS release builds (l has no SDK).

### G5. macOS Mach-O integrity

**D-13 (ZT-090) bind addend.**
- a. One shared Zig bindcheck run after every macOS link (r's bindcheck.zig as a
  library/subcommand); l's rec too.
- b. f's approach: avoid weak definitions (`-fvisibility=hidden`) plus a Python tripwire.
- c. Manual check on rebuild (l today).
- **Rec.: a** in all three (f keeps b as defence in depth).

**D-14 (ZT-091) `___dso_handle` / `__mh_dylib_header` exports** (both zigs, C-3).
- a. r's `macho-exports` (post-link Zig rewrite of the export trie, honours
  export lists) as a shared tool.
- b. f's ld64.lld route for affected dylibs (needs its own compiler_rt and SDK pinning).
- c. Accept (l: no dylibs).
- **Rec.: a**; it also gives f working export lists (flang open 7) without a second linker.

**D-15 (ZT-092, ZT-093) relink and signing.**
- a. `binary_relocation: false` on osx + relative rpaths + relocatability
  tripwire (f, l); ad-hoc sign both arches with a shared Zig signer when r's
  N15-6 tool lands (l's rec).
- b. Allow rattler-build's relink (r: headerpad) and its signer.
- **Rec.: a** (rattler's arwen signatures were rejected by macOS 26, FP-26); r
  checks whether any osx recipe output relies on relinking.

**D-16 (ZT-095) cf `zig ar` on macOS.**
- a. r's seed + darwin format in zig-ar (small, removable, cf-only).
- b. f's: use llvm-zig's llvm-ar.
- **Rec.: a** where the repo has no llvm-ar of its own; f keeps b.

**D-17 (ZT-094) symbols newer than the floor.**
- a. Shared Zig check of weak imports and minos/glibc ceiling (l's macos-weak.py +
  f's tripwires, rewritten once).
- b. Each keeps its own (l CI step, f tripwires, r none).
- **Rec.: a**, run by r after macOS package links (warning) and in l/f package tests.

**D-18 (ZT-002) target spelling and SDK.**
- a. Deliberate difference: r uses the host SDK (frameworks for packages), l and f
  use zig's darwin libc with explicit `-macos.<floor>`; record in CONTRACT.
- b. f makes its `-isysroot` explicit (or drops it) so its result is host-independent.
- **Rec.: a + b.**

### G6. conda-forge zig quirks (decide together)

**D-19 (ZT-060) shared libc++** (settled C-2: darwin targets, macOS-host cf zig,
`ZIG_LIBCXX` exactly `shared`; the patch probes `-L` dirs and `../../lib`).
- a. Unset `ZIG_LIBCXX` in the environment of every zig child process (l's fix,
  moved from tests into each wrapper); a no-op with up and on linux; delete the
  ZIG_LIB_DIR mirrors (r, f).
- b. Keep the mirrors (r, f): they defeat only the `../../lib` probe; with
  `ZIG_LIBCXX=shared` and an env `-L`, a shared libc++ can still be chosen.
- c. a plus the load-dependency allowlist tripwire (f's FP-41) as the proof.
- **Rec.: c.** Smaller than the mirror, covers both probes, removable when cf
  drops the patch; verify once on a macOS host (the macOS behaviour is from the
  patch source).

**D-20 (ZT-071, ZT-072, ZT-073) release zig, pin, provenance.**
- a. All three release with up zig (r, f), pinned by archive sha256 (l, f); r's
  wheel is the same binary (C-6). Each package records zig source/version/sha
  (f's build-info) and each build checks it (l's which-zig).
- b. l keeps cf zig for releases.
- **Rec.: a**, after D-3.

**D-21 (ZT-156) cf zig run-exports.**
- a. `ignore_run_exports` of libcxx/libstdcxx/libgcc wherever cf zig is a build
  dependency (f). b. Nothing.
- **Rec.: a** where applicable (r and l to check their recipes).

### G7. Compile flags parity (mechanical once D-1 exists)

**D-22 (ZT-005, ZT-006) `-march=native`, `-mtune`.**
- a. Drop every `-mtune=` and every `=native` (union of r and l).
- b. r: drop `-mtune`, keep `-march=native`. c. l: drop only `=native`. f: skip
  baseline when the caller names a CPU.
- **Rec.: a** (zig misreads every `-mtune`; native breaks other hosts).

**D-23 (ZT-008, ZT-014, ZT-015, ZT-012) `-Xarch_`, `-S`/`-E`, date-time.** Mechanical:
l's `-Xarch_` rule, r's `-S` rule, l's `-E` rule, `-Wno-error=date-time` in all three.

**D-24 (ZT-130) response files.** Mechanical: expand `@file` (r's response.zig) in
every wrapper so rules apply inside it.

**D-25 (ZT-063, ZT-062, ZT-135) C++ runtime spellings.** Mechanical: r's C-driver
`-lc++` rule on every OS; l's .pc rules stay.

### G8. Caches and build environment

**D-26 (ZT-131, ZT-166) zig caches.**
- a. Per-build private caches in recipe builds (l, f) + r's keyed shared cache for
  end users; pre-warm before CMake (f).
- b. One shared cache per zig identity everywhere (r).
- **Rec.: a**; r checks whether parallel `R CMD INSTALL` hits the deadlock (S7-F18).

**D-27 (ZT-009, ZT-010, ZT-101, ZT-100, ZT-048, ZT-054, ZT-022, ZT-049, ZT-157)
recorded differences.** No change proposed: different products (R packages vs
static archives vs a compiler). Record in CONTRACT.md; revisit ZT-157 (f's
allowlist) as a shared check.

## Decision menus

One entry per decision that needs a user. Recommended option marked *. Mechanical
items (D-23, D-24, D-25, D-27) and D-12/D-16 (single-repo follow-ups) are not listed.

**M-1 (D-1) Wrapper core.** a * shared test table (input words -> zig argv, per OS)
run by all three now, shared Zig module later; b shared Zig module now; c keep
separate copies.

**M-2 (D-2) Linker args zig rejects.** a * one shared rewrite/drop/fail table in
every wrapper; b per-project build edits (flang's seds); c keep per-repo lists.

**M-3 (D-3) D244 setjmp.** a * one cf-only link-time shim, in rzig and shared with
libs, then libs moves to upstream zig; b never mix zigs (flang's rule), conda
users' rzig may fail on up-built objects; c libs keeps publishing with cf zig.

**M-4 (D-4) win-arm64 kernel32/wcstold.** a * verify on zig 0.17.1, then no
workaround; b shared `libcompat_arm64.a` in every win-arm64 link; c rzig stops
adding `-lkernel32`.

**M-5 (D-5) `-lsynchronization`.** a * wrapper rename to the api set in all
three; b libs rewrites its .pc; c both.

**M-6 (D-6, D-7) debug info and stripping.** a * wrapper `-g0` + strip on
no-`-g` links (ELF/Mach-O `--strip-debug`, COFF `-s`) + NOICF, in all three;
b CFLAGS `-g0` + `-s` on executables/Windows DLLs only (libs); c each repo as is.

**M-7 (D-8) COFF object name.** a * `<-o basename>` (flang); b fixed name (libs);
c nothing (rzig).

**M-8 (D-9) prefix maps.** a * wrapper maps for env, build prefix, zig lib dir,
zig cache and source dir (flang's, extended); b CFLAGS map (libs); c R's own build
only (rzig).

**M-9 (D-10) SOURCE_DATE_EPOCH.** a * fixed per-release value (flang); b fixed
constant (libs); c commit time (rzig).

**M-10 (D-11) .conda canonicalization.** a * share flang's canonicalize-conda.py,
`--exclude-newer`, scripted build_cache delete; b accept per repo.

**M-11 (D-13) bind addend.** a * shared Zig bindcheck after every macOS link in
all three; b visibility + Python tripwire (flang); c manual check on rebuild.

**M-12 (D-14) dylib exports.** a * rzig's macho-exports as a shared tool; b
flang's ld64.lld route; c accept.

**M-13 (D-15) relink and signing.** a * no relink on osx + relative rpaths +
tripwire in all three, shared Zig ad-hoc signer when N15-6 lands (or on a
quarantine report); b allow rattler-build relink and its signer.

**M-14 (D-17) symbols newer than the floor.** a * one shared Zig check (weak
imports, minos, glibc ceiling); b each repo's own checks.

**M-15 (D-18) macOS target and SDK.** a * record the deliberate difference and
make flang's sysroot explicit; b move rzig to zig's darwin libc (loses frameworks);
c leave as is.

**M-16 (D-19) cf shared libc++.** a unset `ZIG_LIBCXX` in every wrapper, delete
the mirrors; b keep the mirrors; c * a plus the load-dependency allowlist tripwire.

**M-17 (D-20) release zig.** a * upstream zig for all three releases, pinned by
sha256, provenance file in every package (after M-3); b libs keeps cf zig.

**M-18 (D-21) cf run-exports.** a * `ignore_run_exports` wherever cf zig is a
build dependency; b nothing.

**M-19 (D-22) CPU flags.** a * drop every `-mtune=` and every `=native`; b drop
`-mtune` only (rzig); c drop `=native` only (libs).

**M-20 (D-26) zig caches.** a * per-build private caches in recipe builds, keyed
shared cache for end users, pre-warm before CMake; b one shared cache per zig
identity everywhere.

## Users' answers

Menus M-1..M-20 and S-1..S-4 (S-*: libs' combined shared-pieces menu).

| repo | M-1..M-20 | S-1..S-4 | conditions |
|---|---|---|---|
| r-zig-pixi | all * (M-16 c); M-10 modified: shared tool in Zig and in the zig build tools where possible | all a (2026-12-11) | adopts at its next release |
| libs-zig-pixi | identical to r-zig (libs D246) | all a (libs D247) | - |
| flang-pixi | all * (2026-12-11), M-16 c | all a (2026-12-11) | M-1 b: adopts the shared module at the release after its current one, only if package bytes are equal or each difference is explained. M-10: a Zig tool linking libzstd; canonicalize-conda.py stays until the tool reproduces flang's 15 package hashes byte for byte; zstd mode (workers=0 vs >=1, ZT-119) decided with the tool, flang recommends >=1. M-12 a: libomp stays on ld64.lld until macho-exports gives the same export list. |

Agreed by all three: new small repo (S-1 a), checked-in copy of a
tagged release with a CI sha check (S-2 a), split by seed (S-3 a),
setjmp shim first (S-4 a). Open: the repo's name and creation (users).

## Contradictions (facts about zig that differed between records)

All of C-1..C-7 were settled on omega 2026-12-11 (`contradictions-settled.md`,
scripts and output in `b17/sync/checks/`). Cross-targeted from linux; no macOS or
Windows host ran anything.

| id | topic | answer | who was right | rows changed |
|---|---|---|---|---|
| C-1 | `--exclude-libs` | every zig rejects it: up and cf 0.17.1 (two builds), cf 0.17.0 _6, direct and via conda's `$ZIG_CC`, 3 spellings x 3 targets, rc 1. | libs tc4 F1, r b16 T9-F6, ziglibs.zig:289. flang's "cf drops it" refuted (the llvm-zig 0 exports came from elsewhere; MLIR's probe likely, untested). | ZT-030, ZT-100, ZT-172, D-2, M-2 |
| C-2 | cf shared libc++ trigger | only darwin targets, only the macOS-host cf binary, only `ZIG_LIBCXX` exactly `shared` (activation sets it under CONDA_BUILD); probes `-L` dirs and `<zig lib>/../../lib`. linux-64 cf: never. Extra: conda `$ZIG_CXX` without `-target` links libstdc++. | libs LZ-25, r DEC:726-731. r T66 and flang FP-39 trigger wrong for 0.17.x. | ZT-060, ZT-151, D-19, M-16 |
| C-3 | dylib `___dso_handle` / `__mh_dylib_header` | both zigs export both; no cf patch mentions them. | r T101. libs LZ-53 / S7-F28 wrong. | ZT-091, D-14 |
| C-4 | `-Werror=date-time` | zig adds it at -O1/-O2/-O3/-Os/-Oz. | r T8. libs LZ-03 wrong (corrected). | ZT-012 |
| C-5 | UBSan; Windows .pdb | UBSan only at no -O / -O0; .pdb for exe and dll even at -g0 and -O2, only `-s` stops it. | libs LZ-02 (precise) and LZ-18. r T84 understates. | ZT-011, ZT-111, D-7 |
| C-6 | PyPI wheel vs archive | same binary on 4 platforms; wheel lacks 2 files. | both. r's fetch-zig.sh note slightly off. | ZT-072, rule 1 |
| C-7 | PIC on linux | glibc targets: forced PIC (`-fno-PIC` refused); musl/none: static. | r safe; libs' failure was gmp asm. | ZT-021 |
| C-8 | gdal osx `tif_pixarlog.c.o` 4 bytes apart between zigs | **open** (libs S8-F21, libs open 6/12). Check: compile that file alone for `aarch64-macos.13.0` with both zigs and the recipe's flags, `cmp -l`, then `llvm-objdump -d --reloc` around the offsets. | n/a | ZT-071 |

Extra (settled file): zig cc emits debug info at -O2 unless `-g0` (ZT-013, D-6).

Cheap check still to run (not in the settled file): whether zig 0.17.1's
aarch64 MinGW kernel32 import list still names `__C_specific_handler` and whether
its aarch64 CRT provides `wcstold` (ZT-039/040, M-4): `grep -rn
__C_specific_handler <zig lib>/libc/mingw/lib*/kernel32.def*` and the same for
`wcstold` under `<zig lib>/libc/mingw`.

## After v3

### v3 items settled later

- S-1 (the open repo name in "Users' answers"): luciorq/zig-toolchain-core,
  created 2026-12-11 (libs slice8 D247). S-2 for libs: the checked-in copy
  (slice8 D248) was replaced by the v0.6.1 tag tarball, named by url and zig
  hash in toolchain/build.zig.zon; toolchain/vendor/ was removed (slice11
  D333).
- M-3, M-17: libs publishes with upstream zig, the ziglang.org 0.17.1
  archive (slice8 D242, D250; .github/scripts/fetch-zig.sh); conda-forge
  zig is the gated conda-forge-zig leg. "l = cf" in "Shorthand" and the
  "libs keeps cf zig" options above are v3 state.
- M-4's check (gamma 2026-12-24, files read, no link run): upstream zig
  0.17.1 has no libc/mingw/libarm64/; lib-common/kernel32.def.in lists
  `__C_specific_handler` only as `F_X64` and `F_ARM32`, which
  def-include/func.def.in leaves empty for `__aarch64__`;
  lib-common/ucrtbase-common.def.in has `F_LD64(wcstold)`, kept where long
  double is double (aarch64-windows). conda-forge's zig 0.17.1 adds
  libarm64/kernel32.def without `__C_specific_handler` and
  libarm64/ucrtbase.def with `wcstold`. M-4 a holds: no workaround (as
  FP-69, FP-70); ZT-039 is history.
- C-8 stays open: no slice9-slice12 record runs its check.
- `contradictions-settled.md` and `b17/sync/checks/` ("Contradictions")
  are r-zig-pixi working notes, in no repository.

### libs cells out of date

The libs cells of these v3 rows describe libs on 2026-12-11. What libs
does now (since zig-toolchain 0.3.0, slice8 D248-D250 and D256, unless
a later build is named):

| row | libs now |
|---|---|
| ZT-006 | every `-mtune=` dropped (M-19) |
| ZT-015 | `-E` with `-c` preprocesses: core v0.3.1, zig-toolchain 0.3.0 _1 (slice8 D266, D-23) |
| ZT-036 | libs ships linux shared libraries (zig-onetbb); core's dso_fini object first on every linux-gnu `-shared` link: core's v0.6.0 tree, zig-toolchain 0.4.0 _3 (slice10 D323) |
| ZT-042 | core's lib_words: `-lsynchronization` as `-lapi-ms-win-core-synch-l1-2-0` on Windows links (M-5, slice8 D255) |
| ZT-047 | core's link rules: `/OPT:NOICF` on Windows image links (M-6, D249) |
| ZT-060 | zig runs without `ZIG_LIBCXX` from every wrapper (M-16) |
| ZT-070 | core's setjmp shim on every x86_64-windows-gnu executable and DLL link, either zig (M-3, D248 b) |
| ZT-071 | upstream zig is the release zig; the conda-forge-zig leg is gated and never published (M-17 a, D250) |
| ZT-072 | ziglang.org archive, sha256 pinned in .github/scripts/fetch-zig.sh (D242) |
| ZT-113 | `-Xclang -object-file-name=<object basename>` (M-7) |

### zig-toolchain-core releases

What each release added (its commits; `git log <prev>..<tag>` in
zig-toolchain-core). E-1, M-21 and M-22 are core rule groups named after
v3 (core README); this file has no menu for them. The release each
repository uses is in its own records (libs: toolchain/build.zig.zon,
url and hash, slice11 D333).

| release | added |
|---|---|
| v0.1.0 | setjmp link shim for x86_64-windows-gnu (M-3), the shared test-table format, tools/tree-hash.zig, CI |
| v0.2.0 | `rewrite` entry point with `facts` and `env`; linker rule group (M-2, M2-001..075); debug_info (`Facts.debug_inputs`); link rules strip, NOICF, -Brepro (M-6, D-10) |
| v0.3.0 | -l words and Windows library names (M-5); --exclude-libs dropped inside -Wl and -Xlinker (M2-101..111); canonicalize-conda (M-10); check-macho-relocatable reference tool (M-13) |
| v0.3.1 | -E wins over -c (D-23); canonicalize-conda sorts dependency lists |
| v0.3.2 | CI runners only |
| v0.3.3 | address_space: ASLR off for zig on linux hosts when SOURCE_DATE_EPOCH is set |
| v0.4.0 | Emscripten targets (E-1), the target table `targets`, `Result.run` |
| v0.5.0 | query words (M-21, `query_words`) |
| v0.5.1 | no strip word on a query (M-6 with M-21; ZT-176) |
| v0.6.0 | rust_words with nativeStaticLibs (M-22); the dso_fini shim (src/shim/dso_fini.zig: a .fini_array entry calling weak __cxa_finalize, so a linux shared library runs its C++ destructors at dlclose; libs slice10 D323) |
| v0.6.1 | build.zig.zon names the release version (0.6.1; earlier tags said 0.0.0), so a consumer names it by url and hash; code as v0.6.0 |

v0.5.0: tag object 12957540a539, commit
fc314ad045a9102e77c82083f11a43f7e7021d51, tree hash
ded01b15a334a167177a025f46a5968182f56915635dcc32cd23f753f8747fec
(tools/tree-hash.zig). v0.5.1: tag object 2db0cb9, commit
5e96d497ae653da1f39325c7daf695f577db2526 (merge of PR #14), tree hash
9f02140d3600cd87618300f1d4803b4044d5def2c2890f8423cc8f982925f231. v0.6.0: tag object
30ec9f4, commit 502383693c1e11bc6581a2304bd8d92a0a8b6570, tree hash
4e8141e8964a548b4754d753fd2e9a8cb1fe2d4b64f9c64d1be8554d9bb493e3.
v0.6.1: tag object 0b07b02, commit
9fa9c69705125c02ae9ef7ea01f2a8fa6e083a42, tag tarball
https://github.com/luciorq/zig-toolchain-core/archive/refs/tags/v0.6.1.tar.gz
(sha256 c962cc7f08c01129f5d3e06dd52e43d6862aa029bbf749b3d05909f2631e3b1b),
zig hash zig_toolchain_core-0.6.1-VtKvXSwcBwCczrLInEBDEvLP_n18f-zOej8zTRn5GFXN.

### Rows added after v3

| id | area | OSes | problem (best evidence) | r-zig | libs | flang | status |
|---|---|---|---|---|---|---|---|
| ZT-175 | compiler queries on a glibc floor (rule group M-21) | linux | A command with no input file that only asks the compiler (`-dumpversion`, `-dumpmachine`, `-v`, `-###`, `-print-*`) goes to clang's driver with the target as given; clang prints its answer, then rejects `.2.17` ("version '.2.17' in target triple ... is invalid") and exits 1. A configure step that tests the exit status takes the compiler as broken. Both zigs 0.17.1, x86_64 and aarch64, cc and c++ (r-zig W19-PROBE 2026-12-18; libs slice10 S10-F14, OpenBLAS's `$(CC) -dumpversion`). `--version` exits 0 with the floor. | core v0.5.0 `query_words.target` (build 19) | core v0.5.1 `query_words.target` (slice10 D306) | exposed (linux floor per package) | same (r, l) |
| ZT-176 | queries and the strip rule (M-6) | linux, macOS | A wrapper that reads the input objects for debug info (core `debug_info.anyInput`) finds none in a query and gives `debug_inputs` false; the strip rule then adds `-Wl,--strip-debug`, which clang counts as an input: `cc -v` runs a link (crt1.o, "undefined reference to main", exit 1) and `-###` prints a link command instead of the query's; the other query words are not affected. Both zigs 0.17.1, x86_64-linux-gnu and aarch64-macos.13.0 (libs slice10 S10-F18, 2026-12-19). | core v0.5.1 | core v0.5.1 (slice10 D306) | core | same: core v0.5.1 (`link_rules.stripWanted` false for a query; table rows M6-044..M6-047) |
| ZT-177 | Mach-O `.subsections_via_symbols` with `.L` labels | macOS x86_64 | Assembly that sets `.subsections_via_symbols` and names its labels `.L<n>` (assembler-local on ELF; on Mach-O only `L<n>` is) gets one block per label; zig's Mach-O linker removes the blocks no relocation reaches in every executable link, so code reached by fall-through is cut after the first `.L` label (int3 filler). OpenBLAS's x86_64 kernels on Darwin: the static smoke traps in dgemm_beta (libs slice10 S10-F17, run 50406393136). A `-r` merge before a dylib link keeps the code. | not met (R loads OpenBLAS's dylib) | zig-openblas patch 0004: no `.subsections_via_symbols` in common_x86_64.h's Darwin EPILOGUE (D305) | exposed (any x86_64 Mach-O assembly in this form) | one-only (l); a scan of every libs macOS archive found one other object in this form (zig-libgcrypt's rijndael-aesni.o), intact because its labels are jump targets (libs S10-F22) |
| ZT-COINOR-1 (slice13, id to be assigned) | C++ driver with a `.c` input | all | `zig c++` (the `<triple>-c++` wrapper) compiles a `.c` file as C, where clang++ and g++ compile it as C++: SYMPHONY 5.6.19's src/Makefile.am sets CC = $(CXX), and its master.c then failed "error: invalid argument '-std=c++14' not allowed with 'C'" (libs slice13 COINOR-F4, linux-64, upstream zig 0.17.1). | not met | recipe-level: zig-symphony `make CC="$CXX -x c++"` (COINOR-D10) | not met | open (core candidate: in C++ mode, a `.c` input gets `-x c++`, as clang++) |
| ZT-COINOR-2 (slice13, id to be assigned) | `-Wl,-bind_at_load` | macOS | zig's Mach-O link rejects `-bind_at_load` ("error: unsupported linker arg: -bind_at_load"), which ld64 accepts as a deprecated no-op and libtool 1.5.x (every COIN-OR 2.11-era configure) adds to each darwin C++ program link: Clp's clp program, osx-arm64 (libs slice13 COINOR-F6, upstream zig 0.17.1). | exposed (low: libtool 1.5 programs) | avoided: zig-clp and zig-symphony build no programs (`bin_PROGRAMS=`, COINOR-D7) | exposed (low) | open (core candidate: drop it on Mach-O links) |
| ZT-COINOR-3 (slice13, id to be assigned) | configure's F77 fence | all | `zig-toolchain configure` sets F77=no (slice2 S2-F24); COIN-OR BuildTools' AC_COIN_PROG_F77 takes any value but `unavailable` as a compiler name and then runs its Fortran checks (CoinUtils 2.11.14 configure; libs slice13 COINOR-F2, inferred from configure, F77=unavailable verified). | n/a | recipe-level: zig-coinutils passes F77=unavailable (COINOR-D13) | n/a | one-only (l) |
| ZT-JAGS-1 (slice13, id to be assigned) | `.drectve` `-defaultlib:` on windows-gnu | Windows | zig's lld-link honours `-defaultlib:liblapack.a` in an object's `.drectve` section (emitted with `__asm__(".section .drectve,\"yn\"...")`) and resolves it through the -L directories; `-llapack` in .drectve is rejected, and clang's `#pragma comment(lib, ...)` emits nothing for windows-gnu targets (libs slice13 JAGS-F8, exp1.sh-exp3.sh, upstream zig 0.17.1, win-64 and win-arm64). | not met | used: zig-jags blas.cc and lapack.cc carry the directive so rjags' `-ljags-5` link gets zig-lapack (JAGS-D5) | n/a | one-only (l) |
| ZT-JAGS-2 (slice13, id to be assigned) | configure's Fortran mangling probe | all | With `zig-toolchain configure`'s F77=no and FC=no, JAGS 5.0.3's AX_BLAS still runs AC_F77_FUNC, whose name-mangling probe needs a Fortran compiler; cache answers `ac_cv_f77_mangling="lower case, underscore, no extra underscore" ac_cv_f77_libs= ac_cv_fc_libs=` satisfy it (libs slice13 JAGS-F1; related to ZT-COINOR-3). | n/a | recipe-level: zig-jags configure cache answers (JAGS-D3) | n/a | one-only (l) |
| ZT-MPI-1 (slice13, id to be assigned; adds to ZT-114) | build paths through configure-recorded CFLAGS | all | The activation's `-ffile-prefix-map=<build dir>=.` in CFLAGS ends up in binaries wherever configure records CFLAGS: MPICH's Hydra HYDRA_CC and HYDRA_CONFIGURE_ARGS_CLEAN (with absolute CPPFLAGS) in mpiexec.hydra (libs slice13 MPI-F13), after zig-fftw's FFTW_CC, gmp and libpq. | not met | recipe-level: zig-mpich edits hydra_config.h (as zig-fftw's FFTW_CC) and greps the programs | not met | open (candidate: the wrapper adds the prefix map itself, CFLAGS stays free of it; a zig_toolchain bump) |
| ZT-MPI-2 (slice13, id to be assigned) | rattler-build's PYTHON | all | rattler-build sets PYTHON=$PREFIX/bin/python, which a recipe without python does not have; MPICH 5.0.3's configure validates PYTHON and fails (libs slice13 MPI-F12). | n/a | recipe-level: zig-mpich `unset PYTHON` | n/a | open (candidate: `zig-toolchain configure` fences PYTHON) |
| ZT-MPI-3 (slice13, id to be assigned) | Mach-O weak aliases | macOS | Mach-O has no aliases, so `#pragma weak MPI_Send = PMPI_Send` does not build; MPICH's configure then builds the MPI_ functions again into libmpi.a next to libpmpi.a and writes `-lmpi -lpmpi` (libs slice13 MPI-F14, osx-arm64; upstream behaviour, not zig's). | n/a | recipe-level: zig-mpich merges the two archives into one libmpi.a, build.sh checks no shared member or strong symbol (MPI-D10) | n/a | one-only (l) |
| ZT-MPI-4 (slice13, id to be assigned) | `-l` on a compile-only line | macOS (seen on osx-arm64) | CRAN Rhpc, configured through zig-mpich's `mpicc -show`, puts `-lmpi` on its compile lines; the build stops at zig cc copying a static library into an object (reported by r-zig-pixi, r-zig build 21, 2027-01-01; libs slice13 MPI-F24). | open (r-zig core) | not met | not met | open |
| ZT-FLINT-1 (slice13, id to be assigned) | `$(LD) -r` object merging | all (zig's relocatable link: ELF only) | A Makefile that merges objects with `$(LD) -r` before `ar` cannot run: `zig-toolchain configure`'s LD is a stub that fails, and zig has no relocatable link for COFF or Mach-O. FLINT 3.3.1's Makefile.in builds libflint.a from one `ld -r` merged object per module (libs slice13 FLINT-D6, upstream zig 0.17.1). | not recorded | recipe-level: zig-flint patches/0001 archives $(OBJS) directly (FLINT 3.6.0 has the same rule as `make WANT_LTO=1`) | not recorded | one-only (l) |
| ZT-QUANTLIB-1 (slice13, id to be assigned; adds to ZT-114) | build paths from host-prefix headers (reproducibility) | all | zig-toolchain's activation maps only $SRC_DIR (-ffile-prefix-map=$SRC_DIR=.), so code that expands `__FILE__` or lambda names from a zig-* dependency's headers embeds the host prefix: libQuantLib.a held 721 such strings from Boost headers (boost::throw_exception's source location, boost::math). On linux and macOS rattler-build marks the archive in paths.json for binary prefix replacement at install, so pkgtest2 on the relocated test env does not see it; on win-64 (backslash paths) nothing is replaced and pkgtest2 failed `libQuantLib.a holds a build path (rattler-build_)` (libs slice13 QUANTLIB-F7, upstream zig 0.17.1). The newest published zig-* builds have 0 prefix_placeholder entries (QUANTLIB-F17). | not checked | recipe-level: zig-quantlib CXXFLAGS -ffile-prefix-map=<sub-prefix>=/zig-libs/<dir> (QUANTLIB-D15), to go when the activation maps it | not checked | open (libs candidate: the activation maps $ZIG_LIBS_PREFIX to /zig-libs/<dir>, a zig_toolchain bump; optionally a CI check that fails on a prefix_placeholder entry in paths.json) |
| ZT-QUANTLIB-2 (slice13, id to be assigned) | C++ exceptions from a zig-built shared object in a gcc-built process (C++ runtime) | linux | In conda-forge's gcc-built R 4.6.2, a C++ exception thrown in a package built with zig c++ 0.17.1 segfaults R instead of becoming an R error (a plain Rcpp::cppFunction throw, RQuantLib::adjust("NoSuchCalendar"), a Boost.Math domain error); inferred cause: the .so's libunwind and libc++abi with the process's libgcc_s (libs slice13 QUANTLIB-F18, linux-64 emulation, b13/quantlib/scripts/exc.sh). Under r-zig build 21 on osx-arm64 a QuantLib exception becomes an R error (QUANTLIB-F26). | not checked on linux (r-zig's R is built with zig) | n/a (emulation only) | n/a | open (r-zig to add an exception case to its tests) |
| ZT-SMALL-1 (slice13, id to be assigned) | a stdin input without -x on a glibc floor | linux | `zig cc -E -` (stdin) without `-x` hands the arguments to clang untranslated; clang rejects `-target x86_64-linux-gnu.2.17` ("version '.2.17' ... invalid") and `-mcpu=`; a file input or `-x c` works. libapparmor's af_protos.h rule (`$(CC) $(CPPFLAGS) -E -dD -` piped into sed) silently produced an empty file (libs slice13 SMALL-F9, upstream zig 0.17.1; b13/small/scripts/stdin-cpp.sh). Related to ZT-175 (queries on a glibc floor). | not checked | recipe-level: zig-libapparmor `make -C src af_protos.h CPPFLAGS="-x c"` and a protocol-count check (SMALL-D10) | not checked | open (core candidate: the cc/c++ wrappers add -x c / -x c++ before a `-` input that has no -x) |
| ZT-SMALL-2 (slice13, id to be assigned) | Windows default libraries and `#pragma comment(lib)` | Windows | zig 0.17.1 windows-gnu links advapi32 by default but not cfgmgr32 or ole32: a DLL link with -lOpenCL alone fails on CM_Get_DevNode_Status and CM_Open_DevNode_Key, with -lcfgmgr32 added on StringFromGUID2; `-lOpenCL -lcfgmgr32 -lole32` links. A directive object made with `#pragma comment(lib, ...)` still fails on CM_Locate_DevNodeW (libs slice13 SMALL-F15, win-64 and win-arm64; b13/small/scripts/ocl-winlink.sh), because clang emits no .drectve for the pragma on windows-gnu; a `.drectve` written with `__asm__` is honoured (ZT-JAGS-1). | exposed (packages whose configure.win cannot name system libraries: CRAN OpenCL, GeneralizedUmatrixGPU, SMALL-F14) | OpenCL.pc names -lcfgmgr32 -ladvapi32 -lole32 (SMALL-F3, SMALL-D15) | not checked | open (an rzig rule, package changes, or an `__asm__` directive in the archive as ZT-JAGS-1) |
| ZT-SMALL-3 (slice13, id to be assigned) | CMake FindThreads under zig | linux | CMake's FindThreads gives an empty thread library through zig (pthread_create links without a flag), so upstream's linux OpenCL.pc named only -ldl; a static consumer of code that calls pthread_once needs -lpthread on the glibc 2.17 floor (libs slice13 SMALL-F4). | not checked | recipe-level: close-pc --libs -lpthread in zig-opencl-icd-loader (and zig-libapparmor's libapparmor.pc) | not checked | one-only (l) |
| ZT-FFMPEG-1 (slice13, id to be assigned) | `-Wl,--pic-executable` | Windows x86_64 | zig 0.17.1 rejects `-Wl,--pic-executable` ("unsupported linker arg"), a GNU ld workaround FFmpeg's configure adds unchecked to x86_64 MinGW executable links, so every configure link test failed ("aom >= 2.0.0 not found"); `--image-base`, `--high-entropy-va`, `--nxcompat`, `--dynamicbase` are accepted (libs slice13 FFMPEG-F4, upstream zig 0.17.1, probe). | exposed (low) | recipe-level: zig-ffmpeg patch 0003 | not met | open (core candidate: drop it on PE links, M-2 table) |
| ZT-FFMPEG-2 (slice13, id to be assigned) | `-Wl,-dynamic` | macOS | zig's Mach-O link rejects `-dynamic` (ld64's default, a no-op there); `-search_paths_first` is accepted. FFmpeg's configure adds `-Wl,-dynamic,-search_paths_first` unchecked on darwin, so every link test failed (libs slice13 FFMPEG-F6). Same kind as ZT-COINOR-2. | exposed (low) | recipe-level: zig-ffmpeg patch 0004 | exposed (low) | open (core candidate: drop it on Mach-O links, M-2 table) |
| ZT-FFMPEG-3 (slice13, id to be assigned) | `.S` debug info through `$(AS) $(ASFLAGS)` | linux, macOS | zig cc writes DWARF for assembler sources unless `-g0` is given, at any -O level, with the work directory as DW_AT_comp_dir (see ZT-013); libs' activation sets CMake's ASMFLAGS (= CFLAGS) only, never ASFLAGS or CCASFLAGS, so a makefile that assembles through the C compiler with ASFLAGS gets build paths: FFmpeg's linux-aarch64 NEON objects failed pkgtest2 check 3 (libs slice13 FFMPEG-F5). | n/a (wrapper adds -g0) | recipe-level: zig-ffmpeg exports ASFLAGS="$CFLAGS"; an activation-level ASFLAGS would change every hash | not found | one-only (l; open: activation ASFLAGS at the next toolchain change) |
| ZT-FFMPEG-4 (slice13, id to be assigned) | link-only function checks on the glibc floor | linux | a configure check that only links (FFmpeg's check_func sysctl) finds glibc 2.17's sysctl stub, but zig's glibc headers have no sys/sysctl.h, so the compile of libavutil/cpu.c:46 fails (libs slice13 FFMPEG-F3). | not found | recipe-level: zig-ffmpeg patch 0001 (check_func_headers) | not found | one-only (l) |
| ZT-FFMPEG-5 (slice13, id to be assigned) | incompatible pointer types | all | zig 0.17.1's clang makes -Wincompatible-pointer-types an error by default; LAME 3.101's id3tag.c (id3tag_set_textinfo_utf8, lame.h:1306) fails where older compilers warn (libs slice13 FFMPEG-F1). | not found | recipe-level: zig-lame -Wno-error=incompatible-pointer-types | not found | one-only (l) |
| ZT-FFMPEG-6 (slice13, id to be assigned; project-local, section 11 kind) | rattler-build's SUBDIR | all (build host) | rattler-build exports SUBDIR=<subdir>; makefiles with their own SUBDIR variable change behaviour: FFmpeg's ffbuild/common.mak defines its pattern rules only `ifndef SUBDIR` (libs slice13 FFMPEG-F2). | n/a | recipe-level: zig-ffmpeg unsets SUBDIR | n/a | one-only (l) |
| ZT-FFMPEG-7 (slice13, id to be assigned) | sub-prefix -L in upstream-written .pc files | all | pkgconf answers `--libs` with `-L<sub-prefix>/lib`; an upstream that writes its .pc from those answers (FFmpeg's extralibs) gets an absolute path, which close-pc rejects (libs slice13 FFMPEG-D13; zig-openssl still seds its Libs.private). | n/a | recipe-level: PKG_CONFIG_SYSTEM_LIBRARY_PATH=<sub-prefix>/lib (zig-ffmpeg) | n/a | open (candidate: close-pc drops a -L equal to the .pc's libdir, or the activation exports PKG_CONFIG_SYSTEM_LIBRARY_PATH) |
| ZT-OPENCV-1 (slice13, id to be assigned) | `linux` macro in GNU C/C++ modes | linux | Under -std=gnu++17 (and gnu C modes) clang predefines `linux` as 1, so a path holding `<arch>-linux-gnu` that a package passes by -D and stringizes with a two-level macro (xstr/str) becomes `<arch>-1-gnu`: CRAN opencv 0.6.1's _DATA_PREFIX; `zig c++ -target x86_64-linux-gnu -std=gnu++17 -E` gives "/env/zig-libs/x86_64-1-gnu/...", -std=c++17 keeps it, macOS and Windows targets unchanged (libs slice13 OPENCV-F17, zig 0.17.1). rjags' flags.c does the same through cpp (JAGS-F7). | exposed (CXX17STD = -std=gnu++17; fix pending: -Ulinux for opencv and rjags, or a share/opencv4 copy, OPENCV-D18) | n/a (the sub-prefix name is fixed, CONTRACT 2) | not found | one-only (r) |
