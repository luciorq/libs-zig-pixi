//! zig cc / zig c++ arguments for a wrapper: the target, the defaults every
//! compile gets, and the caller's arguments with -march/-mcpu values that
//! clang takes but zig does not rewritten into zig's spelling.
//!
//! armMcpu, armExts, arm_ext_names and clangCpu are copied from r-zig-pixi
//! zigbuild/tools/rzig/compiler.zig (origin/main f951022), with rzig's Ctx
//! replaced by an allocator and the target arch.
const std = @import("std");
const mem = std.mem;
const target = @import("target.zig");

/// Added before the caller's arguments (the caller's own flags come later
/// and win where clang lets the last one win):
///   -mcpu=baseline          never the build machine's CPU (zig's default
///                           for a native target; rzig's fix-rzig-baseline-cpu)
///   -fno-sanitize=undefined zig cc enables UBSan traps in Debug-like builds
///   -Wno-date-time          __DATE__/__TIME__ users (reproducibility
///                           warning, an error under -Werror)
/// -g0, -ffunction-sections and -fdata-sections come from the activation
/// script's CFLAGS/CXXFLAGS, so a build system can still override them.
pub const defaults = [_][]const u8{ "-mcpu=baseline", "-fno-sanitize=undefined", "-Wno-date-time" };

/// After the defaults for a linux target: position-independent code. R
/// packages are shared objects (.so), and a non-PIC object from a static
/// archive cannot be linked into one ("relocation R_X86_64_32 against ...
/// recompile with -fPIC"; slice7 D176). macOS code is always PIC, and
/// Windows has no such distinction (PE relocations).
pub const linux_pic = [_][]const u8{"-fPIC"};

/// After the defaults for a macOS C++ compile (the c++ wrapper only; C is
/// unchanged): zig's darwin <math.h> (Apple's) includes <float.h> with
/// __need_infinity_nan set when __has_feature(modules), which clang
/// reports for -std=c++20 and newer. That first <float.h> is libc++'s
/// include-guarded wrapper, whose include_next of clang's <float.h> then
/// defines only NAN and INFINITY, so a later <cfloat> or <float.h> gives
/// no DBL_MAX, FLT_MAX, DBL_EPSILON ... ("use of undeclared identifier
/// 'DBL_MAX'"; zig-poppler, slice7 S7-F37). An empty __need_float_float
/// (the macro clang's own <float.h> sets for a plain include) makes that
/// first <float.h> define the limits too; clang's <float.h> undefines it
/// after use, and a plain first include (C++17 and older) defines it
/// again to the same empty value. LLVM fixed the cause by removing
/// libc++'s <float.h> (llvm-project 501645cbebf7, 2026-01-19, after
/// LLVM 22; zig 0.17.1 ships libc++ 22.1.8), so this goes when zig's
/// libc++ no longer has the wrapper. -fno-cxx-modules would also hide the
/// bug but changes which macros Apple's <math.h> defines (fpclassify,
/// isnormal, ...) and turns C++20 modules off.
pub const macos_cxx_float = [_][]const u8{"-D__need_float_float="};

/// After the defaults for a Windows target, unless an input is a plain
/// `.s` file (clang warns "argument unused" there, an error under
/// -Werror): a constant CodeView
/// S_OBJNAME. Without it every COFF object's .debug$S names its absolute
/// build path (the build dir, or zig's cache tmp path), even with -g0 and
/// -ffile-prefix-map; published archives would carry the build machine's
/// paths and differ between build dirs.
pub const objname = [_][]const u8{ "-Xclang", "-object-file-name=zig-libs.obj" };

/// -march, -mcpu and -mtune `=native` are dropped: in a cross compile zig
/// would still target the build machine's CPU (AVX2 in a Windows library),
/// which the -mcpu=baseline default exists to prevent.
fn isNative(x: []const u8) bool {
    const names = [_][]const u8{ "-march=native", "-mcpu=native", "-mtune=native" };
    for (names) |n| if (mem.eql(u8, x, n)) return true;
    return false;
}

/// A plain assembler input (`.s`, not the preprocessed `.S`).
fn hasPlainAsm(caller: []const []const u8) bool {
    for (caller) |x| if (x.len > 2 and mem.endsWith(u8, x, ".s")) return true;
    return false;
}

/// The value of `x` after `prefix`, or null.
fn flagValue(x: []const u8, prefix: []const u8) ?[]const u8 {
    if (x.len > prefix.len and mem.startsWith(u8, x, prefix)) return x[prefix.len..];
    return null;
}

/// Flags whose next argument is passed through to another tool and must
/// not be rewritten.
fn takesRawValue(x: []const u8) bool {
    const raw = [_][]const u8{ "-Xclang", "-Xlinker", "-Xpreprocessor", "-Xassembler", "-Xarch_host", "-Xarch_device" };
    for (raw) |r| if (mem.eql(u8, x, r)) return true;
    return false;
}

