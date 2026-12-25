//! zig-toolchain: the cross toolchain of libs-zig-pixi, one multi-call
//! binary (decision D8). It dispatches on its own name, like busybox and
//! rzig:
//!
//!   <triple>-cc, <triple>-c++   zig cc|c++ -target <zig triple> -mcpu=baseline
//!                               -fno-sanitize=undefined -Wno-date-time <args>
//!                               (-march/-mcpu values in zig's spelling; linker
//!                               options zig rejects dropped; -Xarch_<arch>
//!                               resolved for the target; macOS C++ gets
//!                               -D__need_float_float=; an executable link,
//!                               and on Windows a DLL link, without -g gets
//!                               -s; an x86_64 Windows executable or DLL
//!                               link gets zig-toolchain-core's setjmp
//!                               shim object, <prefix>/lib/zig-toolchain/
//!                               x86_64-windows-gnu/setjmp-shim.o, D248;
//!                               flags.zig)
//!   <triple>-ar, <triple>-ranlib  zig ar|ranlib <args>
//!   <triple>-dlltool            zig dlltool, GNU's options translated (binutils.zig)
//!   <triple>-windres            zig rc, GNU windres' options translated (binutils.zig);
//!                               --version prints "GNU windres compatible: ..."
//!   <triple>-rc                 zig rc /:target <arch> <args> (rc.exe's options)
//!                               (dlltool, windres and rc: Windows triples only)
//!   <triple>-strip              a no-op, exit 0 (objects are built with -g0;
//!                               `cmake --install --strip` stays harmless)
//!   <triple>-{nm,objdump,objcopy,readelf,addr2line,ld,as}
//!                               an error, exit 1: zig has none of these as
//!                               tools. They exist so that the CMake toolchain
//!                               files can name them and CMake never falls
//!                               back to the build machine's binutils.
//!
//!   nasm                        (the link <prefix>/lib/zig-toolchain/nasm/nasm, which a
//!                               recipe puts first on PATH) the build env's nasm, the next
//!                               `nasm` on PATH, run in the source's directory on its bare
//!                               name, the -o/-MD/-MF/-I/-P paths made absolute first: no
//!                               build path in the object (nasm.zig, slice10 D286); with
//!                               --reproducible: no time stamp in a COFF object (slice12)
//!
//! <triple> is one of target.zig's GNU triples: x86_64-w64-mingw32,
//! aarch64-w64-mingw32, x86_64-linux-gnu, aarch64-linux-gnu,
//! x86_64-apple-darwin, aarch64-apple-darwin (slice7 D173). For a real nm,
//! a build env adds llvm-tools (llvm-nm).
//!
//! Called as zig-toolchain:
//!   zig-toolchain close-pc [--libs "<words>"] <file.pc>...   (closepc.zig)
//!   zig-toolchain configure <configure script> [args...]     an autotools cross
//!                                                             configure for the
//!                                                             activation's target,
//!                                                             host tools fenced off
//!                                                             (configure.zig)
//!   zig-toolchain check-alignment [--expect <subdir>,...] [--published <channel>] <dir>...
//!                                                             one build number per package
//!                                                             across subdirs, compared with
//!                                                             a published channel (alignment.zig)
//!   zig-toolchain <triple>-<tool> <args>...                   the tool, by name
//!   zig-toolchain provenance [--out <file>]                   which zig built this package:
//!                                                             <sub-prefix>/provenance/<pkg>.txt
//!                                                             (provenance.zig, slice8 D250)
//!   zig-toolchain pe-machine <file>...                        a PE/COFF file's machine
//!   zig-toolchain obj-machine <file>...                       a PE/COFF, ELF or Mach-O file's
//!                                                             format and machine: `<file>: pe x86_64`
//!   zig-toolchain version | --version
//!   zig-toolchain triples                                     the GNU triples, one per line
//!   zig-toolchain tools [<triple>]                            the <tool> names, one per line
//!                                                             (the recipe links <triple>-<tool>;
//!                                                             no dlltool, windres, rc for a
//!                                                             linux or macOS triple)
//!
//! zig is $ZIG_BIN when set and not empty (both zigs, decision D11; the
//! default leg points it at upstream zig, the ziglang.org archive, slice8
//! D242, D250), else `zig` on PATH.
//! ZIG_TOOLCHAIN_TRACE=1 prints `zig-toolchain: using <zig>` and the
//! command to stderr before running it. On posix the wrapper replaces
//! itself with zig (execve); elsewhere it runs zig and passes on its exit
//! code. When SOURCE_DATE_EPOCH is set and not empty (the activation sets
//! it in recipe builds, slice8 D232), the wrapper turns ASLR off for zig
//! on a linux host first (zig-toolchain-core's address_space, slice8
//! S8-F59, D270): zig 0.17.1's register choice depends on addresses for
//! some inputs; a refusal (seccomp) leaves ASLR on.
//! zig runs without ZIG_LIBCXX in its environment (register M-16):
//! conda-forge's macOS-host zig links the env's shared libc++
//! (@rpath/libc++.1.dylib) for a darwin target when it is exactly
//! `shared`, which conda-forge's zig activation sets under CONDA_BUILD
//! (r-zig register C-2). Upstream zig and linux-host zig never read it.
const std = @import("std");
const builtin = @import("builtin");
const mem = std.mem;
const Io = std.Io;
const target = @import("target.zig");
const flags = @import("flags.zig");
const binutils = @import("binutils.zig");
const closepc = @import("closepc.zig");
const alignment = @import("alignment.zig");
const configure = @import("configure.zig");
const provenance = @import("provenance.zig");
const shared = @import("shared.zig");
const nasm = @import("nasm.zig");

