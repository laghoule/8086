# 01 — CPU state

## Goal

You should be able to list the architectural state of this emulator, explain
which parts are caller-owned, and read a `Step` result without guessing what
its fields mean.

## The programmer's model

An 8086 program sees 16-bit registers, flags, segmented memory, and a port
bus. In this project the main state lives in `Cpu` in `src/cpu.zig`:

```zig
pub const Cpu = struct {
    registers: Registers = .{},
    flags: u16 = flags_reset,
    memory: []u8,
    ports: *PortBus,
    halted: bool = false,
    nmi_pending: bool = false,
};
```

The fields have different owners and lifetimes:

| Field | Meaning |
| --- | --- |
| `registers` | The 8086 general, pointer, index, instruction, and segment registers |
| `flags` | The 16-bit FLAGS image, including reserved bits that read as one |
| `memory` | A caller-owned slice of exactly `memory_bytes` bytes |
| `ports` | A pointer to a caller-owned 64 KiB `PortBus` |
| `halted` | Set by `HLT`; cleared by reset or a pending NMI |
| `nmi_pending` | Edge-triggered Non-Maskable Interrupt request |

`memory_bytes` is `1 << 20` (1 MiB) and `port_count` is `1 << 16` (64 KiB).
`Cpu` stores only the memory slice and a pointer to the port bus, so creating
a `Cpu` does not copy either buffer.

## Registers

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf), "General Registers", p. 2-6;
> [1983 reference](../references/Intel_8086_8088_Programmers_Reference_1983.pdf),
> section 3.3, p. 3-3.

`Registers` is a set of thirteen `u16` fields:

```text
ax bx cx dx     general registers
si di bp sp     source, destination, base pointer, stack pointer
ip cs ds es ss  instruction pointer and four segment registers
```

The 8086 is a 16-bit processor. Byte operations such as `AL`, `AH`, `CL`,
or `DH` select one half of a 16-bit register; the classification is done by
operand helpers rather than by separate storage fields.

## Flags

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf), "Flags", p. 2-7;
> [1983 reference](../references/Intel_8086_8088_Programmers_Reference_1983.pdf),
> section 3.3, p. 3-3.

The FLAGS register is stored as a `u16`. The implemented flag bits are:

| Bit | Name | Meaning |
| ---: | --- | --- |
| 0 | CF | Carry |
| 2 | PF | Parity of the low byte |
| 4 | AF | Auxiliary carry (low nibble) |
| 6 | ZF | Zero result |
| 7 | SF | Sign |
| 8 | TF | Single-step trap |
| 9 | IF | Interrupt enable |
| 10 | DF | String direction |
| 11 | OF | Overflow |

On the 8086, bit 1 and bits 12–15 always read as one. Bits 3 and 5 are not
implemented. `flags_fixed` represents those fixed bits, and `flags_reset`
equals `flags_fixed` (`F002h`). The helper `flags_set` always rebuilds the
canonical flag image, even after `POPF` or `IRET`.

## Reset

`Cpu.init(memory, ports)` checks that memory has the required size, stores
both caller-owned objects, and calls `reset`.

`reset` clears:

- all general and segment registers;
- `flags` back to `flags_reset`;
- the port bus;
- `halted` and `nmi_pending`.

It does **not** clear memory. Memory belongs to the caller. The monitor and
the test harness initialize it explicitly before running a program.

## A step result

`Cpu.step()` returns a small `Step` value:

| Field | Meaning |
| --- | --- |
| `kind` | `.ok`, `.halted`, or `.interrupt` |
| `vector` | Interrupt vector when `kind == .interrupt` |
| `fault` | True for a fault such as divide error |
| `work` | Additional string iterations performed by this step |

Most instructions return `.ok`. `HLT` returns `.halted`; an interrupt returns
`.interrupt` with its vector. The `fault` field lets the monitor distinguish
a divide-error fault from a software `INT 0`. The `work` field lets the
monitor account for a `REP` instruction that performs many string iterations
inside one step.

The result is deliberately small: the caller can inspect control flow and
safety accounting without reading CPU internals.

## Zig implementation

The core of `Cpu.step()` in [`src/cpu.zig`](../../src/cpu.zig) shows the
ordering:

```zig
const start_ip = self.registers.ip;
const trap_before = self.flag_get(flag_trap);

const outcome = self.decode_and_execute() catch |err| {
    // Decode errors happen before any architectural write.
    self.registers.ip = start_ip;
    self.assert_invariants();
    return err;
};

if (outcome.kind == .interrupt) {
    return .{
        .kind = .interrupt,
        .vector = outcome.vector,
        .fault = outcome.fault,
        .work = outcome.work,
    };
}

if (trap_before) {
    self.trigger_interrupt(1);
    return .{ .kind = .interrupt, .vector = 1, .work = outcome.work };
}
return .{ .kind = .ok, .work = outcome.work };
```

