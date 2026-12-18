//! openblas-shared: zig-openblas's test of its one shared library, the file
//! R's BLAS dispatcher loads (CONTRACT "zig-openblas", slice8 D275; slice10
//! D297). pkgtest2 checks the static archive; pkgtest2 itself stays as it
//! is (any change makes every package DIFFERS, slice9 D284), so this is a
//! file of its own. The recipe runs it as one plain command for bash and
//! cmd.exe:
//!
//!   zig run --cache-dir .zig-local-cache zig-libs-tests/openblas-shared.zig
//!     -- <zig triple> zig-libs-tests/smoke/openblas-dl.c
//!
//! with `zig` and `llvm-tools` in the test's build requirements and
//! $PREFIX the installed test prefix. In <sub-prefix>/lib it checks:
//!   1. the file: libopenblas_zig.so.0 (linux, with libopenblas_zig.so ->
//!      it), libopenblas_zig.0.dylib (macOS, with libopenblas_zig.dylib),
//!      libopenblas_zig.dll and libopenblas_zig.dll.a (Windows); its
//!      format and machine are the triple's; no build path in it
//!      (pkgtest2's markers: rattler-build_, /bld/, zig-*-cache; the
//!      recipe turns rattler-build's binary relocation off, so nothing
//!      would replace one);
//!   2. the exports: the 77 BLAS names R's dispatcher takes (R 4.6.2's
//!      Rblas.def plus dsdot_), cblas_dgemm, openblas_get_config and
//!      openblas_set_num_threads are there; no internal name (gotoblas*,
//!      a kernel of one core such as dgemm_kernel_HASWELL);
//!   3. what it needs from the system only: linux NEEDED libc, libm,
//!      libpthread, libdl, the loader, no GLIBC_ symbol version above 2.17,
//!      soname libopenblas_zig.so.0, no RPATH or RUNPATH; macOS every
//!      dylib under /usr/lib/ or /System/Library/, install name
//!      @rpath/libopenblas_zig.0.dylib, minos 13.0 or lower; Windows
//!      imports system DLLs only (KERNEL32, ADVAPI32, ntdll, msvcrt,
//!      ucrtbase, api-ms-win-*);
//!   4. the loader program (smoke/openblas-dl.c) built for the triple
//!      loads the library by full path where the host runs the triple
//!      (same OS and arch), resolves the 77 names, calls dgemm_, zdotc_
//!      and zdotu_ through it and prints OK. Elsewhere it is built only.
//! Exit 0 when everything passes, 1 otherwise, 2 on usage.
const std = @import("std");
const builtin = @import("builtin");
const mem = std.mem;
const Io = std.Io;

var failures: usize = 0;
fn failed(comptime fmt: []const u8, args: anytype) void {
    failures += 1;
    std.debug.print("openblas-shared: FAIL " ++ fmt ++ "\n", args);
}
fn note(comptime fmt: []const u8, args: anytype) void {
    std.debug.print("openblas-shared: " ++ fmt ++ "\n", args);
}

/// R 4.6.2's Rblas.def plus dsdot_ (r-zig-pixi zigbuild/rblas/names.zig)
pub const r_names = [_][]const u8{
    "dasum_",  "daxpy_",  "dcabs1_", "dcopy_",  "ddot_",    "dgbmv_",  "dgemm_", "dgemmtr_", "dgemv_",
    "dger_",   "dnrm2_",  "drot_",   "drotg_",  "drotm_",   "drotmg_", "dsbmv_", "dscal_",   "dsdot_",
    "dspmv_",  "dspr2_",  "dspr_",   "dswap_",  "dsymm_",   "dsymv_",  "dsyr2_", "dsyr2k_",  "dsyr_",
    "dsyrk_",  "dtbmv_",  "dtbsv_",  "dtpmv_",  "dtpsv_",   "dtrmm_",  "dtrmv_", "dtrsm_",   "dtrsv_",
    "dzasum_", "dznrm2_", "idamax_", "izamax_", "lsame_",   "zaxpy_",  "zcopy_", "zdotc_",   "zdotu_",
    "zdrot_",  "zdscal_", "zgbmv_",  "zgemm_",  "zgemmtr_", "zgemv_",  "zgerc_", "zgeru_",   "zhbmv_",
    "zhemm_",  "zhemv_",  "zher2_",  "zher2k_", "zher_",    "zherk_",  "zhpmv_", "zhpr2_",   "zhpr_",
    "zrotg_",  "zscal_",  "zswap_",  "zsymm_",  "zsyr2k_",  "zsyrk_",  "ztbmv_", "ztbsv_",   "ztpmv_",
    "ztpsv_",  "ztrmm_",  "ztrmv_",  "ztrsm_",  "ztrsv_",
};
const more_names = [_][]const u8{ "cblas_dgemm", "openblas_get_config", "openblas_set_num_threads", "openblas_get_corename" };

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

