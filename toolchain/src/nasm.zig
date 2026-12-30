//! `<triple>-nasm`: nasm with no build path and no time stamp in its
//! objects (slice10 D286, slice12).
//!
//! nasm writes its input file's name, as given on the command line, into
//! the object (ELF's file symbol, the COFF .file record, Mach-O's debug
//! map), and CMake's ASM_NASM rule passes the absolute source path: a build
//! path in every object of x265 and aom (pkgtest2 check 3, D22; slice9
//! S9-F3, S9-F5). This tool runs the build env's `nasm` (found on PATH) in
//! the source's directory on the source's bare name. The paths that must
//! still resolve after the directory change are made absolute first: the
//! output (`-o`), the dependency file (`-MD`, `-MF`; CMake 4's rule writes
//! one), include directories (`-I`, `-i`) and pre-included files (`-P`,
//! `-p`), in their separate and joined spellings. With a source it also
//! passes `--reproducible` (nasm 2.15.04 or later): nasm's COFF writer
//! puts the wall-clock time in every win32/win64 object's TimeDateStamp
//! and ignores SOURCE_DATE_EPOCH, so each build of libaom.a and libx265.a
//! for Windows differed in its nasm members (slice12); the option writes
//! 0 there and an empty .file record, and leaves ELF and Mach-O objects
//! without debug info as they were (with -g it drops nasm's version from
//! the DWARF producer; aom and x265 pass no -g). Without a source argument (`-v`, `-hf`: CMake's and
//! aom's probes) it is plain nasm.
//!
//! The object format and everything else stay the caller's: x265 and aom
//! pass `-f` themselves. The x86_64 recipes replaced their bash copies of
//! this logic (`nasm-relative.sh`) with it.

const std = @import("std");
const mem = std.mem;
const fs = std.fs;

pub const Plan = struct {
    /// nasm's arguments (without the program name)
    args: []const []const u8,
    /// the directory to run nasm in; null: the caller's
    dir: ?[]const u8,
};

/// Options whose value is a path, taken from the next argument or joined.
const path_options = [_][]const u8{ "-o", "-MD", "-MF", "-I", "-i", "-P", "-p" };

fn isSource(arg: []const u8) bool {
    if (arg.len == 0 or arg[0] == '-') return false;
    for ([_][]const u8{ ".asm", ".nasm" }) |e| {
        if (arg.len > e.len and std.ascii.eqlIgnoreCase(arg[arg.len - e.len ..], e)) return true;
    }
    return false;
}

/// p against cwd; a trailing slash stays (nasm joins an -I directory and
/// a file name as strings, and older nasm needs the separator given).
fn absolute(a: mem.Allocator, cwd: []const u8, p: []const u8) ![]const u8 {
    if (fs.path.isAbsolute(p)) return p;
    const r = try fs.path.resolve(a, &.{ cwd, p });
    if (mem.endsWith(u8, p, "/") and !mem.endsWith(u8, r, "/")) return mem.concat(a, u8, &.{ r, "/" });
    return r;
}

/// The arguments for nasm run in the source's directory, from the
/// caller's arguments and working directory (absolute).
pub fn plan(a: mem.Allocator, cwd: []const u8, rest: []const []const u8) !Plan {
    var out: std.ArrayList([]const u8) = .empty;
    var src: ?[]const u8 = null;
    var i: usize = 0;
    while (i < rest.len) : (i += 1) {
        const arg = rest[i];
        var matched = false;
        for (path_options) |o| {
            if (mem.eql(u8, arg, o)) {
                matched = true;
                try out.append(a, arg);
                // -MD may stand alone (nasm then names the file itself)
                if (i + 1 < rest.len and (rest[i + 1].len == 0 or rest[i + 1][0] != '-')) {
                    i += 1;
                    try out.append(a, try absolute(a, cwd, rest[i]));
                }
                break;
            }
            // joined: -Iinc/, -ofoo.o (not -MD/-MF, whose letters begin
            // other options: -MT, -MQ, -MP)
            if (o.len == 2 and arg.len > 2 and mem.startsWith(u8, arg, o)) {
                matched = true;
                try out.append(a, try mem.concat(a, u8, &.{ o, try absolute(a, cwd, arg[2..]) }));
                break;
            }
        }
        if (matched) continue;
        if (src == null and isSource(arg)) {
            src = try absolute(a, cwd, arg);
            continue;
        }
        try out.append(a, arg);
    }
    const s = src orelse return .{ .args = out.items, .dir = null };
    for (out.items) |arg| {
        if (mem.eql(u8, arg, "--reproducible")) break;
    } else try out.append(a, "--reproducible");
    try out.append(a, fs.path.basename(s));
    return .{ .args = out.items, .dir = fs.path.dirname(s) orelse "/" };
}

const testing = std.testing;

fn expectArgs(want: []const []const u8, got: []const []const u8) !void {
    try testing.expectEqual(want.len, got.len);
    for (want, got) |w, g| try testing.expectEqualStrings(w, g);
}

test "nasm: an absolute source runs in its directory on its bare name" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const p = try plan(arena.allocator(), "/b/_build", &.{ "-f", "elf64", "-I/s/source/common/x86/", "-DARCH_X86_64=1", "-o", "common/pixel-a.asm.o", "/s/source/common/x86/pixel-a.asm" });
    try testing.expectEqualStrings("/s/source/common/x86", p.dir.?);
    try expectArgs(&.{ "-f", "elf64", "-I/s/source/common/x86/", "-DARCH_X86_64=1", "-o", "/b/_build/common/pixel-a.asm.o", "--reproducible", "pixel-a.asm" }, p.args);
}

test "nasm: CMake 4's relative depfile and a relative include become absolute" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const p = try plan(arena.allocator(), "/b", &.{ "-I", "inc", "-Iinc2/", "-MD", "dep/x.d", "-MT", "x.o", "-o", "x.o", "../src/x.asm" });
    try testing.expectEqualStrings("/src", p.dir.?);
    try expectArgs(&.{ "-I", "/b/inc", "-I/b/inc2/", "-MD", "/b/dep/x.d", "-MT", "x.o", "-o", "/b/x.o", "--reproducible", "x.asm" }, p.args);
}

test "nasm: no source (version and format probes) is plain nasm" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const v = try plan(arena.allocator(), "/b", &.{"-v"});
    try testing.expect(v.dir == null);
    try expectArgs(&.{"-v"}, v.args);
    const hf = try plan(arena.allocator(), "/b", &.{"-hf"});
    try expectArgs(&.{"-hf"}, hf.args);
}

test "nasm: -MD alone, -MP and -Ox are not paths" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const p = try plan(arena.allocator(), "/b", &.{ "-Ox", "-MD", "-MP", "-o", "/o/x.o", "/s/X.ASM" });
    try expectArgs(&.{ "-Ox", "-MD", "-MP", "-o", "/o/x.o", "--reproducible", "X.ASM" }, p.args);
    try testing.expectEqualStrings("/s", p.dir.?);
}

test "nasm: --reproducible once, also when the caller passes it" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const p = try plan(arena.allocator(), "/b", &.{ "-f", "win64", "--reproducible", "-o", "x.obj", "/s/x.asm" });
    try expectArgs(&.{ "-f", "win64", "--reproducible", "-o", "/b/x.obj", "x.asm" }, p.args);
}