pub const version = "0.4.0";

const Tool = enum {
    cc,
    cxx,
    ar,
    ranlib,
    dlltool,
    windres,
    rc,
    strip,
    unsupported,

    fn fromName(name: []const u8) ?Tool {
        const map = std.StaticStringMap(Tool).initComptime(.{
            .{ "cc", .cc },               .{ "gcc", .cc },              .{ "c++", .cxx },
            .{ "g++", .cxx },             .{ "ar", .ar },               .{ "ranlib", .ranlib },
            .{ "dlltool", .dlltool },     .{ "windres", .windres },     .{ "rc", .rc },
            .{ "strip", .strip },         .{ "nm", .unsupported },      .{ "objdump", .unsupported },
            .{ "objcopy", .unsupported }, .{ "readelf", .unsupported }, .{ "addr2line", .unsupported },
            .{ "ld", .unsupported },      .{ "as", .unsupported },
        });
        return map.get(name);
    }
};

/// The names this binary is installed under (recipes/zig-toolchain).
pub const tool_names = [_][]const u8{ "cc", "c++", "ar", "ranlib", "dlltool", "windres", "rc", "strip", "nm", "objdump", "objcopy", "readelf", "addr2line", "ld", "as" };

/// The tools that exist only for a Windows target. A linux or macOS
/// triple has no wrapper of these names: a configure script that probes
/// for `<host>-windres` must not find one.
fn windowsOnly(name: []const u8) bool {
    for ([_][]const u8{ "dlltool", "windres", "rc" }) |n| if (mem.eql(u8, n, name)) return true;
    return false;
}

/// The tool names linked for target t.
pub fn toolsFor(t: target.Target, buf: *[tool_names.len][]const u8) []const []const u8 {
    var n: usize = 0;
    for (tool_names) |x| {
        if (t.os != .windows and windowsOnly(x)) continue;
        buf[n] = x;
        n += 1;
    }
    return buf[0..n];
}

const Call = struct { target: target.Target, tool: Tool, name: []const u8 };

/// `<triple>-<tool>`, the name without directory or .exe.
fn parseName(name: []const u8) ?Call {
    const dash = mem.lastIndexOfScalar(u8, name, '-') orelse return null;
    const t = target.fromGnu(name[0..dash]) orelse return null;
    const tn = name[dash + 1 ..];
    if (t.os != .windows and windowsOnly(tn)) return null;
    const tool = Tool.fromName(tn) orelse return null;
    return .{ .target = t, .tool = tool, .name = name };
}

