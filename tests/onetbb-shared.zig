//! onetbb-shared: zig-onetbb's test of its shared libraries, the files
//! RcppParallel's system-TBB mode loads and links (CONTRACT "zig-onetbb",
//! slice10 D312). pkgtest2 checks the static archives; pkgtest2 itself
//! stays as it is (any change makes every package DIFFERS, slice9 D284),
//! so this is a file of its own, after tests/openblas-shared.zig. The
//! recipe runs it as one plain command for bash and cmd.exe:
//!
//!   zig run --cache-dir .zig-local-cache zig-libs-tests/onetbb-shared.zig
//!     -- <zig triple> zig-libs-tests/smoke/onetbb-dl.c
//!
//! with `zig` and `llvm-tools` in the test's build requirements and
//! $PREFIX the installed test prefix. In <sub-prefix>/lib/shared it checks,
//! for tbb and tbbmalloc each:
//!   1. the file: libtbb.so.12 and libtbbmalloc.so.2 (linux, with
//!      libtbb.so and libtbbmalloc.so), libtbb.12.dylib and
//!      libtbbmalloc.2.dylib (macOS, with libtbb.dylib and
//!      libtbbmalloc.dylib), tbb.dll and tbbmalloc.dll (Windows, with
//!      libtbb.dll.a and libtbbmalloc.dll.a, which name those DLLs;
//!      slice10 D318); its format and machine are
//!      the triple's; no build path in it (pkgtest2's markers);
//!   2. the exports: TBB_runtime_interface_version (tbb), scalable_malloc,
//!      scalable_free, scalable_realloc (tbbmalloc);
//!   3. what it needs: system libraries only (linux NEEDED libc, libm,
//!      libpthread, libdl, librt, the loader; no GLIBC_ symbol version above
//!      2.17; the soname is the file name; no RPATH or RUNPATH; a
//!      FINI_ARRAY and a __cxa_finalize reference (S10-F32); macOS
//!      dylibs under /usr/lib/ or /System/Library/, install name
//!      @rpath/<file>, minos 13.0 or lower; Windows system DLLs only);
//!   4. the loader program (smoke/onetbb-dl.c) built for the triple loads
//!      both libraries by full path where the host runs the triple (same
//!      OS and arch), calls tbbmalloc and tbb through them, unloads both,
//!      returns (an exit crash fails it) and prints OK.
//!      Elsewhere it is built only.
//! Exit 0 when everything passes, 1 otherwise, 2 on usage.
const std = @import("std");
const builtin = @import("builtin");
const mem = std.mem;
const Io = std.Io;

var failures: usize = 0;
fn failed(comptime fmt: []const u8, args: anytype) void {
    failures += 1;
    std.debug.print("onetbb-shared: FAIL " ++ fmt ++ "\n", args);
}
fn note(comptime fmt: []const u8, args: anytype) void {
    std.debug.print("onetbb-shared: " ++ fmt ++ "\n", args);
}

/// a build path in a binary (pkgtest2's buildPathIn, slice1 D22)
pub fn buildPathIn(data: []const u8) ?[]const u8 {
    for ([_][]const u8{ "rattler-build_", "/bld/" }) |m| if (mem.indexOf(u8, data, m) != null) return m;
    var i: usize = 0;
    while (mem.indexOfPos(u8, data, i, "zig-")) |at| {
        var j = at + 4;
        while (j < data.len and std.ascii.isLower(data[j])) j += 1;
        if (mem.startsWith(u8, data[j..], "-cache")) return "zig-*-cache";
        i = at + 4;
    }
    return null;
}

pub fn allowedDll(name: []const u8) bool {
    var buf: [128]u8 = undefined;
    if (name.len > buf.len) return false;
    const l = std.ascii.lowerString(&buf, name);
    for ([_][]const u8{ "kernel32.dll", "advapi32.dll", "ntdll.dll", "msvcrt.dll", "ucrtbase.dll" }) |x|
        if (mem.eql(u8, l, x)) return true;
    return mem.startsWith(u8, l, "api-ms-win-");
}

