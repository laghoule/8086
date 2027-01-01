# 09 — Verification and tests

## Goal

You should be able to read a test vector, write a new one for an instruction
or edge case, and explain what the shared harness checks and what it does
not.

## The test shape

Most instruction tests are table-driven vectors:

```text
              TestVector
                  │
    ┌─────────────┼─────────────┐
    ▼             ▼             ▼
initial_state   opcode_bytes  expected_state
    │             │             │
    └─────────────┴─────────────┘
                  │
                  ▼
             run_vector()
                  │
                  ▼
       initialize memory and ports
       load code at CS:IP
       run one Cpu.step()
       compare state
```

Each `TestState` contains registers, flags, memory bytes and their offset,
and optional port patches. The `TestVector` adds the opcode bytes, the
expected `Step`, and an optional NMI request.

## What `run_vector` checks

`src/test_harness.zig` resets the entire 1 MiB memory and 64 KiB port bus,
loads the initial resources, executes one step, and compares:

- every register;
- the complete FLAGS value;
- the complete 1 MiB memory image;
- the complete 64 KiB port bus;
- `Step.kind`, `Step.vector`, and `Step.fault`.

Comparing the full buffers is deliberate. If an instruction writes to the
wrong address or to an unexpected port, the vector fails even if the chosen
expected slice looks correct.

The harness does not compare `Step.work` in every vector; `string.zig` has a
dedicated test for the `REP` work count.

## Coverage layers

The suite has several kinds of checks:

```text
┌──────────────────────────────────────────────────────────────┐
│ behavioral vectors                                           │
│   registers + full flags + memory + ports + Step             │
├──────────────────────────────────────────────────────────────┤
│ opcode coverage vectors                                      │
│   every opcode byte has at least one behavioral vector       │
├──────────────────────────────────────────────────────────────┤
│ 256-byte opcode sweep                                        │
│   every byte decodes without an error                        │
├──────────────────────────────────────────────────────────────┤
│ known-answer and monitor tests                               │
│   realistic program + INT 10h output path                    │
└──────────────────────────────────────────────────────────────┘
```

The sweep is a decode-safety check, not a semantic oracle. The behavioral
vectors assert results and full flags; the sweep catches accidental decoder
crashes or missing range branches.

## Test locations

Tests live beside the code they exercise:

| Module | Main test areas |
| --- | --- |
| `src/cpu.zig` | physical-address wrap, NMI and HLT |
| `src/prefix.zig` | prefix bound |
| `src/execute.zig` | 256-byte sweep, known-answer program |
| `src/operand.zig` | ModR/M modes, wrap, ports, illegal forms |
| `src/arithmetic.zig` | ALU, MUL/IMUL, DIV/IDIV |
| `src/bcd.zig` | DAA/DAS, AAA/AAS, AAM/AAD |
| `src/shift.zig` | rotates, shifts, SETMO/SETMOC |
| `src/control.zig` | jumps, calls, loops, flags |
| `src/interrupt.zig` | INT/IRET, TF, divide error, NMI |
| `src/data.zig` | MOV, stack, segment, XCHG, LEA, CBW/CWD |
| `src/string.zig` | string operations, REP, DF, work |
| `src/main.zig` | output encoding and demo program |

`src/test_coverage.zig` contains constructors and compact case runners for
exhaustive opcode-coverage vectors. It is test support, not emulator core
logic.

## Writing a new vector

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Instruction Set Reference Information", pp. 2-48-2-68;
> [1985 hardware](../references/Intel_8086_8088_Hardware_Reference_1985.pdf), Table 1-22, p. 1-46;
> [reference manuals index](../references/README.md).

Suppose you want to test a new edge case of `ADD AL, imm8`:

1. Choose the opcode bytes, for example `04 01`.
2. State the initial registers and flags.
3. Compute the result and every flag by hand.
4. Put the expected result in `TestState`.
5. Run the test and compare the failure output.

