local AffixRaster=dofile('mod/GAME/original/pc98/rogue_raster.lua')
-- TH04原生显示/刷新桥；正式入口与诊断共用同一MAIN、资源和光栅器。
local Session=dofile('mod/GAME/original/pc98/th04_session.lua')
local Raster=dofile('mod/GAME/original/pc98/th04_raster.lua')
local Pixels=dofile('mod/GAME/original/pc98/pixels.lua')
local ffi=require('ffi')
local E={serial=0}
function E.new(options,services,owner)
    services=services or{};local sound
    if not services.audio then
        local A=dofile('mod/GAME/original/pc98/audio.lua');sound=A.new(4)
        services.audio=function(event)return A.event(sound,event)end
    end
    if E.active then E.stop(E.active)end
    E.serial=E.serial+1
    local e=owner or{};e.session,e.services,e.ticks,e.renders=Session.new(options,services),services or{},0,0
    e.name,e.saved_world='original04:frame:'..E.serial,{}
    for _,key in ipairs({'l','r','b','t','scrl','scrr','scrb','scrt'})do e.saved_world[key]=lstg.world[key]end
    e.audio=sound;e.raster=Raster.new(e.session);Raster.attach(e.raster);E.active=e;return e
end
function E.layout(e)
    local scale=math.min(1,screen.width/640,screen.height/400);local ox=(screen.width-640*scale)/2;local top=(screen.height+400*scale)/2
    local w=lstg.world;w.l,w.r,w.b,w.t=-192,192,-184,184
    w.scrl,w.scrr,w.scrb,w.scrt=ox+32*scale,ox+416*scale,top-384*scale,top-16*scale;e.scale=scale
end
function E.refresh(e,keys,shift)
    assert(not e.stopped,'TH04原生执行体已释放')
    if e.services.should_run and not e.services.should_run(e)then return false end
    if e.services.before_refresh then keys,shift=e.services.before_refresh(e,keys,shift)end
    e.ticks=e.ticks+1;local completed=Session.refresh(e.session,keys,shift)
    if e.services.after_refresh then e.services.after_refresh(e,completed)end;return completed
end
function E.advance(e,elapsed_ns,keys,shift)
    assert(not e.stopped,'TH04原生执行体已释放');assert(elapsed_ns>=0,'TH04刷新时间不能为负')
    local s=e.session;s.pending_ns=s.pending_ns+elapsed_ns;local n=0
    while s.pending_ns>=Session.refresh_period_ns and not s.complete do
        s.pending_ns=s.pending_ns-Session.refresh_period_ns;E.refresh(e,keys,shift);n=n+1
    end;return n
end
function E.draw(e,slice)
    assert(not e.stopped,'TH04原生执行体已释放');E.layout(e)
    local indexed,rgba;if slice then indexed,rgba=Raster.layer(e.raster,slice)else indexed,rgba=Raster.display(e.raster)end
    local bytes=ffi.string(rgba,640*400*4);local key=slice=='background'and'background_pixels'or'pixels'
    if not e[key]then
        local previous=GetResourceStatus();SetResourceStatus('stage');e[key]=Pixels.new(e.name..(slice=='background'and':background'or''),640,400,bytes);SetResourceStatus(previous)
    else Pixels.update(e[key],bytes)end
    SetViewMode('ui');Pixels.draw(e[key],screen.width/2,screen.height/2,e.scale,AffixRaster.blend());SetViewMode('world')
    e.renders=e.renders+1;return indexed,bytes
end
function E.stop(e)
    if not e or e.stopped then return end;e.stopped=true
    if e.services.stop then e.services.stop(e)end;if e.audio then PC98NativeAudio.stop(e.audio);e.audio=nil end
    if e.pixels then Pixels.stop(e.pixels);e.pixels=nil end
    if e.background_pixels then Pixels.stop(e.background_pixels);e.background_pixels=nil end
    Session.stop(e.session);e.raster=nil
    for key,value in pairs(e.saved_world)do lstg.world[key]=value end
    if E.active==e then E.active=nil end
    if e.object_root and IsValid(e)then object.RawDel(e)end
end
local Root,Background
function E.create(options,services)
    if not Root then
    Background=Class(object,{
        init=function(o,owner)o.owner=owner;o.group,o.layer,o.colli,o.bound=GROUP.GHOST,LAYER.BG+1,false,false end,
        frame=function(o)if not IsValid(o.owner)or o.owner.stopped then object.RawDel(o)end end,
        render=function(o)if IsValid(o.owner)and not o.owner.stopped then E.draw(o.owner,'background')end end,
    },true)
    Root=Class(object,{
        init=function(o,opts,host)
            o.group,o.layer,o.colli,o.bound=GROUP.GHOST,LAYER.ENEMY_BULLET,false,false;o.object_root=true
            o.native_stage_owner=stage.current_stage;E.new(opts,host,o)
            if opts.project then o.background_slice=New(Background,o)end
        end,
        frame=function(o)
            if o.stopped or o.session.complete or o.options and o.options.manual then return end
            local keys=0
            for key,value in pairs({up=1,down=2,left=4,right=8,spell=16,shoot=32})do if KeyIsDown(key)then keys=keys+value end end
            E.advance(o,1000000000/60,keys,KeyIsDown('slow'))
        end,
        render=function(o)if not o.stopped then E.draw(o,o.options.project and'foreground'or nil)end end,
        del=function(o)E.stop(o)end,
    },true)end
    local root=New(Root,options,services or{});root.options=options;return root
end
return E
