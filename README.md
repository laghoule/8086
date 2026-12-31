# Intel 8086 — Zig Emulator

A pedagogical Intel 8086 emulator written in Zig 0.17.1 with no external
dependencies. The core performs no I/O and no allocation: the 1 MiB memory is
a slice owned by the caller, and the 64 KiB port bus is caller-owned as well.
A separate `monitor` executable loads a program,
installs a small INT 10h handler, and displays characters written to its
output port.

## Purpose

This project is a learning vehicle with two goals:

- Understand how the Intel 8086 works: the programmer's model, 20-bit
  segmentation, instruction encoding, ModR/M without SIB, flags, stack,
  strings, and interrupts.
- Learn Zig 0.17.1 through a rigorous, readable codebase: fixed-width types,
  explicit error handling, modules, table-driven tests, assertions, and
  cross-compilation.

The code is written to be studied. `// 8086:` comments explain architectural
rules, `Ref:` comments point to the historical Intel manuals in
`docs/references/`, and the tests serve as executable documentation of the
instruction set.

## AI-assisted development

This project is developed with AI coding assistance. AI tools help write the
emulator, tests, build configuration, documentation, and CI workflows.
Assistance does not replace verification: the historical references,
`DECISIONS.md`, executable tests, and `AGENTS.md` are the review baseline for
every change.

## Build and test

```sh
zig build
zig build test
```

The executable is produced at `zig-out/bin/monitor`.

## Run the monitor

```sh
./zig-out/bin/monitor
./zig-out/bin/monitor program.bin
```

With no argument, the monitor runs a demonstration program that prints
`Hello from the Intel 8086!`. A binary program is loaded at `1000:0000`.

The monitor installs an INT 10h handler at `0000:0400`:

```asm
cmp ah, 0Eh
jne iret
out 0E9h, al
iret:
iret
```

The monitor reads port `00E9h` after each step; using it as a teletype output
port is therefore enough to print a character. Non-printable output bytes are
escaped as `\xNN`, and the monitor enforces limits on `REP` work and total
output bytes.

## Create a `program.bin`

A `program.bin` is raw 8086 machine code with no header. The monitor copies it
to physical address `10000h` (`1000:0000`) and starts executing there. The
file must fit in the remaining 983,040 bytes of emulated memory.

This NASM example prints `Hello world` followed by a newline through the
installed INT 10h handler. The string is stored after the code and referenced
through the `message` label. The monitor sets `CS=1000h` but leaves `DS=0000h`,
so the program copies `CS` into `DS` before reading the data.

```asm
bits 16
org 0

    mov ax, cs
    mov ds, ax
    mov ah, 0x0e
    mov si, message
    mov cx, message_end - message
next:
    lodsb
    int 0x10
    loop next
    hlt

message:
    db "Hello world", 10
message_end:
```

`org 0` matches the monitor's load offset. `LODSB` loads `DS:SI` into `AL`
and advances `SI`; `LOOP` decrements `CX` and jumps to `next` until `CX` is
zero. `message_end - message` gives the string length at assembly time.

Assemble and run:

```sh
nasm -f bin program.asm -o program.bin
./zig-out/bin/monitor program.bin
```

Expected output:

```text
Hello world
```

With MASM 6.x, the same label-based program uses `LABEL BYTE` and `DB`:

```asm
.MODEL TINY
.CODE

ORG 100h

start:
    mov ax, cs
    mov ds, ax
    mov ah, 0Eh
    mov si, OFFSET message
    sub si, 100h          ; monitor loads at 0, not DOS's PSP offset 100h
    mov cx, message_end - message
next:
    lodsb
    int 10h
    loop next
    hlt

message LABEL BYTE
    DB "Hello world", 10
message_end:

END start
```

```sh
ml /c /AT program.asm
link /TINY program.obj, program.com, NUL, NUL, NUL
./zig-out/bin/monitor program.com
```

On Linux, the MASM-compatible UASM assembler can compile the same source
directly to a flat binary:

```sh
uasm -bin -Fo=program.bin program.asm
./zig-out/bin/monitor program.bin
```

The `ORG 100h` makes MASM label offsets relative to the customary DOS COM
load address `100h`. Because the monitor loads at offset `0`, the example
subtracts `100h` from the label address. Remove that subtraction if the same
image is loaded at `100h` under DOS.

`AH` stays `0Eh` across the INT 10h calls. The final `F4` is `HLT`; without
it, the monitor would continue executing whatever follows.

## Learning guide

[`docs/guide/README.md`](docs/guide/README.md) is a chapter-by-chapter tour of
the CPU: state, segmentation, decoding, flags, control flow, strings,
interrupts, and verification. Each chapter connects a small experiment to the
source and its tests.

For architecture, deliberate choices, and workflow, see
[`ARCHITECTURE.md`](ARCHITECTURE.md), [`DECISIONS.md`](DECISIONS.md), and
[`CONTRIBUTING.md`](CONTRIBUTING.md). Historical manuals are indexed in
[`docs/references/README.md`](docs/references/README.md).

## Coverage

Tests live in the module they exercise, using the shared table-driven harness.
They cover the eight instruction families, both 8-bit and 16-bit operand
sizes, every computed flag, the ModR/M addressing modes, memory wrap-around,
interrupts 0 through 4, string instructions with REP/REPE/REPNE, the port
bus, and explicit behavioral vectors for every opcode byte. A separate
256-byte sweep checks that decode never returns an error. A hand-assembled
program sums 1 through 10 and verifies the byte-level result in memory.

## License

This project is licensed under the GNU General Public License version 3.
See [LICENSE](LICENSE) for the full text.

## References

- [TigerStyle](https://tigerstyle.dev/)
- [TigerBeetle TIGER_STYLE.md](https://github.com/tigerbeetle/tigerbeetle/blob/main/docs/TIGER_STYLE.md)
- [Zig 0.17.1 language reference](https://ziglang.org/documentation/0.17.1/)
- [Zig 0.17.1 released](https://ziglang.org/news/0.17.1-released/)
- [8086 undocumented instructions](https://www.pcjs.org/documents/manuals/intel/8086/)
