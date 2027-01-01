//! Core 8086 state: registers, flags, memory, port bus, interrupts, and
//! single-step execution. Storage is caller-owned and the core performs no
//! allocation or I/O.

const std = @import("std");

const assert = std.debug.assert;

/// 8086: the address bus has 20 lines, so the flat memory is exactly 1 MiB.
pub const memory_bytes = 1 << 20;

/// 8086: IN and OUT address a 64 KiB I/O space, separate from memory.
pub const port_count = 1 << 16;

/// 8086: a prefetch queue is not observable in this model, but the number of
/// redundant prefixes must still be bounded to keep every loop finite.
pub const prefix_count_max: u8 = 15;

pub const CpuError = error{
    IllegalModRm,
    IllegalOpcode,
    PrefixTooLong,
};

pub const StepKind = enum {
    ok,
    halted,
    interrupt,
};

// Ref: Intel 8086 Family User's Manual (1979), "Interrupt Pointer Table",
// p. 2-25, and "Interrupt Instructions", p. 2-46.
/// 8086: divide error and `AAM 0` trap vector.
pub const interrupt_vector_divide_error: u8 = 0;
/// 8086: single-step trap vector raised when TF is set.
pub const interrupt_vector_single_step: u8 = 1;
/// 8086: non-maskable interrupt vector.
pub const interrupt_vector_nmi: u8 = 2;
/// 8086: `INT3` breakpoint vector.
pub const interrupt_vector_breakpoint: u8 = 3;
/// 8086: `INTO` overflow vector.
pub const interrupt_vector_overflow: u8 = 4;

/// Small deterministic result for the caller to inspect after one step.
///
/// The union tag is the step kind, so data that only makes sense for one
/// outcome (`interrupt_vector`, `fault`) cannot be set on another outcome.
pub const Step = union(StepKind) {
    ok: struct {
        /// Additional string iterations performed by this step (zero otherwise).
        string_iteration_count: u32 = 0,
    },
    halted: struct {
        /// Additional string iterations performed by this step (zero otherwise).
        string_iteration_count: u32 = 0,
    },
    interrupt: struct {
        /// 8086: interrupt vector number (0-255), indexing the IVT at
        /// `interrupt_vector * 4`.
        interrupt_vector: u8,
        /// True for a fault such as divide error, false for INT, trap, or NMI.
        fault: bool = false,
        /// Additional string iterations performed by this step (zero otherwise).
        string_iteration_count: u32 = 0,
    },
};

// 8086: general registers and their conventional roles.
// Ref: Intel 8086 Family User's Manual (1979), "General Registers", p. 2-6;
// iAPX 86/88 Programmer's Reference (1983), section 3.3, p. 3-3.
pub const Registers = struct {
    /// Accumulator; arithmetic, logic, I/O, string, and BCD instructions use
    /// AL or AX implicitly.
    ax: u16 = 0,
    /// Base register; can hold a base address for memory operands and the
    /// translation table address for XLAT.
    bx: u16 = 0,
    /// Count register; LOOP and REP use CX, and CL holds variable shift and
    /// rotate counts.
    cx: u16 = 0,
    /// Data register; pairs with AX for word multiply and divide, and holds
    /// an indirect IN/OUT port address in DX.
    dx: u16 = 0,
    /// Source index; source offset for string operations at DS:SI.
    si: u16 = 0,
    /// Destination index; destination offset for string operations at ES:DI.
    di: u16 = 0,
    /// Base pointer; memory references involving BP default to SS.
    bp: u16 = 0,
    /// Stack pointer; top of stack offset at SS:SP.
    sp: u16 = 0,
    /// Instruction pointer; offset of the next instruction at CS:IP.
    ip: u16 = 0,
    /// Code segment; selects the memory segment for instruction fetch.
    cs: u16 = 0,
    /// Data segment; default segment for most data references.
    ds: u16 = 0,
    /// Extra segment; destination segment for string operations.
    es: u16 = 0,
    /// Stack segment; segment for stack and BP-relative accesses.
    ss: u16 = 0,
};

