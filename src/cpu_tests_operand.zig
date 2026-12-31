const std = @import("std");

const cpu = @import("cpu");
const harness = @import("cpu_test_harness.zig");
const run_vector = harness.run_vector;
const TestState = harness.TestState;
const TestVector = harness.TestVector;
const PortPatch = harness.PortPatch;

const AddressCase = struct {
    initial: cpu.Registers,
    opcode_bytes: []const u8,
    memory_offset: u32,
    memory_value: u8,
    expected_al: u8,
};

test "ModRM addressing modes and segment defaults" {
    const cases = [_]AddressCase{
        .{
            .initial = .{ .ds = 0x0001, .bx = 2, .si = 3, .ip = 0x0100 },
            .opcode_bytes = &.{ 0x8A, 0x00 },
            .memory_offset = 0x0015,
            .memory_value = 0x11,
            .expected_al = 0x11,
        },
        .{
            .initial = .{ .ds = 0x0001, .bx = 4, .di = 5, .ip = 0x0100 },
            .opcode_bytes = &.{ 0x8A, 0x01 },
            .memory_offset = 0x0019,
            .memory_value = 0x12,
            .expected_al = 0x12,
        },
        .{
            .initial = .{ .ss = 0x0002, .bp = 4, .si = 3, .ip = 0x0100 },
            .opcode_bytes = &.{ 0x8A, 0x02 },
            .memory_offset = 0x0027,
            .memory_value = 0x13,
            .expected_al = 0x13,
        },
        .{
            .initial = .{ .ss = 0x0002, .bp = 6, .di = 7, .ip = 0x0100 },
            .opcode_bytes = &.{ 0x8A, 0x03 },
            .memory_offset = 0x002D,
            .memory_value = 0x14,
            .expected_al = 0x14,
        },
        .{
            .initial = .{ .ds = 0x0001, .si = 9, .ip = 0x0100 },
            .opcode_bytes = &.{ 0x8A, 0x04 },
            .memory_offset = 0x0019,
            .memory_value = 0x15,
            .expected_al = 0x15,
        },
        .{
            .initial = .{ .ds = 0x0001, .di = 0x000A, .ip = 0x0100 },
            .opcode_bytes = &.{ 0x8A, 0x05 },
            .memory_offset = 0x001A,
            .memory_value = 0x16,
            .expected_al = 0x16,
        },
        .{
            .initial = .{ .ds = 0x0001, .ip = 0x0100 },
            .opcode_bytes = &.{ 0x8A, 0x06, 0x34, 0x12 },
            .memory_offset = 0x1244,
            .memory_value = 0x17,
            .expected_al = 0x17,
        },
        .{
            .initial = .{ .ds = 0x0001, .bx = 0x000B, .ip = 0x0100 },
            .opcode_bytes = &.{ 0x8A, 0x07 },
            .memory_offset = 0x001B,
            .memory_value = 0x18,
            .expected_al = 0x18,
        },
        .{
            .initial = .{ .ds = 0x0001, .bx = 0x0010, .ip = 0x0100 },
            .opcode_bytes = &.{ 0x8A, 0x40, 0x05 },
            .memory_offset = 0x0025,
            .memory_value = 0x19,
            .expected_al = 0x19,
        },
        .{
            .initial = .{ .ds = 0x0001, .bx = 0x0010, .ip = 0x0100 },
            .opcode_bytes = &.{ 0x8A, 0x80, 0x10, 0x00 },
            .memory_offset = 0x0030,
            .memory_value = 0x1A,
            .expected_al = 0x1A,
        },
        .{
            .initial = .{ .ss = 0x0002, .bp = 0x0010, .ip = 0x0100 },
            .opcode_bytes = &.{ 0x8A, 0x46, 0x05 },
            .memory_offset = 0x0035,
            .memory_value = 0x1B,
            .expected_al = 0x1B,
        },
        .{
            .initial = .{ .ss = 0x0002, .bp = 0x0010, .ip = 0x0100 },
            .opcode_bytes = &.{ 0x8A, 0x86, 0x10, 0x00 },
            .memory_offset = 0x0040,
            .memory_value = 0x1C,
            .expected_al = 0x1C,
        },
        .{
            .initial = .{ .es = 0x0003, .bp = 0x0010, .ip = 0x0100 },
            .opcode_bytes = &.{ 0x26, 0x8A, 0x46, 0x05 },
            .memory_offset = 0x0045,
            .memory_value = 0x1D,
            .expected_al = 0x1D,
        },
        .{
            .initial = .{
                .ds = 0x0001,
                .bx = 0xFFFF,
                .si = 2,
                .ip = 0x0100,
            },
            .opcode_bytes = &.{ 0x8A, 0x00 },
            .memory_offset = 0x0011,
            .memory_value = 0x1E,
            .expected_al = 0x1E,
        },
        .{
            .initial = .{
                .ss = 0x0002,
                .bp = 0xFFFF,
                .si = 2,
                .ip = 0x0100,
            },
            .opcode_bytes = &.{ 0x8A, 0x02 },
            .memory_offset = 0x0021,
            .memory_value = 0x1F,
            .expected_al = 0x1F,
        },
        .{
            .initial = .{ .ds = 0xFFFF, .ip = 0x0100 },
            .opcode_bytes = &.{ 0x8A, 0x06, 0x10, 0x00 },
            .memory_offset = 0x0000,
            .memory_value = 0x20,
            .expected_al = 0x20,
        },
    };

    for (cases) |case| {
        const initial_memory = [_]u8{case.memory_value};
        var expected_registers = case.initial;
        expected_registers.ax = @as(u16, case.expected_al);
        expected_registers.ip = case.initial.ip +
            @as(u16, @intCast(case.opcode_bytes.len));
        try run_vector(.{
            .initial_state = .{
                .registers = case.initial,
                .memory = initial_memory[0..],
                .memory_offset = case.memory_offset,
            },
            .opcode_bytes = case.opcode_bytes,
            .expected_state = .{
                .registers = expected_registers,
                .memory = initial_memory[0..],
                .memory_offset = case.memory_offset,
            },
        });
    }
}

