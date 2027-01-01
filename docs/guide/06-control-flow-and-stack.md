# 06 — Control flow and the stack

## Goal

You should be able to follow jumps, conditional branches, calls, returns,
and stack operations, including the 8086-specific `PUSH SP` and `POP SP`
behavior.

## Relative transfers

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Unconditional Transfers", p. 2-43;
> "Conditional Transfers", p. 2-45.

A relative jump adds a displacement to the `IP` that already points after
the instruction:

```text
IP before instruction ──► fetch opcode and displacement
                                   │
                                   ▼
                          IP points after instruction
                                   │
                          + signed displacement
                                   ▼
                              new IP
```

- Short displacement: signed 8-bit value.
- Near displacement: 16-bit value.
- Arithmetic wraps in 16 bits with `+%`.

From `src/control.zig`, `add_relative8` bit-casts the byte to `i8`, extends
it to `i16`, and adds it; `add_relative16` adds the word directly.

## The 16 conditional conditions

`branch_if` in `src/control.zig` maps the four-bit condition code:

| Code | Flag expression | Common names |
| ---: | --- | --- |
| 0 | OF=1 | JO |
| 1 | OF=0 | JNO |
| 2 | CF=1 | JB, JC, JNAE |
| 3 | CF=0 | JAE, JNB, JNC |
| 4 | ZF=1 | JE, JZ |
| 5 | ZF=0 | JNE, JNZ |
| 6 | CF=1 or ZF=1 | JBE, JNA |
| 7 | CF=0 and ZF=0 | JA, JNBE |
| 8 | SF=1 | JS |
| 9 | SF=0 | JNS |
| A | PF=1 | JP, JPE |
| B | PF=0 | JNP, JPO |
| C | SF != OF | JL, JNGE |
| D | SF == OF | JGE, JNL |
| E | ZF=1 or SF != OF | JLE, JNG |
| F | ZF=0 and SF == OF | JG, JNLE |

The range `70..7F` uses these codes directly. `60..6F` are the documented
8086 aliases of the same branches.

## Jumps, calls, and returns

```text
JMP rel8/rel16     IP = IP + displacement
JMP far            CS:IP = immediate segment:offset

CALL near          push IP; IP = IP + displacement
CALL far           push CS; push IP; CS:IP = immediate
RET                IP = pop16()
RET imm16          IP = pop16(); SP += imm16
RETF               IP = pop16(); CS = pop16()
RETF imm16         same, then SP += imm16
```

A far call pushes **CS before IP**, so `RETF` can pop IP first and CS
second.

## Stack layout

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Stack Implementation", p. 2-14.

The stack grows downward. `push16` decrements `SP` before writing; `pop16`
reads before incrementing:

```text
SP = 1000h
                ┌───────────────┐
higher memory   │               │
                ├───────────────┤ 1000h
push AX         │       AX      │ 0FFEh
                └───────────────┘
                         ▲
                        SP=0FFEh

pop AX          read [SS:SP]
                SP = 0FFEh + 2 = 1000h
```

A 16-bit push/pop moves `SP` by two bytes. The offset arithmetic wraps in
16 bits, so `SP=0000h` writes at `SS:FFFEh`.

`PUSH SP` and `POP SP` have a documented quirk on the original 8086:

- `PUSH SP` pushes the already-decremented `SP`.
- `POP SP` loads the popped word directly into `SP`.

Later x86 processors behave differently; this emulator follows the 8086.

## Loops and flag instructions

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Iteration Control", p. 2-45;
> "Flag Operations", p. 2-47; "Processor Halt", p. 2-29;
> "WAIT and TEST", p. 2-18.

