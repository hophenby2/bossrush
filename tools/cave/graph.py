"""只沿指定敌机和弹种的控制流、回调和跳转表读取游戏逻辑。地址为各模块相对偏移。"""
import collections
import struct
import re
from pathlib import Path
import capstone as cs

ROOT = Path(__file__).resolve().parents[2]
XBOX = (128,136,140,144,152,160,176,192,208,216)
STEAM = (128,136,144,152,176,192,208,224,240,248)
def config(ver):
    if ver == 'steam':
        return dict(actors=STEAM, post=0x10540, post2=0x10820, ctors=0x131c10, shots=0x115938,ctx=0x1fa308,seed=0x1164e0,
                    sched=0xf7d0,init=0x3740,step=0x38f0,pool=0x1734a4,draw=0x8e40,alloc=0x117c0,setup=0x114a0)
    bl = ver=='black'
    return dict(post=0x93d08 if bl else 0x93d10,actors=XBOX+((248,) if bl else (243,)), ctors=0x252fe8,
        shots=0x311ca8 if bl else 0x3112d0, gfx=0x291300 if bl else 0x290d68,
        init=0x15e1b8 if bl else 0x15cd68, step=0x15f460 if bl else 0x15db70,
        pool=0x7a2794 if bl else 0x7ac97c, cancel=0x15de38 if bl else 0x15ca10,
        ctx=0x7a2f58 if bl else 0x7ad130, seed=0x311a40 if bl else 0x311068,
        setup=0x95610 if bl else 0x95640, sched=0x970a0 if bl else 0x96048,
        aim=0x95560 if bl else 0x95590, alloc=0x94288 if bl else 0x94290,
        draw=0x154bd8 if bl else 0x1538c0, box=0x156b70 if bl else 0x1556a0,
        players=0x139718 if bl else 0x1363e0)

