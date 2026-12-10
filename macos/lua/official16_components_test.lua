-- TH16原始ANM/发射器/弹池的实际Metal联调；固定靶点，不计作完整关卡/自机验收。
local Test={}
function Test.install()
    ext.Debugging=function()end;AndroidFocus=function()end
    GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    local file=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local request=DeSerialize(file:read('*a'));file:close()
    local ffi,bit=require('ffi'),require('bit')
    local A=dofile('mod/GAME/original/16/anm_manager.lua')
    local S=dofile('mod/GAME/original/16/anm_sprite.lua')
    local B=dofile('mod/GAME/original/16/bullets.lua')
    local G=dofile('mod/GAME/original/16/emitters.lua')
    local R=dofile('mod/GAME/original/16/random.lua')
    local f=dofile('mod/GAME/original/modern_vm.lua').f32
    local infinite_test=request.component=='infinite'
    local curve_test=request.component=='curve'
    local state_test=request.component=='states'
    local shot_test=request.component=='shots'or state_test
    local player_test=request.component=='players'or shot_test
    local line_test=request.component=='lasers'or infinite_test or curve_test
    local case_count=player_test and 20 or curve_test and 16 or 44
    local LM=dofile('mod/GAME/original/16/laser_manager.lua')
    local Line=dofile('mod/GAME/original/16/laser_line.lua')
    local Infinite=dofile('mod/GAME/original/16/laser_infinite.lua')
    local Curve=dofile('mod/GAME/original/16/laser_curve.lua')
    local LP=dofile('mod/GAME/original/16/laser_packets.lua')
    local LV=dofile('mod/GAME/original/16/laser_visuals.lua')
    local Effects=dofile('mod/GAME/original/16/effects.lua')
    local Player=dofile('mod/GAME/original/16/player.lua')
    local Timer=dofile('mod/GAME/original/16/timer.lua')
    local Damage=dofile('mod/GAME/original/16/player_damage.lua')
    local Geometry=dofile('mod/GAME/original/16/anm_geometry.lua')
    local RenderState=dofile('mod/GAME/original/16/render_state.lua')
    cc.Director:getInstance():setAnimationInterval(1/1000)
    local report={diagnostic=true,run_id=request.run_id,source_fingerprint=request.source_fingerprint,records={},events={},frames=0,renders=0,passed=false,finished=false,
        scope='TH16全部44种弹型的原始发射几何、变换、ANM、托管消弹动画与Metal绘制；固定靶点，声音仅记录；不含ECL关卡、原作自机/判定/季节及完整游戏验收。'}
    local scene=stage.New('Official16ComponentsTest');local active,started,complete=false,false,false
    if line_test then report.scope='TH16'..(curve_test and'曲线激光两种脚本、八色'or infinite_test and'无限激光44弹型'or'直线激光44弹型')..'的原始创建、EX、嵌入ANM、取消效果与Metal绘制；固定靶点，碰撞/物品/声音为显式记录边界；不含完整关卡和六作验收。'end
    if player_test then report.scope='TH16四机体×五季节的原始机身/子机/满火力/焦点ANM与固定点移动、火力刷新、退场和Metal绘制；无敌机/射击/中弹/释放，不计作完整游戏验收。'end
    if shot_test then report.scope='TH16四机体×五季节的真实SHT双时钟射击、子弹/追踪/持续激光、伤害源及命中ANM与Metal绘制；显式固定敌机、声音记录和零Bomb边界，不含ECL关卡、中弹、释放及完整游戏验收。'end
    if state_test then report.scope='TH16四机体×五季节的真实自机中弹、8帧死亡Bomb窗口、掉火、复活、无敌闪烁、射击门及Metal绘制；固定敌机，Bomb激活/物品创建/声音/HUD为显式记录边界，不含实际Bomb、释放、拾取、ECL关卡或完整游戏验收。'end
    local manager,pool,current,textures,context,lasers,laser_emitted,effects,player
    local function save()
        local file=assert(io.open('User/official16-components.json','wb'));file:write(Serialize(report));file:close()
    end
    local function draw(v)
        assert(S.draw(v,context),'TH16组件联调遇到尚未接入的绘制模式：'..bit.band(bit.rshift(v.flags_lo,25),31))
    end
    local function begin(kind)
        current={kind=kind,ticks=0,draws=0,sprite_submissions=0,emitted_before=line_test and laser_emitted or pool.emitted,max_bullets=0}
        if player_test then
            current.character,current.season=math.floor(kind/5),kind%5
            player=Player.new(manager,current.character,current.season,400,6,{scale=function()return 1 end,enemy_count=function()return 1 end,draw=draw})
            if shot_test then
                player.state=1;player.state_time=Timer.new();Timer.set(player.state_time,20)
                local target={id=1,flags_low=0,final_pos={pos={x=0,y=120,z=0}}};local enemies={first=target,enemy_count_real=1,miss_count=0,can_still_capture_spell=1}
                current.shots_created,current.damage,current.hits,current.shooters,current.hit_callbacks=0,0,0,{},{}
                local function sound()report.events.sound=(report.events.sound or 0)+1 end
                local services={scale=function()return 1 end,sound=sound,pan=sound,stop_sound=sound,
                    enemy_manager=function()return enemies end,dialogue=function()return false end,
                    corners=function(v)return Geometry.corners(v,context,bit.band(bit.rshift(v.flags_lo,25),31)==1)end,
                    bomb_damage=function()return 0 end,score=function(n)current.score=(current.score or 0)+n end,
                    track=function(v)Effects.track(effects,v)end}
                if state_test then
                    current.world={manager=enemies,power=400,lives=3,bombs=3,miss_count=0,replay_mode=0,
                        spell={flags=3,bonus=1000,time={current=120}},main_bomb={in_use=0},subseason_bomb={in_use=0}}
                    local w=current.world;current.items,current.bombs_used=0,0
                    services.bomb_can=function(which)return which=='main'and w.bombs>0 or which=='subseason'end
                    services.bomb_activate=function(which)w[which..'_bomb'].in_use=1;if which=='main'then w.bombs=w.bombs-1 end;current.bombs_used=current.bombs_used+1 end
                    services.resource=function()current.resource_updates=(current.resource_updates or 0)+1 end
                    services.item=function()current.items=current.items+1 end
                    services.game_over=function()current.game_over=true end
                    services.set_scale=function(n)assert(n==1)end
                    services.game_cleared=function()return false end
                    services.reserve_effect=function()return Effects.next_index(effects)end
                    services.store_effect=function(slot,v)effects.ids[slot]=v.manager_id end
                    services.cancel_bullets=function(pos,radius,mode)return B.clear(pool,{pos.x,pos.y,pos.z},radius,mode,1,true)end
                    services.cancel_lasers=function(...)return LM.cancel_radius(lasers,...)end
                    services.clear_lasers=function(...)return LM.clear_all(lasers,...)end
                    Player.attach(player,w,services)
                else Player.shots.init(player,services)end
                player.shot_host.shoot=function(ref,time,row)
                    local before=player.shot_count;Player.shots.create(player,ref,time,row)
                    if player.shot_count>before then
                        current.shots_created=current.shots_created+1;current.shooters[tostring(ref)]=true
                    end
                end
                local hit=player.areas.host.hit
                player.areas.host.hit=function(a,...)
                    local b=assert(player.shots[tonumber(a.bullet_index)])
                    local callback=tonumber(a.callback)==2 and'piercing'or tostring(b.row.callbacks[4])
                    current.hit_callbacks[callback]=(current.hit_callbacks[callback]or 0)+1;current.hits=current.hits+1
                    return hit(a,...)
                end
            end
            Timer.set(player.stage_time,20);save();return
        end
        if curve_test then
            current.bullet_kind,current.color=math.floor(kind/8),kind%8
            for column=0,2 do
                local p=ffi.new(LP.types[2]);p.start_pos.x,p.start_pos.y,p.start_pos.z=(column-1)*72,96,.1
                p.ang_aim,p.laser_new_arg_4,p.speed=f(math.pi*(.4+column*.1)),12,2.125
                p.type,p.color,p.segment_count,p.creation_flags,p.shot_sfx,p.shot_transform_sfx=current.bullet_kind,current.color,48,1,-1,-1
                p.ex[0].type,p.ex[0].a,p.ex[0].b,p.ex[0].r,p.ex[0].s=8,-1,0,.005,(column-1)*.006
                LM.spawn(lasers,2,p,{});laser_emitted=laser_emitted+1
            end;save();return
        end
        if line_test then
            for column=0,2 do
                local p=ffi.new(LP.types[infinite_test and 1 or 0]);p.start_pos.x,p.start_pos.y,p.start_pos.z=(column-1)*72,96,.1
                p.ang_aim,p.laser_new_arg_1,p.laser_new_arg_2,p.laser_new_arg_4,p.speed=f(math.pi*(.4+column*.1)),48,160,12,1.25
                p.flags,p.shot_sfx,p.shot_transform_sfx=infinite_test and 2 or 1,-1,-1
                if infinite_test then
                    p.type,p.color=kind,0;p.start_time,p.expand_time,p.duration,p.shrink_time=24,24,80,30
                    p.ex[0].type,p.ex[0].a=128,10
                else
                    p.laser_new_arg_3=420;p.bullet_type,p.bullet_color=kind,0
                    p.ex[0].type,p.ex[0].a=0x80000000,4;p.ex[1].type,p.ex[1].a,p.ex[1].r,p.ex[1].s=4,80,.005,-999
                end
                LM.spawn(lasers,infinite_test and 1 or 0,p,{});laser_emitted=laser_emitted+1
            end;save();return
        end
        local r=ffi.new(G.Record);r.type,r.color,r.pos.x,r.pos.y,r.pos.z=kind,0,0,96,.1
        r.count,r.layers,r.aim_type,r.spd1,r.spd2,r.ang_aim,r.ang_bullet_dist=9,2,kind%13,1.25,2,math.pi/2,.15
        r.shot_transform_sfx=-1
        r.ex[0].type,r.ex[0].a=0x80000000,4
        r.ex[1].type,r.ex[1].r,r.ex[1].s,r.ex[1].a=8,.005,.002,120
        r.ex[2].type,r.ex[2].r,r.ex[2].s,r.ex[2].a,r.ex[2].b,r.ex[2].slot=0x400000,1,.8,30,4,1
        B.emit(pool,r,{},1);save()
    end
    function scene:init()
        ext.notUIdraw=true;report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2)
        local ox,oy=(screen.width-640)/2,(screen.height-480)/2;local w=lstg.world
        w.scrl,w.scrr,w.scrb,w.scrt=ox+32,ox+416,oy+16,oy+464
        plus.CreateDirectory('snapshot');textures={}
        context={screen_scale=1,game_origin={224,16},hud_origin={224,16},arcade_y=16,camera_offset={0,0},viewport={32,16,384,448},pixel_center=lstg.AndroidRenderSprite and .5 or 0,
            to_engine=function(x,y,z)return x-224,240-y,z end,
            texture=function(v)
                if current then current.sprite_submissions=current.sprite_submissions+1 end
                local data=v.data;local s=assert(data.sprites[v.sprite_id]);local key='official16:'..data.archive..':'..s[1]
                if not textures[key]then LoadTexture(key,'Resources/Original/16/'..data.archive..'_'..s[1]..'.png');textures[key]=true end
                local width,height=GetTextureSize(key);return key,width,height
            end,
            primitive_texture=function()
                local key='official16:white'
                if not textures[key]then LoadTexture(key,'Resources/th43/effect/white.png');SetTextureSamplerState(key,'nearest+clamp');textures[key]=true end
                if current then current.sprite_submissions=current.sprite_submissions+1;current.primitive_submissions=(current.primitive_submissions or 0)+1 end;return key
            end,
            sampler=function(texture,point,u,v)
                assert(u==v and(u==0 or u==1),'TH16组件联调尚未绑定混合/镜像寻址')
                SetTextureSamplerState(texture,(point and'nearest'or'linear')..(u==0 and'+wrap'or'+clamp'))
            end,
            blend=RenderState.blend}
        local safe,unsafe=R.new(12345),R.new(456)
        manager=A.new({safe_random=safe,unsafe_random=unsafe,scale=function()return 1 end,camera_delta=function()return{0,0,0}end,draw=draw})
        effects=Effects.new(manager,safe)
        pool=B.new({animation=A.bullet_service(manager),random=safe,aim=function(p)return f(math.atan2(f(400-p.y),f(-p.x)))end,
            bounce_size=function()return{0,0}end,protect_range=function()return 0 end,collision=function()return 0 end,cancel_sound=71,
            event=function(name,...)
                report.events[name]=(report.events[name]or 0)+1
                if name=='cancel_effect'then local b,script,hit=...;assert(not hit);A.create(manager,'bullet',script,{b.x,b.y,b.z},0,-1)
                elseif name=='cancel_items'then local _,mode=...;assert(mode==0)
                elseif name~='spawn'and name~='update'and name~='delete'and name~='sound'then error('TH16组件联调遇到未绑定事件：'..name)end
            end})
        if line_test or state_test then
            laser_emitted=0
            local host={types={[0]=Line,[1]=Infinite,[2]=Curve},visuals=LV.new(manager,draw,function(v,vertices)S.draw_strip(v,vertices,context)end,context),scale=function()return 1 end,contact=function()return 0 end,
                aim=function(p)return f(math.atan2(f(400-p.y),f(-p.x)))end,
                sound=function()report.events.sound=(report.events.sound or 0)+1 end,
                cancel_items=function()report.events.cancel_items=(report.events.cancel_items or 0)+1 end,
                cancel_effect=function(script,p,tracked)local v=A.create(manager,'bullet',script,{p.x,p.y,p.z},0,-1);if tracked then Effects.track(effects,v)end end}
            lasers=LM.new(host);host.spawn=function(k,p,s)local id=LM.spawn(lasers,k,p,s);laser_emitted=laser_emitted+1;return id end
        end
        active=true;begin(0)
    end
    function scene:frame()
        if not active or complete then return end
        current.ticks=current.ticks+1;report.frames=report.frames+1
        if player_test then
            local stop_at=state_test and 400 or shot_test and 300 or 120
            if current.ticks<stop_at then
                if current.ticks==30 or current.ticks==60 then player.power=current.ticks==30 and 200 or 400;if state_test then current.world.power=player.power end;player.season_level=current.ticks==30 and 3 or 6;Player.motion.refresh(player)end
                if current.ticks==90 and not shot_test then player.flags=2 end
                local t=current.ticks;local input={left=t<30,right=t>=30 and t<90,up=t>=30 and t<60,slow=t>=30 and t<90,shot=t<210,
                    bomb_pressed=state_test and t==104 and current.kind%2==0,release_pressed=state_test and t==104 and current.kind%2==0}
                if state_test then
                    if t==100 or t==220 then Player.collision.circle(player,player.pos,0,0)end
                    Player.update(player,input,1)
                else
                    Player.motion.move(player,input,1);Player.update_body(player,1);Player.collision.refresh(player);Timer.tick(player.stage_time,1)
                end
                if shot_test and not state_test then
                    Damage.update(player.areas,1);Timer.tick(player.state_time,1)
                    Player.shots.shooting.tick(player,t<210,1);Player.shots.update(player,1)
                    local damage=Damage.sample(player.areas,player,{x=0,y=120,z=0},nil,0,32,false,1)
                    current.damage=current.damage+damage
                end
                if state_test then current.damage=current.damage+Damage.sample(player.areas,player,{x=0,y=120,z=0},nil,0,32,false,1)end
            elseif current.ticks==stop_at then Player.stop(player);player.state=2 end
        elseif line_test then LM.update(lasers,1)else B.update(pool,1,false)end
        if state_test then LM.update(lasers,1)end
        Effects.update(effects);A.update(manager,false,false);A.update(manager,true,false)
        local count=shot_test and player.shot_count or player_test and(current.ticks<120 and 1 or 0)or line_test and lasers.count or pool.count
        current.max_bullets=math.max(current.max_bullets,count)
        if curve_test and current.ticks==75 then
            local middle=assert(lasers.first.next);local p=middle.segments[24].pos
            current.cancelled_segments=LM.cancel_rectangle(lasers,{x=p.x,y=p.y,z=0},{x=384,y=32,z=0},0)
            current.max_bullets=math.max(current.max_bullets,lasers.count);assert(current.cancelled_segments>0 and lasers.count>3,'TH16曲线矩形消除未创建分段')
        end
        if current.ticks==120 and not player_test then if line_test then LM.clear_all(lasers,0,0)else B.clear_all(pool,1)end end
        if current.ticks>=(state_test and 460 or shot_test and 360 or 180)and count==0 and manager.owned==0 then
            assert(current.draws>0 and current.max_bullets>0 and current.sprite_submissions>0,'TH16弹型未实际提交精灵');assert(not request.capture or current.screenshot,'TH16截图尚未产生')
            current.emitted=shot_test and current.shots_created or player_test and 1 or(line_test and laser_emitted or pool.emitted)-current.emitted_before;current.remaining,current.remaining_animations=count,manager.owned
            if shot_test then assert(current.shots_created>0 and current.hits>0 and current.damage>0,'TH16射击未产生实际命中伤害')end
            if state_test then
                local w=current.world;current.misses,current.final_lives,current.final_power=w.miss_count,w.lives,w.power;current.world=nil
                assert(current.misses>0 and current.items==7*current.misses,'TH16中弹/掉火/复活路径没有实际完成')
                assert(current.kind%2~=0 or current.bombs_used==2,'TH16死亡Bomb恢复路径未执行')
                assert((current.primitive_submissions or 0)>0,'TH16死亡特效的实际无纹理图元未绘制')
                assert(not request.capture or current.state_images and#current.state_images==2,'TH16死亡/复活截图缺失')
            end
            if curve_test then for i=0,1023 do assert(effects.ids[i]==0,'TH16曲线消除跟踪未回收')end;assert(not request.capture or current.cut_screenshot,'TH16曲线切分截图缺失')end
            report.records[#report.records+1]=current;save()
            if current.kind==case_count-1 then A.stop(manager);report.passed,report.finished=true,true;save();complete=true
            else begin(current.kind+1)end
        end
        assert(current.ticks<600,'TH16弹型未完成清场：'..current.kind)
    end
    function scene:render()
        if not active or complete then return end
        SetViewMode('ui');RenderClear(Color(255,0,0,0));SetViewMode('world')
        SetImageState('white','',Color(255,12,16,24));RenderRect('white',-192,192,-224,224)
        A.draw(manager,0,35);if player_test then Player.draw(player)elseif line_test then LM.draw(lasers)else B.draw(pool)end;A.draw(manager,36,42)
        current.draws=current.draws+1;report.renders=report.renders+1
        if request.capture and current.ticks>=45 and not current.screenshot then
            local left,top=WorldToScreen(-192,224);local right,bottom=WorldToScreen(192,-224);current.viewport={left,top,right,bottom}
            local name=string.format('snapshot/th16-%s-%02d.png',state_test and'state'or shot_test and'shots'or player_test and'player'or curve_test and'curve'or infinite_test and'infinite'or line_test and'laser'or'bullet',current.kind);Snapshot(name);current.screenshot=name;save()
        end
        if request.capture and curve_test and current.ticks>=85 and not current.cut_screenshot then
            local name=string.format('snapshot/th16-curve-cut-%02d.png',current.kind);Snapshot(name);current.cut_screenshot=name;save()
        end
        if request.capture and state_test then
            current.state_images=current.state_images or{}
            for _,target in ipairs({112,168})do
                local slot=target==112 and 1 or 2
                if current.ticks>=target and not current.state_images[slot]then
                    local name=string.format('snapshot/th16-state-%02d-%03d.png',current.kind,target)
                    Snapshot(name);current.state_images[slot]={path=name,frame=current.ticks,state=player.state};save()
                end
            end
        end
    end
    local frame,render=FrameFunc,RenderFunc
    FrameFunc=function()
        for _=1,request.steps_per_draw or 4 do
            if complete then return true end
            local ok,error=xpcall(function()
                assert(not frame(),'TH16组件联调提前退出');local stage=stage.current_stage
                if not started and stage and stage.stage_name=='menu'and stage.timer>=90 then started=true;_G.stage.Set('none','Official16ComponentsTest')end
            end,debug.traceback)
            if not ok then report.error=tostring(error);report.finished=true;save();complete=true;return true end
        end
        return complete
    end
    RenderFunc=function()
        if complete then return end
        local ok,error=xpcall(render,debug.traceback)
        if not ok then report.error=tostring(error);report.finished=true;save();complete=true end
    end
end
return Test