/// Linker options zig's frontend rejects ("unsupported linker arg") that
/// change nothing in a link that succeeds, dropped in every spelling (in a
/// `-Wl,` list, after `-Xlinker`):
///   --allow-multiple-definition, -z muldefs: as rzig (r-zig-pixi
///     fix-stress-round1 S8, linker_args.zig); PostgreSQL's MinGW template
///   --disable-auto-import: a safety flag (the link fails where MinGW
///     auto-import would be needed; lld's MinGW driver auto-imports by
///     default). PostgreSQL's MinGW template (slice2 PLAN.md S2-F26, D120)
///   --exclude-libs <libs> and --exclude-libs=<libs>: lld's "do not
///     export the symbols of these archives" from a shared object. Both
///     zig 0.17.1 builds (conda-forge's and upstream's) reject it on every
///     target ("unsupported linker arg: --exclude-libs"; slice8 tc4 notes,
///     r-zig b16-t9 T9-F6), so a build that passes it cannot link at all.
///     Dropped, the shared object may export those symbols too; static
///     archives and executables are not affected (slice7 S7-F28, D194)
fn droppedLinkerOpt(x: []const u8) bool {
    const names = [_][]const u8{ "--allow-multiple-definition", "-allow-multiple-definition", "-zmuldefs", "--disable-auto-import", "-disable-auto-import" };
    for (names) |n| if (mem.eql(u8, x, n)) return true;
    for ([_][]const u8{ "--exclude-libs=", "-exclude-libs=" }) |p| if (mem.startsWith(u8, x, p)) return true;
    return false;
}

/// A dropped linker option whose value is the next linker argument.
fn droppedLinkerOptWithValue(x: []const u8) bool {
    return mem.eql(u8, x, "--exclude-libs") or mem.eql(u8, x, "-exclude-libs");
}

/// A `-Wl,` list without the dropped options (an empty list: null).
fn filterWl(a: mem.Allocator, list: []const u8) !?[]const u8 {
    var kept: std.ArrayList([]const u8) = .empty;
    var items: std.ArrayList([]const u8) = .empty;
    var it = mem.splitScalar(u8, list, ',');
    while (it.next()) |x| try items.append(a, x);
    var i: usize = 0;
    while (i < items.items.len) : (i += 1) {
        const x = items.items[i];
        if (droppedLinkerOpt(x)) continue;
        if (droppedLinkerOptWithValue(x)) {
            i += 1;
            continue;
        }
        if (mem.eql(u8, x, "-z") and i + 1 < items.items.len and mem.eql(u8, items.items[i + 1], "muldefs")) {
            i += 1;
            continue;
        }
        try kept.append(a, x);
    }
    if (kept.items.len == 0) return null;
    if (kept.items.len == items.items.len) return list;
    return try mem.join(a, ",", kept.items);
}

/// Options that read the next argument as their value, so that it is no
/// input file (the C family's subset of rzig's cmdline.zig takes_value,
/// r-zig-pixi origin/main).
const takes_value = std.StaticStringMap(void).initComptime(.{
    .{"-Xlinker"},  .{"-Xclang"},          .{"-Xpreprocessor"}, .{"-Xassembler"}, .{"-x"},        .{"-MF"},
    .{"-MT"},       .{"-MQ"},              .{"-MJ"},            .{"-include"},    .{"-imacros"},  .{"-include-pch"},
    .{"-isystem"},  .{"-idirafter"},       .{"-iquote"},        .{"-iprefix"},    .{"-isysroot"}, .{"-I"},
    .{"-L"},        .{"-D"},               .{"-U"},             .{"-l"},          .{"-B"},        .{"-target"},
    .{"-z"},        .{"-u"},               .{"-T"},             .{"-e"},          .{"-mllvm"},    .{"--param"},
    .{"--sysroot"}, .{"-dependency-file"},
});

/// A C-family or assembler source, by its extension (clang's).
fn isSource(x: []const u8) bool {
    if (x.len == 0 or x[0] == '-') return false;
    const dot = mem.findScalarLast(u8, x, '.') orelse return false;
    if (mem.findAny(u8, x[dot..], "/\\") != null) return false;
    const exts = [_][]const u8{ "c", "i", "cc", "cp", "cpp", "cxx", "c++", "C", "CC", "CPP", "CXX", "ii", "m", "mm", "s", "S", "sx" };
    for (exts) |e| if (mem.eql(u8, x[dot + 1 ..], e)) return true;
    return false;
}

