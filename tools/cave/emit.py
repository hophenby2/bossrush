"""将两种平台的定点运算、条件转移与调度回调生成为 LuaJIT 函数。"""
import re
import struct
from .graph import ROOT

def reg(v):
    if v.startswith("f"):return 'r[%d]'%(48+int(v[1:]))
    if v.startswith("cr"):return 'r[%d]'%(32+int(v[2:]))
    if v.startswith("r"):return 'r[%s]'%v[1:]
    return v

def ppc(g,pc,m,s):
    z=s.split(', ')
    a,b,c,*_=list(map(reg,z))+['']*3
    if m in ('mflr','mtlr'):return ''
    if m=='mtctr':return 'r[40]='+a
    if m=='blr':return 'return'
    if m=='bctrl':return 'C(r[40])'
    if m=='bctr':return 'return mask(r[40],0xffffff)'
    if m.startswith('b'):
        ret=m.endswith('lr')
        dest='return'
        if not ret:
            v=int(z[-1],0)-g.base
            if 0x71120<=v<0x711c0:
                if m=='bl':return 'save(%d)'%(32+(v-0x71168)//4)
                return 'restore(%d) return'%(32+(v-0x711b8)//4)
            if m=='bl':return 'C(%d)'%v
            dest='return %d'%v
        if m=='b':return dest
        if m.startswith('bd'):
            test={'bdnz':'~=0','bdz':'==0','bdzf':'==0 and r[38]~=0'}[m]
            return 'r[40]=r[40]-1 if r[40]%s then %s end'%(test,dest)
        op={'eq':'==','ne':'~=','lt':'<','gt':'>','le':'<=','ge':'>='}[m[1:3]]
        return 'if %s%s0 then %s end'%(a if s.startswith('cr') else 'r[32]',op,dest)
    if m.startswith('cmp'):
        cr,u,v=(a,b,c) if s.startswith('cr') else ('r[32]',a,b)
        if m.startswith('cmpl'):u,v='U(%s)'%u,'U(%s)'%v
        return '%s=%s-(%s)'%(cr,u,v)
    if m=='stfiwx':return 'w(%s+%s,%s)'%(b,c,a)
    if m in ('stfd','lfd','std','ld'):
        off,r=z[1][:-1].split('(')
        addr=reg(r)+'+('+off+')'
        if m=='stfd':return 'd(%s,%s)'%(addr,a)
        if m=='lfd':return a+'=D('+addr+')'
        return 'w(%s+4,%s)'%(addr,a) if m=='std' else a+'=W('+addr+'+4)'
    if m in ('fcfid','extsw'):return a+'='+b
    if m=='fctiwz':return a+'=trunc('+b+')'
    if m in ('fmul','fdiv','fmadd','fmsub'):
        return a+'='+b+('/' if m=='fdiv' else '*')+c+('' if len(z)<4 else ('+' if m=='fmadd' else '-')+reg(z[3]))
    if m.startswith(('lw','lh','lb','ld','st')):
        load=m.startswith('l')
        size={'w':'W','h':'H','b':'B','d':'W'}[m[1 if load else 2]]
        if m.endswith('x'):r,offset=b,c
        else:
            offset,r=z[1][:-1].split('(')
            r=reg(r)
        addr=r if offset=='0' else r+'+('+offset+')'
        out=a+'='+size+'('+addr+')' if load else size.lower()+'('+addr+','+a+')'
        if 'u' in m:out+=' '+r+'='+addr
        return out
    t=m.rstrip('.')
    if t=='lis':expr=str(int(b,0)<<16)
    elif t=='addis':expr='I(%s+(%d))'%(b,int(c,0)<<16)
    elif t in ('oris','xoris'):expr=('bor' if t=='oris' else 'xor')+'(%s,%d)'%(b,int(c,0)<<16)
    elif t in ('rlwinm','rlwimi'):
        l,h=[int(i,0) for i in z[-2:]]
        bitmask=((0xffffffff>>l)&(0xffffffff<<(31-h))) if l<=h else ((0xffffffff>>l)|(0xffffffff<<(31-h)))&0xffffffff
        expr='mask(rol(%s,%s),%d)'%(b,c,bitmask)
        if t=='rlwimi':expr='bor(mask(%s,%d),%s)'%(a,0xffffffff^bitmask,expr)
    elif t in ('addc','addic','adde','addme','addze','subfc','subfe','subfic'):
        expr={'addc':'carry(@,#,0)','addic':'carry(@,#,0)','adde':'carry(@,#,r[41])',
              'addze':'carry(@,0,r[41])','addme':'carry(@,-1,r[41])',
              'subfc':'carry(inv(@),#,1)','subfe':'carry(inv(@),#,r[41])','subfic':'carry(inv(@),#,1)'}[t]
    else:
        expr={'li':'@','mr':'@','addi':'I(@+(#))','add':'I(@+#)','subf':'I(#-@)','neg':'I(-@)',
            'mulli':'mul(@,#)','mullw':'mul(@,#)','mulhw':'high(@,#)','mulhwu':'high(U(@),U(#))',
            'divw':'div(@,#)','divwu':'div(U(@),U(#))','and':'mask(@,#)','or':'bor(@,#)',
            'ori':'bor(@,#)','nor':'inv(bor(@,#))','eqv':'inv(xor(@,#))','xori':'xor(@,#)','slwi':'shl(@,#)',
            'srwi':'shr(@,#)','srawi':'ash(@,#)','rotlwi':'rol(@,#)','clrlwi':'mask(@,shr(-1,#))',
            'cntlzw':'clz(@)','extsh':'S(@,16)','extsb':'S(@,8)'}[t]
    return a+'='+expr.replace('@',b).replace('#',c)+(' r[32]='+a if m.endswith('.') else '')

names={'eax':0,'ecx':1,'edx':2,'ebx':3,'esp':4,'ebp':5,'esi':6,'edi':7}
def xr(s):
    return 'r[%d]'%names[s]
def xarg(s):
    if s=='ah':return xr('eax'),8
    if '[' in s:
        addr=re.sub(r'\be[a-z]{2}\b',lambda t:xr(t[0]),s.split('[')[1][:-1])
        return addr,{'byte':8,'word':16,'dword':32,'qword':64}.get(s.split()[0],32)
    if s.startswith('e'):return xr(s),32
    if s and s[0].isalpha():
        if s.endswith('l'):return xr('e'+s[0]+'x'),8
        return xr('e'+s),16
    return s,32
def xread(s,signed=False):
    if s=='ah':return 'mask(shr(r[0],8),255)'
    a,n=xarg(s)
    if '[' in s:expr={8:'B',16:'H',32:'W',64:'D'}[n]+'('+a+')'
    elif n<32:expr='mask(%s,%s)'%(a,(1<<n)-1)
    elif a.startswith('0x') and int(a,0)>=2**31:expr=str(int(a,0)-2**32)
    else:expr=a
    if signed and n<32:return 'S(%s,%d)'%(expr,n)
    return expr
def xset(s,e):
    a,n=xarg(s)
    if '[' in s:return {8:'b',16:'h',32:'w',64:'d'}[n]+'('+a+','+e+')'
    if n<32:e='bor(mask(%s,%s),mask(%s,%s))'%(a,-(1<<n),e,(1<<n)-1)
    return a+'='+e
def x86(g,pc,m,s):
    if m in ('nop','int3'):return ''
    if m=='ret':return 'r[4]=r[4]+%d return'%(4+int(s or 0,0) if s else 4)
    z=s.split(', ')
    t=z[0]
    if m.startswith('f'):
        # x87 操作数方向和弹栈顺序由指令决定。处理落函数还读取 C0/C2/C3。
        a='r[10]'
        if t.startswith('st('):b='r[%s]'%(10+int(t[3]))
        elif t.startswith('dword') and m!='fild':b='F('+xarg(t)[0]+')'
        elif t:b=xread(t)
        else:b='r[11]'
        if m=='fnstcw':return xset(t,'0x37f')
        if m=='fldcw':return ''
        if m=='fistp':return 'w('+xarg(t)[0]+',trunc(fpout()))'
        if m=='fnstsw':return xset(t,'r[18]')
        if m.startswith(('fcom','fucom')):
            return 'fcmp('+b+')'+' fpout()'*m.count('p')
        if m in ('fst','fstp'):
            if t.startswith('st('):expr=b+'=r[10]'
            elif t.startswith('dword'):expr='f('+xarg(t)[0]+',r[10])'
            else:expr=xset(t,'r[10]')
            return expr+(' fpout()' if m=='fstp' else '')
        if m in ('fld','fild','fldz','fld1'):return 'fpin('+('1' if m=='fld1' else '0' if m=='fldz' else b)+')'
        if m=='fxch':return a+','+b+'='+b+','+a
        if m.endswith('p') or len(z)==2:a,b=b,a
        left,right=(b,a) if 'r' in m else (a,b)
        op=dict(fadd='+',fsub='-',fdiv='/',fmul='*')[m[:4]]
        return a+'='+left+op+right+(' fpout()' if m.endswith('p') else '')
    a,b,c,*_=[xread(v) for v in z]+['']*3
    if m=='call':
        target=str(int(t,0)-g.base) if t.startswith('0x') else a
        return 'push(%d) C(%s)'%(pc+g.nodes[pc][0]+g.base,target)
    if m=='jmp':return 'return '+(str(int(t,0)-g.base) if t.startswith('0x') else 'mask(%s,0xffffff)'%a)
    if m.startswith(('j','set')):
        cond={'e':'r[8]==0','ne':'r[8]~=0','g':'r[8]>0','ge':'r[8]>=0','l':'r[8]<0',
              'le':'r[8]<=0','b':'r[9]<0','be':'r[9]<=0','ae':'r[9]>=0','a':'r[9]>0',
              's':'r[8]<0','ns':'r[8]>=0','p':'even(r[8])','np':'not even(r[8])'}[m[1:] if m[0]=='j' else m[3:]]
        if m[0]=='j':return 'if %s then return %d end'%(cond,int(t,0)-g.base)
        return xset(t,cond+' and 1 or 0')
    if m=='push':return 'push('+a+')'
    if m=='pop':return xset(t,'pop()')
    if m=='lea':return xset(t,'I('+xarg(z[1])[0]+')')
    if m=='movsx':return xset(t,xread(z[1],True))
    if m in ('mov','movzx'):return xset(t,b)
    if m=='cdq':return 'r[2]=sar(r[0],31)'
    if m=='cwde':return 'r[0]=S(r[0],16)'
    if m=='not':return xset(t,'inv('+a+')')
    if m=='cmp':return 'cmp(%s,%s,%d)'%(a,b,xarg(t)[1])
    if m=='test':return 'test(mask(%s,%s),%d)'%(a,b,xarg(t)[1])
    if m in ('div','idiv'):return 'quot(%s,%s)'%(a,'true' if m=='div' else 'false')
    if m in ('mul','imul'):
        if len(z)==1:return 'product(%s,%s)'%(a,'true' if m=='mul' else 'false')
        return xset(t,'mul(%s,%s)'%((b,c) if c else (a,b)))
    expr={'inc':'inc(@,1)','dec':'inc(@,-1)','neg':'sub(0,@)','add':'plus(@,#)','sub':'sub(@,#)',
          'adc':'plus(@,#,r[9]<0)','sbb':'sub(@,#,r[9]<0)','xor':'xor(@,#)','and':'mask(@,#)',
          'or':'bor(@,#)','shl':'shl(@,#)','shr':'shr(@,#)','sar':'sar(@,#)'}[m]
    n=xarg(t)[1]
    if m in ('and','or','xor','shl','shr','sar') or n!=32:expr='test(%s,%s)'%(expr,n)
    return xset(t,expr.replace('@',a).replace('#',b))

def generate(g):
    out=ROOT/'mod/GAME/cave'/g.ver
    out.mkdir(exist_ok=True,parents=True)
    emit=x86 if g.pc else ppc
    files=[]
    def flush():
        if not code:return
        files.append('flow%02d.lua'%(len(files)+1))
        (out/files[-1]).write_text('-- 由 tools/cave/emit.py 生成，入口为原作模块偏移。\nreturn function(t)\n'+'\n'.join(code)+'\nend\n','utf8',newline='\n')
        code.clear()
    code=[]
    lines=[]
    seq=sorted(g.nodes)
    for i,p in enumerate(seq):
        n,m,s=g.nodes[p]
        if not lines:
            head=p
            lines=['t[%d]=function()'%head]
        line=emit(g,p,m,s)
        if line:lines.append(line)
        if line.startswith('return') or line.endswith(' return') or p+n in g.edges or p+n not in g.nodes or len(lines)>128:
            if not line.startswith('return') and not line.endswith(' return'):lines.append('return %d'%(p+n))
            lines.append('end')
            code.append(' '.join(lines))
            lines=[]
            if len(code)>=1800:flush()
    flush()
    return len(files)
