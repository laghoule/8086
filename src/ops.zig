//! Application of arithmetic/logic operations to decoded ModR/M operands.
//! Flag calculation is delegated to arithmetic.zig.

const std = @import("std");

const assert = std.debug.assert;
const cpu = @import("cpu.zig");
const operand = @import("operand.zig");
const arithmetic = @import("arithmetic.zig");
const Cpu = cpu.Cpu;
const ModRM = operand.ModRM;
const bit_width_8 = arithmetic.bit_width_8;
const bit_width_16 = arithmetic.bit_width_16;

// Ref: Intel 8086 Family User's Manual (1979), "Arithmetic Instructions",
// pp. 2-33-2-38.
pub fn apply_arithmetic(
    cpu_state: *Cpu,
    operation: u3,
    left: u16,
    right: u16,
    bit_width: u8,
) u16 {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    return switch (operation) {
        0 => arithmetic.add(cpu_state, left, right, false, bit_width, true),
        1 => blk: {
            const result = (left | right) & arithmetic.mask_for_width(bit_width);
            arithmetic.set_logic_flags(cpu_state, result, bit_width);
            break :blk result;
        },
        2 => arithmetic.add(
            cpu_state,
            left,
            right,
            cpu_state.flag_get(cpu.flag_carry),
            bit_width,
            true,
        ),
        3 => arithmetic.subtract(
            cpu_state,
            left,
            right,
            cpu_state.flag_get(cpu.flag_carry),
            bit_width,
            true,
        ),
        4 => blk: {
            const result = (left & right) & arithmetic.mask_for_width(bit_width);
            arithmetic.set_logic_flags(cpu_state, result, bit_width);
            break :blk result;
        },
        5 => arithmetic.subtract(cpu_state, left, right, false, bit_width, true),
        6 => blk: {
            const result = (left ^ right) & arithmetic.mask_for_width(bit_width);
            arithmetic.set_logic_flags(cpu_state, result, bit_width);
            break :blk result;
        },
        7 => arithmetic.subtract(cpu_state, left, right, false, bit_width, true),
    };
}

pub fn rm_register(
    cpu_state: *Cpu,
    operation: u3,
    modrm: ModRM,
    bit_width: u8,
    target_is_register: bool,
) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    if (bit_width == bit_width_8) {
        if (target_is_register) {
            const left = operand.read_register8(cpu_state, modrm);
            const right = operand.read_operand8(cpu_state, modrm);
            const result = apply_arithmetic(cpu_state, operation, left, right, bit_width);
            if (operation != 7) {
                operand.write_register8(cpu_state, modrm, @truncate(result));
            }
            return;
        }
        const left = operand.read_operand8(cpu_state, modrm);
        const right = operand.read_register8(cpu_state, modrm);
        const result = apply_arithmetic(cpu_state, operation, left, right, bit_width);
        if (operation != 7) {
            operand.write_operand8(cpu_state, modrm, @truncate(result));
        }
        return;
    }

    if (target_is_register) {
        const left = operand.read_register16(cpu_state, modrm);
        const right = operand.read_operand16(cpu_state, modrm);
        const result = apply_arithmetic(cpu_state, operation, left, right, bit_width);
        if (operation != 7) {
            operand.write_register16(cpu_state, modrm, result);
        }
        return;
    }
    const left = operand.read_operand16(cpu_state, modrm);
    const right = operand.read_register16(cpu_state, modrm);
    const result = apply_arithmetic(cpu_state, operation, left, right, bit_width);
    if (operation != 7) {
        operand.write_operand16(cpu_state, modrm, result);
    }
}

pub fn rm_immediate(
    cpu_state: *Cpu,
    operation: u3,
    modrm: ModRM,
    bit_width: u8,
    immediate: u16,
) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    if (bit_width == bit_width_8) {
        const left = operand.read_operand8(cpu_state, modrm);
        const result = apply_arithmetic(
            cpu_state,
            operation,
            left,
            immediate & 0x00FF,
            bit_width,
        );
        if (operation != 7) {
            operand.write_operand8(cpu_state, modrm, @truncate(result));
        }
        return;
    }
    const left = operand.read_operand16(cpu_state, modrm);
    const result = apply_arithmetic(
        cpu_state,
        operation,
        left,
        immediate,
        bit_width,
    );
    if (operation != 7) {
        operand.write_operand16(cpu_state, modrm, result);
    }
}

