const cpu = @import("cpu");
const coverage = @import("cpu_test_coverage.zig");
const Vector = coverage.Vector;
const run_vectors = coverage.run_vectors;

const inc_dec_vectors = [_]Vector{
    .{
        .opcode = &.{0x41},
        .initial_registers = .{ .cx = 0x0001, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .cx = 0x0002, .ip = 0x0101 },
        .expected_flags = cpu.flags_reset | cpu.flag_carry,
    },
    .{
        .opcode = &.{0x42},
        .initial_registers = .{ .dx = 0x0001, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .dx = 0x0002, .ip = 0x0101 },
        .expected_flags = cpu.flags_reset | cpu.flag_carry,
    },
    .{
        .opcode = &.{0x43},
        .initial_registers = .{ .bx = 0x0001, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .bx = 0x0002, .ip = 0x0101 },
        .expected_flags = cpu.flags_reset | cpu.flag_carry,
    },
    .{
        .opcode = &.{0x44},
        .initial_registers = .{ .sp = 0x0001, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .sp = 0x0002, .ip = 0x0101 },
        .expected_flags = cpu.flags_reset | cpu.flag_carry,
    },
    .{
        .opcode = &.{0x45},
        .initial_registers = .{ .bp = 0x0001, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .bp = 0x0002, .ip = 0x0101 },
        .expected_flags = cpu.flags_reset | cpu.flag_carry,
    },
    .{
        .opcode = &.{0x46},
        .initial_registers = .{ .si = 0x0001, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .si = 0x0002, .ip = 0x0101 },
        .expected_flags = cpu.flags_reset | cpu.flag_carry,
    },
    .{
        .opcode = &.{0x47},
        .initial_registers = .{ .di = 0x0001, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .di = 0x0002, .ip = 0x0101 },
        .expected_flags = cpu.flags_reset | cpu.flag_carry,
    },
    .{
        .opcode = &.{0x49},
        .initial_registers = .{ .cx = 0x0002, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .cx = 0x0001, .ip = 0x0101 },
        .expected_flags = cpu.flags_reset | cpu.flag_carry,
    },
    .{
        .opcode = &.{0x4A},
        .initial_registers = .{ .dx = 0x0002, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .dx = 0x0001, .ip = 0x0101 },
        .expected_flags = cpu.flags_reset | cpu.flag_carry,
    },
    .{
        .opcode = &.{0x4B},
        .initial_registers = .{ .bx = 0x0002, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .bx = 0x0001, .ip = 0x0101 },
        .expected_flags = cpu.flags_reset | cpu.flag_carry,
    },
    .{
        .opcode = &.{0x4C},
        .initial_registers = .{ .sp = 0x0002, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .sp = 0x0001, .ip = 0x0101 },
        .expected_flags = cpu.flags_reset | cpu.flag_carry,
    },
    .{
        .opcode = &.{0x4D},
        .initial_registers = .{ .bp = 0x0002, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .bp = 0x0001, .ip = 0x0101 },
        .expected_flags = cpu.flags_reset | cpu.flag_carry,
    },
    .{
        .opcode = &.{0x4E},
        .initial_registers = .{ .si = 0x0002, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .si = 0x0001, .ip = 0x0101 },
        .expected_flags = cpu.flags_reset | cpu.flag_carry,
    },
    .{
        .opcode = &.{0x4F},
        .initial_registers = .{ .di = 0x0002, .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .di = 0x0001, .ip = 0x0101 },
        .expected_flags = cpu.flags_reset | cpu.flag_carry,
    },
};

test "opcode coverage: word INC and DEC" {
    try run_vectors(&inc_dec_vectors);
}