fn baseName(arg: []const u8) []const u8 {
    const base = std.fs.path.basename(arg);
    if (base.len > 4 and std.ascii.eqlIgnoreCase(base[base.len - 4 ..], ".exe")) return base[0 .. base.len - 4];
    return base;
}

const usage_text =
    \\usage: <triple>-{cc,c++,ar,ranlib,dlltool,windres,rc,strip} [args...]
    \\       nasm [args...]   (as <prefix>/lib/zig-toolchain/nasm/nasm)
    \\       zig-toolchain <triple>-<tool> [args...]
    \\       zig-toolchain close-pc [--libs "<words>"] <file.pc>...
    \\       zig-toolchain configure <configure script> [args...]
    \\       zig-toolchain check-alignment [--expect <subdir>,...] [--published <channel>] <dir>...
    \\       zig-toolchain provenance [--out <file>]
    \\       zig-toolchain pe-machine <file>...
    \\       zig-toolchain obj-machine <file>...
    \\       zig-toolchain version
    \\       zig-toolchain triples
    \\       zig-toolchain tools [<triple>]
    \\triples: x86_64-w64-mingw32 aarch64-w64-mingw32 x86_64-linux-gnu aarch64-linux-gnu
    \\         x86_64-apple-darwin aarch64-apple-darwin
    \\
;

pub fn main(init: std.process.Init) !u8 {
    const a = init.arena.allocator();
    const io = init.io;
    const args: []const []const u8 = try init.minimal.args.toSlice(a);
    if (args.len == 0) {
        std.debug.print("{s}", .{usage_text});
        return 2;
    }
    if (parseName(baseName(args[0]))) |c| return runTool(init, c, args[1..]);
    if (mem.eql(u8, baseName(args[0]), "nasm")) return runNasm(io, a, init.environ_map, args[1..]);
    if (args.len < 2) {
        std.debug.print("{s}", .{usage_text});
        return 2;
    }
    const sub = args[1];
    if (mem.eql(u8, sub, "close-pc")) return closepc.run(io, a, args[2..]);
    if (mem.eql(u8, sub, "check-alignment")) return alignment.run(io, a, args[2..]);
    if (mem.eql(u8, sub, "configure")) return configure.run(io, a, init.environ_map, zigPath(init.environ_map), args[2..]);
    if (mem.eql(u8, sub, "provenance")) return provenance.run(io, a, init.environ_map, zigPath(init.environ_map), version, args[2..]);
    if (mem.eql(u8, sub, "pe-machine")) return peMachine(io, a, args[2..]);
    if (mem.eql(u8, sub, "obj-machine")) return objMachine(io, a, args[2..]);
    if (mem.eql(u8, sub, "triples")) {
        for (target.all) |t| {
            const line = std.fmt.allocPrint(a, "{s}\n", .{t.gnu}) catch return 1;
            Io.File.stdout().writeStreamingAll(io, line) catch return 1;
        }
        return 0;
    }
    if (mem.eql(u8, sub, "tools")) {
        var buf: [tool_names.len][]const u8 = undefined;
        const names: []const []const u8 = if (args.len > 2) blk: {
            const t = target.fromGnu(args[2]) orelse {
                std.debug.print("zig-toolchain tools: unknown triple '{s}'\n", .{args[2]});
                return 2;
            };
            break :blk toolsFor(t, &buf);
        } else &tool_names;
        for (names) |n| {
            const line = std.fmt.allocPrint(a, "{s}\n", .{n}) catch return 1;
            Io.File.stdout().writeStreamingAll(io, line) catch return 1;
        }
        return 0;
    }
    if (mem.eql(u8, sub, "version") or mem.eql(u8, sub, "--version")) {
        std.debug.print("zig-toolchain {s}\n", .{version});
        return 0;
    }
    if (parseName(sub)) |c| return runTool(init, c, args[2..]);
    std.debug.print("{s}", .{usage_text});
    return 2;
}

