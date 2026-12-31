//! Control-flow, loop, and flag instructions.
//! Relative transfers use signed 8-bit or unsigned 16-bit displacements with
//! 16-bit IP wrap-around.

const std = @import("std");

const assert = std.debug.assert;
const cpu = @import("cpu.zig");
const Cpu = cpu.Cpu;
const flag_carry = cpu.flag_carry;
const flag_direction = cpu.flag_direction;
const flag_interrupt = cpu.flag_interrupt;
const flag_overflow = cpu.flag_overflow;
const flag_parity = cpu.flag_parity;
const flag_sign = cpu.flag_sign;
const flag_zero = cpu.flag_zero;

pub fn add_relative8(cpu_state: *Cpu, displacement: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const signed_displacement: i8 = @bitCast(displacement);
    const extended: i16 = @as(i16, signed_displacement);
    const wide: u16 = @bitCast(extended);
    cpu_state.registers.ip +%= wide;
}

pub fn add_relative16(cpu_state: *Cpu, displacement: u16) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.registers.ip +%= displacement;
}

// Ref: Intel 8086 Family User's Manual (1979), "Conditional Transfers",
// p. 2-45.
pub fn branch_if(cpu_state: *const Cpu, condition_code: u4) bool {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const carry = cpu_state.flag_get(flag_carry);
    const zero = cpu_state.flag_get(flag_zero);
    const sign = cpu_state.flag_get(flag_sign);
    const overflow = cpu_state.flag_get(flag_overflow);
    const parity = cpu_state.flag_get(flag_parity);
    return switch (condition_code) {
        0x0 => overflow,
        0x1 => !overflow,
        0x2 => carry,
        0x3 => !carry,
        0x4 => zero,
        0x5 => !zero,
        0x6 => carry or zero,
        0x7 => !carry and !zero,
        0x8 => sign,
        0x9 => !sign,
        0xA => parity,
        0xB => !parity,
        0xC => sign != overflow,
        0xD => sign == overflow,
        0xE => zero or (sign != overflow),
        0xF => !zero and (sign == overflow),
    };
}

// Ref: Intel 8086 Family User's Manual (1979), "Unconditional Transfers",
// p. 2-43.
pub fn call_relative(cpu_state: *Cpu, displacement: u16) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.push16(cpu_state.registers.ip);
    cpu_state.registers.ip +%= displacement;
}

// Ref: Intel 8086 Family User's Manual (1979), "Unconditional Transfers",
// p. 2-43.
pub fn call_far(
    cpu_state: *Cpu,
    target_ip: u16,
    target_segment: u16,
) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    // 8086: the far call pushes CS before IP so RETF pops IP first.
    cpu_state.push16(cpu_state.registers.cs);
    cpu_state.push16(cpu_state.registers.ip);
    cpu_state.registers.cs = target_segment;
    cpu_state.registers.ip = target_ip;
}

// Ref: Intel 8086 Family User's Manual (1979), "Unconditional Transfers",
// p. 2-43.
pub fn return_near(cpu_state: *Cpu, immediate: u16) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.registers.ip = cpu_state.pop16();
    cpu_state.registers.sp +%= immediate;
}

// Ref: Intel 8086 Family User's Manual (1979), "Unconditional Transfers",
// p. 2-43.
pub fn return_far(cpu_state: *Cpu, immediate: u16) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.registers.ip = cpu_state.pop16();
    cpu_state.registers.cs = cpu_state.pop16();
    cpu_state.registers.sp +%= immediate;
}

// Ref: Intel 8086 Family User's Manual (1979), "Iteration Control", p. 2-45.
pub fn loop(cpu_state: *Cpu, displacement: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.registers.cx -%= 1;
    if (cpu_state.registers.cx != 0) {
        add_relative8(cpu_state, displacement);
    }
}

pub fn loop_condition(
    cpu_state: *Cpu,
    displacement: u8,
    expected_zero: bool,
) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.registers.cx -%= 1;
    const zero = cpu_state.flag_get(flag_zero);
    if (cpu_state.registers.cx != 0 and zero == expected_zero) {
        add_relative8(cpu_state, displacement);
    }
}

pub fn jcxz(cpu_state: *Cpu, displacement: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    if (cpu_state.registers.cx == 0) {
        add_relative8(cpu_state, displacement);
    }
}

// Ref: Intel 8086 Family User's Manual (1979), "Flag Operations", p. 2-47.
pub fn clear_flag(cpu_state: *Cpu, flag: u16) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(
        flag == flag_carry or
            flag == flag_direction or
            flag == flag_interrupt,
    );
    cpu_state.flag_set(flag, false);
}

// Ref: Intel 8086 Family User's Manual (1979), "Flag Operations", p. 2-47.
pub fn set_flag(cpu_state: *Cpu, flag: u16) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(
        flag == flag_carry or
            flag == flag_direction or
            flag == flag_interrupt,
    );
    cpu_state.flag_set(flag, true);
}

pub fn complement_carry(cpu_state: *Cpu) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.flag_set(
        flag_carry,
        !cpu_state.flag_get(flag_carry),
    );
}

// Ref: Intel 8086 Family User's Manual (1979), "Processor Halt", p. 2-29.
pub fn halt(cpu_state: *Cpu) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.halted = true;
}

// Ref: Intel 8086 Family User's Manual (1979), "WAIT and TEST", p. 2-18.
pub fn wait(_: *Cpu) void {
    // 8086: WAIT tests the TEST pin. Without an external coprocessor there
    // is no TEST pin to stall on, so the instruction is a no-op.
}

const harness = @import("test_harness.zig");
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

const cov = @import("test_coverage.zig");

const jcc_alias_coverage_vectors = [_]cov.Vector{
    cov.case_reset(&.{ 0x61, 0x05 }, cov.ip(0x100), cov.ip(0x107)),
    cov.case_conditional(&.{ 0x62, 0x05 }, flag_carry),
    cov.case_reset(&.{ 0x63, 0x05 }, cov.ip(0x100), cov.ip(0x107)),
    cov.case_conditional(&.{ 0x64, 0x05 }, flag_zero),
    cov.case_reset(&.{ 0x65, 0x05 }, cov.ip(0x100), cov.ip(0x107)),
    cov.case_conditional(&.{ 0x66, 0x05 }, flag_carry),
    cov.case_reset(&.{ 0x67, 0x05 }, cov.ip(0x100), cov.ip(0x107)),
    cov.case_conditional(&.{ 0x68, 0x05 }, flag_sign),
    cov.case_reset(&.{ 0x69, 0x05 }, cov.ip(0x100), cov.ip(0x107)),
    cov.case_conditional(&.{ 0x6A, 0x05 }, flag_parity),
    cov.case_reset(&.{ 0x6B, 0x05 }, cov.ip(0x100), cov.ip(0x107)),
    cov.case_conditional(&.{ 0x6C, 0x05 }, flag_sign),
    cov.case_reset(&.{ 0x6D, 0x05 }, cov.ip(0x100), cov.ip(0x107)),
    cov.case_conditional(&.{ 0x6E, 0x05 }, flag_zero),
    cov.case_reset(&.{ 0x6F, 0x05 }, cov.ip(0x100), cov.ip(0x107)),
    cov.case_reset(&.{ 0x71, 0x05 }, cov.ip(0x100), cov.ip(0x107)),
};

test "opcode coverage: undocumented and documented Jcc aliases" {
    try cov.run_vectors(&jcc_alias_coverage_vectors);
}
