# 03 — Decoding an instruction

## Goal

You should be able to follow one instruction from the byte at `CS:IP` to the
state change it causes. In particular, you should be able to separate:

- prefix bytes;
- the opcode byte;
- an optional ModR/M byte;
- an optional displacement;
- an optional immediate value.

## The instruction stream

The 8086 fetches bytes one at a time. There is no separate "instruction
object" in memory: the decoder consumes bytes through `fetch8` and `fetch16`,
and each fetch advances `IP`.

```text
IP ──► [ byte 0 ] [ byte 1 ] [ byte 2 ] [ byte 3 ] ...
          │
          └── fetch8() returns the byte and advances IP by 1
```

A decoded instruction can be pictured as a sequence of optional pieces:

```text
┌─────────────┬────────┬──────────┬──────────────┬──────────────┐
│ prefixes    │ opcode │ ModR/M   │ displacement │ immediate    │
│ 0..15 bytes │ 1 byte │ 0..1 byte│ 0, 1, or 2 B │ 0..2 bytes   │
└─────────────┴────────┴──────────┴──────────────┴──────────────┘
```

Every piece is optional except the opcode. The opcode and its following
bytes decide whether the decoder expects a ModR/M byte, a displacement, an
immediate, or several of them.

## From `Cpu.step()` to dispatch

`Cpu.step()` is the outer loop around one instruction:

```text
Cpu.step()
   │
   ├── NMI pending? ──────► push FLAGS/CS/IP, vector 2
   │
   ├── halted? ───────────► return .halted
   │
   ├── save start IP and sample TF
   │
   ▼
fetch_prefixes()
   │  consume 0..15 prefix bytes
   ▼
execute_opcode(opcode, prefix, start_ip)
   │
   ├── decode ModR/M if the opcode needs it
   ├── fetch displacement / immediate if needed
   └── call the semantic helper
   │
   ▼
Step { .kind, .vector, .fault, .work }
   │
   ├── TF was set before the instruction? ──► vector 1
   ▼
return
```

The split matters: `prefix.zig` recognizes prefixes, `execute.zig` dispatches
the opcode, `operand.zig` decodes ModR/M, and the instruction-family modules
perform the state change.

## The prefix loop

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Instruction Set Reference Information", p. 2-48;
> "Bus Lock", p. 2-17; "Escape", p. 2-19;
> [1985 hardware](../references/Intel_8086_8088_Hardware_Reference_1985.pdf), Table 1-22, p. 1-46.

`fetch_prefixes` reads bytes until it sees a non-prefix byte:

```text
                  ┌──────────────────────────────┐
                  │ read one byte with fetch8()  │
                  └──────────────┬───────────────┘
                                 │
          ┌──────────────────────┼──────────────────────┐
          │                      │                      │
          ▼                      ▼                      ▼
  26/2E/36/3E               F0/F1                  F2/F3
  segment override          LOCK no-op             REPNE / REP
          │                      │                      │
          └──────────────────────┴──────────────────────┘
                                 │
                                 ▼
                         count < 15? ──► read another byte
                                 │
                                 ▼ no
                        return PrefixTooLong
```

The `else` branch is the opcode byte. The loop accepts at most 15 prefixes;
a sixteenth prefix is `error.PrefixTooLong`. The last segment override wins,
and the last `F2`/`F3` prefix wins.

## The dispatch tree

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Instruction Set Reference Information", pp. 2-48-2-68.

After prefixes are consumed, `execute_opcode` dispatches on the opcode byte.
The ranges are deliberately split into small functions:

```text
                         opcode byte
                              │
        ┌─────────────────────┼─────────────────────┐
        │                     │                     │
        ▼                     ▼                     ▼
     00..3F               40..7F               80..87
  arithmetic, stack,    INC/DEC, PUSH/POP,     group 1, TEST,
  segment, BCD          Jcc and aliases       XCHG
        │                     │                     │
        └─────────────────────┼─────────────────────┘
                              │
        ┌─────────────────────┼─────────────────────┐
        │                     │                     │
        ▼                     ▼                     ▼
     88..8F               90..9F               A0..AF
  MOV and LEA/XCHG      NOP, flags, CBW/CWD    accumulator moves,
                                              strings
        │                     │                     │
        └─────────────────────┼─────────────────────┘
                              │
        ┌─────────────────────┼─────────────────────┐
        │                     │                     │
        ▼                     ▼                     ▼
     B0..BF               C0..CF               D0..FF
  MOV immediate         RET / CALL / INT      shifts, I/O,
  and segment           / string returns      control, ESC
```

Each range handler contains a `switch`, and every handler has a defensive
`else => error.IllegalOpcode` branch. The original 8086 has no true
illegal-opcode exception; the branch is a safety net for the decoder.

## MOV register, immediate

The range `B0..BF` is a useful first decoder example because it has no
ModR/M byte:

```text
B0..B7  ->  MOV r8,  imm8
B8..BF  ->  MOV r16, imm16
```

The low three bits of the opcode select the register:

| Low bits | 8-bit register | 16-bit register |
| ---: | --- | --- |
| 0 | AL | AX |
| 1 | CL | CX |
| 2 | DL | DX |
| 3 | BL | BX |
| 4 | AH | SP |
| 5 | CH | BP |
| 6 | DH | SI |
| 7 | BH | DI |

For example:

```text
B0 41          MOV AL, 41h
B4 0E          MOV AH, 0Eh
B8 34 12       MOV AX, 1234h
```

The decoder subtracts the base (`B0h` or `B8h`), truncates the result to the
three-bit register index, fetches the immediate, and writes the register.
There is no ModR/M byte and no displacement.

