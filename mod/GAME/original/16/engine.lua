-- TH16原生显示桥：原始优先级、四次街机区合成、三维背景和屏幕采样扭曲。
local bit=require('bit')
local Runtime=dofile('mod/GAME/original/16/runtime.lua')
local Sprite=dofile('mod/GAME/original/16/anm_sprite.lua')
local RenderState=dofile('mod/GAME/original/16/render_state.lua')
local StageRender=dofile('mod/GAME/original/16/stage_render.lua')
local Camera=dofile('mod/GAME/original/16/camera.lua')
local Fog=dofile('mod/GAME/original/16/fog.lua')
local Audio=dofile('mod/GAME/original/16/audio_engine.lua')
local Screen=dofile('mod/GAME/original/16/screen.lua')
local HUD=dofile('mod/GAME/original/16/hud.lua')
local Names=dofile('mod/GAME/original/16/name_text.lua')
local Popups=dofile('mod/GAME/original/16/popups.lua')
local Text=dofile('mod/GAME/original/16/ui_ascii.lua')
local A=dofile('mod/GAME/original/16/anm_manager.lua')
local VM=dofile('mod/GAME/original/16/anm_vm.lua')
local E={}
local layers={[5]=0,[7]=1,[9]=2,[10]=3,[11]=4,[13]=5,[16]=6,[18]=7,[20]=8,[21]=9,[22]=10,[24]=11,
    [27]=12,[28]=13,[31]=14,[32]=15,[34]=16,[36]=17,[39]=18,[42]=19,[45]=20,[46]=21,[52]=22,[54]=23,
    [58]=24,[59]=25,[61]=26,[62]=27,[64]=28,[77]=29,[79]=30,[82]=31,
    [55]=36,[60]=37,[63]=38,[65]=39,[78]=40,[80]=41,[83]=42}
local function layout(display)
    if AndroidPortrait and AndroidPortrait.enabled() then
        AndroidPortrait.originalLeft=display and 32 or 128
        AndroidPortrait.layoutOriginal(AndroidPortrait.originalLeft,480);return
    end
    local ox,oy=(screen.width-640)/2,(screen.height-480)/2;local w=lstg.world
    local left=display and 32 or 128;w.scrl,w.scrr,w.scrb,w.scrt=ox+left,ox+left+384,oy+16,oy+464
end
local function view(e,ui)
    local c=e.context
    SetViewMode(ui and'ui'or'world')
    if ui then
        c.viewport={0,0,640,480};c.to_engine=function(x,y,z)return(screen.width-640)/2+x,(screen.height+480)/2-y,z end
    else
        c.viewport={128,16,384,448};c.to_engine=function(x,y,z)return x-320,240-y,z end
    end
end
local function screen_point(x,y)
    local u,v=WorldToScreen(x,y)
    if lstg.RenderOriginal16 then return u+screen.dx,v+screen.dy end
    return u,v
end
local function target_size(texture)
    -- Sub 的渲染目标绕过了 LoadTexture 的尺寸缓存，随窗口大小变化。
    if lstg.RenderOriginal16 then return lstg.GetTextureSize(texture)end
    local t=assert(FindResRenderTarget(texture)):getTexture()
    return t:getPixelsWide(),t:getPixelsHigh()
end
local function blit(e,index,texture)
    local v=assert(e.blits[index]);v.screen_texture=texture;view(e,true)
    assert(Sprite.draw(v,e.context),'TH16原始合成动画绘制失败');v.color_1={255,255,255,255};view(e,false)
end
function E.draw(e,v)
    if v.on_draw==4 then Fog.draw_main(v);return end
    if v.fog_strip then
        local texture=assert(v.fog_strip.texture,'TH16屏幕采样缺少前一街机区纹理')
        local width,height=target_size(texture)
        local context={};for key,value in pairs(e.context)do context[key]=value end
        context.texture=function()return texture,width,height end
        local vertices={}
        for n,p in ipairs(v.extra_vertices)do
            local u,w=screen_point(p[4]*640-320,240-p[5]*480)
            vertices[n]={p[1],p[2],p[3],u/width,w/height,p[6]}
        end
        return Sprite.draw_strip(v,vertices,context)
    end
    assert(Sprite.draw(v,e.context),'TH16原生绘制模式未接入：'..bit.band(bit.rshift(v.flags_lo,25),31))
    e.submissions=e.submissions+1