// Ref: Intel 8086 Family User's Manual (1979), "Flags", p. 2-7;
// iAPX 86/88 Programmer's Reference (1983), section 3.3, p. 3-3.
// 8086: FLAGS bit positions, bit 15 on the left.
//
//   15 14 13 12 11 10  9  8  7  6  5  4  3  2  1  0
//  ┌──┬──┬──┬──┬──┬──┬──┬──┬──┬──┬──┬──┬──┬──┬──┬──┐
//  │ 1│ 1│ 1│ 1│OF│DF│IF│TF│SF│ZF│ 0│AF│ 0│PF│ 1│CF│
//  └──┴──┴──┴──┴──┴──┴──┴──┴──┴──┴──┴──┴──┴──┴──┴──┘
//
// Bits 1 and 12-15 read as 1; bits 3 and 5 are not implemented and read as 0.
pub const flag_carry: u16 = 1 << 0;
pub const flag_parity: u16 = 1 << 2;
pub const flag_auxiliary: u16 = 1 << 4;
pub const flag_zero: u16 = 1 << 6;
pub const flag_sign: u16 = 1 << 7;
pub const flag_trap: u16 = 1 << 8;
pub const flag_interrupt: u16 = 1 << 9;
pub const flag_direction: u16 = 1 << 10;
pub const flag_overflow: u16 = 1 << 11;

/// Bits software can write through POPF, SAHF and arithmetic.
pub const flags_writable: u16 = flag_carry |
    flag_parity |
    flag_auxiliary |
    flag_zero |
    flag_sign |
    flag_trap |
    flag_interrupt |
    flag_direction |
    flag_overflow;

/// Bit 1 is always one and bits 12-15 read as one.
pub const flags_fixed: u16 = 0xF002;

/// Reset leaves IF, TF and the arithmetic flags clear.
pub const flags_reset: u16 = flags_fixed;

// Ref: Intel 8086 Family User's Manual (1979), "Input/Output Space",
// p. 2-16; iAPX 86/88 Programmer's Reference (1983), section 3.5, p. 3-14.
/// 8086: caller-owned 64 KiB I/O space. The CPU stores a pointer to it so
/// that creating a Cpu does not copy the port bus.
pub const PortBus = struct {
    bytes: [port_count]u8 = @splat(0),

    pub fn clear(self: *PortBus) void {
        @memset(self.bytes[0..], 0);
    }

    pub fn read8(self: *const PortBus, port: u16) u8 {
        return self.bytes[@as(usize, port)];
    }

    pub fn write8(self: *PortBus, port: u16, value: u8) void {
        self.bytes[@as(usize, port)] = value;
    }

    pub fn read16(self: *const PortBus, port: u16) u16 {
        const low = self.read8(port);
        const high = self.read8(port +% 1);
        return @as(u16, low) | (@as(u16, high) << 8);
    }

    pub fn write16(self: *PortBus, port: u16, value: u16) void {
        self.write8(port, @truncate(value));
        self.write8(port +% 1, @truncate(value >> 8));
    }
};

