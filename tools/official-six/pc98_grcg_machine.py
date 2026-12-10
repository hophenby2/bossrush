"""CPU探针的PC-98显存/GRCG边界；四平面独立保存，CPU仍执行原绘制函数。"""
from unicorn import UC_HOOK_MEM_READ,UC_HOOK_MEM_WRITE,UC_HOOK_INSN
from unicorn.x86_const import UC_X86_INS_OUT
class Grcg:
 bases=(0xa8000,0xb0000,0xb8000,0xe0000)
 def __init__(self,m):
  self.m=m;self.planes=[bytearray(32768)for _ in range(4)];self.mode=0;self.tiles=[0]*4;self.cursor=0
  for base in self.bases:
   m.u.hook_add(UC_HOOK_MEM_READ,self.read,None,base,base+32767);m.u.hook_add(UC_HOOK_MEM_WRITE,self.write,None,base,base+32767)
  m.u.hook_add(UC_HOOK_INSN,self.port,None,1,0,UC_X86_INS_OUT)
 def location(self,address):
  for p,base in enumerate(self.bases):
   if base<=address<base+32768:return p,address-base
  return None,None
 def reset(self,n):
  self.mode=0;self.tiles=[0]*4;self.cursor=0
  for p in range(4):self.planes[p][:]=bytes((byte*29+p*37+n*11)%256 for byte in range(32768));self.m.u.mem_write(self.bases[p],bytes(self.planes[p]))
 def port(self,u,port,size,value,user):
  if port==0x7c:self.mode=value&255;self.cursor=0
  elif port==0x7e:self.tiles[self.cursor]=value&255;self.cursor=(self.cursor+1)%4
 def read(self,u,access,address,size,value,user):
  p,at=self.location(address)
  if p is not None:u.mem_write(address,bytes(self.planes[p][at:at+size]))
 def write(self,u,access,address,size,value,user):
  physical,at=self.location(address)
  if physical is None:return
  for byte in range(size):
   mask=value>>(byte*8)&255
   if not(self.mode&128):self.planes[physical][at+byte]=mask
   else:
    for p in range(4):
     if not(self.mode&(1<<p)):
      self.planes[p][at+byte]=((self.planes[p][at+byte]&(~mask&255))|(self.tiles[p]&mask))if self.mode&64 else self.tiles[p]
 def bytes(self):return b''.join(self.planes)