end
function E.new(chapter,options,services,owner)
    local e=owner or{}
    e.options,e.services,e.textures,e.ticks,e.draws,e.submissions=assert(options),assert(services),{},0,0,0
    layout()
    local c={screen_scale=1,game_origin={320,16},hud_origin={320,16},camera_offset={0,0},viewport={128,16,384,448},
        stage_viewport={116,4,408,472,0,1},arcade_origin={128,16},arcade_y=16,pixel_center=lstg.AndroidRenderSprite and .5 or 0,
        to_engine=function(x,y,z)return x-320,240-y,z end,blend=RenderState.blend,sampler=RenderState.sampler}
    if lstg.RenderOriginal16 then RenderState.windows(c)end
    e.context=c
    c.texture=function(v)
        if v.screen_texture then return v.screen_texture,target_size(v.screen_texture)end
        if v.text_texture then
            local row=v.text_texture;if not CheckRes('tex',row.key)then LoadTexture(row.key,row.path)end
            return row.key,row.width,row.height
        end
        local s=assert(v.data.sprites[v.sprite_id]);local key='original16:'..v.data.archive..':'..s[1]
        if not CheckRes('tex',key)then LoadTexture(key,'Resources/Original/16/'..v.data.archive..'_'..s[1]..'.png')end
        local width,height=GetTextureSize(key);return key,width,height
    end
    c.map_uv=function(v,u,w,width,height)
        if not v.screen_texture then return u,w end
        local q=assert(e.source_uv_mapping);return(q[1]+u*q[3])/width,(q[2]+w*q[4])/height
    end
    c.primitive_texture=function()
        local key='original16:white';if not CheckRes('tex',key)then LoadTexture(key,'Resources/th43/effect/white.png')end;return key
    end
    c.begin_3d=function(camera,write)
        local v=camera.viewport;SetViewMode('world')
        local left,top=screen_point(v[1]-320,240-v[2]);local right,bottom=screen_point(v[1]+v[3]-320,240-v[2]-v[4])
        -- WorldToScreen 从顶部计量，Sub 的 SetViewport 则从底部计量。
        if c.draw_native then
            local h=screen.height*screen.scale+2*screen.dy
            bottom,top=h-bottom,h-top
            lstg.SetScissorRect(left,right,bottom,top)
        end
        SetViewport(left,right,bottom,top);local eye,at,up=camera.eye,camera.at,camera.up
        SetPerspective(eye[1],eye[2],eye[3],at[1],at[2],at[3],up[1],up[2],up[3],camera.fov,v[3]/v[4],30,8000)
        if c.draw_native then c.depth=c.depth_test_override==false and 0 or write and 2 or 1;return end
        assert(lstg.SetZBufferEnable)(c.depth_test_override~=false,write and c.depth_test_override~=false)
    end
    c.end_3d=function()
        if c.draw_native then c.depth=0 else lstg.SetZBufferEnable(false)end
        SetViewMode('world')
    end
    local audio=Audio.new();local play=audio.play
    audio.play=function(...)if not e.runtime or not e.runtime.preparing then return play(...)end end
    local host={context=c,mesh_context={origin={320,16},width=640,height=480,arcade_x=128},
        update_project_player=services.update_project_player,sample_damage=services.sample_damage,project_refresh=services.project_refresh,
        audio=audio,draw=function(v)return E.draw(e,v)end,draw_strip=function(v,vertices)return Sprite.draw_strip(v,vertices,c)end,
        draw_mesh=function(mesh)mesh.texture=assert(e.capture_texture,'TH16扭曲不在街机合成节点内')end,
        format_name=services.format_name or Names.format,event=function(name,m,...)
            if e.hud then
                if name=='resource'then HUD.resource(e.hud,...)
                elseif name=='season_gauge'then HUD.gauge(e.hud)
                elseif name=='notice'then HUD.notice(e.hud,...)
                elseif name=='timer_signal'then HUD.timer_signal(e.hud,...)
                elseif name=='life_marker'then HUD.marker(e.hud,...)
                elseif name=='gui_update'then HUD.update(e.hud)
                elseif name=='score_update'then
                    HUD.update_score(e.hud);for _,v in ipairs(e.blits)do VM.run(v,m.scale,false)end
                elseif name=='popup'then Popups.add(e.popups,...)
                elseif name=='popup_update'then Popups.update(e.popups,...)end
                if name=='stage_clear_bonus'then HUD.stage_clear(e.hud,...)
                elseif name=='stage_cleared'then e.hud.stage_clear_bonus=(...)end
            end
            return assert(services.event)(name,e,m,...)
        end}
    e.runtime=Runtime.new(chapter,options,host);e.hud=HUD.new(e.runtime,host.draw);e.popups=Popups.new(e.runtime.animations,host.draw)
    e.blits={};for n,id in ipairs({59,65,62,68})do local v=A.clone(e.runtime.animations,'text',id);VM.run(v,e.runtime.scale,false);VM.signal(v,2);e.blits[n]=v end
    return e
