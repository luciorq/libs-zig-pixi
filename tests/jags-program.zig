//! jags-program: zig-jags's test of its jags terminal program (CONTRACT
//! "zig-jags", slice13 JAGS-D4), the program runjags' run.jags() runs
//! (JAGS-F6). pkgtest2 checks the library and stays as it is (any change
//! makes every package DIFFERS, slice9 D284), so this is a file of its own,
//! after tests/onetbb-shared.zig. One Zig program, not a bash script: the
//! Windows test runner has no bash (pkgtest2's header), and BSD and GNU
//! tools differ on macOS (wc pads its count, JAGS-F14). The recipe runs it
//! as one plain command for bash and cmd.exe:
//!
//!   zig run --cache-dir .zig-local-cache zig-libs-tests/jags-program.zig
//!     -- <zig triple> <JAGS version>
//!
//! with `zig` in the test's build requirements and $PREFIX the installed
//! test prefix. In the sub-prefix (pkgtest2's <envdir>/zig-libs/<dir>) it
//! checks:
//!   1. the program: bin/jags (linux, macOS); JAGS/<r_arch>/bin/
//!      jags-terminal.exe and jags.bat (Windows, the JAGS installer's
//!      names, JAGS-D6; <r_arch> is x64/ on x86_64, empty on aarch64), with
//!      no build path in the program (pkgtest2's markers, slice1 D22);
//!   2. on Windows, no build path in JAGS/<r_arch>/bin/libjags-5.a and
//!      libjrmath-0.a, the archives pkgtest2's check of lib/ does not see;
//!   3. where the host runs the triple (the same OS and arch): a command
//!      file that loads the glm module (registered in the program, no
//!      shared object), reads a model and a data file, samples and writes
//!      CODA files, run as runjags runs it (jags.bat on Windows, which
//!      `where jags` finds): exit 0, the lines `Welcome to JAGS <version>`
//!      and `Loading module: glm: ok`, and CODAchain1.txt with 2000
//!      samples of mu whose mean is between 4.8 and 5.4 (data mean 5.1).
//!      Elsewhere it is not run (the package test links the same library).
//! Exit 0 when everything passes, 1 otherwise, 2 on usage.
const std = @import("std");
const builtin = @import("builtin");
const mem = std.mem;
const Io = std.Io;