pub fn allowedNeeded(name: []const u8) bool {
    for ([_][]const u8{ "libc.so.6", "libm.so.6", "libpthread.so.0", "libdl.so.2", "librt.so.1", "ld-linux-x86-64.so.2", "ld-linux-aarch64.so.1" }) |x|
        if (mem.eql(u8, name, x)) return true;
    return false;
}

/// the highest GLIBC_2.<minor> in llvm-readelf --dyn-syms output
pub fn maxGlibcMinor(out: []const u8) u32 {
    var best: u32 = 0;
    var i: usize = 0;
    while (mem.indexOfPos(u8, out, i, "GLIBC_2.")) |p| {
        var j = p + 8;
        var v: u32 = 0;
        while (j < out.len and std.ascii.isDigit(out[j])) : (j += 1) v = v * 10 + (out[j] - '0');
        if (v > best) best = v;
        i = j;
    }
    return best;
}

fn run(a: mem.Allocator, io: Io, argv: []const []const u8) ![]const u8 {
    const r = try std.process.run(a, io, .{ .argv = argv });
    if (!r.term.success()) {
        failed("{s}: {f}\n{s}", .{ try mem.join(a, " ", argv), r.term, r.stderr });
        return "";
    }
    return r.stdout;
}

fn usage() u8 {
    std.debug.print("usage: onetbb-shared <zig triple> <loader source>\n", .{});
    return 2;
}

const Os = enum { linux, macos, windows };

/// one shared library: its file, the name the linker finds, its exports
const Lib = struct { file: []const u8, dev: []const u8, exports: []const []const u8 };

fn libs(os: Os) [2]Lib {
    const malloc_exports: []const []const u8 = &.{ "scalable_malloc", "scalable_free", "scalable_realloc" };
    const tbb_exports: []const []const u8 = &.{"TBB_runtime_interface_version"};
    return switch (os) {
        .linux => .{
            .{ .file = "libtbbmalloc.so.2", .dev = "libtbbmalloc.so", .exports = malloc_exports },
            .{ .file = "libtbb.so.12", .dev = "libtbb.so", .exports = tbb_exports },
        },
        .macos => .{
            .{ .file = "libtbbmalloc.2.dylib", .dev = "libtbbmalloc.dylib", .exports = malloc_exports },
            .{ .file = "libtbb.12.dylib", .dev = "libtbb.dylib", .exports = tbb_exports },
        },
        .windows => .{
            .{ .file = "tbbmalloc.dll", .dev = "libtbbmalloc.dll.a", .exports = malloc_exports },
            .{ .file = "tbb.dll", .dev = "libtbb.dll.a", .exports = tbb_exports },
        },
    };
}

