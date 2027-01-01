# 10 — Capstone: a hand-assembled program

## Goal

Bring the previous chapters together by tracing a complete 8086 program:
fetching bytes, updating registers and flags, taking a loop, storing a word,
and halting.

## The program

> **Reference:**
> [1979 manual](../references/Intel_8086_Family_Users_Manual_1979.pdf),
> "General Purpose Data Transfers", p. 2-31;
> "Addition", p. 2-35; "Logical", p. 2-38;
> "Iteration Control", p. 2-45; "Processor Halt", p. 2-29.

The known-answer program in `src/execute.zig` sums 1 through 10 and stores
the result at `2000h`:

```asm
mov cx, 10       ; B9 0A 00
xor ax, ax       ; 31 C0
loop_top:
add ax, cx       ; 01 C8
loop loop_top    ; E2 FC
mov [2000h], ax  ; 89 06 00 20
mov [2002h], al  ; A2 02 20
mov [2003h], ah  ; 88 26 03 20
hlt              ; F4
```

The bytes are placed at `1000:0000`. z8086 initializes `SS:SP` to
`0000:FFFE`; the test uses `SS:SP = 0000:1000`.

## Memory map

> **Reference:**
> [1983 reference](../references/Intel_8086_8088_Programmers_Reference_1983.pdf),
> section 3.6, p. 3-15 for memory operands.

```text
1000:0000 ──► B9 0A 00 31 C0 01 C8 E2 FC 89 06 00 20 A2 02 20 ...
             │  │     │  │  │  │  │  │     │  │  │     │  │
             │  │     │  │  │  │  │  │     │  │  │     │  └─ 20 (high)
             │  │     │  │  │  │  │  │     │  │  │     └─── 02 (low)
             │  │     │  │  │  │  │  │     │  └──┴───────── 20 00
             │  │     │  │  │  │  │  │     └─────────────── 06 (ModR/M)
             │  │     │  │  │  │  │  └──────────────────── 89 (MOV)
             │  │     │  │  │  │  └─────────────────────── FC (-4)
             │  │     │  │  │  └────────────────────────── E2 (LOOP)
             │  │     │  │  └───────────────────────────── C8 (ModR/M)
             │  │     │  └──────────────────────────────── 01 (ADD)
             │  │     └─────────────────────────────────── C0 (ModR/M)
             │  └───────────────────────────────────────── 31 (XOR)
             └──────────────────────────────────────────── B9 (MOV CX, imm16)

2000:0000 ──► 37 00    word 0037h (sum in AX)
2000:0002 ──► 37       AL copy
2000:0003 ──► 00       AH copy
```

The final bytes at `2000h` are:

```text
2000h: 37h 00h    word 0037h = 55
2002h: 37h        AL = 37h
2003h: 00h        AH = 00h
```

## Register trace

Starting with `AX=0`, `CX=10`:

```text
iteration   CX before   AX before   AX after
─────────   ─────────   ─────────   ────────
1           10          0000        000A
2            9          000A        0013
3            8          0013        001B
4            7          001B        0022
5            6          0022        0028
6            5          0028        002D
7            4          002D        0031
8            3          0031        0034
9            2          0034        0036
10           1          0036        0037
```

`LOOP` decrements `CX` after the body and jumps while `CX != 0`. The last
iteration leaves `CX=0` and falls through to the stores.

## Byte-by-byte execution

```text
IP     bytes          decode / effect
─────  ─────────────  ─────────────────────────────────────
0000   B9 0A 00       MOV CX, 000Ah
0003   31 C0          XOR AX, AX          -> AX=0, ZF=1, PF=1
0005   01 C8          ADD AX, CX          -> AX=000A
0007   E2 FC          LOOP 0005h          -> CX=9, IP=0005h
0005   01 C8          ADD AX, CX          -> AX=0013
...
0007   E2 FC          final LOOP          -> CX=0, IP=0009h
0009   89 06 00 20    MOV [2000h], AX     -> word 0037h
000D   A2 02 20       MOV [2002h], AL     -> byte 37h
0010   88 26 03 20    MOV [2003h], AH     -> byte 00h
0014   F4             HLT                 -> Step `.halted`
```

The final `IP` after fetching `HLT` is `0015h`.

## Why this program is a capstone

It combines nearly every chapter:

```text
MOV immediate       chapter 03
ModR/M memory       chapter 04
ADD/XOR flags       chapter 05
LOOP control flow   chapter 06
memory stores       chapter 04 + data
HLT step result     chapter 01
test vector         chapter 09
```

## Run and verify

Run the full suite, which includes this program:

```sh
zig build test --summary all
```

The test is named `known answer sums one through ten and stores bytes` in
`src/execute.zig`. It asserts:

```text
AX     = 0037h
CX     = 0000h
IP     = 0015h
memory[2000h] = 37h 00h
memory[2002h] = 37h
memory[2003h] = 00h
Step tag = halted
```

You can also assemble the same bytes into a file and run them through the
z8086, but the program does not write port `00E9h`; it only stores memory.

## Exercise

Modify the program to compute the sum of 1 through 5:

1. Change `B9 0A 00` to `B9 05 00`.
2. Predict the final `AX`: `000Fh`.
3. Predict the bytes at `2000h..2003h`: `0Fh 00h 0Fh 00h`.
4. Write a test vector for the modified program or update the known-answer
   expected values.
5. Run `zig build test --summary all`.

## Zig implementation

The capstone is the `known answer` test in
[`src/execute.zig`](../../src/execute.zig). Its program bytes are the source
for the trace above:

```zig
const program = [_]u8{
    0xB9, 0x0A, 0x00, // MOV CX, 10
    0x31, 0xC0, // XOR AX, AX
    0x01, 0xC8, // ADD AX, CX
    0xE2, 0xFC, // LOOP 0005h
    0x89, 0x06, 0x00, 0x20, // MOV [2000h], AX
    0xA2, 0x02, 0x20, // MOV [2002h], AL
    0x88, 0x26, 0x03, 0x20, // MOV [2003h], AH
    0xF4, // HLT
};
```

The test copies those bytes to `1000:0000`, runs until the `Step` tag is
`.halted`, and
asserts the final `AX`, `CX`, and `IP`. The stores above are the memory
result to inspect in a debugger or in an additional vector.


## Checkpoint

1. Why does `LOOP` jump to `0005h` when its displacement is `FCh`?
2. Which instruction initializes CF and OF to zero?
3. Which instruction writes `AX` to memory?
4. What is `AX` after the loop?
5. What is the final `IP` after `HLT`?

## Answers

1. `FCh` is the signed 8-bit value `-4`; after fetching `LOOP`, IP is at
   `0009h`, and `0009h - 4 = 0005h`.
2. `XOR AX, AX` clears CF and OF along with AF.
3. `MOV [2000h], AX` (`89 06 00 20`).
4. `0037h`, decimal 55.
5. `0015h`.
