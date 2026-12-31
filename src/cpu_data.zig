const std = @import("std");

const assert = std.debug.assert;
const cpu = @import("cpu.zig");
const operand = @import("cpu_operand.zig");
const arithmetic = @import("cpu_arithmetic.zig");
const Cpu = cpu.Cpu;
const ModRM = operand.ModRM;

// Ref: Intel 8086 Family User's Manual (1979), "Stack Implementation",
// p. 2-14, and "General Purpose Data Transfers", p. 2-31.
pub fn push_register(cpu_state: *Cpu, register: u3) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    if (register == 4) {
        // 8086: PUSH SP stores the decremented SP value, unlike later CPUs.
        const value = cpu_state.registers.sp -% 2;
        cpu_state.registers.sp = value;
        cpu_state.write_memory16(cpu_state.registers.ss, value, value);
        return;
    }
    cpu_state.push16(cpu_state.get_register16(register));
}

pub fn pop_register(cpu_state: *Cpu, register: u3) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    if (register == 4) {
        // 8086: POP SP loads the popped word directly into SP.
        cpu_state.registers.sp = cpu_state.pop16();
        return;
    }
    cpu_state.set_register16(register, cpu_state.pop16());
}

pub fn push_segment(cpu_state: *Cpu, segment_index: u3) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(segment_index <= 3);
    cpu_state.push16(cpu_state.get_segment(segment_index));
}

pub fn pop_segment(cpu_state: *Cpu, segment_index: u3) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(segment_index <= 3);
    _ = cpu_state.set_segment(segment_index, cpu_state.pop16());
}

pub fn push_operand16(cpu_state: *Cpu, modrm: ModRM) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    if (!modrm.is_memory and modrm.rm == 4) {
        push_register(cpu_state, 4);
        return;
    }
    cpu_state.push16(operand.read_operand16(cpu_state, modrm));
}

pub fn pop_operand16(cpu_state: *Cpu, modrm: ModRM) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const value = cpu_state.pop16();
    if (!modrm.is_memory and modrm.rm == 4) {
        cpu_state.registers.sp = value;
        return;
    }
    operand.write_operand16(cpu_state, modrm, value);
}

// Ref: Intel 8086 Family User's Manual (1979), "General Purpose Data
// Transfers", p. 2-31.
pub fn xchg_operand8(cpu_state: *Cpu, modrm: ModRM) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const memory_or_register = operand.read_operand8(cpu_state, modrm);
    const register_value = operand.read_register8(cpu_state, modrm);
    operand.write_operand8(cpu_state, modrm, register_value);
    operand.write_register8(cpu_state, modrm, memory_or_register);
}

pub fn xchg_operand16(cpu_state: *Cpu, modrm: ModRM) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const memory_or_register = operand.read_operand16(cpu_state, modrm);
    const register_value = operand.read_register16(cpu_state, modrm);
    operand.write_operand16(cpu_state, modrm, register_value);
    operand.write_register16(cpu_state, modrm, memory_or_register);
}

// Ref: Intel 8086 Family User's Manual (1979), "Address Object Transfers",
// p. 2-32.
pub fn lea(cpu_state: *Cpu, modrm: ModRM) cpu.CpuError!void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    if (!modrm.is_memory) {
        // 8086: LEA's source must have an effective address.
        return error.IllegalModRm;
    }
    cpu_state.set_register16(modrm.reg, modrm.offset);
}

pub fn lds(cpu_state: *Cpu, modrm: ModRM) cpu.CpuError!void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    if (!modrm.is_memory) {
        return error.IllegalModRm;
    }
    const new_offset = cpu_state.read_memory16(modrm.segment, modrm.offset);
    const new_segment = cpu_state.read_memory16(
        modrm.segment,
        modrm.offset +% 2,
    );
    cpu_state.set_register16(modrm.reg, new_offset);
    cpu_state.registers.ds = new_segment;
}

pub fn les(cpu_state: *Cpu, modrm: ModRM) cpu.CpuError!void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    if (!modrm.is_memory) {
        return error.IllegalModRm;
    }
    const new_offset = cpu_state.read_memory16(modrm.segment, modrm.offset);
    const new_segment = cpu_state.read_memory16(
        modrm.segment,
        modrm.offset +% 2,
    );
    cpu_state.set_register16(modrm.reg, new_offset);
    cpu_state.registers.es = new_segment;
}

// Ref: Intel 8086 Family User's Manual (1979), "General Purpose Data
// Transfers", p. 2-31.
pub fn mov_from_segment(cpu_state: *Cpu, modrm: ModRM) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    // 8086: segment register selection uses only the low two bits of the
    // ModR/M reg field, so 4..7 alias ES, CS, SS and DS.
    const segment_index: u3 = @truncate(modrm.reg & 3);
    operand.write_operand16(
        cpu_state,
        modrm,
        cpu_state.get_segment(segment_index),
    );
}

pub fn mov_to_segment(cpu_state: *Cpu, modrm: ModRM) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    // 8086: MOV CS, r/m16 existed on the original 8086 and behaved as a
    // far control transfer; 80286 and later reject the encoding.
    const segment_index: u3 = @truncate(modrm.reg & 3);
    _ = cpu_state.set_segment(
        segment_index,
        operand.read_operand16(cpu_state, modrm),
    );
}

pub fn mov_accumulator(
    cpu_state: *Cpu,
    segment: u16,
    offset: u16,
    to_accumulator: bool,
    bit_width: u8,
) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == arithmetic.bit_width_8 or
        bit_width == arithmetic.bit_width_16);
    if (to_accumulator) {
        if (bit_width == arithmetic.bit_width_8) {
            cpu_state.set_register8(
                0,
                cpu_state.read_memory8(segment, offset),
            );
        } else {
            cpu_state.registers.ax = cpu_state.read_memory16(segment, offset);
        }
        return;
    }
    if (bit_width == arithmetic.bit_width_8) {
        cpu_state.write_memory8(
            segment,
            offset,
            cpu_state.get_register8(0),
        );
    } else {
        cpu_state.write_memory16(segment, offset, cpu_state.registers.ax);
    }
}

pub fn xlat(cpu_state: *Cpu, segment: u16) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const al = cpu_state.get_register8(0);
    const offset = cpu_state.registers.bx +% @as(u16, al);
    cpu_state.set_register8(0, cpu_state.read_memory8(segment, offset));
}

// Ref: Intel 8086 Family User's Manual (1979), Table 2-21, p. 2-52.
pub fn cbw(cpu_state: *Cpu) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.registers.ax = arithmetic.sign_extend_8(
        cpu_state.get_register8(0),
    );
}

// Ref: Intel 8086 Family User's Manual (1979), Table 2-21, p. 2-54.
pub fn cwd(cpu_state: *Cpu) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.registers.dx = if ((cpu_state.registers.ax & 0x8000) != 0)
        0xFFFF
    else
        0x0000;
}
