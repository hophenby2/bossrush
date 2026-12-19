-- 转换后的函数只访问本次练习的定长工作区。所有地址都相对版本模块，
-- 先截成 24 位，再由这里读写，原作指针不会成为本机指针。
local ffi,bit=require('ffi'),require('bit')
local mask,shr,sar,shl,I=bit.band,bit.rshift,bit.arshift,bit.lshift,bit.tobit
local floor,ceil=math.floor,math.ceil
local function trunc(x) return x<0 and ceil(x) or floor(x) end
local function U(x) return x<0 and x+4294967296 or x end
local function S(x,n) return sar(shl(x,32-n),32-n) end
local function mul(a,b) return I(a*mask(b,65535)+shl(a*shr(b,16),16)) end
local function high(a,b)
    local y=floor(b/65536)
    return I(floor((a*y+floor(a*(b-y*65536)/65536))/65536))
end
local function div(x,y)
    if y==0 then error('原作控制器除数为零') end
    return I(trunc(x/y))
end
local function clz(x)
    if x==0 then return 32 end
    local n=0
    while x>0 do n=n+1 x=shl(x,1) end
    return n
end
local function addr(p) return mask(p,0xffffff) end
local function bytepair(v) return string.char(tonumber(v,16)) end
local function new(ver)
    local dir='mod/GAME/cave/'..ver..'/'
    local cfg=dofile(dir..'data.lua')
    local mem=ffi.new('uint8_t[?]',0x1000010)
    local pc=ver=='steam'
    local function ptr(p) return mem+addr(p) end
    local function W(p) return ffi.cast('int32_t*',ptr(p))[0] end
    local function H(p) return ffi.cast('uint16_t*',ptr(p))[0] end
    local function B(p) return mem[addr(p)] end
    local function w(p,v) ffi.cast('int32_t*',ptr(p))[0]=I(v) end
    local function h(p,v) ffi.cast('uint16_t*',ptr(p))[0]=v end
    local function b(p,v) mem[addr(p)]=v end
    local function D(p) return ffi.cast('double*',ptr(p))[0] end
    local function d(p,v) ffi.cast('double*',ptr(p))[0]=v end
    if not pc then
        local swap=bit.bswap
        local wr,hr,ww,hh=W,H,w,h
        W=function(p) return swap(wr(p)) end
        H=function(p) return shr(swap(hr(p)),16) end
        w=function(p,v) ww(p,swap(v)) end
        h=function(p,v) hh(p,shr(swap(v),16)) end
        local num=ffi.new('double[1]')
        local words=ffi.cast('int32_t*',num)
        D=function(p)
            local hi,lo=W(p),W(p+4)
            if hi==0 or hi==-1 then return lo end
            words[0],words[1]=lo,hi
            return num[0]
        end
        d=function(p,v)
            if v==trunc(v) and math.abs(v)<2147483648 then w(p,v<0 and -1 or 0) w(p+4,v)
            else num[0]=v w(p,words[1]) w(p+4,words[0]) end
        end
    end
    for p,hex in pairs(cfg.tables) do
        local s=hex:gsub('..',bytepair)
        ffi.copy(ptr(p),s,#s)
    end
    cfg.tables=nil
    local r,code,host={},{},{}
    for i=0,80 do r[i]=0 end
    local V={shotFunctions={},pc=pc,ver=ver,cfg=cfg,r=r,code=code,host=host,W=W,H=H,B=B,w=w,h=h,b=b,D=D,d=d}
    local function push(x) r[4]=r[4]-4 w(r[4],x) end
    local function pop() local x=W(r[4]) r[4]=r[4]+4 return x end
    local function cmp(x,y,n)
        if n<32 then
            r[8]=S(x,n)-S(y,n)
            r[9]=mask(x,2^n-1)-mask(y,2^n-1)
        else r[8],r[9]=x-y,U(x)-U(y) end
    end
    local function test(x,n)
        r[8]=n==32 and x or S(x,n)
        r[9]=math.abs(r[8])
        return x
    end
    local function inc(x,y)
        local v=I(x+y)
        r[8]=v
        return v
    end
    local function plus(x,y,c)
        local v=U(x)+U(y)+(c and 1 or 0)
        r[8]=I(v)
        r[9]=v>=4294967296 and -1 or v
        return r[8]
    end
    local function sub(x,y,c)
        local v=U(x)-U(y)-(c and 1 or 0)
        r[8],r[9]=I(v),v
        return r[8]
    end
    local function product(y,unsigned)
        local x=r[0]
        if unsigned then x,y=U(x),U(y) end
        r[0],r[2]=mul(x,y),high(x,y)
    end
    local function quot(y,unsigned)
        local x=U(r[0])+(unsigned and U(r[2]) or r[2])*4294967296
        if unsigned then y=U(y) end
        local q=div(x,y)
        r[0],r[2]=q,I(x-(unsigned and U(q) or q)*y)
    end
    local function F(p) return ffi.cast('float*',ptr(p))[0] end
    local function f(p,x) ffi.cast('float*',ptr(p))[0]=x end
    local function fcmp(y)
        local x=r[10]
        r[18]=x==y and 0x4000 or x<y and 0x100 or x>y and 0 or 0x4500
    end
    local function even(x)
        x=bit.bxor(x,shr(x,4))
        x=bit.bxor(x,shr(x,2))
        return mask(bit.bxor(x,shr(x,1)),1)==0
    end
    local function fpin(v) for i=17,11,-1 do r[i]=r[i-1] end r[10]=v end
    local function fpout() local v=r[10] for i=10,16 do r[i]=r[i+1] end return v end
    function V.envTrunc()
        local n=trunc(fpout())
        r[2]=floor(n/4294967296)
        return I(n)
    end
    local function carry(x,y,c)
        local v=U(x)+U(y)+c
        r[41]=v>=4294967296 and 1 or 0
        return I(v)
    end
    local function ash(x,n)
        r[41]=x<0 and mask(x,2^n-1)~=0 and 1 or 0
        return sar(x,n)
    end
    local function save(n) for i=n,31 do w(r[1]-(33-i)*8+4,r[i]) end end
    local function restore(n) for i=n,31 do r[i]=W(r[1]-(33-i)*8+4) end end
    local function arg(i)
        if pc then return W(r[4]+i*4) end
        if i<=8 then return r[i+2] end
        return W(r[1]+0x54+(i-9)*8)
    end
    V.arg=arg
    local function call(p)
        p=addr(p)
        local hook=host[p]
        if hook then
            local v=hook(arg(1),arg(2),arg(3),arg(4),arg(5),arg(6))
            if pc then r[0]=v or 0 r[4]=r[4]+4 else r[3]=v or 0 end
            return
        end
        local last=V.last
        local prev=V.bullet
        if V.shotFunctions[p] then V.bullet=arg(1) end
        while p do
            local action=code[p]
            if not action then error(('缺少 %s 控制器 %06x，调用点 %06x'):format(ver,p,V.last or 0)) end
            V.limit=V.limit-1
            if V.limit<0 then error(('控制流未收敛 %s %06x'):format(ver,p)) end
            V.last=p
            p=action()
        end
        V.last,V.bullet=last,prev
    end
    local function run(p,...)
        V.limit=2000000
        if pc then
            r[4]=0xffe000
            for i=select('#',...),1,-1 do push(select(i,...)) end
            push(0)
        else
            r[1]=0xffe000
            for i=1,select('#',...) do r[2+i]=select(i,...) end
        end
        call(p)
        return r[pc and 0 or 3]
    end
    V.run=run
    local function span(p,n)
        assert(n>=0 and addr(p)+n<=0x1000000,'原作工作区越界')
        return ptr(p)
    end
    host[pc and 0x101ce0 or 0x73bd0]=function(p,v,n) ffi.fill(span(p,n),n,v) return p end
    host[pc and 0x101cf0 or 0x72260]=function(p,q,n) ffi.copy(span(p,n),span(q,n),n) return p end
    local env={r=r,F=F,f=f,fcmp=fcmp,even=even,W=W,H=H,B=B,D=D,w=w,h=h,b=b,d=d,mask=mask,shl=shl,shr=shr,sar=sar,
        inv=bit.bnot,xor=bit.bxor,bor=bit.bor,rol=bit.rol,I=I,S=S,U=U,trunc=trunc,C=call,
        mul=mul,high=high,div=div,clz=clz,ash=ash,carry=carry,save=save,restore=restore,
        push=push,pop=pop,cmp=cmp,test=test,inc=inc,plus=plus,sub=sub,product=product,
        quot=quot,fpin=fpin,fpout=fpout}
    for i=1,cfg.files do
        local init=dofile(dir..('flow%02d.lua'):format(i))
        setfenv(init,env)(code)
    end
    return V
end
return new
