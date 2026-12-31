# Reference manuals

This directory contains historical Intel 8086 documentation used as
architectural reference material. The PDFs are Intel publications and are not
relicensed under the project's GPLv3 license.

For a guided tour of the emulator, start with
[`../guide/README.md`](../guide/README.md).

| File | Pages | Description |
| --- | ---: | --- |
| `Intel_8086_Family_Users_Manual_1979.pdf` | 748 | Intel 8086 Family User's Manual, order 9800722-03, October 1979. Primary reference for the 8086 architecture, instruction set, opcodes, bus operation, and family data sheets. |
| `Intel_8086_8088_Programmers_Reference_1983.pdf` | 550 | iAPX 86/88/186/188 Programmer's Reference, order 210911-001, 1983. Instruction-set and programmer's reference; includes 8086/8088 and later family extensions. |
| `Intel_8086_8088_Hardware_Reference_1985.pdf` | 353 | iAPX 86/88, 186/188 User's Manual: Hardware Reference, order 210912-001, 1985. Hardware and system-design reference; includes 8086/8088 and later family parts. |
| `Intel_8086_Data_Sheet_231455-005.pdf` | 6 | Intel 8086 data sheet, order 231455-005. Electrical, pinout, and packaging summary. |
| `Intel_ASM86_Language_Reference_Manual_1985.pdf` | 404 | ASM86 Language Reference Manual, order 121703-003, March 1985. Assembly syntax and directives for 8086/8087/8088 development. |

## Sources

- 1979 family manual:
  <https://bitsavers.org/components/intel/8086/9800722-03_The_8086_Family_Users_Manual_Oct79.pdf>
- 1983 programmer's reference:
  <https://bitsavers.org/components/intel/80186/210911-001_iAPX86_88_186_188_Programmers_Reference_1983.pdf>
- 1985 hardware reference:
  <https://bitsavers.org/components/intel/8086/210912-001_iAPX_86_88_186_188_Users_Manual_1985.pdf>
- 8086 data sheet:
  <https://datasheets.chipdb.org/Intel/x86/808x/datashts/8086/231455-005.pdf>
- 1985 ASM86 manual:
  <https://bitsavers.org/pdf/intel/ISIS_II/121703-003_ASM86_Language_Reference_Manual_Mar85.pdf>

## Citations in the source

Comments in `src/` cite these documents with `Ref:` and printed page labels
such as `p. 2-7`, not PDF page indices. The main short titles are
`Intel 8086 Family User's Manual (1979)`, `iAPX 86/88 Programmer's Reference
(1983)`, and `iAPX 86/88 Hardware Reference (1985)`.

## SHA-256

```text
2516d66cc75076d9ac9ee048e8420c09c35655fb25ed34dda6351a3ea4e0afff  Intel_8086_8088_Hardware_Reference_1985.pdf
7f33bead2b7111b6871b50f14368531b90c30d960ca47865c5b0d8aa5fb55ed2  Intel_8086_8088_Programmers_Reference_1983.pdf
4717d8de93109ab3c7199274b665b6bc7b6d843baef2691d8e54bd725b58ca55  Intel_8086_Data_Sheet_231455-005.pdf
717194ec03520d6499a40523abdfd4ed15a2b8ccc45a21c653e2b443c248664c  Intel_8086_Family_Users_Manual_1979.pdf
a91ad945e71625cd6425f036a28faa20bbc9f57344bb107031b333b4e34fcf32  Intel_ASM86_Language_Reference_Manual_1985.pdf
```
