//! Interrupt entry and return, flag-transfer instructions, and divide-error
//! fault handling. Interrupts push FLAGS, CS, and IP and clear IF and TF.

const std = @import("std");

const assert = std.debug.assert;
const cpu = @import("cpu.zig");
const Cpu = cpu.Cpu;
const Step = cpu.Step;
const flag_direction = cpu.flag_direction;
const flag_interrupt = cpu.flag_interrupt;
const flag_overflow = cpu.flag_overflow;
const flag_parity = cpu.flag_parity;
const flag_sign = cpu.flag_sign;
const flag_zero = cpu.flag_zero;

pub fn divide_error(cpu_state: *Cpu, start_ip: u16) Step {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    // 8086: divide error pushes the address of the faulting instruction.
    cpu_state.registers.ip = start_ip;
    cpu_state.trigger_interrupt(cpu.interrupt_vector_divide_error);
    return .{ .interrupt = .{
        .interrupt_vector = cpu.interrupt_vector_divide_error,
        .fault = true,
    } };
}

// Ref: Intel 8086 Family User's Manual (1979), "Interrupt Instructions",
// p. 2-46.
pub fn interrupt(cpu_state: *Cpu, interrupt_vector: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.trigger_interrupt(interrupt_vector);
}

pub fn interrupt_if_overflow(cpu_state: *Cpu) bool {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    if (!cpu_state.flag_get(flag_overflow)) {
        return false;
    }
    cpu_state.trigger_interrupt(cpu.interrupt_vector_overflow);
    return true;
}

// Ref: Intel 8086 Family User's Manual (1979), "Interrupt Procedures",
// p. 2-26.
pub fn iret(cpu_state: *Cpu) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.registers.ip = cpu_state.pop16();
    cpu_state.registers.cs = cpu_state.pop16();
    cpu_state.flags_set(cpu_state.pop16());
}

// Ref: Intel 8086 Family User's Manual (1979), "Flag Transfers", p. 2-32;
// Table 2-21, p. 2-63.
pub fn pushf(cpu_state: *Cpu) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.push16(cpu_state.flags_get());
}

// Ref: Intel 8086 Family User's Manual (1979), "Flag Transfers", p. 2-32;
// Table 2-21, p. 2-63.
pub fn popf(cpu_state: *Cpu) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.flags_set(cpu_state.pop16());
}

// Ref: Intel 8086 Family User's Manual (1979), "Flag Transfers", p. 2-32.
pub fn lahf(cpu_state: *Cpu) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.set_register8(4, @truncate(cpu_state.flags_get()));
}

// Ref: Intel 8086 Family User's Manual (1979), "Flag Transfers", p. 2-32.
pub fn sahf(cpu_state: *Cpu) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const ah = cpu_state.get_register8(4);
    const high = cpu_state.flags_get() & 0xFF00;
    cpu_state.flags_set(high | @as(u16, ah));
}

const harness = @import("test_harness.zig");
const run_vector = harness.run_vector;
const TestState = harness.TestState;
const TestVector = harness.TestVector;
const PortPatch = harness.PortPatch;

test "INT, INT3, INTO and IRET (part 1)" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{
                .cs = 0x0000,
                .ip = 0x0100,
                .ss = 0x4000,
                .sp = 0x1000,
            },
            .flags = cpu.flags_reset |
                cpu.flag_carry |
                cpu.flag_interrupt |
                cpu.flag_trap,
            .memory = &.{ 0x00, 0x20, 0x00, 0x30 },
            .memory_offset = 0x0040,
        },
        .opcode_bytes = &.{ 0xCD, 0x10 },
        .expected_state = .{
            .registers = .{
                .cs = 0x3000,
                .ip = 0x2000,
                .ss = 0x4000,
                .sp = 0x0FFA,
            },
            .flags = cpu.flags_reset | cpu.flag_carry,
            .memory = &.{ 0x02, 0x01, 0x00, 0x00, 0x03, 0xF3 },
            .memory_offset = 0x40FFA,
        },
        .expected_step = .{ .interrupt = .{ .interrupt_vector = 0x10 } },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{
                .cs = 0x0000,
                .ip = 0x0100,
                .ss = 0x4000,
                .sp = 0x1000,
            },
            .flags = cpu.flags_reset | cpu.flag_carry,
            .memory = &.{ 0x22, 0x22, 0x33, 0x33 },
            .memory_offset = 0x000C,
        },
        .opcode_bytes = &.{0xCC},
        .expected_state = .{
            .registers = .{
                .cs = 0x3333,
                .ip = 0x2222,
                .ss = 0x4000,
                .sp = 0x0FFA,
            },
            .flags = cpu.flags_reset | cpu.flag_carry,
            .memory = &.{ 0x01, 0x01, 0x00, 0x00, 0x03, 0xF0 },
            .memory_offset = 0x40FFA,
        },
        .expected_step = .{ .interrupt = .{ .interrupt_vector = 3 } },
    });
}