const stack_vectors = [_]Vector{
    .{
        .opcode = &.{0x51},
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ss = 0x4000,
            .sp = 0x1000,
            .cx = 0x1111,
        },
        .expected_registers = .{
            .cs = 0x1000,
            .ip = 0x0101,
            .ss = 0x4000,
            .sp = 0x0FFE,
            .cx = 0x1111,
        },
        .expected_memory = &.{ 0x11, 0x11 },
        .expected_memory_offset = 0x40FFE,
    },
    .{
        .opcode = &.{0x52},
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ss = 0x4000,
            .sp = 0x1000,
            .dx = 0x2222,
        },
        .expected_registers = .{
            .cs = 0x1000,
            .ip = 0x0101,
            .ss = 0x4000,
            .sp = 0x0FFE,
            .dx = 0x2222,
        },
        .expected_memory = &.{ 0x22, 0x22 },
        .expected_memory_offset = 0x40FFE,
    },
    .{
        .opcode = &.{0x53},
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ss = 0x4000,
            .sp = 0x1000,
            .bx = 0x3333,
        },
        .expected_registers = .{
            .cs = 0x1000,
            .ip = 0x0101,
            .ss = 0x4000,
            .sp = 0x0FFE,
            .bx = 0x3333,
        },
        .expected_memory = &.{ 0x33, 0x33 },
        .expected_memory_offset = 0x40FFE,
    },
    .{
        .opcode = &.{0x55},
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ss = 0x4000,
            .sp = 0x1000,
            .bp = 0x5555,
        },
        .expected_registers = .{
            .cs = 0x1000,
            .ip = 0x0101,
            .ss = 0x4000,
            .sp = 0x0FFE,
            .bp = 0x5555,
        },
        .expected_memory = &.{ 0x55, 0x55 },
        .expected_memory_offset = 0x40FFE,
    },
    .{
        .opcode = &.{0x56},
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ss = 0x4000,
            .sp = 0x1000,
            .si = 0x6666,
        },
        .expected_registers = .{
            .cs = 0x1000,
            .ip = 0x0101,
            .ss = 0x4000,
            .sp = 0x0FFE,
            .si = 0x6666,
        },
        .expected_memory = &.{ 0x66, 0x66 },
        .expected_memory_offset = 0x40FFE,
    },
    .{
        .opcode = &.{0x57},
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ss = 0x4000,
            .sp = 0x1000,
            .di = 0x7777,
        },
        .expected_registers = .{
            .cs = 0x1000,
            .ip = 0x0101,
            .ss = 0x4000,
            .sp = 0x0FFE,
            .di = 0x7777,
        },
        .expected_memory = &.{ 0x77, 0x77 },
        .expected_memory_offset = 0x40FFE,
    },
    .{
        .opcode = &.{0x58},
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ss = 0x4000,
            .sp = 0x0FFE,
        },
        .initial_memory = &.{ 0x34, 0x12 },
        .initial_memory_offset = 0x40FFE,
        .expected_registers = .{
            .ax = 0x1234,
            .cs = 0x1000,
            .ip = 0x0101,
            .ss = 0x4000,
            .sp = 0x1000,
        },
    },
    .{
        .opcode = &.{0x59},
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ss = 0x4000,
            .sp = 0x0FFE,
        },
        .initial_memory = &.{ 0x34, 0x12 },
        .initial_memory_offset = 0x40FFE,
        .expected_registers = .{
            .cx = 0x1234,
            .cs = 0x1000,
            .ip = 0x0101,
            .ss = 0x4000,
            .sp = 0x1000,
        },
    },
    .{
        .opcode = &.{0x5A},
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ss = 0x4000,
            .sp = 0x0FFE,
        },
        .initial_memory = &.{ 0x34, 0x12 },
        .initial_memory_offset = 0x40FFE,
        .expected_registers = .{
            .dx = 0x1234,
            .cs = 0x1000,
            .ip = 0x0101,
            .ss = 0x4000,
            .sp = 0x1000,
        },
    },
    .{
        .opcode = &.{0x5D},
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ss = 0x4000,
            .sp = 0x0FFE,
        },
        .initial_memory = &.{ 0x34, 0x12 },
        .initial_memory_offset = 0x40FFE,
        .expected_registers = .{
            .bp = 0x1234,
            .cs = 0x1000,
            .ip = 0x0101,
            .ss = 0x4000,
            .sp = 0x1000,
        },
    },
    .{
        .opcode = &.{0x5E},
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ss = 0x4000,
            .sp = 0x0FFE,
        },
        .initial_memory = &.{ 0x34, 0x12 },
        .initial_memory_offset = 0x40FFE,
        .expected_registers = .{
            .si = 0x1234,
            .cs = 0x1000,
            .ip = 0x0101,
            .ss = 0x4000,
            .sp = 0x1000,
        },
    },
    .{
        .opcode = &.{0x5F},
        .initial_registers = .{
            .cs = 0x1000,
            .ip = 0x0100,
            .ss = 0x4000,
            .sp = 0x0FFE,
        },
        .initial_memory = &.{ 0x34, 0x12 },
        .initial_memory_offset = 0x40FFE,
        .expected_registers = .{
            .di = 0x1234,
            .cs = 0x1000,
            .ip = 0x0101,
            .ss = 0x4000,
            .sp = 0x1000,
        },
    },
};

