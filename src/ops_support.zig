//! Opcode-range support for arithmetic, moves, shifts, and group encodings.
//! Range handlers keep decode dispatch separate from instruction semantics.

const std = @import("std");

const assert = std.debug.assert;
const cpu = @import("cpu.zig");
const operand = @import("operand.zig");
const arithmetic = @import("arithmetic.zig");
const bcd = @import("bcd.zig");
const shift = @import("shift.zig");
const control = @import("control.zig");
const interrupts = @import("interrupt.zig");
const data = @import("data.zig");
const ops = @import("ops.zig");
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
            bcd.daa(cpu_state);
            return success();
        },
        0x2F => {
            bcd.das(cpu_state);
            return success();
        },
        0x37 => {
            bcd.aaa(cpu_state);
            return success();
        },
        0x3F => {
            bcd.aas(cpu_state);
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
        const result = shift.setmo(cpu_state, bit_width);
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
        const result = shift.shift_rotate(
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
    const result = shift.shift_rotate(
        cpu_state,
        value,
        bit_width,
        operation,
        count,
    );
    operand.write_operand16(cpu_state, modrm, result);
}

fn shift_operation(register: u3) shift.ShiftOperation {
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

const harness = @import("test_harness.zig");
const run_vector = harness.run_vector;
const TestState = harness.TestState;
const TestVector = harness.TestVector;
const PortPatch = harness.PortPatch;

test "undocumented 8086 aliases" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_overflow,
        },
        .opcode_bytes = &.{ 0x60, 0x05 },
        .expected_state = .{
            .registers = .{ .ip = 0x0107 },
            .flags = cpu.flags_reset | cpu.flag_overflow,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .sp = 0x0FFE, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
        .opcode_bytes = &.{ 0xC0, 0x04, 0x00 },
        .expected_state = .{
            .registers = .{ .sp = 0x1004, .ip = 0x1234 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .sp = 0x0FFE, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
        .opcode_bytes = &.{0xC1},
        .expected_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x1234 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .sp = 0x0FFA, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12, 0x78, 0x56 },
            .memory_offset = 0x0FFA,
        },
        .opcode_bytes = &.{ 0xC8, 0x04, 0x00 },
        .expected_state = .{
            .registers = .{ .sp = 0x1002, .cs = 0x5678, .ip = 0x1234 },
            .memory = &.{ 0x34, 0x12, 0x78, 0x56 },
            .memory_offset = 0x0FFA,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .sp = 0x0FFA, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12, 0x78, 0x56 },
            .memory_offset = 0x0FFA,
        },
        .opcode_bytes = &.{0xC9},
        .expected_state = .{
            .registers = .{ .sp = 0x0FFE, .cs = 0x5678, .ip = 0x1234 },
            .memory = &.{ 0x34, 0x12, 0x78, 0x56 },
            .memory_offset = 0x0FFA,
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xF1, 0x90 },
        .expected_state = .{ .registers = .{ .ip = 0x0102 } },
    });
}

test "SALC and 8086 group aliases" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{0xD6},
        .expected_state = .{
            .registers = .{ .ax = 0x12FF, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x12FF, .ip = 0x0100 },
        },
        .opcode_bytes = &.{0xD6},
        .expected_state = .{
            .registers = .{ .ax = 0x1200, .ip = 0x0101 },
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x0001, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x82, 0xC0, 0x05 },
        .expected_state = .{
            .registers = .{ .ax = 0x0006, .ip = 0x0103 },
            .flags = cpu.flags_reset | cpu.flag_parity,
        },
    });
}

