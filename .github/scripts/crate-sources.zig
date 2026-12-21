//! crate-sources: a Rust recipe's crates as rattler-build sources (slice10
//! D314: every crate of Cargo.lock pinned, cargo --offline --locked). It
//! reads a Cargo.lock and rewrites the block between the lines
//! `  # crates: begin` and `  # crates: end` of a recipe.yaml:
//!
//!   zig run .github/scripts/crate-sources.zig -- <Cargo.lock> <recipe.yaml>
//!
//! (pixi run crate-sources <Cargo.lock> <recipe>). Each registry package
//! (crates.io) becomes a url source of its .crate file with Cargo.lock's
//! checksum as sha256, kept as a file (file_name) under crates/; each git
//! package a git source at its locked commit under crates-git/<name>/.
//! Cargo needs every package of the lock, optional ones included: it checks
//! the lock against all features (gifski's ffmpeg-sys-next, a git package
//! of its `video` feature, stopped an offline resolve without it).
//! The recipe's build script unpacks them into a directory source
//! (tests show cargo reads a vendored git package there too). An authoring
//! tool: it runs when a recipe's version changes, never in a build.
//! Exit 0 on success, 1 on a malformed lock or recipe, 2 on usage.
const std = @import("std");
const mem = std.mem;
const Io = std.Io;

pub const Package = struct {
    name: []const u8,
    version: []const u8,
    /// registry: the checksum; git: null
    checksum: ?[]const u8 = null,
    /// git: the repository URL and commit
    git: ?[]const u8 = null,
    rev: ?[]const u8 = null,
};

fn unquote(v: []const u8) ?[]const u8 {
    const t = mem.trim(u8, v, " \t\r");
    if (t.len < 2 or t[0] != '"' or t[t.len - 1] != '"') return null;
    return t[1 .. t.len - 1];
}

/// The packages of a Cargo.lock (version 3 or 4) that come from crates.io
/// or git; path packages (the workspace's own) are left out.
pub fn parseLock(a: mem.Allocator, text: []const u8) ![]Package {
    var out: std.ArrayList(Package) = .empty;
    var cur: ?Package = null;
    var source: ?[]const u8 = null;
    var lines = mem.splitScalar(u8, text, '\n');
    while (true) {
        const raw = lines.next();
        const line = if (raw) |r| mem.trimEnd(u8, r, "\r") else null;
        if (line == null or mem.eql(u8, line.?, "[[package]]") or (line.?.len > 0 and line.?[0] == '[' and !mem.eql(u8, line.?, "[[package]]"))) {
            if (cur) |p| if (source) |s| {
                var q = p;
                if (mem.startsWith(u8, s, "registry+https://github.com/rust-lang/crates.io-index") or mem.eql(u8, s, "registry+sparse+https://index.crates.io/")) {
                    if (q.checksum == null) return error.NoChecksum;
                    try out.append(a, q);
                } else if (mem.startsWith(u8, s, "git+")) {
                    // git+<url>?rev=<r>#<commit> (or ?branch=, ?tag=): the
                    // locked commit is after '#'
                    const hash = mem.lastIndexOfScalar(u8, s, '#') orelse return error.BadGitSource;
                    const url_end = mem.indexOfScalar(u8, s, '?') orelse hash;
                    q.git = s[4..url_end];
                    q.rev = s[hash + 1 ..];
                    q.checksum = null;
                    try out.append(a, q);
                } else return error.UnknownSource;
            };
            if (line == null) break;
            cur = if (mem.eql(u8, line.?, "[[package]]")) .{ .name = "", .version = "" } else null;
            source = null;
            continue;
        }
        if (cur == null) continue;
        const eq = mem.indexOf(u8, line.?, " = ") orelse continue;
        const key = line.?[0..eq];
        const val = line.?[eq + 3 ..];
        if (mem.eql(u8, key, "name")) {
            cur.?.name = unquote(val) orelse return error.BadLine;
        } else if (mem.eql(u8, key, "version")) {
            cur.?.version = unquote(val) orelse return error.BadLine;
        } else if (mem.eql(u8, key, "source")) {
            source = unquote(val) orelse return error.BadLine;
        } else if (mem.eql(u8, key, "checksum")) {
            cur.?.checksum = unquote(val) orelse return error.BadLine;
        }
    }
    return out.items;
}

/// The recipe lines for `pkgs`, two spaces in (a list item of `source:`).
pub fn sourceBlock(a: mem.Allocator, pkgs: []const Package) ![]const u8 {
    var w: std.Io.Writer.Allocating = .init(a);
    for (pkgs) |p| {
        if (p.git) |g| {
            try w.writer.print("  - git: {s}\n    rev: {s}\n    target_directory: crates-git/{s}-{s}\n", .{ g, p.rev.?, p.name, p.version });
        } else {
            try w.writer.print("  - url: https://static.crates.io/crates/{s}/{s}-{s}.crate\n    sha256: {s}\n    file_name: {s}-{s}.crate\n    target_directory: crates\n", .{ p.name, p.name, p.version, p.checksum.?, p.name, p.version });
        }
    }
    return w.written();
}

