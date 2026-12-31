//! Test-root aggregator. Module tests live beside the code they exercise; this
//! file only imports the CPU and monitor roots.

const std = @import("std");

test {
    _ = @import("cpu.zig");
    _ = @import("main.zig");
}
