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

pub const ShiftOperation = enum {
    rotate_left,
    rotate_right,
    rotate_left_through_carry,
    rotate_right_through_carry,
    shift_left,
    shift_right,
    shift_arithmetic_right,
};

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

// Ref: Intel 8086 Family User's Manual (1979), Table 2-21, p. 2-54.
pub fn daa(cpu_state: *Cpu) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    // 8086: DAA adjusts AL after an unpacked BCD addition. OF is undefined
    // on the 8086, so it is deliberately preserved here.
    const old_al = cpu_state.get_register8(0);
    const old_carry = cpu_state.flag_get(flag_carry);
    const old_auxiliary = cpu_state.flag_get(flag_auxiliary);
    var al = old_al;
    var carry = old_carry;
    var auxiliary = false;

    if ((al & 0x0F) > 9 or old_auxiliary) {
        al +%= 6;
        auxiliary = true;
    }
    if (old_al > 0x99 or old_carry) {
        al +%= 0x60;
        carry = true;
    }
    cpu_state.set_register8(0, al);
    cpu_state.flag_set(flag_carry, carry);
    cpu_state.flag_set(flag_auxiliary, auxiliary);
    set_data_flags(cpu_state, al, bit_width_8);
}

// Ref: Intel 8086 Family User's Manual (1979), Table 2-21, p. 2-54.
pub fn das(cpu_state: *Cpu) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    // 8086: DAS is the subtraction counterpart of DAA; OF is undefined.
    const old_al = cpu_state.get_register8(0);
    const old_carry = cpu_state.flag_get(flag_carry);
    const old_auxiliary = cpu_state.flag_get(flag_auxiliary);
    var al = old_al;
    var carry = old_carry;
    var auxiliary = false;

    if ((al & 0x0F) > 9 or old_auxiliary) {
        // 8086: the low-nibble subtraction can borrow independently of the
        // high-nibble adjustment, and that borrow sets CF.
        if (al < 6) {
            carry = true;
        }
        al -%= 6;
        auxiliary = true;
    }
    if (old_al > 0x99 or old_carry) {
        al -%= 0x60;
        carry = true;
    }
    cpu_state.set_register8(0, al);
    cpu_state.flag_set(flag_carry, carry);
    cpu_state.flag_set(flag_auxiliary, auxiliary);
    set_data_flags(cpu_state, al, bit_width_8);
}

// Ref: Intel 8086 Family User's Manual (1979), Table 2-21, pp. 2-65-2-66;
// the /6 group-2 encoding is undocumented on the original 8086.
// 8086: SETMO and SETMOC write all ones; SETMOC leaves the operand and flags
// unchanged when CL is zero. CF, OF, and AF are cleared.
pub fn setmo(cpu_state: *Cpu, bit_width: u8) u16 {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    const result = mask_for_width(bit_width);
    cpu_state.flag_set(flag_carry, false);
    cpu_state.flag_set(flag_overflow, false);
    cpu_state.flag_set(flag_auxiliary, false);
    set_data_flags(cpu_state, result, bit_width);
    return result;
}

// Ref: Intel 8086 Family User's Manual (1979), Table 2-21, p. 2-51.
pub fn aaa(cpu_state: *Cpu) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    // 8086: AAA corrects unpacked BCD addition in AX.
    var al = cpu_state.get_register8(0);
    var ah = cpu_state.get_register8(4);
    const adjust = (al & 0x0F) > 9 or cpu_state.flag_get(flag_auxiliary);
    if (adjust) {
        al +%= 6;
        ah +%= 1;
    }
    al &= 0x0F;
    cpu_state.set_register8(0, al);
    cpu_state.set_register8(4, ah);
    cpu_state.flag_set(flag_auxiliary, adjust);
    cpu_state.flag_set(flag_carry, adjust);
}

// Ref: Intel 8086 Family User's Manual (1979), Table 2-21, p. 2-51.
pub fn aas(cpu_state: *Cpu) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    // 8086: AAS corrects unpacked BCD subtraction in AX.
    var al = cpu_state.get_register8(0);
    var ah = cpu_state.get_register8(4);
    const adjust = (al & 0x0F) > 9 or cpu_state.flag_get(flag_auxiliary);
    if (adjust) {
        al -%= 6;
        ah -%= 1;
    }
    al &= 0x0F;
    cpu_state.set_register8(0, al);
    cpu_state.set_register8(4, ah);
    cpu_state.flag_set(flag_auxiliary, adjust);
    cpu_state.flag_set(flag_carry, adjust);
}

