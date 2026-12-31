const std = @import("std");

const assert = std.debug.assert;
const cpu = @import("cpu.zig");
const operand = @import("cpu_operand.zig");
const arithmetic = @import("cpu_arithmetic.zig");
const control = @import("cpu_control.zig");
const data = @import("cpu_data.zig");
const ops = @import("cpu_ops.zig");
const string = @import("cpu_string.zig");
const Cpu = cpu.Cpu;
const CpuError = cpu.CpuError;
const ExecutionOutcome = cpu.ExecutionOutcome;
const Prefix = operand.Prefix;
const bit_width_8 = arithmetic.bit_width_8;
const bit_width_16 = arithmetic.bit_width_16;

const prefix_decode = @import("cpu_prefix.zig");
const fetch_prefixes = prefix_decode.fetch_prefixes;
const support = @import("cpu_ops_support.zig");
const arithmetic_region = support.arithmetic_region;
const execute_00_3f = support.execute_00_3f;
const execute_move_rm_register = support.execute_move_rm_register;
const execute_move_accumulator = support.execute_move_accumulator;
const execute_shift = support.execute_shift;
const execute_group5 = support.execute_group5;

fn success() ExecutionOutcome {
    return .{ .kind = .ok };
}

fn interrupted(vector: u8) ExecutionOutcome {
    return .{ .kind = .interrupt, .vector = vector };
}

fn divide_error(cpu_state: *Cpu, start_ip: u16) ExecutionOutcome {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    // 8086: divide error pushes the address of the faulting instruction.
    cpu_state.registers.ip = start_ip;
    cpu_state.trigger_interrupt(0);
    return interrupted(0);
}

pub fn execute(cpu_state: *Cpu) CpuError!ExecutionOutcome {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const start_ip = cpu_state.registers.ip;
    const decoded = try fetch_prefixes(cpu_state);
    return execute_opcode(
        cpu_state,
        decoded.opcode,
        decoded.prefix,
        start_ip,
    );
}

// Ref: Intel 8086 Family User's Manual (1979), "Instruction Set Reference
// Information", pp. 2-48-2-68; iAPX 86/88 Hardware Reference (1985),
// Table 1-22, p. 1-46.
fn execute_opcode(
    cpu_state: *Cpu,
    opcode: u8,
    prefix: Prefix,
    start_ip: u16,
) CpuError!ExecutionOutcome {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    const opcode_wide: u16 = opcode;
    return switch (opcode_wide) {
        0x00...0x3F => support.execute_00_3f(cpu_state, opcode, prefix),
        0x40...0x7F => support.execute_40_7f(cpu_state, opcode),
        0x80...0x87 => execute_80_87(cpu_state, opcode, prefix),
        0x88...0x8F => execute_88_8f(cpu_state, opcode, prefix),
        0x90...0x9F => execute_90_9f(cpu_state, opcode),
        0xA0...0xA3 => execute_a0_a3(cpu_state, opcode, prefix),
        0xA4...0xAF => execute_a4_af(cpu_state, opcode, prefix),
        0xB0...0xBF => execute_b0_bf(cpu_state, opcode),
        0xC0...0xC9 => execute_c0_c9(cpu_state, opcode, prefix),
        0xCA...0xCF => execute_ca_cf(cpu_state, opcode),
        0xD0...0xDF => execute_d0_df(cpu_state, opcode, prefix, start_ip),
        0xE0...0xE7 => execute_e0_e7(cpu_state, opcode),
        0xE8...0xEF => execute_e8_ef(cpu_state, opcode),
        0xF0...0xFF => execute_f0_ff(cpu_state, opcode, prefix, start_ip),
        else => return error.IllegalOpcode,
    };
}

