const std = @import("std");

const cpu = @import("cpu");
const harness = @import("cpu_test_harness.zig");
const run_vector = harness.run_vector;
const TestState = harness.TestState;
const TestVector = harness.TestVector;
const PortPatch = harness.PortPatch;

test "TEST family sets logic flags without writing" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x000F, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xA8, 0x0F },
        .expected_state = .{
            .registers = .{ .ax = 0x000F, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0F0F, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xA9, 0xF0, 0x00 },
        .expected_state = .{
            .registers = .{ .ax = 0x0F0F, .ip = 0x0103 },
            .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x000F, .cx = 0x0001, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x84, 0xC8 },
        .expected_state = .{
            .registers = .{ .ax = 0x000F, .cx = 0x0001, .ip = 0x0102 },
            .flags = cpu.flags_reset,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x1000, .cx = 0x1000, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x85, 0xC8 },
        .expected_state = .{
            .registers = .{ .ax = 0x1000, .cx = 0x1000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0000, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xF6, 0xC0, 0x01 },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .ip = 0x0103 },
            .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0000, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xF7, 0xC0, 0x01, 0x00 },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .ip = 0x0104 },
            .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
        },
    });
}

test "undocumented 8086 aliases" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_overflow,
        },
        .opcode_bytes = &.{ 0x60, 0x05 },
        .expected_state = .{
            .registers = .{ .ip = 0x0107 },
            .flags = cpu.flags_reset | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .sp = 0x0FFE, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
        .opcode_bytes = &.{ 0xC0, 0x04, 0x00 },
        .expected_state = .{
            .registers = .{ .sp = 0x1004, .ip = 0x1234 },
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
        .opcode_bytes = &.{0xC1},
        .expected_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x1234 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .sp = 0x0FFA, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12, 0x78, 0x56 },
            .memory_offset = 0x0FFA,
        },
        .opcode_bytes = &.{ 0xC8, 0x04, 0x00 },
        .expected_state = .{
            .registers = .{ .sp = 0x1002, .cs = 0x5678, .ip = 0x1234 },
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
        .opcode_bytes = &.{0xC9},
        .expected_state = .{
            .registers = .{ .sp = 0x0FFE, .cs = 0x5678, .ip = 0x1234 },
            .memory = &.{ 0x34, 0x12, 0x78, 0x56 },
            .memory_offset = 0x0FFA,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xF1, 0x90 },
        .expected_state = .{ .registers = .{ .ip = 0x0102 } },
    });
}

test "SALC and 8086 group aliases" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{0xD6},
        .expected_state = .{
            .registers = .{ .ax = 0x12FF, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x12FF, .ip = 0x0100 },
        },
        .opcode_bytes = &.{0xD6},
        .expected_state = .{
            .registers = .{ .ax = 0x1200, .ip = 0x0101 },
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0001, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x82, 0xC0, 0x05 },
        .expected_state = .{
            .registers = .{ .ax = 0x0006, .ip = 0x0103 },
            .flags = cpu.flags_reset | cpu.flag_parity,
        },
    });
}

test "SETMO and SETMOC group 2 aliases" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0080, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xD0, 0xF0 },
        .expected_state = .{
            .registers = .{ .ax = 0x00FF, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_sign | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0080, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xD1, 0xF0 },
        .expected_state = .{
            .registers = .{ .ax = 0xFFFF, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_sign | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0080, .cx = 0x0001, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xD2, 0xF0 },
        .expected_state = .{
            .registers = .{ .ax = 0x00FF, .cx = 0x0001, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_sign | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0080, .cx = 0x0001, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xD3, 0xF0 },
        .expected_state = .{
            .registers = .{ .ax = 0xFFFF, .cx = 0x0001, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_sign | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0080, .cx = 0x0000, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xD2, 0xF0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0080, .cx = 0x0000, .ip = 0x0102 },
            .flags = cpu.flags_reset,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0080, .cx = 0x0000, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xD3, 0xF0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0080, .cx = 0x0000, .ip = 0x0102 },
            .flags = cpu.flags_reset,
        },
    });
}