/// MinGW gcc's object name for `-c` without an output (rzig's windows.zig
/// objSuffix, r-zig-pixi fix-stress-round1 S7): with -c, no -S, -E, -M or
/// -MM, no `-o <file>` or `-o<file>`, and one source among the inputs,
/// `-o <stem>.o` in the current directory. zig names it `<stem>.obj` for a
/// Windows target, which Makefiles that compile `$(CC) -c x.c` and then
/// archive x.o (bzip2's) and configure's OBJEXT (PostgreSQL's LIBOBJS
/// against `%.o` rules) do not expect (slice2 PLAN.md S2-F26, S2-F29).
fn objOutput(a: mem.Allocator, caller: []const []const u8) !?[2][]const u8 {
    var compile = false;
    var src: ?[]const u8 = null;
    var i: usize = 0;
    while (i < caller.len) : (i += 1) {
        const x = caller[i];
        if (mem.eql(u8, x, "-c")) {
            compile = true;
        } else if (mem.startsWith(u8, x, "-o")) {
            return null; // `-o <file>` or `-o<file>`
        } else if (takes_value.has(x)) {
            i += 1;
        } else {
            for ([_][]const u8{ "-S", "-E", "-M", "-MM" }) |f| if (mem.eql(u8, x, f)) return null;
            if (isSource(x)) {
                if (src != null) return null;
                src = x;
            }
        }
    }
    if (!compile) return null;
    const path = src orelse return null;
    const base = if (mem.findLastAny(u8, path, "/\\")) |k| path[k + 1 ..] else path;
    const stem = base[0 .. mem.findScalarLast(u8, base, '.') orelse base.len];
    return .{ "-o", try std.fmt.allocPrint(a, "{s}.o", .{stem}) };
}

/// clang's name of t's arch for `-Xarch_<arch>`: the target triple's arch
/// name, or on Darwin the arch the driver binds (clang 22
/// ToolChain::TranslateXarchArgs: `A->getValue() == getArchName() ||
/// A->getValue() == BoundArch`). Through zig 0.17.1 (both builds) only
/// these match: arm64 on aarch64-macos, aarch64 on aarch64 linux and
/// Windows, x86_64 on every x86_64 target; aarch64 on macOS, arm64
/// elsewhere, x86_64h, arm64e and amd64 match nothing (slice8 tc4 notes).
fn xarchName(t: target.Target) []const u8 {
    return switch (t.arch) {
        .x86_64 => "x86_64",
        .aarch64 => if (t.os == .macos) "arm64" else "aarch64",
    };
}

/// `-Xarch_<arch> <arg>` (clang: "Pass <arg> to the compilation if the
/// target matches <arch>"), resolved for t: the bare <arg> when <arch> is
/// t's (xarchName), nothing otherwise; the other arguments as they are.
/// clang would apply the same rule, but zig hands the pair to clang's
/// driver unparsed, so an <arg> that needs the wrapper's rewrite never
/// gets it: abseil's CMake on macOS passes `-Xarch_arm64
/// -march=armv8-a+crypto`, and clang then refused the rewritten
/// `-mcpu=generic+v8a+crypto` (slice7 S7-F43, zig-abseil patch 0003). A
/// pair that does not match also costs clang's "argument unused during
/// compilation" warning, an error under -Werror. -Xarch_host and
/// -Xarch_device (offloading) stay as they are.
fn resolveXarch(a: mem.Allocator, t: target.Target, caller: []const []const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var changed = false;
    var i: usize = 0;
    while (i < caller.len) : (i += 1) {
        const x = caller[i];
        if (takesRawValue(x) and i + 1 < caller.len) {
            try out.appendSlice(a, &.{ x, caller[i + 1] });
            i += 1;
            continue;
        }
        if (flagValue(x, "-Xarch_")) |arch| if (i + 1 < caller.len) {
            changed = true;
            if (mem.eql(u8, arch, xarchName(t))) try out.append(a, caller[i + 1]);
            i += 1;
            continue;
        };
        try out.append(a, x);
    }
    return if (changed) out.items else caller;
}

/// A debug-info flag: the last one decides (-g0 and its kin turn debug
/// info off again).
fn debugFlag(x: []const u8) ?bool {
    if (!mem.startsWith(u8, x, "-g")) return null;
    const off = [_][]const u8{ "-g0", "-ggdb0", "-glldb0", "-gsce0", "-gdbx0" };
    for (off) |n| if (mem.eql(u8, x, n)) return false;
    if (mem.eql(u8, x, "-g") or (x.len == 3 and x[2] >= '1' and x[2] <= '3')) return true;
    const on = [_][]const u8{ "-ggdb", "-glldb", "-gsce", "-gdbx", "-gdwarf", "-gcodeview", "-gline-tables-only", "-gline-directives-only", "-gfull", "-gused" };
    for (on) |p| if (mem.startsWith(u8, x, p)) return true;
    return null;
}