pub const Cpu = struct {
    registers: Registers = .{},
    flags: u16 = flags_reset,
    memory: []u8,
    ports: *PortBus,
    halted: bool = false,
    nmi_pending: bool = false,

    /// The caller owns the 1 MiB memory slice and the 64 KiB port bus.
    /// No CPU operation allocates.
    pub fn init(memory: []u8, ports: *PortBus) Cpu {
        assert(memory.len == memory_bytes);
        var cpu_state: Cpu = .{
            .memory = memory,
            .ports = ports,
        };
        cpu_state.reset();
        return cpu_state;
    }

    pub fn reset(self: *Cpu) void {
        assert(self.memory.len == memory_bytes);
        self.registers = .{};
        self.flags = flags_reset;
        self.ports.clear();
        self.halted = false;
        self.nmi_pending = false;
        self.assert_invariants();
    }

    pub fn assert_invariants(self: *const Cpu) void {
        assert(self.memory.len == memory_bytes);
        assert((self.flags & flags_fixed) == flags_fixed);
        assert((self.flags & ~(flags_writable | flags_fixed)) == 0);
    }

    pub fn request_nmi(self: *Cpu) void {
        self.nmi_pending = true;
    }

    pub fn flag_get(self: *const Cpu, flag: u16) bool {
        assert(flag != 0);
        assert((flag & (flag - 1)) == 0);
        assert((flag & (flags_writable | flags_fixed)) == flag);
        return (self.flags & flag) != 0;
    }

    pub fn flag_set(self: *Cpu, flag: u16, value: bool) void {
        assert(flag != 0);
        assert((flag & (flag - 1)) == 0);
        assert((flag & flags_writable) == flag);
        if (value) {
            self.flags |= flag;
        } else {
            self.flags &= ~flag;
        }
        self.assert_invariants();
    }

    pub fn flags_set(self: *Cpu, value: u16) void {
        // 8086: the reserved bits cannot be changed by POPF, IRET or SAHF.
        self.flags = (value & flags_writable) | flags_fixed;
        self.assert_invariants();
    }

    pub fn flags_get(self: *const Cpu) u16 {
        return self.flags;
    }

    // Ref: Intel 8086 Family User's Manual (1979), "Segmentation", p. 2-10,
    // and "Physical Address Generation", p. 2-11; iAPX 86/88 Programmer's
    // Reference (1983), section 3.4, p. 3-6.
    pub fn physical_address(segment: u16, offset: u16) u32 {
        // 8086: the adder wraps at 20 bits and the segment part does not
        // receive a carry from a wrapped 16-bit offset.
        const physical = (@as(u32, segment) << 4) + @as(u32, offset);
        return physical & 0xFFFFF;
    }

    pub fn read_memory8(self: *const Cpu, segment: u16, offset: u16) u8 {
        const address = physical_address(segment, offset);
        const index: usize = @intCast(address);
        assert(index < self.memory.len);
        return self.memory[index];
    }

    pub fn write_memory8(
        self: *Cpu,
        segment: u16,
        offset: u16,
        value: u8,
    ) void {
        const address = physical_address(segment, offset);
        const index: usize = @intCast(address);
        assert(index < self.memory.len);
        self.memory[index] = value;
    }

    // Ref: Intel 8086 Family User's Manual (1979), "Segmentation", p. 2-10.
    pub fn read_memory16(self: *const Cpu, segment: u16, offset: u16) u16 {
        // 8086: a word straddling offset 0xFFFF wraps to offset 0x0000
        // inside the same segment before the segment is added again.
        const low = self.read_memory8(segment, offset);
        const high = self.read_memory8(segment, offset +% 1);
        return @as(u16, low) | (@as(u16, high) << 8);
    }

    pub fn write_memory16(
        self: *Cpu,
        segment: u16,
        offset: u16,
        value: u16,
    ) void {
        self.write_memory8(segment, offset, @truncate(value));
        self.write_memory8(segment, offset +% 1, @truncate(value >> 8));
    }

    pub fn fetch8(self: *Cpu) u8 {
        const value = self.read_memory8(self.registers.cs, self.registers.ip);
        self.registers.ip +%= 1;
        return value;
    }

    pub fn fetch16(self: *Cpu) u16 {
        const low = self.fetch8();
        const high = self.fetch8();
        return @as(u16, low) | (@as(u16, high) << 8);
    }

    // Ref: Intel 8086 Family User's Manual (1979), "Stack Implementation",
    // p. 2-14.
    pub fn push16(self: *Cpu, value: u16) void {
        // 8086: SP is decremented before the write; the decrement wraps at
        // 16 bits, so SP=0 writes to SS:FFFE.
        self.registers.sp -%= 2;
        self.write_memory16(self.registers.ss, self.registers.sp, value);
    }

    pub fn pop16(self: *Cpu) u16 {
        const value = self.read_memory16(self.registers.ss, self.registers.sp);
        self.registers.sp +%= 2;
        return value;
    }

    // Ref: Intel 8086 Family User's Manual (1979), "Interrupt Pointer Table",
    // p. 2-25, and "Interrupt Procedures", p. 2-26.
    pub fn trigger_interrupt(self: *Cpu, interrupt_vector: u8) void {
        // 8086: an interrupt pushes FLAGS, CS and IP, clears IF and TF, then
        // loads the 16-bit IP and CS fields from interrupt_vector*4 in the
        // IVT.
        //
        // Stack after the pushes (top is the lowest address):
        //
        //   SP ──► IP
        //          CS
        //          FLAGS
        const interrupt_vector_offset: u16 = @as(u16, interrupt_vector) * 4;
        self.push16(self.flags_get());
        self.flag_set(flag_interrupt, false);
        self.flag_set(flag_trap, false);
        self.push16(self.registers.cs);
        self.push16(self.registers.ip);
        self.registers.ip = self.read_memory16(0, interrupt_vector_offset);
        self.registers.cs = self.read_memory16(0, interrupt_vector_offset + 2);
    }

    pub fn get_register8(self: *const Cpu, index: u3) u8 {
        return switch (index) {
            0 => @truncate(self.registers.ax),
            1 => @truncate(self.registers.cx),
            2 => @truncate(self.registers.dx),
            3 => @truncate(self.registers.bx),
            4 => @truncate(self.registers.ax >> 8),
            5 => @truncate(self.registers.cx >> 8),
            6 => @truncate(self.registers.dx >> 8),
            7 => @truncate(self.registers.bx >> 8),
        };
    }

    pub fn set_register8(self: *Cpu, index: u3, value: u8) void {
        switch (index) {
            0 => self.registers.ax = (self.registers.ax & 0xFF00) | value,
            1 => self.registers.cx = (self.registers.cx & 0xFF00) | value,
            2 => self.registers.dx = (self.registers.dx & 0xFF00) | value,
            3 => self.registers.bx = (self.registers.bx & 0xFF00) | value,
            4 => self.registers.ax = (self.registers.ax & 0x00FF) |
                (@as(u16, value) << 8),
            5 => self.registers.cx = (self.registers.cx & 0x00FF) |
                (@as(u16, value) << 8),
            6 => self.registers.dx = (self.registers.dx & 0x00FF) |
                (@as(u16, value) << 8),
            7 => self.registers.bx = (self.registers.bx & 0x00FF) |
                (@as(u16, value) << 8),
        }
    }

    pub fn get_register16(self: *const Cpu, index: u3) u16 {
        return switch (index) {
            0 => self.registers.ax,
            1 => self.registers.cx,
            2 => self.registers.dx,
            3 => self.registers.bx,
            4 => self.registers.sp,
            5 => self.registers.bp,
            6 => self.registers.si,
            7 => self.registers.di,
        };
    }

    pub fn set_register16(self: *Cpu, index: u3, value: u16) void {
        switch (index) {
            0 => self.registers.ax = value,
            1 => self.registers.cx = value,
            2 => self.registers.dx = value,
            3 => self.registers.bx = value,
            4 => self.registers.sp = value,
            5 => self.registers.bp = value,
            6 => self.registers.si = value,
            7 => self.registers.di = value,
        }
    }

    pub fn get_segment(self: *const Cpu, index: u3) u16 {
        return switch (index) {
            0 => self.registers.es,
            1 => self.registers.cs,
            2 => self.registers.ss,
            3 => self.registers.ds,
            4...7 => 0,
        };
    }

    pub fn set_segment(self: *Cpu, index: u3, value: u16) bool {
        switch (index) {
            0 => self.registers.es = value,
            1 => self.registers.cs = value,
            2 => self.registers.ss = value,
            3 => self.registers.ds = value,
            4...7 => return false,
        }
        return true;
    }

    /// Execute exactly one instruction, or service a pending NMI.
    // Step pipeline:
    //
    //   NMI pending? ──────► vector 2
    //   halted? ───────────► .halted
    //   save IP, sample TF
    //        │
    //        └─► decode + execute
    //                 ├─ interrupt/fault ──► return without another trap
    //                 └─ TF set? ──────────► vector 1, else .ok
    //
    // Ref: Intel 8086 Family User's Manual (1979), "Single-Step (Trap)
    // Interrupt", p. 2-28, and "Processor Halt", p. 2-29.
    pub fn step(self: *Cpu) CpuError!Step {
        self.assert_invariants();

        if (self.nmi_pending) {
            // 8086: NMI is edge-triggered, ignores IF, and wakes HLT.
            self.nmi_pending = false;
            self.halted = false;
            self.trigger_interrupt(interrupt_vector_nmi);
            self.assert_invariants();
            return .{ .interrupt = .{
                .interrupt_vector = interrupt_vector_nmi,
            } };
        }

        if (self.halted) {
            return .{ .halted = .{} };
        }

        const start_ip = self.registers.ip;
        const trap_before = self.flag_get(flag_trap);

        const outcome = self.decode_and_execute() catch |err| {
            // Decode errors happen before any architectural write.
            self.registers.ip = start_ip;
            self.assert_invariants();
            return err;
        };

        switch (outcome) {
            .interrupt => {
                self.assert_invariants();
                return outcome;
            },
            .halted => |halted| {
                if (trap_before) {
                    // A single-step trap is an interrupt and therefore
                    // resumes execution instead of leaving the CPU stopped.
                    self.halted = false;
                    self.trigger_interrupt(interrupt_vector_single_step);
                    self.assert_invariants();
                    return .{ .interrupt = .{
                        .interrupt_vector = interrupt_vector_single_step,
                        .string_iteration_count = halted.string_iteration_count,
                    } };
                }
                self.assert_invariants();
                return outcome;
            },
            .ok => |ok| {
                if (trap_before) {
                    // 8086: TF is sampled before the instruction, so POPF or
                    // IRET clearing it still traps after that instruction.
                    self.trigger_interrupt(interrupt_vector_single_step);
                    self.assert_invariants();
                    return .{ .interrupt = .{
                        .interrupt_vector = interrupt_vector_single_step,
                        .string_iteration_count = ok.string_iteration_count,
                    } };
                }
                self.assert_invariants();
                return outcome;
            },
        }
    }

    fn decode_and_execute(self: *Cpu) CpuError!Step {
        return @import("execute.zig").execute(self);
    }
};

