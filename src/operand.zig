//! Prefix data types, ModR/M decoding, 8086 effective addresses, and
//! operand access. There is no SIB byte; [BP+...] defaults to SS except for
//! direct mod=00 rm=110 addressing, which uses DS.

const std = @import("std");

const assert = std.debug.assert;
const cpu = @import("cpu.zig");
const arithmetic = @import("arithmetic.zig");
const Cpu = cpu.Cpu;

pub const Repeat = enum {
    none,
    rep,
    rep_ne,
};

pub const Prefix = struct {
    segment_override: ?u16 = null,
    repeat: Repeat = .none,
};

pub const ModRM = struct {
    mod: u2,
    reg: u3,
    rm: u3,
    is_memory: bool,
    offset: u16,
    segment: u16,
};

/// 8086: decode the 8086 ModR/M modes. There is no SIB byte and no 32-bit
/// addressing; every memory operand is a 16-bit offset plus a segment.
// Ref: Intel 8086 Family User's Manual (1979), "Addressing Modes",
// pp. 2-68-2-71, and Table 2-20, p. 2-51; iAPX 86/88 Hardware Reference
// (1985), Table 1-20, p. 1-43.
pub fn decode_modrm(cpu_state: *Cpu, prefix: Prefix) ModRM {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    // ModR/M layout:
    //
    //   [ mod:2 | reg:3 | rm:3 ]
    //      │       │       │
    //      │       │       └─ register or addressing mode
    //      │       └───────── register or group operation
    //      └───────────────── 11: register; 00/01/10: memory + displacement
    const modrm_byte = cpu_state.fetch8();
    const mod: u2 = @truncate(modrm_byte >> 6);
    const reg: u3 = @truncate((modrm_byte >> 3) & 7);
    const rm: u3 = @truncate(modrm_byte & 7);

    if (mod == 3) {
        // 8086: mod=3 selects a register operand, never memory.
        return .{
            .mod = mod,
            .reg = reg,
            .rm = rm,
            .is_memory = false,
            .offset = 0,
            .segment = 0,
        };
    }

    const effective = decode_address(cpu_state, mod, rm);
    const segment = prefix.segment_override orelse effective.segment;
    return .{
        .mod = mod,
        .reg = reg,
        .rm = rm,
        .is_memory = true,
        .offset = effective.offset,
        .segment = segment,
    };
}

const EffectiveAddress = struct {
    offset: u16,
    segment: u16,
};

// Ref: Intel 8086 Family User's Manual (1979), "Memory Addressing Modes",
// pp. 2-68-2-71; iAPX 86/88 Programmer's Reference (1983), section 3.6,
// p. 3-15.
fn decode_address(cpu_state: *Cpu, mod: u2, rm: u3) EffectiveAddress {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    var offset: u16 = 0;
    var segment = cpu_state.registers.ds;
    switch (rm) {
        0 => offset = cpu_state.registers.bx +% cpu_state.registers.si,
        1 => offset = cpu_state.registers.bx +% cpu_state.registers.di,
        2 => {
            offset = cpu_state.registers.bp +% cpu_state.registers.si;
            segment = cpu_state.registers.ss;
        },
        3 => {
            offset = cpu_state.registers.bp +% cpu_state.registers.di;
            segment = cpu_state.registers.ss;
        },
        4 => offset = cpu_state.registers.si,
        5 => offset = cpu_state.registers.di,
        6 => {
            if (mod == 0) {
                // 8086: mod=00 rm=110 is a direct 16-bit address, not [BP].
                offset = cpu_state.fetch16();
            } else {
                // 8086: [BP+disp] and [BP] default to SS, not DS.
                offset = cpu_state.registers.bp;
                segment = cpu_state.registers.ss;
                offset +%= fetch_displacement(cpu_state, mod);
            }
        },
        7 => offset = cpu_state.registers.bx,
    }
    if (rm != 6) {
        offset +%= fetch_displacement(cpu_state, mod);
    }
    return .{ .offset = offset, .segment = segment };
}

