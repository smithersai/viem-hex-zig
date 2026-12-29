const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const upstream = b.dependency("voltaire", .{});
    const primitives = b.addModule("voltaire_primitives", .{
        .root_source_file = upstream.path("packages/voltaire-zig/src/primitives/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    const lib = b.addModule("viem_hex", .{
        .root_source_file = b.path("src/root.zig"),
        .imports = &.{.{ .name = "primitives", .module = primitives }},
        .target = target,
        .optimize = optimize,
    });

    const tests = b.addTest(.{ .root_module = lib });
    b.step("check", "Type-check tests for the target").dependOn(&tests.step);
    b.step("test", "Run unit tests").dependOn(&b.addRunArtifact(tests).step);

    const demo = b.addExecutable(.{
        .name = "viem_hex-demo",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/demo.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "viem_hex", .module = lib }},
        }),
    });
    b.installArtifact(demo);
    b.step("example", "Encode a quantity and byte string").dependOn(&b.addRunArtifact(demo).step);

    const runner = b.addExecutable(.{
        .name = "viem_hex-batch",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tests/parity.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "viem_hex", .module = lib }},
        }),
    });
    const compare = b.addSystemCommand(&.{ "node", "tests/parity.mjs" });
    compare.addArtifactArg(runner);
    b.step("parity", "Compare three viem versions").dependOn(&compare.step);
}
