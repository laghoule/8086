const std = @import("std");

const cpu = @import("cpu");
const harness = @import("cpu_test_harness.zig");
const run_vector = harness.run_vector;
const TestState = harness.TestState;
const TestVector = harness.TestVector;
const PortPatch = harness.PortPatch;

test "string operations byte and word (part 1)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x5A;
        initial_memory[0x10] = 0x11;
        var expected_memory: [32]u8 = @splat(0);
        expected_memory[0] = 0x5A;
        expected_memory[0x10] = 0x5A;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 0,
                    .di = 0,
                    .ip = 0x0100,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xA4},
            .expected_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 1,
                    .di = 1,
                    .ip = 0x0101,
                },
                .memory = expected_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "string operations byte and word (part 2)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x34;
        initial_memory[1] = 0x12;
        var expected_memory: [32]u8 = @splat(0);
        expected_memory[0] = 0x34;
        expected_memory[1] = 0x12;
        expected_memory[0x10] = 0x34;
        expected_memory[0x11] = 0x12;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 0,
                    .di = 0,
                    .ip = 0x0100,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xA5},
            .expected_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 2,
                    .di = 2,
                    .ip = 0x0101,
                },
                .memory = expected_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "string operations byte and word (part 3)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x10;
        initial_memory[0x10] = 0x20;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 0,
                    .di = 0,
                    .ip = 0x0100,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xA6},
            .expected_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 1,
                    .di = 1,
                    .ip = 0x0101,
                },
                .flags = cpu.flags_reset | cpu.flag_carry |
                    cpu.flag_sign | cpu.flag_parity,
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "string operations byte and word (part 4)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x34;
        initial_memory[1] = 0x12;
        initial_memory[0x10] = 0x34;
        initial_memory[0x11] = 0x12;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 0,
                    .di = 0,
                    .ip = 0x0100,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xA7},
            .expected_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 2,
                    .di = 2,
                    .ip = 0x0101,
                },
                .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
    {
        var initial_memory: [32]u8 = @splat(0);
        var expected_memory: [32]u8 = @splat(0);
        expected_memory[0x10] = 0xAB;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .es = 0x0002,
                    .di = 0,
                    .ax = 0x00AB,
                    .ip = 0x0100,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xAA},
            .expected_state = .{
                .registers = .{
                    .es = 0x0002,
                    .di = 1,
                    .ax = 0x00AB,
                    .ip = 0x0101,
                },
                .memory = expected_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "string operations byte and word (part 5)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        var expected_memory: [32]u8 = @splat(0);
        expected_memory[0x10] = 0x34;
        expected_memory[0x11] = 0x12;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .es = 0x0002,
                    .di = 0,
                    .ax = 0x1234,
                    .ip = 0x0100,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xAB},
            .expected_state = .{
                .registers = .{
                    .es = 0x0002,
                    .di = 2,
                    .ax = 0x1234,
                    .ip = 0x0101,
                },
                .memory = expected_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0xAB;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .si = 0,
                    .ip = 0x0100,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xAC},
            .expected_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .si = 1,
                    .ax = 0x00AB,
                    .ip = 0x0101,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "string operations byte and word (part 6)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x34;
        initial_memory[1] = 0x12;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .si = 0,
                    .ip = 0x0100,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xAD},
            .expected_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .si = 2,
                    .ax = 0x1234,
                    .ip = 0x0101,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0x10] = 0x20;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .es = 0x0002,
                    .di = 0,
                    .ax = 0x0010,
                    .ip = 0x0100,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xAE},
            .expected_state = .{
                .registers = .{
                    .es = 0x0002,
                    .di = 1,
                    .ax = 0x0010,
                    .ip = 0x0101,
                },
                .flags = cpu.flags_reset | cpu.flag_carry |
                    cpu.flag_sign | cpu.flag_parity,
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "string operations byte and word (part 7)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0x10] = 0x34;
        initial_memory[0x11] = 0x12;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .es = 0x0002,
                    .di = 0,
                    .ax = 0x1234,
                    .ip = 0x0100,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xAF},
            .expected_state = .{
                .registers = .{
                    .es = 0x0002,
                    .di = 2,
                    .ax = 0x1234,
                    .ip = 0x0101,
                },
                .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "REP and REPE/REPNE string operations (part 1)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x11;
        initial_memory[1] = 0x22;
        initial_memory[2] = 0x33;
        var expected_memory: [32]u8 = @splat(0);
        expected_memory[0] = 0x11;
        expected_memory[1] = 0x22;
        expected_memory[2] = 0x33;
        expected_memory[0x10] = 0x11;
        expected_memory[0x11] = 0x22;
        expected_memory[0x12] = 0x33;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 0,
                    .di = 0,
                    .cx = 3,
                    .ip = 0x0100,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{ 0xF3, 0xA4 },
            .expected_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 3,
                    .di = 3,
                    .cx = 0,
                    .ip = 0x0102,
                },
                .memory = expected_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "REP and REPE/REPNE string operations (part 2)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x11;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 0,
                    .di = 0,
                    .cx = 0,
                    .ip = 0x0100,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{ 0xF3, 0xA4 },
            .expected_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 0,
                    .di = 0,
                    .cx = 0,
                    .ip = 0x0102,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
    {
        var initial_memory: [32]u8 = @splat(0);
        var expected_memory: [32]u8 = @splat(0);
        expected_memory[0x10] = 0x34;
        expected_memory[0x11] = 0x12;
        expected_memory[0x12] = 0x34;
        expected_memory[0x13] = 0x12;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .es = 0x0002,
                    .di = 0,
                    .ax = 0x1234,
                    .cx = 2,
                    .ip = 0x0100,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{ 0xF3, 0xAB },
            .expected_state = .{
                .registers = .{
                    .es = 0x0002,
                    .di = 4,
                    .ax = 0x1234,
                    .cx = 0,
                    .ip = 0x0102,
                },
                .memory = expected_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "REP and REPE/REPNE string operations (part 3)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x10;
        initial_memory[1] = 0x20;
        initial_memory[2] = 0x30;
        initial_memory[0x10] = 0x10;
        initial_memory[0x11] = 0x21;
        initial_memory[0x12] = 0x30;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 0,
                    .di = 0,
                    .cx = 3,
                    .ip = 0x0100,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{ 0xF3, 0xA6 },
            .expected_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 2,
                    .di = 2,
                    .cx = 1,
                    .ip = 0x0102,
                },
                .flags = cpu.flags_reset | cpu.flag_carry |
                    cpu.flag_auxiliary | cpu.flag_sign | cpu.flag_parity,
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "REP and REPE/REPNE string operations (part 4)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x10;
        initial_memory[1] = 0x20;
        initial_memory[0x10] = 0x10;
        initial_memory[0x11] = 0x21;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 0,
                    .di = 0,
                    .cx = 2,
                    .ip = 0x0100,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{ 0xF2, 0xA6 },
            .expected_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 1,
                    .di = 1,
                    .cx = 1,
                    .ip = 0x0102,
                },
                .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "REP and REPE/REPNE string operations (part 5)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0x10] = 0x55;
        initial_memory[0x11] = 0x66;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .es = 0x0002,
                    .di = 0,
                    .ax = 0x0055,
                    .cx = 2,
                    .ip = 0x0100,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{ 0xF3, 0xAE },
            .expected_state = .{
                .registers = .{
                    .es = 0x0002,
                    .di = 2,
                    .ax = 0x0055,
                    .cx = 0,
                    .ip = 0x0102,
                },
                .flags = cpu.flags_reset | cpu.flag_carry |
                    cpu.flag_auxiliary | cpu.flag_sign,
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "string direction flag and segment override" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x11;
        initial_memory[2] = 0x22;
        var expected_memory: [32]u8 = @splat(0);
        expected_memory[0] = 0x11;
        expected_memory[2] = 0x22;
        expected_memory[0x14] = 0x22;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 2,
                    .di = 4,
                    .ip = 0x0100,
                },
                .flags = cpu.flags_reset | cpu.flag_direction,
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xA4},
            .expected_state = .{
                .registers = .{
                    .ds = 0x0001,
                    .es = 0x0002,
                    .si = 1,
                    .di = 3,
                    .ip = 0x0101,
                },
                .flags = cpu.flags_reset | cpu.flag_direction,
                .memory = expected_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x22;
        initial_memory[0x10] = 0x30;
        var expected_memory = initial_memory;
        expected_memory[0x10] = 0x22;
        try run_vector(.{
            .initial_state = .{
                .registers = .{
                    .ds = 0x0003,
                    .es = 0x0002,
                    .si = 0,
                    .di = 0x0010,
                    .ip = 0x0100,
                },
                .memory = initial_memory[0..],
                .memory_offset = 0x0020,
            },
            .opcode_bytes = &.{ 0x26, 0xA4 },
            .expected_state = .{
                .registers = .{
                    .ds = 0x0003,
                    .es = 0x0002,
                    .si = 1,
                    .di = 0x0011,
                    .ip = 0x0102,
                },
                .memory = expected_memory[0..],
                .memory_offset = 0x0020,
            },
        });
    }
}
