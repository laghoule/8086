# Architecture

## Overview

The project separates the pure processor (`cpu`) from the demonstration
program (`monitor`). The CPU module makes no system calls, performs no
allocation, and contains no dynamic state. The caller owns both the 1 MiB
memory slice and the fixed 64 KiB `PortBus`; `Cpu` stores only a slice and a
pointer to them, so `IN` and `OUT` remain deterministic without embedding or
copying the port array.

```text
+---------------------------------------------------------------+
| Cpu                                                           |
|                                                               |
|  +----------------------+       +--------------------------+  |
|  | Registers            |       | flags: u16              |   |
|  | ax bx cx dx          |       | CF PF AF ZF SF TF IF DF |   |
|  | si di bp sp          |       | OF + reserved bits      |   |
|  | ip cs ds es ss       |       +--------------------------+  |
|  +----------------------+                                     |
|                                                               |
|  +----------------------+       +--------------------------+  |
|  | memory: []u8         |       | ports: *PortBus          |  |
|  | 1,048,576 bytes      |       | 65,536 fixed bytes       |  |
|  | owned by the caller  |       | owned by the caller      |  |
|  +----------------------+       +--------------------------+  |
|                                                               |
|  halted: bool             nmi_pending: bool                   |
+---------------------------------------------------------------+
```

Memory is a slice (`[]u8`) of exactly `memory_bytes` bytes, allocated by the
caller. The `PortBus` is also caller-owned; `Cpu` holds a pointer to it and
never copies the 64 KiB array when initialized. Architectural state fields
are fixed-width integers (`u8`, `u16`, `u32`); `usize` appears only at
slice-index boundaries.

## Memory addressing

```text
physical address = ((segment << 4) + offset) & 0xFFFFF
```

The addition is performed in 20 bits. Two distinct wrap-around rules are
modeled:

1. `offset + 1` in a word access is computed in `u16` with `+%`; therefore
   `0xFFFF + 1` becomes `0x0000` inside the same segment.
2. The resulting physical address is masked to 20 bits; `FFFF:0010` thus
   points to physical address `00000`.

## Decode and execution

```text
Cpu.step()
  |
  +--> NMI pending ? ------> push FLAGS/CS/IP, vector 2
  |
  +--> halted ? -----------> Step{ .halted }
  |
  +--> cpu_prefix.fetch_prefixes()
  |      segments 26/2E/36/3E, LOCK F0/F1, REP F2/F3
  |      (at most 15 prefixes, otherwise PrefixTooLong)
  |
  +--> cpu_execute.execute_opcode()
  |      switch on the opcode byte
  |        -> execute_00_3f ... execute_f0_ff
  |        -> cpu_operand.decode_modrm()
  |        -> cpu_ops / cpu_arithmetic
  |        -> cpu_control / cpu_data / cpu_string
  |
  +--> result: normal, halted, or interrupt
  |
  +--> Was TF set before the instruction ?
         yes: push FLAGS/CS/IP, vector 1
```

The top-level switch is in `src/cpu_execute.zig`. Its ranges are split into
functions shorter than 70 lines; every function keeps an
`else => error.IllegalOpcode`, even though the original 8086 has no true
illegal-opcode exception. Every useful byte is handled, including the
historical aliases and the undocumented group-2 `/6` SETMO/SETMOC forms.

### Prefixes

- `26`, `2E`, `36`, `3E`: segment override for ES, CS, SS, DS.
- `F0`, and its undocumented 8086 alias `F1`: LOCK, consumed without effect.
- `F2`, `F3`: REPNE and REP; the last repetition prefix wins.
- Prefixes are read before the opcode in a loop bounded to 15 bytes.

### ModR/M

`cpu_operand.decode_modrm` implements the 8086's 24 memory modes, without SIB.
The combinations `[BX+SI]`, `[BX+DI]`, `[BP+SI]`, `[BP+DI]`, `[SI]`, `[DI]`,
`[BP+disp]`, `[BX+disp]`, direct addressing, and signed displacements are
covered. The default segment is SS whenever `BP` participates in the address,
except for the direct address `mod=00 rm=110`, which remains in DS.

## Flags

| Bit | Flag | Meaning |
| --- | --- | --- |
| 0 | CF | carry |
| 2 | PF | parity of the low byte of the result |
| 4 | AF | auxiliary carry (low nibble) |
| 6 | ZF | zero result |
| 7 | SF | sign |
| 8 | TF | single-step trap |
| 9 | IF | interrupt enable |
| 10 | DF | string direction |
| 11 | OF | signed overflow |

Bits 1 and 12-15 always read as 1 on the 8086; bits 3 and 5 are not
implemented. `Cpu.flags_set` always rebuilds this canonical form, including
after `POPF` or `IRET`.

## Interrupts

`Cpu.trigger_interrupt` performs the hardware sequence:

1. decrement SP and write FLAGS;
2. clear IF and TF;
3. write CS and then IP;
4. read IP and CS from the vector table at address `vector * 4`.

Divide error and `AAM 0` rewrite IP to the start of the faulting instruction
before the interrupt, as the 8086 does. The single-step trap (vector 1) is
evaluated after the instruction from TF as it was before that instruction.
The NMI is injected by `Cpu.request_nmi()` and wakes `HLT`.

## Files

| File | Responsibility |
| --- | --- |
| `src/cpu.zig` | state, memory, port bus, flags, `step` |
| `src/cpu_prefix.zig` | bounded prefix decoding |
| `src/cpu_execute.zig` | main switch and opcode ranges |
| `src/cpu_ops_support.zig` | groups, shifts, and support operations |
| `src/cpu_operand.zig` | ModR/M decoding and operand access |
| `src/cpu_arithmetic.zig` | ALU, multiply, divide |
| `src/cpu_bcd.zig` | BCD adjustment instructions |
| `src/cpu_shift.zig` | shifts, rotates, SETMO/SETMOC |
| `src/cpu_ops.zig` | arithmetic and logic group application |
| `src/cpu_control.zig` | jumps, calls, returns, flags |
| `src/cpu_interrupt.zig` | interrupts, IRET, flag transfers |
| `src/cpu_data.zig` | moves, stack, segments, LEA/LDS/LES |
| `src/cpu_string.zig` | string instructions and repetition |
| `src/main.zig` | monitor and INT 10h handler |
| `src/cpu_test_harness.zig` | shared test-vector harness |
| `src/cpu_test_coverage.zig` | shared opcode-coverage helpers |
| `src/cpu_tests.zig` | test-root aggregator |

## Monitor loop

The monitor loads a program at `1000:0000`, installs an INT 10h handler at
`0000:0400`, and registers it in vector `00040h`. The handler accepts
`AH=0Eh` and writes `AL` to port `00E9h`. After each step, the monitor reads
that port and copies the byte to its standard output. A program with no
argument is provided to demonstrate the complete path.