The vector should assert all flags, not just `AL`. For a subtraction, check
CF and AF explicitly; for a word result, remember PF still inspects the low
byte.

A useful vector has one clear reason to fail. Avoid mixing several
instructions into one vector unless the test is intentionally an integration
or known-answer test.

## Commands

```sh
zig fmt --check build.zig src/*.zig
zig build test --summary all
zig build --summary all
```

For workflow changes:

```sh
actionlint .github/workflows/ci.yml
```

For a cross-target sanity check, use a separate prefix so the workspace output
is not overwritten:

```sh
zig build -Doptimize=ReleaseSafe -Dtarget=aarch64-linux-musl \
  --prefix /tmp/8086-cross
```

## Common mistakes

- Checking the result but not the flags.
- Forgetting that AF and PF regressions are common.
- Writing a memory vector without checking the surrounding bytes.
- Using a later x86 behavior where the 8086 is intentionally different.
- Assuming an undefined flag has a portable value instead of consulting
  `DECISIONS.md`.

## Zig implementation

The heart of `run_vector` in [`src/test_harness.zig`](../../src/test_harness.zig)
is short enough to show the verification order:

```zig
const step = try state.step();
try std.testing.expectEqual(vector.expected_step.kind, step.kind);
try std.testing.expectEqual(vector.expected_step.vector, step.vector);
try std.testing.expectEqual(vector.expected_step.fault, step.fault);
try assert_registers(vector.expected_state.registers, state.registers);
try std.testing.expectEqual(vector.expected_state.flags, state.flags);
try std.testing.expectEqualSlices(u8, expected_memory[0..], test_memory[0..]);
try std.testing.expectEqualSlices(
    u8,
    expected_ports.bytes[0..],
    test_ports.bytes[0..],
);
```

The compact coverage helpers in [`src/test_coverage.zig`](../../src/test_coverage.zig)
build vectors without repeating the full struct every time:

```zig
pub fn case(
    opcode: []const u8,
    initial_registers: cpu.Registers,
    expected_registers: cpu.Registers,
    expected_flags: u16,
) Vector {
    return .{
        .opcode = opcode,
        .initial_registers = initial_registers,
        .expected_registers = expected_registers,
        .expected_flags = expected_flags,
    };
}
```

A module test then declares its coverage vectors and calls `run_vectors`. See
the end of `src/ops_support.zig` and `src/ops.zig` for examples.

## Read the code

- [`src/test_harness.zig`](../../src/test_harness.zig): `TestVector`,
  `TestState`, `run_vector`, and buffer comparison.
- [`src/test_coverage.zig`](../../src/test_coverage.zig): compact coverage
  constructors.
- [`src/execute.zig`](../../src/execute.zig): opcode sweep and known-answer
  program.
- [`src/main.zig`](../../src/main.zig): monitor output test.
- [`AGENTS.md`](../../AGENTS.md): test requirements and project invariants.

## Exercise

Open the test for a simple instruction in `src/data.zig`, then write a
second vector by hand for the same instruction with a different edge case.
Choose one of:

- carry out of the top bit;
- auxiliary carry across bit 3/4;
- signed overflow;
- 16-bit address wrap.

Run `zig build test --summary all` and inspect the first failing field if your
hand calculation differs.


## Checkpoint

1. What does `run_vector` compare besides registers?
2. Why does the harness compare the full 1 MiB memory?
3. What is the difference between the sweep and a behavioral vector?
4. Where should a new test for `SAR` be added?
5. What should you do when the manual leaves a flag undefined?

## Answers

1. The complete FLAGS value, full memory, full ports, and the selected
   `Step` fields.
2. It makes stray writes visible even when the expected memory slice is
   small.
3. The sweep only proves that decode does not error; a behavioral vector
   asserts the architectural result and flags.
4. In `src/shift.zig`, next to the rotate/shift implementation.
5. Consult `DECISIONS.md`, preserve the project's deterministic choice, and
   assert it in a test.