end
function E.start(e,entry,params)return Runtime.start(e.runtime,entry,params)end
function E.refresh(e,discard_preroll)
    HUD.refresh(e.hud,discard_preroll)
    if discard_preroll then e.popups.rows={};e.popups.next_index=0 end
end
function E.step(e,input)
    if e.services.before_update then e.services.before_update(e,e.runtime,input)end
    Runtime.update(e.runtime,input);e.ticks=e.ticks+1
    if e.services.after_update then e.services.after_update(e,e.runtime)end
end
function E.render_slice(e,minimum,maximum)
    if e.stopped then return end
    view(e,false)
    if minimum==1 then
        layout();view(e,false);lstg.ClearZBuffer()
        local u0,v0=screen_point(-320,240);local u1,v1=screen_point(320,-240);e.source_uv_mapping={u0,v0,u1-u0,v1-v0}
        e.render_pass,e.render_target=0,nil;e.hud.text.requests={}
    end
    local m,c=e.runtime,e.context;local pass,target=e.render_pass,e.render_target
    local function next_target()
        if target then PopRenderTarget()end
        pass=pass+1;target='original16_field_'..pass
        if not CheckRes('tex',target)then CreateRenderTarget(target)end
        PushRenderTarget(target);RenderClear(Color(0));lstg.ClearZBuffer()
    end
    if minimum==1 then next_target()else assert(target,'TH16绘制链缺少开始节点')end
    for priority=minimum,maximum do
        c.camera_offset=priority<45 and m.screen.shake_stage or priority<55 and m.screen.shake_game or{0,0}
        if priority==3 then
            c.camera=Camera.from_stage(m.background,c.stage_viewport);c.sky=m.background.sky;c.depth_write_override=true;c.depth_test_override=true
            local sky=c.sky;SetViewMode('ui');SetImageState('white','',Color(255,sky[5]%256,sky[4]%256,sky[3]%256))
            RenderRect('white',(screen.width-640)/2+116,(screen.width-640)/2+524,(screen.height+480)/2-476,(screen.height+480)/2-4);SetViewMode('world')
            if m.stage_visible then for layer=0,7 do StageRender.layer(m.background,layer,c)end end
            c.depth_write_override=false;c.fog_enabled=false
        elseif priority==6 then
            c.depth_test_override=false;Runtime.animations.draw(m.animations,32,32)
            c.depth_test_override=true;Runtime.animations.draw(m.animations,33,33)
            if m.stage_visible then for layer=8,11 do StageRender.layer(m.background,layer,c)end end;c.fog_enabled=false
            c.depth_test_override=false
        elseif priority==10 then
            -- camera_update_2d只重建矩阵，保留上一三维相机的right供广告牌投影使用。
            c.camera=Camera.update_2d(c.camera)
        elseif priority==12 then HUD.spell_text(e.hud)
        elseif priority==14 or priority==25 or priority==43 then e.capture_texture=target;next_target()
        elseif priority==15 then blit(e,1,e.capture_texture);Runtime.animations.draw(m.animations,34,34)
        elseif priority==26 then blit(e,2,e.capture_texture)
        elseif priority==44 then blit(e,3,e.capture_texture)
        elseif priority==19 then Runtime.items.draw(m.items,1)
        elseif priority==29 then if not e.services.update_project_player then Runtime.player.draw(m.player)end
        elseif priority==33 then Runtime.items.draw(m.items,0)
        elseif priority==35 then Runtime.lasers.draw(m.lasers)
        elseif priority==37 then Runtime.bullets.draw(m.bullets)
        elseif priority==40 or priority==41 then
            local bomb=priority==40 and m.world.main_bomb or m.world.subseason_bomb;local text=bomb.release_text
            if text then Text.queue(e.hud.text,text.value,text.pos[1],text.pos[2],text.font,text.color,1,1,text.align_h,text.align_v,text.group)end
        elseif priority==47 then Popups.draw(e.popups,m.player)
        elseif priority==48 then HUD.prepare_text(e.hud)
        elseif priority==53 then view(e,true);HUD.draw(e.hud,1)
        elseif priority==66 then view(e,true);HUD.draw(e.hud,2)
        elseif priority==81 then view(e,true);HUD.draw(e.hud,0)
        elseif priority==56 then PopRenderTarget();view(e,true);RenderClear(Color(255,0,0,0))
        elseif priority==57 then blit(e,4,target);view(e,true)end
        if priority==45 then c.viewport={0,0,640,480}end
        if layers[priority]then
            local layer=layers[priority];view(e,priority>=55);Runtime.animations.draw(m.animations,layer,layer)
        end
        Screen.draw(m.screen,priority,function(field,color)
            SetImageState('white',c.draw_native and '' or RenderState.blend(0),Color(color))
            if field then SetViewMode('world');RenderRect('white',-192,192,-224,224)
            else SetViewMode('ui');RenderRect('white',(screen.width-640)/2,(screen.width+640)/2,(screen.height-480)/2,(screen.height+480)/2)end
            view(e,priority>=55)
        end)
        if e.services.draw_priority then e.services.draw_priority(e,m,priority)end
    end
    e.render_pass,e.render_target=pass,target
    if maximum==85 then
        Screen.end_frame(m.screen);e.capture_texture=nil;e.render_target=nil;layout(true);view(e,false);e.draws=e.draws+1
    end
