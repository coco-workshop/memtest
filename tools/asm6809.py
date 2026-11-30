#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Daniel Spears - https://github.com/coco-workshop/memtest
"""Small two-pass Motorola 6809 assembler (subset sufficient for memtest).
Output: DECB LOADM binary.  Usage: asm6809.py src.asm out.bin [listing]"""
import sys, re, os

ACC8 = {'SUB':0,'CMP':1,'SBC':2,'AND':4,'BIT':5,'LD':6,'ST':7,'EOR':8,'ADC':9,'OR':0xA,'ADD':0xB}
# 16-bit: mnemonic -> (prefix, base opcode in imm column, allow imm)
W16 = {'SUBD':(0,0x83,1),'ADDD':(0,0xC3,1),'LDD':(0,0xCC,1),'STD':(0,0xCD,0),
       'LDX':(0,0x8E,1),'STX':(0,0x8F,0),'LDU':(0,0xCE,1),'STU':(0,0xCF,0),
       'CMPX':(0,0x8C,1),'JSR':(0,0x8D,0),
       'CMPD':(0x10,0x83,1),'CMPY':(0x10,0x8C,1),'LDY':(0x10,0x8E,1),'STY':(0x10,0x8F,0),
       'LDS':(0x10,0xCE,1),'STS':(0x10,0xCF,0),'CMPU':(0x11,0x83,1),'CMPS':(0x11,0x8C,1)}
MEMOP = {'NEG':0,'COM':3,'LSR':4,'ROR':6,'ASR':7,'ASL':8,'LSL':8,'ROL':9,'DEC':0xA,'INC':0xC,'TST':0xD,'JMP':0xE,'CLR':0xF}
INH = {'NOP':[0x12],'SYNC':[0x13],'DAA':[0x19],'SEX':[0x1D],'ABX':[0x3A],'RTS':[0x39],
       'RTI':[0x3B],'MUL':[0x3D],'SWI':[0x3F]}
BR = {'BRA':0x20,'BRN':0x21,'BHI':0x22,'BLS':0x23,'BCC':0x24,'BHS':0x24,'BCS':0x25,'BLO':0x25,
      'BNE':0x26,'BEQ':0x27,'BVC':0x28,'BVS':0x29,'BPL':0x2A,'BMI':0x2B,'BGE':0x2C,'BLT':0x2D,
      'BGT':0x2E,'BLE':0x2F}
TREG = {'D':0,'X':1,'Y':2,'U':3,'S':4,'PC':5,'A':8,'B':9,'CC':0xA,'DP':0xB}
PSHM = {'CC':1,'A':2,'B':4,'DP':8,'X':0x10,'Y':0x20,'U':0x40,'S':0x40,'PC':0x80,'D':6}
IREG = {'X':0,'Y':0x20,'U':0x40,'S':0x60}

class AsmError(Exception): pass