/// zig: $ZIG_BIN when set and not empty, else "zig" (found on PATH).
fn zigPath(env: *const std.process.Environ.Map) []const u8 {
    if (env.get("ZIG_BIN")) |z| if (z.len > 0) return z;
    return "zig";
}

/// For the trace line only: where PATH finds `name`.
fn which(io: Io, a: mem.Allocator, env: *const std.process.Environ.Map, name: []const u8) []const u8 {
    if (mem.indexOfScalar(u8, name, '/') != null) return name;
    const path = env.get("PATH") orelse return name;
    var it = mem.tokenizeScalar(u8, path, if (builtin.os.tag == .windows) ';' else ':');
    while (it.next()) |dir| {
        const p = std.fs.path.join(a, &.{ dir, name }) catch return name;
        Io.Dir.cwd().access(io, p, .{ .execute = true }) catch continue;
        return p;
    }
    return name;
}

fn runTool(init: std.process.Init, c: Call, rest: []const []const u8) !u8 {
    switch (c.tool) {
        .strip => return 0,
        .unsupported => {
            std.debug.print("zig-toolchain: {s} is not available (zig has no such tool; add llvm-tools to the build env)\n", .{c.name});
            return 1;
        },
        else => {},
    }
    const a = init.arena.allocator();
    const io = init.io;
    const env = init.environ_map;
    const zig = zigPath(env);
    // GNU windres' version line: meson's windows module tells a GNU
    // windres by "GNU windres" in `--version` (else "Could not determine
    // type of Windows resource compiler"; slice2 PLAN.md S2-F26, D120).
    // rzig's windres prints the same words from r-zig build 13.
    if (c.tool == .windres) for (rest) |x| if (mem.eql(u8, x, "--version") or mem.eql(u8, x, "-V")) {
        const line = try std.fmt.allocPrint(a, "GNU windres compatible: zig-toolchain {s} (zig rc)\n", .{version});
        Io.File.stdout().writeStreamingAll(io, line) catch return 1;
        return 0;
    };
    // cc and c++: zig-toolchain-core's shared rules first (shared.zig:
    // the linker table, strip, NOICF, -Brepro), then libs' own
    var zig_env: []const [2][]const u8 = &.{};
    const tail: []const []const u8 = switch (c.tool) {
        .cc, .cxx => blk: {
            const lang: []const u8 = if (c.tool == .cxx) "c++" else "cc";
            const debug_inputs: ?bool = if (shared.canReadInputs(rest)) shared.core.debug_info.anyInput(io, rest) else null;
            const s = shared.rewrite(a, lang, c.target, env.get("_LINK_"), debug_inputs, rest) catch |err| switch (err) {
                error.Refused => return 1,
                else => |e| return e,
            };
            zig_env = s.env;
            // the dso_fini object first on linux shared links (D323)
            const words: []const []const u8 = if (flags.wantsDsoFini(c.target, rest))
                try mem.concat(a, []const u8, &.{ &.{dsoFiniPath(io, a, c.target.arch) orelse return 1}, s.words })
            else
                s.words;
            // a query's target without the glibc floor (M-21)
            break :blk try flags.compilerArgs(a, lang, shared.queryTarget(c.target, words), words);
        },
        .ar => try mem.concat(a, []const u8, &.{ &.{"ar"}, rest }),
        .ranlib => try mem.concat(a, []const u8, &.{ &.{"ranlib"}, rest }),
        .dlltool => binutils.dlltoolArgv(a, c.target.arch, rest) catch |err| return if (err == error.Usage) 2 else err,
        .windres => binutils.windresArgv(a, c.target.arch, rest) catch |err| return if (err == error.Usage) 2 else err,
        .rc => try mem.concat(a, []const u8, &.{ &.{ "rc", "/:target", c.target.arch.rc() }, rest }),
        .strip, .unsupported => unreachable,
    };
    // the setjmp shim on x86_64 Windows executable and DLL links (D248)
    const shim: []const []const u8 = if ((c.tool == .cc or c.tool == .cxx) and flags.wantsSetjmpShim(c.target, rest))
        try flags.shimWords(a, rest, setjmpShimPath(io, a) orelse return 1)
    else
        &.{};
    const argv = try mem.concat(a, []const u8, &.{ &.{zig}, tail, shim });

    // ASLR off for zig and what it runs when the build asks for a
    // reproducible result (S8-F59, D270); the flag takes effect at execve
    const address_space = shared.core.address_space.apply(env.get("SOURCE_DATE_EPOCH"));

    if (env.get("ZIG_TOOLCHAIN_TRACE")) |v| if (v.len > 0 and !mem.eql(u8, v, "0")) {
        var line: std.ArrayList(u8) = .empty;
        for (argv, 0..) |x, i| {
            if (i > 0) try line.append(a, ' ');
            try line.appendSlice(a, x);
        }
        std.debug.print("zig-toolchain: using {s}\nzig-toolchain: {s}\n", .{ which(io, a, env, zig), line.items });
        for (zig_env) |kv| std.debug.print("zig-toolchain: env {s}={s}\n", .{ kv[0], kv[1] });
        std.debug.print("zig-toolchain: address space: {s}\n", .{@tagName(address_space)});
    };

    // without ZIG_LIBCXX (M-16), with the shared rules' variables (_LINK_);
    // the environment as it is otherwise
    var trimmed: std.process.Environ.Map = undefined;
    const child_env: ?*const std.process.Environ.Map = if (env.get("ZIG_LIBCXX") != null or zig_env.len > 0) blk: {
        trimmed = try env.clone(a);
        _ = trimmed.swapRemove("ZIG_LIBCXX");
        for (zig_env) |kv| try trimmed.put(kv[0], kv[1]);
        break :blk &trimmed;
    } else null;

    if (builtin.os.tag == .windows) {
        var child = std.process.spawn(io, .{ .argv = argv, .environ_map = child_env }) catch |err| return cannotRun(zig, err);
        const term = child.wait(io) catch return 1;
        return switch (term) {
            .exited => |code| code,
            else => 1,
        };
    }
    const err = std.process.replace(io, .{ .argv = argv, .environ_map = child_env });
    return cannotRun(zig, err);
}

