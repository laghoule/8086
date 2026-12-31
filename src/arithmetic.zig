//! ALU primitives, arithmetic flags, and multiply/divide helpers.
//! Operand widths are explicit; BCD and shift/rotate semantics live in their
//! own modules.

const std = @import("std");

const assert = std.debug.assert;
const cpu = @import("cpu.zig");
const Cpu = cpu.Cpu;
const flag_auxiliary = cpu.flag_auxiliary;
const flag_carry = cpu.flag_carry;
const flag_overflow = cpu.flag_overflow;
const flag_parity = cpu.flag_parity;
const flag_sign = cpu.flag_sign;
const flag_zero = cpu.flag_zero;

pub const bit_width_8: u8 = 8;
pub const bit_width_16: u8 = 16;

pub fn mask_for_width(bit_width: u8) u16 {
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    return if (bit_width == bit_width_8) 0x00FF else 0xFFFF;
}

pub fn sign_bit_for_width(bit_width: u8) u16 {
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    return if (bit_width == bit_width_8) 0x0080 else 0x8000;
}

pub fn sign_extend_8(value: u8) u16 {
    const signed_value: i8 = @bitCast(value);
    const wide_value: i16 = @as(i16, signed_value);
    return @bitCast(wide_value);
}

pub fn parity_even(value: u8) bool {
    // 8086: PF describes the parity of the low byte, even for word results.
    return (@popCount(value) & 1) == 0;
}

pub fn set_data_flags(cpu_state: *Cpu, result: u16, bit_width: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    const mask = mask_for_width(bit_width);
    const masked_result = result & mask;
    const sign_bit = sign_bit_for_width(bit_width);
    cpu_state.flag_set(flag_parity, parity_even(@truncate(masked_result)));
    cpu_state.flag_set(flag_zero, masked_result == 0);
    cpu_state.flag_set(flag_sign, (masked_result & sign_bit) != 0);
}

pub fn set_logic_flags(cpu_state: *Cpu, result: u16, bit_width: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    cpu_state.flag_set(flag_carry, false);
    cpu_state.flag_set(flag_overflow, false);
    cpu_state.flag_set(flag_auxiliary, false);
    set_data_flags(cpu_state, result, bit_width);
}

// Ref: Intel 8086 Family User's Manual (1979), "Addition", p. 2-35, and
// "Arithmetic Instructions and Flags", p. 2-34.
pub fn add(
    cpu_state: *Cpu,
    left: u16,
    right: u16,
    carry_in: bool,
    bit_width: u8,
    update_carry: bool,
) u16 {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    const mask = mask_for_width(bit_width);
    const left_masked = left & mask;
    const right_masked = right & mask;
    const carry_value: u32 = @intFromBool(carry_in);
    const wide_result: u32 = @as(u32, left_masked) +
        @as(u32, right_masked) + carry_value;
    const result: u16 = @truncate(wide_result);
    const masked_result = result & mask;
    const carry = wide_result > @as(u32, mask);
    const auxiliary = ((left_masked & 0x000F) +
        (right_masked & 0x000F) + @as(u16, @intFromBool(carry_in))) > 0x000F;
    const sign_bit = sign_bit_for_width(bit_width);
    const overflow = (((left_masked ^ masked_result) &
        (right_masked ^ masked_result) & sign_bit) != 0);

    if (update_carry) {
        cpu_state.flag_set(flag_carry, carry);
    }
    cpu_state.flag_set(flag_overflow, overflow);
    cpu_state.flag_set(flag_auxiliary, auxiliary);
    set_data_flags(cpu_state, masked_result, bit_width);
    return masked_result;
}

// Ref: Intel 8086 Family User's Manual (1979), "Subtraction", p. 2-36.
pub fn subtract(
    cpu_state: *Cpu,
    left: u16,
    right: u16,
    borrow_in: bool,
    bit_width: u8,
    update_carry: bool,
) u16 {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    const mask = mask_for_width(bit_width);
    const left_masked = left & mask;
    const right_masked = right & mask;
    const borrow_value: u32 = @intFromBool(borrow_in);
    const subtrahend: u32 = @as(u32, right_masked) + borrow_value;
    const wide_result: u32 = @as(u32, left_masked) -% subtrahend;
    const result: u16 = @truncate(wide_result & @as(u32, mask));
    const carry = @as(u32, left_masked) < subtrahend;
    const auxiliary = (left_masked & 0x000F) <
        ((right_masked & 0x000F) + @as(u16, @intFromBool(borrow_in)));
    const sign_bit = sign_bit_for_width(bit_width);
    const overflow = (((left_masked ^ right_masked) &
        (left_masked ^ result) & sign_bit) != 0);

    if (update_carry) {
        cpu_state.flag_set(flag_carry, carry);
    }
    cpu_state.flag_set(flag_overflow, overflow);
    cpu_state.flag_set(flag_auxiliary, auxiliary);
    set_data_flags(cpu_state, result, bit_width);
    return result;
}

pub fn increment(cpu_state: *Cpu, value: u16, bit_width: u8) u16 {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    // 8086: INC deliberately preserves CF.
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    return add(cpu_state, value, 1, false, bit_width, false);
}

pub fn decrement(cpu_state: *Cpu, value: u16, bit_width: u8) u16 {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    // 8086: DEC deliberately preserves CF.
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    return subtract(cpu_state, value, 1, false, bit_width, false);
}

