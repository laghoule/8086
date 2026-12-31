//! BCD adjustment instructions: DAA, DAS, AAA, AAS, AAM, and AAD.
//! Flag behavior follows DECISIONS.md, including the deliberate choices for
//! flags the original 8086 manual leaves undefined.

const std = @import("std");

const assert = std.debug.assert;
const cpu = @import("cpu.zig");
const arithmetic = @import("arithmetic.zig");
const Cpu = cpu.Cpu;
const flag_auxiliary = cpu.flag_auxiliary;
const flag_carry = cpu.flag_carry;
const bit_width_8 = arithmetic.bit_width_8;
const set_data_flags = arithmetic.set_data_flags;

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

const harness = @import("test_harness.zig");
const run_vector = harness.run_vector;
const TestState = harness.TestState;
const TestVector = harness.TestVector;
const PortPatch = harness.PortPatch;

test "DAA and DAS adjust AL and CF AF ZF SF PF" {
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x009A, .ip = 0x0100 } },
        .opcode_bytes = &.{0x27},
        .expected_state = .{
            .registers = .{ .ax = 0x0000, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_auxiliary |
                cpu.flag_zero | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x000F, .ip = 0x0100 } },
        .opcode_bytes = &.{0x2F},
        .expected_state = .{
            .registers = .{ .ax = 0x0009, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_auxiliary | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x009A, .ip = 0x0100 } },
        .opcode_bytes = &.{0x2F},
        .expected_state = .{
            .registers = .{ .ax = 0x0034, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_auxiliary,
        },
    });
}

test "DAS low-nibble borrow sets CF" {
    const cases = [_]struct {
        al: u8,
        parity: bool,
    }{
        .{ .al = 0x00, .parity = true },
        .{ .al = 0x01, .parity = false },
        .{ .al = 0x02, .parity = true },
        .{ .al = 0x03, .parity = false },
        .{ .al = 0x04, .parity = false },
        .{ .al = 0x05, .parity = true },
    };
    for (cases) |case| {
        var expected_flags = cpu.flags_reset |
            cpu.flag_carry |
            cpu.flag_auxiliary |
            cpu.flag_sign;
        if (case.parity) {
            expected_flags |= cpu.flag_parity;
        }
        try run_vector(.{
            .initial_state = .{
                .registers = .{ .ax = case.al, .ip = 0x0100 },
                .flags = cpu.flags_reset | cpu.flag_auxiliary,
            },
            .opcode_bytes = &.{0x2F},
            .expected_state = .{
                .registers = .{
                    .ax = @as(u16, case.al -% 6),
                    .ip = 0x0101,
                },
                .flags = expected_flags,
            },
        });
    }
}

test "AAA and AAS adjust AX" {
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x000F, .ip = 0x0100 } },
        .opcode_bytes = &.{0x37},
        .expected_state = .{
            .registers = .{ .ax = 0x0105, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_auxiliary,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x000F, .ip = 0x0100 } },
        .opcode_bytes = &.{0x3F},
        .expected_state = .{
            .registers = .{ .ax = 0xFF09, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_auxiliary,
        },
    });
}

test "AAM and AAD" {
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x001A, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD4, 0x0A },
        .expected_state = .{
            .registers = .{ .ax = 0x0206, .ip = 0x0102 },
            .flags = cpu.flags_reset | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ax = 0x0206, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xD5, 0x0A },
        .expected_state = .{
            .registers = .{ .ax = 0x001A, .ip = 0x0102 },
        },
    });
}
