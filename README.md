# CoCo 3 Memory Tester (128K – 8MB)

A graphical RAM tester for the Tandy Color Computer 3, written in 6809 assembly.
It runs in the GIME 320×200 16-colour mode and shows every 8K block on a map.

![Menu](docs/menu.png)

## Running

Attach `dist/MEMTEST.DSK` and type:

```
RUN"MEMTEST"
```

or `LOADM"MEMTEST":EXEC`.

The program takes over the machine. Use reset to return to BASIC.

## Supported memory

| Size | Hardware | How the extra RAM is reached |
|------|----------|------------------------------|
| 128K / 512K | stock GIME | 6-bit MMU pages |
| 1MB – 2MB | Disto-style boards | MMU register bits 7:6 |
| up to 8MB | NoCan3-style boards | `$FF9B` bits 5:4, latched on the next MMU write |

Size is detected at start-up in 512K steps. Eight tags are written across the first block of each bank. A bank counts as present if at least 5 come back, so one bad cell can't hide it. Banks 0–3 are probed with the MMU bits only, with `$FF9B` left at 0. Banks 4–15 are probed through `$FF9B` only once all four answer. The menu's bottom line, for example `BANKS:++--  + OK  - MISSING`, has one symbol per 512K bank: `+` means all 8 tags came back, `-` means none did (bank absent or folding onto another), and a digit 1–7 means it answered only partly (suspect bad cells). Up to 2MB shows 4 symbols; 16 appear only when memory above 2MB is found. A healthy 2MB board shows `++++`. The board with a dead bank bit 7 showed `++--`. Video always stays in bank 0.

Forcing a larger size is safe. Each pass begins with an alias check: any block that folds onto the program or screen RAM is marked bad and skipped. The uniqueness test then blames the block whose signature appeared somewhere else, so on a board that only decodes 1MB, banks 2–3 turn red, not banks 0–1.

## Menu

| Option | Values |
|--------|--------|
| CPU speed | 0.89, 1.79 or 2.86 MHz. 2.86 is GIME-Z turbo (writes `$5A` to `$FFD9`), offered only when turbo is detected |
| 6309 native mode | Off / On. Available only when a 6309 is detected; works with any speed |
| Passes | Continuous, 1, 2, 5, 10, 25, 100 |
| Stop after errors | Never, 1, 10, 100, 1000. When reached the run pauses with `ERR LIM` |
| Memory size | AUTO (detected), or force 128K–8192K to test past what was detected |
| First / last 512K bank | Limits the run to a range of banks |
| Tests | Each test can be switched on or off |

The menu shows the CPU (6809/6309), the GIME type, and the measured clock for the current setting. The run screen also shows the measured clock, plus `NAT` when 6309 native mode is on. The clock is measured with 6809 cycle timing against the video frame, so native mode doesn't inflate it.

GIME type is shown as `GIME86` or `GIME87`. `-XYZ` is added (for example `GIME87-XYZ`) when turbo works, which means an FPGA replacement such as GIME-X/Y/Z rather than an original chip.

**GIME 86/87 detection:** a timer value N runs N+2 ticks on an '86 GIME and N+1 on an '87. Timer events are counted over 8 video fields at N=100 and N=200. The extra tick comes from the ratio of the two counts: k = (200·c2 − 100·c1)/(c1 − c2). Only GIME timing is involved (the timer and the field), so the CPU clock cancels out. That matters on FPGA GIMEs, whose CPU clock isn't exactly half the timer clock. The CPU IRQ stays masked, and the flag is polled and acknowledged through `$FF92`. An FPGA GIME reports whichever timer behaviour it copies. On real hardware an original GIME87 read GIME87. A GIME-Z read GIME87-XYZ (counts 4749/2387, against 4749/2386 expected for an '87), matching MemTest2023.

