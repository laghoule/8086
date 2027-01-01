//! String instructions and REP/REPE/REPNE repetition.
//! SI and DI advance or retreat according to DF with 16-bit wrap-around.

const std = @import("std");

const assert = std.debug.assert;
const cpu = @import("cpu.zig");
const arithmetic = @import("arithmetic.zig");
const operand = @import("operand.zig");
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
) u32 {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    assert(bit_width == arithmetic.bit_width_8 or
        bit_width == arithmetic.bit_width_16);
    if (prefix.repeat == .none) {
        perform(cpu_state, prefix, bit_width, operation);
        return 0;
    }

    // Repetition loop:
    //
    //   CX == 0 ──────────────────────────────► done
    //       │
    //       └─► perform one item -> CX -= 1
    //                 ├─ CMPS/SCAS: check ZF and prefix
    //                 └─ other op: repeat until CX == 0
    //
    // iterations is both the loop bound and the count reported in
    // Step.string_iteration_count.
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
    return iterations;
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

const harness = @import("test_harness.zig");
const run_vector = harness.run_vector;
const TestState = harness.TestState;
const TestVector = harness.TestVector;
const PortPatch = harness.PortPatch;

fn string_registers(ds: u16, es: u16, si: u16, di: u16, ip: u16) cpu.Registers {
    return .{ .ds = ds, .es = es, .si = si, .di = di, .ip = ip };
}

fn string_registers_es_ax(es: u16, di: u16, ax: u16, ip: u16) cpu.Registers {
    return .{ .es = es, .di = di, .ax = ax, .ip = ip };
}

fn string_registers_ds_si(ds: u16, si: u16, ip: u16) cpu.Registers {
    return .{ .ds = ds, .si = si, .ip = ip };
}

fn string_registers_ds_si_ax(ds: u16, si: u16, ax: u16, ip: u16) cpu.Registers {
    return .{ .ds = ds, .si = si, .ax = ax, .ip = ip };
}

fn string_registers_cx(
    ds: u16,
    es: u16,
    si: u16,
    di: u16,
    cx: u16,
    ip: u16,
) cpu.Registers {
    return .{ .ds = ds, .es = es, .si = si, .di = di, .cx = cx, .ip = ip };
}

fn string_registers_es_ax_cx(
    es: u16,
    di: u16,
    ax: u16,
    cx: u16,
    ip: u16,
) cpu.Registers {
    return .{ .es = es, .di = di, .ax = ax, .cx = cx, .ip = ip };
}

test "string operations byte and word (part 1)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x5A;
        initial_memory[0x10] = 0x11;
        var expected_memory: [32]u8 = @splat(0);
        expected_memory[0] = 0x5A;
        expected_memory[0x10] = 0x5A;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers(0x1, 0x2, 0, 0, 0x100),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xA4},
            .expected_state = .{
                .registers = string_registers(0x1, 0x2, 1, 1, 0x101),
                .memory = expected_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "string operations byte and word (part 2)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x34;
        initial_memory[1] = 0x12;
        var expected_memory: [32]u8 = @splat(0);
        expected_memory[0] = 0x34;
        expected_memory[1] = 0x12;
        expected_memory[0x10] = 0x34;
        expected_memory[0x11] = 0x12;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers(0x1, 0x2, 0, 0, 0x100),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xA5},
            .expected_state = .{
                .registers = string_registers(0x1, 0x2, 2, 2, 0x101),
                .memory = expected_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "string operations byte and word (part 3)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x10;
        initial_memory[0x10] = 0x20;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers(0x1, 0x2, 0, 0, 0x100),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xA6},
            .expected_state = .{
                .registers = string_registers(0x1, 0x2, 1, 1, 0x101),
                .flags = cpu.flags_reset | cpu.flag_carry |
                    cpu.flag_sign | cpu.flag_parity,
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "string operations byte and word (part 4)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x34;
        initial_memory[1] = 0x12;
        initial_memory[0x10] = 0x34;
        initial_memory[0x11] = 0x12;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers(0x1, 0x2, 0, 0, 0x100),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xA7},
            .expected_state = .{
                .registers = string_registers(0x1, 0x2, 2, 2, 0x101),
                .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
    {
        var initial_memory: [32]u8 = @splat(0);
        var expected_memory: [32]u8 = @splat(0);
        expected_memory[0x10] = 0xAB;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers_es_ax(0x2, 0, 0xAB, 0x100),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xAA},
            .expected_state = .{
                .registers = string_registers_es_ax(0x2, 1, 0xAB, 0x101),
                .memory = expected_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "string operations byte and word (part 5)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        var expected_memory: [32]u8 = @splat(0);
        expected_memory[0x10] = 0x34;
        expected_memory[0x11] = 0x12;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers_es_ax(0x2, 0, 0x1234, 0x100),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xAB},
            .expected_state = .{
                .registers = string_registers_es_ax(0x2, 2, 0x1234, 0x101),
                .memory = expected_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0xAB;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers_ds_si(0x1, 0, 0x100),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xAC},
            .expected_state = .{
                .registers = string_registers_ds_si_ax(0x1, 1, 0xAB, 0x101),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "string operations byte and word (part 6)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x34;
        initial_memory[1] = 0x12;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers_ds_si(0x1, 0, 0x100),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xAD},
            .expected_state = .{
                .registers = string_registers_ds_si_ax(0x1, 2, 0x1234, 0x101),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0x10] = 0x20;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers_es_ax(0x2, 0, 0x10, 0x100),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xAE},
            .expected_state = .{
                .registers = string_registers_es_ax(0x2, 1, 0x10, 0x101),
                .flags = cpu.flags_reset | cpu.flag_carry |
                    cpu.flag_sign | cpu.flag_parity,
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "string operations byte and word (part 7)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0x10] = 0x34;
        initial_memory[0x11] = 0x12;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers_es_ax(0x2, 0, 0x1234, 0x100),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xAF},
            .expected_state = .{
                .registers = string_registers_es_ax(0x2, 2, 0x1234, 0x101),
                .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "REP and REPE/REPNE string operations (part 1)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x11;
        initial_memory[1] = 0x22;
        initial_memory[2] = 0x33;
        var expected_memory: [32]u8 = @splat(0);
        expected_memory[0] = 0x11;
        expected_memory[1] = 0x22;
        expected_memory[2] = 0x33;
        expected_memory[0x10] = 0x11;
        expected_memory[0x11] = 0x22;
        expected_memory[0x12] = 0x33;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers_cx(0x1, 0x2, 0, 0, 3, 0x100),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{ 0xF3, 0xA4 },
            .expected_state = .{
                .registers = string_registers_cx(0x1, 0x2, 3, 3, 0, 0x102),
                .memory = expected_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "REP and REPE/REPNE string operations (part 2)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x11;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers_cx(0x1, 0x2, 0, 0, 0, 0x100),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{ 0xF3, 0xA4 },
            .expected_state = .{
                .registers = string_registers_cx(0x1, 0x2, 0, 0, 0, 0x102),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
    {
        var initial_memory: [32]u8 = @splat(0);
        var expected_memory: [32]u8 = @splat(0);
        expected_memory[0x10] = 0x34;
        expected_memory[0x11] = 0x12;
        expected_memory[0x12] = 0x34;
        expected_memory[0x13] = 0x12;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers_es_ax_cx(0x2, 0, 0x1234, 2, 0x100),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{ 0xF3, 0xAB },
            .expected_state = .{
                .registers = string_registers_es_ax_cx(0x2, 4, 0x1234, 0, 0x102),
                .memory = expected_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "REP and REPE/REPNE string operations (part 3)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x10;
        initial_memory[1] = 0x20;
        initial_memory[2] = 0x30;
        initial_memory[0x10] = 0x10;
        initial_memory[0x11] = 0x21;
        initial_memory[0x12] = 0x30;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers_cx(0x1, 0x2, 0, 0, 3, 0x100),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{ 0xF3, 0xA6 },
            .expected_state = .{
                .registers = string_registers_cx(0x1, 0x2, 2, 2, 1, 0x102),
                .flags = cpu.flags_reset | cpu.flag_carry |
                    cpu.flag_auxiliary | cpu.flag_sign | cpu.flag_parity,
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "REP and REPE/REPNE string operations (part 4)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x10;
        initial_memory[1] = 0x20;
        initial_memory[0x10] = 0x10;
        initial_memory[0x11] = 0x21;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers_cx(0x1, 0x2, 0, 0, 2, 0x100),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{ 0xF2, 0xA6 },
            .expected_state = .{
                .registers = string_registers_cx(0x1, 0x2, 1, 1, 1, 0x102),
                .flags = cpu.flags_reset | cpu.flag_zero | cpu.flag_parity,
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "REP and REPE/REPNE string operations (part 5)" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0x10] = 0x55;
        initial_memory[0x11] = 0x66;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers_es_ax_cx(0x2, 0, 0x55, 2, 0x100),
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{ 0xF3, 0xAE },
            .expected_state = .{
                .registers = string_registers_es_ax_cx(0x2, 2, 0x55, 0, 0x102),
                .flags = cpu.flags_reset | cpu.flag_carry |
                    cpu.flag_auxiliary | cpu.flag_sign,
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
}

test "string direction flag and segment override" {
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x11;
        initial_memory[2] = 0x22;
        var expected_memory: [32]u8 = @splat(0);
        expected_memory[0] = 0x11;
        expected_memory[2] = 0x22;
        expected_memory[0x14] = 0x22;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers(0x1, 0x2, 2, 4, 0x100),
                .flags = cpu.flags_reset | cpu.flag_direction,
                .memory = initial_memory[0..],
                .memory_offset = 0x0010,
            },
            .opcode_bytes = &.{0xA4},
            .expected_state = .{
                .registers = string_registers(0x1, 0x2, 1, 3, 0x101),
                .flags = cpu.flags_reset | cpu.flag_direction,
                .memory = expected_memory[0..],
                .memory_offset = 0x0010,
            },
        });
    }
    {
        var initial_memory: [32]u8 = @splat(0);
        initial_memory[0] = 0x22;
        initial_memory[0x10] = 0x30;
        var expected_memory = initial_memory;
        expected_memory[0x10] = 0x22;
        try run_vector(.{
            .initial_state = .{
                .registers = string_registers(0x3, 0x2, 0, 0x10, 0x100),
                .memory = initial_memory[0..],
                .memory_offset = 0x0020,
            },
            .opcode_bytes = &.{ 0x26, 0xA4 },
            .expected_state = .{
                .registers = string_registers(0x3, 0x2, 1, 0x11, 0x102),
                .memory = expected_memory[0..],
                .memory_offset = 0x0020,
            },
        });
    }
}

test "REP reports string iteration count" {
    @memset(harness.test_memory[0..], 0);
    harness.test_memory[0x100] = 0xF3; // REP
    harness.test_memory[0x101] = 0xA4; // MOVSB
    harness.test_memory[0x1000] = 0xAA;
    var state = cpu.Cpu.init(harness.test_memory[0..], &harness.test_ports);
    state.registers = .{
        .ds = 0x0100,
        .es = 0x2000,
        .si = 0x0000,
        .di = 0x0000,
        .cx = 0x0003,
        .ip = 0x0100,
    };
    const step = try state.step();
    try std.testing.expectEqual(@as(u32, 3), step.ok.string_iteration_count);
    try std.testing.expectEqual(@as(u16, 0), state.registers.cx);
}
