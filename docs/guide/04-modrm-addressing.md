# 04 — ModR/M and effective addresses

## Goal

You should be able to decode any 8086 ModR/M byte into a register or memory
operand, compute its 16-bit offset, and choose the default segment. The
original 8086 has **no SIB byte**: every memory operand is one of the 24
`mod`/`rm` combinations below.

## The ModR/M byte

```text
 bit:   7 6   5 4 3   2 1 0
       ┌─────┬───────┬───────┐
       │ mod │ reg   │ rm    │
       └─────┴───────┴───────┘
```

- `mod = 11`: both operands are registers; no memory access.
- `mod = 00`, `01`, `10`: `rm` selects a memory addressing mode.
- `reg` selects a register operand, or an operation number for group opcodes.

## The eight `rm` modes

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Addressing Modes", pp. 2-68-2-71;
> Table 2-20, p. 2-51;
> [1983 reference](../references/Intel_8086_8088_Programmers_Reference_1983.pdf),
> section 3.6, p. 3-15;
> [1985 hardware](../references/Intel_8086_8088_Hardware_Reference_1985.pdf), Table 1-20, p. 1-43.

| `rm` | memory form | default segment |
| ---: | --- | --- |
| 0 | `[BX+SI]` | DS |
| 1 | `[BX+DI]` | DS |
| 2 | `[BP+SI]` | SS |
| 3 | `[BP+DI]` | SS |
| 4 | `[SI]` | DS |
| 5 | `[DI]` | DS |
| 6, `mod=00` | direct `[disp16]` | DS |
| 6, `mod=01/10` | `[BP+disp]` | SS |
| 7 | `[BX]` | DS |

The `mod` field also selects the displacement:

```text
mod=00 ──► no displacement (except rm=110: direct disp16)
mod=01 ──► signed 8-bit displacement
mod=10 ──► unsigned 16-bit displacement
mod=11 ──► register operand, no memory
```

All offset arithmetic wraps in 16 bits. For example, `[BX+SI]` with
`BX=FFFFh` and `SI=0002h` produces offset `0001h`.

## Decode path

```text
                  ModR/M byte
                       │
        ┌──────────────┼──────────────┐
        ▼              ▼              ▼
      mod=11         mod=00/01/10   reg field
   register form     memory form     register or
        │              │             group operation
        │              ▼
        │        decode_address()
        │         ├─ choose rm expression
        │         ├─ fetch displacement if needed
        │         ├─ default segment DS or SS
        │         └─ return offset + segment
        │              │
        └──────────────┴──► segment override?
                                  │
                                  ▼
                         effective operand
```

`decode_modrm` in `src/operand.zig` splits the byte and delegates memory
addressing to `decode_address`.

## Zig implementation

The implementation in [`src/operand.zig`](../../src/operand.zig) first
handles the register case, then computes an effective address:

```zig
const modrm_byte = cpu_state.fetch8();
const mod: u2 = @truncate(modrm_byte >> 6);
const reg: u3 = @truncate((modrm_byte >> 3) & 7);
const rm: u3 = @truncate(modrm_byte & 7);

if (mod == 3) {
    return .{ .mod = mod, .reg = reg, .rm = rm,
        .is_memory = false, .offset = 0, .segment = 0 };
}

const effective = decode_address(cpu_state, mod, rm);
const segment = prefix.segment_override orelse effective.segment;
```

Inside `decode_address`, the `rm=6` case makes the direct-address exception
visible:

```zig
6 => {
    if (mod == 0) {
        // 8086: mod=00 rm=110 is a direct 16-bit address, not [BP].
        offset = cpu_state.fetch16();
    } else {
        // 8086: [BP+disp] and [BP] default to SS, not DS.
        offset = cpu_state.registers.bp;
        segment = cpu_state.registers.ss;
        offset +%= fetch_displacement(cpu_state, mod);
    }
},
```

The other `rm` cases only choose the base/index registers and the default
segment; the common displacement fetch happens after the switch for every
`rm != 6`.