| Instruction | Behavior |
| --- | --- |
| `LOOP rel8` | `CX = CX - 1`; jump if `CX != 0` |
| `LOOPE/LOOPZ rel8` | decrement CX; jump if CX != 0 and ZF=1 |
| `LOOPNE/LOOPNZ rel8` | decrement CX; jump if CX != 0 and ZF=0 |
| `JCXZ rel8` | jump if CX == 0, without decrementing |
| `CLC`, `STC`, `CMC` | clear, set, complement CF |
| `CLD`, `STD` | clear or set DF |
| `CLI`, `STI` | clear or set IF |
| `WAIT` | no-op in this model |
| `HLT` | set `halted` |
| `LOCK` | consumed as a no-op |

No maskable external IRQ source is modeled, but IF is still stored and
restored by the flag instructions and interrupt path.

## Zig implementation

The short relative jump in [`src/control.zig`](../../src/control.zig) shows
the signed 8-bit conversion:

```zig
pub fn add_relative8(cpu_state: *Cpu, displacement: u8) void {
    const signed_displacement: i8 = @bitCast(displacement);
    const extended: i16 = @as(i16, signed_displacement);
    const wide: u16 = @bitCast(extended);
    cpu_state.registers.ip +%= wide;
}
```

Conditional branches are a direct translation of the condition-code table:

```zig
return switch (condition_code) {
    0x0 => overflow,
    0x1 => !overflow,
    0x2 => carry,
    0x3 => !carry,
    0x4 => zero,
    0x5 => !zero,
    0x6 => carry or zero,
    0x7 => !carry and !zero,
    // ... the remaining condition codes
};
```

The stack operations live in [`src/cpu.zig`](../../src/cpu.zig):

```zig
pub fn push16(self: *Cpu, value: u16) void {
    // SP is decremented before the write; the decrement wraps at 16 bits.
    self.registers.sp -%= 2;
    self.write_memory16(self.registers.ss, self.registers.sp, value);
}

pub fn pop16(self: *Cpu) u16 {
    const value = self.read_memory16(self.registers.ss, self.registers.sp);
    self.registers.sp +%= 2;
    return value;
}
```

## Read the code

- [`src/control.zig`](../../src/control.zig): relative jumps, `branch_if`,
  calls, returns, loops, flag operations, `HLT`, `WAIT`.
- [`src/data.zig`](../../src/data.zig): `push_register`, `pop_register`,
  segment push/pop, and stack operand helpers.
- [`src/cpu.zig`](../../src/cpu.zig): `push16`, `pop16`, and `step`.
- [`DECISIONS.md`](../../DECISIONS.md): stack and interrupt choices.

## Verify

```sh
zig build test --summary all
```

Tests to read:

- `src/control.zig`: `jumps, calls and returns (part 1)` and `(part 2)`.
- `src/control.zig`: `conditional jumps and loops (part 1)`.
- `src/ops_support.zig`: `PUSH and POP group encodings and word INC DEC`.
- `src/data.zig`: `opcode coverage: PUSH and POP registers`.

## Exercise

For each program fragment, compute the final `IP`, `SP`, and memory words:

1. At `IP=0100h`, bytes `EB 05` (`JMP +5`).
2. At `IP=0100h`, bytes `E8 10 00` (`CALL +10h`), `SP=1000h`.
3. At `IP=0100h`, bytes `9A 34 12 78 56` (`CALL 5678:1234`),
   `SP=1000h`.
4. Starting with `SP=0000h`, `PUSH AX` with `AX=1234h`.
5. `CX=0`, `JCXZ +12`.


## Checkpoint

1. Is the displacement added before or after fetching the displacement?
2. What does a far call push first?
3. What is the difference between `RET` and `RETF`?
4. Does `POP SP` set `SP` to the popped value or to `SP+2`?
5. Why is `PUSH SP` special on the 8086?

## Answers

1. After fetching the displacement, so `IP` already points after the
   instruction.
2. CS is pushed first, then IP.
3. `RET` pops only IP; `RETF` pops IP and then CS.
4. It loads the popped word directly into `SP`.
5. The 8086 pushes the already-decremented SP, unlike later processors.
