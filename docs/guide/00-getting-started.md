# 00 — Getting started

## Goal

By the end of this chapter you should be able to explain how a character
printed by the demo program travels from emulated memory, through the 8086
core, through the INT 10h handler, and out of the monitor process.

## Run the demo

From the repository root:

```sh
zig build
zig build test --summary all
./zig-out/bin/z8086
```

The monitor should print:

```text
Hello from the Intel 8086!
```

The executable is `zig-out/bin/z8086`. The CPU core is in `src/cpu.zig`;
the monitor is a separate caller that allocates memory and performs host I/O.

## What the monitor sets up

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Input/Output Space", p. 2-16;
> [1983 reference](../references/Intel_8086_8088_Programmers_Reference_1983.pdf),
> section 3.5, p. 3-14.

The monitor performs four setup steps before executing the program:

1. It allocates a 1 MiB buffer with `allocator.alloc(u8, cpu.memory_bytes)`
   and clears it.
2. It installs the INT 10h handler at `0000:0400` and writes vector `10h`
   at physical addresses `00040h..00043h`.
3. If no program file is given, it writes the demo program at `1000:0000`.
4. It creates a `Cpu` with that memory and an empty port bus, then sets
   `CS:IP` to `1000:0000` and `SS:SP` to `0000:FFFE`.

The monitor loop calls `state.step()` until the CPU halts, a fault occurs,
or a safety limit is reached. After every step it reads port `00E9h`; a
non-zero byte is printed as a teletype character.

The monitor escapes non-printable bytes as `\xNN` and enforces limits on
`REP` work and output bytes. Those limits belong to the monitor, not to the
8086 architecture.

## The INT 10h handler

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Interrupt Pointer Table", p. 2-25;
> "Interrupt Procedures", p. 2-26.

The handler is eight hand-assembled bytes in `src/main.zig`:

```asm
cmp ah, 0Eh
jne iret
out 0E9h, al
iret:
iret
```

It compares `AH` with `0Eh`. If the value is not `0Eh`, it jumps directly
to `IRET`. Otherwise it writes `AL` to port `00E9h` and returns with `IRET`.
`IRET` restores FLAGS, CS, and IP after the interrupt.

The demo program is generated one character at a time. For each character it
builds this four-instruction sequence:

```asm
mov ah, 0Eh
mov al, character
int 10h
```

After the last character it appends `HLT` (`F4h`).

## Trace one character

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf), "Processor Halt", p. 2-29.

The first character is `H` (`48h`). Its demo bytes are:

```text
B4 0E    MOV AH, 0Eh
B0 48    MOV AL, 48h
CD 10    INT 10h
F4       HLT
```

Follow the architectural state:

| Step | Bytes | Architectural effect |
| --- | --- | --- |
| 1 | `B4 0E` | `AH = 0Eh`; `IP` advances past the instruction |
| 2 | `B0 48` | `AL = 48h` (`'H'`) |
| 3 | `CD 10` | `INT 10h` pushes FLAGS, CS, IP and loads vector `10h` |
| 4 | handler | `CMP AH, 0Eh`; branch not taken |
| 5 | handler | `OUT 0E9h, AL` writes `48h` to the port bus |
| 6 | monitor | reads port `00E9h` and prints `'H'` |
| 7 | handler | `IRET` restores the interrupted FLAGS, CS, IP |
| 8 | next demo bytes | execution continues with the next character |

The important separation is:

```text
┌──────────────────────────── host process ─────────────────────────────┐
│                                                                       │
│  memory (1 MiB slice)                 port bus (64 KiB)               │
│           │                                   │                       │
│           └───────────────┬───────────────────┘                       │
│                           ▼                                           │
│                    Cpu.step()  (pure: no stdout, no allocation)       │
│                           │                                           │
│                           └── state changes / writes port 00E9h       │
│                                                                       │
│  monitor: reads 00E9h after each step, formats the byte, writes stdout│
└───────────────────────────────────────────────────────────────────────┘
```

The monitor reads the port after each step, so it sees the byte written by
`OUT` on the step that executed that instruction.

## Zig implementation

The monitor loop in [`src/main.zig`](../../src/main.zig) creates the CPU,
steps it, and flushes the output port:

```zig
var ports: cpu.PortBus = .{};
var state = cpu.Cpu.init(memory, &ports);
state.registers.cs = program_segment;
state.registers.ip = program_offset;
state.registers.ss = stack_segment;
state.registers.sp = stack_pointer;

var cycle_count: u32 = 0;
while (cycle_count < cycle_count_max) : (cycle_count += 1) {
    const step = state.step() catch |err| {
        // ... report the CPU error
        return err;
    };
    work_count += @as(u64, step.work);
    flush_output(init, &state, &output_byte_count) catch |err| {
        // ... report an output-limit error
        return err;
    };
    if (step.kind == .halted) {
        return;
    }
}
```

The port read and host write are in `flush_output`:

```zig
const output = state.ports.read8(output_port);
if (output == 0) {
    return;
}
var buffer: [4]u8 = undefined;
const encoded = encode_output(output, &buffer);
try std.Io.File.writeStreamingAll(
    std.Io.File.stdout(),
    init.io,
    encoded,
);
```

See [`src/main.zig`](../../src/main.zig) for `main`, `flush_output`,
`install_handler`, and `encode_output`, and [`src/cpu.zig`](../../src/cpu.zig)
for `Cpu.init` and `Cpu.step`.

## An experiment

Create a tiny binary that prints `A` through INT 10h:

```sh
printf '\xB4\x0E\xB0\x41\xCD\x10\xF4' > /tmp/print-a.bin
./zig-out/bin/z8086 /tmp/print-a.bin
```

You should see:

```text
A
```

The bytes are:

```text
B4 0E    MOV AH, 0Eh
B0 41    MOV AL, 41h    ; 'A'
CD 10    INT 10h
F4       HLT
```

Try changing `41` to `1B` (the ESC byte). The monitor should print the
four-character sequence `\x1b` instead of sending a raw terminal escape.

## Read the code

Open these files with the chapter in mind:

- [`src/main.zig`](../../src/main.zig): `main`, `install_handler`,
  `load_demo_program`, `flush_output`, and `encode_output`.
- [`src/cpu.zig`](../../src/cpu.zig): `memory_bytes`, `Cpu`, and the start
  of `Cpu.step`.
- [`README.md`](../../README.md): build, monitor, and output-port overview.
- [`DECISIONS.md`](../../DECISIONS.md): monitor and interrupt choices.


## Checkpoint

1. Why does the CPU core not print characters itself?
2. Which port does the monitor reserve for output?
3. Where is the demo program loaded in memory?
4. What does `F4h` do to the monitor loop?
5. Why must the monitor read the output port after each step rather than
   only after the CPU halts?

## Answers

1. The CPU core is pure: it has no host I/O and no allocation. The monitor
   owns the process boundary and turns port writes into output.
2. Port `00E9h`.
3. At `1000:0000`.
4. It executes `HLT`, which makes the step result `.halted`; the monitor
   returns from its loop.
5. A program can write the port many times before halting. Reading it after
   each step preserves each byte in execution order.