const begin_marker = "  # crates: begin";
const end_marker = "  # crates: end";

/// `recipe` with the lines between the begin and end markers replaced by
/// `block` (the marker lines stay).
pub fn replaceBlock(a: mem.Allocator, recipe: []const u8, block: []const u8) ![]const u8 {
    const b = mem.indexOf(u8, recipe, begin_marker) orelse return error.NoBeginMarker;
    const b_end = (mem.indexOfScalarPos(u8, recipe, b, '\n') orelse return error.NoBeginMarker) + 1;
    const e = mem.indexOfPos(u8, recipe, b_end, end_marker) orelse return error.NoEndMarker;
    return mem.concat(a, u8, &.{ recipe[0..b_end], block, recipe[e..] });
}

pub fn main(init: std.process.Init) !u8 {
    const a = init.arena.allocator();
    const io = init.io;
    const args: []const []const u8 = try init.minimal.args.toSlice(a);
    if (args.len != 3) {
        std.debug.print("usage: crate-sources <Cargo.lock> <recipe.yaml>\n", .{});
        return 2;
    }
    const lock = try Io.Dir.cwd().readFileAlloc(io, args[1], a, .limited(1 << 24));
    const recipe = try Io.Dir.cwd().readFileAlloc(io, args[2], a, .limited(1 << 24));
    const pkgs = parseLock(a, lock) catch |e| {
        std.debug.print("crate-sources: {s}: {t}\n", .{ args[1], e });
        return 1;
    };
    const out = replaceBlock(a, recipe, try sourceBlock(a, pkgs)) catch |e| {
        std.debug.print("crate-sources: {s}: {t}\n", .{ args[2], e });
        return 1;
    };
    try Io.Dir.cwd().writeFile(io, .{ .sub_path = args[2], .data = out });
    var git: usize = 0;
    for (pkgs) |p| {
        if (p.git != null) git += 1;
    }
    std.debug.print("crate-sources: {d} packages ({d} from git) into {s}\n", .{ pkgs.len, git, args[2] });
    return 0;
}

const testing = std.testing;

test "parseLock: registry and git packages, path packages left out" {
    const lock =
        \\version = 3
        \\
        \\[[package]]
        \\name = "adler"
        \\version = "1.0.2"
        \\source = "registry+https://github.com/rust-lang/crates.io-index"
        \\checksum = "f26201604c87b1e01bd3d98f8d5d9a8fcbb815e8cedb41ffccbeb4bf593a35fe"
        \\
        \\[[package]]
        \\name = "ffmpeg-sys-next"
        \\version = "6.1.0"
        \\source = "git+https://github.com/kornelski/rust-ffmpeg-sys-1?rev=fd5784d#fd5784d645df2ebe022a204ac36582074da1edf7"
        \\dependencies = [
        \\ "libc",
        \\]
        \\
        \\[[package]]
        \\name = "gifski"
        \\version = "1.32.0"
        \\dependencies = [
        \\ "adler",
        \\]
        \\
    ;
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const pkgs = try parseLock(arena.allocator(), lock);
    try testing.expectEqual(@as(usize, 2), pkgs.len);
    try testing.expectEqualStrings("adler", pkgs[0].name);
    try testing.expectEqualStrings("f26201604c87b1e01bd3d98f8d5d9a8fcbb815e8cedb41ffccbeb4bf593a35fe", pkgs[0].checksum.?);
    try testing.expectEqualStrings("https://github.com/kornelski/rust-ffmpeg-sys-1", pkgs[1].git.?);
    try testing.expectEqualStrings("fd5784d645df2ebe022a204ac36582074da1edf7", pkgs[1].rev.?);
}

test "parseLock: a registry package without checksum is an error" {
    const lock = "[[package]]\nname = \"x\"\nversion = \"1.0.0\"\nsource = \"registry+https://github.com/rust-lang/crates.io-index\"\n";
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    try testing.expectError(error.NoChecksum, parseLock(arena.allocator(), lock));
}

test "sourceBlock and replaceBlock" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const block = try sourceBlock(a, &.{.{ .name = "adler", .version = "1.0.2", .checksum = "ab" }});
    try testing.expectEqualStrings("  - url: https://static.crates.io/crates/adler/adler-1.0.2.crate\n    sha256: ab\n    file_name: adler-1.0.2.crate\n    target_directory: crates\n", block);
    const recipe = "source:\n  - url: x\n  # crates: begin\n  - old\n  # crates: end\nbuild:\n";
    try testing.expectEqualStrings("source:\n  - url: x\n  # crates: begin\nNEW\n  # crates: end\nbuild:\n", try replaceBlock(a, recipe, "NEW\n"));
    try testing.expectError(error.NoBeginMarker, replaceBlock(a, "x", ""));
}
