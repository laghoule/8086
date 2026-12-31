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
rules, `Ref:` comments point to the historical Intel manuals in `docs/`, and
the tests serve as executable documentation of the instruction set.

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

## CI and release builds

`.github/workflows/ci.yml` runs the tests on Ubuntu, Windows, and macOS, then
cross-compiles `monitor` in `ReleaseSafe` mode for Linux and Windows on both
`x86_64` and `aarch64`, and for macOS on `aarch64` only. Linux binaries use
the static `musl` ABI.

Pushes of tags matching `v*` publish the five binaries, `SHA256SUMS`, and
GitHub build-provenance attestations. The workflow pins every action to a
full commit SHA, disables credential persistence during checkout, uses
least-privilege permissions, and verifies the official Zig 0.17.1 archive
against its published SHA-256 before use.

```sh
sha256sum --check SHA256SUMS
gh attestation verify monitor-x86_64-linux --repo <owner>/<repo>
```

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
port is therefore enough to print a character.

## Layout

```text
.github/
  workflows/
    ci.yml
build.zig
build.zig.zon
ARCHITECTURE.md
DECISIONS.md
README.md
AGENTS.md
src/
  cpu.zig
  cpu_prefix.zig
  cpu_execute.zig
  cpu_ops_support.zig
  cpu_operand.zig
  cpu_arithmetic.zig
  cpu_ops.zig
  cpu_control.zig
  cpu_data.zig
  cpu_string.zig
  main.zig
  cpu_test_harness.zig
  cpu_tests.zig
  cpu_tests_data.zig
  cpu_tests_arithmetic.zig
  cpu_tests_control.zig
  cpu_tests_interrupt.zig
  cpu_tests_string.zig
  cpu_tests_operand.zig
  cpu_tests_extra.zig
  cpu_tests_coverage.zig
  cpu_tests_coverage_ops.zig
  cpu_test_coverage.zig
  cpu_tests_sweep.zig
docs/
  README.md
  Intel_8086_Family_Users_Manual_1979.pdf
  Intel_8086_8088_Programmers_Reference_1983.pdf
  Intel_8086_8088_Hardware_Reference_1985.pdf
  Intel_8086_Data_Sheet_231455-005.pdf
  Intel_ASM86_Language_Reference_Manual_1985.pdf
```

`ARCHITECTURE.md` contains the structure diagram and the decode flow.
`DECISIONS.md` documents the choices for undocumented instructions, undefined
flags, and interrupts. `AGENTS.md` contains the conventions and invariants for
AI coding agents. `docs/README.md` indexes the historical Intel manuals and
their sources; implementation comments cite the relevant sections and printed
page numbers.

## Coverage

The tests cover the eight instruction families, both 8-bit and 16-bit operand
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
- [Intel 8086/8088 undocumented instructions](https://www.pcjs.org/documents/manuals/intel/8086/)