var failures: usize = 0;
fn failed(comptime fmt: []const u8, args: anytype) void {
    failures += 1;
    std.debug.print("jags-program: FAIL " ++ fmt ++ "\n", args);
}
fn note(comptime fmt: []const u8, args: anytype) void {
    std.debug.print("jags-program: " ++ fmt ++ "\n", args);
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

/// the triple without the floor: the sub-prefix directory name (pkgtest2's
/// subdirName)
pub fn subdirName(triple: []const u8) []const u8 {
    const last = mem.lastIndexOfScalar(u8, triple, '-') orelse return triple;
    const dot = mem.indexOfScalarPos(u8, triple, last, '.') orelse return triple;
    return triple[0..dot];
}

/// the file exists, and holds no build path
fn checkFile(io: Io, a: mem.Allocator, path: []const u8) void {
    const data = Io.Dir.cwd().readFileAlloc(io, path, a, .limited(1 << 30)) catch |e| {
        failed("{s}: {t}", .{ path, e });
        return;
    };
    if (buildPathIn(data)) |m| failed("{s} holds a build path ({s})", .{ path, m }) else note("{s}: no build path", .{path});
}

/// the count of CODA lines and the mean of their second column
pub fn codaMean(text: []const u8) !struct { n: usize, mean: f64 } {
    var n: usize = 0;
    var sum: f64 = 0;
    var lines = mem.tokenizeAny(u8, text, "\r\n");
    while (lines.next()) |l| {
        var f = mem.tokenizeAny(u8, l, " \t");
        _ = f.next() orelse continue;
        const v = f.next() orelse return error.BadCodaLine;
        sum += try std.fmt.parseFloat(f64, v);
        n += 1;
    }
    return .{ .n = n, .mean = if (n > 0) sum / @as(f64, @floatFromInt(n)) else 0 };
}

const model =
    \\model {
    \\ for (i in 1:N) { y[i] ~ dnorm(mu, tau) }
    \\ mu ~ dnorm(0, 1.0E-4)
    \\ tau ~ dgamma(0.01, 0.01)
    \\}
    \\
;
const data_r =
    \\"N" <- 10
    \\"y" <- c(4.2, 5.9, 5.3, 4.8, 6.1, 4.4, 5.0, 5.6, 4.9, 4.8)
    \\
;
const commands =
    \\load glm
    \\model in "m.bug"
    \\data in "d.R"
    \\compile, nchains(1)
    \\initialize
    \\update 500
    \\monitor mu
    \\update 2000
    \\coda *
    \\exit
    \\
;

pub fn main(init: std.process.Init) !u8 {
    const a = init.arena.allocator();
    const io = init.io;
    const env = init.environ_map;
    const args: []const []const u8 = try init.minimal.args.toSlice(a);
    if (args.len != 3) {
        std.debug.print("usage: jags-program <zig triple> <JAGS version>\n", .{});
        return 2;
    }
    const triple = args[1];
    const version = args[2];
    const arch: std.Target.Cpu.Arch = if (mem.startsWith(u8, triple, "x86_64-"))
        .x86_64
    else if (mem.startsWith(u8, triple, "aarch64-"))
        .aarch64
    else {
        std.debug.print("jags-program: unknown triple {s}\n", .{triple});
        return 2;
    };
    const os: std.Target.Os.Tag = if (mem.indexOf(u8, triple, "-windows") != null)
        .windows
    else if (mem.indexOf(u8, triple, "-macos") != null)
        .macos
    else if (mem.indexOf(u8, triple, "-linux") != null)
        .linux
    else {
        std.debug.print("jags-program: unknown OS in triple {s}\n", .{triple});
        return 2;
    };
    const windows = os == .windows;
    const prefix = env.get("PREFIX") orelse {
        std.debug.print("jags-program: PREFIX is not set (run under rattler-build test)\n", .{});
        return 2;
    };
    const dir = subdirName(triple);
    const sub = try std.fs.path.join(a, if (windows) &.{ prefix, "Library", "zig-libs", dir } else &.{ prefix, "zig-libs", dir });
    note("host {t}-{t}, sub-prefix {s}", .{ builtin.os.tag, builtin.cpu.arch, sub });

    // 1. and 2. the files
    var run_path: []const u8 = undefined;
    if (windows) {
        const bin = try std.fs.path.join(a, if (arch == .x86_64) &.{ sub, "JAGS", "x64", "bin" } else &.{ sub, "JAGS", "bin" });
        checkFile(io, a, try std.fs.path.join(a, &.{ bin, "jags-terminal.exe" }));
        checkFile(io, a, try std.fs.path.join(a, &.{ bin, "libjags-5.a" }));
        checkFile(io, a, try std.fs.path.join(a, &.{ bin, "libjrmath-0.a" }));
        run_path = try std.fs.path.join(a, &.{ bin, "jags.bat" });
        checkFile(io, a, run_path);
    } else {
        run_path = try std.fs.path.join(a, &.{ sub, "bin", "jags" });
        checkFile(io, a, run_path);
    }

    // 3. the program on a command file
    if (builtin.os.tag == os and builtin.cpu.arch == arch and failures == 0) {
        const cwd = Io.Dir.cwd();
        try cwd.writeFile(io, .{ .sub_path = "m.bug", .data = model });
        try cwd.writeFile(io, .{ .sub_path = "d.R", .data = data_r });
        try cwd.writeFile(io, .{ .sub_path = "run.cmd", .data = commands });
        cwd.deleteFile(io, "CODAchain1.txt") catch {};
        const r = try std.process.run(a, io, .{ .argv = &.{ run_path, "run.cmd" } });
        std.debug.print("{s}{s}", .{ r.stdout, r.stderr });
        if (!r.term.success()) failed("{s} run.cmd: {f}", .{ run_path, r.term });
        const welcome = try std.fmt.allocPrint(a, "Welcome to JAGS {s}", .{version});
        var saw_welcome = false;
        var saw_glm = false;
        var lines = mem.tokenizeAny(u8, r.stdout, "\r\n");
        while (lines.next()) |l| {
            if (mem.startsWith(u8, l, welcome)) saw_welcome = true;
            if (mem.startsWith(u8, l, "Loading module: glm: ok")) saw_glm = true;
        }
        if (!saw_welcome) failed("no line `{s}`", .{welcome});
        if (!saw_glm) failed("no line `Loading module: glm: ok`", .{});
        const coda = cwd.readFileAlloc(io, "CODAchain1.txt", a, .limited(1 << 24)) catch |e| {
            failed("CODAchain1.txt: {t}", .{e});
            return 1;
        };
        const s = codaMean(coda) catch |e| {
            failed("CODAchain1.txt: {t}", .{e});
            return 1;
        };
        note("CODAchain1.txt: {d} samples, mean mu {d:.3}", .{ s.n, s.mean });
        if (s.n != 2000) failed("CODAchain1.txt has {d} samples, not 2000", .{s.n});
        if (!(s.mean > 4.8 and s.mean < 5.4)) failed("mean mu {d:.3} is outside (4.8, 5.4)", .{s.mean});
    } else if (failures == 0) note("{s} not run: host is {t}-{t}", .{ run_path, builtin.os.tag, builtin.cpu.arch });

    if (failures > 0) {
        note("{d} failure(s)", .{failures});
        return 1;
    }
    note("all checks passed", .{});
    return 0;
}

const testing = std.testing;

test "subdirName" {
    try testing.expectEqualStrings("x86_64-linux-gnu", subdirName("x86_64-linux-gnu.2.17"));
    try testing.expectEqualStrings("aarch64-macos", subdirName("aarch64-macos.13.0"));
    try testing.expectEqualStrings("x86_64-windows-gnu", subdirName("x86_64-windows-gnu"));
}

test "codaMean" {
    const s = try codaMean("1\t4.0\r\n2\t6.0\n");
    try testing.expectEqual(@as(usize, 2), s.n);
    try testing.expectEqual(@as(f64, 5.0), s.mean);
}