class Asm:
    def __init__(s):
        s.sym = {}; s.sizes = {}
    def expr(s, t, final):
        toks = re.findall(r"\$[0-9A-Fa-f]+|%[01]+|\d+|'.|[A-Za-z_.@][A-Za-z0-9_.@]*|<<|>>|[-+*/&|^~()]|\*", t.replace(' ', ''))
        if ''.join(toks) != t.replace(' ', ''): raise AsmError('bad expr ' + t)
        pos = [0]; undef = [False]
        def peek(): return toks[pos[0]] if pos[0] < len(toks) else None
        def nxt(): pos[0] += 1; return toks[pos[0]-1]
        def atom():
            k = nxt()
            if k == '(':
                v = lvl(0); nxt(); return v
            if k == '-': return -atom()
            if k == '~': return ~atom()
            if k == '*': return s.pc
            if k[0] == '$': return int(k[1:], 16)
            if k[0] == '%': return int(k[1:], 2)
            if k[0] == "'": return ord(k[1])
            if k.isdigit(): return int(k)
            if k.upper() in s.sym: return s.sym[k.upper()]
            if final: raise AsmError('undefined ' + k)
            undef[0] = True; return 0
        PREC = [['|'], ['^'], ['&'], ['<<', '>>'], ['+', '-'], ['*', '/']]
        def lvl(n):
            if n == len(PREC): return atom()
            v = lvl(n+1)
            while peek() in PREC[n]:
                op = nxt(); r = lvl(n+1)
                v = {'|':v|r,'^':v^r,'&':v&r,'<<':v<<r,'>>':v>>r,'+':v+r,'-':v-r,'*':v*r,'/':v//r if r else 0}[op]
            return v
        v = lvl(0)
        if pos[0] != len(toks): raise AsmError('bad expr ' + t)
        return v, undef[0]

    def indexed(s, op, final, key):
        op = op.strip()
        if op.startswith('['): raise AsmError('indirect not supported')
        off, reg = op.rsplit(',', 1)
        off = off.strip(); reg = reg.strip().upper()
        if reg in ('PCR', 'PC'):
            v, u = s.expr(off, final)
            return 'pcr', v
        inc = ''
        m = re.match(r'^(-{0,2})([XYUS])(\+{0,2})$', reg)
        if not m: raise AsmError('bad index reg ' + reg)
        pre, r, post = m.groups(); rb = IREG[r]
        if pre or post:
            if off: raise AsmError('offset with autoinc')
            pb = {('', '+'):0x80, ('', '++'):0x81, ('-', ''):0x82, ('--', ''):0x83}[(pre, post)]
            return 'pb', [pb | rb]
        if off == '': return 'pb', [0x84 | rb]
        if off.upper() in ('A', 'B', 'D'):
            return 'pb', [{'A':0x86,'B':0x85,'D':0x8B}[off.upper()] | rb]
        v, u = s.expr(off, final)
        if key in s.sizes: size = s.sizes[key]
        else:
            if u: size = 16
            elif v == 0: size = 0
            elif -16 <= v <= 15: size = 5
            elif -128 <= v <= 127: size = 8
            else: size = 16
            s.sizes[key] = size
        if size == 0 and v == 0: return 'pb', [0x84 | rb]
        if size == 0: size = 16
        if size == 5 and -16 <= v <= 15: return 'pb', [rb | (v & 0x1F)]
        if size <= 8 and -128 <= v <= 127: return 'pb', [0x88 | rb, v & 0xFF]
        return 'pb', [0x89 | rb, (v >> 8) & 0xFF, v & 0xFF]

    def operand_mem(s, prefix, col_imm, op, final, key, w16, allow_imm, immbase=None):
        """col_imm: opcode in immediate column; dir=+0x10, idx=+0x20, ext=+0x30"""
        pre = [prefix] if prefix else []
        op = op.strip()
        if op.startswith('#'):
            if not allow_imm: raise AsmError('no immediate mode')
            v, u = s.expr(op[1:], final)
            if w16: return pre + [col_imm, (v >> 8) & 0xFF, v & 0xFF]
            return pre + [col_imm, v & 0xFF]
        if ',' in op:
            kind, data = s.indexed(op, final, key)
            if kind == 'pcr':
                # 16-bit pc relative
                n = len(pre) + 1 + 1 + 2
                d = data - (s.pc + n)
                return pre + [col_imm + 0x20, 0x8D, (d >> 8) & 0xFF, d & 0xFF]
            return pre + [col_imm + 0x20] + data
        if op.startswith('<'):
            v, u = s.expr(op[1:], final)
            return pre + [col_imm + 0x10, v & 0xFF]
        if op.startswith('>'): op = op[1:]
        v, u = s.expr(op, final)
        return pre + [col_imm + 0x30, (v >> 8) & 0xFF, v & 0xFF]

    def encode(s, mn, op, final, key):
        m = mn.upper()
        if m in INH: return INH[m]
        if m in ('ORCC', 'ANDCC', 'CWAI'):
            v, u = s.expr(op.strip().lstrip('#'), final)
            return [{'ORCC':0x1A,'ANDCC':0x1C,'CWAI':0x3C}[m], v & 0xFF]
        if m in ('TFR', 'EXG'):
            a, b = [x.strip().upper() for x in op.split(',')]
            return [0x1F if m == 'TFR' else 0x1E, (TREG[a] << 4) | TREG[b]]
        if m in ('PSHS', 'PULS', 'PSHU', 'PULU'):
            mask = 0
            for r in op.split(','): mask |= PSHM[r.strip().upper()]
            return [{'PSHS':0x34,'PULS':0x35,'PSHU':0x36,'PULU':0x37}[m], mask]
        if m in ('LEAX', 'LEAY', 'LEAS', 'LEAU'):
            base = {'LEAX':0x30,'LEAY':0x31,'LEAS':0x32,'LEAU':0x33}[m]
            kind, data = s.indexed(op, final, key)
            if kind == 'pcr':
                d = data - (s.pc + 4); return [base, 0x8D, (d >> 8) & 0xFF, d & 0xFF]
            return [base] + data
        if m in BR or m == 'BSR':
            v, u = s.expr(op, final)
            d = v - (s.pc + 2)
            if final and not -128 <= d <= 127: raise AsmError('branch out of range')
            return [0x8D if m == 'BSR' else BR[m], d & 0xFF]
        if m.startswith('LB') and (m[1:] in BR or m in ('LBRA', 'LBSR')):
            v, u = s.expr(op, final)
            if m == 'LBRA': d = v - (s.pc + 3); return [0x16, (d >> 8) & 0xFF, d & 0xFF]
            if m == 'LBSR': d = v - (s.pc + 3); return [0x17, (d >> 8) & 0xFF, d & 0xFF]
            d = v - (s.pc + 4); return [0x10, BR[m[1:]], (d >> 8) & 0xFF, d & 0xFF]
        if m in W16:
            pre, base, imm = W16[m]
            return s.operand_mem(pre, base, op, final, key, True, imm)
        if len(m) == 4 and m[:3] in ACC8 or (len(m) == 3 and m[:2] in ACC8 and m[2] in 'AB'):
            base_m, r = m[:-1], m[-1]
            if base_m in ACC8 and r in 'AB':
                code = ACC8[base_m]
                col = (0x80 if r == 'A' else 0xC0) + code
                return s.operand_mem(0, col, op, final, key, False, base_m != 'ST')
        if m in MEMOP:
            code = MEMOP[m]
            op = op.strip()
            if ',' in op:
                kind, data = s.indexed(op, final, key)
                return [0x60 + code] + data
            if op.startswith('<'):
                v, u = s.expr(op[1:], final); return [0x00 + code, v & 0xFF]
            v, u = s.expr(op.lstrip('>'), final)
            return [0x70 + code, (v >> 8) & 0xFF, v & 0xFF]
        if len(m) >= 4 and m[:-1] in MEMOP and m[-1] in 'AB' and m[:-1] != 'JMP':
            return [(0x40 if m[-1] == 'A' else 0x50) + MEMOP[m[:-1]]]
        raise AsmError('unknown mnemonic ' + mn)

    def load(s, path):
        lines = []
        for ln in open(path):
            ln = ln.rstrip('\n')
            st = ln.strip()
            if st.upper().startswith('INCLUDE'):
                inc = st.split(None, 1)[1].strip()
                lines += s.load(os.path.join(os.path.dirname(path), inc))
            else: lines.append(ln)
        return lines

    def parse(s, ln):
        if not ln.strip() or ln.lstrip().startswith(';') or ln.startswith('*'): return None, None, None
        label = None
        if not ln[0].isspace():
            label, _, ln = ln.partition(' ') if ' ' in ln else (ln, '', '')
            label = label.rstrip(':')
        ln = ln.strip()
        if not ln: return label, None, None
        parts = ln.split(None, 1)
        mn = parts[0]; rest = parts[1] if len(parts) > 1 else ''
        # strip comment respecting strings/char consts
        if mn.upper() == 'FCC':
            rest = rest.strip()
            d = rest[0]; end = rest.index(d, 1)
            return label, mn, rest[:end+1]
        out = ''; i = 0
        while i < len(rest):
            c = rest[i]
            if c == "'" and i + 1 < len(rest): out += rest[i:i+2]; i += 2; continue
            if c == ';': break
            if c in ' \t':
                if out and not out.endswith(','): break   # whitespace ends operand
                i += 1; continue
            out += c; i += 1
        return label, mn, out.strip()

    def run(s, path):
        lines = s.load(path)
        s.exec_addr = None
        for final in (False, True):
            s.pc = 0; s.segs = []; cur = None; s.listing = []
            for idx, ln in enumerate(lines):
                try:
                    label, mn, op = s.parse(ln)
                    M = mn.upper() if mn else None
                    if M == 'EQU':
                        v, u = s.expr(op, final); s.sym[label.upper()] = v; continue
                    if label:
                        if not final and label.upper() in s.defined:
                            raise AsmError('duplicate label ' + label)
                        s.sym[label.upper()] = s.pc
                        if not final: s.defined.add(label.upper())
                    if not M: continue
                    data = None
                    if M == 'ORG':
                        s.pc, _ = s.expr(op, final); cur = None; continue
                    if M == 'END':
                        if op: s.exec_addr, _ = s.expr(op, final)
                        break
                    if M == 'RMB':
                        v, u = s.expr(op, final); s.pc += v; cur = None; continue
                    if M == 'FCB':
                        data = [s.expr(x, final)[0] & 0xFF for x in op.split(',')]
                    elif M == 'FDB':
                        data = []
                        for x in op.split(','):
                            v = s.expr(x, final)[0]; data += [(v >> 8) & 0xFF, v & 0xFF]
                    elif M == 'FCC':
                        data = [ord(c) for c in op[1:-1]]
                    else:
                        data = s.encode(mn, op, final, idx)
                    if cur is None or cur[0] + len(cur[1]) != s.pc:
                        cur = [s.pc, []]; s.segs.append(cur)
                    cur[1] += data
                    if final: s.listing.append('%04X  %-12s %s' % (s.pc, ''.join('%02X' % b for b in data[:6]), ln))
                    s.pc += len(data)
                except AsmError as e:
                    raise SystemExit('%s:%d: %s\n  %s' % (path, idx + 1, e, ln))
                except Exception as e:
                    raise SystemExit('%s:%d: %r\n  %s' % (path, idx + 1, e, ln))
        return s

def main():
    a = Asm(); a.defined = set()
    a.run(sys.argv[1])
    out = bytearray()
    for addr, data in a.segs:
        out += bytes([0, len(data) >> 8, len(data) & 0xFF, addr >> 8, addr & 0xFF]) + bytes(data)
    ex = a.exec_addr or a.segs[0][0]
    out += bytes([0xFF, 0, 0, ex >> 8, ex & 0xFF])
    open(sys.argv[2], 'wb').write(out)
    if len(sys.argv) > 3:
        open(sys.argv[3], 'w').write('\n'.join(a.listing) + '\n\nSYMBOLS\n' +
            '\n'.join('%-10s %04X' % (k, v & 0xFFFF) for k, v in sorted(a.sym.items())))
    for addr, data in a.segs:
        print('segment $%04X-$%04X (%d bytes)' % (addr, addr + len(data) - 1, len(data)))
    print('exec $%04X' % ex)

if __name__ == '__main__':
    main()
