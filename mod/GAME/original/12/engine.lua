-- TH12 原作会话与LuaSTG原生绘制/声音之间的桥；界面和动态文字由显式宿主提供。
local Runtime=dofile('mod/GAME/original/12/runtime.lua')
local Scene=dofile('mod/GAME/original/12/scene.lua')
local Stage=dofile('mod/GAME/original/12/stage.lua')
local Mesh=dofile('mod/GAME/original/12/mesh.lua')
local Audio=dofile('mod/GAME/original/12/audio_engine.lua')
local Queue=dofile('mod/GAME/original/12/audio.lua')
local Text=dofile('mod/GAME/original/12/ui_text.lua')
local Geometry=dofile('mod/GAME/original/12/anm_geometry.lua')
local E={}
-- SceneRendererConstruction的真实绘制链；未登记的26..29层不参与绘制。
local layers={[4]=0,[6]=1,[8]=2,[9]=3,[11]=4,[13]=5,[16]=6,[17]=7,[18]=8,[19]=9,[20]=10,
    [23]=11,[25]=12,[26]=13,[28]=14,[30]=15,[34]=16,[36]=17,[38]=18,[41]=19,[42]=20,
    [50]=21,[51]=22,[52]=23,[63]=24,[64]=25,[65]=31,[66]=30}
local function layout()
    if AndroidPortrait and AndroidPortrait.enabled() then AndroidPortrait.layoutOriginal(32,480);return end
    local w=lstg.world;local ox,oy=(screen.width-640)/2,(screen.height-480)/2
    w.scrl,w.scrr,w.scrb,w.scrt=ox+32,ox+416,oy+16,oy+464
end
local function white()
    local tex,u,v,w,h=GetImageTextureRegion('white');return tex,u+w*.5,v+h*.5
end
local function triangle(tex,blend,a,b,c)RenderTexture(tex,blend,a,b,c,c)end
local function raw_point(x,y,color)
    local _,u,v=white();return{x-224,240-y,0,u,v,Color(color)}