pub fn execute_d0_df(
    cpu_state: *Cpu,
    opcode: u8,
    prefix: Prefix,
    start_ip: u16,
) CpuError!Step {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    switch (opcode) {
        0xD0...0xD3 => {
            execute_shift(cpu_state, opcode, prefix);
            return success();
        },
        0xD4 => {
            const base = cpu_state.fetch8();
            if (!bcd.aam(cpu_state, base)) {
                return interrupts.divide_error(cpu_state, start_ip);
            }
            return success();
        },
        0xD5 => {
            const base = cpu_state.fetch8();
            bcd.aad(cpu_state, base);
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

test "PUSH and POP group encodings and word INC DEC" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x1000,
        },
        .opcode_bytes = &.{ 0x8F, 0x06, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .sp = 0x1002, .ip = 0x0104 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x2000,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0xFF, 0x36, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .sp = 0x0FFE, .ip = 0x0104 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
            .memory = &.{ 0xFF, 0xFF },
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0xFF, 0x06, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ip = 0x0104 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_auxiliary |
                cpu.flag_zero | cpu.flag_parity,
            .memory = &.{ 0x00, 0x00 },
            .memory_offset = 0x2000,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x7FFF, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{0x40},
        .expected_state = .{
            .registers = .{ .ax = 0x8000, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow |
                cpu.flag_auxiliary | cpu.flag_sign | cpu.flag_parity,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x8000, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry,
        },
        .opcode_bytes = &.{0x48},
        .expected_state = .{
            .registers = .{ .ax = 0x7FFF, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_overflow |
                cpu.flag_auxiliary | cpu.flag_parity,
        },
    });
}

const cov = @import("test_coverage.zig");
const carry = cpu.flags_reset | cpu.flag_carry;

const inc_dec_coverage_vectors = [_]cov.Vector{
    cov.case_flags(&.{0x41}, .{ .cx = 1, .ip = 0x100 }, carry, .{ .cx = 2, .ip = 0x101 }, carry),
    cov.case_flags(&.{0x42}, .{ .dx = 1, .ip = 0x100 }, carry, .{ .dx = 2, .ip = 0x101 }, carry),
    cov.case_flags(&.{0x43}, .{ .bx = 1, .ip = 0x100 }, carry, .{ .bx = 2, .ip = 0x101 }, carry),
    cov.case_flags(&.{0x44}, .{ .sp = 1, .ip = 0x100 }, carry, .{ .sp = 2, .ip = 0x101 }, carry),
    cov.case_flags(&.{0x45}, .{ .bp = 1, .ip = 0x100 }, carry, .{ .bp = 2, .ip = 0x101 }, carry),
    cov.case_flags(&.{0x46}, .{ .si = 1, .ip = 0x100 }, carry, .{ .si = 2, .ip = 0x101 }, carry),
    cov.case_flags(&.{0x47}, .{ .di = 1, .ip = 0x100 }, carry, .{ .di = 2, .ip = 0x101 }, carry),
    cov.case_flags(&.{0x49}, .{ .cx = 2, .ip = 0x100 }, carry, .{ .cx = 1, .ip = 0x101 }, carry),
    cov.case_flags(&.{0x4A}, .{ .dx = 2, .ip = 0x100 }, carry, .{ .dx = 1, .ip = 0x101 }, carry),
    cov.case_flags(&.{0x4B}, .{ .bx = 2, .ip = 0x100 }, carry, .{ .bx = 1, .ip = 0x101 }, carry),
    cov.case_flags(&.{0x4C}, .{ .sp = 2, .ip = 0x100 }, carry, .{ .sp = 1, .ip = 0x101 }, carry),
    cov.case_flags(&.{0x4D}, .{ .bp = 2, .ip = 0x100 }, carry, .{ .bp = 1, .ip = 0x101 }, carry),
    cov.case_flags(&.{0x4E}, .{ .si = 2, .ip = 0x100 }, carry, .{ .si = 1, .ip = 0x101 }, carry),
    cov.case_flags(&.{0x4F}, .{ .di = 2, .ip = 0x100 }, carry, .{ .di = 1, .ip = 0x101 }, carry),
};

test "opcode coverage: word INC and DEC" {
    try cov.run_vectors(&inc_dec_coverage_vectors);
}

const xchg_coverage_vectors = [_]cov.Vector{
    cov.xchg_ax_case(&.{0x91}, 1),
    cov.xchg_ax_case(&.{0x92}, 2),
    cov.xchg_ax_case(&.{0x93}, 3),
    cov.xchg_ax_case(&.{0x94}, 4),
    cov.xchg_ax_case(&.{0x95}, 5),
    cov.xchg_ax_case(&.{0x96}, 6),
    cov.xchg_ax_case(&.{0x97}, 7),
};

test "opcode coverage: XCHG accumulator variants" {
    try cov.run_vectors(&xchg_coverage_vectors);
}

const mov_imm_coverage_vectors = [_]cov.Vector{
    cov.case_reset(&.{ 0xB1, 0x42 }, cov.ip(0x100), .{ .cx = 0x42, .ip = 0x102 }),
    cov.case_reset(&.{ 0xB2, 0x42 }, cov.ip(0x100), .{ .dx = 0x42, .ip = 0x102 }),
    cov.case_reset(&.{ 0xB3, 0x42 }, cov.ip(0x100), .{ .bx = 0x42, .ip = 0x102 }),
    cov.case_reset(&.{ 0xB4, 0x42 }, cov.ip(0x100), .{ .ax = 0x4200, .ip = 0x102 }),
    cov.case_reset(&.{ 0xB5, 0x42 }, cov.ip(0x100), .{ .cx = 0x4200, .ip = 0x102 }),
    cov.case_reset(&.{ 0xB6, 0x42 }, cov.ip(0x100), .{ .dx = 0x4200, .ip = 0x102 }),
    cov.case_reset(&.{ 0xB7, 0x42 }, cov.ip(0x100), .{ .bx = 0x4200, .ip = 0x102 }),
    cov.case_reset(&.{ 0xB9, 0x34, 0x12 }, cov.ip(0x100), .{ .cx = 0x1234, .ip = 0x103 }),
    cov.case_reset(&.{ 0xBA, 0x34, 0x12 }, cov.ip(0x100), .{ .dx = 0x1234, .ip = 0x103 }),
    cov.case_reset(&.{ 0xBB, 0x34, 0x12 }, cov.ip(0x100), .{ .bx = 0x1234, .ip = 0x103 }),
    cov.case_reset(&.{ 0xBC, 0x34, 0x12 }, cov.ip(0x100), .{ .sp = 0x1234, .ip = 0x103 }),
    cov.case_reset(&.{ 0xBD, 0x34, 0x12 }, cov.ip(0x100), .{ .bp = 0x1234, .ip = 0x103 }),
    cov.case_reset(&.{ 0xBE, 0x34, 0x12 }, cov.ip(0x100), .{ .si = 0x1234, .ip = 0x103 }),
    cov.case_reset(&.{ 0xBF, 0x34, 0x12 }, cov.ip(0x100), .{ .di = 0x1234, .ip = 0x103 }),
};

test "opcode coverage: MOV immediate register variants" {
    try cov.run_vectors(&mov_imm_coverage_vectors);
}

const esc_coverage_vectors = [_]cov.Vector{
    cov.case_reset(&.{ 0xD9, 0xC0 }, cov.ip(0x100), .{ .ip = 0x102 }),
    cov.case_reset(&.{ 0xDA, 0xC0 }, cov.ip(0x100), .{ .ip = 0x102 }),
    cov.case_reset(&.{ 0xDB, 0xC0 }, cov.ip(0x100), .{ .ip = 0x102 }),
    cov.case_reset(&.{ 0xDC, 0xC0 }, cov.ip(0x100), .{ .ip = 0x102 }),
    cov.case_reset(&.{ 0xDD, 0xC0 }, cov.ip(0x100), .{ .ip = 0x102 }),
    cov.case_reset(&.{ 0xDE, 0xC0 }, cov.ip(0x100), .{ .ip = 0x102 }),
    cov.case_reset(&.{ 0xDF, 0xC0 }, cov.ip(0x100), .{ .ip = 0x102 }),
};

test "opcode coverage: ESC register forms" {
    try cov.run_vectors(&esc_coverage_vectors);
}
