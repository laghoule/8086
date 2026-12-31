# AGENTS.md

Instructions for AI coding agents working in this repository.

## Mission

This is a pedagogical Intel 8086 emulator written in Zig 0.17.1. It has two
goals:

- teach how the 8086 works;
- teach Zig through a rigorous, readable codebase.

Priorities are Safety > Performance > Experience. Prefer clear, explicit code
over clever shortcuts. Architectural explanations belong in comments prefixed
with `// 8086:`.

The scope is the original Intel 8086: all 0x00-0xFF opcode bytes, 8086 ModR/M
addressing without SIB, flags, strings, ports, interrupts 0-4, and the 8086
historical aliases. 80186/286+ instructions, protected mode, FPU behavior,
and real hardware timing are out of scope.

## Read first

Read the relevant documents before changing behavior:

1. `README.md` — purpose, build, run, and layout.
2. `ARCHITECTURE.md` — state, memory, decode flow, flags, and interrupts.
3. `DECISIONS.md` — deliberate choices for aliases, undefined flags, and
   interrupts.
4. `docs/references/README.md` — historical Intel manuals and citation
   convention.
5. `CONTRIBUTING.md` — validation, CI, and release workflow.
6. The relevant `src/cpu_*.zig` module, including its colocated tests.

The Intel manuals are in `docs/references/`. When a manual's behavior is
ambiguous, make
a deterministic decision, document it in `DECISIONS.md`, and add a test.

## Validation

Run these commands from the repository root:

```sh
zig fmt --check build.zig src/*.zig
zig build test --summary all
zig build --summary all
```

For workflow changes, also run:

```sh
actionlint .github/workflows/ci.yml
```

Cross-compilation sanity checks use a separate prefix so the workspace output
is not overwritten:

```sh
zig build -Doptimize=ReleaseSafe -Dtarget=x86_64-linux-musl --prefix /tmp/out
```

Supported release targets are:

- `x86_64-linux-musl`, `aarch64-linux-musl`
- `x86_64-windows`, `aarch64-windows`
- `aarch64-macos`

Do not claim success unless the relevant commands actually ran and passed.

## CPU invariants

- `src/cpu.zig` is pure: no I/O, allocation, system calls, or global state.
- `Cpu.memory` is a caller-owned slice of exactly `memory_bytes` bytes.
- CPU state uses fixed-width integers (`u8`, `u16`, `u32`). `usize` appears
  only at slice-index boundaries.
- The port bus is a caller-owned fixed `PortBus`; `Cpu` stores only a pointer
  to it. `Cpu.init` must not copy the port bus or the caller-owned memory.
- `Cpu.step()` is deterministic and returns a small `Step` result.
- No recursion. Every loop has an explicit bound.
- Decode is a `switch` with an `else => error.IllegalOpcode` defensive branch.
- Use named error sets. Never use `@panic`, `unreachable`, or
  `catch unreachable` on fallible operations.
- Assertions must cover preconditions, postconditions, and invariants in both
  positive and negative space. Aim for at least as many assertions as
  functions. Do not add tautological assertions.

## 8086 semantic traps

Do not silently fix intentional 8086 quirks to match later x86 CPUs:

- `0x0F` is `POP CS`, not a two-byte opcode prefix.
- There is no SIB. Decode the 8086 ModR/M forms directly.
- `[BP+...]` defaults to SS, except direct `mod=00 rm=110`, which uses DS.
- Offset arithmetic wraps in 16 bits (`0xFFFF + 1 -> 0x0000`); physical
  addresses wrap in 20 bits.
- Shifts and rotates use the full 8-bit `CL` count; do not mask it to 5 bits.
- `INC` and `DEC` do not modify CF.
- Rotate-through-carry, BCD (`DAA`, `DAS`, `AAA`, `AAS`, `AAM`, `AAD`),
  multiply/divide, and shift/rotate flag behavior must match `DECISIONS.md`.
- `DIV`/`IDIV` and `AAM 0` faults push the faulting instruction's address;
  `INT3`, `INTO`, software `INT`, and single-step push the next address.
- TF is sampled before the instruction. An `INT`, exception, or interrupt does
  not also generate a single-step trap.
- Ports wrap at 16 bits. The monitor reserves port `00E9h` for output.
- Historical aliases such as `60-6F`, `C0/C1`, `C8/C9`, `82`, `D6`, and `F1`
  are documented in `DECISIONS.md`; keep them covered by tests.
- Do not reintroduce undefined register fields for `8C/8E`, `C6/C7`, or `8F`
  without checking the 8086-specific behavior.
- Prefix decoding accepts at most 15 prefixes; exceeding the limit returns
  `error.PrefixTooLong`.

## Zig 0.17.1 rules