end
function E.render(e)return E.render_slice(e,1,85)end
local Root,RenderSlice
local function release(e)
    if e.stopped then return end
    e.stopped=true
    if e.services.stop then e.services.stop(e,e.runtime)end
    Runtime.stop(e.runtime)
end
function E.create(chapter,options,services)
    if not Root then
        RenderSlice=Class(object,{
            init=function(o,owner,minimum,maximum,layer)
                o.owner,o.minimum,o.maximum=owner,minimum,maximum;o.group,o.layer,o.colli,o.bound=GROUP.GHOST,layer,false,false
            end,
            frame=function(o)if not IsValid(o.owner)or o.owner.stopped then object.RawDel(o)end end,
            render=function(o)if IsValid(o.owner)and not o.owner.stopped then E.render_slice(o.owner,o.minimum,o.maximum)end end,
        },true)
        Root=Class(object,{
            init=function(o,chapter,options,services)
                o.native_stage_owner=stage.current_stage
                o.group,o.layer,o.colli,o.bound=GROUP.GHOST,LAYER.ENEMY_BULLET,false,false
                o.object_root=true;E.new(chapter,options,services,o)
                if services.update_project_player then
                    o.background_slice=New(RenderSlice,o,1,15,LAYER.BG+1)
                    o.enemy_slice=New(RenderSlice,o,16,28,LAYER.ENEMY+1)
                end
            end,
            frame=function(o)
                if o.stopped or o.options.manual then return end
                local input={}
                for _,key in ipairs({'left','right','up','down','slow'})do input[key]=KeyIsDown(key)end
                input.shot=KeyIsDown('shoot')
                local bomb,season=KeyIsDown('spell'),KeyIsDown('special')
                input.bomb_pressed=bomb and not o.previous_bomb;input.release_pressed=season and not o.previous_release
                o.previous_bomb,o.previous_release=bomb,season;E.step(o,input)
            end,
            render=function(o)E.render_slice(o,o.services.update_project_player and 29 or 1,85)end,
            del=release,
        },true)
    end
    return New(Root,chapter,assert(options),assert(services))
end
function E.stop(e)
    release(e)
    if e.object_root and IsValid(e)then object.RawDel(e)end
end
return E
