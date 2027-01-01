# 07 — Strings and REP

## Goal

You should be able to trace `MOVS`, `CMPS`, `STOS`, `LODS`, and `SCAS`,
follow the `SI`/`DI` updates controlled by DF, and explain the difference
between `REP`, `REPE`, and `REPNE`.

## The five string operations

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "String Instructions", pp. 2-40-2-42;
> "String Addressing", p. 2-72; Table 2-21, p. 2-64.

String instructions use `SI` and `DI` implicitly. The source defaults to DS
and may be overridden by a segment prefix; the destination is always ES.

| Instruction | Operation | Registers used |
| --- | --- | --- |
| `MOVS` | copy source to destination | `DS:SI` / segment override → `ES:DI` |
| `CMPS` | compare source and destination | `DS:SI` / override − `ES:DI` |
| `STOS` | store accumulator | `AL`/`AX` → `ES:DI` |
| `LODS` | load accumulator | `DS:SI` / override → `AL`/`AX` |
| `SCAS` | scan destination | `AL`/`AX` − `ES:DI` |

```text
             source segment (DS or override)
                         │
                         ▼
        SI ──────► [ source bytes ]
                         │
                    MOVS / CMPS
                         │
        DI ──────► [ destination bytes ] ◄──── ES
```

`AL`/`AX` participates in `STOS`, `LODS`, and `SCAS`. `CMPS` and `SCAS`
write arithmetic flags through the ALU subtraction path, just like `CMP`.

## Byte or word

The opcode chooses the width:

```text
8-bit form  -> one byte, SI/DI change by 1
16-bit form -> one word, SI/DI change by 2
```

DF selects the direction:

```text
DF = 0  -> SI/DI increment
DF = 1  -> SI/DI decrement
```

The update uses 16-bit wrap-around. `CLD` clears DF and `STD` sets it.

## REP, REPE, and REPNE

The prefix loop sets `prefix.repeat`:

```text
F3  REP   -> repeat
F2  REPNE -> repeat while not equal / zero
```

For `CMPS` and `SCAS`, the zero flag controls early exit:

```text
REP   (F3) -> stop when ZF == 0
REPE  (F3) -> same: repeat while equal
REPNE (F2) -> stop when ZF == 1
```

For `MOVS`, `STOS`, and `LODS`, there is no comparison, so either prefix
simply repeats until `CX` reaches zero. The last `F2`/`F3` prefix wins.

```text
        ┌──────────────────────────────┐
        │ CX == 0?                     │
        └──────────────┬───────────────┘
                       │ no
                       ▼
             perform one string item
                       │
                       ▼
                CX = CX - 1
                       │
             ┌─────────┴──────────┐
             ▼                    ▼
      CMPS or SCAS?         other string op
             │                    │
    check ZF for prefix           │
             │                    │
             └─────────┬──────────┘
                       ▼
                loop while allowed
```

A `REP` with `CX=0` performs no iteration. The emulator bounds one string
instruction to `0x10000` iterations. `string_iteration_count` reports the
number of iterations so z8086 can enforce its `REP` string-iteration budget.

## Worked example: `REP MOVSB`

Suppose:

```text
DS=1000h  SI=0000h
ES=2000h  DI=0000h
CX=0003h  DF=0
memory[1000:0000..0002] = AA BB CC
```

Bytes `F3 A4` are `REP MOVSB`. The CPU executes three iterations:

| Iteration | Read | Write | SI | DI | CX |
| ---: | --- | --- | ---: | ---: | ---: |
| 1 | `AA` | `[2000:0000]=AA` | 0001 | 0001 | 0002 |
| 2 | `BB` | `[2000:0001]=BB` | 0002 | 0002 | 0001 |
| 3 | `CC` | `[2000:0002]=CC` | 0003 | 0003 | 0000 |

The final `Step` is `.ok` with `string_iteration_count = 3`.

## Direction example

With `DF=1`, the same three bytes would be copied backward:

```text
SI starts at 0002h, DI starts at 0002h
iteration 1: copy 0002h, then SI/DI -> 0001h
iteration 2: copy 0001h, then SI/DI -> 0000h
iteration 3: copy 0000h, then SI/DI -> FFFFh (16-bit wrap)
```

## `CMPS` and `SCAS`

`CMPS` subtracts the destination from the source; `SCAS` subtracts the
destination from the accumulator. The subtraction result is discarded, but
the flags are retained. That is why `REPE` and `REPNE` can stop on the first
mismatch or match.

```text
CMPS:  flags = DS:SI - ES:DI
SCAS:  flags = AL/AX - ES:DI
```

## Segment rules

- `MOVS`, `CMPS`, and `LODS` read from `DS:SI` unless a segment prefix
  overrides the source.
- `MOVS` and `CMPS` always write/read the destination through `ES:DI`.
- `STOS` and `SCAS` always use `ES:DI`; a segment override does not change
  the destination segment.

## Zig implementation

The repetition loop in [`src/string.zig`](../../src/string.zig) is the
clearest place to see the `CX`, `ZF`, and `string_iteration_count`
relationship:

```zig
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
```

The direction update is shared by every string operation:

```zig
fn advance(cpu_state: *const Cpu, index: *u16, bit_width: u8) void {
    const step: u16 = if (bit_width == arithmetic.bit_width_8) 1 else 2;
    if (cpu_state.flag_get(cpu.flag_direction)) {
        index.* -%= step;
    } else {
        index.* +%= step;
    }
}
```

`src/execute.zig` receives the iteration count from `string.execute` and
stores it in the `Step` payload through `success_with_string_iteration_count`;
z8086 then adds it to its string-iteration budget.

## Read the code

- [`src/string.zig`](../../src/string.zig): `execute`, `perform`, the five
  string helpers, `advance`, and `REP` handling.
- [`src/operand.zig`](../../src/operand.zig): `Prefix` and `Repeat`.
- [`src/execute.zig`](../../src/execute.zig): `execute_a4_af` dispatch and
  `string_iteration_count`.
- [`DECISIONS.md`](../../DECISIONS.md): string and repetition choices.

## Verify

```sh
zig build test --summary all
```

Tests to read:

- `src/string.zig`: `string operations byte and word (part 1)` through
  `(part 7)`.
- `src/string.zig`: `REP and REPE/REPNE string operations (part 1)` through
  `(part 5)`.
- `src/string.zig`: `string direction flag and segment override`.
- `src/string.zig`: `REP reports string iteration count`.

## Exercise

Trace these cases by hand:

1. `REP MOVSB` with `CX=3`, `DF=0`, source bytes `AA BB CC`.
2. `REPE CMPSB` with `CX=3` and the first two bytes equal, third different.
3. `REP STOSB` with `AL=2A`, `CX=4`, `ES:DI=2000:0000`.
4. `SCASB` with `AL=00` and destination byte `01`.
5. What is `string_iteration_count` for `REP MOVSW` with `CX=2`?


## Checkpoint

1. Which register pair is always the destination for string operations?
2. What does `DF=1` do to SI and DI?
3. What is the difference between `REP` and `REPNE` for `SCAS`?
4. Does a segment override change the destination of `MOVS`?
5. What does `string_iteration_count` add to a `Step`?

## Answers

1. `ES:DI`.
2. It decrements SI and DI by 1 (byte) or 2 (word), with 16-bit wrap.
3. `REP` stops when ZF becomes 0; `REPNE` stops when ZF becomes 1.
4. No. It changes the source segment for `MOVS`, not the ES destination.
5. The number of string iterations performed by that step, used by the
   z8086 for its string-iteration budget.
