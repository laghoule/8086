//! Table-driven CPU test harness.
//! Each vector resets and verifies the full 1 MiB memory and 64 KiB port bus.

const std = @import("std");

const cpu = @import("cpu.zig");

pub var test_memory: [cpu.memory_bytes]u8 = undefined;
var expected_memory: [cpu.memory_bytes]u8 = undefined;
pub var test_ports: cpu.PortBus = .{};
var expected_ports: cpu.PortBus = .{};

pub const PortPatch = struct {
    port: u16,
    value: u8,
};

pub const TestState = struct {
    registers: cpu.Registers = .{},
    flags: u16 = cpu.flags_reset,
    memory: []const u8 = &.{},
    memory_offset: u32 = 0,
    port_patches: []const PortPatch = &.{},
};

pub const TestVector = struct {
    initial_state: TestState,
    opcode_bytes: []const u8,
    expected_state: TestState,
    expected_step: cpu.Step = .{ .ok = .{} },
    request_nmi: bool = false,
};

pub fn run_vector(vector: TestVector) !void {
    @memset(test_memory[0..], 0);
    @memset(expected_memory[0..], 0);
    test_ports.clear();
    expected_ports.clear();
    try load_memory(test_memory[0..], vector.initial_state);
    try load_code(test_memory[0..], vector.initial_state, vector.opcode_bytes);
    try load_memory(expected_memory[0..], vector.initial_state);
    try load_code(expected_memory[0..], vector.initial_state, vector.opcode_bytes);

    var state = cpu.Cpu.init(test_memory[0..], &test_ports);
    state.registers = vector.initial_state.registers;
    state.flags_set(vector.initial_state.flags);
    for (vector.initial_state.port_patches) |patch| {
        state.ports.write8(patch.port, patch.value);
        expected_ports.write8(patch.port, patch.value);
    }
    if (vector.request_nmi) {
        state.request_nmi();
    }

    const step = try state.step();
    try expect_step_equal(vector.expected_step, step);
    try assert_registers(vector.expected_state.registers, state.registers);
    try std.testing.expectEqual(vector.expected_state.flags, state.flags);
    try apply_expected_memory(expected_memory[0..], vector.expected_state);
    try std.testing.expectEqualSlices(u8, expected_memory[0..], test_memory[0..]);
    for (vector.expected_state.port_patches) |patch| {
        expected_ports.write8(patch.port, patch.value);
    }
    try std.testing.expectEqualSlices(
        u8,
        expected_ports.bytes[0..],
        test_ports.bytes[0..],
    );
}

fn expect_step_equal(expected: cpu.Step, actual: cpu.Step) !void {
    try std.testing.expectEqual(
        std.meta.activeTag(expected),
        std.meta.activeTag(actual),
    );
    switch (expected) {
        .ok => {},
        .halted => {},
        .interrupt => |expected_interrupt| {
            const actual_interrupt = actual.interrupt;
            try std.testing.expectEqual(
                expected_interrupt.interrupt_vector,
                actual_interrupt.interrupt_vector,
            );
            try std.testing.expectEqual(
                expected_interrupt.fault,
                actual_interrupt.fault,
            );
        },
    }
}

fn load_memory(memory: []u8, initial_state: TestState) !void {
    if (initial_state.memory.len == 0) {
        return;
    }
    const offset: usize = @intCast(initial_state.memory_offset);
    try std.testing.expect(offset + initial_state.memory.len <= memory.len);
    @memcpy(memory[offset..][0..initial_state.memory.len], initial_state.memory);
}

fn load_code(memory: []u8, initial_state: TestState, opcode_bytes: []const u8) !void {
    const physical = cpu.Cpu.physical_address(
        initial_state.registers.cs,
        initial_state.registers.ip,
    );
    const offset: usize = @intCast(physical);
    try std.testing.expect(offset + opcode_bytes.len <= memory.len);
    @memcpy(memory[offset..][0..opcode_bytes.len], opcode_bytes);
}

fn apply_expected_memory(memory: []u8, expected_state: TestState) !void {
    if (expected_state.memory.len == 0) {
        return;
    }
    const offset: usize = @intCast(expected_state.memory_offset);
    try std.testing.expect(offset + expected_state.memory.len <= memory.len);
    @memcpy(memory[offset..][0..expected_state.memory.len], expected_state.memory);
}

fn assert_registers(expected: cpu.Registers, actual: cpu.Registers) !void {
    try std.testing.expectEqual(expected.ax, actual.ax);
    try std.testing.expectEqual(expected.bx, actual.bx);
    try std.testing.expectEqual(expected.cx, actual.cx);
    try std.testing.expectEqual(expected.dx, actual.dx);
    try std.testing.expectEqual(expected.si, actual.si);
    try std.testing.expectEqual(expected.di, actual.di);
    try std.testing.expectEqual(expected.bp, actual.bp);
    try std.testing.expectEqual(expected.sp, actual.sp);
    try std.testing.expectEqual(expected.ip, actual.ip);
    try std.testing.expectEqual(expected.cs, actual.cs);
    try std.testing.expectEqual(expected.ds, actual.ds);
    try std.testing.expectEqual(expected.es, actual.es);
    try std.testing.expectEqual(expected.ss, actual.ss);
}