/// Whether the command links an executable (on Windows also a DLL,
/// -shared) without debug info: no -c, -S, -E, -M, -MM, -fsyntax-only,
/// -r, -dynamiclib or -bundle, and no -shared off Windows; at least one
/// input (a file, or `-` for stdin); no debug flag after the last -g0
/// (the activation's CFLAGS have -g0); and no `@file` (response files
/// are not read: one could hold -c or -g, and -s on a compile is clang's
/// "argument unused" warning). Such a link gets -s.
///
/// Windows (slice8 D233): zig cc writes a .pdb next to every executable
/// and DLL even with -g0 and hashes it into the image (COFF
/// TimeDateStamp, CodeView RSDS GUID, the REPRO debug entry: 20 bytes
/// differ per link, also at the same path; -Wl,--build-id=none does not
/// help). With -s there is no PDB and two links are byte-identical
/// (zig-protobuf's protoc.exe, slice8 repro audit F10; flang-pixi found
/// the same). linux and macOS shared objects keep their debug info as
/// asked: nothing we ship is one.
fn strippedExeLink(windows: bool, caller: []const []const u8) bool {
    var input = false;
    var debug = false;
    var i: usize = 0;
    while (i < caller.len) : (i += 1) {
        const x = caller[i];
        if (takes_value.has(x)) {
            i += 1;
            continue;
        }
        const no_exe = [_][]const u8{ "-c", "-S", "-E", "-M", "-MM", "-fsyntax-only", "-r", "-dynamiclib", "-bundle" };
        for (no_exe) |n| if (mem.eql(u8, x, n)) return false;
        if (!windows and mem.eql(u8, x, "-shared")) return false;
        if (x.len > 0 and x[0] == '@') return false;
        if (mem.eql(u8, x, "-o")) {
            i += 1;
        } else if (debugFlag(x)) |d| {
            debug = d;
        } else if (mem.eql(u8, x, "-") or (x.len > 0 and x[0] != '-')) {
            input = true;
        }
    }
    return input and !debug;
}

/// `zig cc|c++ -target <t> <defaults> <caller's, rewritten>` after zig's
/// path, and -s for an executable (on Windows also a DLL; D233) linked
/// without debug info: zig links
/// its own libc++, libunwind, compiler-rt and C start files with DWARF
/// that names the build env's lib/zig and zig's cache (a C++ hello on
/// linux: 34 such strings, none with -s), which -g0 on the caller's
/// objects does not remove (zig-protobuf's protoc: 141 build-env paths,
/// slice7 S7-F43). With -s zig writes no debug info (ELF, Mach-O) and no
/// PDB (Windows); the symbol table stays.
pub fn compilerArgs(a: mem.Allocator, lang: []const u8, t: target.Target, caller_: []const []const u8) ![]const []const u8 {
    const caller = try resolveXarch(a, t, caller_);
    var out: std.ArrayList([]const u8) = .empty;
    try out.appendSlice(a, &.{ lang, "-target", t.zig });
    try out.appendSlice(a, &defaults);
    switch (t.os) {
        .windows => if (!hasPlainAsm(caller)) try out.appendSlice(a, &objname),
        .linux => try out.appendSlice(a, &linux_pic),
        .macos => if (mem.eql(u8, lang, "c++")) try out.appendSlice(a, &macos_cxx_float),
    }
    var i: usize = 0;
    while (i < caller.len) : (i += 1) {
        const x = caller[i];
        if (mem.eql(u8, x, "-Xlinker") and i + 1 < caller.len) {
            const n = caller[i + 1];
            if (droppedLinkerOpt(n)) {
                i += 1;
                continue;
            }
            if (droppedLinkerOptWithValue(n)) {
                i += if (i + 3 < caller.len and mem.eql(u8, caller[i + 2], "-Xlinker")) 3 else 1;
                continue;
            }
            if (mem.eql(u8, n, "-z") and i + 3 < caller.len and mem.eql(u8, caller[i + 2], "-Xlinker") and mem.eql(u8, caller[i + 3], "muldefs")) {
                i += 3;
                continue;
            }
        }
        if (flagValue(x, "-Wl,")) |list| {
            if (try filterWl(a, list)) |l| try out.append(a, if (l.ptr == list.ptr) x else try mem.concat(a, u8, &.{ "-Wl,", l }));
            continue;
        }
        if (takesRawValue(x) and i + 1 < caller.len) {
            try out.appendSlice(a, &.{ x, caller[i + 1] });
            i += 1;
            continue;
        }
        if (isNative(x)) continue;
        if (flagValue(x, "-march=")) |v| {
            if (try armMcpu(a, v)) |m| {
                try out.append(a, m);
                continue;
            }
            try out.append(a, (try clangCpu(a, t.arch, "-march=", v)) orelse x);
        } else if (flagValue(x, "-mcpu=")) |v| {
            try out.append(a, (try clangCpu(a, t.arch, "-mcpu=", v)) orelse x);
        } else try out.append(a, x);
    }
    if (try objOutput(a, caller)) |o| try out.appendSlice(a, &o);
    if (strippedExeLink(t.os == .windows, caller)) try out.append(a, "-s");
    return out.items;
}