fn execute_80_87(
    cpu_state: *Cpu,
    opcode: u8,
    prefix: Prefix,
) CpuError!ExecutionOutcome {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    switch (opcode) {
        0x80, 0x82 => {
            const modrm = operand.decode_modrm(cpu_state, prefix);
            const immediate = cpu_state.fetch8();
            ops.rm_immediate(
                cpu_state,
                modrm.reg,
                modrm,
                bit_width_8,
                @as(u16, immediate),
            );
            return success();
        },
        0x81 => {
            const modrm = operand.decode_modrm(cpu_state, prefix);
            const immediate = cpu_state.fetch16();
            ops.rm_immediate(
                cpu_state,
                modrm.reg,
                modrm,
                bit_width_16,
                immediate,
            );
            return success();
        },
        0x83 => {
            const modrm = operand.decode_modrm(cpu_state, prefix);
            const immediate = arithmetic.sign_extend_8(cpu_state.fetch8());
            ops.rm_immediate(
                cpu_state,
                modrm.reg,
                modrm,
                bit_width_16,
                immediate,
            );
            return success();
        },
        0x84 => {
            const modrm = operand.decode_modrm(cpu_state, prefix);
            ops.test_rm_register(cpu_state, modrm, bit_width_8);
            return success();
        },
        0x85 => {
            const modrm = operand.decode_modrm(cpu_state, prefix);
            ops.test_rm_register(cpu_state, modrm, bit_width_16);
            return success();
        },
        0x86 => {
            const modrm = operand.decode_modrm(cpu_state, prefix);
            data.xchg_operand8(cpu_state, modrm);
            return success();
        },
        0x87 => {
            const modrm = operand.decode_modrm(cpu_state, prefix);
            data.xchg_operand16(cpu_state, modrm);
            return success();
        },
        else => return error.IllegalOpcode,
    }
}

fn execute_88_8f(
    cpu_state: *Cpu,
    opcode: u8,
    prefix: Prefix,
) CpuError!ExecutionOutcome {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    switch (opcode) {
        0x88...0x8B => {
            try execute_move_rm_register(cpu_state, opcode, prefix);
            return success();
        },
        0x8C => {
            const modrm = operand.decode_modrm(cpu_state, prefix);
            data.mov_from_segment(cpu_state, modrm);
            return success();
        },
        0x8D => {
            const modrm = operand.decode_modrm(cpu_state, prefix);
            try data.lea(cpu_state, modrm);
            return success();
        },
        0x8E => {
            const modrm = operand.decode_modrm(cpu_state, prefix);
            data.mov_to_segment(cpu_state, modrm);
            return success();
        },
        0x8F => {
            // 8086: POP ignores the ModR/M reg field.
            const modrm = operand.decode_modrm(cpu_state, prefix);
            data.pop_operand16(cpu_state, modrm);
            return success();
        },
        else => return error.IllegalOpcode,
    }
}

fn execute_90_9f(
    cpu_state: *Cpu,
    opcode: u8,
) CpuError!ExecutionOutcome {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    switch (opcode) {
        0x90...0x97 => {
            const register: u3 = @truncate(opcode - 0x90);
            const ax = cpu_state.registers.ax;
            cpu_state.registers.ax = cpu_state.get_register16(register);
            cpu_state.set_register16(register, ax);
            return success();
        },
        0x98 => {
            data.cbw(cpu_state);
            return success();
        },
        0x99 => {
            data.cwd(cpu_state);
            return success();
        },
        0x9A => {
            const target_ip = cpu_state.fetch16();
            const target_segment = cpu_state.fetch16();
            control.call_far(cpu_state, target_ip, target_segment);
            return success();
        },
        0x9B => {
            control.wait(cpu_state);
            return success();
        },
        0x9C => {
            control.pushf(cpu_state);
            return success();
        },
        0x9D => {
            control.popf(cpu_state);
            return success();
        },
        0x9E => {
            control.sahf(cpu_state);
            return success();
        },
        0x9F => {
            control.lahf(cpu_state);
            return success();
        },
        else => return error.IllegalOpcode,
    }
}

