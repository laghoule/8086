const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const cpu_module = b.createModule(.{
        .root_source_file = b.path("src/cpu.zig"),
        .target = target,
        .optimize = optimize,
    });

    const monitor_module = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "cpu", .module = cpu_module },
        },
    });

    const monitor = b.addExecutable(.{
        .name = "monitor",
        .root_module = monitor_module,
    });
    b.installArtifact(monitor);

    const test_module = b.createModule(.{
        .root_source_file = b.path("src/cpu_tests.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "cpu", .module = cpu_module },
        },
    });

    const tests = b.addTest(.{
        .root_module = test_module,
    });
    const run_tests = b.addRunArtifact(tests);

    const test_step = b.step("test", "Run all CPU tests");
    test_step.dependOn(&run_tests.step);
}