comptime {
    assert(@sizeOf(Cpu) <= 128);
    assert(@sizeOf(PortBus) == port_count);
}

test "physical address wraps at twenty bits" {
    try std.testing.expectEqual(@as(u32, 0x00000), Cpu.physical_address(0xFFFF, 0x0010));
    try std.testing.expectEqual(@as(u32, 0xFFFF0), Cpu.physical_address(0xFFFF, 0x0000));
    try std.testing.expectEqual(@as(u32, 0x1F000), Cpu.physical_address(0x1000, 0xF000));
}

const harness = @import("test_harness.zig");
const run_vector = harness.run_vector;
const TestState = harness.TestState;
const TestVector = harness.TestVector;
const PortPatch = harness.PortPatch;

test "NMI wakes HLT and HLT is idempotent" {
    @memset(harness.test_memory[0..], 0);
    harness.test_memory[0x0008] = 0x00;
    harness.test_memory[0x0009] = 0x20;
    harness.test_memory[0x000A] = 0x00;
    harness.test_memory[0x000B] = 0x30;
    harness.test_memory[0x0100] = 0xF4;

    var state = Cpu.init(harness.test_memory[0..], &harness.test_ports);
    state.registers.ip = 0x0100;
    state.registers.ss = 0x4000;
    state.registers.sp = 0x1000;

    const halt_step = try state.step();
    try std.testing.expectEqual(StepKind.halted, std.meta.activeTag(halt_step));
    const halted_again = try state.step();
    try std.testing.expectEqual(StepKind.halted, std.meta.activeTag(halted_again));

    state.request_nmi();
    const nmi_step = try state.step();
    try std.testing.expectEqual(StepKind.interrupt, std.meta.activeTag(nmi_step));
    try std.testing.expectEqual(
        interrupt_vector_nmi,
        nmi_step.interrupt.interrupt_vector,
    );
    try std.testing.expect(!state.halted);
    try std.testing.expectEqual(@as(u16, 0x2000), state.registers.ip);
    try std.testing.expectEqual(@as(u16, 0x3000), state.registers.cs);
}
