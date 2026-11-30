# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Daniel Spears - https://github.com/coco-workshop/memtest

PY ?= python3

all: dist/MEMTEST.DSK

src/font.inc: tools/mkfont.py
	$(PY) tools/mkfont.py $@

build/MEMTEST.BIN: src/memtest.asm src/font.inc tools/asm6809.py
	mkdir -p build
	$(PY) tools/asm6809.py src/memtest.asm $@ build/memtest.lst

dist/MEMTEST.DSK: build/MEMTEST.BIN src/memtest.bas tools/mkdsk.py
	mkdir -p dist
	$(PY) tools/mkdsk.py $@ MEMTEST.BAS:0:1:src/memtest.bas MEMTEST.BIN:2:0:build/MEMTEST.BIN

clean:
	rm -rf build

.PHONY: all clean
