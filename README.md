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

Size is detected at start-up in 512K steps. Video always stays in bank 0.

## Menu

| Option | Values |
|--------|--------|
| CPU speed | Normal 0.89 MHz, Fast 1.79 MHz, Turbo 2.86 MHz (GIME-Z 3.2×: writes `$5A` to `$FFD9`; offered only when a GIME-Z is detected) |
| 6309 native mode | Off / On. Available only when a 6309 is detected; works with any speed |
| Passes | Continuous, 1, 2, 5, 10, 25, 100 |
| Stop after errors | Never, 1, 10, 100, 1000. When reached the run pauses with `ERR LIM` |
| First / last 512K bank | Limits the run to a range of banks |
| Tests | Each test can be switched on or off |

The menu shows the CPU (6809/6309), the GIME type, and the measured clock for the current setting.

**GIME-Z detection:** a 13-cycle loop is counted over one video field. Field sync comes from the PIA0 CB1 flag (`$FF03` bit 7), so no interrupts are needed. This is done at Fast, then again after writing `$5A` to `$FFD9`. If the second count is more than 1.25× the first, the chip is a GIME-Z. The MHz readout assumes 60 Hz, so a 50 Hz PAL machine reads about 20% high. Detection compares two measurements, so it works on PAL as well.

Use UP/DOWN to select, LEFT/RIGHT to change, and ENTER to start.

## Keys during a run

| Key | Action |
|-----|--------|
| SPACE or P | Pause / resume |
| BREAK | Back to the menu |
| S | Cycle the CPU speed (Normal → Fast → Turbo) |

When a run finishes, press SPACE to run again, or BREAK/ENTER for the menu.

## Tests

1. **Address uniqueness:** writes a signature to every block, then checks them all. This finds MMU, bank-select and address-line aliasing.
2. **March 00/FF:** up(w0), up(r0,w1), down(r1,w0), up(r0).
3. **March 55/AA:** the same march with checkerboard data.
4. **Address data:** each word holds its own address XOR a per-block key, followed by the inverse.

The four video blocks (`$30–$33`) are copied to a known-good block, tested, and then restored.
The program's own blocks (`$38–$39`) are marked SYS and are not tested.

Errors show the 23-bit physical address, the byte written and the byte read.

![2MB run with an injected fault](docs/run-2mb-fault.png)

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
```

So far it has been tested only in this emulator, not in XRoar or on real hardware.
