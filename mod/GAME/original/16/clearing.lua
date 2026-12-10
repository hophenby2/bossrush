-- TH16 ECL消弹指令：子弹和激光使用各自原作的取消接口。
local V=dofile('mod/GAME/original/modern_vm.lua')
local B=dofile('mod/GAME/original/16/bullets.lua')
local C={}
function C.command(a,v,row,world,host)
    local op=row.op
    if op~=613 and op~=615 and op~=616 and op~=635 and op~=636 and op~=712 then return false end
    local pool=assert(host.bullet_pool,'TH16消弹缺少弹池')();local scale=assert(host.scale)()
    local function service(name,...)return assert(host[name],'TH16消弹宿主未接入：'..name)(...)end
    if op==613 then B.clear_all(pool,scale);service('clear_lasers',1,0)
    elseif op==712 then
        local width=V.argument(v,row.args[1],'f',1);local height=V.argument(v,row.args[2],'f',2)
        local vm=assert(service('vm',a,0),'TH16矩形消弹需要主动画')
        service('cancel_rectangle',a.final_pos.pos,{width,height},vm.rotation[3],1)
    else
        local radius=V.argument(v,row.args[1],'f',1);local mode=(op==615 or op==635)and 1 or 0;local p=a.final_pos.pos
        B.clear(pool,{p.x,p.y,p.z},radius,mode,scale,op==635 or op==636)
        service('cancel_lasers_radius',p,radius,mode,1)
    end
    return true
end
return C
