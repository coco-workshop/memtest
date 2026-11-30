#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Daniel Spears - https://github.com/coco-workshop/memtest
"""Minimal 6809 + CoCo 3 GIME memory model for testing memtest.bin.
Memory models: '128k', '512k', 'disto1m', 'disto2m', 'nocan8m'."""
import sys

class Machine:
    def __init__(s, model='512k', faults=None, gimez=False, cpu6309=False, rev=87, pal=False):
        s.model = model
        s.rev = rev                 # GIME revision: timer N runs N+2 ('86) / N+1 ('87) ticks
        s.field_us = (313 if pal else 263) * 228 / 3.579545   # GIME field length
        s.tmr_n = 0; s.tmr_next = None; s.tmr_flag = 0
        s.gimez = gimez
        s.mhz = 0.894886            # current CPU clock
        s.t_us = 0.0                # emulated time
        s.next_fs = s.field_us      # next field sync
        s.fsflag = 0
        s.nblocks = {'boomxb':256,'128k':16,'512k':64,'disto1m':128,'disto2m':256,'nocan4m':512,'nocan8m':1024}[model]
        s.ram = bytearray(s.nblocks * 8192)
        s.mmu = [0x38+i for i in range(8)] * 2
        s.xbank = 0
        s.io = bytearray(256)
        s.faults = faults or {}       # phys -> (and_mask, or_mask)
        s.cycles = 0
        s.keys = set()                # (row, col) pressed
    def phys_block(s, page):
        if s.model == '128k': return page & 15          # physical $30-$3F only
        if s.model == '512k': return page & 63
        if s.model == 'disto1m': return page & 127
        if s.model in ('disto2m', 'boomxb'): return page & 255
        return page & (s.nblocks - 1)
    def xlate(s, a):
        task = s.io[0x91] & 1
        page = s.mmu[task*8 + (a >> 13)]
        return s.phys_block(page) * 8192 + (a & 0x1FFF)
    def rd(s, a):
        a &= 0xFFFF
        if a >= 0xFF00:
            if a == 0xFF02:
                s.fsflag = 0
                return s.io[2]
            if a == 0xFF92:
                v = s.tmr_flag; s.tmr_flag = 0; return v
            if a == 0xFF03:
                return (s.io[3] & 0x7F) | s.fsflag
            if a == 0xFF00:
                v = 0xFF
                for r, c in s.keys:
                    if not s.io[2] & (1 << c): v &= ~(1 << r)
                return v
            return s.io[a & 0xFF]
        p = s.xlate(a)
        v = s.ram[p]
        if p in s.faults:
            am, om = s.faults[p]; v = (v & am) | om
        return v
    def wr(s, a, v):
        a &= 0xFFFF; v &= 0xFF
        if a >= 0xFF00:
            r = a & 0xFF
            if 0xA0 <= r <= 0xAF:
                hi = (s.xbank >> 4) & 3 if s.model.startswith('nocan') else 0
                val = v if s.model != '128k' and s.model != '512k' else v & 0x3F
                if s.model == 'boomxb' and s.xbank & 0x30:
                    # hypothetical board: non-zero $FF9B bits 5:4 replace bank bits
                    val = (v & 0x3F) | ((s.xbank & 0x30) << 2)
                s.mmu[r - 0xA0] = (hi << 8) | val
            if r == 0x9B: s.xbank = v
            if r in (0x94, 0x95):
                s.io[r] = v
                s.tmr_n = ((s.io[0x94] & 15) << 8) | s.io[0x95]
                ticks = s.tmr_n + (2 if s.rev == 86 else 1)
                s.tmr_period = ticks / 3.579545
                s.tmr_next = s.t_us + s.tmr_period if s.tmr_n and (s.io[0x91] & 0x20) else None
            if r == 0xD8: s.mhz = 0.894886
            if r == 0xD9: s.mhz = 2.863636 if (s.gimez and v == 0x5A) else (1.799 if s.gimez else 1.789773)
            s.io[r] = v
            return
        s.ram[s.xlate(a)] = v
    def video_phys(s, off):
        # video at physical $60000 in bank 0 ($FF9B low bits 0)
        p = 0x60000 + off
        if s.model == '128k': p = (p >> 13 & 15) * 8192 + (p & 0x1FFF)
        return s.ram[p]

