const std = @import("std");

const cpu = @import("cpu");
const harness = @import("cpu_test_harness.zig");
const run_vector = harness.run_vector;
const TestState = harness.TestState;
const TestVector = harness.TestVector;
const PortPatch = harness.PortPatch;

test "jumps, calls and returns (part 1)" {
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xEB, 0x05 },
        .expected_state = .{ .registers = .{ .ip = 0x0107 } },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xE9, 0x00, 0x10 },
        .expected_state = .{ .registers = .{ .ip = 0x1103 } },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xEA, 0x34, 0x12, 0x78, 0x56 },
        .expected_state = .{ .registers = .{ .cs = 0x5678, .ip = 0x1234 } },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .sp = 0x1000, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xE8, 0x10, 0x00 },
        .expected_state = .{
            .registers = .{ .sp = 0x0FFE, .ip = 0x0113 },
            .memory = &.{ 0x03, 0x01 },
            .memory_offset = 0x0FFE,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .sp = 0x1000, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x9A, 0x34, 0x12, 0x78, 0x56 },
        .expected_state = .{
            .registers = .{ .sp = 0x0FFC, .cs = 0x5678, .ip = 0x1234 },
            .memory = &.{ 0x05, 0x01, 0x00, 0x00 },
            .memory_offset = 0x0FFC,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .sp = 0x0FFE, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
        .opcode_bytes = &.{0xC3},
        .expected_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x1234 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .sp = 0x0FFE, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
        .opcode_bytes = &.{ 0xC2, 0x04, 0x00 },
        .expected_state = .{
            .registers = .{ .sp = 0x1004, .ip = 0x1234 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
    });
}

test "jumps, calls and returns (part 2)" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .sp = 0x0FFA, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12, 0x78, 0x56 },
            .memory_offset = 0x0FFA,
        },
        .opcode_bytes = &.{0xCB},
        .expected_state = .{
            .registers = .{ .sp = 0x0FFE, .cs = 0x5678, .ip = 0x1234 },
            .memory = &.{ 0x34, 0x12, 0x78, 0x56 },
            .memory_offset = 0x0FFA,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .sp = 0x0FFA, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12, 0x78, 0x56 },
            .memory_offset = 0x0FFA,
        },
        .opcode_bytes = &.{ 0xCA, 0x04, 0x00 },
        .expected_state = .{
            .registers = .{ .sp = 0x1002, .cs = 0x5678, .ip = 0x1234 },
            .memory = &.{ 0x34, 0x12, 0x78, 0x56 },
            .memory_offset = 0x0FFA,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x1234, .sp = 0x1000, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xFF, 0xD0 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .sp = 0x0FFE, .ip = 0x1234 },
            .memory = &.{ 0x02, 0x01 },
            .memory_offset = 0x0FFE,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x1234, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xFF, 0xE0 },
        .expected_state = .{ .registers = .{ .ax = 0x1234, .ip = 0x1234 } },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12, 0x78, 0x56 },
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0xFF, 0x1E, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .sp = 0x0FFC, .cs = 0x5678, .ip = 0x1234 },
            .memory = &.{ 0x04, 0x01, 0x00, 0x00 },
            .memory_offset = 0x0FFC,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12, 0x78, 0x56 },
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0xFF, 0x2E, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .cs = 0x5678, .ip = 0x1234 },
        },
    });
}

test "conditional jumps and loops (part 1)" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_zero,
        },
        .opcode_bytes = &.{ 0x74, 0x05 },
        .expected_state = .{
            .registers = .{ .ip = 0x0107 },
            .flags = cpu.flags_reset | cpu.flag_zero,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x74, 0x05 },
        .expected_state = .{ .registers = .{ .ip = 0x0102 } },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x75, 0x05 },
        .expected_state = .{ .registers = .{ .ip = 0x0107 } },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_overflow,
        },
        .opcode_bytes = &.{ 0x70, 0x05 },
        .expected_state = .{
            .registers = .{ .ip = 0x0107 },
            .flags = cpu.flags_reset | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{ 0x72, 0x05 },
        .expected_state = .{
            .registers = .{ .ip = 0x0107 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x73, 0x05 },
        .expected_state = .{ .registers = .{ .ip = 0x0107 } },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x77, 0x05 },
        .expected_state = .{ .registers = .{ .ip = 0x0107 } },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{ 0x76, 0x05 },
        .expected_state = .{
            .registers = .{ .ip = 0x0107 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
    });
}

