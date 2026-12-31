//! Shared constructors and runner for exhaustive opcode-coverage vectors.
//! This is test support code, not part of the emulator core.

const cpu = @import("cpu.zig");
const harness = @import("test_harness.zig");
const run_vector = harness.run_vector;
const PortPatch = harness.PortPatch;

pub const Vector = struct {
    opcode: []const u8,
    initial_registers: cpu.Registers = .{},
    initial_flags: u16 = cpu.flags_reset,
    expected_registers: cpu.Registers,
    expected_flags: u16 = cpu.flags_reset,
    initial_memory: []const u8 = &.{},
    initial_memory_offset: u32 = 0,
    expected_memory: []const u8 = &.{},
    expected_memory_offset: u32 = 0,
    initial_ports: []const PortPatch = &.{},
    expected_ports: []const PortPatch = &.{},
};

pub fn case(
    opcode: []const u8,
    initial_registers: cpu.Registers,
    expected_registers: cpu.Registers,
    expected_flags: u16,
) Vector {
    return .{
        .opcode = opcode,
        .initial_registers = initial_registers,
        .expected_registers = expected_registers,
        .expected_flags = expected_flags,
    };
}

pub fn case_with_initial_flags(
    opcode: []const u8,
    initial_registers: cpu.Registers,
    initial_flags: u16,
    expected_registers: cpu.Registers,
    expected_flags: u16,
) Vector {
    return .{
        .opcode = opcode,
        .initial_registers = initial_registers,
        .initial_flags = initial_flags,
        .expected_registers = expected_registers,
        .expected_flags = expected_flags,
    };
}

pub fn case_flags(
    opcode: []const u8,
    initial_registers: cpu.Registers,
    initial_flags: u16,
    expected_registers: cpu.Registers,
    expected_flags: u16,
) Vector {
    return case_with_initial_flags(
        opcode,
        initial_registers,
        initial_flags,
        expected_registers,
        expected_flags,
    );
}

pub fn case_reset(
    opcode: []const u8,
    initial_registers: cpu.Registers,
    expected_registers: cpu.Registers,
) Vector {
    return case(opcode, initial_registers, expected_registers, cpu.flags_reset);
}

pub fn case_parity(
    opcode: []const u8,
    initial_registers: cpu.Registers,
    expected_registers: cpu.Registers,
) Vector {
    return case(
        opcode,
        initial_registers,
        expected_registers,
        cpu.flags_reset | cpu.flag_parity,
    );
}

pub fn ax_bx(ax_value: u16, bx: u16, ip_value: u16) cpu.Registers {
    return .{ .ax = ax_value, .bx = bx, .ip = ip_value };
}

pub fn axbx(ax_value: u16, bx: u16, ip_value: u16) cpu.Registers {
    return ax_bx(ax_value, bx, ip_value);
}

pub fn ax(ax_value: u16, ip_value: u16) cpu.Registers {
    return .{ .ax = ax_value, .ip = ip_value };
}

pub fn case_conditional(opcode: []const u8, condition_flag: u16) Vector {
    const flags = cpu.flags_reset | condition_flag;
    return case_with_initial_flags(
        opcode,
        ip(0x100),
        flags,
        ip(0x107),
        flags,
    );
}

pub fn alu_case(
    opcode: []const u8,
    initial_ax: u16,
    initial_bx: u16,
    expected_ax: u16,
    expected_bx: u16,
) Vector {
    return case_parity(
        opcode,
        ax_bx(initial_ax, initial_bx, 0x100),
        ax_bx(expected_ax, expected_bx, 0x102),
    );
}

pub fn alu_ax_case(
    opcode: []const u8,
    initial_ax: u16,
    expected_ax: u16,
    expected_ip: u16,
) Vector {
    return case_parity(
        opcode,
        ax(initial_ax, 0x100),
        ax(expected_ax, expected_ip),
    );
}

pub fn alu_carry_case(
    opcode: []const u8,
    initial_ax: u16,
    initial_bx: u16,
    expected_ax: u16,
    expected_bx: u16,
) Vector {
    return case_with_initial_flags(
        opcode,
        ax_bx(initial_ax, initial_bx, 0x100),
        cpu.flags_reset | cpu.flag_carry,
        ax_bx(expected_ax, expected_bx, 0x102),
        cpu.flags_reset,
    );
}