test "INT, INT3, INTO and IRET (part 2)" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{
                .cs = 0x0000,
                .ip = 0x0100,
                .ss = 0x4000,
                .sp = 0x1000,
            },
            .flags = cpu.flags_reset | cpu.flag_overflow,
            .memory = &.{ 0x34, 0x12, 0x78, 0x56 },
            .memory_offset = 0x0010,
        },
        .opcode_bytes = &.{0xCE},
        .expected_state = .{
            .registers = .{
                .cs = 0x5678,
                .ip = 0x1234,
                .ss = 0x4000,
                .sp = 0x0FFA,
            },
            .flags = cpu.flags_reset | cpu.flag_overflow,
            .memory = &.{ 0x01, 0x01, 0x00, 0x00, 0x02, 0xF8 },
            .memory_offset = 0x40FFA,
        },
        .expected_step = .{ .interrupt = .{ .interrupt_vector = 4 } },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset,
        },
        .opcode_bytes = &.{0xCE},
        .expected_state = .{
            .registers = .{ .ip = 0x0101 },
            .flags = cpu.flags_reset,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{
                .cs = 0x0000,
                .ip = 0x0100,
                .ss = 0x4000,
                .sp = 0x1000,
            },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_interrupt,
            .memory = &.{ 0x34, 0x12, 0x78, 0x56, 0xFF, 0xFF },
            .memory_offset = 0x41000,
        },
        .opcode_bytes = &.{0xCF},
        .expected_state = .{
            .registers = .{
                .cs = 0x5678,
                .ip = 0x1234,
                .ss = 0x4000,
                .sp = 0x1006,
            },
            .flags = 0xFFD7,
            .memory = &.{ 0x34, 0x12, 0x78, 0x56, 0xFF, 0xFF },
            .memory_offset = 0x41000,
        },
    });
}

test "software INT 0 is not a divide-error fault" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{
                .cs = 0x0000,
                .ip = 0x0100,
                .ss = 0x4000,
                .sp = 0x1000,
            },
            .flags = cpu.flags_reset | cpu.flag_carry,
            .memory = &.{ 0x00, 0x20, 0x00, 0x30 },
            .memory_offset = 0x0000,
        },
        .opcode_bytes = &.{ 0xCD, 0x00 },
        .expected_state = .{
            .registers = .{
                .cs = 0x3000,
                .ip = 0x2000,
                .ss = 0x4000,
                .sp = 0x0FFA,
            },
            .flags = cpu.flags_reset | cpu.flag_carry,
            .memory = &.{ 0x02, 0x01, 0x00, 0x00, 0x03, 0xF0 },
            .memory_offset = 0x40FFA,
        },
        .expected_step = .{ .interrupt = .{ .interrupt_vector = 0, .fault = false } },
    });
}

test "single step trap and TF set by POPF" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{
                .cs = 0x0000,
                .ip = 0x0100,
                .ss = 0x4000,
                .sp = 0x1000,
            },
            .flags = cpu.flags_reset | cpu.flag_trap,
            .memory = &.{ 0x00, 0x20, 0x00, 0x30 },
            .memory_offset = 0x0004,
        },
        .opcode_bytes = &.{0x90},
        .expected_state = .{
            .registers = .{
                .cs = 0x3000,
                .ip = 0x2000,
                .ss = 0x4000,
                .sp = 0x0FFA,
            },
            .flags = cpu.flags_reset,
            .memory = &.{ 0x01, 0x01, 0x00, 0x00, 0x02, 0xF1 },
            .memory_offset = 0x40FFA,
        },
        .expected_step = .{ .interrupt = .{ .interrupt_vector = 1 } },
    });

    @memset(harness.test_memory[0..], 0);
    harness.test_memory[0x0004] = 0x00;
    harness.test_memory[0x0005] = 0x20;
    harness.test_memory[0x0006] = 0x00;
    harness.test_memory[0x0007] = 0x30;
    harness.test_memory[0x0100] = 0x9D; // POPF
    harness.test_memory[0x0101] = 0x90; // NOP
    harness.test_memory[0x1000] = 0x00;
    harness.test_memory[0x1001] = 0x01; // TF=1

    var state = cpu.Cpu.init(harness.test_memory[0..], &harness.test_ports);
    state.registers.cs = 0;
    state.registers.ip = 0x0100;
    state.registers.ss = 0x0000;
    state.registers.sp = 0x1000;

    const popf_step = try state.step();
    try std.testing.expectEqual(cpu.StepKind.ok, std.meta.activeTag(popf_step));
    try std.testing.expect(state.flag_get(cpu.flag_trap));
    try std.testing.expectEqual(@as(u16, 0x0101), state.registers.ip);

    const trap_step = try state.step();
    try std.testing.expectEqual(cpu.StepKind.interrupt, std.meta.activeTag(trap_step));
    try std.testing.expectEqual(
        cpu.interrupt_vector_single_step,
        trap_step.interrupt.interrupt_vector,
    );
    try std.testing.expectEqual(@as(u16, 0x2000), state.registers.ip);
    try std.testing.expectEqual(@as(u16, 0x3000), state.registers.cs);
    try std.testing.expect(!state.flag_get(cpu.flag_trap));
}