/// `<flag><cpu>[+ext...]` with clang's CPU name in zig's spelling (the
/// extensions as armMcpu names them), or null when nothing changes.
fn clangCpu(a: mem.Allocator, arch_: target.Arch, flag: []const u8, v: []const u8) !?[]const u8 {
    var it = mem.splitScalar(u8, v, '+');
    const name = it.first();
    if (mem.indexOfScalar(u8, name, '-') == null) return null;
    const arch = arch_.std_arch();
    if (arch.parseCpuModel(name) != null) return null;
    const zname = try a.dupe(u8, name);
    mem.replaceScalar(u8, zname, '-', '_');
    if (arch.parseCpuModel(zname) == null) return null;
    var s: std.ArrayList(u8) = .empty;
    try s.appendSlice(a, flag);
    try s.appendSlice(a, zname);
    try armExts(a, &s, &it);
    return s.items;
}

const arm_ext_names = std.StaticStringMap([]const u8).initComptime(.{
    .{ "simd", "neon" },    .{ "fp", "fp_armv8" },   .{ "fp16", "fullfp16" },     .{ "rdma", "rdm" },
    .{ "rng", "rand" },     .{ "memtag", "mte" },    .{ "profile", "spe" },       .{ "fcma", "complxnum" },
    .{ "jscvt", "jsconv" }, .{ "pmuv3", "perfmon" }, .{ "predres2", "specres2" },
});

/// `armv<N>[.<M>]-a[+ext...]` as zig's -mcpu, or null for any other value:
/// `-march=armv8-a+crc+crypto` is `-mcpu=generic+v8a+crc+crypto`.
fn armMcpu(a: mem.Allocator, v: []const u8) !?[]const u8 {
    var it = mem.splitScalar(u8, v, '+');
    const arch = it.first();
    if (!mem.startsWith(u8, arch, "armv") or !mem.endsWith(u8, arch, "-a")) return null;
    const ver = arch["armv".len .. arch.len - "-a".len];
    if (ver.len == 0) return null;
    for (ver) |c| if (!std.ascii.isDigit(c) and c != '.') return null;
    var s: std.ArrayList(u8) = .empty;
    try s.appendSlice(a, "-mcpu=generic+v");
    for (ver) |c| try s.append(a, if (c == '.') '_' else c);
    try s.append(a, 'a');
    try armExts(a, &s, &it);
    return s.items;
}

/// clang's `+<ext>` list, the rest of `it`, in zig's words onto `s`.
fn armExts(a: mem.Allocator, s: *std.ArrayList(u8), it: *mem.SplitIterator(u8, .scalar)) !void {
    while (it.next()) |e| {
        if (e.len == 0) continue;
        const off = e.len > 2 and mem.startsWith(u8, e, "no");
        const name = if (off) e[2..] else e;
        try s.append(a, if (off) '-' else '+');
        for (arm_ext_names.get(name) orelse name) |c| try s.append(a, if (c == '-') '_' else c);
    }
}

const testing = std.testing;

fn expectArgs(want: []const []const u8, got: []const []const u8) !void {
    try testing.expectEqual(want.len, got.len);
    for (want, got) |w, g| try testing.expectEqualStrings(w, g);
}

test "cc: target and defaults first, the caller's after" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const t = target.fromGnu("x86_64-w64-mingw32").?;
    try expectArgs(&.{ "cc", "-target", "x86_64-windows-gnu", "-mcpu=baseline", "-fno-sanitize=undefined", "-Wno-date-time", "-Xclang", "-object-file-name=zig-libs.obj", "-O2", "-c", "a.c", "-o", "a.o" }, try compilerArgs(arena.allocator(), "cc", t, &.{ "-O2", "-c", "a.c" }));
}

test "aarch64: -march=armv8-a+<any features> is -mcpu=generic+v8a+<features>" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const t = target.fromGnu("aarch64-w64-mingw32").?;
    const got = try compilerArgs(arena.allocator(), "c++", t, &.{ "-march=armv8-a+crypto", "-march=armv8-a+crc", "-march=armv8.2-a+fp16+nosve", "-Xclang", "-march=armv8-a" });
    try testing.expectEqualStrings("-mcpu=generic+v8a+crypto", got[8]);
    try testing.expectEqualStrings("-mcpu=generic+v8a+crc", got[9]);
    try testing.expectEqualStrings("-mcpu=generic+v8_2a+fullfp16-sve", got[10]);
    // a value passed through to clang itself is not touched
    try testing.expectEqualStrings("-march=armv8-a", got[12]);
}

test "x86_64: clang's CPU names in zig's spelling" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const t = target.fromGnu("x86_64-w64-mingw32").?;
    const got = try compilerArgs(arena.allocator(), "cc", t, &.{ "-march=x86-64-v2", "-march=haswell" });
    try testing.expectEqualStrings("-march=x86_64_v2", got[8]);
    try testing.expectEqualStrings("-march=haswell", got[9]);
}

