const std = @import("std");

const assert = std.debug.assert;
const cpu = @import("cpu.zig");
const arithmetic = @import("cpu_arithmetic.zig");
const operand = @import("cpu_operand.zig");
const Cpu = cpu.Cpu;
const Prefix = operand.Prefix;
const Repeat = operand.Repeat;

pub const StringOperation = enum {
    movs,
    cmps,
    stos,
    lods,
    scas,
};

// Ref: Intel 8086 Family User's Manual (1979), "String Instructions",
// pp. 2-40-2-42, "String Addressing", p. 2-72, and Table 2-21, p. 2-64.
pub fn execute(
    cpu_state: *Cpu,
    prefix: Prefix,
    bit_width: u8,
    operation: StringOperation,
) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == arithmetic.bit_width_8 or
        bit_width == arithmetic.bit_width_16);
    if (prefix.repeat == .none) {
        perform(cpu_state, prefix, bit_width, operation);
        return;
    }

    var iterations: u32 = 0;
    while (cpu_state.registers.cx != 0 and iterations < 0x10000) : (iterations += 1) {
        perform(cpu_state, prefix, bit_width, operation);
        cpu_state.registers.cx -%= 1;
        if (operation == .cmps or operation == .scas) {
            const zero = cpu_state.flag_get(cpu.flag_zero);
            if (prefix.repeat == .rep and !zero) {
                break;
            }
            if (prefix.repeat == .rep_ne and zero) {
                break;
            }
        }
    }
}

fn perform(
    cpu_state: *Cpu,
    prefix: Prefix,
    bit_width: u8,
    operation: StringOperation,
) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const source_segment = prefix.segment_override orelse cpu_state.registers.ds;
    switch (operation) {
        .movs => perform_movs(cpu_state, source_segment, bit_width),
        .cmps => perform_cmps(cpu_state, source_segment, bit_width),
        .stos => perform_stos(cpu_state, bit_width),
        .lods => perform_lods(cpu_state, source_segment, bit_width),
        .scas => perform_scas(cpu_state, bit_width),
    }
}

// Ref: Intel 8086 Family User's Manual (1979), "String Instructions",
// p. 2-40.
fn perform_movs(cpu_state: *Cpu, source_segment: u16, bit_width: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const value = read_string(
        cpu_state,
        source_segment,
        cpu_state.registers.si,
        bit_width,
    );
    write_string(
        cpu_state,
        cpu_state.registers.es,
        cpu_state.registers.di,
        bit_width,
        value,
    );
    advance(cpu_state, &cpu_state.registers.si, bit_width);
    advance(cpu_state, &cpu_state.registers.di, bit_width);
}

fn perform_cmps(cpu_state: *Cpu, source_segment: u16, bit_width: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const left = read_string(
        cpu_state,
        source_segment,
        cpu_state.registers.si,
        bit_width,
    );
    const right = read_string(
        cpu_state,
        cpu_state.registers.es,
        cpu_state.registers.di,
        bit_width,
    );
    _ = arithmetic.subtract(cpu_state, left, right, false, bit_width, true);
    advance(cpu_state, &cpu_state.registers.si, bit_width);
    advance(cpu_state, &cpu_state.registers.di, bit_width);
}

fn perform_stos(cpu_state: *Cpu, bit_width: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    write_string(
        cpu_state,
        cpu_state.registers.es,
        cpu_state.registers.di,
        bit_width,
        accumulator_read(cpu_state, bit_width),
    );
    advance(cpu_state, &cpu_state.registers.di, bit_width);
}

fn perform_lods(cpu_state: *Cpu, source_segment: u16, bit_width: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const value = read_string(
        cpu_state,
        source_segment,
        cpu_state.registers.si,
        bit_width,
    );
    accumulator_write(cpu_state, bit_width, value);
    advance(cpu_state, &cpu_state.registers.si, bit_width);
}

fn perform_scas(cpu_state: *Cpu, bit_width: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const value = read_string(
        cpu_state,
        cpu_state.registers.es,
        cpu_state.registers.di,
        bit_width,
    );
    const accumulator = accumulator_read(cpu_state, bit_width);
    _ = arithmetic.subtract(
        cpu_state,
        accumulator,
        value,
        false,
        bit_width,
        true,
    );
    advance(cpu_state, &cpu_state.registers.di, bit_width);
}

fn read_string(cpu_state: *const Cpu, segment: u16, offset: u16, bit_width: u8) u16 {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == arithmetic.bit_width_8 or
        bit_width == arithmetic.bit_width_16);
    if (bit_width == arithmetic.bit_width_8) {
        return cpu_state.read_memory8(segment, offset);
    }
    return cpu_state.read_memory16(segment, offset);
}

fn write_string(
    cpu_state: *Cpu,
    segment: u16,
    offset: u16,
    bit_width: u8,
    value: u16,
) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == arithmetic.bit_width_8 or
        bit_width == arithmetic.bit_width_16);
    if (bit_width == arithmetic.bit_width_8) {
        cpu_state.write_memory8(segment, offset, @truncate(value));
        return;
    }
    cpu_state.write_memory16(segment, offset, value);
}

fn accumulator_read(cpu_state: *const Cpu, bit_width: u8) u16 {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    if (bit_width == arithmetic.bit_width_8) {
        return cpu_state.get_register8(0);
    }
    return cpu_state.registers.ax;
}

fn accumulator_write(cpu_state: *Cpu, bit_width: u8, value: u16) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    if (bit_width == arithmetic.bit_width_8) {
        cpu_state.set_register8(0, @truncate(value));
        return;
    }
    cpu_state.registers.ax = value;
}

// Ref: Intel 8086 Family User's Manual (1979), "String Addressing", p. 2-72.
fn advance(cpu_state: *const Cpu, index: *u16, bit_width: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const step: u16 = if (bit_width == arithmetic.bit_width_8) 1 else 2;
    if (cpu_state.flag_get(cpu.flag_direction)) {
        index.* -%= step;
    } else {
        index.* +%= step;
    }
}
