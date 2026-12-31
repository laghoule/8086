const std = @import("std");

const cpu = @import("cpu");
const harness = @import("cpu_test_harness.zig");
const run_vector = harness.run_vector;
const TestState = harness.TestState;
const TestVector = harness.TestVector;
const PortPatch = harness.PortPatch;

const data_vectors = [_]TestVector{
    .{
        .initial_state = .{ .registers = .{ .ax = 0x0012, .bx = 0x0034, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x88, 0xC3 },
        .expected_state = .{
            .registers = .{ .ax = 0x0012, .bx = 0x0012, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x1111, .bx = 0x2222, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x89, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x2222, .bx = 0x2222, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x0011, .bx = 0x0022, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x8A, 0xC3 },
        .expected_state = .{
            .registers = .{ .ax = 0x0022, .bx = 0x0022, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x1111, .bx = 0x2222, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x8B, 0xC3 },
        .expected_state = .{
            .registers = .{ .ax = 0x2222, .bx = 0x2222, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .bx = 0x0034, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x88, 0x1E, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .bx = 0x0034, .ip = 0x0104 },
            .memory = &.{0x34},
            .memory_offset = 0x2000,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .memory = &.{0x77},
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0x8A, 0x06, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0x0077, .ip = 0x0104 },
            .memory = &.{0x77},
            .memory_offset = 0x2000,
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xB0, 0x7F },
        .expected_state = .{
            .registers = .{ .ax = 0x007F, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xB8, 0x34, 0x12 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0103 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xC7, 0x06, 0x00, 0x20, 0x34, 0x12 },
        .expected_state = .{
            .registers = .{ .ip = 0x0106 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x2000,
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xC6, 0x06, 0x00, 0x20, 0x7F },
        .expected_state = .{
            .registers = .{ .ip = 0x0105 },
            .memory = &.{0x7F},
            .memory_offset = 0x2000,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x8E, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .ds = 0x1234, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .cs = 0x1000, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x8C, 0xC8 },
        .expected_state = .{
            .registers = .{ .ax = 0x1000, .cs = 0x1000, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .memory = &.{0xAB},
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0xA0, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0x00AB, .ip = 0x0103 },
            .memory = &.{0xAB},
            .memory_offset = 0x2000,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ax = 0x0012, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xA2, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0x0012, .ip = 0x0103 },
            .memory = &.{0x12},
            .memory_offset = 0x2000,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .memory = &.{ 0xEF, 0xBE },
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0xA1, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0xBEEF, .ip = 0x0103 },
            .memory = &.{ 0xEF, 0xBE },
            .memory_offset = 0x2000,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xA3, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0103 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x2000,
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x0011, .bx = 0x0022, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x86, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x0022, .bx = 0x0011, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x1111, .bx = 0x2222, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x87, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x2222, .bx = 0x1111, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x1234, .sp = 0x1000, .ip = 0x0100 } },
        .opcode_bytes = &.{0x50},
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .sp = 0x0FFE, .ip = 0x0101 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .sp = 0x0FFE, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
        .opcode_bytes = &.{0x5B},
        .expected_state = .{
            .registers = .{ .bx = 0x1234, .sp = 0x1000, .ip = 0x0101 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
    },
    .{
        .initial_state = .{ .registers = .{ .sp = 0x1000, .ip = 0x0100 } },
        .opcode_bytes = &.{0x54},
        .expected_state = .{
            .registers = .{ .sp = 0x0FFE, .ip = 0x0101 },
            .memory = &.{ 0xFE, 0x0F },
            .memory_offset = 0x0FFE,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x0100 },
            .memory = &.{ 0x00, 0x20 },
            .memory_offset = 0x1000,
        },
        .opcode_bytes = &.{0x5C},
        .expected_state = .{
            .registers = .{ .sp = 0x2000, .ip = 0x0101 },
            .memory = &.{ 0x00, 0x20 },
            .memory_offset = 0x1000,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .es = 0x4000, .sp = 0x1000, .ip = 0x0100 },
        },
        .opcode_bytes = &.{0x06},
        .expected_state = .{
            .registers = .{ .es = 0x4000, .sp = 0x0FFE, .ip = 0x0101 },
            .memory = &.{ 0x00, 0x40 },
            .memory_offset = 0x0FFE,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x0100 },
            .memory = &.{ 0x00, 0x40 },
            .memory_offset = 0x1000,
        },
        .opcode_bytes = &.{0x07},
        .expected_state = .{
            .registers = .{ .es = 0x4000, .sp = 0x1002, .ip = 0x0101 },
            .memory = &.{ 0x00, 0x40 },
            .memory_offset = 0x1000,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x1000,
        },
        .opcode_bytes = &.{0x0F},
        .expected_state = .{
            .registers = .{ .cs = 0x1234, .sp = 0x1002, .ip = 0x0101 },
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ax = 0x1000, .bp = 0x2000, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x8D, 0x46, 0x04 },
        .expected_state = .{
            .registers = .{ .ax = 0x2004, .bp = 0x2000, .ip = 0x0103 },
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12, 0x78, 0x56 },
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0xC5, 0x06, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .ds = 0x5678, .ip = 0x0104 },
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12, 0x78, 0x56 },
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0xC4, 0x06, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .es = 0x5678, .ip = 0x0104 },
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .bx = 0x3000, .ax = 0x0002, .ip = 0x0100 },
            .memory = &.{0xAB},
            .memory_offset = 0x3002,
        },
        .opcode_bytes = &.{0xD7},
        .expected_state = .{
            .registers = .{ .bx = 0x3000, .ax = 0x00AB, .ip = 0x0101 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x00FF, .ip = 0x0100 } },
        .opcode_bytes = &.{0x98},
        .expected_state = .{
            .registers = .{ .ax = 0xFFFF, .ip = 0x0101 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x8000, .ip = 0x0100 } },
        .opcode_bytes = &.{0x99},
        .expected_state = .{
            .registers = .{ .ax = 0x8000, .dx = 0xFFFF, .ip = 0x0101 },
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset |
                cpu.flag_carry |
                cpu.flag_parity |
                cpu.flag_auxiliary |
                cpu.flag_zero |
                cpu.flag_sign,
        },
        .opcode_bytes = &.{0x9F},
        .expected_state = .{
            .registers = .{ .ax = 0xD700, .ip = 0x0101 },
            .flags = cpu.flags_reset |
                cpu.flag_carry |
                cpu.flag_parity |
                cpu.flag_auxiliary |
                cpu.flag_zero |
                cpu.flag_sign,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ax = 0xD500, .ip = 0x0100 },
        },
        .opcode_bytes = &.{0x9E},
        .expected_state = .{
            .registers = .{ .ax = 0xD500, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_parity |
                cpu.flag_auxiliary | cpu.flag_zero | cpu.flag_sign,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_zero,
        },
        .opcode_bytes = &.{0x9C},
        .expected_state = .{
            .registers = .{ .sp = 0x0FFE, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_zero,
            .memory = &.{ 0x43, 0xF0 },
            .memory_offset = 0x0FFE,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x0100 },
            .memory = &.{ 0xFF, 0xFF },
            .memory_offset = 0x1000,
        },
        .opcode_bytes = &.{0x9D},
        .expected_state = .{
            .registers = .{ .sp = 0x1002, .ip = 0x0101 },
            .flags = 0xFFD7,
        },
    },
};

test "data movement vectors" {
    for (&data_vectors) |*vector| {
        try run_vector(vector.*);
    }
}

test "MOV memory and accumulator variants" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .memory = &.{ 0xEF, 0xBE },
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0xA1, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0xBEEF, .ip = 0x0103 },
            .memory = &.{ 0xEF, 0xBE },
            .memory_offset = 0x2000,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0xBEEF, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xA3, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0xBEEF, .ip = 0x0103 },
            .memory = &.{ 0xEF, 0xBE },
            .memory_offset = 0x2000,
        },
    });
}
