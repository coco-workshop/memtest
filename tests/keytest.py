# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Daniel Spears - https://github.com/coco-workshop/memtest
import sys, re; sys.path.insert(0,'tools')
from emu6809 import *
sym={}
for l in open('build/memtest.lst'):
    m=re.match(r'^([A-Z0-9_]+)\s+([0-9A-F]{4})$',l.strip())
    if m: sym[m.group(1)]=int(m.group(2),16)
KEY={'UP':(3,3),'DN':(3,4),'LT':(3,5),'RT':(3,6),'SP':(3,7),'ENT':(6,0),'BRK':(6,2),'S':(2,3)}
def go(model, script, faults=None, shots=()):
    m=Machine(model,faults); c=CPU(m); c.pc=load_bin(m,'build/MEMTEST.BIN'); c.s=0x7F00
    rw=lambda a:m.rd(a)*256+m.rd(a+1)
    step=0
    for item in script:
        if isinstance(item,tuple):
            kind,arg=item
            if kind=='key':
                m.keys={KEY[arg]}
                for _ in range(60000): c.step()
                m.keys=set()
                for _ in range(60000): c.step()
            elif kind=='run':
                for _ in range(arg): c.step()
            elif kind=='shot': screenshot(m,arg)
            elif kind=='until':   # run until PASS > arg or steps cap
                for i in range(200000000):
                    c.step()
                    if i%4096==0 and rw(sym['PASS'])>=arg[0] and m.rd(sym['LASTK'])==0 and arg[1](m,rw): break
    print(model,'pc=%04X'%c.pc,'pass',rw(sym['PASS']),'errs',rw(sym['ERRCNT']),'bad',rw(sym['BADBLK']),
          'opts',[m.rd(sym['OPTS']+i) for i in range(12)],'range %X-%X'%(rw(sym['STARTBLK']),rw(sym['ENDBLK'])))
    return m,c
