-- TH05 enemy/script.asm的59项原分派表；所有时长在递增前判断，当前位置保持Q12.4。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local bit=require('bit');local V={}
local function velocity(e)e.vx,e.vy=M.polar(e.angle,e.speed)end
local function move(e,c)
    e.px,e.py=e.x,e.y;e.x,e.y=M.word(e.x+e.vx),M.word(e.y+e.vy)
    if bit.band(e.clip,1)~=0 and(e.x+256)%65536>=6656 or bit.band(e.clip,16)~=0 and(e.y+256)%65536>=6400 then c.gone=(c.gone+1)%65536;return true end
    return false
end
function V.entity(x,y)
    return{flag=3,age=0,x=x,y=y,px=0,py=0,vx=0,vy=0,hp=0,score=0,script=0,ip=0,speed=0,pattern=0,instruction_frame=0,loop=0,angle=0,angle_delta=0,
        animation_cels=1,frames_per_cel=4,animation_cel=0,clip=0,item=0,damaged=0,can_be_damaged=0,autofire=0,player_collision=0,left_half=x<3072 and 1 or 0,
        autofire_frame=0,autofire_interval=128,subtype=0,unused1=0,unused2=0,unused3=0,unused_tail={0,0,0,0,0},
        bullet={spawn_type=0,pattern=0,x=0,y=0,group=15,special_motion=0,spread=0,spread_delta=0,stack=0,stack_delta=0,angle=0,speed=42}}
