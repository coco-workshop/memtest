# Changelog

All notable changes to memtest. Versions follow vMAJOR.MINOR.PATCH.

## v1.0.0 (2026-12-01)

First release.

- Graphical RAM tester for the CoCo 3 in GIME 320×200 16-colour mode, with a map of every 8K block.
- Supports 128K, 512K, Disto-style 1–2MB and NoCan3-style up to 8MB. Size is detected in 512K banks and shown on the menu as `BANKS:++++  + OK  - MISSING`.
- Tests per pass: alias check, address uniqueness, March 00/FF, March 55/AA, and address data. Video RAM is tested by saving it to a known-good block first.
- Detects a 6809 or 6309, GIME '86 or '87 (`-XYZ` for FPGA GIMEs with turbo), and the measured CPU clock.
- Menu:
  - CPU speed 0.89 / 1.79 / 2.86 MHz (GIME-Z turbo), and 6309 native mode.
  - Number of passes and stop after N errors.
  - Memory size: AUTO, or forced to test beyond what was detected.
  - The range of 512K banks to test, and each test on or off.
- Run controls: pause, return to the menu, and change speed.
- Tested on real hardware: an original GIME87 with a 6309 and a Triad 2MB board; a faulty 2MB board with a dead bank-select bit; and an Athena with a GIME-Z and a Triad 2MB board.
