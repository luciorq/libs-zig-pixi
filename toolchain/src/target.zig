//! The targets zig-toolchain compiles for, named by their GNU triple (the
//! prefix of each wrapper's name, `x86_64-w64-mingw32-cc`), by zig's
//! -target, and by the sub-prefix directory <envdir>/zig-libs/<dir>.
//!
//! Windows: zig's `<arch>-windows-gnu`, the spelling rzig uses (r-zig-pixi
//! zigbuild/tools/rzig/target.zig), is both the -target and the directory.
//! linux and macOS (slice7 D171): the -target carries rzig's floors (glibc
//! 2.17, macOS 13.0); the directory is the same name without the floor, so
//! it selects only the arch (r-zig, 2026-12-05). The GNU triples are what
//! autotools' config.sub gives for --host (slice7 D173).
const std = @import("std");
const mem = std.mem;

pub const Arch = enum {
    x86_64,
    aarch64,

    /// llvm-dlltool's -m (rzig binutils.zig, Machine.dlltool).
    pub fn dlltool(a: Arch) []const u8 {
        return switch (a) {
            .x86_64 => "i386:x86-64",
            .aarch64 => "arm64",
        };
    }

    /// zig rc's /:target (rzig binutils.zig, Machine.rc).
    pub fn rc(a: Arch) []const u8 {
        return switch (a) {
            .x86_64 => "x64",
            .aarch64 => "arm64",
        };
    }

    pub fn std_arch(a: Arch) std.Target.Cpu.Arch {
        return switch (a) {
            .x86_64 => .x86_64,
            .aarch64 => .aarch64,
        };
    }
};

pub const Os = enum { windows, linux, macos };

pub const Target = struct {
    arch: Arch,
    os: Os,
    /// conda's subdir (rattler-build's target_platform).
    subdir: []const u8,
    /// GNU triple, the wrappers' prefix.
    gnu: []const u8,
    /// zig's -target, with the floor on linux and macOS.
    zig: []const u8,
    /// The sub-prefix directory name: <envdir>/zig-libs/<dir>.
    dir: []const u8,
};

pub const all = [_]Target{
    .{ .arch = .x86_64, .os = .windows, .subdir = "win-64", .gnu = "x86_64-w64-mingw32", .zig = "x86_64-windows-gnu", .dir = "x86_64-windows-gnu" },
    .{ .arch = .aarch64, .os = .windows, .subdir = "win-arm64", .gnu = "aarch64-w64-mingw32", .zig = "aarch64-windows-gnu", .dir = "aarch64-windows-gnu" },
    .{ .arch = .x86_64, .os = .linux, .subdir = "linux-64", .gnu = "x86_64-linux-gnu", .zig = "x86_64-linux-gnu.2.17", .dir = "x86_64-linux-gnu" },
    .{ .arch = .aarch64, .os = .linux, .subdir = "linux-aarch64", .gnu = "aarch64-linux-gnu", .zig = "aarch64-linux-gnu.2.17", .dir = "aarch64-linux-gnu" },
    .{ .arch = .x86_64, .os = .macos, .subdir = "osx-64", .gnu = "x86_64-apple-darwin", .zig = "x86_64-macos.13.0", .dir = "x86_64-macos" },
    .{ .arch = .aarch64, .os = .macos, .subdir = "osx-arm64", .gnu = "aarch64-apple-darwin", .zig = "aarch64-macos.13.0", .dir = "aarch64-macos" },
};

pub fn fromGnu(triple: []const u8) ?Target {
    for (all) |t| if (mem.eql(u8, t.gnu, triple)) return t;
    return null;
}

/// conda's subdir for a target (rattler-build's target_platform).
pub fn fromSubdir(subdir: []const u8) ?Target {
    for (all) |t| if (mem.eql(u8, t.subdir, subdir)) return t;
    return null;
}

/// The target whose sub-prefix directory is `dir` (the activation's
/// ZIG_TOOLCHAIN_TARGET).
pub fn fromDir(dir: []const u8) ?Target {
    for (all) |t| if (mem.eql(u8, t.dir, dir)) return t;
    return null;
}

test "triples" {
    try std.testing.expectEqualStrings("x86_64-windows-gnu", fromGnu("x86_64-w64-mingw32").?.zig);
    try std.testing.expectEqualStrings("aarch64-windows-gnu", fromGnu("aarch64-w64-mingw32").?.zig);
    try std.testing.expect(fromGnu("i686-w64-mingw32") == null);
    try std.testing.expectEqual(Arch.aarch64, fromSubdir("win-arm64").?.arch);
    try std.testing.expectEqualStrings("x86_64-linux-gnu.2.17", fromSubdir("linux-64").?.zig);
    try std.testing.expectEqualStrings("aarch64-linux-gnu", fromSubdir("linux-aarch64").?.dir);
    try std.testing.expectEqualStrings("aarch64-macos.13.0", fromGnu("aarch64-apple-darwin").?.zig);
    try std.testing.expectEqual(Os.macos, fromDir("x86_64-macos").?.os);
    try std.testing.expect(fromSubdir("linux-ppc64le") == null);
    // every directory is the -target without its floor
    for (all) |t| {
        const last = mem.lastIndexOfScalar(u8, t.zig, '-').?;
        const dot = mem.indexOfScalarPos(u8, t.zig, last, '.') orelse t.zig.len;
        try std.testing.expectEqualStrings(t.dir, t.zig[0..dot]);
    }
}