class CPU:
    def __init__(s, m):
        s.m = m; s.a = s.b = s.dp = 0; s.x = s.y = s.u = s.s = s.pc = 0; s.cc = 0x50
    # flags
    C, V, Z, N, I, H, F, E = 1, 2, 4, 8, 16, 32, 64, 128
    @property
    def d(s): return (s.a << 8) | s.b
    @d.setter
    def d(s, v): s.a = (v >> 8) & 0xFF; s.b = v & 0xFF
    def rb(s, a): return s.m.rd(a)
    def rw(s, a): return (s.m.rd(a) << 8) | s.m.rd(a + 1)
    def wb(s, a, v): s.m.wr(a, v)
    def ww(s, a, v): s.m.wr(a, v >> 8); s.m.wr(a + 1, v)
    def fetch(s): v = s.m.rd(s.pc); s.pc = (s.pc + 1) & 0xFFFF; return v
    def fetchw(s): v = s.rw(s.pc); s.pc = (s.pc + 2) & 0xFFFF; return v
    def nz8(s, v):
        s.cc &= ~(s.N | s.Z | s.V)
        if v & 0x80: s.cc |= s.N
        if not v & 0xFF: s.cc |= s.Z
    def nz16(s, v):
        s.cc &= ~(s.N | s.Z | s.V)
        if v & 0x8000: s.cc |= s.N
        if not v & 0xFFFF: s.cc |= s.Z
    def getr(s, r):
        return [s.x, s.y, s.u, s.s][r]
    def setr(s, r, v):
        v &= 0xFFFF
        if r == 0: s.x = v
        elif r == 1: s.y = v
        elif r == 2: s.u = v
        else: s.s = v
    def ea_idx(s):
        pb = s.fetch(); r = (pb >> 5) & 3
        if not pb & 0x80:
            off = pb & 0x1F
            if off & 0x10: off -= 32
            return (s.getr(r) + off) & 0xFFFF
        t = pb & 0x1F
        if pb & 0x10: raise Exception('indirect at %04X' % s.pc)
        R = s.getr(r)
        if t == 0: s.setr(r, R + 1); return R
        if t == 1: s.setr(r, R + 2); return R
        if t == 2: s.setr(r, R - 1); return (R - 1) & 0xFFFF
        if t == 3: s.setr(r, R - 2); return (R - 2) & 0xFFFF
        if t == 4: return R
        if t == 5: return (R + (s.b - 256 if s.b & 0x80 else s.b)) & 0xFFFF
        if t == 6: return (R + (s.a - 256 if s.a & 0x80 else s.a)) & 0xFFFF
        if t == 8:
            o = s.fetch(); o = o - 256 if o & 0x80 else o; return (R + o) & 0xFFFF
        if t == 9: o = s.fetchw(); return (R + o) & 0xFFFF
        if t == 0xB: return (R + s.d) & 0xFFFF
        if t == 0xD: o = s.fetchw(); return (s.pc + o) & 0xFFFF
        raise Exception('bad postbyte %02X' % pb)
    def ea(s, mode):
        if mode == 1: return (s.dp << 8) | s.fetch()
        if mode == 2: return s.ea_idx()
        return s.fetchw()
    # arithmetic helpers
    def sub8(s, a, b, c=0):
        r = a - b - c
        s.cc &= ~(s.N | s.Z | s.V | s.C)
        if r & 0x80: s.cc |= s.N
        if not r & 0xFF: s.cc |= s.Z
        if (a ^ b) & (a ^ r) & 0x80: s.cc |= s.V
        if r < 0: s.cc |= s.C
        return r & 0xFF
    def add8(s, a, b, c=0):
        r = a + b + c
        s.cc &= ~(s.N | s.Z | s.V | s.C | s.H)
        if r & 0x80: s.cc |= s.N
        if not r & 0xFF: s.cc |= s.Z
        if ~(a ^ b) & (a ^ r) & 0x80: s.cc |= s.V
        if r > 0xFF: s.cc |= s.C
        if ((a & 15) + (b & 15) + c) > 15: s.cc |= s.H
        return r & 0xFF
    def sub16(s, a, b):
        r = a - b
        s.cc &= ~(s.N | s.Z | s.V | s.C)
        if r & 0x8000: s.cc |= s.N
        if not r & 0xFFFF: s.cc |= s.Z
        if (a ^ b) & (a ^ r) & 0x8000: s.cc |= s.V
        if r < 0: s.cc |= s.C
        return r & 0xFFFF
    def add16(s, a, b):
        r = a + b
        s.cc &= ~(s.N | s.Z | s.V | s.C)
        if r & 0x8000: s.cc |= s.N
        if not r & 0xFFFF: s.cc |= s.Z
        if ~(a ^ b) & (a ^ r) & 0x8000: s.cc |= s.V
        if r > 0xFFFF: s.cc |= s.C
        return r & 0xFFFF
    def push(s, v): s.s = (s.s - 1) & 0xFFFF; s.wb(s.s, v)
    def pull(s): v = s.rb(s.s); s.s = (s.s + 1) & 0xFFFF; return v
    def cond(s, c):
        cc = s.cc; C = cc & 1; V = (cc >> 1) & 1; Z = (cc >> 2) & 1; N = (cc >> 3) & 1
        return [True, False, not (C or Z), bool(C or Z), not C, bool(C), not Z, bool(Z),
                not V, bool(V), not N, bool(N), N == V, N != V, (not Z) and N == V, bool(Z) or N != V][c]
    def memop(s, code, v):
        """returns new value or None (no write) for NEG..CLR group"""
        if code == 0: r = s.sub8(0, v); return r
        if code == 3: r = (~v) & 0xFF; s.nz8(r); s.cc |= s.C; return r
        if code == 4:
            s.cc = (s.cc & ~(s.N | s.Z | s.C)) | (v & 1); r = v >> 1
            if not r: s.cc |= s.Z
            return r
        if code == 6:
            c = s.cc & 1; r = (v >> 1) | (c << 7)
            s.cc = (s.cc & ~(s.N | s.Z | s.C)) | (v & 1)
            if r & 0x80: s.cc |= s.N
            if not r: s.cc |= s.Z
            return r
        if code == 7:
            r = (v >> 1) | (v & 0x80)
            s.cc = (s.cc & ~(s.N | s.Z | s.C)) | (v & 1)
            if r & 0x80: s.cc |= s.N
            if not r: s.cc |= s.Z
            return r
        if code == 8:
            r = (v << 1) & 0xFF
            s.cc &= ~(s.N | s.Z | s.C | s.V)
            if v & 0x80: s.cc |= s.C
            if r & 0x80: s.cc |= s.N
            if not r: s.cc |= s.Z
            if ((v >> 7) ^ (v >> 6)) & 1: s.cc |= s.V
            return r
        if code == 9:
            c = s.cc & 1; r = ((v << 1) | c) & 0xFF
            s.cc &= ~(s.N | s.Z | s.C | s.V)
            if v & 0x80: s.cc |= s.C
            if r & 0x80: s.cc |= s.N
            if not r: s.cc |= s.Z
            if ((v >> 7) ^ (v >> 6)) & 1: s.cc |= s.V
            return r
        if code == 0xA:
            r = (v - 1) & 0xFF; old = s.cc & s.C; s.nz8(r)
            if v == 0x80: s.cc |= s.V
            return r
        if code == 0xC:
            r = (v + 1) & 0xFF; s.nz8(r)
            if v == 0x7F: s.cc |= s.V
            return r
        if code == 0xD: s.nz8(v); return None
        if code == 0xF: s.cc = (s.cc & ~(s.N | s.V | s.C)) | s.Z; return 0
        raise Exception('memop %X' % code)
    def regval(s, r):
        return {0:s.d,1:s.x,2:s.y,3:s.u,4:s.s,5:s.pc,8:s.a,9:s.b,0xA:s.cc,0xB:s.dp}[r]
    def setreg(s, r, v):
        if r == 0: s.d = v & 0xFFFF
        elif r == 1: s.x = v & 0xFFFF
        elif r == 2: s.y = v & 0xFFFF
        elif r == 3: s.u = v & 0xFFFF
        elif r == 4: s.s = v & 0xFFFF
        elif r == 5: s.pc = v & 0xFFFF
        elif r == 8: s.a = v & 0xFF
        elif r == 9: s.b = v & 0xFF
        elif r == 0xA: s.cc = v & 0xFF
        elif r == 0xB: s.dp = v & 0xFF
    def step(s):
        m = s.m
        m.t_us += 4.333 / m.mhz       # ~average cycles per instruction
        if m.t_us >= m.next_fs:
            m.next_fs += m.field_us; m.fsflag = 0x80
        if m.tmr_next is not None and m.t_us >= m.tmr_next:
            m.tmr_next += m.tmr_period
            if m.io[0x92] & 0x20: m.tmr_flag |= 0x20
        op = s.fetch(); m.cycles += 4
        pre = 0
        if op in (0x10, 0x11): pre = op; op = s.fetch()
        hi, lo = op >> 4, op & 15
        if pre and not ((pre == 0x10 and hi == 2) or hi >= 8):
            pre = 0                    # 6809 ignores a stray page prefix
        if pre == 0:
            if hi in (0, 6, 7) :
                mode = {0:1, 6:2, 7:3}[hi]
                a = s.ea(mode)
                if lo == 0xE: s.pc = a; return
                r = s.memop(lo, s.rb(a))
                if r is not None: s.wb(a, r)
                return
            if hi in (4, 5):
                if hi == 4: r = s.memop(lo, s.a); s.a = s.a if r is None else r
                else: r = s.memop(lo, s.b); s.b = s.b if r is None else r
                return
            if hi == 2:
                o = s.fetch(); o = o - 256 if o & 0x80 else o
                if s.cond(lo): s.pc = (s.pc + o) & 0xFFFF
                return
            if op == 0x12: return
            if op == 0x1A: s.cc |= s.fetch(); return
            if op == 0x1C: s.cc &= s.fetch(); return
            if op == 0x1D: s.a = 0xFF if s.b & 0x80 else 0; s.nz16(s.d); return
            if op in (0x1E, 0x1F):
                pb = s.fetch(); r1, r2 = pb >> 4, pb & 15
                v1, v2 = s.regval(r1), s.regval(r2)
                if op == 0x1F: s.setreg(r2, v1)
                else: s.setreg(r1, v2); s.setreg(r2, v1)
                return
            if op == 0x16: o = s.fetchw(); s.pc = (s.pc + o) & 0xFFFF; return
            if op == 0x17:
                o = s.fetchw(); s.push(s.pc & 0xFF); s.push(s.pc >> 8); s.pc = (s.pc + o) & 0xFFFF; return
            if 0x30 <= op <= 0x33:
                a = s.ea_idx()
                if op == 0x30: s.x = a; s.cc = (s.cc & ~s.Z) | (0 if a else s.Z)
                elif op == 0x31: s.y = a; s.cc = (s.cc & ~s.Z) | (0 if a else s.Z)
                elif op == 0x32: s.s = a
                else: s.u = a
                return
            if op in (0x34, 0x36):  # PSHS / PSHU
                m = s.fetch()
                stk = 's' if op == 0x34 else 'u'
                def p(v):
                    sp = (getattr(s, stk) - 1) & 0xFFFF; setattr(s, stk, sp); s.wb(sp, v)
                if m & 0x80: p(s.pc & 0xFF); p(s.pc >> 8)
                if m & 0x40:
                    o = s.u if stk == 's' else s.s; p(o & 0xFF); p(o >> 8)
                if m & 0x20: p(s.y & 0xFF); p(s.y >> 8)
                if m & 0x10: p(s.x & 0xFF); p(s.x >> 8)
                if m & 8: p(s.dp)
                if m & 4: p(s.b)
                if m & 2: p(s.a)
                if m & 1: p(s.cc)
                return
            if op in (0x35, 0x37):
                m = s.fetch(); stk = 's' if op == 0x35 else 'u'
                def q():
                    sp = getattr(s, stk); v = s.rb(sp); setattr(s, stk, (sp + 1) & 0xFFFF); return v
                if m & 1: s.cc = q()
                if m & 2: s.a = q()
                if m & 4: s.b = q()
                if m & 8: s.dp = q()
                if m & 0x10: s.x = (q() << 8) | q()
                if m & 0x20: s.y = (q() << 8) | q()
                if m & 0x40:
                    v = (q() << 8) | q()
                    if stk == 's': s.u = v
                    else: s.s = v
                if m & 0x80: s.pc = (q() << 8) | q()
                return
            if op == 0x39: s.pc = (s.pull() << 8) | s.pull(); return
            if op == 0x3A: s.x = (s.x + s.b) & 0xFFFF; return
            if op == 0x3D:
                r = s.a * s.b; s.d = r
                s.cc &= ~(s.Z | s.C)
                if not r: s.cc |= s.Z
                if r & 0x80: s.cc |= s.C
                return
            if op == 0x8D:
                o = s.fetch(); o = o - 256 if o & 0x80 else o
                s.push(s.pc & 0xFF); s.push(s.pc >> 8); s.pc = (s.pc + o) & 0xFFFF; return
            if hi >= 8:
                mode = (hi - 8) & 3; isb = hi >= 0xC
                # 16-bit ones
                if lo in (3, 0xC, 0xD, 0xE, 0xF):
                    return s.op16(pre, op, mode, isb)
                if mode == 0: v = s.fetch(); a = None
                else:
                    a = s.ea(mode)
                    if lo != 7: v = s.rb(a)
                R = s.b if isb else s.a
                res = None
                if lo == 0: res = s.sub8(R, v)
                elif lo == 1: s.sub8(R, v)
                elif lo == 2: res = s.sub8(R, v, s.cc & 1)
                elif lo == 4: res = R & v; s.nz8(res)
                elif lo == 5: s.nz8(R & v)
                elif lo == 6: res = v; s.nz8(v)
                elif lo == 7: s.wb(a, R); s.nz8(R)
                elif lo == 8: res = R ^ v; s.nz8(res)
                elif lo == 9: res = s.add8(R, v, s.cc & 1)
                elif lo == 0xA: res = R | v; s.nz8(res)
                elif lo == 0xB: res = s.add8(R, v)
                else: raise Exception('op %02X' % op)
                if res is not None:
                    if isb: s.b = res
                    else: s.a = res
                return
        else:
            if pre == 0x10 and hi == 2:
                o = s.fetchw()
                if s.cond(lo): s.pc = (s.pc + o) & 0xFFFF
                return
            if hi >= 8:
                return s.op16(pre, op, (hi - 8) & 3, hi >= 0xC)
        raise Exception('unimplemented %02X %02X at %04X' % (pre, op, s.pc))
    def op16(s, pre, op, mode, isb):
        lo = op & 15
        def operand():
            if mode == 0: return s.fetchw()
            return s.rw(s.ea(mode))
        if lo == 3:
            v = operand()
            if pre == 0 and not isb: s.d = s.sub16(s.d, v)
            elif pre == 0 and isb: s.d = s.add16(s.d, v)
            elif pre == 0x10: s.sub16(s.d, v)
            else: s.sub16(s.u, v)
            return
        if lo == 0xC:
            if pre == 0 and isb: v = operand(); s.d = v; s.nz16(v); return
            if pre == 0 and not isb: s.sub16(s.x, operand()); return
            if pre == 0x10: s.sub16(s.y, operand()); return
            s.sub16(s.s, operand()); return
        if lo == 0xD:
            if pre == 0 and not isb:  # JSR
                a = s.ea(mode); s.push(s.pc & 0xFF); s.push(s.pc >> 8); s.pc = a; return
            a = s.ea(mode); s.ww(a, s.d); s.nz16(s.d); return
        if lo == 0xE:
            v = operand(); s.nz16(v)
            if pre == 0: (setattr(s, 'u', v) if isb else setattr(s, 'x', v))
            else: (setattr(s, 's', v) if isb else setattr(s, 'y', v))
            return
        if lo == 0xF:
            a = s.ea(mode)
            if pre == 0: v = s.u if isb else s.x
            else: v = s.s if isb else s.y
            s.ww(a, v); s.nz16(v); return
        raise Exception('op16 %02X' % op)

