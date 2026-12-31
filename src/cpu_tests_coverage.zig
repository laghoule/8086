const cpu = @import("cpu");
const coverage = @import("cpu_test_coverage.zig");
const Vector = coverage.Vector;
const run_vectors = coverage.run_vectors;

const alu_vectors = [_]Vector{
    .{
        .opcode = &.{ 0x00, 0xD8 },
        .initial_registers = .{ .ax = 0x0001, .bx = 0x0002, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0003, .bx = 0x0002, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x02, 0xD8 },
        .initial_registers = .{ .ax = 0x0001, .bx = 0x0002, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0001, .bx = 0x0003, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x03, 0xD8 },
        .initial_registers = .{ .ax = 0x0001, .bx = 0x0002, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0001, .bx = 0x0003, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x08, 0xD8 },
        .initial_registers = .{ .ax = 0x0001, .bx = 0x0002, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0003, .bx = 0x0002, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x0A, 0xD8 },
        .initial_registers = .{ .ax = 0x0001, .bx = 0x0002, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0001, .bx = 0x0003, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x0B, 0xD8 },
        .initial_registers = .{ .ax = 0x0001, .bx = 0x0002, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0001, .bx = 0x0003, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x0D, 0x02, 0x00 },
        .initial_registers = .{ .ax = 0x0001, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0003, .ip = 0x0103 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{0x0E},
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ss = 0x4000,
            .sp = 0x1000,
        },
        .expected_registers = .{
            .cs = 0x1000,
            .ip = 0x0101,
            .ss = 0x4000,
            .sp = 0x0FFE,
        },
        .expected_memory = &.{ 0x00, 0x10 },
        .expected_memory_offset = 0x40FFE,
    },
    .{
        .opcode = &.{ 0x12, 0xD8 },
        .initial_registers = .{ .ax = 0x0001, .bx = 0x0002, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .ax = 0x0001, .bx = 0x0004, .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0x13, 0xD8 },
        .initial_registers = .{ .ax = 0x0001, .bx = 0x0002, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .ax = 0x0001, .bx = 0x0004, .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0x14, 0x02 },
        .initial_registers = .{ .ax = 0x0001, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .ax = 0x0004, .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0x15, 0x02, 0x00 },
        .initial_registers = .{ .ax = 0x0001, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .ax = 0x0004, .ip = 0x0103 },
    },
    .{
        .opcode = &.{0x16},
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ss = 0x4000,
            .sp = 0x1000,
        },
        .expected_registers = .{
            .cs = 0x1000,
            .ip = 0x0101,
            .ss = 0x4000,
            .sp = 0x0FFE,
        },
        .expected_memory = &.{ 0x00, 0x40 },
        .expected_memory_offset = 0x40FFE,
    },
    .{
        .opcode = &.{0x17},
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ss = 0x4000,
            .sp = 0x0FFE,
        },
        .initial_memory = &.{ 0x00, 0x30 },
        .initial_memory_offset = 0x40FFE,
        .expected_registers = .{
            .cs = 0x1000,
            .ip = 0x0101,
            .ss = 0x3000,
            .sp = 0x1000,
        },
    },
    .{
        .opcode = &.{ 0x18, 0xD8 },
        .initial_registers = .{ .ax = 0x0005, .bx = 0x0002, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .ax = 0x0002, .bx = 0x0002, .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0x1A, 0xD8 },
        .initial_registers = .{ .ax = 0x0002, .bx = 0x0005, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .ax = 0x0002, .bx = 0x0002, .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0x1B, 0xD8 },
        .initial_registers = .{ .ax = 0x0002, .bx = 0x0005, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .ax = 0x0002, .bx = 0x0002, .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0x1D, 0x02, 0x00 },
        .initial_registers = .{ .ax = 0x0005, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .ax = 0x0002, .ip = 0x0103 },
    },
    .{
        .opcode = &.{0x1E},
        .initial_registers = .{
            .cs = 0x1000,
            .ds = 0x2000,
            .ip = 0x0100,
            .ss = 0x4000,
            .sp = 0x1000,
        },
        .expected_registers = .{
            .cs = 0x1000,
            .ds = 0x2000,
            .ip = 0x0101,
            .ss = 0x4000,
            .sp = 0x0FFE,
        },
        .expected_memory = &.{ 0x00, 0x20 },
        .expected_memory_offset = 0x40FFE,
    },
    .{
        .opcode = &.{0x1F},
        .initial_registers = .{
            .cs = 0x1000,
            .ds = 0x1234,
            .ip = 0x0100,
            .ss = 0x4000,
            .sp = 0x0FFE,
        },
        .initial_memory = &.{ 0x00, 0x20 },
        .initial_memory_offset = 0x40FFE,
        .expected_registers = .{
            .cs = 0x1000,
            .ds = 0x2000,
            .ip = 0x0101,
            .ss = 0x4000,
            .sp = 0x1000,
        },
    },
    .{
        .opcode = &.{ 0x20, 0xD8 },
        .initial_registers = .{ .ax = 0x000F, .bx = 0x0003, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0003, .bx = 0x0003, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x22, 0xD8 },
        .initial_registers = .{ .ax = 0x0003, .bx = 0x000F, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0003, .bx = 0x0003, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x23, 0xD8 },
        .initial_registers = .{ .ax = 0x0003, .bx = 0x000F, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0003, .bx = 0x0003, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x25, 0x03, 0x00 },
        .initial_registers = .{ .ax = 0x000F, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0003, .ip = 0x0103 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x28, 0xD8 },
        .initial_registers = .{ .ax = 0x0005, .bx = 0x0002, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0003, .bx = 0x0002, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x2A, 0xD8 },
        .initial_registers = .{ .ax = 0x0002, .bx = 0x0005, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0002, .bx = 0x0003, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x2B, 0xD8 },
        .initial_registers = .{ .ax = 0x0002, .bx = 0x0005, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0002, .bx = 0x0003, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x2D, 0x02, 0x00 },
        .initial_registers = .{ .ax = 0x0005, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0003, .ip = 0x0103 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x30, 0xD8 },
        .initial_registers = .{ .ax = 0x000F, .bx = 0x0003, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x000C, .bx = 0x0003, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x32, 0xD8 },
        .initial_registers = .{ .ax = 0x0003, .bx = 0x000F, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0003, .bx = 0x000C, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x33, 0xD8 },
        .initial_registers = .{ .ax = 0x0003, .bx = 0x000F, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0003, .bx = 0x000C, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x35, 0x03, 0x00 },
        .initial_registers = .{ .ax = 0x000F, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x000C, .ip = 0x0103 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x38, 0xD8 },
        .initial_registers = .{ .ax = 0x0005, .bx = 0x0002, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0005, .bx = 0x0002, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x3A, 0xD8 },
        .initial_registers = .{ .ax = 0x0002, .bx = 0x0005, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0002, .bx = 0x0005, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x3B, 0xD8 },
        .initial_registers = .{ .ax = 0x0002, .bx = 0x0005, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0002, .bx = 0x0005, .ip = 0x0102 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x3D, 0x02, 0x00 },
        .initial_registers = .{ .ax = 0x0005, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0005, .ip = 0x0103 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x80, 0xC0, 0x05 },
        .initial_registers = .{ .ax = 0x0001, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0006, .ip = 0x0103 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x81, 0xC0, 0x05, 0x00 },
        .initial_registers = .{ .ax = 0x0001, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0006, .ip = 0x0104 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x83, 0xC0, 0x05 },
        .initial_registers = .{ .ax = 0x0001, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x0006, .ip = 0x0103 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
};

test "opcode coverage: ALU and segment group" {
    try run_vectors(&alu_vectors);
}

const segment_override_vectors = [_]Vector{
    .{
        .opcode = &.{ 0x2E, 0x8A, 0x06, 0x10, 0x00 },
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ds = 0x2000,
            .es = 0x3000,
            .ss = 0x4000,
        },
        .initial_memory = &.{0xAA},
        .initial_memory_offset = 0x10010,
        .expected_registers = .{
            .ax = 0x00AA,
            .cs = 0x1000,
            .ip = 0x0105,
            .ds = 0x2000,
            .es = 0x3000,
            .ss = 0x4000,
        },
    },
    .{
        .opcode = &.{ 0x36, 0x8A, 0x06, 0x10, 0x00 },
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ds = 0x2000,
            .es = 0x3000,
            .ss = 0x4000,
        },
        .initial_memory = &.{0xBB},
        .initial_memory_offset = 0x40010,
        .expected_registers = .{
            .ax = 0x00BB,
            .cs = 0x1000,
            .ip = 0x0105,
            .ds = 0x2000,
            .es = 0x3000,
            .ss = 0x4000,
        },
    },
    .{
        .opcode = &.{ 0x3E, 0x8A, 0x06, 0x10, 0x00 },
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ds = 0x2000,
            .es = 0x3000,
            .ss = 0x4000,
        },
        .initial_memory = &.{0xCC},
        .initial_memory_offset = 0x20010,
        .expected_registers = .{
            .ax = 0x00CC,
            .cs = 0x1000,
            .ip = 0x0105,
            .ds = 0x2000,
            .es = 0x3000,
            .ss = 0x4000,
        },
    },
};

test "opcode coverage: segment override prefixes" {
    try run_vectors(&segment_override_vectors);
}
