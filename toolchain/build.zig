//! zig-toolchain: one binary (src/main.zig) plus its data files.
//!
//!   zig build -Doptimize=safe [--prefix <p>]
//!     <p>/bin/zig-toolchain
//!     <p>/share/zig-toolchain/<triple>.cmake, <triple>.ini   (CMake toolchain, meson cross files)
//!     <p>/etc/conda/activate.d/zig-toolchain_activate.sh     (rattler-build build env)
//!     <p>/lib/zig-toolchain/x86_64-windows-gnu/setjmp-shim.o (wrappers add it to win-64 links)
//!   zig build test
//!
//! The triple-named links (<p>/bin/<triple>-<tool> -> zig-toolchain) are made
//! by recipes/zig-toolchain/build.sh.
const std = @import("std");
const zon = @import("build.zig.zon");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        // no debug info in a release binary (4.3 MB -> about 1 MB)
        .strip = optimize != .debug,
    });
    // zig-toolchain-core (https://github.com/luciorq/zig-toolchain-core),
    // named by url and hash in build.zig.zon (slice11 P81); `zig build
    // --fork=<core checkout>` builds against a local core
    const core = b.dependency("zig_toolchain_core", .{});
    // the url and hash, for `zig-toolchain provenance` (src/provenance.zig)
    const zon_core = zon.dependencies.zig_toolchain_core;
    const core_opts = b.addOptions();
    core_opts.addOption([]const u8, "url", zon_core.url);
    core_opts.addOption([]const u8, "hash", zon_core.hash);
    mod.addOptions("zig_toolchain_core_pkg", core_opts);
    // the shared rules (src/shared.zig): core's root
    mod.addImport("zig_toolchain_core", b.createModule(.{
        .root_source_file = core.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    }));
    const exe = b.addExecutable(.{ .name = "zig-toolchain", .root_module = mod });
    b.installArtifact(exe);

    for ([_][]const u8{ "x86_64-w64-mingw32", "aarch64-w64-mingw32", "x86_64-linux-gnu", "aarch64-linux-gnu", "x86_64-apple-darwin", "aarch64-apple-darwin" }) |t| {
        const cmake = b.fmt("{s}.cmake", .{t});
        const ini = b.fmt("{s}.ini", .{t});
        b.getInstallStep().dependOn(&b.addInstallFile(b.path(b.fmt("share/{s}", .{cmake})), b.fmt("share/zig-toolchain/{s}", .{cmake})).step);
        b.getInstallStep().dependOn(&b.addInstallFile(b.path(b.fmt("share/{s}", .{ini})), b.fmt("share/zig-toolchain/{s}", .{ini})).step);
    }
    b.getInstallStep().dependOn(&b.addInstallFile(b.path("share/activate.sh"), "etc/conda/activate.d/zig-toolchain_activate.sh").step);

    // the setjmp shim that the wrappers add to x86_64 Windows executable
    // and DLL links (register M-3, D248), from the checked-in
    // zig-toolchain-core release (build.zig.zon), built as
    // that repository's build.zig builds it: ReleaseSmall, stripped, so its
    // bytes depend only on the source and the zig
    const shim = b.addObject(.{
        .name = "setjmp-shim",
        .root_module = b.createModule(.{
            .root_source_file = core.path("src/shim/setjmp.zig"),
            .target = b.resolveTargetQuery(.{ .cpu_arch = .x86_64, .os_tag = .windows, .abi = .gnu }),
            .optimize = .ReleaseSmall,
            .strip = true,
        }),
    });
    b.getInstallStep().dependOn(&b.addInstallFile(shim.getEmittedBin(), "lib/zig-toolchain/x86_64-windows-gnu/setjmp-shim.o").step);

    // the dso_fini object that the wrappers put first on every linux-gnu
    // shared link (zig-toolchain-core's src/shim/dso_fini.zig, slice10
    // D323, S10-F32), one per linux arch, built as that repository's
    // build.zig builds it: ReleaseSmall, stripped, position independent
    for ([_]std.Target.Cpu.Arch{ .x86_64, .aarch64 }) |arch| {
        const fini = b.addObject(.{
            .name = "dso_fini",
            .root_module = b.createModule(.{
                .root_source_file = core.path("src/shim/dso_fini.zig"),
                .target = b.resolveTargetQuery(.{ .cpu_arch = arch, .os_tag = .linux, .abi = .gnu }),
                .optimize = .ReleaseSmall,
                .strip = true,
                .pic = true,
            }),
        });
        b.getInstallStep().dependOn(&b.addInstallFile(fini.getEmittedBin(), b.fmt("lib/zig-toolchain/{t}-linux-gnu/dso_fini.o", .{arch})).step);
    }

    const tests = b.addTest(.{ .root_module = mod });
    const run_tests = b.addRunArtifact(tests);
    b.step("test", "Run the unit tests").dependOn(&run_tests.step);
}
