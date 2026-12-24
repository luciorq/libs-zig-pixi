//! `zig-toolchain provenance [--out <file>]`: which zig built this
//! package (slice8 D250; register M-17, ZT-073). Every library build.sh
//! ends with it; the file is part of the package:
//!
//!   <sub-prefix>/provenance/<pkg>.txt
//!
//! (<sub-prefix> is $ZIG_LIBS_PREFIX, the zig-toolchain activation's;
//! <pkg> is rattler-build's $PKG_NAME), or --out <file>. It records the
//! zig the wrappers run ($ZIG_BIN when set and not empty, else `zig` on
//! PATH, as main.zig's zigPath) as it is on disk, not what the recipe was
//! told:
//!
//!   package: zig-zlib
//!   zig version: 0.17.1
//!   zig binary sha256: <the sha256 of that zig executable>
//!   zig archive: https://ziglang.org/download/0.17.1/zig-x86_64-linux-0.17.1.tar.xz
//!   zig archive sha256: 3581863e...
//!   zig-toolchain: 0.3.0
//!   zig-toolchain-core: https://github.com/luciorq/zig-toolchain-core/archive/refs/tags/v0.6.1.tar.gz hash zig_toolchain_core-0.6.1-VtKv...
//!
//! The archive lines come from the `.complete` file that
//! .github/scripts/fetch-zig.sh writes beside the zig it unpacked (url,
//! sha256 checked against its pin); without one (the conda-forge-zig leg:
//! the build env's conda-forge zig) `zig archive: none (not a fetch-zig
//! archive)`. No path, host name or time: two builds with the same zig
//! write the same bytes (the package stays reproducible across hosts).
const std = @import("std");
const mem = std.mem;
const Io = std.Io;

/// zig-toolchain-core's url and zig package hash, from toolchain/build.zig.zon
/// (build.zig).
const core_pkg = @import("zig_toolchain_core_pkg");

pub const Facts = struct {
    package: []const u8,
    zig_version: []const u8,
    zig_sha256: []const u8,
    /// fetch-zig's .complete `url:` and `sha256:` values, or null
    archive_url: ?[]const u8,
    archive_sha256: ?[]const u8,
    toolchain_version: []const u8,
    core_url: []const u8,
    core_hash: []const u8,
};

/// The provenance file's text.
pub fn render(a: mem.Allocator, f: Facts) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    try out.print(a, "package: {s}\nzig version: {s}\nzig binary sha256: {s}\n", .{ f.package, f.zig_version, f.zig_sha256 });
    if (f.archive_url) |u| {
        try out.print(a, "zig archive: {s}\nzig archive sha256: {s}\n", .{ u, f.archive_sha256 orelse "unknown" });
    } else try out.appendSlice(a, "zig archive: none (not a fetch-zig archive)\n");
    try out.print(a, "zig-toolchain: {s}\nzig-toolchain-core: {s} hash {s}\n", .{ f.toolchain_version, f.core_url, f.core_hash });
    return out.items;
}

/// The value of the first line `<key><value>` in text, trimmed, or null.
pub fn field(text: []const u8, key: []const u8) ?[]const u8 {
    var it = mem.tokenizeAny(u8, text, "\r\n");
    while (it.next()) |l| if (mem.startsWith(u8, l, key)) return mem.trim(u8, l[key.len..], " \t");
    return null;
}

/// `name` itself when it has a directory part, else the first executable
/// `name` (`name.exe` on Windows) in PATH, or null.
fn resolve(io: Io, a: mem.Allocator, env: *const std.process.Environ.Map, name: []const u8) ?[]const u8 {
    if (mem.indexOfAny(u8, name, "/\\") != null) return name;
    const windows = @import("builtin").os.tag == .windows;
    const path = env.get("PATH") orelse return null;
    var it = mem.tokenizeScalar(u8, path, if (windows) ';' else ':');
    while (it.next()) |dir| {
        const p = std.fs.path.join(a, &.{ dir, if (windows) std.fmt.allocPrint(a, "{s}.exe", .{name}) catch return null else name }) catch return null;
        Io.Dir.cwd().access(io, p, .{ .execute = !windows }) catch continue;
        return p;
    }
    return null;
}