test "-march/-mcpu/-mtune=native are dropped; .s inputs get no -object-file-name" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const t = target.fromGnu("x86_64-w64-mingw32").?;
    try expectArgs(&.{ "cc", "-target", "x86_64-windows-gnu", "-mcpu=baseline", "-fno-sanitize=undefined", "-Wno-date-time", "-c", "a.s", "-o", "a.o" }, try compilerArgs(arena.allocator(), "cc", t, &.{ "-march=native", "-mcpu=native", "-mtune=native", "-c", "a.s" }));
}

test "linker options zig rejects are dropped, in every spelling (D120)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const t = target.fromGnu("x86_64-w64-mingw32").?;
    const pre = [_][]const u8{ "cc", "-target", "x86_64-windows-gnu", "-mcpu=baseline", "-fno-sanitize=undefined", "-Wno-date-time", "-Xclang", "-object-file-name=zig-libs.obj" };
    // PostgreSQL's src/template/win32 and meson.build
    try expectArgs(&(pre ++ [_][]const u8{ "-o", "a.exe", "a.c", "-s" }), try compilerArgs(arena.allocator(), "cc", t, &.{ "-o", "a.exe", "-Wl,--allow-multiple-definition", "-Wl,--disable-auto-import", "a.c" }));
    try expectArgs(&(pre ++ [_][]const u8{ "-Wl,-z,now", "-Wl,--as-needed" }), try compilerArgs(arena.allocator(), "cc", t, &.{ "-Wl,-allow-multiple-definition,-z,muldefs,-z,now,-zmuldefs", "-Wl,--as-needed" }));
    try expectArgs(&(pre ++ [_][]const u8{ "-Xlinker", "--as-needed", "a.o", "-s" }), try compilerArgs(arena.allocator(), "cc", t, &.{ "-Xlinker", "--disable-auto-import", "-Xlinker", "-z", "-Xlinker", "muldefs", "-Xlinker", "--as-needed", "a.o" }));
}

test "linux: the floor in -target and -fPIC; macOS: the floor only; no CodeView name off Windows" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try expectArgs(&.{ "c++", "-target", "aarch64-linux-gnu.2.17", "-mcpu=baseline", "-fno-sanitize=undefined", "-Wno-date-time", "-fPIC", "-O2", "-c", "a.cpp", "-o", "a.o" }, try compilerArgs(a, "c++", target.fromGnu("aarch64-linux-gnu").?, &.{ "-O2", "-c", "a.cpp" }));
    try expectArgs(&.{ "cc", "-target", "x86_64-macos.13.0", "-mcpu=baseline", "-fno-sanitize=undefined", "-Wno-date-time", "-c", "a.s", "-o", "a.o" }, try compilerArgs(a, "cc", target.fromGnu("x86_64-apple-darwin").?, &.{ "-c", "a.s" }));
}

test "-c without an output: gcc's <stem>.o (S2-F29)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const t = target.fromGnu("x86_64-w64-mingw32").?;
    const pre = [_][]const u8{ "cc", "-target", "x86_64-windows-gnu", "-mcpu=baseline", "-fno-sanitize=undefined", "-Wno-date-time", "-Xclang", "-object-file-name=zig-libs.obj" };
    try expectArgs(&(pre ++ [_][]const u8{ "-O2", "-c", "blocksort.c", "-o", "blocksort.o" }), try compilerArgs(a, "cc", t, &.{ "-O2", "-c", "blocksort.c" }));
    try expectArgs(&(pre ++ [_][]const u8{ "-c", "src\\sub/a.cpp", "-I", "x.c", "-include", "b.h", "-o", "a.o" }), try compilerArgs(a, "cc", t, &.{ "-c", "src\\sub/a.cpp", "-I", "x.c", "-include", "b.h" }));
    // an output named, several sources, no -c, -E, -S, -M, -MM: unchanged
    const same = [_][]const []const u8{
        &.{ "-c", "a.c", "-o", "b.o" }, &.{ "-c", "a.c", "-ob.o" }, &.{ "-c", "a.c", "b.c" },
        &.{ "a.c", "-o", "a", "-g" },   &.{ "-E", "-c", "a.c" },    &.{ "-M", "-c", "a.c" },
        &.{ "-MM", "-c", "a.c" },       &.{ "-S", "-c", "a.c" },    &.{ "-c", "-" },
        &.{ "-c", "a.o" },
    };
    for (same) |args| try expectArgs(try mem.concat(a, []const u8, &.{ &pre, args }), try compilerArgs(a, "cc", t, args));
}