test "opcode coverage: PUSH and POP registers" {
    try run_vectors(&stack_vectors);
}

const jcc_alias_vectors = [_]Vector{
    .{
        .opcode = &.{ 0x61, 0x05 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .ip = 0x0107 },
    },
    .{
        .opcode = &.{ 0x62, 0x05 },
        .initial_registers = .{ .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .ip = 0x0107 },
        .expected_flags = cpu.flags_reset | cpu.flag_carry,
    },
    .{
        .opcode = &.{ 0x63, 0x05 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .ip = 0x0107 },
    },
    .{
        .opcode = &.{ 0x64, 0x05 },
        .initial_registers = .{ .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_zero,
        .expected_registers = .{ .ip = 0x0107 },
        .expected_flags = cpu.flags_reset | cpu.flag_zero,
    },
    .{
        .opcode = &.{ 0x65, 0x05 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .ip = 0x0107 },
    },
    .{
        .opcode = &.{ 0x66, 0x05 },
        .initial_registers = .{ .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_carry,
        .expected_registers = .{ .ip = 0x0107 },
        .expected_flags = cpu.flags_reset | cpu.flag_carry,
    },
    .{
        .opcode = &.{ 0x67, 0x05 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .ip = 0x0107 },
    },
    .{
        .opcode = &.{ 0x68, 0x05 },
        .initial_registers = .{ .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_sign,
        .expected_registers = .{ .ip = 0x0107 },
        .expected_flags = cpu.flags_reset | cpu.flag_sign,
    },
    .{
        .opcode = &.{ 0x69, 0x05 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .ip = 0x0107 },
    },
    .{
        .opcode = &.{ 0x6A, 0x05 },
        .initial_registers = .{ .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_parity,
        .expected_registers = .{ .ip = 0x0107 },
        .expected_flags = cpu.flags_reset | cpu.flag_parity,
    },
    .{
        .opcode = &.{ 0x6B, 0x05 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .ip = 0x0107 },
    },
    .{
        .opcode = &.{ 0x6C, 0x05 },
        .initial_registers = .{ .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_sign,
        .expected_registers = .{ .ip = 0x0107 },
        .expected_flags = cpu.flags_reset | cpu.flag_sign,
    },
    .{
        .opcode = &.{ 0x6D, 0x05 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .ip = 0x0107 },
    },
    .{
        .opcode = &.{ 0x6E, 0x05 },
        .initial_registers = .{ .ip = 0x0100 },
        .initial_flags = cpu.flags_reset | cpu.flag_zero,
        .expected_registers = .{ .ip = 0x0107 },
        .expected_flags = cpu.flags_reset | cpu.flag_zero,
    },
    .{
        .opcode = &.{ 0x6F, 0x05 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .ip = 0x0107 },
    },
    .{
        .opcode = &.{ 0x71, 0x05 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .ip = 0x0107 },
    },
};

test "opcode coverage: undocumented and documented Jcc aliases" {
    try run_vectors(&jcc_alias_vectors);
}

const xchg_vectors = [_]Vector{
    .{
        .opcode = &.{0x91},
        .initial_registers = .{ .ax = 0x1111, .cx = 0x2222, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x2222, .cx = 0x1111, .ip = 0x0101 },
    },
    .{
        .opcode = &.{0x92},
        .initial_registers = .{ .ax = 0x1111, .dx = 0x2222, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x2222, .dx = 0x1111, .ip = 0x0101 },
    },
    .{
        .opcode = &.{0x93},
        .initial_registers = .{ .ax = 0x1111, .bx = 0x2222, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x2222, .bx = 0x1111, .ip = 0x0101 },
    },
    .{
        .opcode = &.{0x94},
        .initial_registers = .{ .ax = 0x1111, .sp = 0x2222, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x2222, .sp = 0x1111, .ip = 0x0101 },
    },
    .{
        .opcode = &.{0x95},
        .initial_registers = .{ .ax = 0x1111, .bp = 0x2222, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x2222, .bp = 0x1111, .ip = 0x0101 },
    },
    .{
        .opcode = &.{0x96},
        .initial_registers = .{ .ax = 0x1111, .si = 0x2222, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x2222, .si = 0x1111, .ip = 0x0101 },
    },
    .{
        .opcode = &.{0x97},
        .initial_registers = .{ .ax = 0x1111, .di = 0x2222, .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x2222, .di = 0x1111, .ip = 0x0101 },
    },
};

test "opcode coverage: XCHG accumulator variants" {
    try run_vectors(&xchg_vectors);
}

const mov_imm_vectors = [_]Vector{
    .{
        .opcode = &.{ 0xB1, 0x42 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .cx = 0x0042, .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0xB2, 0x42 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .dx = 0x0042, .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0xB3, 0x42 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .bx = 0x0042, .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0xB4, 0x42 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .ax = 0x4200, .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0xB5, 0x42 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .cx = 0x4200, .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0xB6, 0x42 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .dx = 0x4200, .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0xB7, 0x42 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .bx = 0x4200, .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0xB9, 0x34, 0x12 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .cx = 0x1234, .ip = 0x0103 },
    },
    .{
        .opcode = &.{ 0xBA, 0x34, 0x12 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .dx = 0x1234, .ip = 0x0103 },
    },
    .{
        .opcode = &.{ 0xBB, 0x34, 0x12 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .bx = 0x1234, .ip = 0x0103 },
    },
    .{
        .opcode = &.{ 0xBC, 0x34, 0x12 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .sp = 0x1234, .ip = 0x0103 },
    },
    .{
        .opcode = &.{ 0xBD, 0x34, 0x12 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .bp = 0x1234, .ip = 0x0103 },
    },
    .{
        .opcode = &.{ 0xBE, 0x34, 0x12 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .si = 0x1234, .ip = 0x0103 },
    },
    .{
        .opcode = &.{ 0xBF, 0x34, 0x12 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .di = 0x1234, .ip = 0x0103 },
    },
};

test "opcode coverage: MOV immediate register variants" {
    try run_vectors(&mov_imm_vectors);
}

const esc_vectors = [_]Vector{
    .{
        .opcode = &.{ 0xD9, 0xC0 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0xDA, 0xC0 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0xDB, 0xC0 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0xDC, 0xC0 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0xDD, 0xC0 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0xDE, 0xC0 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .ip = 0x0102 },
    },
    .{
        .opcode = &.{ 0xDF, 0xC0 },
        .initial_registers = .{ .ip = 0x0100 },
        .expected_registers = .{ .ip = 0x0102 },
    },
};

test "opcode coverage: ESC register forms" {
    try run_vectors(&esc_vectors);
}
