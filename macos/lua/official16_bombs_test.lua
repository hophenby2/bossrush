-- 四机体Bomb与五季节六等级释放的真实ANM、伤害源、消弹及Metal诊断。
local Test={}
function Test.install()
    ext.Debugging=function()end;AndroidFocus=function()end
    GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    local file=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local request=DeSerialize(file:read('*a'));file:close()
    local ffi,bit=require('ffi'),require('bit')
    local A=dofile('mod/GAME/original/16/anm_manager.lua');local Sprite=dofile('mod/GAME/original/16/anm_sprite.lua')
    local Generated=dofile('mod/GAME/original/16/anm_generated.lua');local State=dofile('mod/GAME/original/16/render_state.lua')
    local R=dofile('mod/GAME/original/16/random.lua');local Effects=dofile('mod/GAME/original/16/effects.lua')
    local Player=dofile('mod/GAME/original/16/player.lua');local D=dofile('mod/GAME/original/16/player_damage.lua');local T=dofile('mod/GAME/original/16/timer.lua')
    local B=dofile('mod/GAME/original/16/bullets.lua');local G=dofile('mod/GAME/original/16/emitters.lua');local L=dofile('mod/GAME/original/16/laser_manager.lua')
    local Core=dofile('mod/GAME/original/16/bomb.lua');local Main=dofile('mod/GAME/original/16/bomb_main.lua');local Sub=dofile('mod/GAME/original/16/bomb_sub.lua')
    local Items=dofile('mod/GAME/original/16/items.lua');local CancelItems=dofile('mod/GAME/original/16/cancel_items.lua')
    local Geometry=dofile('mod/GAME/original/16/anm_geometry.lua')
    local Ascii=dofile('mod/GAME/original/16/ui_ascii.lua')
    cc.Director:getInstance():setAnimationInterval(1/1000)
    local report={diagnostic=true,run_id=request.run_id,source_fingerprint=request.source_fingerprint,records={},frames=0,renders=0,passed=false,finished=false,
        scope='四机体主Bomb和五季节六等级释放共34组：真实公共调度/ANM/追踪球/伤害源/子弹消除/折线、释放奖励原始ASCII及其完整显示时钟与Metal绘制。固定自机/靶点；声音、屏幕震动、HUD、取消物品和子机重建明确记录，未生成激光，不含ECL或完整游戏验收。'}
    local scene=stage.New('Official16BombsTest');local active,started,complete=false,false,false
    if request.real_items then report.scope='四机体Bomb与五季节六等级释放共34组，连接真实16种物品工厂、运动/吸引/拾取/资源结算/原始ANM及消弹掉落，释放奖励数值实际进入原始ASCII并完成显示/时钟/回收，实际Metal绘制和截图。固定自机/靶点，声音/小数字弹出文字/震动/HUD为记录边界，无ECL，不是完整游戏验收。'end
    local current,manager,effects,world,player,pool,context,textures,bomb,text
    local function save()local output=assert(io.open('User/official16-bombs.json','wb'));output:write(Serialize(report));output:close()end
    local function draw(v)
        local mode=bit.band(bit.rshift(v.flags_lo,25),31);current.modes[tostring(mode)]=(current.modes[tostring(mode)]or 0)+1
        if bit.band(v.flags_lo,3)==3 and v.color_1[4]>0 and v.data.archive==player.archive and v.id>=({15,10,14,17})[player.character+1]then current.bomb_submissions=current.bomb_submissions+1 end
        assert(Sprite.draw(v,context),'TH16 Bomb绘制模式尚未接入：'..mode)
    end
    local function begin(index)
        current={index=index,release=index>=4,character=index<4 and index or 0,season=index<4 and 0 or math.floor((index-4)/6),level=index<4 and 6 or(index-4)%6+1,
            frames=0,renders=0,bomb_submissions=0,cancelled=0,damage=0,hits=0,modes={},events={},item_submissions=0,items_picked=0,release_text_frames=0,release_text_submissions=0}
        local safe,unsafe=R.new(12345),R.new(456)
        local host={safe_random=safe,unsafe_random=unsafe,scale=function()return 1 end,draw=draw,camera_delta=function()return{0,0,0}end,
            allocate_vertices=Generated.allocate,update_vertices=function(v)Generated.update(v,context)end,
            effect_new=function(v,kind)return Effects.init(effects,v,kind)end,
            on_tick=function(v,s)return Effects.tick(effects,v,s)end,on_destroy=function(v)return Effects.destroy(effects,v)end,
            on_interrupt=function(v,n)return Effects.interrupt(effects,v,n,1)end}
        manager=A.new(host);effects=Effects.new(manager,safe,nil,unsafe,host.scale)
        text=Ascii.new(manager,function(v)current.release_text_submissions=current.release_text_submissions+1;draw(v)end)
        player=Player.new(manager,current.character,current.season,400,current.level,{scale=host.scale,enemy_count=function()return 1 end,draw=draw})
        Player.motion.quantize(player,0,256);player.state=1;player.state_time=T.new();player.iframes=T.new();T.set(player.state_time,20);T.reset(player.iframes)
        player.areas=D.new({bomb_damage=function()return 0 end,score=function(n)current.score=(current.score or 0)+n end})
        local function count(name)current.events[name]=(current.events[name]or 0)+1 end
        pool=B.new({animation=A.bullet_service(manager),random=safe,aim=function()return math.pi/2 end,bounce_size=function()return{0,0}end,
            protect_range=function()return 0 end,collision=function()return 0 end,cancel_sound=71,
            event=function(name,...)
                count(name)
                if name=='cancel_effect'then local b,script=...;A.create(manager,'bullet',script,{b.x,b.y,b.z},0,-1,false)
                elseif name=='cancel_items'then
                    local b,mode=...;if mode~=0 then current.cancelled=current.cancelled+1 end
                    if world and world.items then CancelItems.emit(pool,world,{b.x,b.y,b.z},mode,safe,function(kind,pos,angle,speed,force)
                        Items.spawn(world.items,kind,{x=pos[1],y=pos[2],z=pos[3]},angle,speed,0,force)
                    end)end
                end
            end})
        world={player=player,animations=manager,effects=effects,bullets=pool,lasers=L.new({types={}}),random=safe,manager={enemy_count_real=1,bomb_count=0},
            gui={},spell={flags=3,bonus=1000,time={current=120}},bombs=3,subseason=current.season,
            power=400,max_power=400,power_per_level=100,lives=3,life_fragments=0,bomb_fragments=0,miss_count=0,replay_mode=0,
            score=0,next_score_extend_index=0,difficulty=3,piv=1000000,max_piv=50000000,
            full_value_item_count=0,full_value_item_score=0,num_point_items_collected=0,item_spawn_count=0}
        Core.init_season(world);world.season_power=world.season_thresholds[current.level]
        local services={scale=host.scale,sound=function(id)count('sound');if id==37 then current.items_picked=current.items_picked+1 end end,centered_sound=function()count('centered_sound')end,
            screen_effect=function()count('screen_effect')end,resource=function()count('resource')end,
            repopulate_options=function()player.power=world.power;player.season_level=Core.season_level(world);Player.motion.refresh(player);count('repopulate_options')end,
            update_season_gauge=function()count('update_season_gauge')end}
        world.main_bomb=Main.new(world,services);world.subseason_bomb=Sub.new(world,services)
        bomb=current.release and world.subseason_bomb or world.main_bomb
        if request.real_items then
            services.unsafe_random=unsafe;services.popup=function()count('popup')end;services.notice=function()count('notice')end
            services.draw=function(v)current.item_submissions=current.item_submissions+1;draw(v)end
            services.enemy_manager=function()return world.manager end;services.dialogue=function()return false end
            services.bomb_damage=function()return 0 end;services.score=function(n)current.score=(current.score or 0)+n end
            services.stop_sound=function()count('stop_sound')end;services.pan=services.sound
            services.corners=function(v)return Geometry.corners(v,context,bit.band(bit.rshift(v.flags_lo,25),31)==1)end
            services.track=function(v)return Effects.track(effects,v)end
            services.bomb_can=function(which)return Core.can_activate(world[which..'_bomb'])end
            services.bomb_activate=function(which)return Core.activate(world[which..'_bomb'])end
            services.game_cleared=function()return false end
            services.reserve_effect=function()return Effects.next_index(effects)end
            services.store_effect=function(slot,v)effects.ids[slot]=v.manager_id end
            Player.attach(player,world,services);world.items=Items.new(world,services)
            for kind=1,16 do Items.spawn(world.items,kind,{x=(kind%4-1.5)*16,y=224+math.floor((kind-1)/4)*4,z=0},-math.pi/2,3,0,1)end
        end
        assert(Core.can_activate(bomb),'TH16 Bomb实际激活门未通过');assert(Core.activate(bomb)==0)
        current.power_after=world.season_power;save()
    end
    function scene:init()
        ext.notUIdraw=true;report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2)
        local ox,oy=(screen.width-640)/2,(screen.height-480)/2;local w=lstg.world;w.scrl,w.scrr,w.scrb,w.scrt=ox+128,ox+512,oy+16,oy+464
        plus.CreateDirectory('snapshot');textures={}
        context={screen_scale=1,game_origin={320,16},hud_origin={320,16},camera_offset={0,0},viewport={128,16,384,448},pixel_center=.5,
            to_engine=function(x,y,z)return x-320,240-y,z end,blend=State.blend,sampler=State.sampler,
            texture=function(v)
                local s=assert(v.data.sprites[v.sprite_id]);local key='official16:bomb:'..v.data.archive..':'..s[1]
                if not textures[key]then LoadTexture(key,'Resources/Original/16/'..v.data.archive..'_'..s[1]..'.png');textures[key]=true end
                local width,height=GetTextureSize(key);return key,width,height
            end,
            primitive_texture=function()
                local key='official16:bomb:white';if not textures[key]then LoadTexture(key,'Resources/th43/effect/white.png');textures[key]=true end
                current.primitive_submissions=(current.primitive_submissions or 0)+1;return key
            end}
        begin(0);active=true
    end
    function scene:frame()
        if not active or complete then return end
        current.frames=current.frames+1;report.frames=report.frames+1;local time=current.frames
        if not current.player_stopped and(time<420 or request.real_items)then
            if not request.real_items then T.tick(player.state_time,1)end
            local damage=D.sample(player.areas,player,{x=0,y=224,z=0},nil,0,16,false,1)
            current.damage=current.damage+damage;if damage>0 then current.hits=current.hits+1 end
            if request.real_items then Player.update(player,{},1)else D.update(player.areas,1);Player.update_body(player,1)end
            if bomb.in_use~=0 and time%8==0 then
                local r=ffi.new(G.Record);r.type,r.color,r.pos.x,r.pos.y,r.pos.z=10,0,0,224,.1
                r.count,r.layers,r.aim_type,r.spd1,r.spd2,r.ang_aim,r.ang_bullet_dist=13,1,0,1.25,1.25,math.pi/2,.18;r.shot_transform_sfx=-1
                B.emit(pool,r,{},1)
            end
            Core.update(world.main_bomb,1);Core.update(world.subseason_bomb,1);B.update(pool,1,false)
            if world.items then Items.update(world.items,1,false)end
            if bomb.in_use==0 and not current.ended_at then current.ended_at=time end
        end
        if time>=420 and not current.player_stopped and(not world.items or world.items.count==0)then
            assert(bomb.in_use==0,'TH16 Bomb的原始主动画未结束')
            Player.stop(player);player.state=2;B.clear_all(pool,1);current.player_stopped=time
        elseif current.player_stopped then B.update(pool,1,false)end
        Effects.update(effects);A.update(manager,false,false);A.update(manager,true,false)
        Core.prepare_render(world.main_bomb,1);Core.prepare_render(world.subseason_bomb,1)
        local label=world.subseason_bomb.release_text
        if label then
            current.release_text_frames=current.release_text_frames+1;current.release_text_value=label.value
            current.release_text_positive=(tonumber(label.value:sub(2))or 0)>0 or current.release_text_positive
        end
        if current.release then current.bomb_submissions=current.bomb_submissions+#(manager.layers[14]or{})end
        if time>=520 and pool.count==0 and manager.owned==0 and world.subseason_bomb.release_bonus_timer.current<=0 then
            assert(current.ended_at and current.damage>0 and current.hits>0 and current.cancelled>0 and current.bomb_submissions>0 and current.screenshot,'TH16 Bomb没有实际伤害/消弹/动画/截图')
            current.remaining_bullets,current.remaining_animations=pool.count,manager.owned
            if current.release then assert(current.release_text_frames>0 and current.release_text_submissions>0 and current.release_text_screenshot,'TH16释放奖励没有实际显示/结束/截图')end
            if world.items then
                assert(world.items.count==0 and current.items_picked>=16 and current.item_submissions>0,'TH16物品没有完整拾取/绘制/回收')
                current.items_created,current.remaining_items=world.items.total_items_created,world.items.count
                current.final_score,current.final_piv,current.final_season_power=world.score,world.piv,world.season_power
                if current.release then assert(current.release_text_positive,'TH16实际拾取没有进入释放奖励文字')end
            end
            for n=0,1023 do assert(effects.ids[n]==0,'TH16 Bomb特效追踪槽未回收')end
            report.records[#report.records+1]=current;save()
            if current.index==33 then report.passed,report.finished=true,true;complete=true;save()else begin(current.index+1)end
        end
        assert(time<800,'TH16 Bomb动画未回收')
    end
    function scene:render()
        if not active or complete then return end
        SetViewMode('ui');RenderClear(Color(255,0,0,0));SetViewMode('world');SetImageState('white','',Color(255,12,16,24));RenderRect('white',-192,192,-224,224)
        A.draw(manager,0,42);B.draw(pool)
        if world.items then Items.draw(world.items,0);Items.draw(world.items,1)end
        Player.draw(player);current.renders=current.renders+1;report.renders=report.renders+1
        text.requests={}
        for _,owner in ipairs({world.main_bomb,world.subseason_bomb})do local q=owner.release_text
            if q then Ascii.queue(text,q.value,q.pos[1],q.pos[2],q.font,q.color,1,1,q.align_h,q.align_v,q.group)end
        end
        Ascii.draw(text,1)
        if current.release and world.subseason_bomb.release_text and not current.release_text_screenshot then
            local name=string.format('snapshot/th16-release-text-%02d.png',current.index);Snapshot(name);current.release_text_screenshot=name;save()
        end
        if not current.screenshot and current.frames>=(current.release and 4 or 32)then
            local name=string.format('snapshot/th16-bomb-%02d.png',current.index);Snapshot(name);current.screenshot=name
            local left,top=WorldToScreen(-192,224);local right,bottom=WorldToScreen(192,-224);current.viewport={left,top,right,bottom};save()
        end
    end
    local frame,render=FrameFunc,RenderFunc
    local function fail(error)report.error=tostring(error);report.finished=true;complete=true;save()end
    FrameFunc=function()
        for _=1,4 do
            if complete then return true end
            local ok,error=xpcall(function()assert(not frame(),'TH16 Bomb诊断提前退出');local s=stage.current_stage;if not started and s and s.stage_name=='menu'and s.timer>=90 then started=true;stage.Set('none','Official16BombsTest')end end,debug.traceback)
            if not ok then fail(error);return true end
        end;return complete
    end
    RenderFunc=function()if not complete then local ok,error=xpcall(render,debug.traceback);if not ok then fail(error)end end end
end
return Test