**GIME-Z detection:** a 13-cycle loop is counted over one video field. Field sync comes from the PIA0 CB1 flag (`$FF03` bit 7), so no interrupts are needed. This is done at Fast, then again after writing `$5A` to `$FFD9`. If the second count is more than 1.25× the first, turbo works. On a 50 Hz machine the MHz readout is corrected using the measured field length.

Use the arrow keys to select (UP/DOWN) and change (LEFT/RIGHT) options, and ENTER to start.

## Keys during a run

| Key | Action |
|-----|--------|
| SPACE or P | Pause / resume |
| BREAK | Back to the menu |
| S | Cycle the CPU speed (0.89 → 1.79 → 2.86 MHz) |

When a run finishes, press SPACE to run again, or BREAK/ENTER for the menu.

## Tests

0. **Alias check:** no block may fold onto the program or screen blocks.
1. **Address uniqueness:** writes a signature to every block, then checks them all. This finds MMU, bank-select and address-line aliasing.
2. **March 00/FF:** up(w0), up(r0,w1), down(r1,w0), up(r0).
3. **March 55/AA:** the same march with checkerboard data.
4. **Address data:** each word holds its own address XOR a per-block key, followed by the inverse.

The four video blocks (`$30–$33`) are copied to a known-good block, tested, and then restored.
The program's own blocks (`$38–$39`) are marked SYS and are not tested.

Errors show the 23-bit physical address, the byte written and the byte read.

![2MB run in the emulator with one injected stuck bit in bank 2](docs/run-2mb-fault.png)

## Building

```
make
```

Needs Python 3 only. `tools/asm6809.py` is a small built-in 6809 assembler.
The source uses standard Motorola syntax, so it should also assemble with lwasm.

## Testing

`tools/emu6809.py` is a 6809 emulator with a GIME MMU model for 128K, 512K, Disto 1/2MB and NoCan3 4/8MB.
It also supports keyboard input and stuck-bit fault injection, and saves screenshots.

```
python3 tests/tA.py    # 2MB: menu, limits, injected fault, stop on error
python3 tests/tB.py    # 8MB pause, 128K single pass (needs Pillow)
python3 tests/tGime.py # GIME86/87 (NTSC+PAL) and -XYZ detection
python3 tests/tSize.py # size detection, bad tag cell, forced 2048K on a 1MB board
```

## Real hardware results

Tested on a CoCo 3 with a 6309 and a GIME87. The program detected the CPU, the GIME revision and the 1.79/0.89 MHz clocks correctly. 6309 native mode worked.

With a 2MB upgrade whose bank-select bit 7 was not getting through, AUTO detected 1024K. Forcing 2048K turned banks 2–3 completely red: every block there aliases onto banks 0–1. A Triad 2MB board in the same machine worked.

An Athena board with a GIME-Z and a Triad 2MB board read `GIME87-XYZ`, 2.86 MHz at turbo, `RAM:2048K` and `BANKS:++++`.

![2MB board with a dead bank bit](docs/realhw-2mb-bank-bit7-fault.jpg)

Tell-tale patterns:
- **Whole 512K rows red, last error in that bank:** a bank-select line isn't reaching the RAM. Check the bank header and cable, the latch for that data bit, and the RAM's top address line.
- **Scattered red blocks:** RAM cells or chips. The LAST ERROR line shows the 23-bit address and which bits differ.
- **Errors only at the higher clock:** timing margin, not bad RAM.

## Credits

Thanks to **Glen Hewlett (Nowhere Man)** for [MemTest2023+](https://github.com/nowhereman999/CoCo3_MemTest2023), the CoCo 3 memory tester used as the reference while developing this one. Thanks also to **John Kowalski (Sock Master)** for his GIME register reference. See [LICENSING.md](LICENSING.md#credits) for details.

## License

Copyright (c) 2026 Daniel Spears. Software is licensed under GPL-3.0-or-later and documentation under CC BY-SA 4.0. See [LICENSING.md](LICENSING.md).