pub fn run(io: Io, a: mem.Allocator, env: *const std.process.Environ.Map, zig: []const u8, toolchain_version: []const u8, args: []const []const u8) u8 {
    var out_path: ?[]const u8 = null;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (mem.eql(u8, args[i], "--out") and i + 1 < args.len) {
            out_path = args[i + 1];
            i += 1;
        } else {
            std.debug.print("usage: zig-toolchain provenance [--out <file>]\n", .{});
            return 2;
        }
    }
    const package = env.get("PKG_NAME") orelse {
        std.debug.print("zig-toolchain provenance: PKG_NAME is not set (run it in a rattler-build build script)\n", .{});
        return 1;
    };
    const path = out_path orelse blk: {
        const sub = env.get("ZIG_LIBS_PREFIX") orelse {
            std.debug.print("zig-toolchain provenance: ZIG_LIBS_PREFIX is not set (the zig-toolchain activation did not run); give --out\n", .{});
            return 1;
        };
        break :blk std.fs.path.join(a, &.{ sub, "provenance", std.fmt.allocPrint(a, "{s}.txt", .{package}) catch return 1 }) catch return 1;
    };
    const zig_path = resolve(io, a, env, zig) orelse {
        std.debug.print("zig-toolchain provenance: {s} is not on PATH\n", .{zig});
        return 1;
    };
    const bin = Io.Dir.cwd().readFileAlloc(io, zig_path, a, .limited(1 << 31)) catch |err| {
        std.debug.print("zig-toolchain provenance: cannot read {s}: {t}\n", .{ zig_path, err });
        return 1;
    };
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(bin, &digest, .{});
    const hex = std.fmt.bytesToHex(digest, .lower);
    const ver = std.process.run(a, io, .{ .argv = &.{ zig_path, "version" } }) catch |err| {
        std.debug.print("zig-toolchain provenance: cannot run {s} version: {t}\n", .{ zig_path, err });
        return 1;
    };
    if (!ver.term.success()) {
        std.debug.print("zig-toolchain provenance: {s} version: {f}\n", .{ zig_path, ver.term });
        return 1;
    }
    const complete_path = std.fs.path.join(a, &.{ std.fs.path.dirname(zig_path) orelse ".", ".complete" }) catch return 1;
    const complete: ?[]const u8 = Io.Dir.cwd().readFileAlloc(io, complete_path, a, .limited(1 << 16)) catch null;
    const text = render(a, .{
        .package = package,
        .zig_version = mem.trim(u8, ver.stdout, " \t\r\n"),
        .zig_sha256 = &hex,
        .archive_url = if (complete) |c| field(c, "url:") else null,
        .archive_sha256 = if (complete) |c| field(c, "sha256:") else null,
        .toolchain_version = toolchain_version,
        .core_url = core_pkg.url,
        .core_hash = core_pkg.hash,
    }) catch return 1;
    if (std.fs.path.dirname(path)) |d| Io.Dir.cwd().createDirPath(io, d) catch |err| {
        std.debug.print("zig-toolchain provenance: cannot create {s}: {t}\n", .{ d, err });
        return 1;
    };
    Io.Dir.cwd().writeFile(io, .{ .sub_path = path, .data = text }) catch |err| {
        std.debug.print("zig-toolchain provenance: cannot write {s}: {t}\n", .{ path, err });
        return 1;
    };
    std.debug.print("zig-toolchain provenance: {s}\n{s}", .{ path, text });
    return 0;
}

const testing = std.testing;

test "render: a fetch-zig archive, and conda-forge's zig" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const base: Facts = .{
        .package = "zig-zlib",
        .zig_version = "0.17.1",
        .zig_sha256 = "ab",
        .archive_url = "https://ziglang.org/download/0.17.1/zig-x86_64-linux-0.17.1.tar.xz",
        .archive_sha256 = "3581",
        .toolchain_version = "0.3.0",
        .core_url = "https://x/v0.1.0.tar.gz",
        .core_hash = "core-0.1.0-AB",
    };
    try testing.expectEqualStrings(
        \\package: zig-zlib
        \\zig version: 0.17.1
        \\zig binary sha256: ab
        \\zig archive: https://ziglang.org/download/0.17.1/zig-x86_64-linux-0.17.1.tar.xz
        \\zig archive sha256: 3581
        \\zig-toolchain: 0.3.0
        \\zig-toolchain-core: https://x/v0.1.0.tar.gz hash core-0.1.0-AB
        \\
    , try render(a, base));
    var cf = base;
    cf.archive_url = null;
    cf.archive_sha256 = null;
    try testing.expectEqualStrings(
        \\package: zig-zlib
        \\zig version: 0.17.1
        \\zig binary sha256: ab
        \\zig archive: none (not a fetch-zig archive)
        \\zig-toolchain: 0.3.0
        \\zig-toolchain-core: https://x/v0.1.0.tar.gz hash core-0.1.0-AB
        \\
    , try render(a, cf));
}

test "field: fetch-zig's .complete; the core url and hash" {
    const complete = "url: https://x/z.tar.xz\r\nsha256: 3581\nsource sha256: 1e89\n";
    try testing.expectEqualStrings("https://x/z.tar.xz", field(complete, "url:").?);
    try testing.expectEqualStrings("3581", field(complete, "sha256:").?);
    try testing.expect(field(complete, "missing:") == null);
    // the build passes build.zig.zon's values
    try testing.expect(mem.startsWith(u8, core_pkg.url, "https://github.com/luciorq/zig-toolchain-core/"));
    try testing.expect(mem.startsWith(u8, core_pkg.hash, "zig_toolchain_core-"));
}