def load_bin(m, path):
    data = open(path, 'rb').read(); i = 0
    while True:
        t = data[i]; n = (data[i+1] << 8) | data[i+2]; a = (data[i+3] << 8) | data[i+4]; i += 5
        if t == 0xFF: return a
        for k in range(n): m.wr(a + k, data[i + k])
        i += n

PALRGB = lambda v: (((v >> 5) & 1) * 170 + ((v >> 2) & 1) * 85,
                    ((v >> 4) & 1) * 170 + ((v >> 1) & 1) * 85,
                    ((v >> 3) & 1) * 170 + (v & 1) * 85)

def screenshot(m, path):
    from PIL import Image
    img = Image.new('RGB', (320, 200))
    pal = [PALRGB(m.io[0xB0 + i]) for i in range(16)]
    px = img.load()
    for y in range(200):
        for xb in range(160):
            v = m.video_phys(y * 160 + xb)
            px[xb*2, y] = pal[v >> 4]; px[xb*2+1, y] = pal[v & 15]
    img.resize((960, 600), Image.NEAREST).save(path)

def run(model, binpath, max_steps, shot, faults=None, until_pass=None, rdsym=None):
    m = Machine(model, faults); c = CPU(m)
    c.pc = load_bin(m, binpath); c.s = 0x7F00
    n = 0
    passaddr = rdsym['PASS'] if rdsym else None
    try:
        while n < max_steps:
            c.step(); n += 1
            if until_pass and n % 4096 == 0 and m.rd(passaddr) * 256 + m.rd(passaddr + 1) > until_pass:
                break
    finally:
        screenshot(m, shot)
    return m, c, n
