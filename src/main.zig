//! Monitor executable: loads a program, installs the INT 10h handler, runs
//! the CPU, and prints bytes written to port 00E9h. This is the only module
//! that allocates or performs host I/O.

const std = @import("std");

const cpu = @import("cpu.zig");

const handler_offset: u16 = 0x0400;
const handler_segment: u16 = 0x0000;
const program_segment: u16 = 0x1000;
const program_offset: u16 = 0x0000;
const stack_segment: u16 = 0x0000;
const stack_pointer: u16 = 0xFFFE;
const output_port: u16 = 0x00E9;
const step_count_max: u32 = 10_000_000;
const string_iteration_count_max: u64 = 100_000_000;
const output_byte_max: u64 = 1_000_000;

/// 8086: INT 10h teletype, AH=0Eh.
///
/// The handler compares AH with 0Eh, sends AL to the z8086 output port,
/// and returns with IRET. IRET is what makes the 8086 restore FLAGS, CS and
/// IP atomically after an interrupt.
const handler_bytes = [_]u8{
    0x80, 0xFC, 0x0E, // CMP AH, 0Eh
    0x75, 0x02, // JNE +2 (to IRET)
    0xE6, 0xE9, // OUT 0E9h, AL
    0xCF, // IRET
};

const demo_message = "Hello from the Intel 8086!\n";

pub fn main(init: std.process.Init) !void {
    const allocator = init.gpa;
    const memory = try allocator.alloc(u8, cpu.memory_bytes);
    defer allocator.free(memory);
    @memset(memory, 0);

    const args = try init.minimal.args.toSlice(init.arena.allocator());
    if (args.len > 2) {
        std.debug.print("usage: z8086 [program.bin]\n", .{});
        return error.TooManyArguments;
    }

    install_handler(memory);
    if (args.len == 2) {
        try load_program(init, memory, args[1]);
    } else {
        load_demo_program(memory);
    }

    var ports: cpu.PortBus = .{};
    var state = cpu.Cpu.init(memory, &ports);
    state.registers.cs = program_segment;
    state.registers.ip = program_offset;
    state.registers.ss = stack_segment;
    state.registers.sp = stack_pointer;

    var step_count: u32 = 0;
    var string_iteration_count: u64 = 0;
    var output_byte_count: u64 = 0;
    while (step_count < step_count_max) : (step_count += 1) {
        const step = state.step() catch |err| {
            std.debug.print(
                "z8086: CPU stopped at {x:04}:{x:04}: {s}\n",
                .{ state.registers.cs, state.registers.ip, @errorName(err) },
            );
            return err;
        };
        string_iteration_count += @as(u64, step_string_iteration_count(step));
        flush_output(init, &state, &output_byte_count) catch |err| {
            if (err == error.OutputLimitReached) {
                std.debug.print("z8086: output limit reached\n", .{});
            }
            return err;
        };
        if (string_iteration_count > string_iteration_count_max) {
            std.debug.print("z8086: string iteration limit reached\n", .{});
            return error.StringIterationLimitReached;
        }
        switch (step) {
            .ok => {},
            .halted => return,
            .interrupt => |interrupt| {
                if (interrupt.fault) {
                    std.debug.print(
                        "z8086: divide error at {x:04}:{x:04}\n",
                        .{ state.registers.cs, state.registers.ip },
                    );
                    return error.DivideError;
                }
            },
        }
    }
    std.debug.print("z8086: step limit reached\n", .{});
    return error.StepLimitReached;
}

fn step_string_iteration_count(step: cpu.Step) u32 {
    return switch (step) {
        .ok => |ok| ok.string_iteration_count,
        .halted => |halted| halted.string_iteration_count,
        .interrupt => |interrupt| interrupt.string_iteration_count,
    };
}

// Ref: Intel 8086 Family User's Manual (1979), "Interrupt Pointer Table",
// p. 2-25, and "Interrupt Procedures", p. 2-26.
fn install_handler(memory: []u8) void {
    const handler_physical = cpu.Cpu.physical_address(
        handler_segment,
        handler_offset,
    );
    const handler_address: usize = @intCast(handler_physical);
    @memcpy(
        memory[handler_address..][0..handler_bytes.len],
        handler_bytes[0..],
    );

    // 8086: interrupt vector 10h occupies bytes 00040h..00043h, little-endian.
    const interrupt_vector_physical = cpu.Cpu.physical_address(0, 0x0010 * 4);
    const interrupt_vector_address: usize = @intCast(interrupt_vector_physical);
    memory[interrupt_vector_address] = @truncate(handler_offset);
    memory[interrupt_vector_address + 1] = @truncate(handler_offset >> 8);
    memory[interrupt_vector_address + 2] = @truncate(handler_segment);
    memory[interrupt_vector_address + 3] = @truncate(handler_segment >> 8);
    assert_handler_bytes(memory);
}

