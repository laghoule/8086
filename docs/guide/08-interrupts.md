# 08 — Interrupts and exceptions

## Goal

You should be able to trace an interrupt from the vector table through the
stack layout to `IRET`, and distinguish a software `INT 0` from a divide
error fault.

## The interrupt vector table

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Interrupt Pointer Table", p. 2-25.

The 8086 vector table occupies physical addresses `00000h..003FFh`. Each
vector is four bytes:

```text
 vector n ──► physical address n * 4
                 ┌──────────────┬──────────────┬──────────────┬──────────────┐
                 │ IP low       │ IP high      │ CS low       │ CS high      │
                 └──────────────┴──────────────┴──────────────┴──────────────┘
                 n*4            n*4+1          n*4+2          n*4+3
```

The pointer is little-endian: the first word is the new `IP`, the second is
the new `CS`.

## The interrupt sequence

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Interrupt Procedures", p. 2-26;
> "Flag Transfers", p. 2-32; Table 2-21, p. 2-63.

`Cpu.trigger_interrupt` performs:

```text
                   ┌──────────────────────────────┐
                   │ trigger_interrupt(           │
                   │   interrupt_vector)          │
                   └──────────────┬───────────────┘
                                  │
                                  ▼
                         push FLAGS
                         clear IF, clear TF
                         push CS
                         push IP
                         load IP, CS from interrupt_vector*4
                                  │
                                  ▼
                         new CS:IP
```

The pushes use `SS:SP` and wrap `SP` in 16 bits. Because FLAGS is pushed
first, then CS, then IP, the final stack layout is:

```text
higher address
   ┌─────────────────────┐
   │ FLAGS               │  SP_after + 4
   ├─────────────────────┤
   │ CS                  │  SP_after + 2
   ├─────────────────────┤
   │ IP                  │  SP_after
   └─────────────────────┘
lower address
```

`IRET` reverses this sequence:

```text
IRET:
  IP    = pop16()
  CS    = pop16()
  FLAGS = pop16()
```

## Software interrupts and faults

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Interrupt Instructions", p. 2-46;
> Table 2-21, p. 2-55 for divide-error conditions.

| Instruction | Vector | Pushed IP |
| --- | ---: | --- |
| `INT n` (`CD nn`) | n | address of the next instruction |
| `INT3` (`CC`) | 3 | address of the next instruction |
| `INTO` (`CE`), if OF=1 | 4 | address of the next instruction |
| Divide error | 0 | address of the faulting instruction |
| `AAM 0` | 0 | address of the faulting instruction |
| NMI | 2 | address of the interrupted instruction |

This distinction matters for a fault handler. A divide error must be able to
retry or diagnose the faulting instruction, so `divide_error` restores
`start_ip` before triggering vector 0.

The `Step` result distinguishes the two vector-0 cases:

```text
software INT 0    -> .{ .interrupt = .{ .interrupt_vector = 0, .fault = false } }
divide error      -> .{ .interrupt = .{ .interrupt_vector = 0, .fault = true } }
```

z8086 uses the `.interrupt` payload's `fault` field to report a divide error
and stop. The named `interrupt_vector_*` constants in `src/cpu.zig` identify
the processor-reserved vectors.

## Divide error and AAM zero

`DIV`/`IDIV` return the fault result when:

- the divisor is zero; or
- the quotient does not fit in the destination width.

`AAM 0` also raises vector 0. The faulting instruction's IP is pushed, not
the address of the following instruction.

## TF and single-step

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Single-Step (Trap) Interrupt", p. 2-28.

TF is sampled **before** the instruction:

```text
TF=1 at start of step
        │
        ▼
 execute instruction
        │
        ├── instruction is INT or fault? -> no second trap
        │
        └── otherwise -> raise vector 1 after the instruction
```

Therefore a `POPF` that clears TF still causes the single-step trap after the
`POPF` itself, and a `POPF` that sets TF traps only after the next
instruction. A `HLT` with TF set resumes through the trap instead of staying
halted.

## NMI

`request_nmi()` sets `nmi_pending`. On the next `Cpu.step()`:

1. `nmi_pending` is cleared.
2. `halted` is cleared; NMI wakes HLT.
3. Vector 2 is triggered.
4. The step returns `.interrupt` with vector 2.