fn checkLib(a: mem.Allocator, io: Io, os: Os, arch: std.Target.Cpu.Arch, libdir: []const u8, l: Lib) !void {
    const lib = try std.fs.path.join(a, &.{ libdir, l.file });
    // 1. the file and the name the linker finds
    const image = Io.Dir.cwd().readFileAlloc(io, lib, a, .limited(1 << 30)) catch |e| {
        failed("{s}: {t}", .{ lib, e });
        return;
    };
    const dev_path = try std.fs.path.join(a, &.{ libdir, l.dev });
    Io.Dir.cwd().access(io, dev_path, .{}) catch failed("no {s} in {s}", .{ l.dev, libdir });
    // Windows: the import library names the DLL a consumer will import
    // (tbb.dll, not upstream's libtbb12.dll; D318)
    if (os == .windows) {
        const implib = Io.Dir.cwd().readFileAlloc(io, dev_path, a, .limited(1 << 26)) catch "";
        if (mem.indexOf(u8, implib, l.file) == null) failed("{s} does not name {s}", .{ l.dev, l.file }) else note("{s} names {s}", .{ l.dev, l.file });
    }
    const machine_ok = switch (os) {
        .linux => image.len > 20 and mem.eql(u8, image[0..4], "\x7fELF") and mem.readInt(u16, image[18..20], .little) == @as(u16, if (arch == .x86_64) 62 else 183),
        .macos => image.len > 8 and mem.readInt(u32, image[0..4], .little) == 0xfeedfacf and mem.readInt(u32, image[4..8], .little) == @as(u32, if (arch == .x86_64) 0x01000007 else 0x0100000c),
        .windows => blk: {
            if (image.len < 0x40 or !mem.eql(u8, image[0..2], "MZ")) break :blk false;
            const pe = mem.readInt(u32, image[0x3c..0x40], .little);
            if (pe + 6 > image.len) break :blk false;
            break :blk mem.readInt(u16, image[pe + 4 ..][0..2], .little) == @as(u16, if (arch == .x86_64) 0x8664 else 0xaa64);
        },
    };
    if (!machine_ok) failed("{s}: not a {t} image for {t}", .{ l.file, os, arch }) else note("{s}: {t} {t}, {d} bytes", .{ l.file, os, arch, image.len });
    if (buildPathIn(image)) |m| failed("{s} holds a build path ({s})", .{ l.file, m }) else note("{s}: no build path", .{l.file});

    // 2. exports
    var exports: std.StringHashMapUnmanaged(void) = .empty;
    switch (os) {
        .linux, .macos => {
            const out = try run(a, io, if (os == .linux)
                &.{ "llvm-nm", "-D", "--defined-only", "--extern-only", "--format=just-symbols", lib }
            else
                &.{ "llvm-nm", "--defined-only", "--extern-only", "--format=just-symbols", lib });
            var it = mem.tokenizeAny(u8, out, "\r\n");
            while (it.next()) |s| try exports.put(a, if (os == .macos and s.len > 1 and s[0] == '_') s[1..] else s, {});
        },
        .windows => {
            const out = try run(a, io, &.{ "llvm-readobj", "--coff-exports", lib });
            var it = mem.tokenizeAny(u8, out, "\r\n");
            while (it.next()) |s| {
                const t = mem.trim(u8, s, " ");
                if (mem.startsWith(u8, t, "Name: ")) try exports.put(a, t[6..], {});
            }
        },
    }
    for (l.exports) |n| if (!exports.contains(n)) failed("{s}: {s} not exported", .{ l.file, n });
    note("{s}: {d} exports", .{ l.file, exports.count() });

    // 3. what it needs
    switch (os) {
        .linux => {
            const needed = try run(a, io, &.{ "llvm-readobj", "--needed-libs", lib });
            var n: usize = 0;
            var it = mem.tokenizeAny(u8, needed, "\r\n");
            while (it.next()) |s| {
                const t = mem.trim(u8, s, " ");
                if (!mem.startsWith(u8, t, "lib") and !mem.startsWith(u8, t, "ld-")) continue;
                n += 1;
                if (!allowedNeeded(t)) failed("{s}: NEEDED {s}: not a system library", .{ l.file, t });
            }
            const dyn = try run(a, io, &.{ "llvm-readobj", "--dynamic-table", lib });
            const want = try std.fmt.allocPrint(a, "Library soname: [{s}]", .{l.file});
            if (mem.indexOf(u8, dyn, want) == null) failed("{s}: soname is not {s}", .{ l.file, l.file });
            if (mem.indexOf(u8, dyn, "RPATH") != null or mem.indexOf(u8, dyn, "RUNPATH") != null) failed("{s}: RPATH or RUNPATH set", .{l.file});
            // the destructors a library registers with __cxa_atexit must
            // run at dlclose: a .fini_array entry calling __cxa_finalize
            // (gcc's crtbeginS.o; zig-toolchain-core's dso_fini shim),
            // else glibc runs them at exit after the code is unmapped
            // (slice10 S10-F32)
            if (mem.indexOf(u8, dyn, "FINI_ARRAY") == null) failed("{s}: no FINI_ARRAY (no __cxa_finalize at dlclose)", .{l.file});
            const syms = try run(a, io, &.{ "llvm-readelf", "--dyn-syms", "-W", lib });
            if (mem.indexOf(u8, syms, "__cxa_finalize") == null) failed("{s}: does not reference __cxa_finalize", .{l.file});
            const minor = maxGlibcMinor(syms);
            if (minor > 17) failed("{s}: needs GLIBC_2.{d} (floor 2.17)", .{ l.file, minor });
            note("{s}: {d} NEEDED, all system; highest GLIBC_2.{d}", .{ l.file, n, minor });
        },
        .macos => {
            const id_want = try std.fmt.allocPrint(a, "@rpath/{s}", .{l.file});
            const used = try run(a, io, &.{ "llvm-objdump", "--macho", "--dylibs-used", lib });
            var it = mem.tokenizeAny(u8, used, "\r\n");
            _ = it.next(); // the file name line
            var n: usize = 0;
            while (it.next()) |s| {
                const t = mem.trim(u8, s, " \t");
                const path = t[0 .. mem.indexOf(u8, t, " (") orelse t.len];
                // the list starts with the library's own install name
                // (LC_ID_DYLIB), checked below
                if (mem.eql(u8, path, id_want)) continue;
                n += 1;
                if (!(mem.startsWith(u8, path, "/usr/lib/") or mem.startsWith(u8, path, "/System/Library/"))) failed("{s}: loads {s}: not a system library", .{ l.file, path });
            }
            const id = try run(a, io, &.{ "llvm-objdump", "--macho", "--dylib-id", lib });
            if (mem.indexOf(u8, id, id_want) == null) failed("{s}: install name is not {s}:\n{s}", .{ l.file, id_want, id });
            const hdr = try run(a, io, &.{ "llvm-objdump", "--macho", "--private-headers", lib });
            if (mem.indexOf(u8, hdr, "minos ")) |p| {
                const rest = hdr[p + 6 ..];
                const end = mem.indexOfAny(u8, rest, "\r\n") orelse rest.len;
                const v = mem.trim(u8, rest[0..end], " ");
                const major = std.fmt.parseInt(u32, v[0 .. mem.indexOfScalar(u8, v, '.') orelse v.len], 10) catch 99;
                if (major > 13) failed("{s}: minos {s} (floor 13.0)", .{ l.file, v }) else note("{s}: {d} dylib(s), all system; minos {s}", .{ l.file, n, v });
            } else failed("{s}: no minos in the load commands", .{l.file});
        },
        .windows => {
            const imp = try run(a, io, &.{ "llvm-readobj", "--coff-imports", lib });
            var n: usize = 0;
            var it = mem.tokenizeAny(u8, imp, "\r\n");
            while (it.next()) |s| {
                const t = mem.trim(u8, s, " ");
                if (!mem.startsWith(u8, t, "Name: ")) continue;
                n += 1;
                if (!allowedDll(t[6..])) failed("{s}: imports {s}: not a system DLL", .{ l.file, t[6..] });
            }
            note("{s}: {d} imported DLL(s), all system", .{ l.file, n });
        },
    }
}

