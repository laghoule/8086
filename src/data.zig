//! Data movement, stack, segment, LEA/LDS/LES, XCHG, CBW, and CWD helpers.
//! Stack accesses use SS:SP and all offset arithmetic wraps at 16 bits.

const std = @import("std");

const assert = std.debug.assert;
const cpu = @import("cpu.zig");
const operand = @import("operand.zig");
const arithmetic = @import("arithmetic.zig");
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

const harness = @import("test_harness.zig");
const run_vector = harness.run_vector;
const TestState = harness.TestState;
const TestVector = harness.TestVector;
const PortPatch = harness.PortPatch;

test "data movement vectors" {
    for (&data_vectors) |*vector| {
        try run_vector(vector.*);
    }
}

test "MOV memory and accumulator variants" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .memory = &.{ 0xEF, 0xBE },
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0xA1, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0xBEEF, .ip = 0x0103 },
            .memory = &.{ 0xEF, 0xBE },
            .memory_offset = 0x2000,
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0xBEEF, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xA3, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0xBEEF, .ip = 0x0103 },
            .memory = &.{ 0xEF, 0xBE },
            .memory_offset = 0x2000,
        },
    });
}

const data_vectors = [_]TestVector{
    .{
        .initial_state = .{ .registers = .{ .ax = 0x0012, .bx = 0x0034, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x88, 0xC3 },
        .expected_state = .{
            .registers = .{ .ax = 0x0012, .bx = 0x0012, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x1111, .bx = 0x2222, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x89, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x2222, .bx = 0x2222, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x0011, .bx = 0x0022, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x8A, 0xC3 },
        .expected_state = .{
            .registers = .{ .ax = 0x0022, .bx = 0x0022, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x1111, .bx = 0x2222, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x8B, 0xC3 },
        .expected_state = .{
            .registers = .{ .ax = 0x2222, .bx = 0x2222, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .bx = 0x0034, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x88, 0x1E, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .bx = 0x0034, .ip = 0x0104 },
            .memory = &.{0x34},
            .memory_offset = 0x2000,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .memory = &.{0x77},
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0x8A, 0x06, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0x0077, .ip = 0x0104 },
            .memory = &.{0x77},
            .memory_offset = 0x2000,
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xB0, 0x7F },
        .expected_state = .{
            .registers = .{ .ax = 0x007F, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xB8, 0x34, 0x12 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0103 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xC7, 0x06, 0x00, 0x20, 0x34, 0x12 },
        .expected_state = .{
            .registers = .{ .ip = 0x0106 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x2000,
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xC6, 0x06, 0x00, 0x20, 0x7F },
        .expected_state = .{
            .registers = .{ .ip = 0x0105 },
            .memory = &.{0x7F},
            .memory_offset = 0x2000,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x8E, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .ds = 0x1234, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .cs = 0x1000, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x8C, 0xC8 },
        .expected_state = .{
            .registers = .{ .ax = 0x1000, .cs = 0x1000, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .memory = &.{0xAB},
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0xA0, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0x00AB, .ip = 0x0103 },
            .memory = &.{0xAB},
            .memory_offset = 0x2000,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ax = 0x0012, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xA2, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0x0012, .ip = 0x0103 },
            .memory = &.{0x12},
            .memory_offset = 0x2000,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .memory = &.{ 0xEF, 0xBE },
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0xA1, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0xBEEF, .ip = 0x0103 },
            .memory = &.{ 0xEF, 0xBE },
            .memory_offset = 0x2000,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xA3, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0103 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x2000,
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x0011, .bx = 0x0022, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x86, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x0022, .bx = 0x0011, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x1111, .bx = 0x2222, .ip = 0x0100 } },
        .opcode_bytes = &.{ 0x87, 0xD8 },
        .expected_state = .{
            .registers = .{ .ax = 0x2222, .bx = 0x1111, .ip = 0x0102 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x1234, .sp = 0x1000, .ip = 0x0100 } },
        .opcode_bytes = &.{0x50},
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .sp = 0x0FFE, .ip = 0x0101 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .sp = 0x0FFE, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
        .opcode_bytes = &.{0x5B},
        .expected_state = .{
            .registers = .{ .bx = 0x1234, .sp = 0x1000, .ip = 0x0101 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
    },
    .{
        .initial_state = .{ .registers = .{ .sp = 0x1000, .ip = 0x0100 } },
        .opcode_bytes = &.{0x54},
        .expected_state = .{
            .registers = .{ .sp = 0x0FFE, .ip = 0x0101 },
            .memory = &.{ 0xFE, 0x0F },
            .memory_offset = 0x0FFE,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x0100 },
            .memory = &.{ 0x00, 0x20 },
            .memory_offset = 0x1000,
        },
        .opcode_bytes = &.{0x5C},
        .expected_state = .{
            .registers = .{ .sp = 0x2000, .ip = 0x0101 },
            .memory = &.{ 0x00, 0x20 },
            .memory_offset = 0x1000,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .es = 0x4000, .sp = 0x1000, .ip = 0x0100 },
        },
        .opcode_bytes = &.{0x06},
        .expected_state = .{
            .registers = .{ .es = 0x4000, .sp = 0x0FFE, .ip = 0x0101 },
            .memory = &.{ 0x00, 0x40 },
            .memory_offset = 0x0FFE,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x0100 },
            .memory = &.{ 0x00, 0x40 },
            .memory_offset = 0x1000,
        },
        .opcode_bytes = &.{0x07},
        .expected_state = .{
            .registers = .{ .es = 0x4000, .sp = 0x1002, .ip = 0x0101 },
            .memory = &.{ 0x00, 0x40 },
            .memory_offset = 0x1000,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x1000,
        },
        .opcode_bytes = &.{0x0F},
        .expected_state = .{
            .registers = .{ .cs = 0x1234, .sp = 0x1002, .ip = 0x0101 },
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ax = 0x1000, .bp = 0x2000, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x8D, 0x46, 0x04 },
        .expected_state = .{
            .registers = .{ .ax = 0x2004, .bp = 0x2000, .ip = 0x0103 },
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12, 0x78, 0x56 },
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0xC5, 0x06, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .ds = 0x5678, .ip = 0x0104 },
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12, 0x78, 0x56 },
            .memory_offset = 0x2000,
        },
        .opcode_bytes = &.{ 0xC4, 0x06, 0x00, 0x20 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .es = 0x5678, .ip = 0x0104 },
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .bx = 0x3000, .ax = 0x0002, .ip = 0x0100 },
            .memory = &.{0xAB},
            .memory_offset = 0x3002,
        },
        .opcode_bytes = &.{0xD7},
        .expected_state = .{
            .registers = .{ .bx = 0x3000, .ax = 0x00AB, .ip = 0x0101 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x00FF, .ip = 0x0100 } },
        .opcode_bytes = &.{0x98},
        .expected_state = .{
            .registers = .{ .ax = 0xFFFF, .ip = 0x0101 },
        },
    },
    .{
        .initial_state = .{ .registers = .{ .ax = 0x8000, .ip = 0x0100 } },
        .opcode_bytes = &.{0x99},
        .expected_state = .{
            .registers = .{ .ax = 0x8000, .dx = 0xFFFF, .ip = 0x0101 },
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ip = 0x0100 },
            .flags = cpu.flags_reset |
                cpu.flag_carry |
                cpu.flag_parity |
                cpu.flag_auxiliary |
                cpu.flag_zero |
                cpu.flag_sign,
        },
        .opcode_bytes = &.{0x9F},
        .expected_state = .{
            .registers = .{ .ax = 0xD700, .ip = 0x0101 },
            .flags = cpu.flags_reset |
                cpu.flag_carry |
                cpu.flag_parity |
                cpu.flag_auxiliary |
                cpu.flag_zero |
                cpu.flag_sign,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .ax = 0xD500, .ip = 0x0100 },
        },
        .opcode_bytes = &.{0x9E},
        .expected_state = .{
            .registers = .{ .ax = 0xD500, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_parity |
                cpu.flag_auxiliary | cpu.flag_zero | cpu.flag_sign,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x0100 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_zero,
        },
        .opcode_bytes = &.{0x9C},
        .expected_state = .{
            .registers = .{ .sp = 0x0FFE, .ip = 0x0101 },
            .flags = cpu.flags_reset | cpu.flag_carry | cpu.flag_zero,
            .memory = &.{ 0x43, 0xF0 },
            .memory_offset = 0x0FFE,
        },
    },
    .{
        .initial_state = .{
            .registers = .{ .sp = 0x1000, .ip = 0x0100 },
            .memory = &.{ 0xFF, 0xFF },
            .memory_offset = 0x1000,
        },
        .opcode_bytes = &.{0x9D},
        .expected_state = .{
            .registers = .{ .sp = 0x1002, .ip = 0x0101 },
            .flags = 0xFFD7,
        },
    },
};