Notice that `trap_before` is sampled before `decode_and_execute`; the
instruction cannot change whether the trap is already pending.

## The step pipeline

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Single-Step (Trap) Interrupt", p. 2-28;
> "Processor Halt", p. 2-29.

```text
                 ┌───────────────┐
                 │  Cpu.step()   │
                 └───────┬───────┘
                         │
        ┌────────────────┼────────────────┐
        ▼                ▼                ▼
   NMI pending?     already halted?   otherwise
        │ yes            │ yes            │
        ▼                ▼                ▼
   vector 2         return .halted   save IP, sample TF
   interrupt                              │
                                           ▼
                              fetch + decode + execute
                                           │
                         ┌─────────────────┼─────────────────┐
                         ▼                 ▼                 ▼
                   interrupt/fault     halted              normal
                         │                 │                 │
                         ▼                 ▼                 ▼
                   return .interrupt   TF trap?          TF trap?
                   (no second trap)     │ yes -> vector 1  │ yes -> vector 1
                                        │ no -> .halted    │ no -> .ok
```

At a high level, `Cpu.step()` performs these checks in order:

1. If `nmi_pending`, service vector 2 and return `.interrupt`.
2. If `halted`, return `.halted` without changing architectural state.
3. Save `IP` and sample `TF`.
4. Decode and execute one instruction.
5. If the instruction faulted or raised an interrupt, return the interrupt
   result without generating a second trap.
6. If `TF` was set before the instruction, raise the single-step trap
   (vector 1).
7. Return `.ok`.

Decode errors restore the saved `IP`: decode and operand validation happen
before an architectural write. This is why a malformed instruction can be
reported without leaving a half-updated CPU state.

## Trace a reset state

After `Cpu.init` and before the first instruction, a fresh CPU has:

```text
AX BX CX DX SI DI BP SP = 0000
IP = 0000
CS DS ES SS = 0000
FLAGS = F002h
halted = false
nmi_pending = false
ports = all zero
memory = whatever the caller put there
```

The monitor then overwrites `CS:IP` with `1000:0000` and `SS:SP` with
`0000:FFFE`; the demo program remains at `1000:0000`.

## How tests check state

The shared harness is `src/test_harness.zig`. A `TestVector` contains an
initial state, opcode bytes, and an expected state. `run_vector` resets the
full memory and port bus, loads the initial memory and code, executes one
step, and compares:

- registers;
- the complete FLAGS value;
- the complete 1 MiB memory image;
- the complete 64 KiB port bus;
- `Step.kind`, `Step.vector`, and `Step.fault`.

The harness compares the full buffers so that an unexpected stray write is
visible even when the expected memory slice is small.

## Read the code

- [`src/cpu.zig`](../../src/cpu.zig): `Registers`, `Step`, `Cpu`, `init`,
  `reset`, `assert_invariants`, and `step`.
- [`src/test_harness.zig`](../../src/test_harness.zig): `TestVector` and
  `run_vector`.
- [`ARCHITECTURE.md`](../../ARCHITECTURE.md): state diagram and decode flow.
- [`DECISIONS.md`](../../DECISIONS.md): undefined-flag and interrupt choices.

## Exercise

Open any small test vector in `src/data.zig` or `src/ops.zig`. Write down:

1. the initial registers and flags;
2. the opcode bytes and their physical address;
3. the expected registers and flags;
4. which memory bytes changed.

Then run the suite and compare your trace with the vector. You do not need
to modify the code for this exercise.


## Checkpoint

1. Which `Cpu` field is not owned by `Cpu`?
2. What is the value of `FLAGS` immediately after reset?
3. Why does `reset` not clear memory?
4. What is the difference between `Step.fault` and `Step.kind`?
5. What does `Step.work` count?

## Answers

1. Both `memory` and `ports` are caller-owned; `memory` is a slice and
   `ports` is a pointer.
2. `F002h`, the 8086 fixed-bit image.
3. Memory belongs to the caller, so clearing it is the caller's
   responsibility.
4. `kind` says what happened (normal, halt, or interrupt); `fault` marks an
   interrupt caused by an exception such as divide error.
5. Additional string iterations performed by the step, primarily by
   `REP`-prefixed string instructions; it is zero otherwise.
