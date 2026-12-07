-- 直接执行原四道中清场函数，确认它能删原作敌/弹而保留隐藏载体及宿主自机弹。
local scope=dofile('mod/GAME/ports/owned_objects.lua')
local objects={
    {group=6,hidden=true},{group=6,theis_port_object=true},
    {group=2,theis_port_object=true},{group=1,theis_port_object=true},
    {group=3,host_shot=true},
}
local function list(group)
    return function(_,last)
        for i=(last or 0)+1,#objects do
            local o=objects[i]
            if o.group==group and not o.deleted then return i,o end
        end
    end,nil,0
end
local env={GROUP_NONTJT=6,GROUP_ENEMY=2,GROUP_ENEMY_BULLET=1,
    ObjList=scope(list,function(o)return o.theis_port_object end,{[1]=true,[2]=true,[6]=true}),
    Del=function(o)o.deleted=true end,_del=function(o)o.deleted=true end}
local f=assert(io.open('mod/GAME/ports/theis/EISlib/stage/stage4/s4_enemy.lua','rb'))
local text=f:read('*a');f:close()
local source=assert(text:match('local function clearEnemyAndBullet%(%)\n.-\nend'))
setfenv(assert(loadstring(source..'\nclearEnemyAndBullet()')),env)()
assert(not objects[1].deleted and objects[2].deleted and objects[3].deleted and objects[4].deleted)
local seen=0;for _,o in env.ObjList(3) do assert(o.host_shot);seen=seen+1 end
assert(seen==1,'自机弹枚举被错误隔离')
print('PASS 原四道中清场：删除本作敌弹、保留宿主隐藏载体及自机弹')