test "MOV CS exists on the original 8086" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x8E, 0xC8 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .cs = 0x1234, .ip = 0x0102 },
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .cs = 0xABCD, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0x8C, 0xE8 },
        .expected_state = .{
            .registers = .{ .ax = 0xABCD, .cs = 0xABCD, .ip = 0x0102 },
        },
    });
}

const cov = @import("test_coverage.zig");

const stack_coverage_vectors = [_]cov.Vector{
    cov.stack_push_case(&.{0x51}, 1, 0x1111, &.{ 0x11, 0x11 }),
    cov.stack_push_case(&.{0x52}, 2, 0x2222, &.{ 0x22, 0x22 }),
    cov.stack_push_case(&.{0x53}, 3, 0x3333, &.{ 0x33, 0x33 }),
    cov.stack_push_case(&.{0x55}, 5, 0x5555, &.{ 0x55, 0x55 }),
    cov.stack_push_case(&.{0x56}, 6, 0x6666, &.{ 0x66, 0x66 }),
    cov.stack_push_case(&.{0x57}, 7, 0x7777, &.{ 0x77, 0x77 }),
    cov.stack_pop_case(&.{0x58}, 0),
    cov.stack_pop_case(&.{0x59}, 1),
    cov.stack_pop_case(&.{0x5A}, 2),
    cov.stack_pop_case(&.{0x5D}, 5),
    cov.stack_pop_case(&.{0x5E}, 6),
    cov.stack_pop_case(&.{0x5F}, 7),
};

test "opcode coverage: PUSH and POP registers" {
    try cov.run_vectors(&stack_coverage_vectors);
}