- The project has no external dependencies; use Zig `std` only.
- Do not rely on APIs from older Zig versions. Check `zig env` to find the
  local `std` source tree and verify signatures before using an API.
- `usingnamespace` no longer exists.
- `std.ArrayList` is unmanaged: initialize with `.empty` and pass the allocator
  to each operation.
- Prefer explicit casts (`@intCast`, `@truncate`, `@bitCast`). Avoid
  `@ptrCast`.
- Keep the CPU core free of allocation and dynamic dispatch.
- Test new instruction behavior in the table-driven harness, with both 8-bit
  and 16-bit variants where applicable.

## Code style

Follow TigerStyle in full: <https://tigerstyle.dev/>. The complete rule list
is maintained at
<https://github.com/tigerbeetle/tigerbeetle/blob/main/docs/TIGER_STYLE.md>.
Where the rules below restate a TigerStyle rule, they are project-specific
clarifications, not a replacement.

TigerStyle priorities are Safety > Performance > Experience. Prefer explicit,
simple, and provable code over clever or compact code.

- Functions: at most 70 lines; aim for 35.
- Files: keep below about 700 lines; split by responsibility when needed.
- Columns: 100 columns maximum.
- `snake_case` for functions and values; `TitleCase` for types.
- Qualifiers go from most significant word to least significant word, for
  example `flag_carry`.
- Avoid abbreviations except established 8086 vocabulary (`ax`, `al`, `cs`,
  `ip`, `modrm`, `flags`).
- Always use braces; no single-line `if` or `for` statements. Prefer early
  return and continue over nested conditions.
- Comments explain why and state invariants; do not restate the code.
- Prefix architecture explanations with `// 8086:`.
- Use `Ref:` comments with manual title, section, and printed page label for
  architectural claims. Do not use PDF page indices.
- No TODOs, stubs, dead code, or pseudo-code.

## Where changes belong

- State, flags, memory, ports, `Cpu.step()`: `src/cpu.zig`.
- Prefixes and their bounds: `src/prefix.zig`.
- ModR/M and operand access: `src/operand.zig`.
- Opcode dispatch and ranges: `src/execute.zig` and
  `src/ops_support.zig`.
- ALU, multiply/divide: `src/arithmetic.zig`; BCD adjustment:
  `src/bcd.zig`; shifts/rotates: `src/shift.zig`; group application:
  `src/ops.zig`.
- Branches, calls, returns, flags instructions: `src/control.zig`.
- Interrupts, IRET, flag transfers: `src/interrupt.zig`.
- Moves, stack, segments, LEA/LDS/LES: `src/data.zig`.
- String operations and repetition: `src/string.zig`.
- Monitor and INT 10h handler: `src/main.zig`.
- Tests: add `test` blocks and vectors to the module they exercise. The shared
  harness is `src/test_harness.zig`; the coverage helpers are in
  `src/test_coverage.zig`; `src/tests.zig` aggregates the test roots.
- Architecture and intentional semantic decisions: `ARCHITECTURE.md` and
  `DECISIONS.md`.

## Test requirements

- Keep tests table-driven with `TestVector`-style cases.
- Test one instruction family per test and cover both operand sizes.
- Assert the complete flag state, not just the result. AF and PF are common
  regressions.
- Every opcode byte needs a behavioral vector; the 256-byte sweep is only a
  decode-safety check.
- Preserve the 256-byte opcode sweep and the hand-assembled known-answer test.
- Keep tests in the module they exercise; update `src/tests.zig` only when
  adding a new test root.
- Do not hardcode a test count in documentation; the suite changes.

## CI and supply chain

- `.github/workflows/ci.yml` tests Ubuntu, Windows, and macOS, then
  cross-compiles all five release targets.
- Pin GitHub Actions to a full commit SHA with a version comment. Never use a
  floating tag such as `@v7`.
- Keep `persist-credentials: false` and `submodules: false` in checkout steps.
- Keep default permissions at `contents: read`; do not add write permissions
  to pull-request jobs. Release jobs run only for `v*` tags and do not execute
  checked-out project code.
- Verify the official Zig archive SHA-256 before extraction. If the Zig
  version changes, update every platform hash from the official download
  index.
- Preserve per-artifact SHA-256 checksums, the aggregate `SHA256SUMS`, and
  build-provenance attestations.
- Do not use `pull_request_target` without an explicit security review.

## Working agreement

- Preserve existing user changes unless explicitly asked to replace them.
- Find callers and tests before changing behavior; update every affected path.
- Do not commit, push, or open a pull request unless the user explicitly asks.
- Keep source code, comments, and repository documentation in English.
  Reply to the user in the language of their message.
- The project is GPLv3. The PDFs in `docs/references/` are historical Intel
  publications and are not relicensed under GPLv3.
- Before finishing, run the relevant checks and report exactly what was
  changed, how it was verified, and any remaining uncertainty.