fn assert_handler_bytes(memory: []const u8) void {
    const handler_physical = cpu.Cpu.physical_address(
        handler_segment,
        handler_offset,
    );
    const handler_address: usize = @intCast(handler_physical);
    std.debug.assert(memory[handler_address + 3] == 0x75);
    std.debug.assert(memory[handler_address + 7] == 0xCF);
}

fn load_demo_program(memory: []u8) void {
    var address: usize = @intCast(cpu.Cpu.physical_address(
        program_segment,
        program_offset,
    ));
    for (demo_message) |character| {
        memory[address] = 0xB4; // MOV AH, 0Eh
        memory[address + 1] = 0x0E;
        memory[address + 2] = 0xB0; // MOV AL, character
        memory[address + 3] = character;
        memory[address + 4] = 0xCD; // INT 10h
        memory[address + 5] = 0x10;
        address += 6;
    }
    memory[address] = 0xF4; // HLT
}

fn load_program(init: std.process.Init, memory: []u8, path: []const u8) !void {
    const program_physical = cpu.Cpu.physical_address(
        program_segment,
        program_offset,
    );
    const program_address: usize = @intCast(program_physical);
    const program_bytes = try std.Io.Dir.cwd().readFileAlloc(
        init.io,
        path,
        init.gpa,
        .limited(memory.len - program_address),
    );
    defer init.gpa.free(program_bytes);
    @memcpy(memory[program_address..][0..program_bytes.len], program_bytes);
}

fn flush_output(
    init: std.process.Init,
    state: *cpu.Cpu,
    output_byte_count: *u64,
) !void {
    const output = state.ports.read8(output_port);
    if (output == 0) {
        return;
    }
    var buffer: [4]u8 = undefined;
    const encoded = encode_output(output, &buffer);
    const encoded_len: u64 = @intCast(encoded.len);
    if (output_byte_count.* + encoded_len > output_byte_max) {
        return error.OutputLimitReached;
    }
    state.ports.write8(output_port, 0);
    try std.Io.File.writeStreamingAll(
        std.Io.File.stdout(),
        init.io,
        encoded,
    );
    output_byte_count.* += encoded_len;
}

fn encode_output(byte: u8, buffer: *[4]u8) []const u8 {
    if (byte == '\n' or byte == '\t' or (byte >= 0x20 and byte <= 0x7E)) {
        buffer[0] = byte;
        return buffer[0..1];
    }
    buffer[0] = '\\';
    buffer[1] = 'x';
    buffer[2] = hex_digit(byte >> 4);
    buffer[3] = hex_digit(byte & 0x0F);
    return buffer[0..4];
}

fn hex_digit(value: u8) u8 {
    if (value < 10) {
        return '0' + value;
    }
    return 'a' + (value - 10);
}

test "output encoding escapes terminal control bytes" {
    var control: [4]u8 = undefined;
    try std.testing.expectEqualSlices(
        u8,
        "\\x1b",
        encode_output(0x1B, &control),
    );
    var printable: [4]u8 = undefined;
    try std.testing.expectEqualSlices(
        u8,
        "A",
        encode_output('A', &printable),
    );
    var newline: [4]u8 = undefined;
    try std.testing.expectEqualSlices(
        u8,
        "\n",
        encode_output('\n', &newline),
    );
}

test "demo program prints through the INT 10h handler" {
    const memory = try std.testing.allocator.alloc(u8, cpu.memory_bytes);
    defer std.testing.allocator.free(memory);
    @memset(memory, 0);
    install_handler(memory);
    load_demo_program(memory);

    var ports: cpu.PortBus = .{};
    var state = cpu.Cpu.init(memory, &ports);
    state.registers.cs = program_segment;
    state.registers.ip = program_offset;
    state.registers.ss = stack_segment;
    state.registers.sp = stack_pointer;

    var output: [demo_message.len]u8 = undefined;
    var output_len: usize = 0;
    var step_count: u32 = 0;
    while (step_count < 1000) : (step_count += 1) {
        const step = try state.step();
        const value = state.ports.read8(output_port);
        if (value != 0) {
            state.ports.write8(output_port, 0);
            try std.testing.expect(output_len < output.len);
            output[output_len] = value;
            output_len += 1;
        }
        switch (step) {
            .ok => {},
            .halted => break,
            .interrupt => {},
        }
    }
    try std.testing.expectEqual(@as(usize, demo_message.len), output_len);
    try std.testing.expectEqualSlices(u8, demo_message, output[0..output_len]);
}
