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

// Ref: Intel 8086 Family User's Manual (1979), "Interrupt Instructions",
// p. 2-46.
pub fn interrupt(cpu_state: *Cpu, vector: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.trigger_interrupt(vector);
}

pub fn interrupt_if_overflow(cpu_state: *Cpu) bool {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    if (!cpu_state.flag_get(flag_overflow)) {
        return false;
    }
    cpu_state.trigger_interrupt(4);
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
