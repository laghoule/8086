# 05 — ALU and flags

## Goal

You should be able to explain how an arithmetic or logic instruction produces
its result, which flags it modifies, and why `INC`, `DEC`, BCD instructions,
shifts, and division have special rules.

## The ALU pipeline

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Arithmetic Instructions and Flags", p. 2-34;
> "Addition", p. 2-35; "Subtraction", p. 2-36.

Arithmetic instructions follow one shape:

```text
       left operand ──┐
                      ├──► operation ──► result 16 bits
      right operand ──┤        │
        carry in ─────┘        ▼
                         flags: CF PF AF ZF SF OF
```

`src/arithmetic.zig` computes the result and flags; `src/ops.zig` applies
the operation to decoded operands.

## Zig implementation

In [`src/arithmetic.zig`](../../src/arithmetic.zig), `add` computes the
wide result first, then derives each flag:

```zig
const wide_result: u32 = @as(u32, left_masked) +
    @as(u32, right_masked) + carry_value;
const result: u16 = @truncate(wide_result);
const masked_result = result & mask;
const carry = wide_result > @as(u32, mask);
const auxiliary = ((left_masked & 0x000F) +
    (right_masked & 0x000F) + @as(u16, @intFromBool(carry_in))) > 0x000F;
const sign_bit = sign_bit_for_width(bit_width);
const overflow = (((left_masked ^ masked_result) &
    (right_masked ^ masked_result) & sign_bit) != 0);
```

`src/ops.zig` maps the operation number to the primitive and skips the
write-back for `CMP` (`operation == 7`):

```zig
return switch (operation) {
    0 => arithmetic.add(cpu_state, left, right, false, bit_width, true),
    1 => blk: {
        const result = (left | right) & arithmetic.mask_for_width(bit_width);
        arithmetic.set_logic_flags(cpu_state, result, bit_width);
        break :blk result;
    },
    5 => arithmetic.subtract(cpu_state, left, right, false, bit_width, true),
    7 => arithmetic.subtract(cpu_state, left, right, false, bit_width, true),
    // ... remaining operations
};
```

The `operation == 7` write suppression is visible in `rm_register` and
`rm_immediate`: both call `apply_arithmetic`, then write only when
`operation != 7`.

## The eight arithmetic/logic operations

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf), "Logical", p. 2-38;
> "Bit Manipulation Instructions", p. 2-38.

The opcode's `reg` field (or bits 3–5 of the primary opcode) selects:

| Operation number | Operation | Flags |
| ---: | --- | --- |
| 0 | ADD | CF, PF, AF, ZF, SF, OF |
| 1 | OR | CF=0, OF=0, AF=0, PF, ZF, SF |
| 2 | ADC | like ADD, with CF input |
| 3 | SBB | like SUB, with CF input |
| 4 | AND | CF=0, OF=0, AF=0, PF, ZF, SF |
| 5 | SUB | CF, PF, AF, ZF, SF, OF |
| 6 | XOR | CF=0, OF=0, AF=0, PF, ZF, SF |
| 7 | CMP | like SUB, but no result write |

## How each flag is built

| Flag | Meaning in an arithmetic result |
| --- | --- |
| CF | carry out of the top bit, or borrow in subtraction |
| PF | parity of the low byte: set when the number of 1 bits is even |
| AF | carry/borrow between bit 3 and bit 4 |
| ZF | result is zero after masking to the operand width |
| SF | top bit of the masked result |
| OF | signed overflow, computed from the sign bits |

For logic operations, CF, OF, and AF are cleared. `set_logic_flags` calls
`set_data_flags` for PF, ZF, and SF.

## A worked example

`04 01` is `ADD AL, 01h`. Suppose `AL = 7Fh`:

```text
  0111 1111    (7Fh)
+ 0000 0001    (01h)
───────────
  1000 0000    (80h)
```

Result flags:

```text
CF = 0   no carry out of bit 7
AF = 1   low nibble F + 1 carries into bit 4
OF = 1   positive + positive gave a negative sign
ZF = 0   result is not zero
SF = 1   top bit is set
PF = 0   80h has one 1 bit (odd parity)
```

## INC and DEC preserve CF

`INC` and `DEC` use the same add/subtract flag logic but pass
`update_carry = false`. On the 8086, they deliberately leave CF unchanged:

```text
INC AX   changes: PF AF ZF SF OF
         keeps:   CF
```

## Signed and unsigned overflow

`OF` is not a copy of `CF`:

```text
7Fh + 01h = 80h   unsigned carry = 0, signed overflow = 1
FFh + 01h = 00h   unsigned carry = 1, signed overflow = 0
```

Add overflow is detected when the left and result signs differ from the
right sign. Subtract overflow uses the same idea with the original operands.

