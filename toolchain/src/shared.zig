//! The rules shared by libs-zig-pixi, r-zig-pixi and flang-pixi, from the
//! checked-in zig-toolchain-core release (toolchain/vendor/, slice8 D247,
//! D249): its `rewrite`, applied to the caller's words of a `cc` or
//! `c++` wrapper before flags.zig's compilerArgs adds the target, the
//! defaults and libs' own rules. The shared rule groups so far:
//!   - -E with -c (D-23, v0.3.1): every -c dropped, so the words
//!     preprocess, as gcc and clang let -E win; zig would otherwise
//!     compile an object;
//!   - linker options zig cc cannot take (register M-2), out of -Wl, and
//!     -Xlinker (since v0.3.0 also --exclude-libs);
//!   - the driver's -l words (M-5, v0.3.0): `-l <n>` as `-l<n>` on every
//!     target; on Windows targets -lsynchronization, whose import library
//!     only conda-forge's zig has, as -lapi-ms-win-core-synch-l1-2-0,
//!     which both zigs have (slice8 D255; until v0.3.0 flags.zig did it);
//!   - linux and macOS links: -Wl,--strip-debug when nothing asks for
//!     debug info (M-6): no -g word and no input object with debug info
//!     (`debug_inputs`, which main.zig reads from the objects with
//!     core's debug_info.anyInput; unknown, so no strip, when the words
//!     name an @file: it is not read); never on a query (v0.5.1: clang
//!     took the word as an input, so `cc -v` linked; slice10 S10-F18);
//!   - Windows image links: /OPT:NOICF in _LINK_ (M-6) and -Wl,-Brepro
//!     (D-10).
//! Its words and environment pairs go to zig. Not a step of `rewrite`:
//! a query (M-21, v0.5.0: -dumpversion, -dumpmachine, -v, -###, -print-*
//! without an input file) takes the target without the glibc floor
//! (`queryTarget`), since clang's driver rejects `.2.17` there and exits
//! 1 after its answer (slice10 S10-F14). Emscripten (core's E-1, `run`)
//! is not a libs target.
const std = @import("std");
const mem = std.mem;
pub const core = @import("zig_toolchain_core");
const target = @import("target.zig");
const flags = @import("flags.zig");

pub const Shared = struct {
    words: []const []const u8,
    /// environment variables for zig (name, value)
    env: core.Env,
};

pub const Error = error{Refused} || mem.Allocator.Error;

/// Whether core's debug_info.anyInput may be asked: the words name no
/// response file (`@file`), whose objects it would not see.
pub fn canReadInputs(words: []const []const u8) bool {
    for (words) |x| if (x.len > 0 and x[0] == '@') return false;
    return true;
}

/// core's rewrite of `words` for `lang` ("cc" or "c++") and t, after the
/// `-Xarch_<arch> <arg>` pairs are resolved for t (flags.resolveXarch):
/// a rule that drops a word must not leave its -Xarch_ to take the next
/// one (slice8 D273). `link_env`
/// is the caller's _LINK_ (the one variable a shared rule reads so far),
/// `debug_inputs` whether an input object has debug info (null: not
/// known). error.Refused when the shared rules refuse the words (the
/// message is printed).
pub fn rewrite(a: mem.Allocator, lang: []const u8, t: target.Target, link_env: ?[]const u8, debug_inputs: ?bool, words: []const []const u8) Error!Shared {
    const tool: core.Tool = if (mem.eql(u8, lang, "c++")) .cxx else .cc;
    const env: core.Env = if (link_env) |v| try a.dupe([2][]const u8, &.{.{ "_LINK_", v }}) else &.{};
    const resolved = try flags.resolveXarch(a, t, words);
    const r = try core.rewrite(a, tool, t.zig, env, .{ .debug_inputs = debug_inputs }, resolved);
    return switch (r) {
        .out => |o| .{ .words = o.words, .env = o.env },
        // another program's command: core gives one only for an
        // Emscripten target, which target.zig does not have
        .run => {
            std.debug.print("zig-toolchain: zig-toolchain-core gave a command for another program for {s}; libs has no such target\n", .{t.zig});
            return error.Refused;
        },
        .fail => |msg| {
            std.debug.print("zig-toolchain: {s}\n", .{msg});
            return error.Refused;
        },
    };
}

/// t with the -target zig gets for `words` (core's rewrite output): on a
/// query, a linux target without its glibc floor (core's query_words,
/// M-21); t itself otherwise. Only `zig` changes; `dir` keeps naming the
/// sub-prefix.
pub fn queryTarget(t: target.Target, words: []const []const u8) target.Target {
    var q = t;
    q.zig = core.query_words.target(t.zig, words);
    return q;
}

const testing = std.testing;

fn has(words: []const []const u8, w: []const u8) bool {
    for (words) |x| if (mem.eql(u8, x, w)) return true;
    return false;
}

