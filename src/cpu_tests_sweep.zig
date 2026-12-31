const std = @import("std");

const cpu = @import("cpu");
const harness = @import("cpu_test_harness.zig");
const run_vector = harness.run_vector;
const TestState = harness.TestState;
const TestVector = harness.TestVector;
const PortPatch = harness.PortPatch;

test "opcode sweep decodes all 256 bytes without error" {
    // The original 8086 has no illegal-instruction exception: the aliases
    // 60-6F, C0/C1, C8/C9 and F1 are all defined by the hardware.
    // This sweep is a decode-safety check; per-opcode results and flags are
    // asserted by the dedicated vectors in the other cpu_tests_* modules.
    var raw_opcode: u16 = 0;
    while (raw_opcode <= 0xFF) : (raw_opcode += 1) {
        const opcode: u8 = @intCast(raw_opcode);
        @memset(harness.test_memory[0..], 0);
        harness.test_memory[0] = opcode;
        var state = cpu.Cpu.init(harness.test_memory[0..], &harness.test_ports);
        state.registers.sp = 0x1000;

        const result = state.step();
        _ = result catch |err| {
            std.debug.print(
                "opcode 0x{x:02} returned {s}\n",
                .{ opcode, @errorName(err) },
            );
            return err;
        };
    }
}

test "known answer sums one through ten and stores bytes" {
    @memset(harness.test_memory[0..], 0);
    const program = [_]u8{
        0xB9, 0x0A, 0x00, // MOV CX, 10
        0x31, 0xC0, // XOR AX, AX
        0x01, 0xC8, // ADD AX, CX
        0xE2, 0xFC, // LOOP 0005h
        0x89, 0x06, 0x00, 0x20, // MOV [2000h], AX
        0xA2, 0x02, 0x20, // MOV [2002h], AL
        0x88, 0x26, 0x03, 0x20, // MOV [2003h], AH
        0xF4, // HLT
    };
    const program_address = cpu.Cpu.physical_address(0x1000, 0);
    const program_index: usize = @intCast(program_address);
    @memcpy(harness.test_memory[program_index..][0..program.len], program[0..]);

    var state = cpu.Cpu.init(harness.test_memory[0..], &harness.test_ports);
    state.registers.cs = 0x1000;
    state.registers.ip = 0x0000;
    state.registers.sp = 0x1000;

    var step_count: u32 = 0;
    while (step_count < 100) : (step_count += 1) {
        const step = try state.step();
        if (step.kind == .halted) {
            break;
        }
        try std.testing.expectEqual(cpu.StepKind.ok, step.kind);
    }
    try std.testing.expect(step_count < 100);
    try std.testing.expectEqual(@as(u16, 0x0037), state.registers.ax);
    try std.testing.expectEqual(@as(u16, 0x0000), state.registers.cx);
    try std.testing.expectEqual(@as(u16, 0x0015), state.registers.ip);
    try std.testing.expectEqualSlices(
        u8,
        &.{ 0x37, 0x00, 0x37, 0x00 },
        harness.test_memory[0x2000..0x2004],
    );
}