fn execute_a0_a3(
    cpu_state: *Cpu,
    opcode: u8,
    prefix: Prefix,
) CpuError!ExecutionOutcome {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    switch (opcode) {
        0xA0...0xA3 => {
            execute_move_accumulator(cpu_state, opcode, prefix);
            return success();
        },
        else => return error.IllegalOpcode,
    }
}

fn execute_a4_af(
    cpu_state: *Cpu,
    opcode: u8,
    prefix: Prefix,
) CpuError!ExecutionOutcome {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    switch (opcode) {
        0xA4 => {
            string.execute(cpu_state, prefix, bit_width_8, .movs);
            return success();
        },
        0xA5 => {
            string.execute(cpu_state, prefix, bit_width_16, .movs);
            return success();
        },
        0xA6 => {
            string.execute(cpu_state, prefix, bit_width_8, .cmps);
            return success();
        },
        0xA7 => {
            string.execute(cpu_state, prefix, bit_width_16, .cmps);
            return success();
        },
        0xA8 => {
            const immediate = cpu_state.fetch8();
            ops.test_accumulator_immediate(
                cpu_state,
                bit_width_8,
                @as(u16, immediate),
            );
            return success();
        },
        0xA9 => {
            const immediate = cpu_state.fetch16();
            ops.test_accumulator_immediate(
                cpu_state,
                bit_width_16,
                immediate,
            );
            return success();
        },
        0xAA => {
            string.execute(cpu_state, prefix, bit_width_8, .stos);
            return success();
        },
        0xAB => {
            string.execute(cpu_state, prefix, bit_width_16, .stos);
            return success();
        },
        0xAC => {
            string.execute(cpu_state, prefix, bit_width_8, .lods);
            return success();
        },
        0xAD => {
            string.execute(cpu_state, prefix, bit_width_16, .lods);
            return success();
        },
        0xAE => {
            string.execute(cpu_state, prefix, bit_width_8, .scas);
            return success();
        },
        0xAF => {
            string.execute(cpu_state, prefix, bit_width_16, .scas);
            return success();
        },
        else => return error.IllegalOpcode,
    }
}

fn execute_b0_bf(
    cpu_state: *Cpu,
    opcode: u8,
) CpuError!ExecutionOutcome {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    switch (opcode) {
        0xB0...0xB7 => {
            const register: u3 = @truncate(opcode - 0xB0);
            cpu_state.set_register8(register, cpu_state.fetch8());
            return success();
        },
        0xB8...0xBF => {
            const register: u3 = @truncate(opcode - 0xB8);
            cpu_state.set_register16(register, cpu_state.fetch16());
            return success();
        },
        else => return error.IllegalOpcode,
    }
}

fn execute_c0_c9(
    cpu_state: *Cpu,
    opcode: u8,
    prefix: Prefix,
) CpuError!ExecutionOutcome {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    switch (opcode) {
        // 8086: C0/C1 are undocumented aliases of C2/C3 (RET imm16/RET).
        0xC0, 0xC2 => {
            const immediate = cpu_state.fetch16();
            control.return_near(cpu_state, immediate);
            return success();
        },
        0xC1, 0xC3 => {
            control.return_near(cpu_state, 0);
            return success();
        },
        0xC4 => {
            const modrm = operand.decode_modrm(cpu_state, prefix);
            try data.les(cpu_state, modrm);
            return success();
        },
        0xC5 => {
            const modrm = operand.decode_modrm(cpu_state, prefix);
            try data.lds(cpu_state, modrm);
            return success();
        },
        0xC6 => {
            // 8086: MOV immediate ignores the ModR/M reg field.
            const modrm = operand.decode_modrm(cpu_state, prefix);
            const immediate = cpu_state.fetch8();
            operand.write_operand8(cpu_state, modrm, immediate);
            return success();
        },
        0xC7 => {
            // 8086: MOV immediate ignores the ModR/M reg field.
            const modrm = operand.decode_modrm(cpu_state, prefix);
            const immediate = cpu_state.fetch16();
            operand.write_operand16(cpu_state, modrm, immediate);
            return success();
        },
        // 8086: C8/C9 are undocumented aliases of CA/CB (RETF imm16/RETF).
        0xC8 => {
            const immediate = cpu_state.fetch16();
            control.return_far(cpu_state, immediate);
            return success();
        },
        0xC9 => {
            control.return_far(cpu_state, 0);
            return success();
        },
        else => return error.IllegalOpcode,
    }
}