pub fn negate(cpu_state: *Cpu, value: u16, bit_width: u8) u16 {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    return subtract(cpu_state, 0, value, false, bit_width, true);
}

// Ref: Intel 8086 Family User's Manual (1979), "Multiplication", p. 2-36.
pub fn multiply(cpu_state: *Cpu, operand: u16, bit_width: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    if (bit_width == bit_width_8) {
        const al = cpu_state.get_register8(0);
        const product: u16 = @as(u16, al) * @as(u16, @truncate(operand));
        cpu_state.registers.ax = product;
        const overflow = (product >> 8) != 0;
        cpu_state.flag_set(flag_carry, overflow);
        cpu_state.flag_set(flag_overflow, overflow);
    } else {
        const product: u32 = @as(u32, cpu_state.registers.ax) *
            @as(u32, operand);
        cpu_state.registers.ax = @truncate(product);
        cpu_state.registers.dx = @truncate(product >> 16);
        const overflow = (product >> 16) != 0;
        cpu_state.flag_set(flag_carry, overflow);
        cpu_state.flag_set(flag_overflow, overflow);
    }
}

// Ref: Intel 8086 Family User's Manual (1979), "Multiplication", p. 2-36.
pub fn signed_multiply(cpu_state: *Cpu, operand: u16, bit_width: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    if (bit_width == bit_width_8) {
        const al: i8 = @bitCast(cpu_state.get_register8(0));
        const other: i8 = @bitCast(@as(u8, @truncate(operand)));
        const product: i16 = @as(i16, al) * @as(i16, other);
        cpu_state.registers.ax = @bitCast(product);
        const overflow = product < -128 or product > 127;
        cpu_state.flag_set(flag_carry, overflow);
        cpu_state.flag_set(flag_overflow, overflow);
    } else {
        const ax: i16 = @bitCast(cpu_state.registers.ax);
        const other: i16 = @bitCast(operand);
        const product: i32 = @as(i32, ax) * @as(i32, other);
        cpu_state.registers.ax = @truncate(@as(u32, @bitCast(product)));
        cpu_state.registers.dx = @truncate(@as(u32, @bitCast(product)) >> 16);
        const overflow = product < -32768 or product > 32767;
        cpu_state.flag_set(flag_carry, overflow);
        cpu_state.flag_set(flag_overflow, overflow);
    }
}

// Ref: Intel 8086 Family User's Manual (1979), "Division", p. 2-37, and
// Table 2-21, p. 2-55.
pub fn divide(cpu_state: *Cpu, operand: u16, bit_width: u8) bool {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    if (bit_width == bit_width_8) {
        const divisor: u16 = operand & 0x00FF;
        if (divisor == 0) {
            return false;
        }
        const dividend = cpu_state.registers.ax;
        const quotient = dividend / divisor;
        const remainder = dividend % divisor;
        if (quotient > 0x00FF) {
            return false;
        }
        cpu_state.set_register8(0, @truncate(quotient));
        cpu_state.set_register8(4, @truncate(remainder));
    } else {
        if (operand == 0) {
            return false;
        }
        const dividend: u32 = (@as(u32, cpu_state.registers.dx) << 16) |
            @as(u32, cpu_state.registers.ax);
        const quotient = dividend / @as(u32, operand);
        const remainder = dividend % @as(u32, operand);
        if (quotient > 0xFFFF) {
            return false;
        }
        cpu_state.registers.ax = @truncate(quotient);
        cpu_state.registers.dx = @truncate(remainder);
    }
    return true;
}

// Ref: Intel 8086 Family User's Manual (1979), "Division", p. 2-37, and
// Table 2-21, p. 2-55.
pub fn signed_divide(cpu_state: *Cpu, operand: u16, bit_width: u8) bool {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    if (bit_width == bit_width_8) {
        const divisor: i32 = @as(i8, @bitCast(@as(u8, @truncate(operand))));
        if (divisor == 0) {
            return false;
        }
        const dividend: i32 = @as(i16, @bitCast(cpu_state.registers.ax));
        const quotient = @divTrunc(dividend, divisor);
        const remainder = @rem(dividend, divisor);
        if (quotient < -128 or quotient > 127) {
            return false;
        }
        cpu_state.set_register8(0, @truncate(@as(u32, @bitCast(quotient))));
        cpu_state.set_register8(4, @truncate(@as(u32, @bitCast(remainder))));
    } else {
        const divisor_i16: i16 = @bitCast(operand);
        if (divisor_i16 == 0) {
            return false;
        }
        const dividend_u32: u32 = (@as(u32, cpu_state.registers.dx) << 16) |
            @as(u32, cpu_state.registers.ax);
        const dividend: i64 = @as(i32, @bitCast(dividend_u32));
        const divisor: i64 = @as(i64, divisor_i16);
        const quotient = @divTrunc(dividend, divisor);
        const remainder = @rem(dividend, divisor);
        if (quotient < -32768 or quotient > 32767) {
            return false;
        }
        const quotient_i16: i16 = @intCast(quotient);
        const remainder_i16: i16 = @intCast(remainder);
        cpu_state.registers.ax = @bitCast(quotient_i16);
        cpu_state.registers.dx = @bitCast(remainder_i16);
    }
    return true;
}

const harness = @import("test_harness.zig");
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