## Multiplication and division

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Multiplication", p. 2-36; "Division", p. 2-37;
> Table 2-21, p. 2-55.

```text
MUL r/m8       AL * operand     -> AX
MUL r/m16      AX * operand     -> DX:AX
IMUL r/m8      signed           -> AX
IMUL r/m16     signed           -> DX:AX
```

`MUL` and `IMUL` set CF and OF when the high half is needed. They leave AF,
PF, SF, and ZF unchanged.

```text
DIV r/m8       AX / operand     -> AL quotient, AH remainder
DIV r/m16      DX:AX / operand  -> AX quotient, DX remainder
IDIV r/m8/16   signed variants
```

`DIV` and `IDIV` leave flags unchanged. A zero divisor or a quotient that
does not fit raises divide error vector 0. The fault pushes the address of
the faulting instruction.

## BCD adjustments

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf), Table 2-21, pp. 2-51, 2-54.

The BCD instructions live in `src/bcd.zig`:

| Instruction | Role |
| --- | --- |
| DAA | adjust AL after packed BCD addition |
| DAS | adjust AL after packed BCD subtraction |
| AAA | adjust AX after unpacked BCD addition |
| AAS | adjust AX after unpacked BCD subtraction |
| AAM | AH = AL / base; AL = AL % base |
| AAD | AL = AH * base + AL; AH = 0 |

The original manual leaves several flags undefined. This project records its
deterministic choices in `DECISIONS.md`. In particular, `DAA` and `DAS`
preserve OF, and `AAM 0` faults with divide error vector 0.

## Shifts and rotates

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "Shifts", p. 2-39; "Rotates", p. 2-39;
> Table 2-21, pp. 2-65-2-66.

Group 2 encodes the operation in ModR/M `reg`:

| `reg` | Operation |
| ---: | --- |
| 0 | ROL |
| 1 | ROR |
| 2 | RCL |
| 3 | RCR |
| 4 | SHL/SAL |
| 5 | SHR |
| 6 | SETMO/SETMOC (undocumented 8086) |
| 7 | SAR |

The count is either `1` (`D0/D1`) or all 8 bits of `CL` (`D2/D3`). It is not
masked to five bits as on later x86 CPUs.

```text
count = 0  -> no operand change, no flag change
count > 0  -> perform count single-bit steps
count = 1  -> OF may also be updated
count > 1  -> OF is preserved
```

`SETMO` writes all ones and clears CF, OF, and AF. `SETMOC` with `CL=0`
leaves the operand and flags unchanged.

## Read the code

- [`src/arithmetic.zig`](../../src/arithmetic.zig): `add`, `subtract`,
  `set_data_flags`, multiply and divide.
- [`src/ops.zig`](../../src/ops.zig): `apply_arithmetic`, `rm_register`,
  `rm_immediate`.
- [`src/bcd.zig`](../../src/bcd.zig): DAA, DAS, AAA, AAS, AAM, AAD.
- [`src/shift.zig`](../../src/shift.zig): rotates, shifts, and SETMO.
- [`DECISIONS.md`](../../DECISIONS.md): undefined-flag choices.

## Verify

```sh
zig build test --summary all
```

Tests to read:

- `src/arithmetic.zig`: `arithmetic and logic vectors`, `MUL and IMUL byte
  and word`, `DIV and IDIV byte and word`.
- `src/bcd.zig`: `DAA and DAS adjust AL and CF AF ZF SF PF`.
- `src/shift.zig`: `rotate and shift families (part 1)` and
  `SETMO and SETMOC group 2 aliases`.
- `src/ops.zig`: `TEST family sets logic flags without writing`.

## Exercise

For each case, predict the result and the complete flag changes:

1. `AL=7Fh`, `ADD AL, 01h`.
2. `AL=FFh`, `ADD AL, 01h`.
3. `CF=1`, `AX=1234h`, `INC AX`.
4. `AX=8000h`, `SAR AX, 1`.
5. `AX=0001h`, `DIV 0` (describe the fault, not a quotient).
6. `AX=1234h`, `MOV CL, 0`, `SHL AX, CL`.


## Checkpoint

1. Why is OF not the same as CF?
2. Which two flags does `INC` deliberately preserve?
3. What flag does PF inspect?
4. How many bits of `CL` does a `D2/D3` shift use?
5. What happens on a divide error, and which IP is pushed?

## Answers

1. CF reports unsigned carry/borrow; OF reports signed overflow. A result can
   have one without the other.
2. CF is preserved; only the arithmetic flags other than CF change.
3. The parity of the low byte of the result: PF is set for an even number
   of 1 bits.
4. All eight bits of `CL`; the count is not masked on the 8086.
5. Vector 0 is loaded through the interrupt table; the fault pushes the
   address of the faulting instruction.
