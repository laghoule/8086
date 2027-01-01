//! Rotates, shifts, and the undocumented group-2 /6 SETMO/SETMOC forms.
//! CL is used as a full 8-bit count; flag behavior follows DECISIONS.md.

const std = @import("std");

const assert = std.debug.assert;
const cpu = @import("cpu.zig");
const arithmetic = @import("arithmetic.zig");
const Cpu = cpu.Cpu;
const flag_auxiliary = cpu.flag_auxiliary;
const flag_carry = cpu.flag_carry;
const flag_overflow = cpu.flag_overflow;
const bit_width_8 = arithmetic.bit_width_8;
const bit_width_16 = arithmetic.bit_width_16;
const mask_for_width = arithmetic.mask_for_width;
const set_data_flags = arithmetic.set_data_flags;
const sign_bit_for_width = arithmetic.sign_bit_for_width;

pub const ShiftOperation = enum {
    rotate_left,
    rotate_right,
    rotate_left_through_carry,
    rotate_right_through_carry,
    shift_left,
    shift_right,
    shift_arithmetic_right,
};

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

    // One iteration moves one bit through the operand:
    //
    //   ROL/RCL: old MSB/LSB and CF rotate into the opposite end
    //   ROR/RCR: the reverse rotation
    //   SHL:     MSB -> CF, 0 enters at the LSB
    //   SHR:     0 enters at the MSB, LSB -> CF
    //   SAR:     sign enters at the MSB, LSB -> CF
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

const harness = @import("test_harness.zig");
const run_vector = harness.run_vector;
const TestState = harness.TestState;
const TestVector = harness.TestVector;
const PortPatch = harness.PortPatch;

test "rotate and shift families (part 1)" {
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x0081, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD0, 0xC0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0003, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x0001, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD0, 0xC8 },
        .expected_state = .{
            .registers = .{ .ax = 0x0080, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0080, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{ 0xD0, 0xD0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0001, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0001, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{ 0xD0, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x0080, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0080, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_auxiliary,
        },
        .opcode_bytes = &.{ 0xD0, 0xE0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow |
                cpu.flag_zero | cpu.flag_parity | cpu.flag_auxiliary,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0081, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_auxiliary,
        },
        .opcode_bytes = &.{ 0xD0, 0xE8 },
        .expected_state = .{
            .registers = .{ .ax = 0x0040, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow |
                cpu.flag_auxiliary,
        },
    });
}

test "rotate and shift families (part 2)" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0081, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_auxiliary,
        },
        .opcode_bytes = &.{ 0xD0, 0xF8 },
        .expected_state = .{
            .registers = .{ .ax = 0x00C0, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_sign |
                cpu.flag_parity | cpu.flag_auxiliary,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x0001, .cx = 0x0021, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD2, 0xE0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .cx = 0x0021, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x0001, .cx = 0x0000, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD2, 0xE0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0001, .cx = 0x0000, .ip = 0x0102 },
            .flags = cpu.flags_reset,
        },
    });
}

test "sixteen-bit rotate and shift families (part 1)" {
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x8001, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD1, 0xC0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0003, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x0001, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD1, 0xC8 },
        .expected_state = .{
            .registers = .{ .ax = 0x8000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x8000, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{ 0xD1, 0xD0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0001, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0001, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{ 0xD1, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x8000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x8000, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD1, 0xE0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow |
                cpu.flag_zero | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x8001, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD1, 0xE8 },
        .expected_state = .{
            .registers = .{ .ax = 0x4000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow |
                cpu.flag_parity,
        },
    });
}

test "sixteen-bit rotate and shift families (part 2)" {
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x8001, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD1, 0xF8 },
        .expected_state = .{
            .registers = .{ .ax = 0xC000, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_sign |
                cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0001, .cx = 0x0021, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xD3, 0xE0 },
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .cx = 0x0021, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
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
