//! msmpi-imports: zig-msmpi's test of its import library (slice13 MPI-D8,
//! MPI-D13). pkgtest2's smoke (smoke/msmpi.c) loads msmpi.dll at run time
//! and imports nothing, so its link with -lmsmpi takes nothing from
//! libmsmpi.a; pkgtest2 itself stays as it is (any change makes every
//! package DIFFERS, slice9 D284), so this is a file of its own, as
//! openblas-shared.zig is. The recipe runs it as one plain command for
//! bash and cmd.exe:
//!
//!   zig run --cache-dir .zig-local-cache zig-libs-tests/msmpi-imports.zig
//!     -- <zig triple> zig-libs-tests/smoke/msmpi-dll.c
//!
//! with `zig` and `llvm-tools` in the test's build requirements and
//! $PREFIX the installed test prefix. It links the DLL source as an R
//! package's DLL is linked (`zig cc -shared` with -I<sub-prefix>/include
//! -L<sub-prefix>/lib -lmsmpi) and checks with `llvm-readobj
//! --coff-imports` that the DLL is of the triple's machine and imports
//! MPI_Init, MPI_Comm_rank, MPI_Comm_size, MPI_Allreduce and MPI_Finalize
//! from msmpi.dll, and no MPI name from any other DLL. The DLL is linked,
//! never loaded, so the test passes on hosts without the MS-MPI runtime
//! (linux after the cross build, CI's Windows test legs).
//! Exit 0 when everything passes, 1 otherwise, 2 on usage.
const std = @import("std");
const mem = std.mem;
const Io = std.Io;

var failures: usize = 0;
fn failed(comptime fmt: []const u8, args: anytype) void {
    failures += 1;
    std.debug.print("msmpi-imports: FAIL " ++ fmt ++ "\n", args);
}
fn note(comptime fmt: []const u8, args: anytype) void {
    std.debug.print("msmpi-imports: " ++ fmt ++ "\n", args);
}

/// the functions smoke/msmpi-dll.c calls
pub const wanted = [_][]const u8{ "MPI_Init", "MPI_Comm_rank", "MPI_Comm_size", "MPI_Allreduce", "MPI_Finalize" };

/// One imported symbol in `llvm-readobj --coff-imports` output: the DLL
/// of the Import block it is in and its name.
pub const Import = struct { dll: []const u8, name: []const u8 };

/// The next imported symbol of `llvm-readobj --coff-imports` output
/// ("Name: <dll>" opens a block, "Symbol: <name> (<hint>)" follows).
pub const Imports = struct {
    lines: mem.TokenIterator(u8, .any),
    dll: []const u8 = "",

    pub fn init(out: []const u8) Imports {
        return .{ .lines = mem.tokenizeAny(u8, out, "\r\n") };
    }

    pub fn next(it: *Imports) ?Import {
        while (it.lines.next()) |l| {
            const t = mem.trim(u8, l, " \t");
            if (mem.startsWith(u8, t, "Name: ")) {
                it.dll = t[6..];
            } else if (mem.startsWith(u8, t, "Symbol: ")) {
                const rest = t[8..];
                return .{ .dll = it.dll, .name = rest[0 .. mem.indexOfScalar(u8, rest, ' ') orelse rest.len] };
            }
        }
        return null;
    }
};

/// The PE machine of a DLL image, or null.
pub fn peMachine(d: []const u8) ?u16 {
    if (d.len < 0x40 or !mem.eql(u8, d[0..2], "MZ")) return null;
    const pe = mem.readInt(u32, d[0x3c..0x40], .little);
    if (pe + 6 > d.len or !mem.eql(u8, d[pe..][0..4], "PE\x00\x00")) return null;
    return mem.readInt(u16, d[pe + 4 ..][0..2], .little);
}

fn usage() u8 {
    std.debug.print("usage: msmpi-imports <zig windows triple> <dll source>\n", .{});
    return 2;
}