end
local function polyline(points,colors,count,vm)
    SetViewMode('world');local tex=white()
    for i=1,math.min(count,#points)-1 do
        local a,b=points[i],points[i+1];local dx,dy=b[1]-a[1],b[2]-a[2];local length=math.sqrt(dx*dx+dy*dy)
        if length>0 then
            local ox,oy=-dy/length*.5,dx/length*.5
            local q={raw_point(a[1]-ox,a[2]-oy,colors[i]),raw_point(a[1]+ox,a[2]+oy,colors[i]),
                raw_point(b[1]-ox,b[2]-oy,colors[i+1]),raw_point(b[1]+ox,b[2]+oy,colors[i+1])}
            triangle(tex,vm.blend,q[1],q[2],q[3]);triangle(tex,vm.blend,q[2],q[3],q[4])
        end
    end
end
local function disc(p,radius,count,center,edge,vm)
    SetViewMode('world');local tex=white();local rows=Geometry.circle(p[1],p[2],radius,0,count,center,edge)
    for i=2,#rows-1 do local a,b,c=rows[1],rows[i],rows[i+1]
        triangle(tex,vm.blend,raw_point(a[1],a[2],a[3]),raw_point(b[1],b[2],b[3]),raw_point(c[1],c[2],c[3]))
    end
end
local function rectangle(x1,y1,x2,y2,color)
    SetViewMode('ui');local ox,oy=(screen.width-640)/2,(screen.height+480)/2
    SetImageState('white','',Color(color));RenderRect('white',ox+x1,ox+x2,oy-y2,oy-y1)
end
local function blit(texture)
    SetViewMode('world')
    local function point(x,y)local u,v=WorldToScreen(x,y);return{x,y,0,u,v,Color(0xffffffff)}end
    RenderTexture(texture,'',point(-192,224),point(192,224),point(192,-224),point(-192,-224))
end
local function draw_layer(m,layer)
    local rows={};for vm in pairs(m.scene.animation_nodes)do if not vm.native_deleted and(vm.render_layer or 0)==layer then rows[#rows+1]=vm end end
    table.sort(rows,function(a,b)return a.draw_sequence<b.draw_sequence end)
    local ui=layer>=21
    SetViewMode(ui and 'ui'or 'world')
    for _,vm in ipairs(rows)do
        vm.native_render_offset=ui and{(screen.width-640)/2+224,(screen.height+480)/2-240}or nil
        if vm.native_draw then vm.native_draw(vm)else OriginalANM.draw_vm(vm,0,0)end
        vm.native_render_offset=nil
    end
end
local Root={}
local RenderSlice=Class(object,{
    init=function(o,owner,minimum,maximum,layer)
        o.owner,o.minimum,o.maximum=owner,minimum,maximum;o.group,o.layer,o.colli,o.bound=GROUP.GHOST,layer,false,false
    end,
    frame=function(o)if not IsValid(o.owner)or o.owner.stopped then object.RawDel(o)end end,
    render=function(o)
        if not IsValid(o.owner)or o.owner.stopped then return end
        E.render_slice(o.owner,o.minimum,o.maximum)
    end,
},true)
function Root:init(chapter,selection,options,services)
    self.native_stage_owner=stage.current_stage
    self.group,self.layer,self.colli,self.bound=GROUP.GHOST,LAYER.ENEMY_BULLET,false,false
    self.services,self.options,self.draws,self.ticks,self.ascii_requests=assert(services),options,0,0,{}
    local audio=Audio.new();local play=audio.play
    audio.play=function(...)if not self.runtime or not self.runtime.preparing then return play(...)end end
    local host={audio=audio,format_name=assert(services.format_name,'TH12 原生文字服务未提供'),
        polyline=polyline,disc=disc,screen_rectangle=rectangle,
        event=function(name,m,...)
            if name=='popup'then return Text.popup(self.text,...)end
            if name=='popup_update'then return Text.update(self.text,...)end
            if name=='hook_score_text'then
                local actor,value,position=...
                self.ascii_requests[#self.ascii_requests+1]={value=tostring(value),x=position[1]+224,y=position[2]+16}
                return true
            end
            return assert(services.event,'TH12 原生界面事件未提供')(name,self,m,...)
        end,
        frame_uv=services.frame_uv,read_global=services.read_global,write_global=services.write_global,
        actor_callback=services.actor_callback,command=services.command,project=services.project,
        before_damage=services.before_damage,sample_damage=services.sample_damage,update_project_player=services.update_project_player,
        project_refresh=services.project_refresh}
    self.runtime=Runtime.new(chapter,selection,options,host)
    self.text=Text.new(self.runtime.scene.primary_random);self.scene=self.runtime.scene
    if services.update_project_player then
        -- 项目射击位于-660、敌机-600、自机-400；让它们在原作场地RT中按既有层次自然绘制。
        self.background_slice=New(RenderSlice,self,2,13,LAYER.BG+1)
        self.enemy_slice=New(RenderSlice,self,14,23,LAYER.ENEMY+1)
    end
end
function Root:frame()
    if self.stopped then return end
    if not self.options.manual then
        local input={};for _,name in ipairs({'left','right','up','down','slow','shoot','spell'})do input[name]=KeyIsDown(name)end
        E.step(self,input)
    end
end
function E.render_slice(self,minimum,maximum)
    if self.stopped then return end
    local m=self.runtime
    if minimum==2 then
        layout();self.render_pass,self.render_target=1,'original12_field_1'
        if not CheckRes('tex',self.render_target)then CreateRenderTarget(self.render_target)end
        PushRenderTarget(self.render_target);RenderClear(Color(0))
    end
    local pass,target=self.render_pass,self.render_target
    assert(target,'TH12 场地绘制链缺少开始节点')
    local function deform(meshes)
        if #meshes==0 then return end
        -- LuaSTG-x在同次Render中禁止重复写同一RT，敌机和Bomb同时扭曲时须使用第三张目标。
        PopRenderTarget();pass=pass+1;local next='original12_field_'..pass
        if not CheckRes('tex',next)then CreateRenderTarget(next)end
        PushRenderTarget(next);RenderClear(Color(0));blit(target)
        for _,mesh in ipairs(meshes)do Mesh.draw(mesh,target)end;target=next
    end
    for priority=minimum,maximum do
        if priority==2 then
            if m.stage_visible then Stage.render(m.background)else SetViewMode('world');local c=m.background.fog;RenderClearViewMode(Color(c[4],c[1],c[2],c[3]))end
        elseif priority==21 then
            local meshes={};local node=m.scene.head;while node do if node.actor.mesh and node.actor.mesh.vertices then meshes[#meshes+1]=node.actor.mesh end;node=node.next end
            deform(meshes)
        elseif priority==24 then if not self.services.update_project_player then SetViewMode('world');Runtime.player.draw_body(m.controller.player)end
        elseif priority==27 then SetViewMode('world');Runtime.items.draw(m.items)
        elseif priority==29 then SetViewMode('world');Scene.draw_lasers(m.scene)
        elseif priority==31 then SetViewMode('world');Scene.draw_bullets(m.scene)
        elseif priority==35 then if m.special.mesh and m.special.mesh.vertices then deform({m.special.mesh})end
        elseif priority==43 then SetViewMode('ui');Text.draw_popups(self.text,m.controller.player)
        elseif priority==44 then if self.services.draw_overlay then self.services.draw_overlay(self,m)end
        elseif priority==45 then
            for _,row in ipairs(self.ascii_requests)do Text.text(self.text,row.value,row.x,row.y,5,0xd0ffffff,2,2,0,0)end
            if self.services.draw_text then self.services.draw_text(self,m,1)end
        elseif priority==59 then assert(self.services.draw_hud,'TH12 原生HUD绘制未提供')(self,m)
        elseif priority==69 then if self.services.draw_text then self.services.draw_text(self,m,0)end end
        if layers[priority]then draw_layer(m,layers[priority])end
        Runtime.screen.draw(m.screen,priority,priority)
        if priority==42 then PopRenderTarget();blit(target)end
    end
    self.render_pass,self.render_target=pass,target
    SetViewMode('world')
    if maximum==70 then self.draws=self.draws+1;self.render_target=nil end
end
function Root:render()
    E.render_slice(self,self.services.update_project_player and 24 or 2,70)
end
function Root:del()
    if self.stopped then return end
    self.stopped=true
    if self.services.stop then self.services.stop(self,self.runtime)end
    Runtime.stop(self.runtime)
end
Root=Class(object,Root,true)
function E.create(chapter,selection,options,services)return New(Root,chapter,selection,assert(options),assert(services))end
function E.start(o,entry,spawn)return Runtime.start(o.runtime,entry,spawn)end
function E.step(o,input)
    o.ascii_requests={}
    if o.services.before_update then o.services.before_update(o,o.runtime,input or{})end
    Runtime.update(o.runtime,input or{});o.ticks=o.ticks+1
    if o.services.after_update then o.services.after_update(o,o.runtime)end
end
function E.music(o,boss)Queue.play_music(o.runtime.audio,o.runtime.chapter,boss)end
function E.stop(o)if IsValid(o)then Root.del(o);object.RawDel(o)end end
return E
