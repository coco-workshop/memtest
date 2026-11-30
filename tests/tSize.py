# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Daniel Spears - https://github.com/coco-workshop/memtest
import sys; sys.path.insert(0,'tools'); sys.path.insert(0,'tests')
from keytest import sym, KEY
from emu6809 import *
def boot(model, faults=None):
    m=Machine(model,faults); c=CPU(m); c.pc=load_bin(m,'build/MEMTEST.BIN'); c.s=0x7F00
    for _ in range(800000): c.step()
    return m,c
rw=lambda m,a:m.rd(a)*256+m.rd(a+1)
# detection on every model, plus a bad cell exactly on a detection tag
for model,f in [('boomxb',None),('disto1m',None),('disto2m',{0x100000:(0x00,0x00)})]:
    m,c=boot(model,f)
    print('%-8s fault=%-5s detected %5dK banks %2d' % (model, bool(f), rw(m,sym['DETKB']), m.rd(sym['DETBNK'])))
# 2MB board whose bank bit 7 does not work (behaves as 1MB): force 2048K, run 1 pass
m,c=boot('disto1m')
def press(k):
    m.keys={KEY[k]}
    for _ in range(60000): c.step()
    m.keys=set()
    for _ in range(60000): c.step()
for k in ['DN','DN','RT','DN','DN','RT','RT','RT','RT','ENT']: press(k)
for i in range(60000000):
    c.step()
    if i%8192==0 and m.rd(sym['SS_DONE'])==ord('D') and rw(m,sym['PASS'])>=1 and c.pc and m.rd(sym['LASTK'])==0 and False: break
    if i%65536==0 and rw(m,sym['PASS'])==1 and rw(m,sym['CURBLK'])>=0x100 and False: break
screenshot(m,'size_force2m.png')
print('forced 2048K on 1MB board: KB',rw(m,sym['KBYTES']),'pass',rw(m,sym['PASS']),'errs',rw(m,sym['ERRCNT']),'bad',rw(m,sym['BADBLK']),
      'last err', ''.join('%02X'%m.rd(sym['ERRADR']+i) for i in range(3)))