fn execute_ca_cf(
    cpu_state: *Cpu,
    opcode: u8,
) CpuError!ExecutionOutcome {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    switch (opcode) {
        0xCA => {
            const immediate = cpu_state.fetch16();
            control.return_far(cpu_state, immediate);
            return success();
        },
        0xCB => {
            control.return_far(cpu_state, 0);
            return success();
        },
        0xCC => {
            control.interrupt(cpu_state, 3);
            return interrupted(3);
        },
        0xCD => {
            const vector = cpu_state.fetch8();
            control.interrupt(cpu_state, vector);
            return interrupted(vector);
        },
        0xCE => {
            if (control.interrupt_if_overflow(cpu_state)) {
                return interrupted(4);
            }
            return success();
        },
        0xCF => {
            control.iret(cpu_state);
            return success();
        },
        else => return error.IllegalOpcode,
    }
}

fn execute_d0_df(
    cpu_state: *Cpu,
    opcode: u8,
    prefix: Prefix,
    start_ip: u16,
) CpuError!ExecutionOutcome {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    switch (opcode) {
        0xD0...0xD3 => {
            execute_shift(cpu_state, opcode, prefix);
            return success();
        },
        0xD4 => {
            const base = cpu_state.fetch8();
            if (!arithmetic.aam(cpu_state, base)) {
                return divide_error(cpu_state, start_ip);
            }
            return success();
        },
        0xD5 => {
            const base = cpu_state.fetch8();
            arithmetic.aad(cpu_state, base);
            return success();
        },
        0xD6 => {
            // 8086: undocumented SALC sets AL to FF when CF is set.
            cpu_state.set_register8(
                0,
                if (cpu_state.flag_get(cpu.flag_carry)) 0xFF else 0x00,
            );
            return success();
        },
        0xD7 => {
            const segment = prefix.segment_override orelse cpu_state.registers.ds;
            data.xlat(cpu_state, segment);
            return success();
        },
        0xD8...0xDF => {
            // 8086: ESC hands its opcode and operand to an external
            // coprocessor. There is no coprocessor here, but the ModR/M
            // operand fetch is still decoded and performed.
            const modrm = operand.decode_modrm(cpu_state, prefix);
            if (modrm.is_memory) {
                _ = cpu_state.read_memory8(modrm.segment, modrm.offset);
            }
            return success();
        },
        else => return error.IllegalOpcode,
    }
}

fn execute_e0_e7(
    cpu_state: *Cpu,
    opcode: u8,
) CpuError!ExecutionOutcome {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    switch (opcode) {
        0xE0 => {
            const displacement = cpu_state.fetch8();
            control.loop_condition(cpu_state, displacement, false);
            return success();
        },
        0xE1 => {
            const displacement = cpu_state.fetch8();
            control.loop_condition(cpu_state, displacement, true);
            return success();
        },
        0xE2 => {
            const displacement = cpu_state.fetch8();
            control.loop(cpu_state, displacement);
            return success();
        },
        0xE3 => {
            const displacement = cpu_state.fetch8();
            control.jcxz(cpu_state, displacement);
            return success();
        },
        0xE4 => {
            const port = cpu_state.fetch8();
            cpu_state.set_register8(
                0,
                cpu_state.ports.read8(@as(u16, port)),
            );
            return success();
        },
        0xE5 => {
            const port = cpu_state.fetch8();
            cpu_state.registers.ax = cpu_state.ports.read16(@as(u16, port));
            return success();
        },
        0xE6 => {
            const port = cpu_state.fetch8();
            cpu_state.ports.write8(
                @as(u16, port),
                cpu_state.get_register8(0),
            );
            return success();
        },
        0xE7 => {
            const port = cpu_state.fetch8();
            cpu_state.ports.write16(
                @as(u16, port),
                cpu_state.registers.ax,
            );
            return success();
        },
        else => return error.IllegalOpcode,
    }
}