pub fn accumulator_immediate(
    cpu_state: *Cpu,
    operation: u3,
    bit_width: u8,
    immediate: u16,
) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    if (bit_width == bit_width_8) {
        const left = cpu_state.get_register8(0);
        const result = apply_arithmetic(
            cpu_state,
            operation,
            left,
            immediate & 0x00FF,
            bit_width,
        );
        if (operation != 7) {
            cpu_state.set_register8(0, @truncate(result));
        }
        return;
    }
    const left = cpu_state.registers.ax;
    const result = apply_arithmetic(
        cpu_state,
        operation,
        left,
        immediate,
        bit_width,
    );
    if (operation != 7) {
        cpu_state.registers.ax = result;
    }
}

pub fn test_rm_register(
    cpu_state: *Cpu,
    modrm: ModRM,
    bit_width: u8,
) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    if (bit_width == bit_width_8) {
        const left = operand.read_operand8(cpu_state, modrm);
        const right = operand.read_register8(cpu_state, modrm);
        const result = @as(u16, left & right);
        arithmetic.set_logic_flags(cpu_state, result, bit_width);
        return;
    }
    const left = operand.read_operand16(cpu_state, modrm);
    const right = operand.read_register16(cpu_state, modrm);
    const result = left & right;
    arithmetic.set_logic_flags(cpu_state, result, bit_width);
}

pub fn test_rm_immediate(
    cpu_state: *Cpu,
    modrm: ModRM,
    bit_width: u8,
    immediate: u16,
) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    if (bit_width == bit_width_8) {
        const left = operand.read_operand8(cpu_state, modrm);
        arithmetic.set_logic_flags(
            cpu_state,
            @as(u16, left & @as(u8, @truncate(immediate))),
            bit_width,
        );
        return;
    }
    const left = operand.read_operand16(cpu_state, modrm);
    arithmetic.set_logic_flags(cpu_state, left & immediate, bit_width);
}

pub fn test_accumulator_immediate(
    cpu_state: *Cpu,
    bit_width: u8,
    immediate: u16,
) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    if (bit_width == bit_width_8) {
        const left = cpu_state.get_register8(0);
        arithmetic.set_logic_flags(
            cpu_state,
            @as(u16, left & @as(u8, @truncate(immediate))),
            bit_width,
        );
        return;
    }
    arithmetic.set_logic_flags(
        cpu_state,
        cpu_state.registers.ax & immediate,
        bit_width,
    );
}

// Ref: Intel 8086 Family User's Manual (1979), "Logical", p. 2-38.
pub fn not_rm(cpu_state: *Cpu, modrm: ModRM, bit_width: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    if (bit_width == bit_width_8) {
        const value = operand.read_operand8(cpu_state, modrm);
        operand.write_operand8(cpu_state, modrm, ~value);
        return;
    }
    const value = operand.read_operand16(cpu_state, modrm);
    operand.write_operand16(cpu_state, modrm, ~value);
}

pub fn neg_rm(cpu_state: *Cpu, modrm: ModRM, bit_width: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    if (bit_width == bit_width_8) {
        const value = operand.read_operand8(cpu_state, modrm);
        const result = arithmetic.negate(cpu_state, value, bit_width);
        operand.write_operand8(cpu_state, modrm, @truncate(result));
        return;
    }
    const value = operand.read_operand16(cpu_state, modrm);
    const result = arithmetic.negate(cpu_state, value, bit_width);
    operand.write_operand16(cpu_state, modrm, result);
}

pub fn inc_rm(cpu_state: *Cpu, modrm: ModRM, bit_width: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    if (bit_width == bit_width_8) {
        const value = operand.read_operand8(cpu_state, modrm);
        const result = arithmetic.increment(cpu_state, value, bit_width);
        operand.write_operand8(cpu_state, modrm, @truncate(result));
        return;
    }
    const value = operand.read_operand16(cpu_state, modrm);
    const result = arithmetic.increment(cpu_state, value, bit_width);
    operand.write_operand16(cpu_state, modrm, result);
}