fn fetch_displacement(cpu_state: *Cpu, mod: u2) u16 {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    if (mod == 1) {
        return arithmetic.sign_extend_8(cpu_state.fetch8());
    }
    if (mod == 2) {
        return cpu_state.fetch16();
    }
    return 0;
}

pub fn read_operand8(cpu_state: *const Cpu, modrm: ModRM) u8 {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    if (modrm.is_memory) {
        return cpu_state.read_memory8(modrm.segment, modrm.offset);
    }
    return cpu_state.get_register8(modrm.rm);
}

pub fn write_operand8(
    cpu_state: *Cpu,
    modrm: ModRM,
    value: u8,
) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    if (modrm.is_memory) {
        cpu_state.write_memory8(modrm.segment, modrm.offset, value);
        return;
    }
    cpu_state.set_register8(modrm.rm, value);
}

pub fn read_operand16(cpu_state: *const Cpu, modrm: ModRM) u16 {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    if (modrm.is_memory) {
        return cpu_state.read_memory16(modrm.segment, modrm.offset);
    }
    return cpu_state.get_register16(modrm.rm);
}

pub fn write_operand16(
    cpu_state: *Cpu,
    modrm: ModRM,
    value: u16,
) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    if (modrm.is_memory) {
        cpu_state.write_memory16(modrm.segment, modrm.offset, value);
        return;
    }
    cpu_state.set_register16(modrm.rm, value);
}

pub fn read_register8(cpu_state: *const Cpu, modrm: ModRM) u8 {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    return cpu_state.get_register8(modrm.reg);
}

pub fn write_register8(cpu_state: *Cpu, modrm: ModRM, value: u8) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.set_register8(modrm.reg, value);
}

pub fn read_register16(cpu_state: *const Cpu, modrm: ModRM) u16 {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    return cpu_state.get_register16(modrm.reg);
}

pub fn write_register16(cpu_state: *Cpu, modrm: ModRM, value: u16) void {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    cpu_state.set_register16(modrm.reg, value);
}

const harness = @import("test_harness.zig");
const run_vector = harness.run_vector;
const TestState = harness.TestState;
const TestVector = harness.TestVector;
const PortPatch = harness.PortPatch;

const AddressCase = struct {
    initial: cpu.Registers,
    opcode_bytes: []const u8,
    memory_offset: u32,
    memory_value: u8,
    expected_al: u8,
};

