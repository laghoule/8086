const std = @import("std");

test {
    _ = @import("cpu_test_harness.zig");
    _ = @import("cpu_tests_data.zig");
    _ = @import("cpu_tests_arithmetic.zig");
    _ = @import("cpu_tests_control.zig");
    _ = @import("cpu_tests_interrupt.zig");
    _ = @import("cpu_tests_string.zig");
    _ = @import("cpu_tests_operand.zig");
    _ = @import("cpu_tests_extra.zig");
    _ = @import("cpu_tests_coverage.zig");
    _ = @import("cpu_tests_coverage_ops.zig");
    _ = @import("cpu_tests_sweep.zig");
    _ = @import("main.zig");
}