test "Windows image links: -Wl,-Brepro and /OPT:NOICF in _LINK_, the caller's after" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    for ([_][]const u8{ "x86_64-w64-mingw32", "aarch64-w64-mingw32" }) |g| {
        const t = target.fromGnu(g).?;
        const s = try rewrite(a, "cc", t, null, null, &.{ "a.o", "-o", "a.exe" });
        try testing.expect(has(s.words, "-Wl,-Brepro"));
        try testing.expectEqual(@as(usize, 1), s.env.len);
        try testing.expectEqualStrings("_LINK_", s.env[0][0]);
        try testing.expectEqualStrings("/OPT:NOICF", s.env[0][1]);
        const c = try rewrite(a, "c++", t, "/VERBOSE", null, &.{ "-shared", "a.o", "-o", "a.dll" });
        try testing.expectEqualStrings("/OPT:NOICF /VERBOSE", c.env[0][1]);
        // a compile: nothing
        const k = try rewrite(a, "cc", t, null, null, &.{ "-c", "a.c", "-o", "a.o" });
        try testing.expect(!has(k.words, "-Wl,-Brepro"));
        try testing.expectEqual(@as(usize, 0), k.env.len);
    }
}

test "linux and macOS links: --strip-debug only when no input has debug info and no -g" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    for ([_][]const u8{ "x86_64-linux-gnu", "aarch64-apple-darwin" }) |g| {
        const t = target.fromGnu(g).?;
        try testing.expect(has((try rewrite(a, "cc", t, null, false, &.{ "a.o", "-o", "a" })).words, "-Wl,--strip-debug"));
        try testing.expect(!has((try rewrite(a, "cc", t, null, true, &.{ "a.o", "-o", "a" })).words, "-Wl,--strip-debug"));
        try testing.expect(!has((try rewrite(a, "cc", t, null, null, &.{ "a.o", "-o", "a" })).words, "-Wl,--strip-debug"));
        try testing.expect(!has((try rewrite(a, "cc", t, null, false, &.{ "a.o", "-g", "-o", "a" })).words, "-Wl,--strip-debug"));
        try testing.expectEqual(@as(usize, 0), (try rewrite(a, "cc", t, "/X", false, &.{ "a.o", "-o", "a" })).env.len);
    }
}

test "the shared linker table: options zig cc rejects leave -Wl," {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const s = try rewrite(arena.allocator(), "cc", target.fromGnu("x86_64-w64-mingw32").?, null, null, &.{ "-c", "a.c", "-Wl,--allow-multiple-definition" });
    try testing.expect(!has(s.words, "-Wl,--allow-multiple-definition"));
}

test "M-5: -lsynchronization is the API set's import library on Windows, in every spelling; not off Windows" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const api = "-lapi-ms-win-core-synch-l1-2-0";
    for ([_][]const u8{ "x86_64-w64-mingw32", "aarch64-w64-mingw32" }) |g| {
        const t = target.fromGnu(g).?;
        const s = try rewrite(a, "cc", t, null, false, &.{ "a.o", "-luv", "-lsynchronization", "-l", "synchronization", "-Wl,-lsynchronization", "-lsynchronizationx", "-o", "a.exe" });
        const out = try flags.compilerArgs(a, "cc", t, s.words);
        var at: usize = 0;
        while (!mem.eql(u8, out[at], "a.o")) at += 1;
        const want = [_][]const u8{ "a.o", "-luv", api, api, api, "-lsynchronizationx", "-o", "a.exe" };
        for (want, out[at .. at + want.len]) |w, got| try testing.expectEqualStrings(w, got);
    }
    const t = target.fromGnu("x86_64-linux-gnu").?;
    const s = try rewrite(a, "cc", t, null, false, &.{ "a.o", "-lsynchronization", "-l", "m" });
    try testing.expect(has(s.words, "-lsynchronization"));
    try testing.expect(has(s.words, "-lm"));
    try testing.expect(!has(s.words, api));
}

test "D-23: -E with -c preprocesses on every target; a plain -c still compiles" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    for ([_][]const u8{ "x86_64-w64-mingw32", "aarch64-w64-mingw32", "x86_64-linux-gnu", "aarch64-apple-darwin" }) |g| {
        const t = target.fromGnu(g).?;
        const s = try rewrite(a, "cc", t, null, null, &.{ "-E", "-c", "a.c", "-c" });
        try testing.expect(!has(s.words, "-c"));
        try testing.expect(has(s.words, "-E"));
        const out = try flags.compilerArgs(a, "cc", t, s.words);
        try testing.expect(!has(out, "-c"));
        try testing.expect(!has(out, "-o"));
        const c = try flags.compilerArgs(a, "cc", t, (try rewrite(a, "cc", t, null, null, &.{ "-c", "a.c" })).words);
        try testing.expect(has(c, "-c"));
        try testing.expect(has(c, "-o"));
    }
}

test "-Xarch_ pairs resolve before core's rules: a dropped linker option takes no other word with it" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const t = target.fromGnu("x86_64-linux-gnu").?;
    const words = [_][]const u8{ "-Xarch_x86_64", "-Wl,--exclude-libs,ALL", "-Xarch_arm64", "-DB", "-shared", "a.o" };
    const out = try flags.compilerArgs(a, "cc", t, (try rewrite(a, "cc", t, null, null, &words)).words);
    try testing.expect(!has(out, "-DB"));
    try testing.expect(!has(out, "-Xarch_arm64"));
    try testing.expect(has(out, "-shared"));
    for (out) |x| try testing.expect(mem.indexOf(u8, x, "exclude-libs") == null);
}