const modrm_cases = [_]AddressCase{
    .{
        .initial = .{ .ds = 0x0001, .bx = 2, .si = 3, .ip = 0x0100 },
        .opcode_bytes = &.{ 0x8A, 0x00 },
        .memory_offset = 0x0015,
        .memory_value = 0x11,
        .expected_al = 0x11,
    },
    .{
        .initial = .{ .ds = 0x0001, .bx = 4, .di = 5, .ip = 0x0100 },
        .opcode_bytes = &.{ 0x8A, 0x01 },
        .memory_offset = 0x0019,
        .memory_value = 0x12,
        .expected_al = 0x12,
    },
    .{
        .initial = .{ .ss = 0x0002, .bp = 4, .si = 3, .ip = 0x0100 },
        .opcode_bytes = &.{ 0x8A, 0x02 },
        .memory_offset = 0x0027,
        .memory_value = 0x13,
        .expected_al = 0x13,
    },
    .{
        .initial = .{ .ss = 0x0002, .bp = 6, .di = 7, .ip = 0x0100 },
        .opcode_bytes = &.{ 0x8A, 0x03 },
        .memory_offset = 0x002D,
        .memory_value = 0x14,
        .expected_al = 0x14,
    },
    .{
        .initial = .{ .ds = 0x0001, .si = 9, .ip = 0x0100 },
        .opcode_bytes = &.{ 0x8A, 0x04 },
        .memory_offset = 0x0019,
        .memory_value = 0x15,
        .expected_al = 0x15,
    },
    .{
        .initial = .{ .ds = 0x0001, .di = 0x000A, .ip = 0x0100 },
        .opcode_bytes = &.{ 0x8A, 0x05 },
        .memory_offset = 0x001A,
        .memory_value = 0x16,
        .expected_al = 0x16,
    },
    .{
        .initial = .{ .ds = 0x0001, .ip = 0x0100 },
        .opcode_bytes = &.{ 0x8A, 0x06, 0x34, 0x12 },
        .memory_offset = 0x1244,
        .memory_value = 0x17,
        .expected_al = 0x17,
    },
    .{
        .initial = .{ .ds = 0x0001, .bx = 0x000B, .ip = 0x0100 },
        .opcode_bytes = &.{ 0x8A, 0x07 },
        .memory_offset = 0x001B,
        .memory_value = 0x18,
        .expected_al = 0x18,
    },
    .{
        .initial = .{ .ds = 0x0001, .bx = 0x0010, .ip = 0x0100 },
        .opcode_bytes = &.{ 0x8A, 0x40, 0x05 },
        .memory_offset = 0x0025,
        .memory_value = 0x19,
        .expected_al = 0x19,
    },
    .{
        .initial = .{ .ds = 0x0001, .bx = 0x0010, .ip = 0x0100 },
        .opcode_bytes = &.{ 0x8A, 0x80, 0x10, 0x00 },
        .memory_offset = 0x0030,
        .memory_value = 0x1A,
        .expected_al = 0x1A,
    },
    .{
        .initial = .{ .ss = 0x0002, .bp = 0x0010, .ip = 0x0100 },
        .opcode_bytes = &.{ 0x8A, 0x46, 0x05 },
        .memory_offset = 0x0035,
        .memory_value = 0x1B,
        .expected_al = 0x1B,
    },
    .{
        .initial = .{ .ss = 0x0002, .bp = 0x0010, .ip = 0x0100 },
        .opcode_bytes = &.{ 0x8A, 0x86, 0x10, 0x00 },
        .memory_offset = 0x0040,
        .memory_value = 0x1C,
        .expected_al = 0x1C,
    },
    .{
        .initial = .{ .es = 0x0003, .bp = 0x0010, .ip = 0x0100 },
        .opcode_bytes = &.{ 0x26, 0x8A, 0x46, 0x05 },
        .memory_offset = 0x0045,
        .memory_value = 0x1D,
        .expected_al = 0x1D,
    },
    .{
        .initial = .{
            .ds = 0x0001,
            .bx = 0xFFFF,
            .si = 2,
            .ip = 0x0100,
        },
        .opcode_bytes = &.{ 0x8A, 0x00 },
        .memory_offset = 0x0011,
        .memory_value = 0x1E,
        .expected_al = 0x1E,
    },
    .{
        .initial = .{
            .ss = 0x0002,
            .bp = 0xFFFF,
            .si = 2,
            .ip = 0x0100,
        },
        .opcode_bytes = &.{ 0x8A, 0x02 },
        .memory_offset = 0x0021,
        .memory_value = 0x1F,
        .expected_al = 0x1F,
    },
    .{
        .initial = .{ .ds = 0xFFFF, .ip = 0x0100 },
        .opcode_bytes = &.{ 0x8A, 0x06, 0x10, 0x00 },
        .memory_offset = 0x0000,
        .memory_value = 0x20,
        .expected_al = 0x20,
    },
};

test "ModRM addressing modes and segment defaults" {
    for (modrm_cases) |case| {
        const initial_memory = [_]u8{case.memory_value};
        var expected_registers = case.initial;
        expected_registers.ax = @as(u16, case.expected_al);
        expected_registers.ip = case.initial.ip +
            @as(u16, @intCast(case.opcode_bytes.len));
        try run_vector(.{
            .initial_state = .{
                .registers = case.initial,
                .memory = initial_memory[0..],
                .memory_offset = case.memory_offset,
            },
            .opcode_bytes = case.opcode_bytes,
            .expected_state = .{
                .registers = expected_registers,
                .memory = initial_memory[0..],
                .memory_offset = case.memory_offset,
            },
        });
    }
}

