const cpu = @import("cpu");
const harness = @import("cpu_test_harness.zig");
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
