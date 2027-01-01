# CPU learning guide

This guide is a practical tour of the 8086 emulator. It is not a replacement
for the Intel manuals in `docs/references/`: it connects the architecture to
the code, the tests, and small experiments you can run.

The guide assumes that you can read Zig, but it does not assume previous
knowledge of the 8086. Each chapter starts with a small observable behavior,
then shows where that behavior lives in the source.

## How to use the guide

Read one chapter at a time and keep a scratch buffer open for predictions.

For each chapter:

1. Run the command or test shown in the chapter.
2. Trace the example by hand before reading the implementation.
3. Open the linked source files and compare your trace with the code.
4. Answer the checkpoint questions without looking at the answers.
5. Try the exercise; it is intentionally small.

The tests are executable documentation. When a chapter says "verify", run the
named test or the full suite:

```sh
zig build test --summary all
```

Build and run the monitor with:

```sh
zig build
./zig-out/bin/z8086
```

## Chapters

- [00 — Getting started](00-getting-started.md): build, demo, trace one byte.
- [01 — CPU state](01-cpu-state.md): registers, flags, reset, and `Step`.
- [02 — Memory and segmentation](02-memory-segmentation.md): addresses, wrap,
  segments, and ports.
- [03 — Decoding an instruction](03-decoding.md): prefixes, opcodes, ModR/M,
  and a MOV trace.
- [04 — ModR/M and effective addresses](04-modrm-addressing.md): all memory
  modes and segment defaults.
- [05 — ALU and flags](05-alu-and-flags.md): arithmetic, logic, BCD, shifts,
  and multiply/divide.
- [06 — Control flow and the stack](06-control-flow-and-stack.md): jumps,
  calls, loops, pushes, and pops.
- [07 — Strings and REP](07-strings-and-rep.md): SI/DI, DF, and repetition.
- [08 — Interrupts and exceptions](08-interrupts.md): vectors, `IRET`, TF,
  NMI, and divide error.
- [09 — Verification and tests](09-testing.md): vectors, the harness, and
  coverage layers.
- [10 — Capstone](10-capstone.md): a complete hand-assembled program.

The guide is complete as a first pass. It can be extended with dedicated
chapters for historical aliases or hardware bus timing when needed.

## Conventions

- `0xNN` means an 8-bit value; `0xNNNN` means a 16-bit value.
- `segment:offset` is a logical 8086 address; the resulting 20-bit value is
  the physical address.
- A `// 8086:` comment in the source explains an architectural rule.
- A `Ref:` comment points to a manual and printed page label; PDF page
  indices are not used.
- `DECISIONS.md` explains deliberate choices for undefined flags, aliases,
  and interrupts.
- The CPU core performs no I/O and no allocation. The monitor owns I/O,
  allocation, and the host process.

## Source references

Zig excerpts in the chapters are deliberately short and may omit unchanged
lines. A `// ...` comment marks omitted code; the linked module is the source
of truth. Links point at the module and the function or test name rather than
at fixed line numbers, which keeps the guide stable as the code evolves.

## Reference documents

Chapters place **Reference** notes beside the topics that are easier to study
in the original manuals. The links point to the local PDFs in
[`docs/references/`](../references/README.md):

- [Intel 8086 Family User's Manual (1979)][family] — architecture,
  programmer's model, instruction descriptions, and tables.
- [iAPX 86/88 Programmer's Reference (1983)][programmer] — a second
  presentation of the programmer's model and addressing modes.
- [iAPX 86/88 Hardware Reference (1985)][hardware] — bus, hardware, and
  encoding tables.
- [ASM86 Language Reference Manual (1985)][asm86] — historical assembly
  syntax and directives.

Page labels such as `p. 2-7` are the printed page labels used by the manuals
and by the source `Ref:` comments, not PDF page indices.

[family]: ../references/Intel_8086_Family_Users_Manual_1979.pdf
[programmer]: ../references/Intel_8086_8088_Programmers_Reference_1983.pdf
[hardware]: ../references/Intel_8086_8088_Hardware_Reference_1985.pdf
[asm86]: ../references/Intel_ASM86_Language_Reference_Manual_1985.pdf

## First session

Before reading chapter 00, make sure the project builds and its tests pass:

```sh
zig build test --summary all
./zig-out/bin/z8086
```

The first command should report a successful test run. The second should
print:

```text
Hello from the Intel 8086!
```

If either command fails, fix that first; the rest of the guide assumes a
working build.

## Answers

Checkpoint answers are kept at the end of each chapter so that you can make
a prediction first. The exercises are not graded: their purpose is to make a
small architectural rule visible.
