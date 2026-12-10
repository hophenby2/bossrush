-- TH16 AnmLoader/AnmManager：负帧原型、嵌入VM、托管子节点、世界/UI链表及延迟删除。
local bit=require('bit')
local VM=dofile('mod/GAME/original/16/anm_vm.lua')
local G=dofile('mod/GAME/original/16/anm_geometry.lua')
local Matrix=dofile('mod/GAME/original/16/matrix.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local V=dofile('mod/GAME/original/modern_vm.lua')
local f=V.f32
local A={}
local function copy(value)
    if type(value)~='table'then return value end
    local out={};for k,v in pairs(value)do out[k]=copy(v)end;return out
end
local function mark(v,mask)v.flags_hi=bit.bor(v.flags_hi,mask)end
local prefix={'pc','flags_lo','flags_hi','layer','mode_of_create_child','pending_interrupt','return_pc','return_time','pos','rotation','angular_velocity',
    'scale','scale_2','scale_growth','uv_scale','sprite_size','uv_scroll_pos','anchor_offset','uv_scroll_vel','color_1','color_2',
    'vars','rand_scale_one','rand_scale_pi','num_cycles','pos_2','last_sprite_time','sprite_id','uv_quad','sprite_matrix','world_matrix','texture_matrix','pos_i','rotate_i','rotate_2d_i',
    'scale_i','scale_2_i','uv_scale_i','rgb1_i','rgb2_i','alpha1_i','alpha2_i','u_vel_i','v_vel_i'}
function A.new(host)
    local m={host=assert(host),archives={},layers={},ids={},next_id=0,count=0,owned=0}
    m.services={safe_random=assert(host.safe_random),unsafe_random=assert(host.unsafe_random),
        camera_variable=host.camera_variable,camera_delta=host.camera_delta,total_rotation=G.total_rotation,
        fan_init=host.fan_init,allocate_vertices=host.allocate_vertices,update_vertices=host.update_vertices,
        frame_uv=host.frame_uv,on_tick=host.on_tick,on_wait=host.on_wait,on_interrupt=host.on_interrupt,
        bind_sprite=function(v,id)A.bind(m,v,id)end,
        new_child=function(parent,id,op)return A.child(m,parent,id,op)end,
        effect_new=function(v,kind)return assert(host.effect_new,'TH16动画效果后端未提供')(v,kind)end}
    return m
end
function A.bind(m,v,id)
    local data=v.data
    if id<0 then data=A.load(m,'ascii').data;id=258 end
    v.sprite_id=id
    local s=assert(data.sprites[id],'TH16 ANM精灵不存在：'..data.archive..'/'..id)
    local size=assert(data.texture_sizes[s[1]],'TH16逻辑纹理尺寸未导出')
    local u,w=f(s[2]/size[1]),f(s[3]/size[2]);local right,bottom=f(f(s[2]+s[4])/size[1]),f(f(s[3]+s[5])/size[2])
    v.uv_quad={{u,w},{right,w},{u,bottom},{right,bottom}};v.sprite_size={s[4],s[5]}
    v.sprite_matrix=Matrix.identity();v.sprite_matrix[1],v.sprite_matrix[6]=f(s[4]/256),f(s[5]/256)
    v.world_matrix=Matrix.copy(v.sprite_matrix);v.texture_matrix=Matrix.identity()
    v.texture_matrix[1],v.texture_matrix[6]=f(s[4]/size[1]),f(s[5]/size[2])
end
function A.load(m,archive)
    if m.archives[archive]then return m.archives[archive]end
    local data=assert(dofile('mod/GAME/original/16/'..archive..'.lua'));assert(data.game==16 and data.archive==archive)
    local a={data=data,templates={}};m.archives[archive]=a
    local ids={};for id in pairs(data.ids)do assert(id>=0);ids[#ids+1]=id end;table.sort(ids)
    for _,id in ipairs(ids)do
        local v=VM.new(data,id,m.services);T.set(v.script_time,-1);T.set(v.time_in_script,-1)
        VM.run(v,assert(m.host.scale)(),false);a.templates[id]=v
    end
    return a
end
function A.clone(m,archive,id)
    local a=A.load(m,archive);local prototype=assert(a.templates[id],'TH16 ANM原型不存在：'..archive..'/'..id)
    local v=VM.new(a.data,id,m.services)
    for _,name in ipairs(prefix)do v[name]=copy(prototype[name])end
    T.set(v.script_time,0);T.set(v.time_in_script,0);return v
end
function A.copy_into(m,archive,id,target)
    local v=A.clone(m,archive,id)
    if not target then return v end
    local entity=target.entity_pos and copy(target.entity_pos)or{0,0,0}
    -- 原作wipe_suffix清空自身子链；既有托管子节点仍保存这个嵌入VM的地址。
    for name in pairs(target)do target[name]=nil end
    for name,value in pairs(v)do target[name]=value end
    target.entity_pos=entity;return target
end
local function insert(m,v,ui,front)
    local list=ui and'ui'or'world';v.list=list;v.managed=true
    if front then
        v.next=m[list..'_first'];if v.next then v.next.previous=v else m[list..'_last']=v end;m[list..'_first']=v
    else
        v.previous=m[list..'_last'];if v.previous then v.previous.next=v else m[list..'_first']=v end;m[list..'_last']=v
    end
    m.next_id=m.next_id%0x7ffff+1;v.manager_id=m.next_id*8192+0x1fff;m.ids[v.manager_id]=v;m.owned=m.owned+1
end
function A.child(m,parent,id,op)
    local v=A.clone(m,parent.data.archive,id)
    v.flags_hi=bit.bor(bit.band(v.flags_hi,bit.bnot(0x2000000)),bit.band(parent.flags_hi,0x2000000))
    if op==504 or op==506 then
        v.layer=parent.layer;mark(v,1024);v.entity_pos=copy(parent.entity_pos);v.rotation=copy(parent.rotation);v.pos_2=copy(parent.pos)
    else v.parent,v.root=parent,parent.root or parent end
    VM.run(v,m.host.scale(),false)
    local ui=op==501 or op==503;local front=op==502 or op==503
    v.mode_of_create_child=ui and(front and 6 or 4)or(front and 2 or 0);insert(m,v,ui,front)
    if v.parent then table.insert(parent.children,1,v)end
    return v
end
function A.create(m,archive,id,position,rotation,layer,front,child_mode)
    local v=A.clone(m,archive,id);mark(v,1024)
    if layer and layer>=0 then
        v.layer=layer;if layer<=23 then v.flags_hi=bit.bor(bit.band(v.flags_hi,bit.bnot(0x80000)),0x40000)end
    end
    v.entity_pos=position and copy(position)or{0,0,0};v.rotation[3]=rotation or 0
    VM.run(v,m.host.scale(),false);v.mode_of_create_child=child_mode or(front and 2 or 0);insert(m,v,false,front);return v
end
function A.create_ui(m,archive,id)
    local v=A.clone(m,archive,id);mark(v,1024);v.entity_pos={0,0,0};v.rotation[3]=0
    VM.run(v,m.host.scale(),false);v.mode_of_create_child=4;insert(m,v,true,false)
    v.flags_hi=bit.band(v.flags_hi,bit.bnot(0xc000));return v
end
function A.get(m,id)local v=m.ids[id];return v and not v.dead and v or nil end
function A.show_tree(v,shown)
    if not v then return end
    v.flags_lo=shown and bit.bor(v.flags_lo,2)or bit.band(v.flags_lo,bit.bnot(2))
    for _,child in ipairs(v.children)do A.show_tree(child,shown)end
end
function A.delete_tree(v)
    if not v or bit.band(v.flags_hi,0x4000000)~=0 then return end
    A.mark_delete(v);for _,child in ipairs(v.children)do A.delete_tree(child)end
end
function A.interrupt_tree(v,event)
    if not v then return end
    VM.signal(v,event);for _,child in ipairs(v.children)do VM.signal(child,event)end
end
function A.replace(m,id,script)
    local v=A.get(m,id);if not v then return end
    v.flags_lo=bit.band(v.flags_lo,bit.bnot(1));v.pc=-1
    return A.create(m,v.data.archive,script,nil,0,-1,false)
end
local function destroy(m,v)
    if v.next then v.next.previous=v.previous else m[v.list..'_last']=v.previous end
    if v.previous then v.previous.next=v.next else m[v.list..'_first']=v.next end
    local parent=v.unlink_parent or v.parent
    if parent then for n,child in ipairs(parent.children)do if child==v then table.remove(parent.children,n);break end end end
    if v.on_destroy and v.on_destroy~=0 then assert(m.host.on_destroy)(v)end
    m.ids[v.manager_id]=nil;v.next,v.previous,v.parent,v.root,v.unlink_parent=nil,nil,nil,nil,nil;v.dead=true;v.manager_id=0;v.pc=-1;m.owned=m.owned-1
end
function A.remove_tree(m,v,deleted)
    for _,child in ipairs(v.children)do A.remove_tree(m,child,deleted)end
    if bit.band(v.flags_hi,96)~=64 then table.insert(deleted,1,v)end
    v.flags_hi=bit.bor(bit.band(v.flags_hi,bit.bnot(32)),64);v.unlink_parent=v.parent;v.root,v.parent=nil,nil
end
function A.mark_delete(v)v.flags_hi=bit.bor(bit.band(v.flags_hi,bit.bnot(64)),32)end
function A.update(m,ui,world_frozen)
    local list=ui and'ui'or'world';local deleted={}
    for layer=ui and 36 or 0,ui and 42 or 35 do m.layers[layer]={}end
    local v=m[list..'_first']
    while v do
        local next=v.next;local deletion=bit.band(v.flags_hi,96)
        if deletion==32 then A.remove_tree(m,v,deleted)
        elseif deletion==0 then
            if VM.run(v,m.host.scale(),world_frozen)then A.remove_tree(m,v,deleted)
            else
                if ui then
                    if v.layer>=24 and v.layer<=31 then v.layer=v.layer+12 elseif v.layer<36 or v.layer>42 then v.layer=38 end
                elseif v.layer>=36 and v.layer<=42 then v.layer=v.layer-12 end
                local layer=assert(m.layers[v.layer],'TH16托管动画层号越界：'..v.layer);layer[#layer+1]=v
            end
        end
        v=next
    end
    for _,v in ipairs(deleted)do destroy(m,v)end
end
function A.draw(m,first,last)
    for layer=first,last do for _,v in ipairs(m.layers[layer]or{})do
        if not v.dead then assert(m.host.draw,'TH16动画绘制后端未提供')(v)end
    end end
end
function A.stop(m)
    for _,list in ipairs({'world','ui'})do local v=m[list..'_first'];while v do local next=v.next;v.dead=true;v.manager_id=0;v.parent,v.root,v.next,v.previous=nil,nil,nil,nil;v=next end;m[list..'_first'],m[list..'_last']=nil,nil end
    m.layers={};m.ids={};m.owned=0
end
function A.bullet_service(m)
    return{
        new=function(id,resolver,owner,overlay)
            local key=overlay and'embedded_vm1'or'embedded_vm0';local old=owner[key]
            local v=VM.new(A.load(m,'bullet').data,id,m.services)
            if old then
                v.entity_pos=copy(old.entity_pos);v.layer=old.layer
                for name in pairs(old)do old[name]=nil end;for name,value in pairs(v)do old[name]=value end;v=old
            end
            owner[key]=v;v.sprite_resolver=resolver;VM.start(v,m.host.scale())
            v.flags_hi=bit.bor(bit.band(v.flags_hi,bit.bnot(0x80000)),0x40000);return v
        end,
        -- 嵌入VM的wipe不删除托管子节点，后者仍引用原记录；只由其脚本/管理器回收。
        release=function()end,
        signal=VM.signal,run=function(v,scale)return VM.run(v,scale,false)end,
        visible=function(v)return bit.band(v.flags_lo,1)~=0 end,
        variable=function(v,id)return assert(v.vars[id])end,
        sprite=function(v)if v.sprite_id~=nil then return v.sprite_size[1],v.sprite_size[2]end end,
        reset_contact=function(v)v.flags_lo=bit.band(v.flags_lo,bit.bnot(0x60000));v.pos={0,0,0}end,
        blend=function(v,mode)v.flags_lo=bit.bor(bit.band(v.flags_lo,bit.bnot(0x1e0)),bit.lshift(mode,5))end,
        draw=function(v,b,overlay)
            if overlay then v.pos={b.x,b.y,b.z}else v.entity_pos={b.x,b.y,b.z}end
            if bit.band(v.flags_hi,128)~=0 then v.rotation[3]=V.normalize(f(b.angle+f(math.pi/2)));v.flags_lo=bit.bor(v.flags_lo,4)end
            if bit.band(b.flags,64)~=0 then v.scale_2={b.scale,b.scale};v.flags_lo=bit.bor(v.flags_lo,8)end
            assert(m.host.draw)(v)
        end}
end
return A
