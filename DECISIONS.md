# Decisions and trade-offs

Every decision below is deliberate. Behaviors that the 8086 manual leaves
undefined are made deterministic so that tests can check every flag.

## Decoding

- `0x0F` is `POP CS` on the 8086, never a two-byte opcode prefix.
- `0x60-0x6F` are undocumented aliases of `Jcc 0x70-0x7F`.
- `0xC0` and `0xC1` are aliases of `RET imm16` and `RET`.
- `0xC8` and `0xC9` are aliases of `RETF imm16` and `RETF`.
- `0x82` is an alias of `0x80` (8-bit group 1).
- `0x8C` and `0x8E` use only the low two bits of the `reg` field to select
  ES, CS, SS, or DS, matching 8086 hardware.
- `0xC6`, `0xC7`, and `0x8F` ignore the ModR/M `reg` field; those bits are
  not part of the 8086 encoding.
- `0xD6` is `SALC`: `AL = 0xFF` when CF is set, otherwise `0x00`, without
  modifying flags.
- Group-2 `/6` is undocumented on the original 8086: `D0/D1 /6` is `SETMO`
  and `D2/D3 /6` is `SETMOC`. They write all ones; SETMOC with `CL = 0`
  leaves the operand and flags unchanged.
- `0xF1` is the undocumented 8086 `LOCK` prefix.
- The original 8086 has no illegal-opcode exception. The decode switch still
  returns `error.IllegalOpcode` in defensive branches and `error.IllegalModRm`
  for group combinations that are genuinely outside the specification (`LEA`
  with `mod=3`, `FF /3` or `/5` with `mod=3`, and similar forms).
- At most 15 prefixes are accepted before an opcode; beyond that,
  `error.PrefixTooLong`. This cap guarantees that no prefix loop is unbounded.
- Segment prefixes are resolved when they are read. A segment override does
  not apply to stack accesses or to interrupt-vector loading.

## Undefined flags

- `DAA` and `DAS` leave OF unchanged; CF, AF, SF, ZF, and PF are computed.
- `AAA` and `AAS` modify only AF and CF; the other flags are left unchanged.
  The 8086/8088 behavior is used: `AL` and `AH` are adjusted separately.
- `AAM` and `AAD` compute SF, ZF, and PF; CF, OF, and AF are left unchanged.
- `MUL` and `IMUL` compute CF and OF; AF, PF, SF, and ZF are left unchanged.
- `DIV` and `IDIV` modify no flags, including when they fail.
- For rotates and shifts, OF is updated only when the count is 1. For a count
  greater than 1, OF is preserved. The 8086 does not mask the count: `D2/D3`
  use all 8 bits of CL.
- A rotate or shift with a zero count modifies no flags.
- Arithmetic shift right sets OF to 0 when the count is 1.

## Strings

- REP/REPE use F3; REPNE uses F2. For `CMPS` and `SCAS`, the last F2/F3
  prefix determines the stopping condition; for the other string
  instructions, either prefix repeats until CX = 0.
- A repetition prefix with CX = 0 performs no iteration.
- The source of `MOVS`, `CMPS`, and `LODS` may be overridden by a segment
  prefix. The destination of `MOVS`/`CMPS` and the operand of `STOS`/`SCAS`
  always remain in ES.
- DF is applied to every increment/decrement of SI or DI, with 16-bit
  wrap-around.

## Interrupts and exceptions

- `INT n`, `INT3`, `INTO`, NMI, and divide error push FLAGS, CS, and IP,
  clear IF and TF, and then load the interrupt vector from the table at
  `00000h-003FFh`.
- `INT3` and `INTO` push the address of the next instruction. Divide error
  and `AAM 0` push the address of the faulting instruction.
- TF is sampled before the instruction. If TF was set, the single-step trap
  is raised after the instruction; if the instruction is an `INT`, an
  exception, or an interrupt, no second trap is generated.
- A `POPF` that clears TF therefore still traps after the current
  instruction; a `POPF` that sets TF traps only after the next instruction.
- The model has no maskable hardware interrupt source. IF is nevertheless
  stored, pushed, restored, and modified by CLI/STI. NMI is triggered
  explicitly by `Cpu.request_nmi()`.
- The interrupt shadow after `MOV SS`/`POP SS` is not modeled because no
  external maskable IRQ enters the core.
- `HLT` sets `halted`. A pending NMI wakes the processor. A second call to
  `step()` on a halted processor returns the `.halted` variant.

## Peripherals and external instructions

- The port bus is a caller-owned fixed 64 KiB `PortBus` referenced by `Cpu`,
  and cleared by `Cpu.reset()`. `Cpu.init` copies neither the memory slice nor
  the port bus. A 16-bit access reads or writes two ports in little-endian
  order with 16-bit wrap-around.
- LOCK is consumed as a documented no-op: there is no bus arbiter in this
  model.
- `WAIT` is a no-op: without a coprocessor or a TEST pin, there is nothing to
  wait for.
- `ESC` decodes and performs the memory read of its operand, but does nothing
  because no FPU is present.
- `PUSH SP` pushes the new value of SP (8086 behavior), and `POP SP` loads
  the popped word directly into SP.
- Port `00E9h` is reserved by the monitor for teletype output.

## Memory and monitor

- `Cpu.reset` does not clear memory: it belongs to the caller. The monitor
  and the test harness initialize it explicitly.
- The monitor loads a program at `1000:0000`, installs the INT 10h handler at
  `0000:0400`, and initializes SS:SP to `0000:FFFE`.
- The monitor's INT 10h handler accepts `AH=0Eh`, writes AL to port `00E9h`,
  and then executes `IRET`.
