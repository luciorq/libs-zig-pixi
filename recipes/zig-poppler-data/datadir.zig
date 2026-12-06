//! zig-poppler-data's second package test: what pdftools' Makevars.win
//! asks pkg-config for resolves to the installed data in the test env.
//!
//!   zig run --cache-dir .zig-local-cache datadir.zig -- <dir>
//!
//! <dir> is the sub-prefix directory, the zig triple without the floor
//! (x86_64-windows-gnu, x86_64-linux-gnu, aarch64-macos, ...; slice7
//! D171). With PKG_CONFIG_LIBDIR set to <envdir>/zig-libs/<dir>/lib/
//! pkgconfig (<envdir> is $PREFIX/Library for a Windows <dir>, else
//! $PREFIX, slice7 D168):
//!   1. `pkgconf --variable=poppler_datadir poppler-data` names an existing
//!      directory holding cMap/, cidToUnicode/, nameToUnicode/ and
//!      unicodeMap/ (with cMap/Adobe-Japan1/UniJIS-UCS2-H and
//!      cidToUnicode/Adobe-Japan1, the files tests/smoke/poppler-data.cpp
//!      reads), and it is inside the sub-prefix;
//!   2. `pkgconf --cflags poppler-data` is -DPOPPLER_DATADIR=<that path>
//!      (upstream's Cflags, as Rtools45's .pc);
//!   3. `pkgconf --libs poppler-data` is empty (data only).
//! Exit 0 when everything passes, 1 otherwise, 2 on usage.
const std = @import("std");
const mem = std.mem;
const Io = std.Io;

var failures: usize = 0;

fn failed(comptime fmt: []const u8, args: anytype) void {
    std.debug.print("datadir: FAIL " ++ fmt ++ "\n", args);
    failures += 1;
}

fn note(comptime fmt: []const u8, args: anytype) void {
    std.debug.print("datadir: " ++ fmt ++ "\n", args);
}

fn isDir(io: Io, path: []const u8) bool {
    var d = Io.Dir.cwd().openDir(io, path, .{}) catch return false;
    d.close(io);
    return true;
}

fn isFile(io: Io, path: []const u8) bool {
    Io.Dir.cwd().access(io, path, .{}) catch return false;
    return !isDir(io, path);
}

fn pkgconf(a: mem.Allocator, io: Io, env: anytype, args: []const []const u8) ![]const u8 {
    var argv: std.ArrayList([]const u8) = .empty;
    try argv.append(a, "pkgconf");
    try argv.appendSlice(a, args);
    const r = try std.process.run(a, io, .{ .argv = argv.items, .environ_map = env });
    if (r.stderr.len > 0) std.debug.print("{s}", .{r.stderr});
    const out = mem.trim(u8, r.stdout, " \t\r\n");
    note("{s}: '{s}'", .{ try mem.join(a, " ", argv.items), out });
    if (!r.term.success()) failed("{s}: {f}", .{ try mem.join(a, " ", argv.items), r.term });
    return out;
}

/// `path` with '\' as '/' and every `x/..` and `.` component removed, so
/// pkgconf's ${pcfiledir}/../../share/poppler compares with the sub-prefix.
fn normalize(a: mem.Allocator, path: []const u8) ![]const u8 {
    const p = try a.dupe(u8, path);
    mem.replaceScalar(u8, p, '\\', '/');
    var parts: std.ArrayList([]const u8) = .empty;
    var it = mem.splitScalar(u8, p, '/');
    while (it.next()) |c| {
        if (c.len == 0 and parts.items.len > 0) continue;
        if (mem.eql(u8, c, ".")) continue;
        if (mem.eql(u8, c, "..") and parts.items.len > 1) {
            _ = parts.pop();
            continue;
        }
        try parts.append(a, c);
    }
    return mem.join(a, "/", parts.items);
}

pub fn main(init: std.process.Init) !u8 {
    const a = init.arena.allocator();
    const io = init.io;
    const env = init.environ_map;
    const args: []const []const u8 = try init.minimal.args.toSlice(a);
    if (args.len != 2) {
        std.debug.print("usage: datadir <dir>\n", .{});
        return 2;
    }
    const triple = args[1];
    const windows = mem.indexOf(u8, triple, "-windows") != null;
    const prefix = env.get("PREFIX") orelse {
        std.debug.print("datadir: PREFIX is not set (run under rattler-build test)\n", .{});
        return 2;
    };
    const sub = try std.fs.path.join(a, if (windows) &.{ prefix, "Library", "zig-libs", triple } else &.{ prefix, "zig-libs", triple });
    const pcdir = try std.fs.path.join(a, &.{ sub, "lib", "pkgconfig" });
    var child_env = try env.clone(a);
    try child_env.put("PKG_CONFIG_LIBDIR", pcdir);
    note("PKG_CONFIG_LIBDIR={s}", .{pcdir});

    // 1. the variable
    const dir = try pkgconf(a, io, &child_env, &.{ "--variable=poppler_datadir", "poppler-data" });
    if (dir.len == 0) {
        failed("poppler_datadir is empty", .{});
        return 1;
    }
    if (isDir(io, dir)) note("exists: {s}", .{dir}) else failed("no such directory {s}", .{dir});
    for ([_][]const u8{ "cMap", "cidToUnicode", "nameToUnicode", "unicodeMap" }) |s| {
        const p = try std.fs.path.join(a, &.{ dir, s });
        if (isDir(io, p)) note("exists: {s}", .{p}) else failed("no such directory {s}", .{p});
    }
    for ([_][]const []const u8{ &.{ "cMap", "Adobe-Japan1", "UniJIS-UCS2-H" }, &.{ "cidToUnicode", "Adobe-Japan1" } }) |parts| {
        var l: std.ArrayList([]const u8) = .empty;
        try l.append(a, dir);
        try l.appendSlice(a, parts);
        const p = try std.fs.path.join(a, l.items);
        if (isFile(io, p)) note("exists: {s}", .{p}) else failed("no such file {s}", .{p});
    }
    const want = try normalize(a, try std.fs.path.join(a, &.{ sub, "share", "poppler" }));
    const got = try normalize(a, dir);
    if (mem.eql(u8, got, want)) note("is {s}", .{want}) else failed("poppler_datadir {s} is not {s}", .{ got, want });

    // 2. Cflags, 3. Libs
    const cflags = try pkgconf(a, io, &child_env, &.{ "--cflags", "poppler-data" });
    const want_cflags = try std.fmt.allocPrint(a, "-DPOPPLER_DATADIR={s}", .{dir});
    if (!mem.eql(u8, cflags, want_cflags)) failed("Cflags '{s}', want '{s}'", .{ cflags, want_cflags });
    const libs = try pkgconf(a, io, &child_env, &.{ "--libs", "poppler-data" });
    if (libs.len != 0) failed("Libs '{s}', want none", .{libs});

    if (failures > 0) {
        note("{d} failure(s)", .{failures});
        return 1;
    }
    note("all checks passed", .{});
    return 0;
}