end
function V.run(e,stage,c,random,out,tune)
    assert(type(out)=='function'and type(tune)=='function','TH05 VM缺少原发射/难度修正服务')
    local function emit(slot)
        local b={};for k,v in pairs(e.bullet)do b[k]=v end;b.x,b.y=M.word(b.x+e.x),M.word(b.y+e.y);c.emitter_slot,c.bullet_template=slot,b;tune(b);out('bullet',{slot=slot,template=b})
    end
    for budget=1,4096 do
        local function byte(d)local at=(e.script+e.ip+d)%65536;return assert(stage.data:byte(at+1),'TH05 VM读取原STD拥有范围之外：'..at)end
        local function word(d)return M.word(byte(d)+byte(d+1)*256)end
        local function signed(d)return(byte(d)+128)%256-128 end
        local op=byte(0);assert(op<=58,'TH05原未定义操作码返回值：'..op)
        local length,duration,timed=1,0,false
        local function removed()e.flag=2;return true end
        if op==0 then return removed()
        elseif op==1 then e.flag,e.pattern,e.hp,e.score,e.can_be_damaged,e.player_collision=1,byte(1),word(2),word(4),1,1;length=6
        elseif op==2 then
            if e.instruction_frame==0 then e.angle,e.speed=byte(1),byte(2);velocity(e)end
            if move(e,c)then return removed()end;length,duration,timed=4,byte(3),true
        elseif op==3 or op==4 or op==54 then
            if op~=54 and e.instruction_frame==0 then if op==4 then e.speed=byte(1)end;velocity(e)end
            if move(e,c)then return removed()end;length,duration,timed=op==4 and 3 or 2,byte(op==4 and 2 or 1),true
        elseif op==5 or op==6 then
            if e.instruction_frame==0 then e.angle,e.speed,e.angle_delta=byte(1),byte(2),byte(3)end;velocity(e)
            if op==6 then e.vx,e.vy=M.word(e.vx+signed(4)),M.word(e.vy+signed(5));length,duration=7,byte(6)else length,duration=5,byte(4)end
            if move(e,c)then return removed()end;e.angle=(e.angle+e.angle_delta)%256;timed=true
        elseif op==7 or op==8 then
            velocity(e)
            -- 原turn-current没有保护DX，分支实际取vector2返回的Y低字节；两种操作码共享该错误。
            if e.vy%256~=0 then e.vx,e.vy=M.word(e.vx+signed(1)),M.word(e.vy+signed(2));length,duration=4,byte(3)else length,duration=2,byte(1)end
            if move(e,c)then return removed()end;e.angle=(e.angle+e.angle_delta)%256;timed=true
        elseif op==9 then if e.instruction_frame==0 then e.px,e.py=e.x,e.y end;length,duration,timed=2,byte(1),true
        elseif op==10 then
            if e.instruction_frame==0 then e.vx=0 end;e.vy=c.scroll_delta;if move(e,c)then return removed()end;length,duration,timed=2,byte(1),true
        elseif op==11 or op==12 then
            if e.instruction_frame==0 then e.angle,e.angle_delta=0,byte(2)end;e.vx=M.polar(e.angle,byte(1));e.vy=signed(3)
            if op==12 then e.vx,e.vy=e.vy,e.vx end;if move(e,c)then return removed()end;e.angle=(e.angle+e.angle_delta)%256;length,duration,timed=5,byte(4),true
        elseif op==13 then e.angle=(byte(1)+M.angle(e.x,e.y,c.player_x,c.player_y))%256;e.speed=byte(2);velocity(e);length=3
        elseif op==14 then e.angle=(e.angle+byte(1))%256;velocity(e);length=2
        elseif op==15 then e.speed=(e.speed+byte(1))%256;velocity(e);length=2
        elseif op==16 then e.angle=random:next16()%256
        elseif op==17 or op==55 or op==57 then emit(op==55 and 2 or op==57 and 1 or 0)
        elseif op==18 then e.autofire=0;local b=e.bullet;b.spawn_type,b.group,b.angle,b.speed,b.pattern=byte(1),byte(2),byte(3),byte(4),byte(5);length=6
        elseif op==19 then e.bullet.spawn_type=byte(1);length=2
        elseif op==20 then e.bullet.x,e.bullet.y=word(1),word(3);length=5
        elseif op==21 then e.bullet.angle=byte(1);length=2
        elseif op==22 or op==31 then e.bullet.angle=(e.bullet.angle+byte(1))%256;length=2
        elseif op==23 then e.bullet.angle=random:next16()%256
        elseif op==24 then e.bullet.pattern=byte(1);length=2
        elseif op==25 then e.bullet.speed=byte(1);length=2
        elseif op==26 then e.bullet.speed=(e.bullet.speed+byte(1))%256;length=2
        elseif op==27 then e.bullet.group=byte(1);length=2
        elseif op==28 then
            local base,perf=byte(1),c.playperf;local interval
            if perf>32 then interval=(base-math.floor(base*(perf-32)/64))%65536;if interval%256<16 then interval=16 end
            else interval=base+math.floor(base*(32-perf)/64);if interval>=256 then interval=255 end end
            e.autofire_interval=c.rank==0 and 255 or interval%256;length=2
        elseif op==29 then e.autofire=1
        elseif op==30 then e.autofire=0
        elseif op==32 then e.bullet.spread,e.bullet.spread_delta=byte(1),byte(2);length=3
        elseif op==33 then e.bullet.stack,e.bullet.stack_delta=byte(1),byte(2);length=3
        elseif op==34 then e.clip=bit.bor(e.clip,1)
        elseif op==35 then e.clip=bit.bor(e.clip,16)
        elseif op==36 then e.clip=17
        elseif op==37 then e.animation_cels,e.frames_per_cel=byte(1),byte(2);length=3
        elseif op==38 then out('sound',byte(1));length=2
        elseif op==39 then e.pattern=byte(1);length=2
        elseif op==40 then e.can_be_damaged,e.autofire=0,0
        elseif op==41 then e.can_be_damaged,e.autofire=1,c.rank==3 and 1 or 0
        elseif op==42 then e.player_collision=0
        elseif op==43 then e.player_collision=1
        elseif op==44 or op==45 then
            e.px,e.py=e.x,e.y;if op==44 then e.x,e.y=word(1),word(3)else e.x,e.y=M.word(e.x+word(1)),M.word(e.y+word(3))end;length,duration,timed=5,0,true
        elseif op==46 then e.pattern=(e.pattern+byte(1))%256;length=2
        elseif op==47 or op==48 then e.angle,e.speed=byte(1),byte(2);if op==48 and e.left_half==0 then e.angle=(128-e.angle)%256 end;velocity(e);length=3
        elseif op==49 then e.speed=byte(1);velocity(e);length=2
        elseif op==50 or op==51 then
            if e.loop<byte(2)then e.loop=(e.loop+1)%256;length=-byte(1)else e.loop=0;length=3 end
        elseif op==52 then length=e.subtype==byte(1)and 3 or(3+byte(2))%256
        elseif op==53 then length=-byte(1)
        elseif op==56 then e.bullet.special_motion=byte(1);length=2
        elseif op==58 then e.bullet.angle=(byte(1)+M.angle(M.word(e.x+e.bullet.x),M.word(e.y+e.bullet.y),c.player_x,c.player_y))%256;length=2
        else error('TH05原操作码未实现：'..op)end
        if timed then
            if duration>e.instruction_frame then e.instruction_frame=(e.instruction_frame+1)%256 else e.instruction_frame,e.ip=0,M.word(e.ip+length)end;return false
        end
        e.ip=M.word(e.ip+length)
    end
    error('TH05同一帧的原敌机脚本没有返回')
end
V.math=M
return V