class Graph:
    def __init__(self,ver,img):
        self.cfg=config(ver)
        self.ver,self.img=ver,img
        self.pc=ver=='steam'
        self.base=0x10000000 if self.pc else 0x88000000
        self.md=cs.Cs(cs.CS_ARCH_X86,cs.CS_MODE_32) if self.pc else cs.Cs(cs.CS_ARCH_PPC,cs.CS_MODE_32|cs.CS_MODE_BIG_ENDIAN)
        self.todo=collections.deque()
        self.nodes={}
        self.entries=set()
        self.edges=set()
        self.refs=collections.Counter()
        self.ext=collections.Counter()
        self.indirect=[]
        self.tables=set()
        self.calls=collections.Counter()
    def word(self,p):
        return struct.unpack_from('<I' if self.pc else '>I',self.img,p)[0]
    def push(self,p,fn=True):
        if not self.allow(p):
            self.ext[p]+=1
            return
        if fn:self.entries.add(p)
        self.edges.add(p)
        if p not in self.nodes:self.todo.append(p)
    def allow(self,p):
        if self.pc:
            return 0x1000<=p<0x101000 and p not in (0x8e40,0x103f0,0x117c0,0x11630,0x50f30)
        if p in (self.cfg[k] for k in ('aim','alloc','draw','box','players')):return False
        return (0x93800<=p<0xf0000 or 0xfe500<=p<0x102800 or 0x120000<=p<0x131000 or 0x152c00<=p<self.cfg["draw"] or 0x155800<=p<0x164000 or 0x16b6e8<=p<0x24ead0)
    def start(self):
        c=self.cfg
        for i in range(256):
            a=self.word(c['ctors']+4*i)-self.base
            if i in c['actors'] or (a>0 and ((self.pc and (i>=128 or 70<=i<=79)) or (128<=i<218 and i not in (132,175,191)) or (7<=i<=11 or 40<=i<=48) or 240<=i<=253)):
                self.push(a)
        self.push(c['post'])
        if self.pc:
            self.push(c['post2'])
            self.push(0x12020)
            self.push(0x862c0)
            for k in ("init","step","setup","sched"):self.push(c[k])
            for i in range(0xe0):
                a=self.word(c["shots"]+i*4)
                if a:self.push(a-self.base)
        else:
            for k in ('init','step','setup','sched','cancel'):self.push(c[k])
            for i in range(15*2,166*2):
                a=self.word(c['shots']+i*4)
                if self.base<a<self.base+0x24eb00:self.push(a-self.base)
        # 命中回调和拆分部件的入口保存在控制器参数表中。
        lo,hi=(0x161000,0x173000) if self.pc else (0x2533e8,c['gfx'])
        for t in range(lo,hi,4):
            p=self.word(t)-self.base
            if self.pc:
                if 0x90000<=p<0x101000 and p%16==0:self.push(p)
            elif 0x97000<=p<0x24eb00 and p%8==0 and self.allow(p):
                self.push(p)
        self.walk()
    def walk(self):
        while self.todo:
            head=self.todo.popleft()
            if head in self.nodes:continue
            regs={}
            for ip,n,m,s in self.md.disasm_lite(self.img[head:head+2048],self.base+head):
                a=ip-self.base
                if a in self.nodes:
                    self.edges.add(a)
                    break
                self.nodes[a]=(n,m,s)
                if self.pc:
                    if m in ('ret','int3'):break
                    if m.startswith('j') or m=='call':
                        if s.startswith('0x'):
                            p=int(s,16)-self.base
                            self.push(p,m=='call')
                            if m=='call':self.calls[p]+=1
                        elif m=='jmp' and '*4 + 0x' in s:
                            t=int(s.split(' + ')[-1][:-1],16)-self.base
                            for j in range(256):
                                p=self.word(t+4*j)-self.base
                                if abs(a-p)>0x5000:break
                                self.push(p,False)
                                self.tables.add(t+4*j)
                        else:self.indirect.append(a)
                        if m=='jmp':break
                    else:
                        for h in re.findall(r'0x10[0-9a-f]{6}',s):
                            p=int(h,16)-self.base
                            self.refs[p]+=1
                            if 'byte ptr' in s and 0x90000<=p<0x101000 and abs(p-a)<0x1800:
                                for j in range(p,p+256):
                                    if self.img[j]>=64:break
                                    self.tables.add(j&~3)
                            if 0x1000<=p<0x101000 and not (p&15) and self.img[p] in (0x55,0x56,0x53,0x8b,0x83,0xc3):
                                self.push(p)
                else:
                    z=s.split(', ')
                    if m in ('blr','bctr'):
                        if m=='bctr':
                            self.indirect.append(a)
                            for t in range(a+4,a+2048,4):
                                p=self.word(t)-self.base
                                if abs(p-a)>0x5000 or p%4:break
                                self.push(p,False)
                                self.tables.add(t)
                        break
                    if m.startswith('b') and z[-1].startswith('0x88'):
                        p=int(z[-1],16)-self.base
                        if 0x71000<=p<0x71300:
                            if m=='b':break
                            continue
                        self.push(p,m=='bl')
                        if m=='bl':self.calls[p]+=1
                        if m=='b':break
                    elif m=='lis':
                        regs[z[0]]=int(z[1],0)<<16
                    elif m in ('addi','ori') and z[1] in regs:
                        v=(regs[z[1]]+int(z[2],0))&0xffffffff
                        regs[z[0]]=v
                        p=v-self.base
                        if 0<p<0x800000:
                            self.refs[p]+=1
                            if 0x94000<=p<0x24eb00 and p%4==0 and p!=a+12 and self.word(p)>>24 != 0x88:self.push(p)
                    elif m=='bctrl':self.indirect.append(a)
                    elif z[0].startswith('r') and not m.startswith(('cmp','st','mt','b')):regs.pop(z[0],None)
            else:self.push(a+n,False)
    def report(self):
        print(self.ver,len(self.nodes),len(self.entries),'外部',len(self.ext),'间接',len(self.indirect))
        print(' '.join('%x:%s'%item for item in self.ext.most_common(48)))
        print(' '.join('%x:%s'%item for item in self.calls.most_common(24)))
        print(' '.join(sorted({x[1] for x in self.nodes.values()})))
