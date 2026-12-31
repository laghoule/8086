const std = @import("std");

const assert = std.debug.assert;
const cpu = @import("cpu.zig");
const operand = @import("cpu_operand.zig");
const arithmetic = @import("cpu_arithmetic.zig");
const control = @import("cpu_control.zig");
const data = @import("cpu_data.zig");
const ops = @import("cpu_ops.zig");
const Cpu = cpu.Cpu;
const CpuError = cpu.CpuError;
const Step = cpu.Step;
const Prefix = operand.Prefix;
const ModRM = operand.ModRM;
const bit_width_8 = arithmetic.bit_width_8;
const bit_width_16 = arithmetic.bit_width_16;

fn success() Step {
    return .{ .kind = .ok };
}

pub fn execute_40_7f(
    cpu_state: *Cpu,
    opcode: u8,
) CpuError!Step {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    switch (opcode) {
        0x40...0x47 => {
            const register: u3 = @truncate(opcode - 0x40);
            const value = arithmetic.increment(
                cpu_state,
                cpu_state.get_register16(register),
                bit_width_16,
            );
            cpu_state.set_register16(register, value);
            return success();
        },
        0x48...0x4F => {
            const register: u3 = @truncate(opcode - 0x48);
            const value = arithmetic.decrement(
                cpu_state,
                cpu_state.get_register16(register),
                bit_width_16,
            );
            cpu_state.set_register16(register, value);
            return success();
        },
        0x50...0x57 => {
            data.push_register(cpu_state, @truncate(opcode - 0x50));
            return success();
        },
        0x58...0x5F => {
            data.pop_register(cpu_state, @truncate(opcode - 0x58));
            return success();
        },
        // 8086: 0x60-0x6F are undocumented aliases of Jcc 0x70-0x7F.
        0x60...0x7F => {
            const displacement = cpu_state.fetch8();
            if (control.branch_if(cpu_state, @truncate(opcode & 0x0F))) {
                control.add_relative8(cpu_state, displacement);
            }
            return success();
        },
        else => return error.IllegalOpcode,
    }
}

pub fn execute_00_3f(
    cpu_state: *Cpu,
    opcode: u8,
    prefix: Prefix,
) CpuError!Step {
    switch (opcode) {
        0x00...0x05,
        0x08...0x0D,
        0x10...0x15,
        0x18...0x1D,
        0x20...0x25,
        0x28...0x2D,
        0x30...0x35,
        0x38...0x3D,
        => {
            arithmetic_region(cpu_state, opcode, prefix);
            return success();
        },
        0x06 => {
            data.push_segment(cpu_state, 0);
            return success();
        },
        0x07 => {
            data.pop_segment(cpu_state, 0);
            return success();
        },
        0x0E => {
            data.push_segment(cpu_state, 1);
            return success();
        },
        0x0F => {
            // 8086: 0x0F is POP CS. It is not a two-byte opcode prefix.
            data.pop_segment(cpu_state, 1);
            return success();
        },
        0x16 => {
            data.push_segment(cpu_state, 2);
            return success();
        },
        0x17 => {
            data.pop_segment(cpu_state, 2);
            return success();
        },
        0x1E => {
            data.push_segment(cpu_state, 3);
            return success();
        },
        0x1F => {
            data.pop_segment(cpu_state, 3);
            return success();
        },
        0x27 => {
            arithmetic.daa(cpu_state);
            return success();
        },
        0x2F => {
            arithmetic.das(cpu_state);
            return success();
        },
        0x37 => {
            arithmetic.aaa(cpu_state);
            return success();
        },
        0x3F => {
            arithmetic.aas(cpu_state);
            return success();
        },
        else => return error.IllegalOpcode,
    }
}

// Ref: Intel 8086 Family User's Manual (1979), "Arithmetic Instructions",
// pp. 2-33-2-38.
pub fn arithmetic_region(cpu_state: *Cpu, opcode: u8, prefix: Prefix) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const operation: u3 = @truncate((opcode >> 3) & 7);
    const within: u3 = @truncate(opcode & 7);
    if (within == 4) {
        const immediate = cpu_state.fetch8();
        ops.accumulator_immediate(
            cpu_state,
            operation,
            bit_width_8,
            @as(u16, immediate),
        );
        return;
    }
    if (within == 5) {
        const immediate = cpu_state.fetch16();
        ops.accumulator_immediate(
            cpu_state,
            operation,
            bit_width_16,
            immediate,
        );
        return;
    }
    const modrm = operand.decode_modrm(cpu_state, prefix);
    if (within < 2) {
        const bit_width = if (within == 0) bit_width_8 else bit_width_16;
        ops.rm_register(cpu_state, operation, modrm, bit_width, false);
        return;
    }
    const bit_width = if (within == 2) bit_width_8 else bit_width_16;
    ops.rm_register(cpu_state, operation, modrm, bit_width, true);
}

