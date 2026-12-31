-- 1.20a. The pointers in a returned frame are valid until the next step or close.
local ffi=require('ffi')
local api={}
if not pcall(ffi.typeof,'BRLE_Frame') then
    ffi.cdef[[
        typedef struct {double angle,rotation;float x,y,speed,radius,scale,alpha,blend;
                        int age,kind,color,phase,slot,flags,damage;} BRLE_Shot;
        typedef struct {float corners[8];int slot,color,active,damage,kind;float alpha;} BRLE_Beam;
        typedef struct { float x,y,speed,radius; int kind,solid,time,delay,hp,move,fire,a,b;
            float moveArg;int extra[7]; } BRLE_Spawn;
        typedef struct { float x,y,radius,angle; int slot,kind,hp,age,solid,row; } BRLE_Enemy;
        typedef struct {float x,y,angle;int slot,kind,age;} BRLE_Pickup;
        typedef struct {float x,y,x2,y2;int second,count,beams,tick,invalid;
                        const BRLE_Shot* shots;const BRLE_Beam* lasers;
                        const BRLE_Enemy* enemies; int live,activated,bombDamage,sound[59];
                        int kills,drops,collected,bombPickups,power,score,points,pickupCount;
                        const BRLE_Pickup* pickups;
                        int lives,flower,bonus,phaseDrops,cancelDrops,hits,captures,totalPoints,titleIndex,member,reservePower,souls;
                        float reserveX,reserveY; int bottle,flashCharge;} BRLE_Frame;
        int BRLE_Graze(void*);
        int BRLE_Flash(void*);
        const BRLE_Frame* BRLE_Finish(void*,void*,int,int,int);
        int BRLE_Hit(void*);
        int BRLE_Exchange(void*);
        int BRLE_Drop(void*,void*,int);
        int BRLE_Miss(void*,float,float,int);
        int BRLE_Version(void);
        int BRLE_Available(int);
        const char* BRLE_Error(void);
        void* BRLE_Open(int,int,int,int,int,int,int,unsigned,unsigned);
        int BRLE_Bomb(void*,int,int);
        void* BRLE_OpenPilot(int,int,unsigned);
        const BRLE_Frame* BRLE_Pilot(void*,float,float,int,int,int);
        void* BRLE_OpenRoad(int,int,int,int,int,unsigned,const BRLE_Spawn*,int);
        void BRLE_Defeat(void*,int);
        const BRLE_Frame* BRLE_Step(void*,float,float,int);
        int BRLE_Cancel(void*,void*,int,int);
        void BRLE_Remove(void*,int,int);
        void BRLE_Close(void*);
    ]]
end
local library
local function lib()
    if not library then
        local path=os.getenv('BOSSRUSH_LENEN_LIBRARY')
        if not path and ffi.os=='OSX' then path='@executable_path/../Frameworks/libbossrush_lenen.dylib' end
        if not path and ffi.os=='Windows' then path='bossrush_lenen.dll' end
        if not path and ffi.os=='Linux' and AndroidPlatform then path='libbossrush_lenen.so' end
        library=ffi.load(assert(path,'未安装连缘运行库'))
    end
    return library
end
function api.available(game)
    local ok,result=pcall(function()return lib().BRLE_Version()==8 and lib().BRLE_Available(game) end)
    return ok and result==1
end
function api.open(game,row,seed)
    local dll=lib()
    local p=dll.BRLE_Open(game,row.stage,row.slot,row.rank,row.character,row.hp,row.ticks,seed,row.routine)
    if p==nil then error(ffi.string(dll.BRLE_Error())) end
    return ffi.gc(p,dll.BRLE_Close)
end
function api.pilot(game,character,seed)
    local dll=lib()
    local p=dll.BRLE_OpenPilot(game,character,seed)
    if p==nil then error(ffi.string(dll.BRLE_Error())) end
    return ffi.gc(p,dll.BRLE_Close)
end
function api.graze(p)
    local value=library.BRLE_Graze(p)
    if value<0 then error(ffi.string(library.BRLE_Error())) end
    return value
end
function api.flash(p)
    local front=library.BRLE_Flash(p)
    if front<0 then error(ffi.string(library.BRLE_Error())) end
    return front
end
function api.bomb(p,rank,stock)
    local ticks=library.BRLE_Bomb(p,rank,stock)
    if ticks<0 then error(ffi.string(library.BRLE_Error())) end
    return ticks
end
function api.shoot(p,x,y,power,fire,slow)
    local frame=library.BRLE_Pilot(p,x,y,power,fire and 1 or 0,slow and 1 or 0)
    if frame==nil then error(ffi.string(library.BRLE_Error())) end
    return frame[0]
end
function api.road(game,row,seed)
    local dll=lib()
    local actors=dofile(('Resources/LenEn/Le%02d/road-%d.lua'):format(game,row.road))
    local data=ffi.new('BRLE_Spawn[?]',#actors)
    for i,v in ipairs(actors) do
        local a=data[i-1]
        a.x,a.y,a.speed,a.radius=v[1],v[2],v[3],v[4]
        a.kind,a.solid,a.time,a.delay,a.hp=v[5],v[6],v[7],v[8],v[9]
        a.move,a.fire,a.a,a.b,a.moveArg=v[10],v[11],v[12],v[13],v[14]
        for j=0,6 do a.extra[j]=v[j+15] end
    end
    local p=dll.BRLE_OpenRoad(game,row.stage,row.rank,row.character,row.start,seed,data,#actors)
    if p==nil then error(ffi.string(dll.BRLE_Error())) end
    return ffi.gc(p,dll.BRLE_Close)
end
function api.exchange(pilot)
    return library.BRLE_Exchange(pilot)==1
end
function api.hit(pilot)
    local score=library.BRLE_Hit(pilot)
    if score<0 then error(ffi.string(library.BRLE_Error())) end
    return score
end
function api.finish(pilot,phase,value,captured,survival)
    local frame=library.BRLE_Finish(pilot,phase,value,captured and 1 or 0,survival and 1 or 0)
    if frame==nil then error(ffi.string(library.BRLE_Error())) end
    return frame[0]
end
function api.miss(pilot,x,y,power)
    local left=library.BRLE_Miss(pilot,x,y,power)
    if left<0 then error(ffi.string(library.BRLE_Error())) end
    return left
end
function api.drop(pilot,road,slot)
    if library.BRLE_Drop(pilot,road,slot)~=1 then error(ffi.string(library.BRLE_Error())) end
end
function api.defeat(p,slot)
    library.BRLE_Defeat(p,slot)
end
function api.step(p,x,y,hp)
    local frame=library.BRLE_Step(p,x,y,hp)
    if frame==nil then error(ffi.string(library.BRLE_Error())) end
    return frame[0]
end
function api.cancel(p,pilot,slot,reverse)
    local result=library.BRLE_Cancel(p,pilot,slot,reverse and 1 or 0)
    if result<0 then error(ffi.string(library.BRLE_Error())) end
    return result==1
end
function api.remove(p,slot,age)
    library.BRLE_Remove(p,slot,age)
end
function api.close(p)
    if p~=nil then library.BRLE_Close(ffi.gc(p,nil)) end
end
return api
