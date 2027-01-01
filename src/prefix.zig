//! Bounded prefix decoding for segment overrides, REP/REPNE, and LOCK.
//! At most 15 prefixes are accepted before the opcode byte.

const std = @import("std");

const assert = std.debug.assert;
const cpu = @import("cpu.zig");
const operand = @import("operand.zig");
const Cpu = cpu.Cpu;
const CpuError = cpu.CpuError;
const Prefix = operand.Prefix;

pub const DecodedOpcode = struct {
    opcode: u8,
    prefix: Prefix,
};

// Ref: Intel 8086 Family User's Manual (1979), "Instruction Set Reference
// Information", p. 2-48; iAPX 86/88 Hardware Reference (1985), Table 1-22,
// p. 1-46.
pub fn fetch_prefixes(cpu_state: *Cpu) CpuError!DecodedOpcode {
    assert(cpu_state.memory.len == cpu.memory_bytes);
    var prefix = Prefix{};
    var prefix_count: u8 = 0;

    // Prefix loop:
    //
    //   read byte
    //     ├─ segment override -> remember -> continue
    //     ├─ F0/F1 -> no-op -> continue
    //     ├─ F2/F3 -> replace repeat mode -> continue
    //     └─ anything else -> opcode, stop
    //
    // The loop is bounded to prefix_count_max; the next byte after the bound
    // is an error rather than an opcode.
    while (prefix_count <= cpu.prefix_count_max) {
        const byte = cpu_state.fetch8();
        switch (byte) {
            0x26 => prefix.segment_override = cpu_state.registers.es,
            0x2E => prefix.segment_override = cpu_state.registers.cs,
            0x36 => prefix.segment_override = cpu_state.registers.ss,
            0x3E => prefix.segment_override = cpu_state.registers.ds,
            // Ref: Intel 8086 Family User's Manual (1979), "Bus Lock",
            // p. 2-17, and "Escape", p. 2-19.
            // 8086: LOCK is an external bus request. This core has no bus
            // arbiter, so the prefix is consumed as a documented no-op.
            // 0xF1 is an undocumented duplicate LOCK prefix on the 8086.
            0xF0, 0xF1 => {},
            // 8086: F2 and F3 are REPNE and REP. The last one wins.
            0xF2 => prefix.repeat = .rep_ne,
            0xF3 => prefix.repeat = .rep,
            else => return .{ .opcode = byte, .prefix = prefix },
        }

        if (prefix_count == cpu.prefix_count_max) {
            return error.PrefixTooLong;
        }
        prefix_count += 1;
    }
    return error.PrefixTooLong;
}

const harness = @import("test_harness.zig");
const run_vector = harness.run_vector;
const TestState = harness.TestState;
const TestVector = harness.TestVector;
const PortPatch = harness.PortPatch;

test "prefix bound returns PrefixTooLong" {
    @memset(harness.test_memory[0..], 0);
    for (0..16) |index| {
        harness.test_memory[index] = 0x26;
    }
    harness.test_memory[16] = 0x90;
    var state = cpu.Cpu.init(harness.test_memory[0..], &harness.test_ports);
    try std.testing.expectError(error.PrefixTooLong, state.step());
    try std.testing.expectEqual(@as(u16, 0), state.registers.ip);
}