// Ref: Intel 8086 Family User's Manual (1979), "General Purpose Data
// Transfers", p. 2-31.
pub fn execute_move_rm_register(
    cpu_state: *Cpu,
    opcode: u8,
    prefix: Prefix,
) CpuError!void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const modrm = operand.decode_modrm(cpu_state, prefix);
    switch (opcode) {
        0x88 => {
            const value = operand.read_register8(cpu_state, modrm);
            operand.write_operand8(cpu_state, modrm, value);
        },
        0x89 => {
            const value = operand.read_register16(cpu_state, modrm);
            operand.write_operand16(cpu_state, modrm, value);
        },
        0x8A => {
            const value = operand.read_operand8(cpu_state, modrm);
            operand.write_register8(cpu_state, modrm, value);
        },
        0x8B => {
            const value = operand.read_operand16(cpu_state, modrm);
            operand.write_register16(cpu_state, modrm, value);
        },
        else => return error.IllegalOpcode,
    }
}

pub fn execute_move_accumulator(
    cpu_state: *Cpu,
    opcode: u8,
    prefix: Prefix,
) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const offset = cpu_state.fetch16();
    const segment = prefix.segment_override orelse cpu_state.registers.ds;
    const bit_width = if ((opcode & 1) == 0) bit_width_8 else bit_width_16;
    const to_accumulator = opcode < 0xA2;
    data.mov_accumulator(
        cpu_state,
        segment,
        offset,
        to_accumulator,
        bit_width,
    );
}

// Ref: Intel 8086 Family User's Manual (1979), "Shifts", p. 2-39, and
// "Rotates", p. 2-39.
pub fn execute_shift(cpu_state: *Cpu, opcode: u8, prefix: Prefix) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const modrm = operand.decode_modrm(cpu_state, prefix);
    const bit_width = if ((opcode & 1) == 0) bit_width_8 else bit_width_16;
    const count = if (opcode >= 0xD2) cpu_state.get_register8(1) else @as(u8, 1);
    if (modrm.reg == 6) {
        // 8086: group-2 /6 is SETMO for D0/D1 and SETMOC for D2/D3.
        // SETMOC with CL=0 leaves both the operand and the flags unchanged.
        if (opcode >= 0xD2 and count == 0) {
            return;
        }
        const result = arithmetic.setmo(cpu_state, bit_width);
        if (bit_width == bit_width_8) {
            operand.write_operand8(cpu_state, modrm, @truncate(result));
        } else {
            operand.write_operand16(cpu_state, modrm, result);
        }
        return;
    }
    const operation = shift_operation(modrm.reg);
    if (bit_width == bit_width_8) {
        const value = operand.read_operand8(cpu_state, modrm);
        const result = arithmetic.shift_rotate(
            cpu_state,
            value,
            bit_width,
            operation,
            count,
        );
        operand.write_operand8(cpu_state, modrm, @truncate(result));
        return;
    }
    const value = operand.read_operand16(cpu_state, modrm);
    const result = arithmetic.shift_rotate(
        cpu_state,
        value,
        bit_width,
        operation,
        count,
    );
    operand.write_operand16(cpu_state, modrm, result);
}

fn shift_operation(register: u3) arithmetic.ShiftOperation {
    return switch (register) {
        0 => .rotate_left,
        1 => .rotate_right,
        2 => .rotate_left_through_carry,
        3 => .rotate_right_through_carry,
        4, 6 => .shift_left,
        5 => .shift_right,
        7 => .shift_arithmetic_right,
    };
}

pub fn execute_group5(cpu_state: *Cpu, prefix: Prefix) CpuError!Step {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const modrm = operand.decode_modrm(cpu_state, prefix);
    switch (modrm.reg) {
        0 => {
            ops.inc_rm(cpu_state, modrm, bit_width_16);
            return success();
        },
        1 => {
            ops.dec_rm(cpu_state, modrm, bit_width_16);
            return success();
        },
        2 => {
            const target = operand.read_operand16(cpu_state, modrm);
            cpu_state.push16(cpu_state.registers.ip);
            cpu_state.registers.ip = target;
            return success();
        },
        3 => {
            if (!modrm.is_memory) {
                return error.IllegalModRm;
            }
            const target_ip = cpu_state.read_memory16(
                modrm.segment,
                modrm.offset,
            );
            const target_segment = cpu_state.read_memory16(
                modrm.segment,
                modrm.offset +% 2,
            );
            control.call_far(cpu_state, target_ip, target_segment);
            return success();
        },
        4 => {
            const target = operand.read_operand16(cpu_state, modrm);
            cpu_state.registers.ip = target;
            return success();
        },
        5 => {
            if (!modrm.is_memory) {
                return error.IllegalModRm;
            }
            cpu_state.registers.ip = cpu_state.read_memory16(
                modrm.segment,
                modrm.offset,
            );
            cpu_state.registers.cs = cpu_state.read_memory16(
                modrm.segment,
                modrm.offset +% 2,
            );
            return success();
        },
        6 => {
            data.push_operand16(cpu_state, modrm);
            return success();
        },
        7 => return error.IllegalModRm,
    }
}