pub fn alu_carry_ax_case(
    opcode: []const u8,
    initial_ax: u16,
    expected_ax: u16,
    expected_ip: u16,
) Vector {
    return case_with_initial_flags(
        opcode,
        ax(initial_ax, 0x100),
        cpu.flags_reset | cpu.flag_carry,
        ax(expected_ax, expected_ip),
        cpu.flags_reset,
    );
}

pub fn ip(ip_value: u16) cpu.Registers {
    return .{ .ip = ip_value };
}

pub fn stack_push_case(
    opcode: []const u8,
    register: u3,
    value: u16,
    memory: []const u8,
) Vector {
    return .{
        .opcode = opcode,
        .initial_registers = stack_push_registers(register, value, 0x100, 0x1000),
        .expected_registers = stack_push_registers(register, value, 0x101, 0x0FFE),
        .expected_memory = memory,
        .expected_memory_offset = 0x40FFE,
    };
}

fn stack_push_registers(
    register: u3,
    value: u16,
    ip_value: u16,
    sp_value: u16,
) cpu.Registers {
    var registers: cpu.Registers = .{
        .cs = 0x1000,
        .ip = ip_value,
        .ss = 0x4000,
        .sp = sp_value,
    };
    switch (register) {
        1 => registers.cx = value,
        2 => registers.dx = value,
        3 => registers.bx = value,
        5 => registers.bp = value,
        6 => registers.si = value,
        7 => registers.di = value,
        else => {},
    }
    return registers;
}

pub fn stack_pop_case(opcode: []const u8, register: u3) Vector {
    return .{
        .opcode = opcode,
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x100,
            .ss = 0x4000,
            .sp = 0x0FFE,
        },
        .initial_memory = &.{ 0x34, 0x12 },
        .initial_memory_offset = 0x40FFE,
        .expected_registers = stack_pop_registers(register),
    };
}

fn stack_pop_registers(register: u3) cpu.Registers {
    var registers: cpu.Registers = .{
        .cs = 0x1000,
        .ip = 0x101,
        .ss = 0x4000,
        .sp = 0x1000,
    };
    switch (register) {
        0 => registers.ax = 0x1234,
        1 => registers.cx = 0x1234,
        2 => registers.dx = 0x1234,
        5 => registers.bp = 0x1234,
        6 => registers.si = 0x1234,
        7 => registers.di = 0x1234,
        else => {},
    }
    return registers;
}

pub fn xchg_ax_case(opcode: []const u8, register: u3) Vector {
    var initial = cpu.Registers{ .ax = 0x1111, .ip = 0x100 };
    var expected = cpu.Registers{ .ax = 0x2222, .ip = 0x101 };
    switch (register) {
        1 => {
            initial.cx = 0x2222;
            expected.cx = 0x1111;
        },
        2 => {
            initial.dx = 0x2222;
            expected.dx = 0x1111;
        },
        3 => {
            initial.bx = 0x2222;
            expected.bx = 0x1111;
        },
        4 => {
            initial.sp = 0x2222;
            expected.sp = 0x1111;
        },
        5 => {
            initial.bp = 0x2222;
            expected.bp = 0x1111;
        },
        6 => {
            initial.si = 0x2222;
            expected.si = 0x1111;
        },
        7 => {
            initial.di = 0x2222;
            expected.di = 0x1111;
        },
        else => {},
    }
    return case(opcode, initial, expected, cpu.flags_reset);
}

pub fn run_vectors(vectors: []const Vector) !void {
    for (vectors) |vector| {
        try run_vector(.{
            .initial_state = .{
                .registers = vector.initial_registers,
                .flags = vector.initial_flags,
                .memory = vector.initial_memory,
                .memory_offset = vector.initial_memory_offset,
                .port_patches = vector.initial_ports,
            },
            .opcode_bytes = vector.opcode,
            .expected_state = .{
                .registers = vector.expected_registers,
                .flags = vector.expected_flags,
                .memory = vector.expected_memory,
                .memory_offset = vector.expected_memory_offset,
                .port_patches = vector.expected_ports,
            },
        });
    }
}