test "divide error, AAM zero and NMI (part 1)" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{
                .ax = 0x0100,
                .bx = 0x0000,
                .cs = 0x0000,
                .ip = 0x0100,
                .ss = 0x4000,
                .sp = 0x1000,
            },
            .flags = cpu.flags_reset | cpu.flag_carry,
            .memory = &.{ 0x00, 0x20, 0x00, 0x30 },
            .memory_offset = 0x0000,
        },
        .opcode_bytes = &.{ 0xF6, 0xF3 },
        .expected_state = .{
            .registers = .{
                .ax = 0x0100,
                .bx = 0x0000,
                .cs = 0x3000,
                .ip = 0x2000,
                .ss = 0x4000,
                .sp = 0x0FFA,
            },
            .flags = cpu.flags_reset | cpu.flag_carry,
            .memory = &.{ 0x00, 0x01, 0x00, 0x00, 0x03, 0xF0 },
            .memory_offset = 0x40FFA,
        },
        .expected_step = .{ .interrupt = .{ .interrupt_vector = 0, .fault = true } },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{
                .ax = 0xFFFF,
                .bx = 0x0001,
                .cs = 0x0000,
                .ip = 0x0100,
                .ss = 0x4000,
                .sp = 0x1000,
            },
            .memory = &.{ 0x00, 0x20, 0x00, 0x30 },
            .memory_offset = 0x0000,
        },
        .opcode_bytes = &.{ 0xF6, 0xF3 },
        .expected_state = .{
            .registers = .{
                .ax = 0xFFFF,
                .bx = 0x0001,
                .cs = 0x3000,
                .ip = 0x2000,
                .ss = 0x4000,
                .sp = 0x0FFA,
            },
            .memory = &.{ 0x00, 0x01, 0x00, 0x00, 0x02, 0xF0 },
            .memory_offset = 0x40FFA,
        },
        .expected_step = .{ .interrupt = .{ .interrupt_vector = 0, .fault = true } },
    });
}

test "divide error, AAM zero and NMI (part 2)" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{
                .ax = 0x1234,
                .cs = 0x0000,
                .ip = 0x0100,
                .ss = 0x4000,
                .sp = 0x1000,
            },
            .memory = &.{ 0x00, 0x20, 0x00, 0x30 },
            .memory_offset = 0x0000,
        },
        .opcode_bytes = &.{ 0xD4, 0x00 },
        .expected_state = .{
            .registers = .{
                .ax = 0x1234,
                .cs = 0x3000,
                .ip = 0x2000,
                .ss = 0x4000,
                .sp = 0x0FFA,
            },
            .memory = &.{ 0x00, 0x01, 0x00, 0x00, 0x02, 0xF0 },
            .memory_offset = 0x40FFA,
        },
        .expected_step = .{ .interrupt = .{ .interrupt_vector = 0, .fault = true } },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{
                .cs = 0x0000,
                .ip = 0x0100,
                .ss = 0x4000,
                .sp = 0x1000,
            },
            .flags = cpu.flags_reset |
                cpu.flag_interrupt |
                cpu.flag_trap,
            .memory = &.{ 0x00, 0x20, 0x00, 0x30 },
            .memory_offset = 0x0008,
        },
        .opcode_bytes = &.{0x90},
        .expected_state = .{
            .registers = .{
                .cs = 0x3000,
                .ip = 0x2000,
                .ss = 0x4000,
                .sp = 0x0FFA,
            },
            .flags = cpu.flags_reset,
            .memory = &.{ 0x00, 0x01, 0x00, 0x00, 0x02, 0xF3 },
            .memory_offset = 0x40FFA,
        },
        .expected_step = .{ .interrupt = .{ .interrupt_vector = 2 } },
        .request_nmi = true,
    });
}
