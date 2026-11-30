# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Daniel Spears - https://github.com/coco-workshop/memtest
import sys; sys.path.insert(0,'tools'); sys.path.insert(0,'tests')
from keytest import sym, KEY
from emu6809 import *
for rev,gz,pal in [(86,False,False),(87,False,False),(86,False,True),(87,False,True),(87,True,False),(86,True,False)]:
    m=Machine('512k',gimez=gz,rev=rev,pal=pal); c=CPU(m); c.pc=load_bin(m,'build/MEMTEST.BIN'); c.s=0x7F00
    for _ in range(700000): c.step()
    rw=lambda a:m.rd(a)*256+m.rd(a+1)
    print('rev',rev,'gz',gz,'pal',pal,'-> GREV',m.rd(sym['GREV']),'ISGZ',m.rd(sym['ISGZ']),'c1',rw(sym['CNTR']),'c2',rw(sym['CNTR2']),'cntF',rw(sym['CNTF']))
    screenshot(m,'gime_%d_%d_%d.png'%(rev,gz,pal))
