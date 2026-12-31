const std = @import("std");

const assert = std.debug.assert;
const cpu = @import("cpu.zig");
const arithmetic = @import("cpu_arithmetic.zig");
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
    assert(mod != 3);
    assert(rm <= 7);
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