fn execute_e8_ef(
    cpu_state: *Cpu,
    opcode: u8,
) CpuError!ExecutionOutcome {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    switch (opcode) {
        0xE8 => {
            const displacement = cpu_state.fetch16();
            control.call_relative(cpu_state, displacement);
            return success();
        },
        0xE9 => {
            const displacement = cpu_state.fetch16();
            control.add_relative16(cpu_state, displacement);
            return success();
        },
        0xEA => {
            const target_ip = cpu_state.fetch16();
            const target_segment = cpu_state.fetch16();
            cpu_state.registers.ip = target_ip;
            cpu_state.registers.cs = target_segment;
            return success();
        },
        0xEB => {
            const displacement = cpu_state.fetch8();
            control.add_relative8(cpu_state, displacement);
            return success();
        },
        0xEC => {
            cpu_state.set_register8(
                0,
                cpu_state.ports.read8(cpu_state.registers.dx),
            );
            return success();
        },
        0xED => {
            cpu_state.registers.ax = cpu_state.ports.read16(
                cpu_state.registers.dx,
            );
            return success();
        },
        0xEE => {
            cpu_state.ports.write8(
                cpu_state.registers.dx,
                cpu_state.get_register8(0),
            );
            return success();
        },
        0xEF => {
            cpu_state.ports.write16(
                cpu_state.registers.dx,
                cpu_state.registers.ax,
            );
            return success();
        },
        else => return error.IllegalOpcode,
    }
}

fn execute_f0_ff(
    cpu_state: *Cpu,
    opcode: u8,
    prefix: Prefix,
    start_ip: u16,
) CpuError!ExecutionOutcome {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    switch (opcode) {
        0xF1 => return error.IllegalOpcode,
        0xF4 => {
            control.halt(cpu_state);
            return .{ .kind = .halted };
        },
        0xF5 => {
            control.complement_carry(cpu_state);
            return success();
        },
        0xF6, 0xF7 => {
            const bit_width = if (opcode == 0xF6) bit_width_8 else bit_width_16;
            const modrm = operand.decode_modrm(cpu_state, prefix);
            if (!ops.group3(cpu_state, modrm.reg, modrm, bit_width)) {
                return divide_error(cpu_state, start_ip);
            }
            return success();
        },
        0xF8 => {
            control.clear_flag(cpu_state, cpu.flag_carry);
            return success();
        },
        0xF9 => {
            control.set_flag(cpu_state, cpu.flag_carry);
            return success();
        },
        0xFA => {
            control.clear_flag(cpu_state, cpu.flag_interrupt);
            return success();
        },
        0xFB => {
            control.set_flag(cpu_state, cpu.flag_interrupt);
            return success();
        },
        0xFC => {
            control.clear_flag(cpu_state, cpu.flag_direction);
            return success();
        },
        0xFD => {
            control.set_flag(cpu_state, cpu.flag_direction);
            return success();
        },
        0xFE => {
            const modrm = operand.decode_modrm(cpu_state, prefix);
            if (modrm.reg == 0) {
                ops.inc_rm(cpu_state, modrm, bit_width_8);
            } else if (modrm.reg == 1) {
                ops.dec_rm(cpu_state, modrm, bit_width_8);
            } else {
                return error.IllegalModRm;
            }
            return success();
        },
        0xFF => {
            return execute_group5(cpu_state, prefix);
        },
        else => return error.IllegalOpcode,
    }
}
