-- 独立目录中的原生录像观测；不改按键、种子、位置、攻击或受击处理。
local T={}
function T.install()
    local path=assert(os.getenv('BOSSRUSH_REPLAY_PATH'),'缺少录像路径')
    local info=plus.ReplayManager.ReadReplayInfo(path)
    assert(info.gameVersion==plus.REPLAY_GAME_VERSION and #info.stages==1,'专项需要单关录像')
    local record=info.stages[1]
    local initial=DeSerialize(record.stageExtendInfo)
    assert(initial.sc_group and initial.sc_group[1]==33,'当前专项仅验收风神录的正式点弹与直线光')
    local ffi=require('ffi')
    ffi.cdef[[void* gzopen(const char*,const char*);int gzwrite(void*,const void*,unsigned int);int gzclose(void*);]]
    local z=ffi.load('z')
    local G=dofile('macos/threat_capture_geometry.lua')
    local _,ctx,reader=lstg.AndroidObjectAccess()
    reader=ffi.cast('double(*)(void*,unsigned int,int)',reader)
    local ids,serial={},0
    local geometry=z.gzopen(assert(os.getenv('BOSSRUSH_MAC_DATA'))..'/bossrush/User/replay.geometry.f64.gz','wb3')
    assert(geometry~=nil)
    local route=assert(io.open('User/replay.route.tsv','wb'))
    route:write('frame\tx\ty\tboss_x\tboss_y\tprotect\tdeath\thit\tcheat\n')
    local current,oldInit
    local boss,start,age,loaded,finished,ready,tick=nil,nil,0,false,false,0,0
    local count,buffer=0,ffi.new('double[?]',20*8192)
    local captures={};local shots={}
    local function json(p,value)local f=assert(io.open(p,'wb'));f:write(Serialize(value));f:close()end
    local function flush()
        if count==0 then return end
        local p=player
        local header=ffi.new('double[5]',{age,p.x,p.y,(p.protect or 0)<=0 and (p.death or 0)<=0 and not p.hit and 1 or 0,count})
        assert(z.gzwrite(geometry,header,40)==40)
        assert(z.gzwrite(geometry,buffer,count*160)==count*160)
        count=0
    end
    local function emit(o,part,shape,x,y,a,b,rot,active,role,source,u0,u1,u2,u3,px,py)
        if count==8192 then flush()end
        local uid=tonumber(reader(ctx,rawget(o,2),19))
        if not ids[uid] then serial=serial+1;ids[uid]=serial end
        local row={age,ids[uid],part,shape,x,y,a,b,rot,GetAttr(o,'group'),o._index or o.index or o.t10_color or 0,
            active and 1 or 0,role,source or -1,u0 or 0,u1 or 0,u2 or 0,u3 or 0,px or x,py or y}
        for i=1,20 do buffer[count*20+i-1]=assert(tonumber(row[i]))end
        count=count+1
    end
    local function issue(_,message)error('录像几何缺漏：'..tostring(message))end
    local function prepareCard()
        dofile('mod/original_practice.lua').cards(33) -- 与练习菜单一致，先完成作品的惰性加载。
        current=_sc_pr_table[33][initial.sc_group[2]].sc_group[1].card
        oldInit=current.init
        current.init=function(o,...)
            boss=o;start=stage.current_stage.timer;age=0
            return oldInit(o,...)
        end
    end
    local found=false
    for i=1,100 do
        local name,fn=debug.getupvalue(laser.frame,i);if not name then break end
        if name=='checkPlayers' then
            debug.setupvalue(laser.frame,i,function(o)
                if start and IsValid(player) then
                    age=stage.current_stage.timer-start
                    emit(o,0,3,o.x,o.y,o.l1,o.l2,o.rot,o.colli and o.alpha>.999,1,nil,o.l3,o.w);flush()
                end
                return fn(o)
            end);found=true;break
        end
    end
    assert(found,'没有接到正式直线光检查')
    local collision=CollisionCheck
    CollisionCheck=function(a,b,...)
        if start and IsValid(player) and a==GROUP.PLAYER and b==GROUP.ENEMY_BULLET then
            age=stage.current_stage.timer-start
            for _,group in ipairs({GROUP.ENEMY_BULLET,GROUP.INDES,GROUP.ENEMY_BULLET2,GROUP.ENEMY,GROUP.NONTJT})do
                for _,o in ObjList(group)do if not o.IsLaser then G.object(o,emit,issue,nil,true)end end
            end
            flush()
        end
        return collision(a,b,...)
    end
    local function finish()
        if finished then return end;finished=true;flush();route:close();assert(z.gzclose(geometry)==0)
        current.init=oldInit
        json('User/replay-probe.json',{path=path,frames=record.frameCount,read=replayReader and replayReader._read,
            seed=record.randomSeed,group=initial.sc_group,captures=captures,objects=serial,
            observation='原生录像回放，输入、种子、自机和攻击均未改动，原有练习选项照常保留'})
    end
    ext.Debugging=function()end
    AndroidFocus=function()end -- 仅关闭观测进程因失焦产生的额外暂停，不改录像输入。
    SaveSpellCardData=function()end
    local frame,render=FrameFunc,RenderFunc
    function FrameFunc()
        tick=tick+1
        local quit=frame()
        if not loaded and stage.current_stage and stage.current_stage.stage_name=='menu'
            and stage.current_stage.timer>15 and not stage.next_stage then
            ready=ready+1
            if ready>=10 then prepareCard();stage.Set('load',path,record.stageName);loaded=true end
        end
        if start and IsValid(player) then
            age=stage.current_stage.timer-start
            route:write(('%d\t%.17g\t%.17g\t%.17g\t%.17g\t%d\t%d\t%d\t%d\n'):format(age,player.x,player.y,
                boss.x,boss.y,player.protect or 0,player.death or 0,player.hit and 1 or 0,cheat and 1 or 0))
            if age>=120 and age%120==0 then shots[age]=true end
        end
        if loaded and replayReader and replayReader._read>=record.frameCount then finish();return true end
        if tick>record.frameCount+600 then finish();error('录像未按预期结束')end
        return quit
    end
    function RenderFunc()
        render()
        if shots[age] and not captures[tostring(age)] then
            if not plus.DirectoryExists('snapshot') then plus.CreateDirectory('snapshot')end
            local out=('snapshot/replay-%04d.png'):format(age);Snapshot(out);captures[tostring(age)]=out
        end
    end
end
return T