/// `nasm` (nasm.zig): the next `nasm` on PATH that is not this binary
/// (the link that called it comes first), in the source's directory.
/// ZIG_TOOLCHAIN_TRACE prints the command and directory.
fn runNasm(io: Io, a: mem.Allocator, env: *const std.process.Environ.Map, rest: []const []const u8) !u8 {
    const real = realNasm(io, a, env) orelse {
        std.debug.print("zig-toolchain: no nasm on PATH besides this wrapper (add nasm to the build env)\n", .{});
        return 127;
    };
    const cwd = try std.process.currentPathAlloc(io, a);
    const p = try nasm.plan(a, cwd, rest);
    const argv = try mem.concat(a, []const u8, &.{ &.{real}, p.args });
    if (env.get("ZIG_TOOLCHAIN_TRACE")) |v| if (v.len > 0 and !mem.eql(u8, v, "0")) {
        std.debug.print("zig-toolchain: (in {s}) {s}\n", .{ p.dir orelse cwd, try mem.join(a, " ", argv) });
    };
    const cwd_opt: std.process.Child.Cwd = if (p.dir) |d| .{ .path = d } else .inherit;
    if (builtin.os.tag == .windows) {
        var child = std.process.spawn(io, .{ .argv = argv, .cwd = cwd_opt }) catch |err| return cannotRunNasm(err);
        const term = child.wait(io) catch return 1;
        return switch (term) {
            .exited => |code| code,
            else => 1,
        };
    }
    // std.process.replace applies .cwd on macOS only (zig 0.17.1's
    // processReplace): change directory here, then exec
    if (p.dir) |d| std.process.setCurrentPath(io, d) catch |err| {
        std.debug.print("zig-toolchain: cannot change to {s}: {t}\n", .{ d, err });
        return 1;
    };
    const err = std.process.replace(io, .{ .argv = argv });
    return cannotRunNasm(err);
}

