-- TH12 SecondaryActorInstructions/SessionActorEmission；独立请求域、复制语义、rank与出生舍入。
local ffi=require('ffi')
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local f=V.f32
local Record=ffi.typeof([[struct {
 int16_t descriptor,variant;struct {float x,y,z;} position;
 float angle,spread,speed,minimumSpeed,offsetRadius;
 struct {union {int32_t integer;uint32_t bits;float real;} values[4];uint32_t type;int32_t concurrent;} controls[18];
 float value1d4;uint8_t unknown1d8[12];uint32_t value1e4,value1e8,value1ec,value1f0,value1f4;
 int16_t columns,rows;uint16_t pattern,unknown1fe;uint32_t flags;int32_t sound,followupSound,firstControl;uint32_t unknown210;
}]])
assert(ffi.sizeof(Record)==0x214 and ffi.offsetof(Record,'controls')==0x24 and ffi.offsetof(Record,'columns')==0x1f8)
local Vector=ffi.typeof('struct {float x,y,z;}')
local Records,Vectors=ffi.typeof('$[8]',Record),ffi.typeof('$[8]',Vector)
local G={Record=Record}
local function index(n,limit)assert(n>=0 and n<limit and n==math.floor(n),'TH12发射记录索引越界');return n end
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
function G.new(host)return{host=assert(host),records=ffi.new(Records),local_pos=ffi.new(Vectors),offset=ffi.new(Vectors)}end
function G.origin(g,i)
 local l,o=g.local_pos[i],g.offset[i]
 if o.z>f(.9)then return f(o.x+l.x),f(o.y+l.y),0 end
 local w=assert(g.host.position)();return f(w.x+l.x),f(w.y+l.y),f(w.z+l.z)
end
function G.position(g,i)
 local p=g.records[i].position;p.x,p.y,p.z=G.origin(g,i)
end
function G.command(g,v,row)
 local op,a=row.op,row.args
 local function I(n)return V.argument(v,a[n],'i',n)end
 local function F(n)return V.argument(v,a[n],'f',n)end
 local function difficulty()local d=assert(g.host.difficulty);assert(d>=0 and d<=4);return math.min(3,d)end
 if op==435 or op==436 then local kind=op==435 and'i'or'f';local selected=difficulty()+2;V.write(v,a[1],V.argument(v,a[selected],kind,selected),kind);return true end
 if not(op>=500 and op<=509 or op==511 or op>=514 and op<=519 or op>=521 and op<=525 or op==600 or op==601)then return false end
 local n=index(I(1),8);local r,l,o=g.records[n],g.local_pos[n],g.offset[n]
 if op==500 then
  ffi.fill(r,ffi.sizeof(Record));r.columns,r.rows,r.speed,r.sound,r.followupSound,r.flags=1,1,2,22,40,0x83
  l.x,l.y=0,0;o.x,o.y,o.z=0,0,0
 elseif op==511 then
  local source=index(I(2),8);g.records[n]=g.records[source];g.local_pos[n]=g.local_pos[source];g.offset[n]=g.offset[source]
 elseif op==501 then G.position(g,n);assert(g.host.emit)(r)
 elseif op==502 then r.descriptor,r.variant=I(2),I(3)
 elseif op==503 then l.x,l.y=F(2),F(3)
 elseif op==504 then r.angle,r.spread=F(2),F(3)
 elseif op==505 then r.speed,r.minimumSpeed=F(2),F(3)
 elseif op==506 then r.columns,r.rows=I(2),I(3)
 elseif op==507 then r.pattern=I(2)
 elseif op==508 then r.sound,r.followupSound=I(2),I(3)
 elseif op==509 then
  local c=r.controls[index(I(2),18)];c.concurrent,c.type,c.values[2].integer,c.values[3].integer=I(3),I(4),I(5),I(6)
  c.values[0].real,c.values[1].real=F(7),F(8)
 elseif op==521 or op==522 then
  local d=difficulty();if op==521 then r.speed,r.minimumSpeed=F(2+d),F(6+d)else r.columns,r.rows=I(2+d),I(6+d)end
 elseif op==523 then local angle,radius=F(2),F(3);l.x,l.y=f(math.cos(angle)*radius),f(math.sin(angle)*radius)
 elseif op==524 then r.offsetRadius=F(2)
 elseif op==525 then o.x,o.y=F(2),F(3);o.z=o.x< -990 and 0 or 1
 elseif op==600 then r.position.x,r.position.y,r.position.z,r.value1d4=F(2),F(3),F(4),F(5)
 elseif op==601 then r.value1e4,r.value1e8,r.value1ec,r.value1f0,r.value1f4=I(2),I(3),I(4),I(5),I(6)
 else
  local rank=assert(g.host.rank)()
  if op==516 then
   local low,low2,high,high2=F(2),F(3),F(4),F(5);local t=(rank+1024)/2048
   r.speed,r.minimumSpeed=f((high-low)*t+low),f((high2-low2)*t+low2)
  elseif op==519 then
   local function mix(low,high)return bit.tobit(trunc(bit.tobit((high-low)*(rank+1024))/2048)+low)end
   local low,low2,high,high2=I(2),I(3),I(4),I(5);r.columns,r.rows=mix(low,high),mix(low2,high2)
  else
   local selected
   if op==514 or op==517 then selected=rank>=512 and 6 or rank< -512 and 2 or 4
   else selected=rank>=600 and 10 or rank>=200 and 8 or rank>=-200 and 6 or rank>=-600 and 4 or 2 end
   if op==514 or op==515 then r.speed,r.minimumSpeed=F(selected),F(selected+1)else r.columns,r.rows=I(selected),I(selected+1)end
  end
 end
 return true
end
function G.geometry(r,column,row,reference,random32)
 local speed=tonumber(r.speed);if r.rows>1 then speed=f(r.speed-(r.speed-r.minimumSpeed)*row/r.rows)end
 local angle,pattern=0,tonumber(r.pattern)
 local function random(high,low)local span=f(high-low);local unit=f(assert(random32)()/4294967296);return f(low+f(unit*span))end
 if pattern==0 or pattern==1 then
  if r.columns%2==1 then angle=f(math.floor((column+1)/2)*r.spread)else angle=f(math.floor(column/2)*r.spread+r.spread*.5)end
  if column%2==1 then angle=-angle end;if pattern==0 then angle=f(angle+reference)end;angle=f(r.angle+angle)
 elseif pattern>=2 and pattern<=5 then
  if pattern==2 or pattern==4 then angle=reference end
  if pattern==4 or pattern==5 then angle=f(f(math.pi)/r.columns+angle)end
  angle=f(r.spread*row+r.angle+f(column*f(2*math.pi)/r.columns+angle))
 elseif pattern==6 then angle=random(r.angle,r.spread)
 elseif pattern==7 then speed=random(r.speed,r.minimumSpeed);angle=f(r.spread*row+r.angle+f(column*f(2*math.pi)/r.columns))
 elseif pattern==8 then angle=random(r.angle,r.spread);speed=random(r.speed,r.minimumSpeed)end
 local normalized=V.normalize(angle);local x,y=tonumber(r.position.x),tonumber(r.position.y)
 if r.offsetRadius~=0 then x=f(x+f(math.cos(normalized)*r.offsetRadius));y=f(f(math.sin(normalized)*r.offsetRadius)+y)end
 return{angle=normalized,speed=speed,x=x,y=y,z=f(.1),vx=f(math.cos(normalized)*speed),vy=f(math.sin(normalized)*speed)}
end
return G
