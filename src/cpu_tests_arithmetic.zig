const std = @import("std");

const cpu = @import("cpu");
const harness = @import("cpu_test_harness.zig");
const run_vector = harness.run_vector;
const TestState = harness.TestState;
const TestVector = harness.TestVector;
const PortPatch = harness.PortPatch;

const arithmetic_vectors = [_]TestVector{
    .{
        .initial_state = .{ .registers = .{ .ax = 0x7FFF, .bx = 0x0001, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x01, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x8000, .bx = 0x0001, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_overflow | cpu.flag_sign |
                cpu.flag_auxiliary | cpu.flag_parity,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ax = 0x007F, .bx = 0x0001, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{ 0x10, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x0081, .bx = 0x0001, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_overflow | cpu.flag_sign |
                cpu.flag_auxiliary | cpu.flag_parity,
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x00FF, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x04, 0x01 },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_auxiliary |
                cpu.flag_zero | cpu.flag_parity,
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x0010, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x2C, 0x01 },
        .expected_state = .{
            .registers = .{ .ax = 0x000F, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_auxiliary | cpu.flag_parity,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ax = 0x0010, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{ 0x1C, 0x01 },
        .expected_state = .{
            .registers = .{ .ax = 0x000E, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_auxiliary,
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x0005, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x3C, 0x05 },
        .expected_state = .{
            .registers = .{ .ax = 0x0005, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x000F, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x24, 0x10 },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x0080, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x0C, 0x01 },
        .expected_state = .{
            .registers = .{ .ax = 0x0081, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_sign | cpu.flag_parity,
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x00FF, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x34, 0xFF },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ax = 0x0000, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_parity |
                cpu.flag_auxiliary,
        },
        .opcode_bytes = &.{ 0xF6, 0xD0 },
        .expected_state = .{
            .registers = .{ .ax = 0x00FF, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_parity |
                cpu.flag_auxiliary,
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x0080, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xF6, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x0080, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow |
                cpu.flag_sign,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ax = 0x007F, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{ 0xFE, 0xC0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0080, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow |
                cpu.flag_auxiliary | cpu.flag_sign,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ax = 0x0080, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{ 0xFE, 0xC8 },
        .expected_state = .{
            .registers = .{ .ax = 0x007F, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow |
                cpu.flag_auxiliary,
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x0041, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x05, 0x80, 0x00 },
        .expected_state = .{
            .registers = .{ .ax = 0x00C1, .ip = 0x0103 },
            .flags = cpu.flags_reset,
        },
    },
};

test "arithmetic and logic vectors" {
    for (&arithmetic_vectors) |*vector| {
        try run_vector(vector.*);
    }
}

test "DAA and DAS adjust AL and CF AF ZF SF PF" {
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x009A, .ip = 0x0100 } },
        .opcode_bytes = &.{0x27},
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_auxiliary |
                cpu.flag_zero | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x000F, .ip = 0x0100 } },
        .opcode_bytes = &.{0x2F},
        .expected_state = .{
            .registers = .{ .ax = 0x0009, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_auxiliary | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x009A, .ip = 0x0100 } },
        .opcode_bytes = &.{0x2F},
        .expected_state = .{
            .registers = .{ .ax = 0x0034, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_auxiliary,
        },
    });
}

test "DAS low-nibble borrow sets CF" {
    const cases = [_]struct {
        al: u8,
        parity: bool,
    }{
        .{ .al = 0x00, .parity = true },
        .{ .al = 0x01, .parity = false },
        .{ .al = 0x02, .parity = true },
        .{ .al = 0x03, .parity = false },
        .{ .al = 0x04, .parity = false },
        .{ .al = 0x05, .parity = true },
    };
    for (cases) |case| {
        var expected_flags = cpu.flags_reset |
            cpu.flag_carry |
            cpu.flag_auxiliary |
            cpu.flag_sign;
        if (case.parity) {
            expected_flags |= cpu.flag_parity;
        }
        try run_vector(.{
            .initial_state = .{
                .registers = .{ .ax = case.al, .ip = 0x0100 },
                .flags = cpu.flags_reset | cpu.flag_auxiliary,
            },
            .opcode_bytes = &.{0x2F},
            .expected_state = .{
                .registers = .{
                    .ax = @as(u16, case.al -% 6),
                    .ip = 0x0101,
                },
                .flags = expected_flags,
            },
        });
    }
}

test "AAA and AAS adjust AX" {
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x000F, .ip = 0x0100 } },
        .opcode_bytes = &.{0x37},
        .expected_state = .{
            .registers = .{ .ax = 0x0105, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_auxiliary,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x000F, .ip = 0x0100 } },
        .opcode_bytes = &.{0x3F},
        .expected_state = .{
            .registers = .{ .ax = 0xFF09, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_auxiliary,
        },
    });
}

test "AAM and AAD" {
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x001A, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD4, 0x0A },
        .expected_state = .{
            .registers = .{ .ax = 0x0206, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x0206, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD5, 0x0A },
        .expected_state = .{
            .registers = .{ .ax = 0x001A, .ip = 0x0102 },
        },
    });
}