pub fn dec_rm(cpu_state: *Cpu, modrm: ModRM, bit_width: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    if (bit_width == bit_width_8) {
        const value = operand.read_operand8(cpu_state, modrm);
        const result = arithmetic.decrement(cpu_state, value, bit_width);
        operand.write_operand8(cpu_state, modrm, @truncate(result));
        return;
    }
    const value = operand.read_operand16(cpu_state, modrm);
    const result = arithmetic.decrement(cpu_state, value, bit_width);
    operand.write_operand16(cpu_state, modrm, result);
}

// Ref: Intel 8086 Family User's Manual (1979), "Bit Manipulation
// Instructions", p. 2-38.
pub fn group3(
    cpu_state: *Cpu,
    operation: u3,
    modrm: ModRM,
    bit_width: u8,
) bool {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    switch (operation) {
        0, 1 => {
            const immediate = if (bit_width == bit_width_8)
                @as(u16, cpu_state.fetch8())
            else
                cpu_state.fetch16();
            test_rm_immediate(cpu_state, modrm, bit_width, immediate);
            return true;
        },
        2 => {
            not_rm(cpu_state, modrm, bit_width);
            return true;
        },
        3 => {
            neg_rm(cpu_state, modrm, bit_width);
            return true;
        },
        4 => {
            const value = if (bit_width == bit_width_8)
                @as(u16, operand.read_operand8(cpu_state, modrm))
            else
                operand.read_operand16(cpu_state, modrm);
            arithmetic.multiply(cpu_state, value, bit_width);
            return true;
        },
        5 => {
            const value = if (bit_width == bit_width_8)
                @as(u16, operand.read_operand8(cpu_state, modrm))
            else
                operand.read_operand16(cpu_state, modrm);
            arithmetic.signed_multiply(cpu_state, value, bit_width);
            return true;
        },
        6 => {
            const value = if (bit_width == bit_width_8)
                @as(u16, operand.read_operand8(cpu_state, modrm))
            else
                operand.read_operand16(cpu_state, modrm);
            return arithmetic.divide(cpu_state, value, bit_width);
        },
        7 => {
            const value = if (bit_width == bit_width_8)
                @as(u16, operand.read_operand8(cpu_state, modrm))
            else
                operand.read_operand16(cpu_state, modrm);
            return arithmetic.signed_divide(cpu_state, value, bit_width);
        },
    }
}

const harness = @import("test_harness.zig");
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

const cov = @import("test_coverage.zig");
const parity = cpu.flags_reset | cpu.flag_parity;
const carry = cpu.flags_reset | cpu.flag_carry;