## Segment overrides

A segment prefix replaces the default segment for the memory operand:

| Prefix | Segment |
| --- | --- |
| `26` | ES |
| `2E` | CS |
| `36` | SS |
| `3E` | DS |

The override does not change the `rm` expression or the displacement; it only
replaces the segment used to turn the offset into a physical address.

## Example: `8A 46 05`

```text
8A 46 05
│  │  └── displacement: 05h
│  └───── ModR/M 46h = 01 000 110
└──────── opcode: MOV AL, r/m8
```

Decode the fields:

```text
mod = 01              memory with signed 8-bit displacement
reg = 000             destination AL
rm  = 110             [BP + disp] by default in SS
disp = 05h
```

Instruction:

```asm
mov al, [bp+05h]
```

If `SS=2000h` and `BP=0010h`, the physical address is:

```text
(2000h << 4) + 0010h + 0005h = 20015h
```

The byte is read from physical address `20015h` into `AL`.

## Example: a segment override

`26 8A 46 05` is the same instruction with an ES override:

```text
26       segment override: ES
8A       MOV AL, r/m8
46       mod=01, reg=AL, rm=[BP+disp8]
05       displacement
```

The effective offset is still `BP + 5`, but the segment is now `ES` rather
than the `SS` default for `BP`.

## Register forms

When `mod=11`, `rm` selects a register, like `reg`:

| `rm` | 8-bit | 16-bit |
| ---: | --- | --- |
| 0 | AL | AX |
| 1 | CL | CX |
| 2 | DL | DX |
| 3 | BL | BX |
| 4 | AH | SP |
| 5 | CH | BP |
| 6 | DH | SI |
| 7 | BH | DI |

For example, `88 C3` is `MOV BL, AL`:

```text
88       MOV r/m8, r8
C3       11 000 011: mod=11, reg=AL, rm=BL
```

## LEA is special

`LEA` (`8D /r`) uses the ModR/M address decoder but does **not** read memory.
It stores the 16-bit effective offset in the `reg` operand:

```text
LEA AX, [BX+SI+10h]
        │
        └── computed offset only -> AX
```

A memory form is required: `LEA` with `mod=11` returns `error.IllegalModRm`.

## The tests to inspect

- `src/operand.zig`: `ModRM addressing modes and segment defaults`.
- `src/operand.zig`: `sixteen-bit word access wraps inside a segment`.
- `src/operand.zig`: `illegal ModRM forms`.
- `src/operand.zig`: `opcode coverage: segment override prefixes`.

The first test walks all eight `rm` modes, displacement sizes, direct
addressing, segment defaults, overrides, and 16-bit wrap.

## Read the code

- [`src/operand.zig`](../../src/operand.zig): `decode_modrm`,
  `decode_address`, `fetch_displacement`, and operand accessors.
- [`src/data.zig`](../../src/data.zig): `lea`, `lds`, `les`, and MOV helpers.
- [`ARCHITECTURE.md`](../../ARCHITECTURE.md): ModR/M overview.

## Exercise

Decode each victim byte sequence:

1. `8B 46 10`
2. `88 5F 08`
3. `8D 87 34 12`
4. `26 8A 46 05`

State the `mod`, `reg`, `rm`, displacement, default segment, and final
operand form.


## Checkpoint

1. How many memory addressing combinations exist without a SIB byte?
2. When does `rm=110` mean `[BP]` rather than a direct address?
3. Which segment is the default for `[BP+SI]`?
4. What does `LEA` do with the computed offset?
5. Why does `B0 41` not need a ModR/M byte?

## Answers

1. Twenty-four: eight `rm` values across the three memory `mod` values.
2. Only when `mod` is `01` or `10`; `mod=00, rm=110` is direct
   `[disp16]`.
3. SS.
4. It writes the effective offset into the `reg` operand without reading
   memory.
5. `B0..BF` encode a register-immediate `MOV` directly in the opcode; there
   is no operand field to decode.