test "PUSH and POP group encodings and word INC DEC" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x1000,
        },
        .opcode_bytes = &.{ 0x8F, 0x06, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .sp = 0x1002, .ip = 0x0104 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x2000,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0xFF, 0x36, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .sp = 0x0FFE, .ip = 0x0104 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
            .memory = &.{ 0xFF, 0xFF },
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0xFF, 0x06, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ip = 0x0104 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_auxiliary |
                cpu.flag_zero | cpu.flag_parity,
            .memory = &.{ 0x00, 0x00 },
            .memory_offset = 0x2000,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x7FFF, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{0x40},
        .expected_state = .{
            .registers = .{ .ax = 0x8000, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow |
                cpu.flag_auxiliary | cpu.flag_sign | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x8000, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{0x48},
        .expected_state = .{
            .registers = .{ .ax = 0x7FFF, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow |
                cpu.flag_auxiliary | cpu.flag_parity,
        },
    });
}

test "MOV immediate and POP ignore ModR/M reg bits on 8086" {
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xC6, 0xC8, 0x01 },
        .expected_state = .{
            .registers = .{ .ax = 0x0001, .ip = 0x0103 },
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xC7, 0xC8, 0x34, 0x12 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0104 },
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .sp = 0x0FFE, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
        .opcode_bytes = &.{ 0x8F, 0xC8 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .sp = 0x1000, .ip = 0x0102 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
    });
}

test "MOV CS exists on the original 8086" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x8E, 0xC8 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .cs = 0x1234, .ip = 0x0102 },
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .cs = 0xABCD, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x8C, 0xE8 },
        .expected_state = .{
            .registers = .{ .ax = 0xABCD, .cs = 0xABCD, .ip = 0x0102 },
        },
    });
}

test "illegal ModRM forms and prefix bound" {
    const cases = [_]struct {
        bytes: []const u8,
        expected: cpu.CpuError,
    }{
        .{ .bytes = &.{ 0x8D, 0xC0 }, .expected = error.IllegalModRm },
        .{ .bytes = &.{ 0xC4, 0xC0 }, .expected = error.IllegalModRm },
        .{ .bytes = &.{ 0xC5, 0xC0 }, .expected = error.IllegalModRm },
        .{ .bytes = &.{ 0xFF, 0xD8 }, .expected = error.IllegalModRm },
        .{ .bytes = &.{ 0xFF, 0xE8 }, .expected = error.IllegalModRm },
        .{ .bytes = &.{ 0xFE, 0xD0 }, .expected = error.IllegalModRm },
        .{ .bytes = &.{ 0xFF, 0xF8 }, .expected = error.IllegalModRm },
    };

    for (cases) |case| {
        @memset(harness.test_memory[0..], 0);
        @memcpy(
            harness.test_memory[0x0100..][0..case.bytes.len],
            case.bytes,
        );
        var state = cpu.Cpu.init(harness.test_memory[0..], &harness.test_ports);
        state.registers.ip = 0x0100;
        const result = state.step();
        try std.testing.expectError(case.expected, result);
        try std.testing.expectEqual(@as(u16, 0x0100), state.registers.ip);
    }

    @memset(harness.test_memory[0..], 0);
    for (0..16) |index| {
        harness.test_memory[index] = 0x26;
    }
    harness.test_memory[16] = 0x90;
    var state = cpu.Cpu.init(harness.test_memory[0..], &harness.test_ports);
    try std.testing.expectError(error.PrefixTooLong, state.step());
    try std.testing.expectEqual(@as(u16, 0), state.registers.ip);
}

test "NMI wakes HLT and HLT is idempotent" {
    @memset(harness.test_memory[0..], 0);
    harness.test_memory[0x0008] = 0x00;
    harness.test_memory[0x0009] = 0x20;
    harness.test_memory[0x000A] = 0x00;
    harness.test_memory[0x000B] = 0x30;
    harness.test_memory[0x0100] = 0xF4;

    var state = cpu.Cpu.init(harness.test_memory[0..], &harness.test_ports);
    state.registers.ip = 0x0100;
    state.registers.ss = 0x4000;
    state.registers.sp = 0x1000;

    const halt_step = try state.step();
    try std.testing.expectEqual(cpu.StepKind.halted, halt_step.kind);
    const halted_again = try state.step();
    try std.testing.expectEqual(cpu.StepKind.halted, halted_again.kind);

    state.request_nmi();
    const nmi_step = try state.step();
    try std.testing.expectEqual(cpu.StepKind.interrupt, nmi_step.kind);
    try std.testing.expectEqual(@as(u8, 2), nmi_step.vector);
    try std.testing.expect(!state.halted);
    try std.testing.expectEqual(@as(u16, 0x2000), state.registers.ip);
    try std.testing.expectEqual(@as(u16, 0x3000), state.registers.cs);
}