test "conditional jumps and loops (part 2)" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_sign,
        },
        .opcode_bytes = &.{ 0x78, 0x05 },
        .expected_state = .{
            .registers = .{ .ip = 0x0107 },
            .flags = cpu.flags_reset | cpu.flag_sign,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x79, 0x05 },
        .expected_state = .{ .registers = .{ .ip = 0x0107 } },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_parity,
        },
        .opcode_bytes = &.{ 0x7A, 0x05 },
        .expected_state = .{
            .registers = .{ .ip = 0x0107 },
            .flags = cpu.flags_reset | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x7B, 0x05 },
        .expected_state = .{ .registers = .{ .ip = 0x0107 } },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_sign,
        },
        .opcode_bytes = &.{ 0x7C, 0x05 },
        .expected_state = .{
            .registers = .{ .ip = 0x0107 },
            .flags = cpu.flags_reset | cpu.flag_sign,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x7D, 0x05 },
        .expected_state = .{ .registers = .{ .ip = 0x0107 } },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_zero,
        },
        .opcode_bytes = &.{ 0x7E, 0x05 },
        .expected_state = .{
            .registers = .{ .ip = 0x0107 },
            .flags = cpu.flags_reset | cpu.flag_zero,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x7F, 0x05 },
        .expected_state = .{ .registers = .{ .ip = 0x0107 } },
    });
}

test "conditional jumps and loops (part 3)" {
    try run_vector(.{
        .initial_state = .{ .registers = .{ .cx = 0x0002, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xE2, 0xFE },
        .expected_state = .{ .registers = .{ .cx = 0x0001, .ip = 0x0100 } },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .cx = 0x0001, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xE2, 0x05 },
        .expected_state = .{ .registers = .{ .cx = 0x0000, .ip = 0x0102 } },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .cx = 0x0002, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_zero,
        },
        .opcode_bytes = &.{ 0xE1, 0x05 },
        .expected_state = .{
            .registers = .{ .cx = 0x0001, .ip = 0x0107 },
            .flags = cpu.flags_reset | cpu.flag_zero,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .cx = 0x0002, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xE0, 0x05 },
        .expected_state = .{ .registers = .{ .cx = 0x0001, .ip = 0x0107 } },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .cx = 0x0000, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xE3, 0x05 },
        .expected_state = .{ .registers = .{ .cx = 0x0000, .ip = 0x0107 } },
    });
}

test "flags, wait, halt and lock (part 1)" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{0xF8},
        .expected_state = .{
            .registers = .{ .ip = 0x0101 },
            .flags = cpu.flags_reset,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{0xF9},
        .expected_state = .{
            .registers = .{ .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{0xF5},
        .expected_state = .{
            .registers = .{ .ip = 0x0101 },
            .flags = cpu.flags_reset,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_interrupt |
                cpu.flag_direction,
        },
        .opcode_bytes = &.{0xFA},
        .expected_state = .{
            .registers = .{ .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_direction,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{0xFB},
        .expected_state = .{
            .registers = .{ .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_interrupt,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_direction,
        },
        .opcode_bytes = &.{0xFC},
        .expected_state = .{
            .registers = .{ .ip = 0x0101 },
            .flags = cpu.flags_reset,
        },
    });
}

test "flags, wait, halt and lock (part 2)" {
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{0xFD},
        .expected_state = .{
            .registers = .{ .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_direction,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{0x9B},
        .expected_state = .{ .registers = .{ .ip = 0x0101 } },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{0xF4},
        .expected_state = .{ .registers = .{ .ip = 0x0101 } },
        .expected_step = .{ .kind = .halted },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xF0, 0x90 },
        .expected_state = .{ .registers = .{ .ip = 0x0102 } },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .bp = 0x1000, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD8, 0x46, 0x04 },
        .expected_state = .{
            .registers = .{ .bp = 0x1000, .ip = 0x0103 },
        },
    });
}
