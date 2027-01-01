# 02 — Memory and segmentation

## Goal

You should be able to convert a `segment:offset` pair into a 20-bit physical
address, explain both wrap-around rules, and identify which segment supplies
the default address for common operands.

## The physical-address formula

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf), "Segmentation", p. 2-10;
> "Physical Address Generation", p. 2-11;
> [1983 reference](../references/Intel_8086_8088_Programmers_Reference_1983.pdf),
> section 3.4, p. 3-6.

The 8086 forms a physical address by shifting the segment left by four bits
and adding the 16-bit offset:

```text
physical = ((segment << 4) + offset) & 0xFFFFF
```

The addition is performed in 20 bits. `Cpu.physical_address` in
`src/cpu.zig` implements exactly this:

```zig
const physical = (@as(u32, segment) << 4) + @as(u32, offset);
return physical & 0xFFFFF;
```

```text
segment (16 bits) ──► shift left 4 ──► 20-bit base
                                              │
offset (16 bits) ─────────────────────────────┤
                                              ▼
                                      add, then mask
                                         & 0xFFFFF
                                              │
                                              ▼
                                      physical address
                                      (0x00000..0xFFFFF)
```

The resulting address selects a byte in the 1 MiB memory slice.

## Zig implementation

The two functions in [`src/cpu.zig`](../../src/cpu.zig) that make the wrap
rules explicit are:

```zig
pub fn physical_address(segment: u16, offset: u16) u32 {
    const physical = (@as(u32, segment) << 4) + @as(u32, offset);
    return physical & 0xFFFFF;
}

pub fn read_memory16(self: *const Cpu, segment: u16, offset: u16) u16 {
    const low = self.read_memory8(segment, offset);
    const high = self.read_memory8(segment, offset +% 1);
    return @as(u16, low) | (@as(u16, high) << 8);
}
```

The `+%` in `offset +% 1` is intentional: it wraps the offset inside the
segment before the segment is added.

## Examples

| Logical address | Calculation | Physical address |
| --- | --- | ---: |
| `1000:0000` | `10000h + 0000h` | `10000h` |
| `1000:FFFF` | `10000h + FFFFh` | `1FFFFh` |
| `FFFF:0000` | `FFFF0h + 0000h` | `FFFF0h` |
| `FFFF:0010` | `FFFF0h + 0010h` | `00000h` |

The last row is the 20-bit wrap: the sum is `100000h`, then the mask keeps
the low 20 bits.

## Two wrap-around rules

The 8086 has two distinct wraps, and the emulator models both.

### 1. Word offset wrap

`read_memory16` reads the low byte at `segment:offset` and the high byte at
`segment:offset + 1`. The `+ 1` is performed in 16 bits with wrapping, so
`offset = FFFFh` wraps to `0000h` inside the same segment before the segment
is added again.

For example, a word read at `1000:FFFF` uses:

```text
low byte  -> 1000:FFFF -> physical 1FFFFh
high byte -> 1000:0000 -> physical 10000h
```

This is different from a 32-bit linear pointer that would read the next byte
at `20000h`.

### 2. Physical-address wrap

After the segment and offset are added, the result is masked to 20 bits:

```text
FFFF:0010 -> 100000h -> 00000h
```

This is the wrap that makes the end of the 1 MiB address space overlap the
beginning.

## Segment roles

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Memory Addressing Modes", pp. 2-68-2-71;
> "Stack Implementation", p. 2-14;
> [1983 reference](../references/Intel_8086_8088_Programmers_Reference_1983.pdf),
> section 3.6, p. 3-15;
> [1985 hardware](../references/Intel_8086_8088_Hardware_Reference_1985.pdf), Table 1-20, p. 1-43.

The four segment registers are used for different kinds of accesses:

| Segment | Typical use |
| --- | --- |
| CS | Instruction fetch through `CS:IP` |
| SS | Stack through `SS:SP` or `SS:BP` |
| DS | Default data segment for most memory operands |
| ES | Destination segment for string operations |

There are important defaults:

- Stack pushes and pops use `SS`.
- Instruction fetches use `CS`.
- `MOVS`, `CMPS`, and `LODS` may override the source segment with a segment
  prefix.
- The destination of `MOVS`/`CMPS` and the operand of `STOS`/`SCAS` remain
  in `ES`.
- An operand containing `BP` defaults to `SS`, except for the direct address
  form `mod=00, rm=110`, which uses `DS`.

These rules are implemented in `src/operand.zig`. The ModR/M decoder resolves
the effective address and default segment before the data helpers read or
write memory.

## Memory and I/O are separate spaces

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Input/Output Space", p. 2-16;
> [1983 reference](../references/Intel_8086_8088_Programmers_Reference_1983.pdf),
> section 3.5, p. 3-14.

The 64 KiB port bus is not memory-mapped. `IN` and `OUT` access it through
`PortBus`, while `MOV` and other memory operands access the 1 MiB memory
slice. Port `00E9h` is reserved by the monitor for teletype output.

A 16-bit port access reads or writes two adjacent ports in little-endian
order with 16-bit wrap-around. `PortBus` demonstrates the same wrap idea as
word memory access, but in port space.

## Read the code

- [`src/cpu.zig`](../../src/cpu.zig): `memory_bytes`, `PortBus`,
  `physical_address`, `read_memory8`, `write_memory8`, `read_memory16`, and
  `write_memory16`.
- [`src/operand.zig`](../../src/operand.zig): ModR/M address decoding and
  default segment selection.
- [`ARCHITECTURE.md`](../../ARCHITECTURE.md): memory addressing and decode
  flow.
- [`DECISIONS.md`](../../DECISIONS.md): segment-override and wrap decisions.

## The tests to inspect

- `src/cpu.zig`: `physical address wraps at twenty bits`.
- `src/operand.zig`: `sixteen-bit word access wraps inside a segment`.
- `src/operand.zig`: `ModRM addressing modes and segment defaults`.
- `src/operand.zig`: `IN and OUT use the stubbed port bus (part 1)`.

Read the expected addresses in those vectors and reproduce the calculations
by hand.

## Exercise

Calculate the physical addresses and segment choices for each item:

1. Byte read at `2000:0010`.
2. Byte read at `FFFF:0010`.
3. Word read at `1000:FFFF`: give the physical address of its low and high
   bytes.
4. Memory operand `[BP+SI]`: which segment is the default?
5. Memory operand `[1234h]` with `mod=00, rm=110`: which segment is the
   default?


## Checkpoint

1. Why is the physical address masked to 20 bits?
2. What happens to the high byte of a word read at offset `FFFFh`?
3. Which segment does `[BP]` use by default?
4. Why does direct addressing `[1234h]` use DS rather than SS?
5. Is port `00E9h` part of the 1 MiB memory slice?

## Answers

1. The 8086 has a 20-bit physical address bus, so the addition wraps at
   1 MiB.
2. Its offset wraps from `FFFFh` to `0000h` inside the same segment.
3. SS, because `BP` participates in the address.
4. The direct form has no `BP` register; `mod=00, rm=110` is the special
   direct-address encoding and keeps the DS default.
5. No. Ports are a separate 64 KiB I/O space accessed through `PortBus`.
