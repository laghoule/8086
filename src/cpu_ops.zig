const std = @import("std");

const assert = std.debug.assert;
const cpu = @import("cpu.zig");
const operand = @import("cpu_operand.zig");
const arithmetic = @import("cpu_arithmetic.zig");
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