test "sixteen-bit word access wraps inside a segment" {
    @memset(harness.test_memory[0..], 0);
    harness.test_memory[0x1FFFF] = 0x34;
    harness.test_memory[0x10000] = 0x12;
    harness.test_memory[0x0100] = 0x8B;
    harness.test_memory[0x0101] = 0x06;
    harness.test_memory[0x0102] = 0xFF;
    harness.test_memory[0x0103] = 0xFF;

    var state = cpu.Cpu.init(harness.test_memory[0..], &harness.test_ports);
    state.registers.ds = 0x1000;
    state.registers.ip = 0x0100;
    const step = try state.step();
    try std.testing.expectEqual(cpu.StepKind.ok, std.meta.activeTag(step));
    try std.testing.expectEqual(@as(u16, 0x1234), state.registers.ax);
    try std.testing.expectEqual(@as(u16, 0x0104), state.registers.ip);
}

const initial_port = PortPatch{ .port = 0x0012, .value = 0xAB };
const low_port = PortPatch{ .port = 0x0012, .value = 0x34 };
const high_port = PortPatch{ .port = 0x0013, .value = 0x12 };
const dx_low = PortPatch{ .port = 0x1234, .value = 0x55 };
const dx_high = PortPatch{ .port = 0x1235, .value = 0x12 };

test "IN and OUT use the stubbed port bus (part 1)" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0100 },
            .port_patches = &.{initial_port},
        },
        .opcode_bytes = &.{ 0xE4, 0x12 },
        .expected_state = .{
            .registers = .{ .ax = 0x12AB, .ip = 0x0102 },
            .port_patches = &.{initial_port},
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0, .ip = 0x0100 },
            .port_patches = &.{ low_port, high_port },
        },
        .opcode_bytes = &.{ 0xE5, 0x12 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0102 },
            .port_patches = &.{ low_port, high_port },
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x00AB, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xE6, 0x12 },
        .expected_state = .{
            .registers = .{ .ax = 0x00AB, .ip = 0x0102 },
            .port_patches = &.{initial_port},
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0100 },
        },
        .opcode_bytes = &.{ 0xE7, 0x12 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0102 },
            .port_patches = &.{ low_port, high_port },
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .dx = 0x1234, .ip = 0x0100 },
            .port_patches = &.{dx_low},
        },
        .opcode_bytes = &.{0xEC},
        .expected_state = .{
            .registers = .{ .ax = 0x0055, .dx = 0x1234, .ip = 0x0101 },
            .port_patches = &.{dx_low},
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .dx = 0x1234, .ip = 0x0100 },
            .port_patches = &.{ dx_low, dx_high },
        },
        .opcode_bytes = &.{0xED},
        .expected_state = .{
            .registers = .{ .ax = 0x1255, .dx = 0x1234, .ip = 0x0101 },
            .port_patches = &.{ dx_low, dx_high },
        },
    });
}

test "IN and OUT use the stubbed port bus (part 2)" {
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x00AB, .dx = 0x1234, .ip = 0x0100 },
        },
        .opcode_bytes = &.{0xEE},
        .expected_state = .{
            .registers = .{ .ax = 0x00AB, .dx = 0x1234, .ip = 0x0101 },
            .port_patches = &.{PortPatch{ .port = 0x1234, .value = 0xAB }},
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .ax = 0x1234, .dx = 0x1234, .ip = 0x0100 },
        },
        .opcode_bytes = &.{0xEF},
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .dx = 0x1234, .ip = 0x0101 },
            .port_patches = &.{
                PortPatch{ .port = 0x1234, .value = 0x34 },
                PortPatch{ .port = 0x1235, .value = 0x12 },
            },
        },
    });
}