test "MUL and IMUL byte and word" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0020, .bx = 0x0003, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_parity,
        },
        .opcode_bytes = &.{ 0xF6, 0xE3 },
        .expected_state = .{
            .registers = .{ .ax = 0x0060, .bx = 0x0003, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x1000, .bx = 0x0010, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xF7, 0xE3 },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .bx = 0x0010, .dx = 0x0001, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x00FE, .bx = 0x0003, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_auxiliary,
        },
        .opcode_bytes = &.{ 0xF6, 0xEB },
        .expected_state = .{
            .registers = .{ .ax = 0xFFFA, .bx = 0x0003, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_auxiliary,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x8000, .bx = 0x0002, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xF7, 0xEB },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .bx = 0x0002, .dx = 0xFFFF, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
}

test "DIV and IDIV byte and word" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0064, .bx = 0x0007, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_sign,
        },
        .opcode_bytes = &.{ 0xF6, 0xF3 },
        .expected_state = .{
            .registers = .{ .ax = 0x020E, .bx = 0x0007, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_sign,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .dx = 0x0001, .ax = 0x0000, .bx = 0x0010, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xF7, 0xF3 },
        .expected_state = .{
            .registers = .{ .ax = 0x1000, .bx = 0x0010, .dx = 0x0000, .ip = 0x0102 },
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0xFFF9, .bx = 0x0002, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xF6, 0xFB },
        .expected_state = .{
            .registers = .{ .ax = 0xFFFD, .bx = 0x0002, .ip = 0x0102 },
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .dx = 0xFFFF, .ax = 0xFFF9, .bx = 0x0002, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xF7, 0xFB },
        .expected_state = .{
            .registers = .{ .ax = 0xFFFD, .bx = 0x0002, .dx = 0xFFFF, .ip = 0x0102 },
        },
    });
}

test "rotate and shift families (part 1)" {
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x0081, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD0, 0xC0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0003, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x0001, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD0, 0xC8 },
        .expected_state = .{
            .registers = .{ .ax = 0x0080, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0080, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{ 0xD0, 0xD0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0001, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0001, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{ 0xD0, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x0080, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0080, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_auxiliary,
        },
        .opcode_bytes = &.{ 0xD0, 0xE0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow |
                cpu.flag_zero | cpu.flag_parity | cpu.flag_auxiliary,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0081, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_auxiliary,
        },
        .opcode_bytes = &.{ 0xD0, 0xE8 },
        .expected_state = .{
            .registers = .{ .ax = 0x0040, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow |
                cpu.flag_auxiliary,
        },
    });
}

test "rotate and shift families (part 2)" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0081, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_auxiliary,
        },
        .opcode_bytes = &.{ 0xD0, 0xF8 },
        .expected_state = .{
            .registers = .{ .ax = 0x00C0, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_sign |
                cpu.flag_parity | cpu.flag_auxiliary,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x0001, .cx = 0x0021, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD2, 0xE0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .cx = 0x0021, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x0001, .cx = 0x0000, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD2, 0xE0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0001, .cx = 0x0000, .ip = 0x0102 },
            .flags = cpu.flags_reset,
        },
    });
}

test "sixteen-bit arithmetic and logic variants (part 1)" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0xFFFF, .bx = 0x0000, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{ 0x11, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .bx = 0x0000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_auxiliary |
                cpu.flag_zero | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0000, .bx = 0x0000, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{ 0x19, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0xFFFF, .bx = 0x0000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_auxiliary |
                cpu.flag_sign | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0000, .bx = 0x0001, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x29, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0xFFFF, .bx = 0x0001, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_auxiliary |
                cpu.flag_sign | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x8000, .bx = 0x0001, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x21, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .bx = 0x0001, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x8000, .bx = 0x0001, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x09, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x8001, .bx = 0x0001, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_sign,
        },
    });
}

test "sixteen-bit arithmetic and logic variants (part 2)" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0xFFFF, .bx = 0xFFFF, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x31, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .bx = 0xFFFF, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0001, .bx = 0x0001, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x39, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x0001, .bx = 0x0001, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x00FF, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_parity,
        },
        .opcode_bytes = &.{ 0xF7, 0xD0 },
        .expected_state = .{
            .registers = .{ .ax = 0xFF00, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x8000, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xF7, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x8000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow |
                cpu.flag_sign | cpu.flag_parity,
        },
    });
}

test "sixteen-bit rotate and shift families (part 1)" {
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x8001, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD1, 0xC0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0003, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x0001, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD1, 0xC8 },
        .expected_state = .{
            .registers = .{ .ax = 0x8000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x8000, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{ 0xD1, 0xD0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0001, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0001, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{ 0xD1, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x8000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x8000, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD1, 0xE0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow |
                cpu.flag_zero | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x8001, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD1, 0xE8 },
        .expected_state = .{
            .registers = .{ .ax = 0x4000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow |
                cpu.flag_parity,
        },
    });
}

test "sixteen-bit rotate and shift families (part 2)" {
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x8001, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD1, 0xF8 },
        .expected_state = .{
            .registers = .{ .ax = 0xC000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_sign |
                cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0001, .cx = 0x0021, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xD3, 0xE0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .cx = 0x0021, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
        },
    });
}
