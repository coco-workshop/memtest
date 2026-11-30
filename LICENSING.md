# Licensing: memtest

Copyright (c) 2026 Daniel Spears. This project is share-alike.

| What | License |
|---|---|
| Software: the 6809 source and font in `src/`, the built disk image in `dist/`, the Python tools in `tools/`, the tests in `tests/`, and the `Makefile` | GPL-3.0-or-later ([LICENSES/GPL-3.0.txt](LICENSES/GPL-3.0.txt)) |
| Documentation: `.md` files and the screenshots and photos in `docs/` | CC BY-SA 4.0 ([LICENSES/CC-BY-SA-4.0.txt](LICENSES/CC-BY-SA-4.0.txt)) |

Source files carry an `SPDX-License-Identifier` line.

**Source location:** https://github.com/coco-workshop/memtest

## Not covered

- **CoCo 3 hardware facts** (GIME registers, MMU and memory-board behaviour): facts, credited below where they came from.
- **MemTest2023+** by Glen Hewlett is a separate program. No code from it is included here.

## Names

"Tandy", "Color Computer" and "CoCo" belong to their owners. GIME-Z, Boomerang and Triad are the names of their makers' products. This project is *compatible with* the CoCo 3 and is not affiliated with any of them.

## Credits

- **Glen Hewlett (Nowhere Man, [nowhereman999](https://github.com/nowhereman999)):** author of [MemTest2023+](https://github.com/nowhereman999/CoCo3_MemTest2023), the CoCo 3 memory tester used as the reference while developing this one. Comparing results with it on real hardware led to better bank detection and alias handling. His approach of counting GIME timer events over many video frames led to the multi-frame '86/'87 check used here.
- **John Kowalski (Sock Master):** his GIME register reference documents the '86/'87 timer difference that the GIME revision check relies on.

## Giving credit

> Based on memtest by Daniel Spears, https://github.com/coco-workshop/memtest,
> licensed GPL-3.0-or-later (software) and CC BY-SA 4.0 (documentation).
