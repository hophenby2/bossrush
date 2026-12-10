local S=dofile('mod/GAME/original/pc98/th02_shots.lua');local input=assert(io.open(arg[1],'rb'));local output=assert(io.open(arg[2],'wb'))
local data=input:read('*a');input:close();local at=1
local function byte()local n=data:byte(at);at=at+1;return assert(n)end
local function word()return byte()+byte()*256 end
local function signed()local n=word();return(n+32768)%65536-32768 end
local function long()return word()+word()*65536 end
local function emitword(n)n=n%65536;output:write(string.char(n%256,math.floor(n/256)))end
local function emitlong(n)emitword(n);emitword(math.floor(n/65536))end
while at<=#data do
    local left,top,width,height=signed(),signed(),signed(),signed();local level,page,bombing=byte(),byte(),byte();assert(byte()==0)
    local frame,score,mask=long(),long(),byte();local m=S.new();m.score_delta,m.bomb_mask=score,mask
    for i=0,37 do local b=m.entities[i];b.flag,b.age=byte(),byte();for page=0,1 do b.pos[page].x,b.pos[page].y=signed(),signed()end;b.vx,b.vy,b.patnum,b.from_option=signed(),signed(),byte(),byte()==1 end
    local events={};local damage=S.hittest(m,left,top,width,height,level,{page_back=page,bombing=bombing==1,stage_frame=frame},function(kind,q)assert(kind=='sparks');events[#events+1]=q end)
    emitword(damage);emitlong(m.score_delta);emitword(#events)
    for i=0,37 do local b=m.entities[i];output:write(string.char(b.flag,b.age));for page=0,1 do emitword(b.pos[page].x);emitword(b.pos[page].y)end;emitword(b.vx);emitword(b.vy);output:write(string.char(b.patnum,b.from_option and 1 or 0))end
    for _,q in ipairs(events)do emitword(q.x);emitword(q.y);emitword(q.speed);emitword(q.count);emitword(q.unused and 1 or 0)end
end
output:close()