/// The wrapper's whole path for cc/c++ words: core's rules, then flags.
fn full(a: mem.Allocator, t: target.Target, words: []const []const u8) ![]const []const u8 {
    return flags.compilerArgs(a, "cc", t, (try rewrite(a, "cc", t, null, null, words)).words);
}

test "linker options zig rejects are dropped in every spelling, through the whole path (D120, S7-F28)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const w = target.fromGnu("x86_64-w64-mingw32").?;
    const l = target.fromGnu("x86_64-linux-gnu").?;
    const gone = [_][]const u8{ "allow-multiple-definition", "muldefs", "disable-auto-import", "exclude-libs,", "exclude-libs=", "ALL" };
    const cases = [_]struct { t: target.Target, in: []const []const u8, keep: []const []const u8 }{
        // PostgreSQL's src/template/win32 and meson.build
        .{ .t = w, .in = &.{ "-o", "a.exe", "-Wl,--allow-multiple-definition", "-Wl,--disable-auto-import", "a.c" }, .keep = &.{ "-o", "a.exe", "a.c" } },
        .{ .t = w, .in = &.{ "-Wl,-allow-multiple-definition,-z,muldefs,-z,now,-zmuldefs", "-Wl,--as-needed", "a.o" }, .keep = &.{ "-Wl,-z,now", "-Wl,--as-needed" } },
        .{ .t = w, .in = &.{ "-Xlinker", "--disable-auto-import", "-Xlinker", "-z", "-Xlinker", "muldefs", "-Xlinker", "--as-needed", "a.o" }, .keep = &.{ "-Xlinker", "--as-needed", "a.o" } },
        // CMake's LINKER:--exclude-libs,ALL, the joined form, a -Wl list
        .{ .t = l, .in = &.{ "-shared", "-Wl,--exclude-libs,ALL", "-Wl,--as-needed,--exclude-libs=libz.a:libm.a,-z,now,-exclude-libs,ALL", "a.o" }, .keep = &.{ "-shared", "-Wl,--as-needed,-z,now", "a.o" } },
        // after -Xlinker: the value in the next -Xlinker, or joined
        .{ .t = l, .in = &.{ "-shared", "-Xlinker", "--exclude-libs", "-Xlinker", "ALL", "-Xlinker", "--exclude-libs=ALL", "-Xlinker", "--as-needed", "a.o" }, .keep = &.{ "-shared", "-Xlinker", "--as-needed", "a.o" } },
    };
    for (cases) |c| {
        const out = try full(a, c.t, c.in);
        for (c.keep) |k| try testing.expect(has(out, k));
        for (out) |x| for (gone) |g| if (mem.indexOf(u8, x, g) != null) {
            std.debug.print("left in: {s}\n", .{x});
            return error.TestUnexpectedResult;
        };
    }
    // other options with that prefix stay; so does an -l of that name
    const out = try full(a, l, &.{ "-shared", "-Wl,--exclude-libsx", "-lexclude-libs", "a.o" });
    try testing.expect(has(out, "-Wl,--exclude-libsx"));
    try testing.expect(has(out, "-lexclude-libs"));
}

test canReadInputs {
    try testing.expect(canReadInputs(&.{ "a.o", "-o", "a" }));
    try testing.expect(!canReadInputs(&.{ "@objs.rsp", "-o", "a" }));
}

test "queries take the target without the glibc floor; compiles and other OSes keep theirs (M-21)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const l = target.fromGnu("x86_64-linux-gnu").?;
    for ([_][]const []const u8{ &.{"-dumpversion"}, &.{"-dumpmachine"}, &.{"-v"}, &.{"-print-file-name=libgcc.a"}, &.{ "-O2", "-print-search-dirs" } }) |w| {
        const q = queryTarget(l, (try rewrite(a, "cc", l, null, null, w)).words);
        try testing.expectEqualStrings("x86_64-linux-gnu", q.zig);
        try testing.expectEqualStrings(l.dir, q.dir);
        try testing.expect(has(try flags.compilerArgs(a, "cc", q, w), "x86_64-linux-gnu"));
    }
    for ([_][]const []const u8{ &.{ "-v", "a.c" }, &.{ "-c", "a.c" }, &.{"--version"}, &.{ "-dumpversion", "-" } }) |w|
        try testing.expectEqualStrings("x86_64-linux-gnu.2.17", queryTarget(l, w).zig);
    const m = target.fromGnu("aarch64-apple-darwin").?;
    try testing.expectEqualStrings(m.zig, queryTarget(m, &.{"-dumpversion"}).zig);
    const w = target.fromGnu("x86_64-w64-mingw32").?;
    try testing.expectEqualStrings(w.zig, queryTarget(w, &.{"-dumpversion"}).zig);
}
