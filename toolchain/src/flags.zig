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
fn droppedLinkerOpt(x: []const u8) bool {
    const names = [_][]const u8{ "--allow-multiple-definition", "-allow-multiple-definition", "-zmuldefs", "--disable-auto-import", "-disable-auto-import" };
    for (names) |n| if (mem.eql(u8, x, n)) return true;
    return false;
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

/// `zig cc|c++ -target <t> <defaults> <caller's, rewritten>` after zig's path.
pub fn compilerArgs(a: mem.Allocator, lang: []const u8, t: target.Target, caller: []const []const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    try out.appendSlice(a, &.{ lang, "-target", t.zig });
    try out.appendSlice(a, &defaults);
    switch (t.os) {
        .windows => if (!hasPlainAsm(caller)) try out.appendSlice(a, &objname),
        .linux => try out.appendSlice(a, &linux_pic),
        .macos => {},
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
    try expectArgs(&(pre ++ [_][]const u8{ "-o", "a.exe", "a.c" }), try compilerArgs(arena.allocator(), "cc", t, &.{ "-o", "a.exe", "-Wl,--allow-multiple-definition", "-Wl,--disable-auto-import", "a.c" }));
    try expectArgs(&(pre ++ [_][]const u8{ "-Wl,-z,now", "-Wl,--as-needed" }), try compilerArgs(arena.allocator(), "cc", t, &.{ "-Wl,-allow-multiple-definition,-z,muldefs,-z,now,-zmuldefs", "-Wl,--as-needed" }));
    try expectArgs(&(pre ++ [_][]const u8{ "-Xlinker", "--as-needed", "a.o" }), try compilerArgs(arena.allocator(), "cc", t, &.{ "-Xlinker", "--disable-auto-import", "-Xlinker", "-z", "-Xlinker", "muldefs", "-Xlinker", "--as-needed", "a.o" }));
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
        &.{ "a.c", "-o", "a" },         &.{ "-E", "-c", "a.c" },    &.{ "-M", "-c", "a.c" },
        &.{ "-MM", "-c", "a.c" },       &.{ "-S", "-c", "a.c" },    &.{ "-c", "-" },
        &.{ "-c", "a.o" },
    };
    for (same) |args| try expectArgs(try mem.concat(a, []const u8, &.{ &pre, args }), try compilerArgs(a, "cc", t, args));
}