/// The real path of the first executable `nasm` on PATH that is not this
/// binary (the wrapper link resolves to zig-toolchain).
fn realNasm(io: Io, a: mem.Allocator, env: *const std.process.Environ.Map) ?[]const u8 {
    const self = std.process.executablePathAlloc(io, a) catch return null;
    const path = env.get("PATH") orelse return null;
    const exe = if (builtin.os.tag == .windows) "nasm.exe" else "nasm";
    var it = mem.tokenizeScalar(u8, path, if (builtin.os.tag == .windows) ';' else ':');
    while (it.next()) |dir| {
        const p = std.fs.path.join(a, &.{ dir, exe }) catch return null;
        Io.Dir.cwd().access(io, p, .{ .execute = true }) catch continue;
        const r = Io.Dir.cwd().realPathFileAlloc(io, p, a) catch continue;
        if (mem.eql(u8, r, self)) continue;
        // absolute: nasm runs after the change of directory
        return r;
    }
    return null;
}

fn cannotRunNasm(err: anyerror) u8 {
    std.debug.print("zig-toolchain: cannot run nasm: {t} (add nasm to the build env)\n", .{err});
    return if (err == error.FileNotFound) 127 else 126;
}

/// <prefix>/lib/zig-toolchain/<arch>-linux-gnu/dso_fini.o (build.zig,
/// D323), from this binary's own path, or null with a message when it is
/// missing.
fn dsoFiniPath(io: Io, a: mem.Allocator, arch: target.Arch) ?[]const u8 {
    const bin = std.process.executableDirPathAlloc(io, a) catch |err| {
        std.debug.print("zig-toolchain: cannot find its own path: {t}\n", .{err});
        return null;
    };
    const rel = std.fmt.allocPrint(a, "lib/zig-toolchain/{s}-linux-gnu/dso_fini.o", .{@tagName(arch)}) catch return null;
    const p = std.fs.path.join(a, &.{ std.fs.path.dirname(bin) orelse bin, rel }) catch return null;
    Io.Dir.cwd().access(io, p, .{}) catch |err| {
        std.debug.print("zig-toolchain: missing {s} ({t}); reinstall zig-toolchain\n", .{ p, err });
        return null;
    };
    return p;
}

/// Where the build installs the setjmp shim, relative to the install
/// prefix (build.zig); the wrapper is <prefix>/bin/zig-toolchain.
pub const setjmp_shim_rel = "lib/zig-toolchain/x86_64-windows-gnu/setjmp-shim.o";

/// <prefix>/lib/zig-toolchain/x86_64-windows-gnu/setjmp-shim.o, from this
/// binary's own path (symlinks resolved, so a triple-named link finds it
/// too), or null with a message when it is missing.
fn setjmpShimPath(io: Io, a: mem.Allocator) ?[]const u8 {
    const bin = std.process.executableDirPathAlloc(io, a) catch |err| {
        std.debug.print("zig-toolchain: cannot find its own path: {t}\n", .{err});
        return null;
    };
    const p = std.fs.path.join(a, &.{ std.fs.path.dirname(bin) orelse bin, setjmp_shim_rel }) catch return null;
    Io.Dir.cwd().access(io, p, .{}) catch |err| {
        std.debug.print("zig-toolchain: missing {s} ({t}); reinstall zig-toolchain\n", .{ p, err });
        return null;
    };
    return p;
}

/// `zig-toolchain pe-machine <file>...`: each PE image's or COFF object's
/// machine (x86_64, aarch64, or the hex value), one line per file:
/// `<file>: <machine>`. Exit 1 when a file is neither.
fn peMachine(io: Io, a: mem.Allocator, files: []const []const u8) u8 {
    if (files.len == 0) {
        std.debug.print("usage: zig-toolchain pe-machine <file>...\n", .{});
        return 2;
    }
    var status: u8 = 0;
    for (files) |f| {
        const d = Io.Dir.cwd().readFileAlloc(io, f, a, .limited(1 << 30)) catch |err| {
            std.debug.print("{s}: cannot read: {t}\n", .{ f, err });
            status = 1;
            continue;
        };
        const m = machineOf(d) orelse {
            std.debug.print("{s}: not a PE image or COFF object\n", .{f});
            status = 1;
            continue;
        };
        const name = switch (m) {
            0x8664 => "x86_64",
            0xaa64 => "aarch64",
            else => std.fmt.allocPrint(a, "0x{x:0>4}", .{m}) catch "?",
        };
        const line = std.fmt.allocPrint(a, "{s}: {s}\n", .{ f, name }) catch return 1;
        Io.File.stdout().writeStreamingAll(io, line) catch return 1;
    }
    return status;
}

