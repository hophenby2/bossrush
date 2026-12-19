-- 只装入 tools/th3x-tests/native_engine.py 的独立测试目录。
local T={}
function T.install()
    SaveResume.INTERVAL=math.huge
    local log=assert(io.open('futari.log','w'))
    local function note(...)
        log:write(table.concat({...},' '),'\n')
        log:flush()
    end
    local done,started,bossRef=false,false
    local frame,bar,age,point=0,0,0,0
    local capture,preview,menuFrames
    local cover=Class(object)
    function cover:init()
        self.group,self.layer,self.bound=GROUP.GHOST,LAYER.TOP,false
    end
    function cover:render()
        SetViewMode('ui')
        stage_selects[102].preview(320,240,0,1,110,170)
    end
    local mask,render=mask_fader.frame,RenderFunc
    mask_fader.frame=function() end
    local single=tonumber(os.getenv('FUTARI_SINGLE'))
    local limit={4750,2460,3800}
    local input=GetInput
    local hit,initialHP=false,nil
    function GetInput()
        input()
        if started then
            KeyState.shoot=age>=60 and age<110
            KeyState.spell=false
        end
    end
    local function step()
        frame=frame+1
        assert(frame<16000,'关卡未结束')
        if player and IsValid(player) then
            player.protect=(not single and age>=520 and not hit) and 0 or 600
        end
        DoFrame()
        mask(mask_fader)
        ext.achievement:frame()
        ext.MusicChange:frame()
        if not started and stage.current_stage and stage.current_stage.stage_name=='menu' then
            menuFrames=(menuFrames or 0)+1
            if menuFrames<100 then return end
            if not preview then
                preview=New(cover)
                capture='menu'
                return
            end
            object.RawDel(preview)
            local p=dofile('mod/original_practice.lua')
            assert(#p.cards(102)==13 and #p.chapters(102)==11)
            started=true
            if single then
                lstg.var.sc_group={102,single}
                stage.group.PracticeStart('Spell Practice@Spell Practice',true,'project:reimu_player')
            else
                stage.group.PracticeStart('futari15@Futari15',false,'project:reimu_player')
            end
            note('进入',single or 0)
        end
        if not started then return end
        if bossRef and not IsValid(bossRef) then
            assert(bar==(single or 3))
            assert(single or hit,'没有观察到敌弹命中')
            for _,o in ObjList(GROUP.ENEMY_BULLET) do assert(not o.futari_shot) end
            note('结束',frame)
            done=true
            return
        end
        local s=stage.current_stage and stage.current_stage.futari
        if not s then return end
        bossRef=_boss
        if s.bar~=bar then
            assert(s.bar==(single or bar+1))
            bar,age,point=s.bar,0,0
            initialHP=bossRef.hp
            local record={stageName=stage.current_stage.stage_name,stageExtendInfo=Serialize(lstg.var)}
            assert(GameContent.supportsRecord(record),'练习录像入口不匹配')
            note('切管',bar,frame,bossRef.hp)
        end
        age=age+1
        if not hit and player.death>0 then
            note('自机中弹',bar,age,player.death)
            hit=true
        end
        if age==180 then
            note('实射扣血',bar,initialHP-bossRef.hp)
            assert(initialHP>bossRef.hp)
        end
        if s.attack and s.attack~=point then
            point=s.attack
            note('攻击',bar,point,age,#s.live)
        end
        if age==180 or age==480 or age%1000==0 or age==limit[bar]-10
            or bar==3 and point==3 and age%48==0 and age>3200 then
            capture=bar..'-'..age
            note('渲染',capture,#s.live,bossRef.x,bossRef.y,bossRef.a,bossRef.b)
        end
        if age==480 then
            assert(bossRef.colli and bossRef.a>70 and bossRef.b>60)
            -- 当前帧已出界或碰撞消失的对象到下次推进前仍在列表内。
            local b
            for _,v in ipairs(s.live) do
                if not v.dead then
                    assert(v.object and IsValid(v.object),'逻辑弹缺少引擎对象')
                    b=b or v
                end
            end
            assert(b,'没有可消除的弹')
            object.Kill(b.object)
            assert(b.dead)
        end
        if age==(single and 600 or limit[bar]) then
            assert(point==(single and 1 or ({4,2,3})[bar]),'未进入预期攻击')
            Damage(bossRef,bossRef.hp*20)
            assert(bossRef.hp<=0)
        end
    end
    function FrameFunc()
        local ok,err=xpcall(function()
            for i=1,32 do
                if done then break end
                step()
                if capture then break end
            end
        end,debug.traceback)
        if not ok then note(err);done=true end
        return done
    end
    function RenderFunc()
        if done then return end
        local ok,err=xpcall(function()
            render()
            if capture then
                Snapshot('snapshot/ultra-'..capture..'.png')
                capture=nil
            end
        end,debug.traceback)
        if not ok then note(err);done=true end
    end
    GameExit=function() log:close() end
end
return T