test "--exclude-libs is dropped in every spelling, with its value (S7-F28)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const t = target.fromGnu("x86_64-linux-gnu").?;
    const pre = [_][]const u8{ "cc", "-target", "x86_64-linux-gnu.2.17", "-mcpu=baseline", "-fno-sanitize=undefined", "-Wno-date-time", "-fPIC" };
    // CMake's LINKER:--exclude-libs,ALL, the joined form, a lone -Wl list
    try expectArgs(&(pre ++ [_][]const u8{ "-shared", "-Wl,--as-needed,-z,now", "a.o" }), try compilerArgs(a, "cc", t, &.{ "-shared", "-Wl,--exclude-libs,ALL", "-Wl,--as-needed,--exclude-libs=libz.a:libm.a,-z,now,-exclude-libs,ALL", "a.o" }));
    // after -Xlinker: the value in the next -Xlinker, or joined
    try expectArgs(&(pre ++ [_][]const u8{ "-shared", "-Xlinker", "--as-needed", "a.o" }), try compilerArgs(a, "cc", t, &.{ "-shared", "-Xlinker", "--exclude-libs", "-Xlinker", "ALL", "-Xlinker", "--exclude-libs=ALL", "-Xlinker", "--as-needed", "a.o" }));
    // other options with that prefix stay; so does an -l of that name
    try expectArgs(&(pre ++ [_][]const u8{ "-shared", "-Wl,--exclude-libsx", "-lexclude-libs", "a.o" }), try compilerArgs(a, "cc", t, &.{ "-shared", "-Wl,--exclude-libsx", "-lexclude-libs", "a.o" }));
}

test "macOS C++: -D__need_float_float= after the defaults; not for C, not off macOS (S7-F37)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    for ([_][]const u8{ "x86_64-apple-darwin", "aarch64-apple-darwin" }) |g| {
        const t = target.fromGnu(g).?;
        const got = try compilerArgs(a, "c++", t, &.{ "-std=c++20", "-c", "a.cpp", "-o", "a.o" });
        try expectArgs(&.{ "c++", "-target", t.zig, "-mcpu=baseline", "-fno-sanitize=undefined", "-Wno-date-time", "-D__need_float_float=", "-std=c++20", "-c", "a.cpp", "-o", "a.o" }, got);
        // C: unchanged
        try expectArgs(&.{ "cc", "-target", t.zig, "-mcpu=baseline", "-fno-sanitize=undefined", "-Wno-date-time", "-c", "a.c", "-o", "a.o" }, try compilerArgs(a, "cc", t, &.{ "-c", "a.c", "-o", "a.o" }));
    }
    for ([_][]const u8{ "x86_64-linux-gnu", "aarch64-linux-gnu", "x86_64-w64-mingw32", "aarch64-w64-mingw32" }) |g| {
        const got = try compilerArgs(a, "c++", target.fromGnu(g).?, &.{ "-std=c++20", "-c", "a.cpp", "-o", "a.o" });
        for (got) |x| try testing.expect(!mem.eql(u8, x, "-D__need_float_float="));
    }
}

test "-Xarch_<arch> <arg>: <arg> for the target's arch (clang's names), else nothing (S7-F43)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // abseil's AbseilConfigureCopts.cmake on Apple
    const absl = [_][]const u8{ "-Xarch_x86_64", "-maes", "-Xarch_x86_64", "-msse4.1", "-Xarch_arm64", "-march=armv8-a+crypto", "-c", "a.cc", "-o", "a.o" };
    const tail = struct {
        fn of(got: []const []const u8, n: usize) []const []const u8 {
            return got[got.len - n ..];
        }
    }.of;
    // arm64 macOS: the arm64 value, rewritten as any -march is
    try expectArgs(&.{ "-D__need_float_float=", "-mcpu=generic+v8a+crypto", "-c", "a.cc", "-o", "a.o" }, tail(try compilerArgs(a, "c++", target.fromGnu("aarch64-apple-darwin").?, &absl), 6));
    // x86_64 macOS and linux: the two x86_64 values
    try expectArgs(&.{ "-D__need_float_float=", "-maes", "-msse4.1", "-c", "a.cc", "-o", "a.o" }, tail(try compilerArgs(a, "c++", target.fromGnu("x86_64-apple-darwin").?, &absl), 7));
    try expectArgs(&.{ "-fPIC", "-maes", "-msse4.1", "-c", "a.cc", "-o", "a.o" }, tail(try compilerArgs(a, "c++", target.fromGnu("x86_64-linux-gnu").?, &absl), 7));
    // aarch64 linux and Windows: clang's name there is aarch64, not arm64
    try expectArgs(&.{ "-fPIC", "-c", "a.cc", "-o", "a.o" }, tail(try compilerArgs(a, "c++", target.fromGnu("aarch64-linux-gnu").?, &absl), 5));
    try expectArgs(&.{ "-fPIC", "-DA", "-c", "a.cc", "-o", "a.o" }, tail(try compilerArgs(a, "c++", target.fromGnu("aarch64-linux-gnu").?, &.{ "-Xarch_aarch64", "-DA", "-Xarch_arm64", "-DB", "-c", "a.cc", "-o", "a.o" }), 6));
    try expectArgs(&.{ "-object-file-name=zig-libs.obj", "-DA", "-c", "a.cc", "-o", "a.o" }, tail(try compilerArgs(a, "c++", target.fromGnu("aarch64-w64-mingw32").?, &.{ "-Xarch_aarch64", "-DA", "-Xarch_x86_64h", "-DH", "-Xarch_arm64e", "-DE", "-c", "a.cc", "-o", "a.o" }), 6));
    // aarch64 on macOS matches nothing (clang binds arm64)
    try expectArgs(&.{ "-D__need_float_float=", "-c", "a.cc", "-o", "a.o" }, tail(try compilerArgs(a, "c++", target.fromGnu("aarch64-apple-darwin").?, &.{ "-Xarch_aarch64", "-DA", "-c", "a.cc", "-o", "a.o" }), 5));
    // the value of a raw -X option stays, -Xarch_host/-Xarch_device too
    try expectArgs(&.{ "-fPIC", "-Xclang", "-Xarch_arm64", "-Xarch_host", "-march=armv8-a", "-c", "a.cc", "-o", "a.o" }, tail(try compilerArgs(a, "c++", target.fromGnu("x86_64-linux-gnu").?, &.{ "-Xclang", "-Xarch_arm64", "-Xarch_host", "-march=armv8-a", "-c", "a.cc", "-o", "a.o" }), 9));
    // a resolved linker option is filtered like any other
    try expectArgs(&.{ "-fPIC", "-shared", "a.o" }, tail(try compilerArgs(a, "cc", target.fromGnu("x86_64-linux-gnu").?, &.{ "-Xarch_x86_64", "-Wl,--exclude-libs,ALL", "-shared", "a.o" }), 3));
}