test "sixteen-bit word access wraps inside a segment" {
    @memset(harness.test_memory[0..], 0);
    harness.test_memory[0x1FFFF] = 0x34;
    harness.test_memory[0x10000] = 0x12;
    harness.test_memory[0x0100] = 0x8B;
    harness.test_memory[0x0101] = 0x06;
    harness.test_memory[0x0102] = 0xFF;
    harness.test_memory[0x0103] = 0xFF;

    var state = cpu.Cpu.init(harness.test_memory[0..], &harness.test_ports);
    state.registers.ds = 0x1000;
    state.registers.ip = 0x0100;
    const step = try state.step();
    try std.testing.expectEqual(cpu.StepKind.ok, step.kind);
    try std.testing.expectEqual(@as(u16, 0x1234), state.registers.ax);
    try std.testing.expectEqual(@as(u16, 0x0104), state.registers.ip);
}

test "IN and OUT use the stubbed port bus" {
    const initial_port = PortPatch{ .port = 0x0012, .value = 0xAB };
    const low_port = PortPatch{ .port = 0x0012, .value = 0x34 };
    const high_port = PortPatch{ .port = 0x0013, .value = 0x12 };
    const dx_low = PortPatch{ .port = 0x1234, .value = 0x55 };
    const dx_high = PortPatch{ .port = 0x1235, .value = 0x12 };

    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0100 },
            .port_patches = &.{initial_port},
        },
        .opcode_bytes = &.{ 0xE4, 0x12 },
        .expected_state = .{
            .registers = .{ .ax = 0x12AB, .ip = 0x0102 },
            .port_patches = &.{initial_port},
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0, .ip = 0x0100 },
            .port_patches = &.{ low_port, high_port },
        },
        .opcode_bytes = &.{ 0xE5, 0x12 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0102 },
            .port_patches = &.{ low_port, high_port },
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x00AB, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xE6, 0x12 },
        .expected_state = .{
            .registers = .{ .ax = 0x00AB, .ip = 0x0102 },
            .port_patches = &.{initial_port},
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xE7, 0x12 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0102 },
            .port_patches = &.{ low_port, high_port },
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .dx = 0x1234, .ip = 0x0100 },
            .port_patches = &.{dx_low},
        },
        .opcode_bytes = &.{0xEC},
        .expected_state = .{
            .registers = .{ .ax = 0x0055, .dx = 0x1234, .ip = 0x0101 },
            .port_patches = &.{dx_low},
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .dx = 0x1234, .ip = 0x0100 },
            .port_patches = &.{ dx_low, dx_high },
        },
        .opcode_bytes = &.{0xED},
        .expected_state = .{
            .registers = .{ .ax = 0x1255, .dx = 0x1234, .ip = 0x0101 },
            .port_patches = &.{ dx_low, dx_high },
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x00AB, .dx = 0x1234, .ip = 0x0100 },
        },
        .opcode_bytes = &.{0xEE},
        .expected_state = .{
            .registers = .{ .ax = 0x00AB, .dx = 0x1234, .ip = 0x0101 },
            .port_patches = &.{PortPatch{ .port = 0x1234, .value = 0xAB }},
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x1234, .dx = 0x1234, .ip = 0x0100 },
        },
        .opcode_bytes = &.{0xEF},
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .dx = 0x1234, .ip = 0x0101 },
            .port_patches = &.{
                PortPatch{ .port = 0x1234, .value = 0x34 },
                PortPatch{ .port = 0x1235, .value = 0x12 },
            },
        },
    });
}