/// A PE image's machine (MZ, e_lfanew, "PE\0\0", machine), else a COFF
/// object's first u16 when it is a known machine.
fn machineOf(d: []const u8) ?u16 {
    if (d.len >= 0x40 and d[0] == 'M' and d[1] == 'Z') {
        const off: usize = mem.readInt(u32, d[0x3c..][0..4], .little);
        if (off > d.len or d.len - off < 6 or !mem.eql(u8, d[off..][0..4], "PE\x00\x00")) return null;
        return mem.readInt(u16, d[off + 4 ..][0..2], .little);
    }
    if (d.len >= 20) {
        const m = mem.readInt(u16, d[0..2], .little);
        if (m == 0x8664 or m == 0xaa64) return m;
    }
    return null;
}

const Format = enum { pe, elf, macho };
const Obj = struct { format: Format, arch: ?target.Arch, raw: u32 };

/// An ELF (64-bit, little endian) or Mach-O (64-bit) file's machine, else
/// a PE image's or COFF object's (machineOf).
fn objOf(d: []const u8) ?Obj {
    if (d.len >= 20 and mem.eql(u8, d[0..4], "\x7fELF") and d[4] == 2 and d[5] == 1) {
        const m = mem.readInt(u16, d[18..20], .little);
        return .{ .format = .elf, .raw = m, .arch = switch (m) {
            62 => .x86_64,
            183 => .aarch64,
            else => null,
        } };
    }
    if (d.len >= 8 and mem.readInt(u32, d[0..4], .little) == 0xfeedfacf) {
        const m = mem.readInt(u32, d[4..8], .little);
        return .{ .format = .macho, .raw = m, .arch = switch (m) {
            0x01000007 => .x86_64,
            0x0100000c => .aarch64,
            else => null,
        } };
    }
    const m = machineOf(d) orelse return null;
    return .{ .format = .pe, .raw = m, .arch = switch (m) {
        0x8664 => .x86_64,
        0xaa64 => .aarch64,
        else => null,
    } };
}

/// `zig-toolchain obj-machine <file>...`: `<file>: <pe|elf|macho>
/// <x86_64|aarch64|0x...>`, one line per file. Exit 1 when a file is none
/// of these.
fn objMachine(io: Io, a: mem.Allocator, files: []const []const u8) u8 {
    if (files.len == 0) {
        std.debug.print("usage: zig-toolchain obj-machine <file>...\n", .{});
        return 2;
    }
    var status: u8 = 0;
    for (files) |f| {
        const d = Io.Dir.cwd().readFileAlloc(io, f, a, .limited(1 << 30)) catch |err| {
            std.debug.print("{s}: cannot read: {t}\n", .{ f, err });
            status = 1;
            continue;
        };
        const o = objOf(d) orelse {
            std.debug.print("{s}: not a PE, ELF or Mach-O file\n", .{f});
            status = 1;
            continue;
        };
        const arch = if (o.arch) |x| @tagName(x) else std.fmt.allocPrint(a, "0x{x}", .{o.raw}) catch "?";
        const line = std.fmt.allocPrint(a, "{s}: {t} {s}\n", .{ f, o.format, arch }) catch return 1;
        Io.File.stdout().writeStreamingAll(io, line) catch return 1;
    }
    return status;
}

fn cannotRun(zig: []const u8, err: anyerror) u8 {
    std.debug.print("zig-toolchain: cannot run {s}: {t} (set ZIG_BIN or put zig on PATH)\n", .{ zig, err });
    return if (err == error.FileNotFound) 127 else 126;
}

