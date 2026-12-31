const std = @import("std");

const cpu = @import("cpu");

pub var test_memory: [cpu.memory_bytes]u8 = undefined;
pub var test_ports: cpu.PortBus = .{};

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
    expected_step: cpu.Step = .{},
    request_nmi: bool = false,
};

pub fn run_vector(vector: TestVector) !void {
    @memset(test_memory[0..], 0);
    try load_memory(vector.initial_state);
    try load_code(vector.initial_state, vector.opcode_bytes);

    var state = cpu.Cpu.init(test_memory[0..], &test_ports);
    state.registers = vector.initial_state.registers;
    state.flags_set(vector.initial_state.flags);
    for (vector.initial_state.port_patches) |patch| {
        state.ports.write8(patch.port, patch.value);
    }
    if (vector.request_nmi) {
        state.request_nmi();
    }

    const step = try state.step();
    try std.testing.expectEqual(vector.expected_step.kind, step.kind);
    try std.testing.expectEqual(vector.expected_step.vector, step.vector);
    try assert_registers(vector.expected_state.registers, state.registers);
    try std.testing.expectEqual(vector.expected_state.flags, state.flags);
    try check_memory(vector.expected_state);
    for (vector.expected_state.port_patches) |patch| {
        try std.testing.expectEqual(patch.value, state.ports.read8(patch.port));
    }
}

fn load_memory(initial_state: TestState) !void {
    if (initial_state.memory.len == 0) {
        return;
    }
    const offset: usize = @intCast(initial_state.memory_offset);
    try std.testing.expect(offset + initial_state.memory.len <= test_memory.len);
    @memcpy(test_memory[offset..][0..initial_state.memory.len], initial_state.memory);
}

fn load_code(initial_state: TestState, opcode_bytes: []const u8) !void {
    const physical = cpu.Cpu.physical_address(
        initial_state.registers.cs,
        initial_state.registers.ip,
    );
    const offset: usize = @intCast(physical);
    try std.testing.expect(offset + opcode_bytes.len <= test_memory.len);
    @memcpy(test_memory[offset..][0..opcode_bytes.len], opcode_bytes);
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

fn check_memory(expected_state: TestState) !void {
    if (expected_state.memory.len == 0) {
        return;
    }
    const offset: usize = @intCast(expected_state.memory_offset);
    try std.testing.expect(offset + expected_state.memory.len <= test_memory.len);
    try std.testing.expectEqualSlices(
        u8,
        expected_state.memory,
        test_memory[offset..][0..expected_state.memory.len],
    );
}