/// an export that is OpenBLAS-internal: gotoblas*, or a name with a core
/// suffix in capitals (dgemm_kernel_HASWELL, ...)
pub fn internalName(n: []const u8) bool {
    if (mem.indexOf(u8, n, "gotoblas") != null) return true;
    if (mem.lastIndexOfScalar(u8, n, '_')) |u| {
        const tail = n[u + 1 ..];
        if (tail.len >= 3) {
            for (tail) |ch| if (!(std.ascii.isUpper(ch) or std.ascii.isDigit(ch))) return false;
            return true;
        }
    }
    return false;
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
    std.debug.print("usage: openblas-shared <zig triple> <loader source>\n", .{});
    return 2;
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
    const Os = enum { linux, macos, windows };
    const os: Os = if (mem.indexOf(u8, triple, "-windows") != null) .windows else if (mem.indexOf(u8, triple, "-macos") != null) .macos else if (mem.indexOf(u8, triple, "-linux") != null) .linux else return usage();
    const prefix = env.get("PREFIX") orelse {
        std.debug.print("openblas-shared: PREFIX is not set (run under rattler-build test)\n", .{});
        return 2;
    };
    // the sub-prefix directory: the triple without the floor
    const dash = mem.lastIndexOfScalar(u8, triple, '-').?;
    const dot = mem.indexOfScalarPos(u8, triple, dash, '.') orelse triple.len;
    const dir = triple[0..dot];
    const libdir = try std.fs.path.join(a, if (os == .windows) &.{ prefix, "Library", "zig-libs", dir, "lib" } else &.{ prefix, "zig-libs", dir, "lib" });
    const name: []const u8 = switch (os) {
        .linux => "libopenblas_zig.so.0",
        .macos => "libopenblas_zig.0.dylib",
        .windows => "libopenblas_zig.dll",
    };
    const lib = try std.fs.path.join(a, &.{ libdir, name });
    note("host {t}-{t}, library {s}", .{ builtin.os.tag, builtin.cpu.arch, lib });

    // 1. the file and its companions
    const image = Io.Dir.cwd().readFileAlloc(io, lib, a, .limited(1 << 30)) catch |e| {
        failed("{s}: {t}", .{ lib, e });
        return 1;
    };
    const companion: []const u8 = switch (os) {
        .linux => "libopenblas_zig.so",
        .macos => "libopenblas_zig.dylib",
        .windows => "libopenblas_zig.dll.a",
    };
    Io.Dir.cwd().access(io, try std.fs.path.join(a, &.{ libdir, companion }), .{}) catch failed("no {s} in {s}", .{ companion, libdir });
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
    if (!machine_ok) failed("{s}: not a {t} image for {t}", .{ name, os, arch }) else note("{s}: {t} {t}, {d} bytes", .{ name, os, arch, image.len });
    if (buildPathIn(image)) |m| failed("{s} holds a build path ({s})", .{ name, m }) else note("{s}: no build path", .{name});

    // 2. exports
    var exports: std.StringHashMapUnmanaged(void) = .empty;
    switch (os) {
        .linux, .macos => {
            const out = try run(a, io, if (os == .linux)
                &.{ "llvm-nm", "-D", "--defined-only", "--extern-only", "--format=just-symbols", lib }
            else
                &.{ "llvm-nm", "--defined-only", "--extern-only", "--format=just-symbols", lib });
            var it = mem.tokenizeAny(u8, out, "\r\n");
            while (it.next()) |l| try exports.put(a, if (os == .macos and l.len > 1 and l[0] == '_') l[1..] else l, {});
        },
        .windows => {
            const out = try run(a, io, &.{ "llvm-readobj", "--coff-exports", lib });
            var it = mem.tokenizeAny(u8, out, "\r\n");
            while (it.next()) |l| {
                const t = mem.trim(u8, l, " ");
                if (mem.startsWith(u8, t, "Name: ")) try exports.put(a, t[6..], {});
            }
        },
    }
    var missing: usize = 0;
    for (r_names) |n| if (!exports.contains(n)) {
        missing += 1;
        failed("{s} not exported", .{n});
    };
    for (more_names) |n| if (!exports.contains(n)) failed("{s} not exported", .{n});
    var internal: usize = 0;
    var eit = exports.keyIterator();
    while (eit.next()) |k| if (internalName(k.*)) {
        internal += 1;
        if (internal <= 10) failed("internal name exported: {s}", .{k.*});
    };
    note("{d} exports; {d} of {d} R names; {d} internal", .{ exports.count(), r_names.len - missing, r_names.len, internal });

    // 3. what it needs
    switch (os) {
        .linux => {
            const needed = try run(a, io, &.{ "llvm-readobj", "--needed-libs", lib });
            var n: usize = 0;
            var it = mem.tokenizeAny(u8, needed, "\r\n");
            while (it.next()) |l| {
                const t = mem.trim(u8, l, " ");
                if (!mem.startsWith(u8, t, "lib") and !mem.startsWith(u8, t, "ld-")) continue;
                n += 1;
                if (!allowedNeeded(t)) failed("NEEDED {s}: not a system library", .{t});
            }
            const dyn = try run(a, io, &.{ "llvm-readobj", "--dynamic-table", lib });
            if (mem.indexOf(u8, dyn, "Library soname: [libopenblas_zig.so.0]") == null) failed("soname is not libopenblas_zig.so.0", .{});
            if (mem.indexOf(u8, dyn, "RPATH") != null or mem.indexOf(u8, dyn, "RUNPATH") != null) failed("RPATH or RUNPATH set", .{});
            const syms = try run(a, io, &.{ "llvm-readelf", "--dyn-syms", "-W", lib });
            const minor = maxGlibcMinor(syms);
            if (minor > 17) failed("needs GLIBC_2.{d} (floor 2.17)", .{minor});
            note("{d} NEEDED, all system; highest GLIBC_2.{d}", .{ n, minor });
        },
        .macos => {
            const used = try run(a, io, &.{ "llvm-objdump", "--macho", "--dylibs-used", lib });
            var it = mem.tokenizeAny(u8, used, "\r\n");
            _ = it.next(); // the file name line
            var n: usize = 0;
            while (it.next()) |l| {
                const t = mem.trim(u8, l, " \t");
                const path = t[0 .. mem.indexOf(u8, t, " (") orelse t.len];
                // the list starts with the library's own install name
                // (LC_ID_DYLIB), checked below
                if (mem.eql(u8, path, "@rpath/libopenblas_zig.0.dylib")) continue;
                n += 1;
                if (!(mem.startsWith(u8, path, "/usr/lib/") or mem.startsWith(u8, path, "/System/Library/"))) failed("loads {s}: not a system library", .{path});
            }
            const id = try run(a, io, &.{ "llvm-objdump", "--macho", "--dylib-id", lib });
            if (mem.indexOf(u8, id, "@rpath/libopenblas_zig.0.dylib") == null) failed("install name is not @rpath/libopenblas_zig.0.dylib:\n{s}", .{id});
            const hdr = try run(a, io, &.{ "llvm-objdump", "--macho", "--private-headers", lib });
            if (mem.indexOf(u8, hdr, "minos ")) |p| {
                const rest = hdr[p + 6 ..];
                const end = mem.indexOfAny(u8, rest, "\r\n") orelse rest.len;
                const v = mem.trim(u8, rest[0..end], " ");
                const major = std.fmt.parseInt(u32, v[0 .. mem.indexOfScalar(u8, v, '.') orelse v.len], 10) catch 99;
                if (major > 13) failed("minos {s} (floor 13.0)", .{v}) else note("{d} dylib(s), all system; minos {s}", .{ n, v });
            } else failed("no minos in the load commands", .{});
        },
        .windows => {
            const imp = try run(a, io, &.{ "llvm-readobj", "--coff-imports", lib });
            var n: usize = 0;
            var it = mem.tokenizeAny(u8, imp, "\r\n");
            while (it.next()) |l| {
                const t = mem.trim(u8, l, " ");
                if (!mem.startsWith(u8, t, "Name: ")) continue;
                n += 1;
                if (!allowedDll(t[6..])) failed("imports {s}: not a system DLL", .{t[6..]});
            }
            note("{d} imported DLL(s), all system", .{n});
        },
    }

    // 4. the loader program
    const exe: []const u8 = if (os == .windows) "openblas-dl.exe" else "openblas-dl";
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
            const r = try std.process.run(a, io, .{ .argv = &.{ try std.fs.path.join(a, &.{ cwd_path, exe }), lib } });
            std.debug.print("{s}{s}", .{ r.stdout, r.stderr });
            var ok_line = false;
            var lines = mem.tokenizeAny(u8, r.stdout, "\r\n");
            while (lines.next()) |l| if (mem.eql(u8, l, "OK")) {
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
test "internalName" {
    try testing.expect(internalName("dgemm_kernel_HASWELL"));
    try testing.expect(internalName("gotoblas_init"));
    try testing.expect(internalName("dtrsm_kernel_LN_NEOVERSEN1"));
    try testing.expect(!internalName("dgemm_"));
    try testing.expect(!internalName("cblas_dgemm"));
    try testing.expect(!internalName("openblas_get_config"));
    try testing.expect(!internalName("DGEMM"));
}
test "allowedDll and allowedNeeded" {
    try testing.expect(allowedDll("KERNEL32.dll"));
    try testing.expect(allowedDll("api-ms-win-crt-runtime-l1-1-0.dll"));
    try testing.expect(!allowedDll("libgfortran-5.dll"));
    try testing.expect(allowedNeeded("libpthread.so.0"));
    try testing.expect(!allowedNeeded("libgfortran.so.5"));
}
test "buildPathIn" {
    try testing.expect(buildPathIn("x/rattler-build_zig-openblas_1/work") != null);
    try testing.expect(buildPathIn("a .zig-global-cache/o b") != null);
    try testing.expect(buildPathIn("zig-openblas zig-libs") == null);
}
test "maxGlibcMinor" {
    try testing.expectEqual(@as(u32, 17), maxGlibcMinor("x@GLIBC_2.2.5 y@GLIBC_2.17 z@GLIBC_2.3"));
    try testing.expectEqual(@as(u32, 0), maxGlibcMinor("none"));
}