pub fn main(init: std.process.Init) !u8 {
    const a = init.arena.allocator();
    const io = init.io;
    const env = init.environ_map;
    // the zig that built the package (slice8 D250), as pkgtest2
    const zig_exe: []const u8 = if (env.get("ZIG_BIN")) |z| (if (z.len > 0) z else "zig") else "zig";
    const args: []const []const u8 = try init.minimal.args.toSlice(a);
    if (args.len != 3) return usage();
    const triple = args[1];
    const src = args[2];
    if (mem.indexOf(u8, triple, "-windows") == null) return usage();
    const machine: u16 = if (mem.startsWith(u8, triple, "x86_64-")) 0x8664 else if (mem.startsWith(u8, triple, "aarch64-")) 0xaa64 else return usage();
    const prefix = env.get("PREFIX") orelse {
        std.debug.print("msmpi-imports: PREFIX is not set (run under rattler-build test)\n", .{});
        return 2;
    };
    const sub = try std.fs.path.join(a, &.{ prefix, "Library", "zig-libs", triple });
    const incdir = try std.fs.path.join(a, &.{ sub, "include" });
    const libdir = try std.fs.path.join(a, &.{ sub, "lib" });
    note("sub-prefix {s}", .{sub});

    // the link, with zig cc's local cache in the test directory
    const dll = "msmpi-check.dll";
    var child_env = try env.clone(a);
    const cwd_path = try std.process.currentPathAlloc(io, a);
    try child_env.put("ZIG_LOCAL_CACHE_DIR", try std.fs.path.join(a, &.{ cwd_path, ".zig-local-cache" }));
    const argv = [_][]const u8{ zig_exe, "cc", "-target", triple, "-O2", "-shared", src, "-I", incdir, "-L", libdir, "-lmsmpi", "-o", dll };
    note("link: {s}", .{try mem.join(a, " ", &argv)});
    var child = try std.process.spawn(io, .{ .argv = &argv, .environ_map = &child_env });
    const term = try child.wait(io);
    if (!term.success()) {
        failed("zig cc -shared {s} -lmsmpi: {f}", .{ src, term });
        return 1;
    }
    const image = try Io.Dir.cwd().readFileAlloc(io, dll, a, .limited(1 << 30));
    if (peMachine(image)) |m| {
        if (m != machine) failed("{s}: pe machine 0x{x}, want 0x{x}", .{ dll, m, machine }) else note("{s}: pe machine 0x{x}, {d} bytes", .{ dll, m, image.len });
    } else failed("{s}: not a PE image", .{dll});

    // the imports
    const r = try std.process.run(a, io, .{ .argv = &.{ "llvm-readobj", "--coff-imports", dll } });
    if (!r.term.success()) {
        failed("llvm-readobj --coff-imports {s}: {f}\n{s}", .{ dll, r.term, r.stderr });
        return 1;
    }
    var found: [wanted.len]bool = @splat(false);
    var it = Imports.init(r.stdout);
    var n: usize = 0;
    while (it.next()) |imp| {
        const from_msmpi = std.ascii.eqlIgnoreCase(imp.dll, "msmpi.dll");
        if (from_msmpi) n += 1;
        if (mem.startsWith(u8, imp.name, "MPI_") or mem.startsWith(u8, imp.name, "PMPI_")) {
            if (!from_msmpi) failed("{s} imported from {s}, not msmpi.dll", .{ imp.name, imp.dll });
        }
        for (wanted, 0..) |w, k| if (from_msmpi and mem.eql(u8, imp.name, w)) {
            found[k] = true;
        };
    }
    for (wanted, found) |w, f| if (!f) failed("{s} is not imported from msmpi.dll", .{w});
    if (failures > 0) std.debug.print("{s}", .{r.stdout});
    note("{d} name(s) imported from msmpi.dll", .{n});

    if (failures > 0) {
        note("{d} failure(s)", .{failures});
        return 1;
    }
    note("all checks passed", .{});
    return 0;
}

const testing = std.testing;
test "Imports" {
    const out =
        \\File: x.dll
        \\Import {
        \\  Name: msmpi.dll
        \\  ImportLookupTableRVA: 0x2040
        \\  Symbol: MPI_Init (0)
        \\  Symbol: MPI_Finalize (0)
        \\}
        \\Import {
        \\  Name: KERNEL32.dll
        \\  Symbol: Sleep (0)
        \\}
    ;
    var it = Imports.init(out);
    const x = it.next().?;
    try testing.expectEqualStrings("msmpi.dll", x.dll);
    try testing.expectEqualStrings("MPI_Init", x.name);
    try testing.expectEqualStrings("MPI_Finalize", it.next().?.name);
    const k = it.next().?;
    try testing.expectEqualStrings("KERNEL32.dll", k.dll);
    try testing.expectEqualStrings("Sleep", k.name);
    try testing.expect(it.next() == null);
}
test "peMachine" {
    try testing.expect(peMachine("not a pe") == null);
}