## MOV with ModR/M

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "General Purpose Data Transfers", p. 2-31.

The `88..8B` opcodes add a ModR/M byte:

```text
88 /r   MOV r/m8,  r8
89 /r   MOV r/m16, r16
8A /r   MOV r8,    r/m8
8B /r   MOV r16,   r/m16
```

The ModR/M byte is split into three fields:

```text
 bit:   7 6   5 4 3   2 1 0
       ┌─────┬───────┬───────┐
       │ mod │ reg   │ rm    │
       └─────┴───────┴───────┘
         2 b    3 b     3 b
```

- `mod` chooses register or memory addressing and the displacement size.
- `reg` selects a register operand, or an operation in a group.
- `rm` selects the second register or the memory addressing mode.

For example, the three bytes:

```text
8B 46 10
│  │  └── displacement: 10h
│  └───── ModR/M: 46h = 01 000 110
│                         mod=01, reg=000, rm=110
└──────── opcode: 8Bh = MOV r16, r/m16
```

Decoding the ModR/M byte gives:

```text
mod=01  -> memory operand with an 8-bit displacement
reg=000 -> destination register AX
rm=110  -> [BP + disp8], default segment SS
disp=10h
```

So the instruction is:

```asm
mov ax, [bp+10h]
```

The effective address uses `SS` because `BP` participates in the address,
and the displacement is added as a 16-bit value. The result is:

```text
AX = memory16(SS:BP + 0010h)
IP = IP + 3
```

## Zig implementation

The immediate-register MOV form is implemented directly in `execute_b0_bf`
in [`src/execute.zig`](../../src/execute.zig):

```zig
0xB0...0xB7 => {
    const register: u3 = @truncate(opcode - 0xB0);
    cpu_state.set_register8(register, cpu_state.fetch8());
    return success();
},
0xB8...0xBF => {
    const register: u3 = @truncate(opcode - 0xB8);
    cpu_state.set_register16(register, cpu_state.fetch16());
    return success();
},
```

The ModR/M form starts in `decode_modrm` in
[`src/operand.zig`](../../src/operand.zig):

```zig
const modrm_byte = cpu_state.fetch8();
const mod: u2 = @truncate(modrm_byte >> 6);
const reg: u3 = @truncate((modrm_byte >> 3) & 7);
const rm: u3 = @truncate(modrm_byte & 7);

if (mod == 3) {
    return .{
        .mod = mod,
        .reg = reg,
        .rm = rm,
        .is_memory = false,
        .offset = 0,
        .segment = 0,
    };
}
```

The opcode switch itself is in `execute_opcode` in
[`src/execute.zig`](../../src/execute.zig): each opcode range calls a small
handler, and the handler either fetches more bytes or rejects the encoding
with `error.IllegalOpcode`.

## The fetch cursor

For the `8B 46 10` example, starting at `CS:IP = 1000:0100`:

```text
IP     byte    decoder action
──────────────────────────────────────
0100   8B      opcode: MOV r16, r/m16
0101   46      ModR/M: mod=01, reg=AX, rm=[BP+disp8]
0102   10      displacement: +10h
0103   ...     next instruction
```

The decoder does not need to know the instruction length in advance. Each
`fetch8` advances `IP`; by the time the semantic helper runs, `IP` points at
the next instruction. If decoding fails before a write, `Cpu.step()` restores
the saved `start_ip`.

## Verify in the tests

The relevant tests are colocated with the decoder:

- `src/prefix.zig`: `prefix bound returns PrefixTooLong`.
- `src/ops_support.zig`: `opcode coverage: MOV immediate register variants`.
- `src/operand.zig`: `ModRM addressing modes and segment defaults`.
- `src/operand.zig`: `MOV immediate and POP ignore ModR/M reg bits on 8086`.
- `src/execute.zig`: `opcode sweep decodes all 256 bytes without error`.

Run the suite:

```sh
zig build test --summary all
```

## Read the code

- [`src/prefix.zig`](../../src/prefix.zig): the bounded prefix loop.
- [`src/execute.zig`](../../src/execute.zig): `execute`, `execute_opcode`,
  and `execute_b0_bf`.
- [`src/ops_support.zig`](../../src/ops_support.zig):
  `execute_move_rm_register`.
- [`src/operand.zig`](../../src/operand.zig): `decode_modrm` and
  `decode_address`.
- [`ARCHITECTURE.md`](../../ARCHITECTURE.md): overall decode flow.

## Exercise

Decode each byte sequence by hand. State the instruction, the register or
memory destination, and the segment when memory is involved.

1. `B7 7F`
2. `8B 46 10`
3. `88 5F 08`
4. `CD 10`

Use the ModR/M layout and the register tables above. Then check your answers
against the decoder or a test vector.


## Checkpoint

1. Why does `fetch8` change `IP` while decoding?
2. What happens when a sixteenth prefix is read?
3. Which opcode range has no ModR/M byte?
4. In `8B 46 10`, why is the default segment SS?
5. What does `Cpu.step()` restore if decode fails before a write?

## Answers

1. Instruction bytes are consumed sequentially from `CS:IP`; every fetch
   advances the instruction pointer.
2. `fetch_prefixes` returns `error.PrefixTooLong`, and the decode error path
   restores the saved `IP`.
3. `B0..BF`, the register-immediate `MOV` forms shown above.
4. `rm=110` with `mod=01` selects `[BP+disp8]`, and `BP` defaults to SS.
5. The saved `start_ip` captured at the beginning of `Cpu.step()`.
