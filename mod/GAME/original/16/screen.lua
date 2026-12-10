-- TH16 ScreenEffect：19号更新链中的淡入淡出、闪光、保持及两种震动。
local bit=require('bit')
local T=dofile('mod/GAME/original/16/timer.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local S={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
function S.new(safe,unsafe)return{safe=assert(safe),unsafe=assert(unsafe),rows={},shake_stage={0,0},shake_game={0,0},cancel=0}end
function S.add(s,mode,a,b,c,d,priority)
    assert(mode>=0 and mode<=9,'TH16未知屏幕效果')
    local e={mode=mode,a=a,b=b,c=c,d=d,priority=priority,alpha=mode==3 and 255 or 0,unk=0,time=T.new()}
    T.reset(e.time);s.rows[#s.rows+1]=e;return e
end
local function shake(s,e,amount,rng,asymmetric)
    for axis=1,2 do
        local n=R.next32(rng)%3;local value=n==0 and 0 or n==1 and amount or f(-amount)
        s.shake_stage[axis]=value;s.shake_game[axis]=asymmetric and axis==1 and n==2 and amount or value
    end
end
function S.tick(s,e,scale,blocked)
    local mode,t=e.mode,e.time;local current=t.current
    if s.cancel~=0 and(mode<=5 or mode==8)then return false end
    if mode==0 or mode==3 then
        if e.a~=0 then e.alpha=math.max(0,trunc(f(255-f(f(t.fraction*255)/e.a))))end
        if current>=e.a then return false end;T.tick(t,scale)
    elseif mode==2 or mode==5 then
        if e.a~=0 then e.alpha=math.max(0,current<e.a and trunc(f(f(t.fraction*255)/e.a))or 255)end
        if current>=e.a+2 then return false end;if not blocked then T.tick(t,scale)end
    elseif mode==6 or mode==7 then
        if e.unk==0 then if e.a~=0 and current<=e.a then e.alpha=trunc(f(f(t.fraction*128)/e.a))end
        elseif current<=8 then e.alpha=128-trunc(f(f(t.fraction*128)/8))else return false end;T.tick(t,scale)
    elseif mode==9 then e.alpha=255;if current>=e.a then return false end;T.tick(t,scale)
    elseif mode==4 then
        local alpha=bit.rshift(e.c,24)
        if current<e.a then e.alpha=math.max(0,alpha-trunc(f(f(alpha*t.fraction)/e.a)))
        else e.b=e.b-1;e.alpha=0;if e.b<=0 then return false end;T.set(t,0)end;T.tick(t,scale)
    elseif mode==1 then
        T.tick(t,scale);if t.current>=e.a then return false end
        local amount=f(f(f(f(e.c-e.b)*t.fraction)/e.a)+e.b);shake(s,e,amount,s.unsafe,true)
    elseif mode==8 then
        if blocked then return true end;T.tick(t,scale)
        local ratio
        if t.current<e.b then ratio=f(t.fraction/e.b)
        elseif t.current<e.c+e.b then ratio=1
        elseif t.current<e.d+e.c+e.b then ratio=f(f((e.d+e.c+e.b)%4294967296-t.fraction)/f(e.d%4294967296))
        else return false end
        shake(s,e,f(e.a*ratio),s.safe,false)
    end
    return true
end
function S.update(s,scale,blocked)
    local rows={};for _,e in ipairs(s.rows)do if S.tick(s,e,scale,blocked)then rows[#rows+1]=e end end;s.rows=rows
end
function S.draw(s,priority,draw)
    for _,e in ipairs(s.rows)do if e.priority==priority and e.mode~=1 and e.mode~=8 then
        local field=e.mode==4 or e.mode==7;local color=bit.bor(bit.lshift(e.alpha,24),e.mode==4 and bit.band(e.c,0xffffff)or e.b)
        draw(field,color,e.mode)
    end end
end
function S.end_frame(s)s.shake_stage={0,0};s.shake_game={0,0}end
return S