test "MOV immediate and POP ignore ModR/M reg bits on 8086" {
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xC6, 0xC8, 0x01 },
        .expected_state = .{
            .registers = .{ .ax = 0x0001, .ip = 0x0103 },
        },
    });
    try run_vector(.{
        .initial_state = .{ .registers = .{ .ip = 0x0100 } },
        .opcode_bytes = &.{ 0xC7, 0xC8, 0x34, 0x12 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .ip = 0x0104 },
        },
    });
    try run_vector(.{
        .initial_state = .{
            .registers = .{ .sp = 0x0FFE, .ip = 0x0100 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
        .opcode_bytes = &.{ 0x8F, 0xC8 },
        .expected_state = .{
            .registers = .{ .ax = 0x1234, .sp = 0x1000, .ip = 0x0102 },
            .memory = &.{ 0x34, 0x12 },
            .memory_offset = 0x0FFE,
        },
    });
}

test "illegal ModRM forms" {
    const cases = [_]struct {
        bytes: []const u8,
        expected: cpu.CpuError,
    }{
        .{ .bytes = &.{ 0x8D, 0xC0 }, .expected = error.IllegalModRm },
        .{ .bytes = &.{ 0xC4, 0xC0 }, .expected = error.IllegalModRm },
        .{ .bytes = &.{ 0xC5, 0xC0 }, .expected = error.IllegalModRm },
        .{ .bytes = &.{ 0xFF, 0xD8 }, .expected = error.IllegalModRm },
        .{ .bytes = &.{ 0xFF, 0xE8 }, .expected = error.IllegalModRm },
        .{ .bytes = &.{ 0xFE, 0xD0 }, .expected = error.IllegalModRm },
        .{ .bytes = &.{ 0xFF, 0xF8 }, .expected = error.IllegalModRm },
    };

    for (cases) |case| {
        @memset(harness.test_memory[0..], 0);
        @memcpy(
            harness.test_memory[0x0100..][0..case.bytes.len],
            case.bytes,
        );
        var state = cpu.Cpu.init(harness.test_memory[0..], &harness.test_ports);
        state.registers.ip = 0x0100;
        const result = state.step();
        try std.testing.expectError(case.expected, result);
        try std.testing.expectEqual(@as(u16, 0x0100), state.registers.ip);
    }
}

const cov = @import("test_coverage.zig");

const segment_override_vectors = [_]cov.Vector{
    .{
        .opcode = &.{ 0x2E, 0x8A, 0x06, 0x10, 0x00 },
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ds = 0x2000,
            .es = 0x3000,
            .ss = 0x4000,
        },
        .initial_memory = &.{0xAA},
        .initial_memory_offset = 0x10010,
        .expected_registers = .{
            .ax = 0x00AA,
            .cs = 0x1000,
            .ip = 0x0105,
            .ds = 0x2000,
            .es = 0x3000,
            .ss = 0x4000,
        },
    },
    .{
        .opcode = &.{ 0x36, 0x8A, 0x06, 0x10, 0x00 },
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ds = 0x2000,
            .es = 0x3000,
            .ss = 0x4000,
        },
        .initial_memory = &.{0xBB},
        .initial_memory_offset = 0x40010,
        .expected_registers = .{
            .ax = 0x00BB,
            .cs = 0x1000,
            .ip = 0x0105,
            .ds = 0x2000,
            .es = 0x3000,
            .ss = 0x4000,
        },
    },
    .{
        .opcode = &.{ 0x3E, 0x8A, 0x06, 0x10, 0x00 },
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ds = 0x2000,
            .es = 0x3000,
            .ss = 0x4000,
        },
        .initial_memory = &.{0xCC},
        .initial_memory_offset = 0x20010,
        .expected_registers = .{
            .ax = 0x00CC,
            .cs = 0x1000,
            .ip = 0x0105,
            .ds = 0x2000,
            .es = 0x3000,
            .ss = 0x4000,
        },
    },
};

test "opcode coverage: segment override prefixes" {
    try cov.run_vectors(&segment_override_vectors);
}