test "executable links (and Windows DLLs) without debug info get -s; compiles, -r, -g and unix shared links do not (S7-F43, D233)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const t = target.fromGnu("aarch64-linux-gnu").?;
    const pre = [_][]const u8{ "c++", "-target", "aarch64-linux-gnu.2.17", "-mcpu=baseline", "-fno-sanitize=undefined", "-Wno-date-time", "-fPIC" };
    const strip = [_][]const []const u8{
        &.{ "-O2", "a.o", "-o", "protoc", "-lz" },
        &.{ "-g0", "-O2", "a.cpp", "-o", "a" },
        &.{ "-g", "-g0", "a.o" }, // the last debug flag decides
        &.{ "-x", "c", "-", "-o", "conftest" },
        &.{ "-ggdb0", "a.o" },
    };
    for (strip) |args| try expectArgs(try mem.concat(a, []const u8, &.{ &pre, args, &.{"-s"} }), try compilerArgs(a, "c++", t, args));
    const keep = [_][]const []const u8{
        &.{ "-c", "a.cpp", "-o", "a.o" },     &.{ "-E", "a.cpp" },                   &.{ "-S", "a.cpp", "-o", "a.s" },
        &.{ "-shared", "a.o", "-o", "a.so" }, &.{ "-r", "a.o", "b.o", "-o", "c.o" }, &.{ "-g", "a.o", "-o", "a" },
        &.{ "-g0", "-ggdb3", "a.o" },         &.{ "-gdwarf-4", "a.o" },              &.{"--version"},
        &.{"-print-file-name=libc++.a"},      &.{"-dumpmachine"},                    &.{ "-o", "a", "-lz", "-L", "lib" },
        &.{ "-fsyntax-only", "a.cpp" },       &.{ "-M", "a.cpp" },                   &.{ "-MM", "a.cpp" },
        &.{ "@objects.rsp", "-o", "a" },
    };
    for (keep) |args| try expectArgs(try mem.concat(a, []const u8, &.{ &pre, args }), try compilerArgs(a, "c++", t, args));
    // macOS and Windows executables alike
    const m = try compilerArgs(a, "cc", target.fromGnu("x86_64-apple-darwin").?, &.{ "a.c", "-o", "a" });
    try testing.expectEqualStrings("-s", m[m.len - 1]);
    const w = try compilerArgs(a, "cc", target.fromGnu("x86_64-w64-mingw32").?, &.{ "a.c", "-o", "a.exe" });
    try testing.expectEqualStrings("-s", w[w.len - 1]);
    // Windows DLLs too (D233); not a linux or macOS shared object, not -r
    for ([_][]const u8{ "x86_64-w64-mingw32", "aarch64-w64-mingw32" }) |g| {
        const d = try compilerArgs(a, "cc", target.fromGnu(g).?, &.{ "-shared", "a.o", "-o", "a.dll", "-Wl,--out-implib,liba.dll.a" });
        try testing.expectEqualStrings("-s", d[d.len - 1]);
        const r = try compilerArgs(a, "cc", target.fromGnu(g).?, &.{ "-r", "a.o", "b.o", "-o", "c.o" });
        try testing.expectEqualStrings("c.o", r[r.len - 1]);
    }
    for ([_][]const u8{ "x86_64-linux-gnu", "aarch64-apple-darwin" }) |g| {
        const d = try compilerArgs(a, "cc", target.fromGnu(g).?, &.{ "-shared", "a.o", "-o", "a.so" });
        try testing.expectEqualStrings("a.so", d[d.len - 1]);
    }
}