// Ref: Intel 8086 Family User's Manual (1979), Table 2-21, p. 2-51.
pub fn aam(cpu_state: *Cpu, base: u8) bool {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    // 8086: AAM with base zero raises divide error 0.
    if (base == 0) {
        return false;
    }
    const al = cpu_state.get_register8(0);
    const quotient = al / base;
    const remainder = al % base;
    cpu_state.set_register8(4, quotient);
    cpu_state.set_register8(0, remainder);
    set_data_flags(cpu_state, remainder, bit_width_8);
    return true;
}

// Ref: Intel 8086 Family User's Manual (1979), Table 2-21, p. 2-51.
pub fn aad(cpu_state: *Cpu, base: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    // 8086: AAD computes AL = AH * base + AL entirely in 8-bit arithmetic.
    const al = cpu_state.get_register8(0);
    const ah = cpu_state.get_register8(4);
    const product = @as(u16, ah) * @as(u16, base) + @as(u16, al);
    const result: u8 = @truncate(product);
    cpu_state.set_register8(0, result);
    cpu_state.set_register8(4, 0);
    set_data_flags(cpu_state, result, bit_width_8);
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

const ShiftStep = struct {
    result: u16,
    carry: bool,
    overflow: bool,
};

// Ref: Intel 8086 Family User's Manual (1979), "Shifts", p. 2-39, and
// "Rotates", p. 2-39; Table 2-21, pp. 2-65-2-66.
pub fn shift_rotate(
    cpu_state: *Cpu,
    value: u16,
    bit_width: u8,
    operation: ShiftOperation,
    count: u8,
) u16 {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == bit_width_8 or bit_width == bit_width_16);
    if (count == 0) {
        return value & mask_for_width(bit_width);
    }

    var result = value & mask_for_width(bit_width);
    var carry = cpu_state.flag_get(flag_carry);
    var overflow = cpu_state.flag_get(flag_overflow);
    var iteration: u16 = 0;

    while (iteration < @as(u16, count)) : (iteration += 1) {
        const step = shift_step(
            result,
            bit_width,
            operation,
            carry,
            overflow,
        );
        result = step.result;
        carry = step.carry;
        overflow = step.overflow;
    }

    cpu_state.flag_set(flag_carry, carry);
    if (count == 1) {
        cpu_state.flag_set(flag_overflow, overflow);
    }
    switch (operation) {
        .rotate_left,
        .rotate_right,
        .rotate_left_through_carry,
        .rotate_right_through_carry,
        => {},
        .shift_left,
        .shift_right,
        .shift_arithmetic_right,
        => set_data_flags(cpu_state, result, bit_width),
    }
    return result;
}

fn shift_step(
    value: u16,
    bit_width: u8,
    operation: ShiftOperation,
    carry_in: bool,
    overflow_in: bool,
) ShiftStep {
    const mask = mask_for_width(bit_width);
    const sign_bit = sign_bit_for_width(bit_width);
    const next_sign_bit = sign_bit >> 1;
    const old_msb = (value & sign_bit) != 0;
    const old_lsb = (value & 1) != 0;
    var result = value;
    var carry = carry_in;
    var overflow = overflow_in;

    switch (operation) {
        .rotate_left => {
            carry = old_msb;
            result = ((result << 1) | @as(u16, @intFromBool(old_msb))) & mask;
            overflow = ((result & sign_bit) != 0) != carry;
        },
        .rotate_right => {
            carry = old_lsb;
            result = (result >> 1) | (if (old_lsb) sign_bit else 0);
            overflow = ((result & sign_bit) != 0) !=
                ((result & next_sign_bit) != 0);
        },
        .rotate_left_through_carry => {
            result = ((result << 1) | @as(u16, @intFromBool(carry_in))) & mask;
            carry = old_msb;
            overflow = ((result & sign_bit) != 0) != carry;
        },
        .rotate_right_through_carry => {
            result = (result >> 1) | (if (carry_in) sign_bit else 0);
            carry = old_lsb;
            overflow = ((result & sign_bit) != 0) !=
                ((result & next_sign_bit) != 0);
        },
        .shift_left => {
            carry = old_msb;
            result = (result << 1) & mask;
            overflow = ((result & sign_bit) != 0) != carry;
        },
        .shift_right => {
            carry = old_lsb;
            result = (result >> 1) & mask;
            overflow = old_msb;
        },
        .shift_arithmetic_right => {
            carry = old_lsb;
            result = (result >> 1) | (if (old_msb) sign_bit else 0);
            overflow = false;
        },
    }
    return .{
        .result = result,
        .carry = carry,
        .overflow = overflow,
    };
}