test {
    _ = target;
    _ = nasm;
    _ = flags;
    _ = binutils;
    _ = closepc;
    _ = alignment;
    _ = configure;
    _ = provenance;
    _ = shared;
}

test "names" {
    const c = parseName("aarch64-w64-mingw32-c++").?;
    try std.testing.expectEqual(Tool.cxx, c.tool);
    try std.testing.expectEqualStrings("aarch64-windows-gnu", c.target.zig);
    try std.testing.expectEqual(Tool.cc, parseName(baseName("/x/bin/x86_64-w64-mingw32-cc")).?.tool);
    try std.testing.expectEqualStrings("x86_64-linux-gnu.2.17", parseName("x86_64-linux-gnu-cc").?.target.zig);
    try std.testing.expectEqual(Tool.cxx, parseName("aarch64-apple-darwin-c++").?.tool);
    try std.testing.expect(parseName("x86_64-linux-gnu-windres") == null);
    try std.testing.expect(parseName("aarch64-apple-darwin-dlltool") == null);
    try std.testing.expect(parseName("x86_64-pc-linux-gnu-cc") == null);
    try std.testing.expect(parseName("zig-toolchain") == null);
    try std.testing.expectEqual(Tool.strip, parseName("x86_64-w64-mingw32-strip").?.tool);
    try std.testing.expectEqual(Tool.unsupported, parseName("aarch64-w64-mingw32-nm").?.tool);
    for (tool_names) |n| {
        const name = try std.fmt.allocPrint(std.testing.allocator, "x86_64-w64-mingw32-{s}", .{n});
        defer std.testing.allocator.free(name);
        try std.testing.expect(parseName(name) != null);
    }
    var buf: [tool_names.len][]const u8 = undefined;
    try std.testing.expectEqual(tool_names.len, toolsFor(target.fromGnu("aarch64-w64-mingw32").?, &buf).len);
    const unix = toolsFor(target.fromGnu("x86_64-apple-darwin").?, &buf);
    try std.testing.expectEqual(tool_names.len - 3, unix.len);
    for (unix) |n| {
        const name = try std.fmt.allocPrint(std.testing.allocator, "x86_64-apple-darwin-{s}", .{n});
        defer std.testing.allocator.free(name);
        try std.testing.expect(parseName(name) != null);
    }
}

test "machineOf" {
    var pe: [0x90]u8 = @splat(0);
    pe[0] = 'M';
    pe[1] = 'Z';
    pe[0x3c] = 0x80;
    @memcpy(pe[0x80..0x84], "PE\x00\x00");
    pe[0x84] = 0x64;
    pe[0x85] = 0xaa;
    try std.testing.expectEqual(@as(?u16, 0xaa64), machineOf(&pe));
    try std.testing.expectEqual(@as(?u16, null), machineOf("not a PE file at all, no"));
    // e_lfanew near 0xFFFFFFFF: "not a PE image", not an overflow panic
    pe[0x3c] = 0xfe;
    pe[0x3d] = 0xff;
    pe[0x3e] = 0xff;
    pe[0x3f] = 0xff;
    try std.testing.expectEqual(@as(?u16, null), machineOf(&pe));
}

test "objOf" {
    var elf: [64]u8 = @splat(0);
    @memcpy(elf[0..4], "\x7fELF");
    elf[4] = 2;
    elf[5] = 1;
    elf[18] = 183;
    const e = objOf(&elf).?;
    try std.testing.expectEqual(Format.elf, e.format);
    try std.testing.expectEqual(target.Arch.aarch64, e.arch.?);
    var mo: [32]u8 = @splat(0);
    mem.writeInt(u32, mo[0..4], 0xfeedfacf, .little);
    mem.writeInt(u32, mo[4..8], 0x01000007, .little);
    try std.testing.expectEqual(target.Arch.x86_64, objOf(&mo).?.arch.?);
    try std.testing.expectEqual(Format.macho, objOf(&mo).?.format);
    try std.testing.expect(objOf("plain text, not an object file") == null);
}