const alu_coverage_vectors = [_]cov.Vector{
    cov.alu_case(&.{ 0x00, 0xD8 }, 1, 2, 3, 2),
    cov.alu_case(&.{ 0x02, 0xD8 }, 1, 2, 1, 3),
    cov.alu_case(&.{ 0x03, 0xD8 }, 1, 2, 1, 3),
    cov.alu_case(&.{ 0x08, 0xD8 }, 1, 2, 3, 2),
    cov.alu_case(&.{ 0x0A, 0xD8 }, 1, 2, 1, 3),
    cov.alu_case(&.{ 0x0B, 0xD8 }, 1, 2, 1, 3),
    cov.alu_ax_case(&.{ 0x0D, 2, 0 }, 1, 3, 0x103),
    cov.alu_carry_case(&.{ 0x12, 0xD8 }, 1, 2, 1, 4),
    cov.alu_carry_case(&.{ 0x13, 0xD8 }, 1, 2, 1, 4),
    cov.alu_carry_ax_case(&.{ 0x14, 2 }, 1, 4, 0x102),
    cov.alu_carry_ax_case(&.{ 0x15, 2, 0 }, 1, 4, 0x103),
    cov.alu_carry_case(&.{ 0x18, 0xD8 }, 5, 2, 2, 2),
    cov.alu_carry_case(&.{ 0x1A, 0xD8 }, 2, 5, 2, 2),
    cov.alu_carry_case(&.{ 0x1B, 0xD8 }, 2, 5, 2, 2),
    cov.alu_carry_ax_case(&.{ 0x1D, 2, 0 }, 5, 2, 0x103),
    cov.alu_case(&.{ 0x20, 0xD8 }, 0x0F, 3, 3, 3),
    cov.alu_case(&.{ 0x22, 0xD8 }, 3, 0x0F, 3, 3),
    cov.alu_case(&.{ 0x23, 0xD8 }, 3, 0x0F, 3, 3),
    cov.alu_ax_case(&.{ 0x25, 3, 0 }, 0x0F, 3, 0x103),
    cov.alu_case(&.{ 0x28, 0xD8 }, 5, 2, 3, 2),
    cov.alu_case(&.{ 0x2A, 0xD8 }, 2, 5, 2, 3),
    cov.alu_case(&.{ 0x2B, 0xD8 }, 2, 5, 2, 3),
    cov.alu_ax_case(&.{ 0x2D, 2, 0 }, 5, 3, 0x103),
    cov.alu_case(&.{ 0x30, 0xD8 }, 0x0F, 3, 0x0C, 3),
    cov.alu_case(&.{ 0x32, 0xD8 }, 3, 0x0F, 3, 0x0C),
    cov.alu_case(&.{ 0x33, 0xD8 }, 3, 0x0F, 3, 0x0C),
    cov.alu_ax_case(&.{ 0x35, 3, 0 }, 0x0F, 0x0C, 0x103),
    cov.alu_case(&.{ 0x38, 0xD8 }, 5, 2, 5, 2),
    cov.alu_case(&.{ 0x3A, 0xD8 }, 2, 5, 2, 5),
    cov.alu_case(&.{ 0x3B, 0xD8 }, 2, 5, 2, 5),
    cov.alu_ax_case(&.{ 0x3D, 2, 0 }, 5, 5, 0x103),
    cov.alu_ax_case(&.{ 0x80, 0xC0, 5 }, 1, 6, 0x103),
    cov.alu_ax_case(&.{ 0x81, 0xC0, 5, 0 }, 1, 6, 0x104),
    cov.alu_ax_case(&.{ 0x83, 0xC0, 5 }, 1, 6, 0x103),
    .{
        .opcode = &.{0x0E},
        .initial_registers = .{ .cs = 0x1000, .ip = 0x100, .ss = 0x4000, .sp = 0x1000 },
        .expected_registers = .{ .cs = 0x1000, .ip = 0x101, .ss = 0x4000, .sp = 0x0FFE },
        .expected_memory = &.{ 0x00, 0x10 },
        .expected_memory_offset = 0x40FFE,
    },
    .{
        .opcode = &.{0x16},
        .initial_registers = .{ .cs = 0x1000, .ip = 0x100, .ss = 0x4000, .sp = 0x1000 },
        .expected_registers = .{ .cs = 0x1000, .ip = 0x101, .ss = 0x4000, .sp = 0x0FFE },
        .expected_memory = &.{ 0x00, 0x40 },
        .expected_memory_offset = 0x40FFE,
    },
    .{
        .opcode = &.{0x17},
        .initial_registers = .{ .cs = 0x1000, .ip = 0x100, .ss = 0x4000, .sp = 0x0FFE },
        .initial_memory = &.{ 0x00, 0x30 },
        .initial_memory_offset = 0x40FFE,
        .expected_registers = .{ .cs = 0x1000, .ip = 0x101, .ss = 0x3000, .sp = 0x1000 },
    },
    .{
        .opcode = &.{0x1E},
        .initial_registers = .{
            .cs = 0x1000,
            .ds = 0x2000,
            .ip = 0x100,
            .ss = 0x4000,
            .sp = 0x1000,
        },
        .expected_registers = .{
            .cs = 0x1000,
            .ds = 0x2000,
            .ip = 0x101,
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
            .ip = 0x100,
            .ss = 0x4000,
            .sp = 0x0FFE,
        },
        .initial_memory = &.{ 0x00, 0x20 },
        .initial_memory_offset = 0x40FFE,
        .expected_registers = .{
            .cs = 0x1000,
            .ds = 0x2000,
            .ip = 0x101,
            .ss = 0x4000,
            .sp = 0x1000,
        },
    },
};

test "opcode coverage: ALU and segment group" {
    try cov.run_vectors(&alu_coverage_vectors);
}