pub fn main(init: std.process.Init) !u8 {
    const a = init.arena.allocator();
    const io = init.io;
    const env = init.environ_map;
    const zig_exe: []const u8 = if (env.get("ZIG_BIN")) |z| (if (z.len > 0) z else "zig") else "zig";
    const args: []const []const u8 = try init.minimal.args.toSlice(a);
    if (args.len != 3) return usage();
    const triple = args[1];
    const src = args[2];
    const arch: std.Target.Cpu.Arch = if (mem.startsWith(u8, triple, "x86_64-")) .x86_64 else if (mem.startsWith(u8, triple, "aarch64-")) .aarch64 else return usage();
    const os: Os = if (mem.indexOf(u8, triple, "-windows") != null) .windows else if (mem.indexOf(u8, triple, "-macos") != null) .macos else if (mem.indexOf(u8, triple, "-linux") != null) .linux else return usage();
    const prefix = env.get("PREFIX") orelse {
        std.debug.print("onetbb-shared: PREFIX is not set (run under rattler-build test)\n", .{});
        return 2;
    };
    // the sub-prefix directory: the triple without the floor
    const dash = mem.lastIndexOfScalar(u8, triple, '-').?;
    const dot = mem.indexOfScalarPos(u8, triple, dash, '.') orelse triple.len;
    const dir = triple[0..dot];
    const libdir = try std.fs.path.join(a, if (os == .windows) &.{ prefix, "Library", "zig-libs", dir, "lib", "shared" } else &.{ prefix, "zig-libs", dir, "lib", "shared" });
    note("host {t}-{t}, libraries in {s}", .{ builtin.os.tag, builtin.cpu.arch, libdir });
    const ls = libs(os);
    for (ls) |l| try checkLib(a, io, os, arch, libdir, l);

    // 4. the loader program
    const exe: []const u8 = if (os == .windows) "onetbb-dl.exe" else "onetbb-dl";
    var argv: std.ArrayList([]const u8) = .empty;
    try argv.appendSlice(a, &.{ zig_exe, "cc", "-target", triple, "-O2", src, "-o", exe });
    if (os == .linux) try argv.append(a, "-ldl");
    var child_env = try env.clone(a);
    _ = child_env.swapRemove("ZIG_LIBCXX");
    var child = try std.process.spawn(io, .{ .argv = argv.items, .environ_map = &child_env });
    const term = try child.wait(io);
    if (!term.success()) {
        failed("zig cc {s}: {f}", .{ src, term });
    } else {
        const host_ok = switch (os) {
            .linux => builtin.os.tag == .linux,
            .macos => builtin.os.tag == .macos,
            .windows => builtin.os.tag == .windows,
        } and builtin.cpu.arch == arch;
        if (host_ok) {
            const cwd_path = try std.process.currentPathAlloc(io, a);
            const r = try std.process.run(a, io, .{ .argv = &.{
                try std.fs.path.join(a, &.{ cwd_path, exe }),
                try std.fs.path.join(a, &.{ libdir, ls[0].file }),
                try std.fs.path.join(a, &.{ libdir, ls[1].file }),
            } });
            std.debug.print("{s}{s}", .{ r.stdout, r.stderr });
            var ok_line = false;
            var lines = mem.tokenizeAny(u8, r.stdout, "\r\n");
            while (lines.next()) |s| if (mem.eql(u8, s, "OK")) {
                ok_line = true;
            };
            if (!r.term.success() or !ok_line) failed("{s}: {f}, OK line {}", .{ exe, r.term, ok_line }) else note("{s} ran: OK", .{exe});
        } else note("{s} built, not run: host is {t}-{t}", .{ exe, builtin.os.tag, builtin.cpu.arch });
    }

    if (failures > 0) {
        note("{d} failure(s)", .{failures});
        return 1;
    }
    note("all checks passed", .{});
    return 0;
}

const testing = std.testing;

test "allowedDll and allowedNeeded" {
    try testing.expect(allowedDll("KERNEL32.dll"));
    try testing.expect(allowedDll("api-ms-win-crt-runtime-l1-1-0.dll"));
    try testing.expect(!allowedDll("libc++.dll"));
    try testing.expect(allowedNeeded("libpthread.so.0"));
    try testing.expect(!allowedNeeded("libstdc++.so.6"));
}
test "buildPathIn" {
    try testing.expect(buildPathIn("x/rattler-build_zig-onetbb_1/work") != null);
    try testing.expect(buildPathIn("a .zig-global-cache/o b") != null);
    try testing.expect(buildPathIn("zig-onetbb zig-libs") == null);
}
test "maxGlibcMinor" {
    try testing.expectEqual(@as(u32, 17), maxGlibcMinor("x@GLIBC_2.2.5 y@GLIBC_2.17 z@GLIBC_2.3"));
    try testing.expectEqual(@as(u32, 0), maxGlibcMinor("none"));
}