NMI is edge-triggered and ignores IF. There is no maskable external IRQ
source in this model, but IF is still stored and restored.

## z8086's INT 10h path

z8086 installs a tiny handler at `0000:0400` and points interrupt vector `10h`
to it. The handler is eight bytes:

```asm
cmp ah, 0Eh
jne iret
out 0E9h, al
iret:
iret
```

The sequence `CD 10` in a program therefore reaches the handler, writes
`AL` to the output port, and returns through `IRET`. z8086 reads port
`00E9h` after the step and prints the byte.

## Zig implementation

The architectural push order in [`src/cpu.zig`](../../src/cpu.zig) is:

```zig
pub fn trigger_interrupt(self: *Cpu, interrupt_vector: u8) void {
    const interrupt_vector_offset: u16 = @as(u16, interrupt_vector) * 4;
    self.push16(self.flags_get());
    self.flag_set(flag_interrupt, false);
    self.flag_set(flag_trap, false);
    self.push16(self.registers.cs);
    self.push16(self.registers.ip);
    self.registers.ip = self.read_memory16(0, interrupt_vector_offset);
    self.registers.cs = self.read_memory16(0, interrupt_vector_offset + 2);
}
```

The fault path in [`src/interrupt.zig`](../../src/interrupt.zig) restores the
faulting instruction address before using the same interrupt mechanism:

```zig
pub fn divide_error(cpu_state: *Cpu, start_ip: u16) Step {
    // 8086: divide error pushes the address of the faulting instruction.
    cpu_state.registers.ip = start_ip;
    cpu_state.trigger_interrupt(cpu.interrupt_vector_divide_error);
    return .{ .interrupt = .{
        .interrupt_vector = cpu.interrupt_vector_divide_error,
        .fault = true,
    } };
}
```

The `.interrupt` payload's `fault` field is what lets z8086 distinguish this
path from a software `INT 0`, which uses the same divide-error vector without
setting `fault`.

## Read the code

- [`src/interrupt.zig`](../../src/interrupt.zig): `divide_error`,
  `interrupt`, `interrupt_if_overflow`, `iret`, `pushf`, `popf`, `lahf`,
  `sahf`.
- [`src/cpu.zig`](../../src/cpu.zig): `trigger_interrupt`, `push16`,
  `pop16`, and `step`.
- [`src/main.zig`](../../src/main.zig): `install_handler` and the INT 10h
  bytes.
- [`DECISIONS.md`](../../DECISIONS.md): interrupt and TF rules.

## Verify

```sh
zig build test --summary all
```

Tests to read:

- `src/interrupt.zig`: `INT, INT3, INTO and IRET (part 1)` and `(part 2)`.
- `src/interrupt.zig`: `software INT 0 is not a divide-error fault`.
- `src/interrupt.zig`: `single step trap and TF set by POPF`.
- `src/interrupt.zig`: `divide error, AAM zero and NMI (part 1)` and
  `(part 2)`.

## Exercise

Trace each case:

1. `CD 10` at `0000:0100`, `SS:SP=4000:1000`. What are the stack bytes,
   new CS:IP, and the `Step` tag?
2. `INT3` at `0000:0100`. What IP is pushed?
3. `DIV` with divisor 0 at `0000:0100`. What IP is pushed and what is the
   `.interrupt` payload's `fault` field?
4. `NOP` with `TF=1` at `0000:0100`. Which vector runs after `NOP`?
5. `POPF` that clears TF while TF was set. Does a trap occur after `POPF`?


## Checkpoint

1. How many bytes does one vector-table entry occupy?
2. What are the stack words pushed by an interrupt, top to bottom?
3. Why does a divide error restore `start_ip`?
4. How does the `.interrupt` payload's `fault` field distinguish divide error
   from `INT 0`?
5. When is TF sampled?

## Answers

1. Four bytes: two for IP and two for CS.
2. IP is on top, then CS, then FLAGS.
3. The faulting instruction must be reported/retried, so its own address is
   pushed rather than the next instruction.
4. The `.interrupt` payload's `fault` field is true only for the fault path;
   software `INT 0` has `fault=false`.
5. Before executing the instruction, at the start of `Cpu.step()`.
